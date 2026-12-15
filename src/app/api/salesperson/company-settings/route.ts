import { createServerClient } from '@supabase/ssr'
import { createClient } from '@supabase/supabase-js'
import { cookies } from 'next/headers'
import { NextRequest, NextResponse } from 'next/server'
import {
  detectAffiliationChanged,
  detectBrandCompanyChanged,
  normalizeEmail,
  normalizeOptionalText,
  normalizeText,
  resolveFcType,
  TRACKED_AFFILIATION_COLUMNS,
  type AffiliationSaveValues,
  type FcType,
} from '@/lib/affiliationLogic'
import {
  classifyConstraintError,
  FC_DETERMINATION_ERRORS,
  resolveFcDetermination,
} from '@/lib/affiliationLogic.server'

// 会社情報設定（ダッシュボードの company タブ）専用。既存プロフィールの所属情報・所属詳細だけを更新する。
// 確認メールは送らない（needsEmailVerification を返し、送信は画面が company-email/send で行う）。
// 設計: docs/p1-10-3-3/step5-2-5-3a-company-settings-design.md

const OTHER_COMPANY_ID = '__other__'
const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

const EDITABLE_STATUSES: readonly string[] = ['active', 'pending', 'admin_hidden']

const TOP_LEVEL_KEYS: readonly string[] = ['expected', 'department', 'affiliation']
const AFFILIATION_KEYS: readonly string[] = [
  'affiliation_status', 'company_id', 'application_company_name', 'company_email',
  'brand_id', 'application_brand_name', 'application_fc_type',
]

// 楽観ロックで照合する文字列列（NULL 可）。status・is_verified は別に照合する
const LOCK_TEXT_COLUMNS = [...TRACKED_AFFILIATION_COLUMNS, 'department', 'company_email_verified_at'] as const
type LockTextColumn = (typeof LOCK_TEXT_COLUMNS)[number]

const PROFILE_COLUMNS =
  'id, status, affiliation_status, brand_id, application_brand_name, company_id, application_company_name, ' +
  'application_email, application_fc_type, department, company_email_verified_at, is_verified, company_name'

const CONFLICT_MESSAGE = '会社情報が他の操作で変更されています。ページを再読み込みしてから再度お試しください'

type Snapshot = Record<LockTextColumn, string | null> & {
  status: string
  is_verified: boolean | null
}

type ProfileRow = Snapshot & { id: string }

type VerificationState = 'unaffiliated' | 'email_unverified' | 'email_verified_pending_review' | 'company_verified'

function verificationStateOf(row: Snapshot): VerificationState {
  if (row.affiliation_status === 'unaffiliated') return 'unaffiliated'
  if (row.company_email_verified_at == null) return 'email_unverified'
  return row.is_verified === true ? 'company_verified' : 'email_verified_pending_review'
}

function toSnapshot(row: ProfileRow): Snapshot {
  const snapshot = { status: row.status, is_verified: row.is_verified ?? null } as Snapshot
  for (const column of LOCK_TEXT_COLUMNS) snapshot[column] = row[column] ?? null
  return snapshot
}

// 画面読み込み時点の比較基準。競合検知にだけ使い、本人確認・認可には使わない
function parseExpected(value: unknown): Snapshot | null {
  if (value === null || typeof value !== 'object' || Array.isArray(value)) return null
  const v = value as Record<string, unknown>
  if (typeof v.status !== 'string') return null
  if (!('is_verified' in v) || (v.is_verified !== null && typeof v.is_verified !== 'boolean')) return null
  const snapshot = { status: v.status, is_verified: v.is_verified } as Snapshot
  for (const column of LOCK_TEXT_COLUMNS) {
    if (!(column in v)) return null
    const c = v[column]
    if (c !== null && typeof c !== 'string') return null
    snapshot[column] = c
  }
  return snapshot
}

function snapshotsEqual(a: Snapshot, b: Snapshot): boolean {
  if (a.status !== b.status || a.is_verified !== b.is_verified) return false
  return LOCK_TEXT_COLUMNS.every((column) => a[column] === b[column])
}

function hasOnlyKeys(obj: Record<string, unknown>, allowed: readonly string[]): boolean {
  return Object.keys(obj).every((key) => allowed.includes(key))
}

function isPresent(obj: Record<string, unknown>, key: string): boolean {
  if (!(key in obj)) return false
  const v = obj[key]
  if (v === null || v === undefined) return false
  if (typeof v === 'string' && v.trim() === '') return false
  return true
}

function getServiceClient() {
  const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY
  if (!serviceKey) {
    console.error('[company-settings] SUPABASE_SERVICE_ROLE_KEY is not set in environment')
    return null
  }
  return createClient(process.env.NEXT_PUBLIC_SUPABASE_URL!, serviceKey, {
    auth: { persistSession: false },
  })
}

export async function POST(request: NextRequest) {
  const cookieStore = await cookies()

  const supabase = createServerClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
    {
      cookies: {
        getAll() {
          return cookieStore.getAll()
        },
        setAll() {},
      },
    }
  )

  const { data: { user }, error: userError } = await supabase.auth.getUser()
  if (userError || !user) {
    return NextResponse.json({ error: '認証が必要です' }, { status: 401 })
  }
  if (!user.email_confirmed_at) {
    return NextResponse.json({ error: 'メールアドレスの確認が完了していません' }, { status: 403 })
  }
  if ((user.app_metadata as Record<string, unknown> | undefined)?.account_type !== 'salesperson') {
    return NextResponse.json({ error: 'このアカウントでは会社情報を変更できません' }, { status: 403 })
  }

  let body: Record<string, unknown>
  try {
    body = await request.json()
  } catch {
    return NextResponse.json({ error: 'リクエスト形式が不正です' }, { status: 400 })
  }
  if (body === null || typeof body !== 'object' || Array.isArray(body)) {
    return NextResponse.json({ error: 'リクエスト形式が不正です' }, { status: 400 })
  }
  // 会社情報以外（氏名・フリガナ・status 等）の指定は受け付けない
  if (!hasOnlyKeys(body, TOP_LEVEL_KEYS)) {
    return NextResponse.json({ error: '変更できない項目が含まれています' }, { status: 400 })
  }

  const expected = parseExpected(body.expected)
  if (!expected) {
    return NextResponse.json({ error: '画面の状態を確認できません。ページを再読み込みしてください' }, { status: 400 })
  }

  const departmentInBody = 'department' in body
  if (departmentInBody && body.department !== null && typeof body.department !== 'string') {
    return NextResponse.json({ error: '所属詳細の値が不正です' }, { status: 400 })
  }

  const affiliationInBody = 'affiliation' in body
  let affiliation: Record<string, unknown> | null = null
  if (affiliationInBody) {
    const a = body.affiliation
    if (a === null || typeof a !== 'object' || Array.isArray(a)) {
      return NextResponse.json({ error: 'リクエスト形式が不正です' }, { status: 400 })
    }
    affiliation = a as Record<string, unknown>
    if (!hasOnlyKeys(affiliation, AFFILIATION_KEYS)) {
      return NextResponse.json({ error: '変更できない項目が含まれています' }, { status: 400 })
    }
  }

  if (!departmentInBody && !affiliation) {
    return NextResponse.json({ error: '保存する項目がありません' }, { status: 400 })
  }

  let requestedAffiliationStatus: 'affiliated' | 'unaffiliated' | undefined
  if (affiliation) {
    const raw = affiliation.affiliation_status
    const trimmed = typeof raw === 'string' ? raw.trim() : ''
    if (trimmed !== 'affiliated' && trimmed !== 'unaffiliated') {
      return NextResponse.json({ error: '所属状態の値が不正です' }, { status: 400 })
    }
    requestedAffiliationStatus = trimmed
  }

  // --- service_role クライアント（読み取り・書き込み用）---
  // 更新対象はログイン中の user.id の行だけ。status / is_verified はサーバー側の判定値だけを使う
  const admin = getServiceClient()
  if (!admin) {
    return NextResponse.json({ error: 'サーバー設定エラーが発生しました' }, { status: 500 })
  }

  const { data: existingData, error: existingError } = await admin
    .from('salesperson_profiles')
    .select(PROFILE_COLUMNS)
    .eq('user_id', user.id)
    .maybeSingle()
  if (existingError) {
    console.error('[company-settings] existing profile lookup error', { code: existingError.code, phase: 'lookup' })
    return NextResponse.json({ error: 'サーバーエラーが発生しました' }, { status: 500 })
  }
  // プロフィールの新規作成は行わない（新規登録は register-profile）
  if (!existingData) {
    return NextResponse.json({ error: '営業プロフィールが見つかりません' }, { status: 404 })
  }
  const existing = existingData as unknown as ProfileRow

  // 認可は DB の status だけで判定する（suspended / rejected / 未知の status は拒否）
  if (!EDITABLE_STATUSES.includes(existing.status)) {
    return NextResponse.json({ error: '現在の状態では会社情報を変更できません' }, { status: 403 })
  }

  const current = toSnapshot(existing)
  // 画面読み込み後に他の操作（別タブ・運営・会社メールの確認）で変更されていれば上書きしない
  if (!snapshotsEqual(current, expected)) {
    return NextResponse.json({ error: CONFLICT_MESSAGE }, { status: 409 })
  }

  const effectiveAffiliationStatus = requestedAffiliationStatus
    ?? (existing.affiliation_status === 'unaffiliated' ? 'unaffiliated' : 'affiliated')
  const isUnaffiliated = effectiveAffiliationStatus === 'unaffiliated'

  // --- 所属詳細 ---
  const requestedDepartment = departmentInBody ? normalizeOptionalText(body.department) : undefined
  if (isUnaffiliated && requestedDepartment) {
    return NextResponse.json({ error: '無所属では所属詳細を入力できません' }, { status: 400 })
  }
  // 無所属は所属詳細を持たない（送信の有無にかかわらず NULL にする）
  const newDepartment: string | null | undefined = isUnaffiliated ? null : requestedDepartment

  // --- 所属情報（affiliation を送った場合だけ7項目を扱う）---
  const affiliationPayload: Record<string, unknown> = {}
  let affiliationChanged = false

  if (affiliation) {
    const save: AffiliationSaveValues = {
      application_email: null,
      company_id: null,
      application_company_name: null,
      brand_id: null,
      application_brand_name: null,
      affiliation_status: effectiveAffiliationStatus,
      application_fc_type: null,
    }
    let companyName: string | null = null

    if (isUnaffiliated) {
      if (
        isPresent(affiliation, 'company_id') ||
        isPresent(affiliation, 'application_company_name') ||
        isPresent(affiliation, 'brand_id') ||
        isPresent(affiliation, 'application_brand_name') ||
        isPresent(affiliation, 'company_email')
      ) {
        return NextResponse.json({ error: '無所属では所属情報を入力できません' }, { status: 400 })
      }
      if ('application_fc_type' in affiliation) {
        const rawFcType = affiliation.application_fc_type
        if (rawFcType !== null && rawFcType !== undefined) {
          if (typeof rawFcType !== 'string') {
            return NextResponse.json({ error: 'FC区分の値が不正です' }, { status: 400 })
          }
          if (rawFcType.trim() !== '') {
            return NextResponse.json({ error: '無所属ではFC区分を指定できません' }, { status: 400 })
          }
        }
      }
    } else {
      // FC区分（所属あり。キー省略は「既存値を維持／自動判定」）
      const fcTypeInBody = 'application_fc_type' in affiliation
      let fcTypeValue: FcType | undefined
      if (fcTypeInBody) {
        const rawFcType = affiliation.application_fc_type
        const trimmedFcType = typeof rawFcType === 'string' ? rawFcType.trim() : ''
        if (trimmedFcType !== 'non_fc' && trimmedFcType !== 'fc') {
          return NextResponse.json({ error: 'FC区分の値が不正です' }, { status: 400 })
        }
        fcTypeValue = trimmedFcType
      }

      // 会社メール
      const companyEmail = normalizeEmail(affiliation.company_email)
      if (!EMAIL_PATTERN.test(companyEmail) || companyEmail.length > 254) {
        return NextResponse.json({ error: '会社メールアドレスを入力してください' }, { status: 400 })
      }

      // 法人
      const rawCompanyId = affiliation.company_id
      const applicationCompanyName = normalizeText(affiliation.application_company_name)
      const isOtherCompany = rawCompanyId === OTHER_COMPANY_ID
      const companyId = isOtherCompany ? null : typeof rawCompanyId === 'string' ? rawCompanyId : null

      if (!isOtherCompany && !companyId) {
        return NextResponse.json({ error: '会社を選択してください' }, { status: 400 })
      }
      if (isOtherCompany && !applicationCompanyName) {
        return NextResponse.json({ error: '会社名を入力してください' }, { status: 400 })
      }
      if (!isOtherCompany && companyId && applicationCompanyName) {
        return NextResponse.json({ error: '法人IDと未登録法人名は同時に指定できません' }, { status: 400 })
      }

      if (!isOtherCompany && companyId) {
        if (!UUID_PATTERN.test(companyId)) {
          return NextResponse.json({ error: '指定された会社が見つかりません' }, { status: 400 })
        }
        const { data: company, error: companyError } = await supabase
          .from('companies')
          .select('id, name')
          .eq('id', companyId)
          .maybeSingle()
        if (companyError) {
          return NextResponse.json({ error: '会社情報の取得に失敗しました' }, { status: 500 })
        }
        if (!company) {
          return NextResponse.json({ error: '指定された会社が見つかりません' }, { status: 400 })
        }
        companyName = company.name as string
      } else {
        companyName = applicationCompanyName
      }

      // ブランド（キー省略は既存値を維持。register-profile の UPDATE と同じ扱い）
      const brandIdInBody = 'brand_id' in affiliation
      const appBrandNameInBody = 'application_brand_name' in affiliation
      const rawBrandId = affiliation.brand_id

      let brandId: string | null = null
      if (brandIdInBody && rawBrandId !== null && rawBrandId !== undefined && rawBrandId !== '') {
        if (typeof rawBrandId !== 'string' || !UUID_PATTERN.test(rawBrandId)) {
          return NextResponse.json({ error: '無効なブランドIDです' }, { status: 400 })
        }
        brandId = rawBrandId
      }
      const applicationBrandName = appBrandNameInBody ? normalizeOptionalText(affiliation.application_brand_name) : null

      if (brandId && applicationBrandName) {
        return NextResponse.json({ error: '登録済みブランドIDと未登録ブランド名は同時に指定できません' }, { status: 400 })
      }
      if (brandId) {
        const { data: brand, error: brandError } = await admin
          .from('brands')
          .select('id')
          .eq('id', brandId)
          .maybeSingle()
        if (brandError || !brand) {
          return NextResponse.json({ error: '指定されたブランドが見つかりません' }, { status: 400 })
        }
      }

      const brandFieldsProvided = brandIdInBody || appBrandNameInBody
      const existingHasBrand = !!(existing.brand_id || existing.application_brand_name)
      if (existingHasBrand && brandFieldsProvided && !brandId && !applicationBrandName) {
        return NextResponse.json({ error: '設定済みのブランド情報を消去することはできません' }, { status: 400 })
      }

      const effectiveBrandId = brandFieldsProvided ? brandId : existing.brand_id
      const effectiveAppBrandName = brandFieldsProvided ? applicationBrandName : existing.application_brand_name

      const fcDeterminationResult = await resolveFcDetermination(admin, {
        isUnaffiliated: false,
        effectiveBrandId,
        effectiveAppBrandName,
        companyId,
        isOtherCompany,
      })
      if (!fcDeterminationResult.ok) {
        if (fcDeterminationResult.reason === 'unknown_relationship_type') {
          console.error('[company-settings] unknown relationship_type encountered', { phase: 'fc_determination' })
        }
        const { status, message } = FC_DETERMINATION_ERRORS[fcDeterminationResult.reason]
        return NextResponse.json({ error: message }, { status })
      }

      const fcTypeResolution = resolveFcType({
        isUnaffiliated: false,
        fcTypeInBody,
        fcTypeValue,
        determination: fcDeterminationResult.determination,
        isInsert: false,
        brandCompanyChanged: detectBrandCompanyChanged(
          { brandFieldsProvided, brandId, applicationBrandName, companyId, isOtherCompany, applicationCompanyName },
          existing
        ),
      })
      if (!fcTypeResolution.ok) {
        return NextResponse.json({ error: fcTypeResolution.error }, { status: 400 })
      }

      save.application_email = companyEmail
      save.company_id = companyId
      save.application_company_name = isOtherCompany ? applicationCompanyName : null
      save.brand_id = brandFieldsProvided ? brandId : undefined
      save.application_brand_name = brandFieldsProvided ? applicationBrandName : undefined
      save.application_fc_type = fcTypeResolution.value
    }

    affiliationChanged = detectAffiliationChanged(save, existing)

    // 実値変更がない場合は所属情報を書き込まない（会社名の表記・企業認証状態・status を維持する）
    if (affiliationChanged) {
      affiliationPayload.company_name = companyName
      for (const column of TRACKED_AFFILIATION_COLUMNS) {
        if (save[column] !== undefined) affiliationPayload[column] = save[column]
      }
    }
  }

  // --- 更新内容の組み立て（許可した列だけ）---
  const payload: Record<string, unknown> = { ...affiliationPayload }
  if (newDepartment !== undefined && newDepartment !== existing.department) {
    payload.department = newDepartment
  }
  let newStatus = existing.status
  if (affiliationChanged) {
    // 企業認証のリセット。確認トークンの失効と所属変更の記録は DB トリガーが同じトランザクションで行う
    payload.company_email_verified_at = null
    payload.is_verified = false
    // active → pending（無所属化を含む）。pending・admin_hidden は維持（is_visible は変更しない）
    if (existing.status === 'active') {
      newStatus = 'pending'
      payload.status = 'pending'
    }
  }

  if (Object.keys(payload).length === 0) {
    return NextResponse.json({
      ok: true,
      updated: false,
      affiliationChanged: false,
      status: existing.status,
      needsEmailVerification: false,
      verificationState: verificationStateOf(current),
      profile: current,
      company_name: (existingData as unknown as Record<string, unknown>).company_name ?? null,
    })
  }

  // --- 楽観ロック: 取得時の status・7項目・所属詳細・会社メールの確認状態・is_verified を照合 ---
  // 会社メールの確認（confirm_company_email）や運営の操作が先に確定した場合、
  // ロック解放後の再評価で照合条件に一致せず 0 件になる（409）
  let updateQuery = admin
    .from('salesperson_profiles')
    .update(payload)
    .eq('id', existing.id)
    .eq('user_id', user.id)
    .eq('status', existing.status)
  for (const column of LOCK_TEXT_COLUMNS) {
    const value = existing[column]
    updateQuery = value == null ? updateQuery.is(column, null) : updateQuery.eq(column, value)
  }
  updateQuery = updateQuery.is('is_verified', existing.is_verified ?? null)

  const { data: updatedData, error: updateError } = await updateQuery
    .select(PROFILE_COLUMNS)
    .maybeSingle()
  if (updateError) {
    const { userMessage, logConstraint } = classifyConstraintError(updateError.message)
    console.error('[company-settings] update error', { code: updateError.code, constraint: logConstraint, phase: 'update' })
    if (updateError.code === '23514') {
      return NextResponse.json({ error: userMessage }, { status: 400 })
    }
    return NextResponse.json({ error: '更新に失敗しました' }, { status: 500 })
  }
  if (!updatedData) {
    return NextResponse.json({ error: CONFLICT_MESSAGE }, { status: 409 })
  }

  const updated = toSnapshot(updatedData as unknown as ProfileRow)
  const verificationState = verificationStateOf(updated)

  return NextResponse.json({
    ok: true,
    updated: true,
    affiliationChanged,
    status: newStatus,
    // 所属変更で企業認証がリセットされ、会社メールの確認が必要な場合だけ true（無所属・所属詳細のみの変更では false）
    needsEmailVerification: affiliationChanged && verificationState === 'email_unverified',
    verificationState,
    profile: updated,
    company_name: (updatedData as unknown as Record<string, unknown>).company_name ?? null,
  })
}

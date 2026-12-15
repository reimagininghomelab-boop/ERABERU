import { createServerClient } from '@supabase/ssr'
import { createClient } from '@supabase/supabase-js'
import { cookies } from 'next/headers'
import { NextRequest, NextResponse } from 'next/server'
import { validateKanaPair } from '@/lib/kana'
import {
  detectAffiliationChanged,
  detectBrandCompanyChanged,
  normalizeEmail,
  normalizeOptionalText,
  normalizeText,
  resolveFcType,
} from '@/lib/affiliationLogic'
import {
  classifyConstraintError,
  FC_DETERMINATION_ERRORS,
  resolveFcDetermination,
} from '@/lib/affiliationLogic.server'

const OTHER_COMPANY_ID = '__other__'

const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

function getServiceClient() {
  const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY
  if (!serviceKey) {
    console.error('[register-profile] SUPABASE_SERVICE_ROLE_KEY is not set in environment')
    return null
  }
  return createClient(process.env.NEXT_PUBLIC_SUPABASE_URL!, serviceKey, {
    auth: { persistSession: false },
  })
}

const ALLOWED_SPECIALTIES = [
  '資金計画の相談', '住宅ローンの相談', '土地探しからの家づくり', '土地の注意点整理',
  '間取り要望の整理', '家事動線・生活動線の相談', '収納計画の相談', '子育て世帯の住まい相談',
  '共働き世帯の住まい相談', '平屋の相談', '二世帯住宅の相談', '断熱・省エネ住宅の説明',
  '耐震性能の説明', '外観・内装デザインの相談', '設備・仕様選びの相談', '見積内容の説明',
  '契約前の不安整理', '他社比較中の判断整理', '打合せ内容の整理', '引渡し後のフォロー',
]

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
    return NextResponse.json({ error: 'このアカウントでは営業プロフィールを登録できません' }, { status: 403 })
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

  const {
    family_name,
    given_name,
    family_name_kana,
    given_name_kana,
    company_id: rawCompanyId,
    application_company_name,
    company_email,
    department,
    core_city,
    available_prefectures,
    qualifications,
    sales_styles,
    bio,
    specialties: rawSpecialties,
    brand_id: rawBrandId,
    application_brand_name: rawAppBrandName,
  } = body

  // --- affiliation_status の構文解析（bodyの値のみ。実効的な所属状態は既存プロフィール取得後に確定）---
  const affiliationStatusInBody = 'affiliation_status' in body
  let affiliationStatus: 'affiliated' | 'unaffiliated' | undefined
  if (affiliationStatusInBody) {
    const rawAffiliationStatus = body.affiliation_status
    if (typeof rawAffiliationStatus !== 'string') {
      return NextResponse.json({ error: '所属状態の値が不正です' }, { status: 400 })
    }
    const trimmedAffiliationStatus = rawAffiliationStatus.trim()
    if (trimmedAffiliationStatus !== 'affiliated' && trimmedAffiliationStatus !== 'unaffiliated') {
      return NextResponse.json({ error: '所属状態の値が不正です' }, { status: 400 })
    }
    affiliationStatus = trimmedAffiliationStatus
  }

  // fc_typeキー存在の記録（完全な検証は実効的な所属状態の確定後に行う）
  const fcTypeInBody = 'application_fc_type' in body

  // --- 所属状態に依存しない検証 ---
  const familyName = typeof family_name === 'string' ? family_name.trim() : ''
  const givenName = typeof given_name === 'string' ? given_name.trim() : ''
  if (!familyName || !givenName) {
    return NextResponse.json({ error: '姓と名は必須です' }, { status: 400 })
  }

  const kana = validateKanaPair(
    typeof family_name_kana === 'string' ? family_name_kana : '',
    typeof given_name_kana === 'string' ? given_name_kana : ''
  )
  if (kana.error) {
    return NextResponse.json({ error: kana.error }, { status: 400 })
  }

  const applicationCompanyName = normalizeText(application_company_name)

  const rawCompanyEmail = normalizeEmail(company_email)

  const prefectureList = Array.isArray(available_prefectures)
    ? available_prefectures.filter((v): v is string => typeof v === 'string')
    : []

  const qualificationList = Array.isArray(qualifications)
    ? qualifications.filter((v): v is string => typeof v === 'string')
    : []

  const specialtiesList = Array.isArray(rawSpecialties)
    ? rawSpecialties.filter((v): v is string => typeof v === 'string')
    : []
  if (specialtiesList.length > 5) {
    return NextResponse.json({ error: '得意分野は最大5つまで選択できます' }, { status: 400 })
  }
  const invalidSpecialty = specialtiesList.find((v) => !ALLOWED_SPECIALTIES.includes(v))
  if (invalidSpecialty) {
    return NextResponse.json({ error: '無効な得意分野が含まれています' }, { status: 400 })
  }

  const salesStyles: Record<string, number> =
    sales_styles !== null &&
    typeof sales_styles === 'object' &&
    !Array.isArray(sales_styles)
      ? (sales_styles as Record<string, number>)
      : {}

  // --- service_role クライアント（書き込み用）---
  // status / is_verified / user_id はリクエスト本文から受け取らず、
  // サーバー側の判定値とログイン中の user.id だけを使う。
  const admin = getServiceClient()
  if (!admin) {
    return NextResponse.json({ error: 'サーバー設定エラーが発生しました' }, { status: 500 })
  }

  // --- 既存プロフィール取得（実効的な所属状態の確定・ブランド解決・変更検知に使用）---
  const { data: existing, error: existingError } = await admin
    .from('salesperson_profiles')
    .select('id, status, application_email, company_id, application_company_name, brand_id, application_brand_name, affiliation_status, application_fc_type')
    .eq('user_id', user.id)
    .maybeSingle()
  if (existingError) {
    console.error('[register-profile] existing profile lookup error', { code: existingError.code, phase: 'lookup' })
    return NextResponse.json({ error: 'サーバーエラーが発生しました' }, { status: 500 })
  }

  // --- 実効的な所属状態の確定 ---
  const effectiveAffiliationStatus: 'affiliated' | 'unaffiliated' =
    affiliationStatusInBody
      ? affiliationStatus!
      : (existing?.affiliation_status as string | null) === 'unaffiliated'
        ? 'unaffiliated'
        : 'affiliated'
  const isUnaffiliated = effectiveAffiliationStatus === 'unaffiliated'

  // --- application_fc_type の完全な検証（実効的な所属状態に依存）---
  let fcTypeValue: 'non_fc' | 'fc' | undefined
  if (fcTypeInBody) {
    const rawFcType = body.application_fc_type
    if (isUnaffiliated) {
      if (rawFcType !== null && rawFcType !== undefined) {
        if (typeof rawFcType !== 'string') {
          return NextResponse.json({ error: 'FC区分の値が不正です' }, { status: 400 })
        }
        if (rawFcType.trim() !== '') {
          return NextResponse.json({ error: '無所属ではFC区分を指定できません' }, { status: 400 })
        }
      }
    } else {
      if (rawFcType === null || rawFcType === undefined) {
        return NextResponse.json({ error: 'FC区分の値が不正です' }, { status: 400 })
      }
      if (typeof rawFcType !== 'string') {
        return NextResponse.json({ error: 'FC区分の値が不正です' }, { status: 400 })
      }
      const trimmedFcType = rawFcType.trim()
      if (trimmedFcType !== 'non_fc' && trimmedFcType !== 'fc') {
        return NextResponse.json({ error: 'FC区分の値が不正です' }, { status: 400 })
      }
      fcTypeValue = trimmedFcType
    }
  }

  // --- 無所属時の所属情報拒否 ---
  if (isUnaffiliated) {
    const rejectIfPresent = (key: string): boolean => {
      if (!(key in body)) return false
      const v = body[key]
      if (v === null || v === undefined) return false
      if (typeof v === 'string' && v.trim() === '') return false
      return true
    }
    if (
      rejectIfPresent('company_id') ||
      rejectIfPresent('application_company_name') ||
      rejectIfPresent('brand_id') ||
      rejectIfPresent('application_brand_name') ||
      rejectIfPresent('company_email')
    ) {
      return NextResponse.json({ error: '無所属では所属情報を入力できません' }, { status: 400 })
    }
  }

  // --- 所属状態に依存するフィールドの確定 ---
  let companyEmail: string | null = null
  let isOtherCompany = false
  let companyId: string | null = null
  let companyName: string | null = null

  if (isUnaffiliated) {
    // 無所属: 法人・会社名・メールは設定しない（DB制約でcompany_name IS NULL）
  } else {
    companyEmail = rawCompanyEmail
    if (!EMAIL_PATTERN.test(companyEmail) || companyEmail.length > 254) {
      return NextResponse.json({ error: '会社メールアドレスを入力してください' }, { status: 400 })
    }

    isOtherCompany = rawCompanyId === OTHER_COMPANY_ID
    companyId = isOtherCompany
      ? null
      : typeof rawCompanyId === 'string'
        ? rawCompanyId
        : null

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
      const { data: company, error: companyError } = await supabase
        .from('companies')
        .select('id, name, domains')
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
  }

  // --- ブランド入力の解析と検証 ---
  const brandIdInBody = 'brand_id' in body
  const appBrandNameInBody = 'application_brand_name' in body

  let brandId: string | null = null
  if (!isUnaffiliated && brandIdInBody) {
    if (rawBrandId !== null && rawBrandId !== undefined && rawBrandId !== '') {
      if (typeof rawBrandId !== 'string' || !UUID_PATTERN.test(rawBrandId)) {
        return NextResponse.json({ error: '無効なブランドIDです' }, { status: 400 })
      }
      brandId = rawBrandId
    }
  }

  let applicationBrandName: string | null = null
  if (!isUnaffiliated && appBrandNameInBody) {
    applicationBrandName = normalizeOptionalText(rawAppBrandName)
  }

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

  const brandFieldsProvided = !isUnaffiliated && (brandIdInBody || appBrandNameInBody)

  // --- 実効的なブランド・法人の解決 ---
  const effectiveBrandId = brandFieldsProvided ? brandId : (existing?.brand_id as string | null) ?? null
  const effectiveAppBrandName = brandFieldsProvided ? applicationBrandName : (existing?.application_brand_name as string | null) ?? null

  // --- FC区分判定（登録済みブランド×登録済み法人は company_brands の組み合わせを検証）---
  const fcDeterminationResult = await resolveFcDetermination(admin, {
    isUnaffiliated,
    effectiveBrandId,
    effectiveAppBrandName,
    companyId,
    isOtherCompany,
  })
  if (!fcDeterminationResult.ok) {
    if (fcDeterminationResult.reason === 'unknown_relationship_type') {
      console.error('[register-profile] unknown relationship_type encountered', { phase: 'fc_determination' })
    }
    const { status, message } = FC_DETERMINATION_ERRORS[fcDeterminationResult.reason]
    return NextResponse.json({ error: message }, { status })
  }

  // --- FC区分の検証と解決 ---
  const isInsert = !existing?.id
  const fcTypeResolution = resolveFcType({
    isUnaffiliated,
    fcTypeInBody,
    fcTypeValue,
    determination: fcDeterminationResult.determination,
    isInsert,
    // UPDATE: D2分岐（ブランド・法人4項目の変更を確認）
    brandCompanyChanged: isInsert
      ? false
      : detectBrandCompanyChanged(
          { brandFieldsProvided, brandId, applicationBrandName, companyId, isOtherCompany, applicationCompanyName },
          existing
        ),
  })
  if (!fcTypeResolution.ok) {
    return NextResponse.json({ error: fcTypeResolution.error }, { status: 400 })
  }
  const resolvedFcType = fcTypeResolution.value

  // --- プロフィールデータ構築 ---
  const profileData: Record<string, unknown> = {
    family_name: familyName,
    given_name: givenName,
    family_name_kana: kana.family,
    given_name_kana: kana.given,
    company_name: companyName,
    company_id: companyId,
    application_company_name: isOtherCompany ? applicationCompanyName : null,
    application_email: companyEmail,
    department: normalizeOptionalText(department),
    core_city: (typeof core_city === 'string' ? core_city.trim() : null) || null,
    available_prefectures: prefectureList,
    qualifications: qualificationList,
    sales_styles: salesStyles,
    bio: (typeof bio === 'string' ? bio.trim() : null) || null,
    specialties: specialtiesList,
  }
  if (brandFieldsProvided) {
    profileData.brand_id = brandId
    profileData.application_brand_name = applicationBrandName
  }
  if (isUnaffiliated) {
    profileData.brand_id = null
    profileData.application_brand_name = null
    profileData.department = null
  }
  if (affiliationStatusInBody) {
    profileData.affiliation_status = affiliationStatus
  }
  if (resolvedFcType !== undefined) {
    profileData.application_fc_type = resolvedFcType
  }

  let registrationResult: string
  if (existing?.id) {
    // 既存ブランド設定済み営業のブランド消去拒否（無所属化は除く）
    const existingHasBrand = !!(existing.brand_id || existing.application_brand_name)
    if (!isUnaffiliated && existingHasBrand && brandFieldsProvided && !brandId && !applicationBrandName) {
      return NextResponse.json(
        { error: '設定済みのブランド情報を消去することはできません' },
        { status: 400 }
      )
    }

    // 追跡7項目の変更検知（実際のDB保存予定値 vs 既存の生値。undefined は保存しない項目）
    const affiliationChanged = detectAffiliationChanged(
      {
        application_email: companyEmail,
        company_id: companyId,
        application_company_name: isOtherCompany ? applicationCompanyName : null,
        brand_id: isUnaffiliated ? null : (brandFieldsProvided ? brandId : undefined),
        application_brand_name: isUnaffiliated ? null : (brandFieldsProvided ? applicationBrandName : undefined),
        affiliation_status: affiliationStatusInBody ? affiliationStatus : undefined,
        application_fc_type: resolvedFcType,
      },
      existing
    )

    const updatePayload = affiliationChanged
      ? { ...profileData, company_email_verified_at: null, is_verified: false }
      : profileData

    // 楽観ロック: pending限定 + 7項目の生値照合
    let updateQuery = admin
      .from('salesperson_profiles')
      .update(updatePayload)
      .eq('id', existing.id)
      .eq('user_id', user.id)
      .eq('status', 'pending')

    updateQuery = existing.application_email == null
      ? updateQuery.is('application_email', null)
      : updateQuery.eq('application_email', existing.application_email as string)
    updateQuery = existing.company_id == null
      ? updateQuery.is('company_id', null)
      : updateQuery.eq('company_id', existing.company_id as string)
    updateQuery = existing.application_company_name == null
      ? updateQuery.is('application_company_name', null)
      : updateQuery.eq('application_company_name', existing.application_company_name as string)
    updateQuery = existing.brand_id == null
      ? updateQuery.is('brand_id', null)
      : updateQuery.eq('brand_id', existing.brand_id as string)
    updateQuery = existing.application_brand_name == null
      ? updateQuery.is('application_brand_name', null)
      : updateQuery.eq('application_brand_name', existing.application_brand_name as string)
    updateQuery = existing.affiliation_status == null
      ? updateQuery.is('affiliation_status', null)
      : updateQuery.eq('affiliation_status', existing.affiliation_status as string)
    updateQuery = existing.application_fc_type == null
      ? updateQuery.is('application_fc_type', null)
      : updateQuery.eq('application_fc_type', existing.application_fc_type as string)

    const { data: updated, error: updateError } = await updateQuery
      .select('id, status')
      .maybeSingle()
    if (updateError) {
      const { userMessage, logConstraint } = classifyConstraintError(updateError.message)
      console.error('[register-profile] update error', { code: updateError.code, constraint: logConstraint, phase: 'update' })
      if (updateError.code === '23514') {
        return NextResponse.json({ error: userMessage }, { status: 400 })
      }
      return NextResponse.json({ error: '更新に失敗しました' }, { status: 500 })
    }
    if (!updated) {
      return NextResponse.json(
        { error: 'プロフィールの更新に失敗しました。所属情報または状態が変更された可能性があります。ページを再読み込みして再度お試しください' },
        { status: 409 }
      )
    }
    // トークン失効は DB トリガー invalidate_tokens_on_affiliation_change が
    // 同一トランザクション内で処理するため、API 側の明示的な失効は不要
    registrationResult = updated.status as string
  } else {
    // 新規登録
    if (!isUnaffiliated) {
      if (!brandId && !applicationBrandName) {
        return NextResponse.json(
          { error: 'ブランド情報は必須です。ブランドを選択するか、未登録ブランド名を入力してください' },
          { status: 400 }
        )
      }
      profileData.brand_id = brandId
      profileData.application_brand_name = applicationBrandName
    }

    const { error: insertError } = await admin
      .from('salesperson_profiles')
      .insert({ user_id: user.id, ...profileData, is_verified: false, status: 'pending' })
    if (insertError) {
      const { userMessage, logConstraint } = classifyConstraintError(insertError.message)
      console.error('[register-profile] insert error', { code: insertError.code, constraint: logConstraint, phase: 'insert' })
      if (insertError.code === '23514') {
        return NextResponse.json({ error: userMessage }, { status: 400 })
      }
      return NextResponse.json({ error: '登録に失敗しました' }, { status: 500 })
    }
    registrationResult = 'pending'
  }

  return NextResponse.json({ registrationResult, isVerified: false })
}

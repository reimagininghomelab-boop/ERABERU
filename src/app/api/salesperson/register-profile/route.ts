import { createServerClient } from '@supabase/ssr'
import { createClient } from '@supabase/supabase-js'
import { cookies } from 'next/headers'
import { NextRequest, NextResponse } from 'next/server'
import { validateKanaPair } from '@/lib/kana'

const OTHER_COMPANY_ID = '__other__'

// DB の CHECK 制約・姓名必須チェック（23514）に該当した場合の文言
const INPUT_ERROR_MESSAGE = '氏名・フリガナの入力内容を確認してください'

const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/

// salesperson_profiles への書き込み専用（サーバー内でのみ使用。キーをレスポンスに含めない）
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
  } = body

  const familyName = typeof family_name === 'string' ? family_name.trim() : ''
  const givenName = typeof given_name === 'string' ? given_name.trim() : ''
  if (!familyName || !givenName) {
    return NextResponse.json({ error: '姓と名は必須です' }, { status: 400 })
  }

  // フリガナは必須。DB トリガーと同じ規則で正規化・検証する（保存時の正規化・イニシャル生成は DB が行う）
  const kana = validateKanaPair(
    typeof family_name_kana === 'string' ? family_name_kana : '',
    typeof given_name_kana === 'string' ? given_name_kana : ''
  )
  if (kana.error) {
    return NextResponse.json({ error: kana.error }, { status: 400 })
  }

  const applicationCompanyName =
    typeof application_company_name === 'string' ? application_company_name.trim() : ''

  // 会社メールは本人の申告値（所有確認なし）。運営確認用に保存するだけで、公開判定には使わない
  const companyEmail = typeof company_email === 'string' ? company_email.trim().toLowerCase() : ''
  if (!EMAIL_PATTERN.test(companyEmail) || companyEmail.length > 254) {
    return NextResponse.json({ error: '会社メールアドレスを入力してください' }, { status: 400 })
  }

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

  const isOtherCompany = rawCompanyId === OTHER_COMPANY_ID
  const companyId = isOtherCompany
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

  let companyName = ''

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

  // 書き込みは service_role で行う。status / is_verified / user_id はリクエスト本文から受け取らず、
  // サーバー側の判定値とログイン中の user.id だけを使う。
  // TODO: authenticated から salesperson_profiles の INSERT と status/is_verified の UPDATE 権限を剥奪すること
  const admin = getServiceClient()
  if (!admin) {
    return NextResponse.json({ error: 'サーバー設定エラーが発生しました' }, { status: 500 })
  }

  // real_name / name_initials は送らない（DB トリガーが姓名・フリガナから設定する）
  const profileData = {
    family_name: familyName,
    given_name: givenName,
    family_name_kana: kana.family,
    given_name_kana: kana.given,
    company_name: companyName,
    company_id: companyId,
    application_company_name: isOtherCompany ? applicationCompanyName : null,
    application_email: companyEmail,
    department: (typeof department === 'string' ? department.trim() : null) || null,
    core_city: (typeof core_city === 'string' ? core_city.trim() : null) || null,
    available_prefectures: prefectureList,
    qualifications: qualificationList,
    sales_styles: salesStyles,
    bio: (typeof bio === 'string' ? bio.trim() : null) || null,
    specialties: specialtiesList,
  }

  const { data: existing, error: existingError } = await admin
    .from('salesperson_profiles')
    .select('id, status, application_email, company_id')
    .eq('user_id', user.id)
    .maybeSingle()
  if (existingError) {
    console.error('[register-profile] existing profile lookup error', { code: existingError.code, message: existingError.message })
    return NextResponse.json({ error: 'サーバーエラーが発生しました' }, { status: 500 })
  }

  let registrationResult: string
  if (existing?.id) {
    // 既存プロフィールの再送信では status を変更しない（運営が pending にした営業が自分で active に戻せないようにする）
    // 再送信は運営確認待ち（pending）の場合のみ受け付ける。active / suspended / rejected の会社情報を
    // このAPIで書き換えられないよう、確認と更新の間に status が変わった場合も含めて UPDATE 文自体に条件を付ける
    // 会社メールか所属会社が変わったら、会社メールの確認とドメイン一致を取り消す
    const companyEmailChanged =
      (existing.application_email ?? '').trim().toLowerCase() !== companyEmail ||
      existing.company_id !== companyId
    const { data: updated, error } = await admin
      .from('salesperson_profiles')
      .update(companyEmailChanged
        ? { ...profileData, company_email_verified_at: null, is_verified: false }
        : profileData)
      .eq('id', existing.id)
      .eq('user_id', user.id)
      .eq('status', 'pending')
      .select('id, status')
      .maybeSingle()
    if (error) {
      console.error('[register-profile] update error', { code: error.code, message: error.message })
      if (error.code === '23514') {
        return NextResponse.json({ error: INPUT_ERROR_MESSAGE }, { status: 400 })
      }
      return NextResponse.json({ error: '更新に失敗しました' }, { status: 500 })
    }
    if (!updated) {
      return NextResponse.json(
        { error: '登録済みのプロフィールはこの画面から変更できません。プロフィールの編集はダッシュボードから行ってください' },
        { status: 409 }
      )
    }
    if (companyEmailChanged) {
      // 変更前の会社メールに送った未使用のトークンを失効させる（確認時にも保存済みの会社メールと照合する）
      const { error: invalidateError } = await admin
        .from('company_email_verifications')
        .update({ invalidated_at: new Date().toISOString() })
        .eq('salesperson_id', existing.id)
        .is('used_at', null)
        .is('invalidated_at', null)
      if (invalidateError) {
        console.error('[register-profile] verification invalidate error', { code: invalidateError.code })
      }
    }
    registrationResult = updated.status as string
  } else {
    // 新規登録は常に運営確認待ち。会社メールの確認後に、所属会社の登録ドメインと一致すれば自動で公開される
    const { error } = await admin
      .from('salesperson_profiles')
      .insert({ user_id: user.id, ...profileData, is_verified: false, status: 'pending' })
    if (error) {
      console.error('[register-profile] insert error', { code: error.code, message: error.message })
      if (error.code === '23514') {
        return NextResponse.json({ error: INPUT_ERROR_MESSAGE }, { status: 400 })
      }
      return NextResponse.json({ error: '登録に失敗しました' }, { status: 500 })
    }
    registrationResult = 'pending'
  }

  return NextResponse.json({ registrationResult, isVerified: false })
}

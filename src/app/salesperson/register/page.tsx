'use client'
import { useCallback, useEffect, useState } from 'react'
import Link from 'next/link'
import { useRouter } from 'next/navigation'
import { createClient } from '@/lib/supabase'
import Header from '@/components/Header'
import { normalizeKana, validateKanaPair } from '@/lib/kana'

const PREFECTURES = [
  '北海道', '青森県', '岩手県', '宮城県', '秋田県', '山形県', '福島県',
  '茨城県', '栃木県', '群馬県', '埼玉県', '千葉県', '東京都', '神奈川県',
  '新潟県', '富山県', '石川県', '福井県', '山梨県', '長野県', '岐阜県',
  '静岡県', '愛知県', '三重県', '滋賀県', '京都府', '大阪府', '兵庫県',
  '奈良県', '和歌山県', '鳥取県', '島根県', '岡山県', '広島県', '山口県',
  '徳島県', '香川県', '愛媛県', '高知県', '福岡県', '佐賀県', '長崎県',
  '熊本県', '大分県', '宮崎県', '鹿児島県', '沖縄県',
]

const QUALIFICATION_OPTIONS = [
  '宅地建物取引士', 'ファイナンシャルプランナー（FP）', '住宅ローンアドバイザー',
  '不動産コンサルティングマスター', 'マンション管理士', '建築士（一級・二級）',
  'インテリアコーディネーター', 'リフォームスタイリスト',
]

const SPECIALTY_OPTIONS = [
  '資金計画の相談', '住宅ローンの相談', '土地探しからの家づくり', '土地の注意点整理',
  '間取り要望の整理', '家事動線・生活動線の相談', '収納計画の相談', '子育て世帯の住まい相談',
  '共働き世帯の住まい相談', '平屋の相談', '二世帯住宅の相談', '断熱・省エネ住宅の説明',
  '耐震性能の説明', '外観・内装デザインの相談', '設備・仕様選びの相談', '見積内容の説明',
  '契約前の不安整理', '他社比較中の判断整理', '打合せ内容の整理', '引渡し後のフォロー',
]

const MAX_SPECIALTIES = 5

const SALES_STYLE_AXES = [
  { key: 'listening_proposing', left: '傾聴型', right: '提案型' },
  { key: 'numbers_feeling', left: '数字で説明', right: '感覚で説明' },
]

const OTHER_COMPANY_ID = '__other__'

const DUPLICATE_ACCOUNT_NOTICE = '同じメールアドレスで複数のアカウントを作成することはできません。'

const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/

type Company = { id: string; name: string; domains: string[] }

// 会社メール確認後の公開経路の見込み（画面上の案内用。最終的な公開状態は確認時のサーバー判定で決まる）
//   auto: 会社メールのドメインが所属会社の登録ドメインに含まれる / review: 含まれない
//   other: 「その他の会社」で登録 / unknown: 会社情報を取得できず判定できない
type PublishOutlook = 'auto' | 'review' | 'other' | 'unknown'

// 確認メールの送信結果。sent 以外では「送りました」と表示しない
type CompanyEmailNotice = { kind: 'sent' | 'failed' | 'alreadyVerified'; message: string }

type UserMetadata = {
  selected_company_id?: string
  application_company_name?: string
  company_email?: string
}

export default function SalespersonRegisterPage() {
  const router = useRouter()
  const [companies, setCompanies] = useState<Company[]>([])
  const [step, setStep] = useState<1 | 2 | 'email_sent'>(1)
  const [initializing, setInitializing] = useState(true)
  const [accountNotAllowed, setAccountNotAllowed] = useState(false)
  const [emailLinkLoginFailed, setEmailLinkLoginFailed] = useState(false)
  const [registrationResult, setRegistrationResult] = useState<string | null>(null)
  const [publishOutlook, setPublishOutlook] = useState<PublishOutlook>('unknown')

  // Step 1
  const [selectedCompanyId, setSelectedCompanyId] = useState('')
  const [companyNameInput, setCompanyNameInput] = useState('')
  const [email, setEmail] = useState('')
  // 所属会社の確認用。ログイン用メール（email）とは別に保存し、所有確認はしていないため公開判定には使わない
  const [companyEmail, setCompanyEmail] = useState('')
  const [password, setPassword] = useState('')
  const [step1Loading, setStep1Loading] = useState(false)
  const [step1Error, setStep1Error] = useState('')
  // OTP認証（email_sent状態）
  const [otpCode, setOtpCode] = useState('')
  const [verifyingOtp, setVerifyingOtp] = useState(false)
  const [otpError, setOtpError] = useState('')
  const [resendCountdown, setResendCountdown] = useState(0)

  // Step 2
  const [familyName, setFamilyName] = useState('')
  const [givenName, setGivenName] = useState('')
  const [familyNameKana, setFamilyNameKana] = useState('')
  const [givenNameKana, setGivenNameKana] = useState('')
  // pending 再送信時の保存済み姓名（姓名変更の判定基準）。新規登録では null
  const [savedNames, setSavedNames] = useState<{ family: string; given: string } | null>(null)
  // 再確認した時点の「姓|名|セイ|メイ」。その後いずれかを編集すると一致しなくなり未確認に戻る
  const [kanaConfirmedKey, setKanaConfirmedKey] = useState<string | null>(null)
  const [department, setDepartment] = useState('')
  const [coreCity, setCoreCity] = useState('')
  const [availablePrefectures, setAvailablePrefectures] = useState<string[]>([])
  const [qualifications, setQualifications] = useState<string[]>([])
  const [specialties, setSpecialties] = useState<string[]>([])
  const [specialtiesError, setSpecialtiesError] = useState('')
  const [salesStyles, setSalesStyles] = useState<Record<string, number>>({
    listening_proposing: 3,
    numbers_feeling: 3,
  })
  const [bio, setBio] = useState('')
  const [step2Loading, setStep2Loading] = useState(false)
  const [step2Error, setStep2Error] = useState('')
  const [done, setDone] = useState(false)
  // プロフィール保存後の会社メール確認メールの送信結果
  const [companyEmailNotice, setCompanyEmailNotice] = useState<CompanyEmailNotice | null>(null)

  const checkSession = useCallback(async (userId: string, appMetadata?: { account_type?: string }, userMetadata?: UserMetadata) => {
    const supabase = createClient()

    const { data: profile } = await supabase
      .from('salesperson_profiles')
      .select('id, status, company_id, application_company_name, application_email, family_name, given_name, family_name_kana, given_name_kana, department, core_city, available_prefectures, qualifications, specialties, sales_styles, bio')
      .eq('user_id', userId)
      .maybeSingle()

    // 登録フォームは新規登録者と承認待ち（pending）の再送信のみ。それ以外の既存プロフィールはダッシュボードへ
    if (profile && profile.status !== 'pending') {
      router.replace('/salesperson/dashboard')
      return
    }

    // app_metadata.account_type が 'salesperson' でないアカウントは登録画面に進めない。
    // プロフィールの有無にかかわらずチェックする（既存プロフィールによる免除は禁止）。
    if (appMetadata?.account_type !== 'salesperson') {
      setAccountNotAllowed(true)
      setInitializing(false)
      return
    }

    // pending中は既存データをフォームに復元（プロフィール再編集可）
    let restoredCompanyFromDb = false
    if (profile) {
      if (profile.family_name) setFamilyName(profile.family_name as string)
      if (profile.given_name) setGivenName(profile.given_name as string)
      if (profile.family_name_kana) setFamilyNameKana(profile.family_name_kana as string)
      if (profile.given_name_kana) setGivenNameKana(profile.given_name_kana as string)
      setSavedNames({ family: (profile.family_name as string) ?? '', given: (profile.given_name as string) ?? '' })
      if (profile.department) setDepartment(profile.department as string)
      if (profile.core_city) setCoreCity(profile.core_city as string)
      if (profile.available_prefectures) setAvailablePrefectures(profile.available_prefectures as string[])
      if (profile.qualifications) setQualifications(profile.qualifications as string[])
      if (profile.specialties) setSpecialties(profile.specialties as string[])
      if (profile.sales_styles) setSalesStyles(profile.sales_styles as Record<string, number>)
      if (profile.bio) setBio(profile.bio as string)
      if (profile.application_email) setCompanyEmail(profile.application_email as string)

      // 会社情報の復元: DB最優先
      if (profile.company_id) {
        setSelectedCompanyId(profile.company_id as string)
        restoredCompanyFromDb = true
      } else if (profile.application_company_name) {
        setSelectedCompanyId(OTHER_COMPANY_ID)
        setCompanyNameInput(profile.application_company_name as string)
        restoredCompanyFromDb = true
      }
    }

    // DBに会社情報がない場合は user_metadata → localStorage の順でフォールバック
    // TODO: メールリンクを別端末で開くと localStorage からは復元できない。
    // 将来的には pending レコードの company_id / application_company_name から一本化する。
    if (!restoredCompanyFromDb) {
      const companyId =
        userMetadata?.selected_company_id ??
        localStorage.getItem('pending_company_id') ??
        ''
      const companyName =
        userMetadata?.application_company_name ??
        localStorage.getItem('pending_company_name') ??
        ''
      if (companyId) setSelectedCompanyId(companyId)
      if (companyName) setCompanyNameInput(companyName)
    }
    if (!profile?.application_email && userMetadata?.company_email) setCompanyEmail(userMetadata.company_email)

    localStorage.removeItem('pending_company_id')
    localStorage.removeItem('pending_company_name')

    setStep(2)
    setInitializing(false)
  }, [router])

  useEffect(() => {
    // 確認メールのリンクから戻ったか（ログイン処理で URL から消える前に判定する）
    const fromEmailLink = /[?&#](code|error|error_code)=/.test(window.location.search + window.location.hash)
    const supabase = createClient()

    supabase.from('companies').select('id, name, domains').order('name').then(({ data }) => {
      if (data) setCompanies(data as Company[])
    })

    const { data: { subscription } } = supabase.auth.onAuthStateChange((_event, session) => {
      if (session?.user) {
        sessionStorage.removeItem('salesperson_otp_email')
        const appMeta = session.user.app_metadata as { account_type?: string } | undefined
        const userMeta = session.user.user_metadata as UserMetadata | undefined
        checkSession(session.user.id, appMeta, userMeta)
      } else {
        // リンクを別のブラウザで開いた・リンクが使用済みなどで、リンクからログインできなかった
        if (fromEmailLink) {
          setEmailLinkLoginFailed(true)
        } else {
          // ページリロード後のOTP入力状態を復元
          const savedEmail = sessionStorage.getItem('salesperson_otp_email')
          if (savedEmail) {
            setEmail(savedEmail)
            setStep('email_sent')
          }
        }
        setInitializing(false)
      }
    })

    return () => subscription.unsubscribe()
  }, [checkSession])

  // selectedCompany は導出値として計算（useState不要）
  const selectedCompany = companies.find((c) => c.id === selectedCompanyId) ?? null
  const isOtherCompany = selectedCompanyId === OTHER_COMPANY_ID

  // pending 再送信で保存済みの姓名から変更された場合のみ、フリガナの再確認を求める
  const nameChanged =
    savedNames !== null &&
    (familyName.trim() !== savedNames.family || givenName.trim() !== savedNames.given)
  const kanaKey = `${familyName.trim()}|${givenName.trim()}|${normalizeKana(familyNameKana)}|${normalizeKana(givenNameKana)}`
  const kanaConfirmed = kanaConfirmedKey === kanaKey

  const togglePrefecture = (pref: string) => {
    setAvailablePrefectures(
      availablePrefectures.includes(pref)
        ? availablePrefectures.filter((x) => x !== pref)
        : [...availablePrefectures, pref]
    )
  }

  const toggleQualification = (item: string) => {
    setQualifications(
      qualifications.includes(item)
        ? qualifications.filter((x) => x !== item)
        : [...qualifications, item]
    )
  }

  const toggleSpecialty = (item: string) => {
    setSpecialtiesError('')
    if (specialties.includes(item)) {
      setSpecialties(specialties.filter((x) => x !== item))
    } else if (specialties.length >= MAX_SPECIALTIES) {
      setSpecialtiesError(`得意分野は最大${MAX_SPECIALTIES}つまで選択できます。`)
    } else {
      setSpecialties([...specialties, item])
    }
  }

  const handleAccountSubmit = async () => {
    setStep1Error('')
    if (!selectedCompanyId) { setStep1Error('会社を選択してください'); return }
    if (isOtherCompany && !companyNameInput.trim()) { setStep1Error('会社名を入力してください'); return }
    if (!email || !password) { setStep1Error('ログイン用メールアドレスとパスワードを入力してください'); return }
    if (!EMAIL_PATTERN.test(companyEmail.trim())) { setStep1Error('会社メールアドレスを入力してください'); return }
    if (password.length < 6) { setStep1Error('パスワードは6文字以上で入力してください'); return }

    setStep1Loading(true)
    try {
      const res = await fetch('/api/salesperson/signup', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          email,
          password,
          company_id: selectedCompanyId,
          application_company_name: isOtherCompany ? companyNameInput.trim() : '',
          company_email: companyEmail.trim().toLowerCase(),
        }),
      })

      const data = await res.json() as { accepted?: boolean; error?: string }
      if (!res.ok) {
        setStep1Error(data.error ?? 'アカウント作成に失敗しました')
        setStep1Loading(false)
        return
      }

      // 同端末・同ブラウザ用のフォールバック
      localStorage.setItem('pending_company_id', selectedCompanyId)
      if (isOtherCompany) localStorage.setItem('pending_company_name', companyNameInput.trim())

      sessionStorage.setItem('salesperson_otp_email', email)
      setResendCountdown(60)
      setStep1Loading(false)
      setStep('email_sent')
    } catch {
      setStep1Error('通信に失敗しました。時間をおいて再度お試しください。')
      setStep1Loading(false)
    }
  }

  // OTPカウントダウンタイマー
  useEffect(() => {
    if (resendCountdown <= 0) return
    const timer = setTimeout(() => setResendCountdown(c => c - 1), 1000)
    return () => clearTimeout(timer)
  }, [resendCountdown])

  const handleVerifyOtp = async () => {
    if (otpCode.length < 8) return
    setVerifyingOtp(true)
    setOtpError('')
    const supabase = createClient()
    const { error } = await supabase.auth.verifyOtp({ email, token: otpCode, type: 'email' })
    if (error) {
      setOtpError('認証コードが正しくないか、有効期限が切れています。再送してお試しください。')
      setVerifyingOtp(false)
      return
    }
    // 成功時: onAuthStateChange が SIGNED_IN を受け取り checkSession へ遷移する
    // sessionStorage は onAuthStateChange 側で削除する
  }

  const handleResendOtp = async () => {
    if (!password) {
      setOtpError('再送するには最初の画面に戻って再度入力してください。')
      return
    }
    setOtpCode('')
    setOtpError('')
    setResendCountdown(60)
    try {
      const res = await fetch('/api/salesperson/signup', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          email,
          password,
          company_id: selectedCompanyId,
          application_company_name: isOtherCompany ? companyNameInput.trim() : '',
          company_email: companyEmail.trim().toLowerCase(),
        }),
      })
      const data = await res.json() as { accepted?: boolean; error?: string }
      if (!res.ok) {
        setOtpError(data.error ?? '再送に失敗しました')
        setResendCountdown(0)
      }
    } catch {
      setOtpError('通信に失敗しました。')
      setResendCountdown(0)
    }
  }

  const handleProfileSubmit = async () => {
    setStep2Error('')
    if (!familyName.trim() || !givenName.trim()) { setStep2Error('姓と名を入力してください'); return }
    const kana = validateKanaPair(familyNameKana, givenNameKana)
    setFamilyNameKana(kana.family)
    setGivenNameKana(kana.given)
    if (kana.error) { setStep2Error(kana.error); return }
    if (nameChanged && !kanaConfirmed) { setStep2Error('氏名を変更した場合は、フリガナを確認してチェックを入れてください'); return }
    if (!selectedCompanyId) { setStep2Error('会社情報が取得できませんでした。ページを再読み込みしてください。'); return }
    if (!EMAIL_PATTERN.test(companyEmail.trim())) { setStep2Error('会社メールアドレスを入力してください'); return }

    setStep2Loading(true)

    try {
      const res = await fetch('/api/salesperson/register-profile', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          family_name: familyName,
          given_name: givenName,
          family_name_kana: kana.family,
          given_name_kana: kana.given,
          company_id: selectedCompanyId,
          application_company_name: isOtherCompany ? companyNameInput : null,
          company_email: companyEmail,
          department: department || null,
          core_city: coreCity || null,
          available_prefectures: availablePrefectures,
          qualifications,
          specialties,
          sales_styles: salesStyles,
          bio: bio || null,
        }),
      })

      const data = await res.json() as { registrationResult?: string; isVerified?: boolean; error?: string }

      if (!res.ok) {
        setStep2Error(data.error ?? '登録に失敗しました')
        setStep2Loading(false)
        return
      }

      setRegistrationResult(data.registrationResult ?? null)
      // 公開経路の見込み。確認時のサーバー判定（confirm_company_email）と同じく、
      // 小文字にした会社メールのドメインが登録ドメインに完全一致するかで判定する
      const emailDomain = companyEmail.trim().toLowerCase().split('@')[1] ?? ''
      setPublishOutlook(
        isOtherCompany ? 'other'
        : !selectedCompany || !Array.isArray(selectedCompany.domains) || !emailDomain ? 'unknown'
        : selectedCompany.domains.includes(emailDomain) ? 'auto'
        : 'review'
      )

      // 会社メールに確認メールを送る。送れなかった場合は成功と案内せず、ダッシュボードからの再送を案内する
      // 409 は「会社メールアドレスは確認済み」（pending の再送信で、確認後にドメイン不一致だった場合）
      try {
        const sendRes = await fetch('/api/salesperson/company-email/send', { method: 'POST' })
        const sendData = await sendRes.json() as { ok?: boolean; error?: string }
        if (sendRes.ok && sendData.ok) {
          setCompanyEmailNotice({ kind: 'sent', message: `${companyEmail.trim()} に確認メールを送りました。` })
        } else if (sendRes.status === 409) {
          setCompanyEmailNotice({ kind: 'alreadyVerified', message: '会社メールアドレスは確認済みです。' })
        } else {
          setCompanyEmailNotice({ kind: 'failed', message: sendData.error ?? '確認メールを送信できませんでした。' })
        }
      } catch {
        setCompanyEmailNotice({ kind: 'failed', message: '確認メールを送信できませんでした。' })
      }
      setDone(true)
    } catch {
      setStep2Error('通信に失敗しました。時間をおいて再度お試しください。')
    }

    setStep2Loading(false)
  }

  if (initializing) {
    return (
      <div className="min-h-screen bg-stone-100 flex items-center justify-center text-sm text-stone-400">
        確認中...
      </div>
    )
  }

  if (accountNotAllowed) {
    return (
      <main className="min-h-screen bg-stone-100">
        <Header />
        <div className="max-w-xl mx-auto px-6 py-16 text-center">
          <div className="bg-white rounded-2xl shadow-sm p-10">
            <h2 className="text-lg font-bold text-stone-800 mb-3">このアカウントでは営業担当者として登録できません</h2>
            <p className="text-stone-500 text-sm leading-relaxed">{DUPLICATE_ACCOUNT_NOTICE}</p>
          </div>
        </div>
      </main>
    )
  }

  if (done) {
    return (
      <main className="min-h-screen bg-stone-100">
        <Header />
        <div className="max-w-xl mx-auto px-6 py-16 text-center">
          <div className="bg-white rounded-2xl shadow-sm p-10">
            <div className="text-4xl mb-4">✅</div>
            <h2 className="text-xl font-bold text-stone-800 mb-3">プロフィールを登録しました</h2>
            {/* 登録 API は常に pending を返す。それ以外が返った場合は見込みを出さず、ダッシュボードの表示に従わせる */}
            {registrationResult === 'pending' ? (
              <div className="text-left mb-6 space-y-3">
                {companyEmailNotice?.kind === 'alreadyVerified' ? (
                  <div className="px-4 py-3 rounded-xl border bg-blue-50 border-blue-200 text-blue-700 text-sm leading-relaxed">
                    <p className="font-semibold">{companyEmailNotice.message}</p>
                    <p className="mt-1">運営が所属を確認してから公開します。公開までお待ちください。</p>
                  </div>
                ) : (
                  <>
                    <div className="px-4 py-3 rounded-xl border bg-orange-50 border-orange-200 text-sm leading-relaxed">
                      <p className="font-semibold text-orange-700 mb-1">次に行うこと：会社メールアドレスの確認</p>
                      {companyEmailNotice?.kind === 'sent' ? (
                        <p className="text-stone-700">
                          {companyEmailNotice.message}メール内のリンクを開き、「会社メールアドレスを確認する」ボタンを押してください（有効期限24時間）。
                        </p>
                      ) : (
                        <>
                          <p className="text-amber-700">{companyEmailNotice?.message ?? '確認メールを送信できませんでした。'}</p>
                          <p className="text-stone-700 mt-1">ダッシュボードの「確認メールを再送する」から再送してください。</p>
                        </>
                      )}
                    </div>
                    <p className="text-stone-600 text-sm leading-relaxed">
                      {publishOutlook === 'auto'
                        ? '会社メールアドレスのドメインが所属会社の登録ドメインと一致する見込みです。確認が完了すると、プロフィールが自動で公開されます。'
                        : publishOutlook === 'review'
                          ? '会社メールアドレスのドメインが所属会社の登録ドメインと一致しないため、確認の完了後に運営が所属を確認してから公開します。'
                          : publishOutlook === 'other'
                            ? '「その他の会社」で登録されたため、会社メールアドレスの確認後に運営が所属を確認してから公開します。'
                            : '確認の完了後、所属会社の登録ドメインと一致すれば自動で公開され、一致しない場合は運営の確認後に公開されます。'}
                    </p>
                  </>
                )}
                <p className="text-stone-400 text-xs leading-relaxed">
                  公開状態は会社メールアドレスの確認時に確定します。最新の状況はダッシュボードでご確認ください。
                </p>
              </div>
            ) : (
              <div className="text-left mb-6 space-y-3">
                {companyEmailNotice && (
                  <p className={`text-sm leading-relaxed px-4 py-3 rounded-xl border ${companyEmailNotice.kind === 'failed' ? 'bg-amber-50 border-amber-200 text-amber-700' : 'bg-green-50 border-green-200 text-green-700'}`}>
                    {companyEmailNotice.message}
                  </p>
                )}
                <p className="text-stone-500 text-sm leading-relaxed">現在の公開状況はダッシュボードでご確認ください。</p>
              </div>
            )}
            <Link href="/salesperson/dashboard" className="inline-block bg-orange-500 hover:bg-orange-600 text-white font-bold px-6 py-3 rounded-xl transition text-sm">
              ダッシュボードへ
            </Link>
          </div>
        </div>
      </main>
    )
  }

  return (
    <main className="min-h-screen bg-stone-100">
      <Header />
      <div className="max-w-2xl mx-auto px-6 py-10">
        <div className="mb-6">
          <h1 className="text-2xl font-bold text-stone-800">営業マンとして登録する</h1>
          <p className="text-stone-500 text-sm mt-1">メールアドレスで登録してください。</p>
          {step !== 'email_sent' && (
            <div className="flex items-center gap-2 mt-4">
              <span className={`text-xs font-bold px-3 py-1 rounded-full ${step === 1 ? 'bg-orange-500 text-white' : 'bg-green-100 text-green-600'}`}>
                1. アカウント作成
              </span>
              <span className="text-stone-300 text-xs">→</span>
              <span className={`text-xs font-bold px-3 py-1 rounded-full ${step === 2 ? 'bg-orange-500 text-white' : 'bg-stone-200 text-stone-400'}`}>
                2. プロフィール入力
              </span>
            </div>
          )}
        </div>

        {/* 確認メールのリンクからログインできなかった場合 */}
        {step === 1 && emailLinkLoginFailed && (
          <div className="bg-white rounded-2xl shadow-sm p-8 text-center">
            <h2 className="text-lg font-bold text-stone-800 mb-2">確認リンクからログインできませんでした</h2>
            <p className="text-stone-500 text-sm leading-relaxed mb-6">
              メールアドレスの確認が完了している場合は、登録したメールアドレスとパスワードでログインして、プロフィール入力を続けられます。
            </p>
            <Link
              href="/auth/login?redirect=/salesperson/register"
              className="inline-block bg-orange-500 hover:bg-orange-600 text-white font-bold px-6 py-3 rounded-xl transition text-sm"
            >
              ログインして続ける
            </Link>
          </div>
        )}

        {/* Step 1 */}
        {step === 1 && !emailLinkLoginFailed && (
          <div className="bg-white rounded-2xl shadow-sm p-6">
            <h2 className="font-bold text-stone-700 mb-4">アカウント情報</h2>
            <div className="space-y-3">
              <div>
                <label className="block text-xs font-medium text-stone-500 mb-1">所属会社 <span className="text-red-400">*</span></label>
                <select
                  value={selectedCompanyId}
                  onChange={(e) => setSelectedCompanyId(e.target.value)}
                  className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 focus:outline-none focus:ring-2 focus:ring-orange-300 bg-white"
                >
                  <option value="">会社を選択してください</option>
                  {companies.map((c) => (
                    <option key={c.id} value={c.id}>{c.name}</option>
                  ))}
                  <option value={OTHER_COMPANY_ID}>その他・未登録会社</option>
                </select>
              </div>

              {isOtherCompany && (
                <div>
                  <label className="block text-xs font-medium text-stone-500 mb-1">会社名 <span className="text-red-400">*</span></label>
                  <input
                    type="text"
                    value={companyNameInput}
                    onChange={(e) => setCompanyNameInput(e.target.value)}
                    placeholder="例: ○○工務店、△△ホーム"
                    className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 focus:outline-none focus:ring-2 focus:ring-orange-300"
                  />
                  <p className="text-xs text-stone-400 mt-1">一覧にない会社・工務店も申請できます。確認後に公開されます。</p>
                </div>
              )}

              <div>
                <label className="block text-xs font-medium text-stone-500 mb-1">ログイン用メールアドレス <span className="text-red-400">*</span></label>
                <input
                  type="email"
                  value={email}
                  onChange={(e) => setEmail(e.target.value)}
                  placeholder="example@gmail.com"
                  className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 focus:outline-none focus:ring-2 focus:ring-orange-300"
                />
                <p className="text-xs text-stone-400 mt-1">個人メールアドレスを推奨します。転職後も利用できるアドレスをおすすめします。</p>
                <p className="text-xs text-stone-500 mt-1">{DUPLICATE_ACCOUNT_NOTICE}</p>
              </div>
              <div>
                <label className="block text-xs font-medium text-stone-500 mb-1">会社メールアドレス <span className="text-red-400">*</span></label>
                <input
                  type="email"
                  value={companyEmail}
                  onChange={(e) => setCompanyEmail(e.target.value)}
                  placeholder="example@company.co.jp"
                  className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 focus:outline-none focus:ring-2 focus:ring-orange-300"
                />
                <p className="text-xs text-stone-400 mt-1">所属会社の確認に使用します。ログイン用メールと同じアドレスでも登録できます。</p>
              </div>
              <div>
                <label className="block text-xs font-medium text-stone-500 mb-1">パスワード <span className="text-red-400">*</span></label>
                <input
                  type="password"
                  value={password}
                  onChange={(e) => setPassword(e.target.value)}
                  placeholder="6文字以上"
                  className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 focus:outline-none focus:ring-2 focus:ring-orange-300"
                />
              </div>
            </div>
            {step1Error && <p className="text-sm text-red-500 mt-3">{step1Error}</p>}
            <button
              onClick={handleAccountSubmit}
              disabled={step1Loading}
              className="w-full mt-5 bg-orange-500 hover:bg-orange-600 disabled:bg-orange-300 text-white font-bold py-4 rounded-2xl transition-colors text-sm"
            >
              {step1Loading ? '処理中...' : '確認メールを送る'}
            </button>
            <p className="text-center text-xs text-stone-400 mt-4">
              すでにアカウントをお持ちの方は<Link href="/auth/login" className="text-orange-500 underline ml-1">こちら</Link>
            </p>
          </div>
        )}

        {/* メール確認待ち: OTP入力 */}
        {step === 'email_sent' && (
          <div className="bg-white rounded-2xl shadow-sm p-8 space-y-5">
            <div className="text-center">
              <div className="text-4xl mb-3">📧</div>
              <h2 className="text-lg font-bold text-stone-800 mb-1">認証コードを入力してください</h2>
              <p className="text-stone-500 text-sm leading-relaxed">
                <span className="font-medium text-stone-700">{email}</span><br />
                に8桁の認証コードを記載したメールを送りました。
              </p>
            </div>
            <div className="space-y-2">
              <label className="block text-xs font-medium text-stone-500">認証コード（8桁）</label>
              <input
                type="text"
                inputMode="numeric"
                autoComplete="one-time-code"
                value={otpCode}
                onChange={(e) => {
                  setOtpCode(e.target.value.replace(/\D/g, '').slice(0, 8))
                  setOtpError('')
                }}
                placeholder="00000000"
                maxLength={8}
                className="w-full border border-stone-200 rounded-xl px-4 py-3 text-center text-xl tracking-[0.3em] text-gray-800 focus:outline-none focus:ring-2 focus:ring-orange-300"
                disabled={verifyingOtp}
              />
            </div>
            {otpError && <p className="text-sm text-red-500">{otpError}</p>}
            <button
              onClick={handleVerifyOtp}
              disabled={verifyingOtp || otpCode.length < 8}
              className="w-full bg-orange-500 hover:bg-orange-600 disabled:bg-orange-300 text-white font-bold py-4 rounded-2xl transition-colors text-sm"
            >
              {verifyingOtp ? '認証中...' : 'メールアドレスを認証する'}
            </button>
            <div className="text-center space-y-2">
              {resendCountdown > 0 ? (
                <p className="text-xs text-stone-400">{resendCountdown}秒後に再送できます</p>
              ) : (
                <button
                  onClick={handleResendOtp}
                  disabled={verifyingOtp}
                  className="text-xs text-orange-500 hover:text-orange-600 underline disabled:opacity-50"
                >
                  認証コードを再送する
                </button>
              )}
              <button
                onClick={() => {
                  setStep(1)
                  setOtpCode('')
                  setOtpError('')
                  setResendCountdown(0)
                  sessionStorage.removeItem('salesperson_otp_email')
                }}
                className="block w-full text-center text-xs text-stone-400 hover:text-stone-600"
              >
                メールアドレスを変更する
              </button>
            </div>
            <p className="text-xs text-stone-400 text-center">認証コードは60分間有効です。メールが届かない場合は迷惑メールフォルダをご確認ください。</p>
          </div>
        )}

        {/* Step 2 */}
        {step === 2 && (
          <div className="space-y-4">
            <div className="bg-white rounded-2xl shadow-sm p-6">
              <div className="mb-5 px-4 py-3 bg-green-50 border border-green-200 rounded-xl">
                <p className="text-sm text-green-700 font-medium">✓ メールアドレスを確認しました</p>
              </div>

              {/* 所属会社表示 */}
              {selectedCompany && (
                <div className="mb-4 px-4 py-3 bg-stone-50 border border-stone-200 rounded-xl">
                  <p className="text-xs text-stone-400 mb-0.5">所属会社</p>
                  <p className="text-sm font-medium text-stone-700">{selectedCompany.name}</p>
                </div>
              )}
              {isOtherCompany && companyNameInput && (
                <div className="mb-4 px-4 py-3 bg-amber-50 border border-amber-200 rounded-xl">
                  <p className="text-xs text-amber-500 mb-0.5">所属会社（確認待ち）</p>
                  <p className="text-sm font-medium text-stone-700">{companyNameInput}</p>
                </div>
              )}

              <div className="mb-5">
                <label className="block text-xs font-medium text-stone-500 mb-1">会社メールアドレス <span className="text-red-400">*</span></label>
                <input
                  type="email"
                  value={companyEmail}
                  onChange={(e) => setCompanyEmail(e.target.value)}
                  placeholder="example@company.co.jp"
                  className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 focus:outline-none focus:ring-2 focus:ring-orange-300"
                />
                <p className="text-xs text-stone-400 mt-1">所属会社の確認に使用します。ログイン用メールと同じアドレスでも登録できます。</p>
              </div>

              <h2 className="font-bold text-stone-700 mb-4">基本情報</h2>
              <div className="space-y-4">
                <div>
                  <label className="block text-xs font-medium text-stone-500 mb-1">氏名 <span className="text-red-400">*</span></label>
                  <div className="grid grid-cols-2 gap-3">
                    <input
                      type="text"
                      value={familyName}
                      onChange={(e) => setFamilyName(e.target.value)}
                      placeholder="姓（例: 山田）"
                      className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 focus:outline-none focus:ring-2 focus:ring-orange-300"
                    />
                    <input
                      type="text"
                      value={givenName}
                      onChange={(e) => setGivenName(e.target.value)}
                      placeholder="名（例: 誠）"
                      className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 focus:outline-none focus:ring-2 focus:ring-orange-300"
                    />
                  </div>
                </div>

                <div>
                  <label className="block text-xs font-medium text-stone-500 mb-1">フリガナ <span className="text-red-400">*</span></label>
                  <div className="grid grid-cols-2 gap-3">
                    <input
                      type="text"
                      value={familyNameKana}
                      onChange={(e) => setFamilyNameKana(e.target.value)}
                      onBlur={() => setFamilyNameKana(normalizeKana(familyNameKana))}
                      placeholder="セイ（例: ヤマダ）"
                      className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 focus:outline-none focus:ring-2 focus:ring-orange-300"
                    />
                    <input
                      type="text"
                      value={givenNameKana}
                      onChange={(e) => setGivenNameKana(e.target.value)}
                      onBlur={() => setGivenNameKana(normalizeKana(givenNameKana))}
                      placeholder="メイ（例: マコト）"
                      className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 focus:outline-none focus:ring-2 focus:ring-orange-300"
                    />
                  </div>
                  <p className="text-xs text-stone-400 mt-1">全角カタカナで保存されます（ひらがな入力も可）。英字イニシャルの表示に使われます。</p>
                  {nameChanged && (
                    <label className="flex items-start gap-2 mt-2 text-xs text-stone-600">
                      <input
                        type="checkbox"
                        checked={kanaConfirmed}
                        onChange={(e) => setKanaConfirmedKey(e.target.checked ? kanaKey : null)}
                        className="mt-0.5"
                      />
                      新しい氏名に合わせてフリガナを確認しました（読みが同じ場合もチェックしてください）
                    </label>
                  )}
                </div>

                <div>
                  <label className="block text-xs font-medium text-stone-500 mb-1">所属詳細</label>
                  <input
                    type="text"
                    value={department}
                    onChange={(e) => setDepartment(e.target.value)}
                    placeholder="例: 東京支店 営業2課"
                    className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 focus:outline-none focus:ring-2 focus:ring-orange-300"
                  />
                </div>
              </div>
            </div>

            {/* 活動エリア */}
            <div className="bg-white rounded-2xl shadow-sm p-6">
              <h2 className="font-bold text-stone-700 mb-4">活動エリア</h2>
              <div className="space-y-4">
                <div>
                  <label className="block text-xs font-medium text-stone-500 mb-1">コアエリア（主な活動市区町村）</label>
                  <input
                    type="text"
                    value={coreCity}
                    onChange={(e) => setCoreCity(e.target.value)}
                    placeholder="例: 横浜市青葉区"
                    className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 focus:outline-none focus:ring-2 focus:ring-orange-300"
                  />
                </div>
                <div>
                  <label className="block text-xs font-medium text-stone-500 mb-2">
                    対応可能エリア（都道府県）
                    {availablePrefectures.length > 0 && (
                      <span className="ml-2 text-orange-500">{availablePrefectures.length}件選択中</span>
                    )}
                  </label>
                  <div className="grid grid-cols-4 sm:grid-cols-6 gap-1.5">
                    {PREFECTURES.map((p) => (
                      <button key={p} type="button"
                        onClick={() => togglePrefecture(p)}
                        className={`px-2 py-1.5 rounded-lg text-xs border transition-colors ${availablePrefectures.includes(p) ? 'bg-orange-500 text-white border-orange-500' : 'bg-white text-stone-600 border-stone-200 hover:border-orange-300'}`}
                      >{p}</button>
                    ))}
                  </div>
                </div>
              </div>
            </div>

            {/* 保有資格 */}
            <div className="bg-white rounded-2xl shadow-sm p-6">
              <h2 className="font-bold text-stone-700 mb-3">保有資格</h2>
              <div className="flex flex-wrap gap-2">
                {QUALIFICATION_OPTIONS.map((q) => (
                  <button key={q} type="button"
                    onClick={() => toggleQualification(q)}
                    className={`px-3 py-1.5 rounded-full text-xs border transition-colors ${qualifications.includes(q) ? 'bg-orange-500 text-white border-orange-500' : 'bg-white text-stone-600 border-stone-200 hover:border-orange-300'}`}
                  >{q}</button>
                ))}
              </div>
            </div>

            {/* 会話スタイル */}
            <div className="bg-white rounded-2xl shadow-sm p-6">
              <h2 className="font-bold text-stone-700 mb-1">会話スタイル</h2>
              <p className="text-xs text-stone-400 mb-5">あなたの営業スタイルを6段階で教えてください</p>
              <div className="space-y-6">
                {SALES_STYLE_AXES.map(({ key, left, right }) => (
                  <div key={key}>
                    <div className="flex justify-between text-xs font-medium text-stone-600 mb-2">
                      <span>{left}</span>
                      <span>{right}</span>
                    </div>
                    <div className="flex items-center gap-2">
                      {[1, 2, 3, 4, 5, 6].map((val) => (
                        <button
                          key={val}
                          type="button"
                          onClick={() => setSalesStyles({ ...salesStyles, [key]: val })}
                          className={`flex-1 py-2.5 rounded-lg text-xs font-medium border transition-colors ${salesStyles[key] === val ? 'bg-orange-500 text-white border-orange-500' : 'bg-white text-stone-400 border-stone-200 hover:border-orange-300'}`}
                        >
                          {val}
                        </button>
                      ))}
                    </div>
                    <div className="flex justify-between text-xs text-stone-300 mt-1 px-0.5">
                      <span>← 強くそう思う</span>
                      <span>強くそう思う →</span>
                    </div>
                  </div>
                ))}
              </div>
            </div>

            {/* 得意分野 */}
            <div className="bg-white rounded-2xl shadow-sm p-6">
              <h2 className="font-bold text-stone-700 mb-1">得意分野</h2>
              <p className="text-xs text-stone-400 mb-4">
                ご自身が特に相談に乗りやすい分野を選択してください。最大{MAX_SPECIALTIES}つまで選択できます。
              </p>
              <div className="flex flex-wrap gap-2">
                {SPECIALTY_OPTIONS.map((item) => {
                  const selected = specialties.includes(item)
                  const disabled = !selected && specialties.length >= MAX_SPECIALTIES
                  return (
                    <button
                      key={item}
                      type="button"
                      onClick={() => toggleSpecialty(item)}
                      disabled={disabled}
                      className={`px-3 py-2 rounded-xl text-xs border transition-colors ${
                        selected
                          ? 'bg-orange-500 text-white border-orange-500'
                          : disabled
                          ? 'bg-stone-50 text-stone-300 border-stone-100 cursor-not-allowed'
                          : 'bg-white text-stone-600 border-stone-200 hover:border-orange-300'
                      }`}
                    >
                      {item}
                    </button>
                  )
                })}
              </div>
              <div className="flex items-center justify-between mt-3">
                <p className="text-xs text-stone-400">{specialties.length}/{MAX_SPECIALTIES}つ選択中</p>
                {specialtiesError && (
                  <p className="text-xs text-red-500">{specialtiesError}</p>
                )}
              </div>
            </div>

            {/* 自己紹介 */}
            <div className="bg-white rounded-2xl shadow-sm p-6">
              <h2 className="font-bold text-stone-700 mb-3">自己紹介</h2>
              <textarea
                value={bio} onChange={(e) => setBio(e.target.value)}
                rows={4} placeholder="お客様への一言、得意なこと、大切にしていることなど"
                className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 focus:outline-none focus:ring-2 focus:ring-orange-300 resize-none"
              />
            </div>

            {step2Error && <p className="text-sm text-red-500 px-1">{step2Error}</p>}
            <button
              onClick={handleProfileSubmit}
              disabled={step2Loading}
              className="w-full bg-orange-500 hover:bg-orange-600 disabled:bg-orange-300 text-white font-bold py-4 rounded-2xl transition-colors text-sm"
            >
              {step2Loading ? '登録中...' : '登録する'}
            </button>
          </div>
        )}
      </div>
    </main>
  )
}

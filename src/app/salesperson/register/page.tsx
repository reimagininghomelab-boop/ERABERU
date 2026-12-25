'use client'
import { useCallback, useEffect, useMemo, useState } from 'react'
import Link from 'next/link'
import { useRouter } from 'next/navigation'
import { createClient } from '@/lib/supabase'
import Header from '@/components/Header'
import { normalizeKana, validateKanaPair } from '@/lib/kana'
import { isQrReviewAccepting } from '@/lib/reviewRequest'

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
const OTHER_BRAND_ID = '__other_brand__'
const CUSTOM_DOMAIN_SENTINEL = '__custom__'
const FC_RELATIONSHIP_TYPES = ['franchise', 'sales_company']
const NON_FC_RELATIONSHIP_TYPES = ['operator', 'direct', 'group']

const DUPLICATE_ACCOUNT_NOTICE = '同じメールアドレスで複数のアカウントを作成することはできません。'

const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/

type Company = { id: string; name: string; domains: string[] }
type Brand = { id: string; name: string }
type CompanyBrand = { company_id: string; brand_id: string; relationship_type: string }

type PublishOutlook = 'auto' | 'review' | 'other' | 'unknown'
type CompanyEmailNotice = { kind: 'sent' | 'failed' | 'alreadyVerified'; message: string; delivery?: string }

type SavedAffiliationInfo = {
  affiliationStatus: 'affiliated' | 'unaffiliated'
  brandId: string | null
  appBrandName: string | null
  companyId: string | null
  appCompanyName: string | null
  fcType: 'non_fc' | 'fc' | null
}

export default function SalespersonRegisterPage() {
  const router = useRouter()

  // マスターデータ
  const [companies, setCompanies] = useState<Company[]>([])
  const [brands, setBrands] = useState<Brand[]>([])
  const [companyBrands, setCompanyBrands] = useState<CompanyBrand[]>([])
  const [brandsLoadError, setBrandsLoadError] = useState(false)

  // ページ状態
  const [step, setStep] = useState<1 | 2 | 'email_sent'>(1)
  const [initializing, setInitializing] = useState(true)
  const [accountNotAllowed, setAccountNotAllowed] = useState(false)
  const [emailLinkLoginFailed, setEmailLinkLoginFailed] = useState(false)
  const [registrationResult, setRegistrationResult] = useState<string | null>(null)
  const [publishOutlook, setPublishOutlook] = useState<PublishOutlook>('unknown')

  // Step 1
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [consentAccepted, setConsentAccepted] = useState(false)
  const [step1Loading, setStep1Loading] = useState(false)
  const [step1Error, setStep1Error] = useState('')

  // OTP認証
  const [otpCode, setOtpCode] = useState('')
  const [verifyingOtp, setVerifyingOtp] = useState(false)
  const [otpError, setOtpError] = useState('')
  const [resendCountdown, setResendCountdown] = useState(0)

  // Step 2: 所属状況
  const [affiliationStatus, setAffiliationStatus] = useState<'affiliated' | 'unaffiliated'>('affiliated')

  // Step 2: 住宅ブランド
  const [selectedBrandId, setSelectedBrandId] = useState('')  // '' | OTHER_BRAND_ID | UUID
  const [applicationBrandName, setApplicationBrandName] = useState('')
  // brand_id/application_brand_name がどちらも null の既存プロフィール（レガシー）
  const [isLegacySalesperson, setIsLegacySalesperson] = useState(false)

  // Step 2: FC区分
  const [applicationFcType, setApplicationFcType] = useState<'non_fc' | 'fc' | null>(null)
  // ユーザーが手動でFC区分ラジオを操作した
  const [fcTypeExplicitlySelected, setFcTypeExplicitlySelected] = useState(false)

  // Step 2: 所属法人
  const [selectedCompanyId, setSelectedCompanyId] = useState('')
  const [companyNameInput, setCompanyNameInput] = useState('')

  // Step 2: 会社メール（アカウント＋ドメイン分離）
  const [companyEmailAccount, setCompanyEmailAccount] = useState('')
  const [companyEmailDomain, setCompanyEmailDomain] = useState('')
  const [companyEmailCustomDomain, setCompanyEmailCustomDomain] = useState('')
  const [useCustomDomain, setUseCustomDomain] = useState(false)

  // Step 2: プロフィール項目
  const [familyName, setFamilyName] = useState('')
  const [givenName, setGivenName] = useState('')
  const [familyNameKana, setFamilyNameKana] = useState('')
  const [givenNameKana, setGivenNameKana] = useState('')
  const [savedNames, setSavedNames] = useState<{ family: string; given: string } | null>(null)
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
  const [companyEmailNotice, setCompanyEmailNotice] = useState<CompanyEmailNotice | null>(null)

  // 保存時比較基準（checkSession で初期化、保存成功後に更新）
  const [savedAffiliationInfo, setSavedAffiliationInfo] = useState<SavedAffiliationInfo | null>(null)
  // 復元した会社メールアドレス（不要な再送防止に使用）
  const [restoredCompanyEmail, setRestoredCompanyEmail] = useState<string | null>(null)
  // 復元時に useCustomDomain=true で companyEmailCustomDomain にドメインを入れているが
  // companies ロード後に自動選択モードで表示したいことを示すフラグ
  const [isRestoredDomainInCustom, setIsRestoredDomainInCustom] = useState(false)

  // --- 導出値 ---
  const isUnaffiliated = affiliationStatus === 'unaffiliated'
  const isBrandOther = selectedBrandId === OTHER_BRAND_ID
  const isBrandSelected = selectedBrandId !== ''
  const selectedCompany = companies.find((c) => c.id === selectedCompanyId) ?? null
  const isOtherCompany = selectedCompanyId === OTHER_COMPANY_ID

  // FC区分判定（APIの fcDetermination ロジックを client 側で再現）
  const fcDetermination = useMemo((): { mode: 'forced_null' | 'server_determined' | 'user_required' | 'no_brand' | 'pending_selection'; value?: 'non_fc' | 'fc' } => {
    if (isUnaffiliated) return { mode: 'forced_null' }
    if (isBrandOther) return { mode: 'user_required' }
    if (!isBrandSelected) return { mode: 'no_brand' }
    if (isOtherCompany) return { mode: 'user_required' }
    if (!selectedCompanyId) return { mode: 'pending_selection' }

    const rels = companyBrands.filter(
      (cb) => cb.brand_id === selectedBrandId && cb.company_id === selectedCompanyId
    )
    if (rels.length === 0) return { mode: 'user_required' }

    const fcSides = new Set<string>()
    for (const r of rels) {
      if (FC_RELATIONSHIP_TYPES.includes(r.relationship_type)) fcSides.add('fc')
      else if (NON_FC_RELATIONSHIP_TYPES.includes(r.relationship_type)) fcSides.add('non_fc')
    }
    if (fcSides.size === 1) return { mode: 'server_determined', value: [...fcSides][0] as 'non_fc' | 'fc' }
    return { mode: 'user_required' }
  }, [isUnaffiliated, isBrandOther, isBrandSelected, isOtherCompany, selectedCompanyId, selectedBrandId, companyBrands])

  // ブランドに属する法人リスト（FC フィルタリングなし）
  const companiesForBrand: Company[] = useMemo(() => {
    if (isUnaffiliated) return []
    if (!isBrandSelected || isBrandOther) return companies
    const companyIds = new Set(
      companyBrands
        .filter((cb) => cb.brand_id === selectedBrandId)
        .map((cb) => cb.company_id)
    )
    return companies.filter((c) => companyIds.has(c.id))
  }, [isUnaffiliated, isBrandSelected, isBrandOther, companies, companyBrands, selectedBrandId])

  // 法人リストを FC 区分グループに分類（optgroup 表示用）
  const companiesGrouped = useMemo(() => {
    if (!isBrandSelected || isBrandOther) return { nonFc: [] as Company[], fc: [] as Company[], mixed: [] as Company[] }
    const nonFcIds = new Set<string>()
    const fcIds = new Set<string>()
    companyBrands
      .filter((cb) => cb.brand_id === selectedBrandId)
      .forEach((cb) => {
        if (NON_FC_RELATIONSHIP_TYPES.includes(cb.relationship_type)) nonFcIds.add(cb.company_id)
        if (FC_RELATIONSHIP_TYPES.includes(cb.relationship_type)) fcIds.add(cb.company_id)
      })
    const nonFcOnly: Company[] = []
    const fcOnly: Company[] = []
    const mixed: Company[] = []
    companiesForBrand.forEach((c) => {
      const inNonFc = nonFcIds.has(c.id)
      const inFc = fcIds.has(c.id)
      if (inNonFc && inFc) mixed.push(c)
      else if (inNonFc) nonFcOnly.push(c)
      else if (inFc) fcOnly.push(c)
    })
    return { nonFc: nonFcOnly, fc: fcOnly, mixed }
  }, [isBrandSelected, isBrandOther, companyBrands, selectedBrandId, companiesForBrand])

  const selectedCompanyDomains: string[] =
    !isOtherCompany && selectedCompany ? (selectedCompany.domains ?? []) : []
  const resolvedEmailDomain = useCustomDomain ? companyEmailCustomDomain.trim() : companyEmailDomain.trim()
  const computedCompanyEmail =
    companyEmailAccount.trim() && resolvedEmailDomain
      ? `${companyEmailAccount.trim()}@${resolvedEmailDomain}`
      : ''

  const nameChanged =
    savedNames !== null &&
    (familyName.trim() !== savedNames.family || givenName.trim() !== savedNames.given)
  const kanaKey = `${familyName.trim()}|${givenName.trim()}|${normalizeKana(familyNameKana)}|${normalizeKana(givenNameKana)}`
  const kanaConfirmed = kanaConfirmedKey === kanaKey

  // --- ハンドラー ---

  // 所属状況変更: 下流（ブランド・FC・法人・メール）をすべてリセット
  const handleAffiliationChange = (newStatus: 'affiliated' | 'unaffiliated') => {
    setAffiliationStatus(newStatus)
    setSelectedBrandId('')
    setApplicationBrandName('')
    setIsLegacySalesperson(false)
    setSelectedCompanyId('')
    setCompanyNameInput('')
    setCompanyEmailAccount('')
    setCompanyEmailDomain('')
    setCompanyEmailCustomDomain('')
    setUseCustomDomain(false)
    setIsRestoredDomainInCustom(false)
    setApplicationFcType(null)
    setFcTypeExplicitlySelected(false)
  }

  // ブランド変更: 下流（法人・メール・FC）をリセット
  const handleBrandChange = (newBrandId: string) => {
    setSelectedBrandId(newBrandId)
    if (newBrandId !== OTHER_BRAND_ID) setApplicationBrandName('')
    setSelectedCompanyId('')
    setCompanyNameInput('')
    setCompanyEmailDomain('')
    setCompanyEmailCustomDomain('')
    setUseCustomDomain(false)
    setIsRestoredDomainInCustom(false)
    setApplicationFcType(null)
    setFcTypeExplicitlySelected(false)
  }

  // FC区分手動選択
  const handleFcTypeChange = (newFcType: 'non_fc' | 'fc') => {
    setApplicationFcType(newFcType)
    setFcTypeExplicitlySelected(true)
  }

  // 法人変更: メールドメインをリセット＋承認済みドメイン1件なら自動選択
  const handleCompanyChange = (newCompanyId: string) => {
    setSelectedCompanyId(newCompanyId)
    setCompanyNameInput('')
    setCompanyEmailDomain('')
    setCompanyEmailCustomDomain('')
    setIsRestoredDomainInCustom(false)
    setApplicationFcType(null)
    setFcTypeExplicitlySelected(false)

    if (newCompanyId === OTHER_COMPANY_ID) {
      setUseCustomDomain(true)
      return
    }

    const newCompany = companies.find((c) => c.id === newCompanyId)
    const domains = newCompany?.domains ?? []
    if (domains.length === 1) {
      setCompanyEmailDomain(domains[0])
      setUseCustomDomain(false)
    } else if (domains.length === 0) {
      setUseCustomDomain(true)
    } else {
      setUseCustomDomain(false)
    }
  }

  const handleDomainSelect = (value: string) => {
    if (value === CUSTOM_DOMAIN_SENTINEL) {
      setCompanyEmailDomain('')
      setCompanyEmailCustomDomain('')
      setUseCustomDomain(true)
    } else {
      setCompanyEmailDomain(value)
      setCompanyEmailCustomDomain('')
      setUseCustomDomain(false)
    }
  }

  const checkSession = useCallback(async (userId: string, appMetadata?: { account_type?: string }) => {
    const supabase = createClient()

    const { data: profile } = await supabase
      .from('salesperson_profiles')
      .select('id, status, company_id, application_company_name, application_email, brand_id, application_brand_name, family_name, given_name, family_name_kana, given_name_kana, department, core_city, available_prefectures, qualifications, specialties, sales_styles, bio, affiliation_status, application_fc_type')
      .eq('user_id', userId)
      .maybeSingle()

    if (profile && profile.status !== 'pending') {
      router.replace('/salesperson/dashboard')
      return
    }

    if (appMetadata?.account_type !== 'salesperson') {
      setAccountNotAllowed(true)
      setInitializing(false)
      return
    }

    if (profile) {
      // 所属状況の復元
      const restoredAffiliation: 'affiliated' | 'unaffiliated' =
        (profile.affiliation_status as string) === 'unaffiliated' ? 'unaffiliated' : 'affiliated'
      setAffiliationStatus(restoredAffiliation)

      // プロフィール項目を復元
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

      // ブランド復元（直接setState。handleBrandChange は呼ばない）
      let restoredBrandId: string | null = null
      let restoredAppBrandName: string | null = null
      if (profile.brand_id) {
        setSelectedBrandId(profile.brand_id as string)
        restoredBrandId = profile.brand_id as string
      } else if (profile.application_brand_name) {
        setSelectedBrandId(OTHER_BRAND_ID)
        setApplicationBrandName(profile.application_brand_name as string)
        restoredAppBrandName = profile.application_brand_name as string
      } else {
        if (restoredAffiliation === 'affiliated') setIsLegacySalesperson(true)
      }

      // 法人復元
      let restoredCompanyId: string | null = null
      let restoredAppCompanyName: string | null = null
      if (profile.company_id) {
        setSelectedCompanyId(profile.company_id as string)
        restoredCompanyId = profile.company_id as string
      } else if (profile.application_company_name) {
        setSelectedCompanyId(OTHER_COMPANY_ID)
        setCompanyNameInput(profile.application_company_name as string)
        setUseCustomDomain(true)
        restoredAppCompanyName = profile.application_company_name as string
      }

      // FC区分の復元（表示用。fcTypeExplicitlySelected は false のまま）
      const restoredFcType = profile.application_fc_type as 'non_fc' | 'fc' | null
      if (restoredFcType) setApplicationFcType(restoredFcType)
      setFcTypeExplicitlySelected(false)

      // 保存時比較基準を記録
      setSavedAffiliationInfo({
        affiliationStatus: restoredAffiliation,
        brandId: restoredBrandId,
        appBrandName: restoredAppBrandName,
        companyId: restoredCompanyId,
        appCompanyName: restoredAppCompanyName,
        fcType: restoredFcType,
      })

      // 会社メール復元: アカウント＋ドメインに分離
      if (profile.application_email) {
        const emailStr = profile.application_email as string
        const atIdx = emailStr.lastIndexOf('@')
        if (atIdx > 0) {
          setCompanyEmailAccount(emailStr.slice(0, atIdx))
          setCompanyEmailCustomDomain(emailStr.slice(atIdx + 1))
          setUseCustomDomain(true)
          // 登録済み法人の場合: companies ロード後に自動選択モードで表示するフラグ
          // isOtherCompany の場合はカスタム入力のままなのでフラグ不要
          if (profile.company_id) setIsRestoredDomainInCustom(true)
        }
        setRestoredCompanyEmail(emailStr)
      }
    }

    // 旧 localStorage データの掃除
    localStorage.removeItem('pending_company_id')
    localStorage.removeItem('pending_company_name')

    setStep(2)
    setInitializing(false)
  }, [router])

  useEffect(() => {
    const fromEmailLink = /[?&#](code|error|error_code)=/.test(window.location.search + window.location.hash)
    const supabase = createClient()

    supabase.from('companies').select('id, name, domains').order('name').then(({ data }) => {
      if (data) setCompanies(data as Company[])
    })

    supabase.from('brands').select('id, name').order('name').then(({ data, error }) => {
      if (data) setBrands(data as Brand[])
      if (error) setBrandsLoadError(true)
    })

    supabase.from('company_brands').select('company_id, brand_id, relationship_type').then(({ data }) => {
      if (data) setCompanyBrands(data as CompanyBrand[])
    })

    const { data: { subscription } } = supabase.auth.onAuthStateChange((_event, session) => {
      if (session?.user) {
        sessionStorage.removeItem('salesperson_otp_email')
        const appMeta = session.user.app_metadata as { account_type?: string } | undefined
        checkSession(session.user.id, appMeta)
      } else {
        if (fromEmailLink) {
          setEmailLinkLoginFailed(true)
        } else {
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

  // OTPカウントダウンタイマー
  useEffect(() => {
    if (resendCountdown <= 0) return
    const timer = setTimeout(() => setResendCountdown((c) => c - 1), 1000)
    return () => clearTimeout(timer)
  }, [resendCountdown])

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
    if (!email || !password) { setStep1Error('ログイン用メールアドレスとパスワードを入力してください'); return }
    if (password.length < 6) { setStep1Error('パスワードは6文字以上で入力してください'); return }
    if (!consentAccepted) { setStep1Error('利用規約およびプライバシーポリシーへの同意が必要です'); return }

    setStep1Loading(true)
    try {
      const res = await fetch('/api/salesperson/signup', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ email, password, terms_agreed: true }),
      })

      const data = await res.json() as { accepted?: boolean; error?: string }
      if (!res.ok) {
        setStep1Error(data.error ?? 'アカウント作成に失敗しました')
        setStep1Loading(false)
        return
      }

      sessionStorage.setItem('salesperson_otp_email', email)
      setResendCountdown(60)
      setStep1Loading(false)
      setStep('email_sent')
    } catch {
      setStep1Error('通信に失敗しました。時間をおいて再度お試しください。')
      setStep1Loading(false)
    }
  }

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
        body: JSON.stringify({ email, password, terms_agreed: true }),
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

    if (!isUnaffiliated) {
      // ブランドバリデーション
      if (!isLegacySalesperson && !isBrandSelected) {
        setStep2Error('住宅ブランドを選択してください')
        return
      }
      if (isBrandSelected && isBrandOther && !applicationBrandName.trim()) {
        setStep2Error('未登録ブランドのブランド名を入力してください')
        return
      }

      // 法人バリデーション
      if (!selectedCompanyId) { setStep2Error('所属法人を選択してください'); return }
      if (isOtherCompany && !companyNameInput.trim()) { setStep2Error('法人名を入力してください'); return }

      // 会社メールバリデーション
      const finalEmailAccount = companyEmailAccount.trim()
      const finalEmailDomain = resolvedEmailDomain
      const finalCompanyEmail = computedCompanyEmail

      if (!finalEmailAccount) { setStep2Error('会社メールのアカウント名を入力してください'); return }
      if (!finalEmailDomain) { setStep2Error('会社メールのドメインを入力してください'); return }
      if (!EMAIL_PATTERN.test(finalCompanyEmail) || finalCompanyEmail.length > 254) {
        setStep2Error('会社メールアドレスの形式が正しくありません')
        return
      }

      // FC区分バリデーション: user_required かつ 新規 or 所属変更の場合は選択が必要
      if (fcDetermination.mode === 'user_required') {
        // 所属変更の判定（バリデーション用の事前計算）
        const rBrandId = isBrandSelected && !isBrandOther ? selectedBrandId : null
        const rAppBrandName = isBrandOther ? applicationBrandName.trim() || null : null
        const rCompanyId = !isOtherCompany && selectedCompanyId ? selectedCompanyId : null
        const rAppCompanyName = isOtherCompany ? companyNameInput.trim() || null : null
        const needFcForNew = savedAffiliationInfo === null
        const needFcForChange = savedAffiliationInfo !== null && (
          affiliationStatus !== savedAffiliationInfo.affiliationStatus ||
          rBrandId !== savedAffiliationInfo.brandId ||
          rAppBrandName !== savedAffiliationInfo.appBrandName ||
          rCompanyId !== savedAffiliationInfo.companyId ||
          rAppCompanyName !== savedAffiliationInfo.appCompanyName
        )
        if ((needFcForNew || needFcForChange) && !applicationFcType) {
          setStep2Error('勤務先の運営形態（FC区分）を選択してください')
          return
        }
      }
    }

    // 氏名・フリガナバリデーション
    if (!familyName.trim() || !givenName.trim()) { setStep2Error('姓と名を入力してください'); return }
    const kana = validateKanaPair(familyNameKana, givenNameKana)
    setFamilyNameKana(kana.family)
    setGivenNameKana(kana.given)
    if (kana.error) { setStep2Error(kana.error); return }
    if (nameChanged && !kanaConfirmed) {
      setStep2Error('氏名を変更した場合は、フリガナを確認してチェックを入れてください')
      return
    }

    setStep2Loading(true)

    try {
      // 保存時の実値を計算（比較基準との差分判定に使う）
      const resolvedBrandId = isBrandSelected && !isBrandOther ? selectedBrandId : null
      const resolvedAppBrandName = isBrandOther ? applicationBrandName.trim() || null : null
      const resolvedCompanyId = !isOtherCompany && selectedCompanyId ? selectedCompanyId : null
      const resolvedAppCompanyName = isOtherCompany ? companyNameInput.trim() || null : null

      const affiliationChanged = savedAffiliationInfo !== null && (
        affiliationStatus !== savedAffiliationInfo.affiliationStatus ||
        resolvedBrandId !== savedAffiliationInfo.brandId ||
        resolvedAppBrandName !== savedAffiliationInfo.appBrandName ||
        resolvedCompanyId !== savedAffiliationInfo.companyId ||
        resolvedAppCompanyName !== savedAffiliationInfo.appCompanyName
      )

      // fc_type 送信判断
      let fcTypeToSend: 'non_fc' | 'fc' | undefined = undefined
      if (!isUnaffiliated && fcDetermination.mode === 'user_required') {
        if (savedAffiliationInfo === null || affiliationChanged || fcTypeExplicitlySelected) {
          fcTypeToSend = applicationFcType ?? undefined
        }
      }
      // server_determined: API が自動判定するため送らない
      // no_brand / forced_null: 送らない

      // ブランド項目（レガシー営業はキーを省略して既存値を維持）
      const brandPayload: Record<string, string | null> = {}
      if (!isUnaffiliated && isBrandSelected) {
        brandPayload.brand_id = isBrandOther ? null : selectedBrandId
        brandPayload.application_brand_name = isBrandOther ? applicationBrandName.trim() : null
      }

      const payload: Record<string, unknown> = {
        ...brandPayload,
        affiliation_status: affiliationStatus,
        family_name: familyName,
        given_name: givenName,
        family_name_kana: kana.family,
        given_name_kana: kana.given,
        department: department || null,
        core_city: coreCity || null,
        available_prefectures: availablePrefectures,
        qualifications,
        specialties,
        sales_styles: salesStyles,
        bio: bio || null,
      }

      if (!isUnaffiliated) {
        payload.company_id = selectedCompanyId
        payload.application_company_name = isOtherCompany ? companyNameInput.trim() : null
        payload.company_email = computedCompanyEmail
      }

      if (fcTypeToSend !== undefined) {
        payload.application_fc_type = fcTypeToSend
      }

      const res = await fetch('/api/salesperson/register-profile', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(payload),
      })

      const data = await res.json() as { registrationResult?: string; error?: string }

      if (!res.ok) {
        setStep2Error(data.error ?? '登録に失敗しました')
        setStep2Loading(false)
        return
      }

      // 保存成功後: savedAffiliationInfo を更新（同一ページで再保存できる場合に備える）
      setRestoredCompanyEmail(computedCompanyEmail || null)
      const newFcType = fcTypeToSend !== undefined ? fcTypeToSend : (savedAffiliationInfo?.fcType ?? null)
      setSavedAffiliationInfo({
        affiliationStatus,
        brandId: isUnaffiliated ? null : resolvedBrandId,
        appBrandName: isUnaffiliated ? null : resolvedAppBrandName,
        companyId: isUnaffiliated ? null : resolvedCompanyId,
        appCompanyName: isUnaffiliated ? null : resolvedAppCompanyName,
        fcType: isUnaffiliated ? null : (newFcType as 'non_fc' | 'fc' | null),
      })
      setFcTypeExplicitlySelected(false)

      setRegistrationResult(data.registrationResult ?? null)

      if (!isUnaffiliated) {
        // 公開経路の見込み（フロントエンド判定は案内表示用。最終的な判定はサーバー側）
        const domainForLookup = resolvedEmailDomain.toLowerCase()
        let outlook: PublishOutlook = 'unknown'
        if (isBrandSelected && isBrandOther) {
          outlook = 'review'
        } else if (isOtherCompany) {
          outlook = 'other'
        } else if (!selectedCompany || !Array.isArray(selectedCompany.domains) || !domainForLookup) {
          outlook = 'unknown'
        } else {
          outlook = selectedCompany.domains.includes(domainForLookup) ? 'auto' : 'review'
        }
        setPublishOutlook(outlook)

        // 新規登録・所属変更・メールアドレス変更のときだけ確認メールを送る
        const emailChanged = computedCompanyEmail !== (restoredCompanyEmail ?? '')
        const shouldSendVerification = savedAffiliationInfo === null || affiliationChanged || emailChanged
        if (shouldSendVerification) {
          try {
            const sendRes = await fetch('/api/salesperson/company-email/send', { method: 'POST' })
            const sendData = await sendRes.json() as { ok?: boolean; error?: string; delivery?: string }
            if (sendRes.ok && sendData.ok) {
              setCompanyEmailNotice({
                kind: 'sent',
                message: `${computedCompanyEmail} に確認メールを送りました。`,
                delivery: sendData.delivery,
              })
            } else if (sendRes.status === 409) {
              setCompanyEmailNotice({ kind: 'alreadyVerified', message: '会社メールアドレスは確認済みです。' })
            } else {
              setCompanyEmailNotice({ kind: 'failed', message: sendData.error ?? '確認メールを送信できませんでした。' })
            }
          } catch {
            setCompanyEmailNotice({ kind: 'failed', message: '確認メールを送信できませんでした。' })
          }
        }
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

            {/* 無所属の完了案内 */}
            {isUnaffiliated ? (
              <div className="text-left mb-6 space-y-3">
                <div className="px-4 py-3 rounded-xl border bg-stone-50 border-stone-200 text-sm leading-relaxed">
                  <p className="font-semibold text-stone-700 mb-1">無所属として登録されました</p>
                  <p className="text-stone-600">
                    無所属の場合、プロフィールは一般公開されません。QRコードからの口コミ受付は可能です。
                    所属会社に就職・転職した場合は、登録内容を更新してください。
                  </p>
                </div>
              </div>
            ) : registrationResult === 'pending' ? (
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
                        <>
                          <p className="text-stone-700">
                            {companyEmailNotice.message}メール内のリンクを開き、「会社メールアドレスを確認する」ボタンを押してください（有効期限24時間）。
                          </p>
                          {companyEmailNotice.delivery === 'mock' && (
                            <p className="mt-1 text-xs text-amber-700 bg-amber-50 border border-amber-200 rounded px-2 py-1">
                              開発環境: メールはファイルに出力されました（実際には送信されていません）
                            </p>
                          )}
                        </>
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
                          ? '確認の完了後、運営が所属を確認してから公開します。'
                          : publishOutlook === 'other'
                            ? '「その他・未登録法人」で登録されたため、会社メールアドレスの確認後に運営が所属を確認してから公開します。'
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

            {/* 口コミ収集の案内（任意の活動。設定事項とは分けて表示する。受付条件は src/lib/reviewRequest.ts） */}
            {isQrReviewAccepting(registrationResult) && (
              <div className="text-left mb-6 px-4 py-3 rounded-xl border bg-stone-50 border-stone-200 text-sm leading-relaxed">
                <p className="font-semibold text-stone-700 mb-1">
                  口コミの受付
                  <span className="ml-2 text-[10px] font-medium text-stone-500 bg-stone-200 px-1.5 py-0.5 rounded align-middle">任意</span>
                </p>
                <p className="text-stone-600">
                  口コミ投稿用のQRコードが発行されています。プロフィールの公開を待たずに、ダッシュボードの「口コミ管理」でQRコードを確認し、お客様に口コミの投稿を依頼できます。お客様の投稿手順と依頼文のひな形も掲載しています。
                </p>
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

        {/* Step 1: アカウント作成 */}
        {step === 1 && !emailLinkLoginFailed && (
          <div className="bg-white rounded-2xl shadow-sm p-6">
            <h2 className="font-bold text-stone-700 mb-4">アカウント情報</h2>
            <div className="space-y-3">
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
            <label className="flex items-start gap-3 cursor-pointer mt-2">
              <input
                type="checkbox"
                checked={consentAccepted}
                onChange={(e) => setConsentAccepted(e.target.checked)}
                className="mt-0.5 w-4 h-4 accent-orange-500 shrink-0"
              />
              <span className="text-xs text-stone-600 leading-relaxed">
                <a href="/terms" target="_blank" rel="noopener noreferrer" className="text-teal-600 hover:underline">利用規約</a>
                および
                <a href="/privacy" target="_blank" rel="noopener noreferrer" className="text-teal-600 hover:underline">プライバシーポリシー</a>
                に同意して登録します。
              </span>
            </label>
            {step1Error && <p className="text-sm text-red-500 mt-3">{step1Error}</p>}
            <button
              onClick={handleAccountSubmit}
              disabled={step1Loading || !consentAccepted}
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
                  setConsentAccepted(false)
                }}
                className="block w-full text-center text-xs text-stone-400 hover:text-stone-600"
              >
                メールアドレスを変更する
              </button>
            </div>
            <p className="text-xs text-stone-400 text-center">認証コードは60分間有効です。メールが届かない場合は迷惑メールフォルダをご確認ください。</p>
          </div>
        )}

        {/* Step 2: プロフィール入力 */}
        {step === 2 && (
          <div className="space-y-4">
            <div className="bg-white rounded-2xl shadow-sm p-6">
              <div className="mb-5 px-4 py-3 bg-green-50 border border-green-200 rounded-xl">
                <p className="text-sm text-green-700 font-medium">✓ メールアドレスを確認しました</p>
              </div>

              {/* 所属状況 */}
              <div className="mb-5">
                <label className="block text-xs font-medium text-stone-500 mb-2">所属状況 <span className="text-red-400">*</span></label>
                <div className="flex gap-5">
                  <label className="flex items-center gap-2 cursor-pointer">
                    <input
                      type="radio"
                      name="affiliation_status"
                      value="affiliated"
                      checked={affiliationStatus === 'affiliated'}
                      onChange={() => handleAffiliationChange('affiliated')}
                      className="accent-orange-500"
                    />
                    <span className="text-sm text-stone-700">在職中（住宅会社に所属）</span>
                  </label>
                  <label className="flex items-center gap-2 cursor-pointer">
                    <input
                      type="radio"
                      name="affiliation_status"
                      value="unaffiliated"
                      checked={affiliationStatus === 'unaffiliated'}
                      onChange={() => handleAffiliationChange('unaffiliated')}
                      className="accent-orange-500"
                    />
                    <span className="text-sm text-stone-700">現在無所属</span>
                  </label>
                </div>
                {isUnaffiliated && (
                  <p className="text-xs text-amber-600 mt-1.5">無所属の場合、プロフィールは公開されません。QRコードからの口コミ受付は可能です。</p>
                )}
              </div>

              {/* 在職中の場合のみ: ブランド・法人・FC区分・会社メール */}
              {!isUnaffiliated && (
                <>
                  {/* 住宅ブランド */}
                  <div className="mb-5">
                    <label className="block text-xs font-medium text-stone-500 mb-1">
                      住宅ブランド{' '}
                      {isLegacySalesperson
                        ? <span className="text-stone-400 font-normal">（任意）</span>
                        : <span className="text-red-400">*</span>}
                    </label>
                    {brandsLoadError ? (
                      <p className="text-sm text-red-500 mt-1">ブランド情報の取得に失敗しました。ページを再読み込みしてください。</p>
                    ) : (
                      <>
                        <select
                          value={selectedBrandId}
                          onChange={(e) => handleBrandChange(e.target.value)}
                          className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 focus:outline-none focus:ring-2 focus:ring-orange-300 bg-white"
                        >
                          <option value="">ブランドを選択してください</option>
                          {brands.map((b) => (
                            <option key={b.id} value={b.id}>{b.name}</option>
                          ))}
                          <option value={OTHER_BRAND_ID}>その他・未登録ブランド</option>
                        </select>
                        {isBrandOther && (
                          <input
                            type="text"
                            value={applicationBrandName}
                            onChange={(e) => setApplicationBrandName(e.target.value)}
                            placeholder="ブランド名を入力"
                            className="mt-2 w-full border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 focus:outline-none focus:ring-2 focus:ring-orange-300"
                          />
                        )}
                        {isBrandOther && (
                          <p className="text-xs text-stone-400 mt-1">登録されていないブランドの場合は、ブランド名を入力してください。運営が確認します。</p>
                        )}
                        {isLegacySalesperson && !isBrandSelected && (
                          <p className="text-xs text-stone-400 mt-1">ブランドを設定すると所属確認の精度が向上します。</p>
                        )}
                      </>
                    )}
                  </div>

                  {/* 所属法人（optgroup表示） */}
                  <div className="mb-5">
                    <label className="block text-xs font-medium text-stone-500 mb-1">所属法人 <span className="text-red-400">*</span></label>
                    <select
                      value={selectedCompanyId}
                      onChange={(e) => handleCompanyChange(e.target.value)}
                      className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 focus:outline-none focus:ring-2 focus:ring-orange-300 bg-white"
                    >
                      <option value="">法人を選択してください</option>
                      {(!isBrandSelected || isBrandOther) ? (
                        companies.map((c) => (
                          <option key={c.id} value={c.id}>{c.name}</option>
                        ))
                      ) : (
                        <>
                          {companiesGrouped.nonFc.length > 0 && (
                            <optgroup label="本部・直営・グループ会社">
                              {companiesGrouped.nonFc.map((c) => (
                                <option key={c.id} value={c.id}>{c.name}</option>
                              ))}
                            </optgroup>
                          )}
                          {companiesGrouped.fc.length > 0 && (
                            <optgroup label="FC加盟店・地域販売会社">
                              {companiesGrouped.fc.map((c) => (
                                <option key={c.id} value={c.id}>{c.name}</option>
                              ))}
                            </optgroup>
                          )}
                          {companiesGrouped.mixed.length > 0 && (
                            <optgroup label="どちらにも当てはまる法人">
                              {companiesGrouped.mixed.map((c) => (
                                <option key={c.id} value={c.id}>{c.name}</option>
                              ))}
                            </optgroup>
                          )}
                        </>
                      )}
                      <option value={OTHER_COMPANY_ID}>その他・未登録法人</option>
                    </select>
                    {isOtherCompany && (
                      <>
                        <input
                          type="text"
                          value={companyNameInput}
                          onChange={(e) => setCompanyNameInput(e.target.value)}
                          placeholder="例: ○○工務店、△△ホーム"
                          className="mt-2 w-full border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 focus:outline-none focus:ring-2 focus:ring-orange-300"
                        />
                        <p className="text-xs text-stone-400 mt-1">一覧にない会社・工務店も申請できます。確認後に公開されます。</p>
                      </>
                    )}
                  </div>

                  {/* FC区分（法人選択後に表示） */}
                  {selectedCompanyId && fcDetermination.mode === 'server_determined' && (
                    <div className="mb-5">
                      <label className="block text-xs font-medium text-stone-500 mb-1">運営形態</label>
                      <p className="text-sm text-stone-700">
                        {fcDetermination.value === 'fc' ? 'FC加盟店・地域販売会社' : '本部・直営・グループ会社'}
                        <span className="ml-2 text-xs text-stone-400">（自動判定）</span>
                      </p>
                    </div>
                  )}
                  {selectedCompanyId && fcDetermination.mode === 'user_required' && (
                    <div className="mb-5">
                      <label className="block text-xs font-medium text-stone-500 mb-2">勤務先の運営形態（FC区分） <span className="text-red-400">*</span></label>
                      <div className="flex flex-col sm:flex-row gap-3">
                        <label className="flex items-center gap-2 cursor-pointer">
                          <input
                            type="radio"
                            name="fc_type"
                            value="non_fc"
                            checked={applicationFcType === 'non_fc'}
                            onChange={() => handleFcTypeChange('non_fc')}
                            className="accent-orange-500"
                          />
                          <span className="text-sm text-stone-700">本部・直営・グループ会社</span>
                        </label>
                        <label className="flex items-center gap-2 cursor-pointer">
                          <input
                            type="radio"
                            name="fc_type"
                            value="fc"
                            checked={applicationFcType === 'fc'}
                            onChange={() => handleFcTypeChange('fc')}
                            className="accent-orange-500"
                          />
                          <span className="text-sm text-stone-700">FC加盟店・地域販売会社</span>
                        </label>
                      </div>
                      <p className="text-xs text-stone-400 mt-1">フランチャイズ加盟店または地域の販売会社の場合はFC加盟店を選択してください</p>
                    </div>
                  )}

                  {/* 会社メールアドレス（アカウント＋ドメイン分離入力・レスポンシブ対応） */}
                  <div className="mb-5">
                    <label className="block text-xs font-medium text-stone-500 mb-1">会社メールアドレス <span className="text-red-400">*</span></label>
                    <div className="flex flex-col sm:flex-row items-stretch gap-1.5">
                      {/* アカウント名＋@ */}
                      <div className="flex items-stretch gap-1.5 sm:flex-[3]">
                        <input
                          type="text"
                          value={companyEmailAccount}
                          onChange={(e) => setCompanyEmailAccount(e.target.value.replace(/[@\s]/g, ''))}
                          placeholder="yamada"
                          className="flex-1 min-w-0 border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 focus:outline-none focus:ring-2 focus:ring-orange-300"
                        />
                        <span className="flex items-center text-stone-500 font-medium flex-shrink-0 select-none">@</span>
                      </div>
                      {/* ドメイン部分 */}
                      <div className="flex-1 min-w-0 sm:flex-[2]">
                        {selectedCompanyDomains.length === 0 || isOtherCompany ? (
                          /* 0件 or その他法人: 自由入力 */
                          <input
                            type="text"
                            value={companyEmailCustomDomain}
                            onChange={(e) => setCompanyEmailCustomDomain(e.target.value.replace(/[@\s]/g, ''))}
                            placeholder="company.co.jp"
                            className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 focus:outline-none focus:ring-2 focus:ring-orange-300"
                          />
                        ) : selectedCompanyDomains.length === 1 && (!useCustomDomain || isRestoredDomainInCustom) ? (
                          /* 1件: 自動選択 */
                          <div className="flex items-center gap-2">
                            <span className="flex-1 min-w-0 px-4 py-3 text-sm bg-stone-50 border border-stone-200 rounded-xl text-stone-700 truncate">
                              {selectedCompanyDomains[0]}
                            </span>
                            <button
                              type="button"
                              onClick={() => { setUseCustomDomain(true); setIsRestoredDomainInCustom(false); setCompanyEmailDomain(''); setCompanyEmailCustomDomain('') }}
                              className="text-xs text-stone-400 hover:text-stone-600 underline flex-shrink-0"
                            >
                              変更
                            </button>
                          </div>
                        ) : selectedCompanyDomains.length === 1 && useCustomDomain && !isRestoredDomainInCustom ? (
                          /* 1件・その他入力モード */
                          <div className="flex items-center gap-2">
                            <input
                              type="text"
                              value={companyEmailCustomDomain}
                              onChange={(e) => setCompanyEmailCustomDomain(e.target.value.replace(/[@\s]/g, ''))}
                              placeholder="別のドメイン"
                              className="flex-1 min-w-0 border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 focus:outline-none focus:ring-2 focus:ring-orange-300"
                            />
                            <button
                              type="button"
                              onClick={() => {
                                setUseCustomDomain(false)
                                setCompanyEmailDomain(selectedCompanyDomains[0])
                                setCompanyEmailCustomDomain('')
                              }}
                              className="text-xs text-stone-400 hover:text-stone-600 underline flex-shrink-0"
                            >
                              元に戻す
                            </button>
                          </div>
                        ) : (
                          /* 複数件: プルダウン */
                          <select
                            value={useCustomDomain ? CUSTOM_DOMAIN_SENTINEL : companyEmailDomain}
                            onChange={(e) => handleDomainSelect(e.target.value)}
                            className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 focus:outline-none focus:ring-2 focus:ring-orange-300 bg-white"
                          >
                            <option value="">ドメインを選択</option>
                            {selectedCompanyDomains.map((d) => (
                              <option key={d} value={d}>{d}</option>
                            ))}
                            <option value={CUSTOM_DOMAIN_SENTINEL}>その他のドメイン</option>
                          </select>
                        )}
                      </div>
                    </div>
                    {/* 複数件・その他入力モード */}
                    {selectedCompanyDomains.length > 1 && useCustomDomain && (
                      <input
                        type="text"
                        value={companyEmailCustomDomain}
                        onChange={(e) => setCompanyEmailCustomDomain(e.target.value.replace(/[@\s]/g, ''))}
                        placeholder="ドメインを入力（例: branch.company.co.jp）"
                        className="mt-2 w-full border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 focus:outline-none focus:ring-2 focus:ring-orange-300"
                      />
                    )}
                    {computedCompanyEmail && (
                      <p className="text-xs text-stone-500 mt-1">送信先: {computedCompanyEmail}</p>
                    )}
                    <p className="text-xs text-stone-400 mt-1">所属会社の確認に使用します。ログイン用メールと同じアドレスでも登録できます。</p>
                  </div>

                  {/* 未登録ブランド・未登録法人・ドメイン不一致の場合は管理者確認が必要な旨を案内 */}
                  {((isBrandSelected && isBrandOther) || isOtherCompany ||
                    (selectedCompany && resolvedEmailDomain && Array.isArray(selectedCompany.domains) &&
                      selectedCompany.domains.length > 0 && !selectedCompany.domains.includes(resolvedEmailDomain.toLowerCase()))) && (
                    <div className="mb-5 px-4 py-3 bg-amber-50 border border-amber-200 rounded-xl text-xs text-amber-700 leading-relaxed">
                      {isBrandOther
                        ? '未登録ブランドのため、会社メールアドレスの確認後に運営がブランド・所属を確認してから公開されます。'
                        : isOtherCompany
                          ? '未登録法人のため、会社メールアドレスの確認後に運営が所属を確認してから公開されます。'
                          : '入力されたドメインが所属会社の登録ドメインと一致しないため、確認後に運営が所属を確認してから公開されます。'}
                    </div>
                  )}
                </>
              )}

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

                {!isUnaffiliated && (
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
                )}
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
                {specialtiesError && <p className="text-xs text-red-500">{specialtiesError}</p>}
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

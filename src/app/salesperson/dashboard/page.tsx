'use client'
import { useEffect, useRef, useState, useCallback } from 'react'
import { useRouter } from 'next/navigation'
import Link from 'next/link'
import { createClient } from '@/lib/supabase'
import Header from '@/components/Header'
import { QRCodeSVG } from 'qrcode.react'
import { MUNICIPALITIES, PREFECTURES } from '@/lib/municipalities'
import { normalizeKana, validateKanaPair } from '@/lib/kana'
import { buildReviewRequestMessage, isQrReviewAccepting } from '@/lib/reviewRequest'
import { DISPLAY_STATE_LABELS, historyActionLabel, reviewRpcErrorMessage, salespersonDisplayOptions, type DisplayState } from '@/lib/reviewModeration'
import Cropper from 'react-easy-crop'
import type { Area } from 'react-easy-crop'

// 【一時停止】実営業テスト期間中はAI紹介文の自動更新を停止する。再開時は false に戻す
// API 側（/api/ai/generate-own-intro）でも同様に停止している
const AI_INTRO_PAUSED = true

type Tab = 'reviews' | 'settings' | 'preview' | 'offers' | 'company'

// get_my_salesperson_reviews の戻り値（投稿者を特定できる列・運営の操作者は含まない）
type ReviewHistoryItem = {
  recorded_at: string
  action: string
  actor_role: string
  from_display_state: string
  to_display_state: string
  from_moderation_state: string
  to_moderation_state: string
  reason: string | null
}
type MyReview = {
  id: string
  phase: string
  rating: number | null
  content: string | null
  source: string | null
  created_at: string
  review_brand_name: string | null
  review_brand_status: string | null
  display_state: string
  moderation_state: string
  status: string
  moderated_at: string | null
  moderation_reason: string | null
  history: ReviewHistoryItem[] | null
}

// 運営の措置に関する問い合わせ先（口コミ専用の窓口は準備中のため、既存の運営連絡先を案内する）
const OPERATOR_CONTACT_EMAIL = 'ie.hitooshi@gmail.com'

type SavedAffiliationInfo = {
  affiliationStatus: 'affiliated' | 'unaffiliated'
  brandId: string | null
  appBrandName: string | null
  companyId: string | null
  appCompanyName: string | null
  applicationEmail: string | null
  fcType: 'non_fc' | 'fc' | null
}

const PHASE_META = [
  { key: 'pre_contract', label: '契約前', badge: 'bg-teal-50 text-teal-600' },
  { key: 'post_contract', label: '契約後', badge: 'bg-blue-50 text-blue-600' },
  { key: 'after_start', label: '着工後', badge: 'bg-purple-50 text-purple-600' },
  { key: 'after_handover', label: '引渡後', badge: 'bg-green-50 text-green-600' },
] as const

const SALES_STYLE_AXES = [
  { key: 'listening_proposing', left: '傾聴型', right: '提案型' },
  { key: 'numbers_feeling', left: '数字で説明', right: '感覚で説明' },
]

const SPECIALTY_OPTIONS = [
  '自由設計', '規格住宅', 'セミオーダー',
  '平屋', '二世帯住宅', '狭小住宅',
  '高断熱・高気密', '省エネ・ZEH', 'デザイン住宅',
  '土地探し', '資金計画', 'リフォーム・リノベ',
]

const SPECIALTIES_OPTIONS = [
  '資金計画の相談', '住宅ローンの相談', '土地探しからの家づくり', '土地の注意点整理',
  '間取り要望の整理', '家事動線・生活動線の相談', '収納計画の相談', '子育て世帯の住まい相談',
  '共働き世帯の住まい相談', '平屋の相談', '二世帯住宅の相談', '断熱・省エネ住宅の説明',
  '耐震性能の説明', '外観・内装デザインの相談', '設備・仕様選びの相談', '見積内容の説明',
  '契約前の不安整理', '他社比較中の判断整理', '打合せ内容の整理', '引渡し後のフォロー',
]
const MAX_SPECIALTIES = 5
const PROFILE_STALE_MSG = '保存は完了しましたが、最新情報を取得できませんでした。ページを再読み込みしてください'
const QUALIFICATION_OPTIONS = ['宅地建物取引士', 'ファイナンシャルプランナー', '住宅ローンアドバイザー', '福祉住環境コーディネーター', '建築士']

export default function SalespersonDashboard() {
  const router = useRouter()
  const [tab, setTab] = useState<Tab>('reviews')
  const [profile, setProfile] = useState<any>(null)
  const [anonReviews, setAnonReviews] = useState<MyReview[]>([])
  const [reviewsLoadError, setReviewsLoadError] = useState(false)
  // 口コミの表示操作（salesperson_set_review_display）中の口コミID・エラー
  const [reviewActionId, setReviewActionId] = useState<string | null>(null)
  const [reviewActionError, setReviewActionError] = useState<{ id: string; message: string } | null>(null)
  const [loading, setLoading] = useState(true)
  const [qrToken, setQrToken] = useState<string>('')
  const [qrReissuing, setQrReissuing] = useState(false)
  const [qrCopied, setQrCopied] = useState(false)
  // 口コミ依頼文のコピー結果（copied: 成功 / failed: クリップボードを使えない）
  const [requestCopyState, setRequestCopyState] = useState<'idle' | 'copied' | 'failed'>('idle')
  const [offersList, setOffersList] = useState<any[]>([])

  const [visibilityUpdating, setVisibilityUpdating] = useState(false)

  // company タブ state
  const [companyExpected, setCompanyExpected] = useState<Record<string, unknown> | null>(null)
  const [savedAffiliationInfo, setSavedAffiliationInfo] = useState<SavedAffiliationInfo | null>(null)
  const [compAffiliationStatus, setCompAffiliationStatus] = useState<'affiliated' | 'unaffiliated'>('affiliated')
  const [compBrandId, setCompBrandId] = useState<string>('')
  const [compAppBrandName, setCompAppBrandName] = useState<string>('')
  const [compCompanyId, setCompCompanyId] = useState<string>('')
  const [compAppCompanyName, setCompAppCompanyName] = useState<string>('')
  const [compFcType, setCompFcType] = useState<'non_fc' | 'fc' | null>(null)
  const [compFcTypeExplicitlySelected, setCompFcTypeExplicitlySelected] = useState(false)
  const [compDepartment, setCompDepartment] = useState<string>('')
  const [compEmailAccount, setCompEmailAccount] = useState<string>('')
  const [compEmailDomain, setCompEmailDomain] = useState<string>('')
  const [brands, setBrands] = useState<{ id: string; name: string }[]>([])
  const [companyList, setCompanyList] = useState<{ id: string; name: string; domains: string[] }[]>([])
  const [domainOptions, setDomainOptions] = useState<string[]>([])
  const savedAffiliatedStateRef = useRef<{
    compBrandId: string; compAppBrandName: string; compCompanyId: string; compAppCompanyName: string
    compFcType: 'non_fc' | 'fc' | null; compFcTypeExplicitlySelected: boolean; compDepartment: string
    compEmailAccount: string; compEmailDomain: string; domainOptions: string[]
    companyList: { id: string; name: string; domains: string[] }[]
  } | null>(null)
  const [companySaving, setCompanySaving] = useState(false)
  const [companySaveMsg, setCompanySaveMsg] = useState<{ ok: boolean; text: string } | null>(null)
  const [compEmailSending, setCompEmailSending] = useState(false)
  const [compEmailSendMsg, setCompEmailSendMsg] = useState<{ ok: boolean; text: string } | null>(null)

  // settings form state
  const [form, setForm] = useState<any>({})
  const [saving, setSaving] = useState(false)
  const [saveMsg, setSaveMsg] = useState('')
  const [aiMsg, setAiMsg] = useState('')
  // フリガナを再確認した時点の「姓|名|セイ|メイ」。その後いずれかを編集すると一致しなくなり未確認に戻る
  const [kanaConfirmedKey, setKanaConfirmedKey] = useState<string | null>(null)
  // 保存後の再取得に失敗し、比較基準（profile）が最新か分からない状態。ページ再読み込みで解消する
  const [profileStale, setProfileStale] = useState(false)

  // tag input helpers
  const [qualInput, setQualInput] = useState('')
  const [corePrefecture, setCorePrefecture] = useState('')

  // image upload & crop
  const [imageUploading, setImageUploading] = useState(false)
  const [imageUrl, setImageUrl] = useState<string | null>(null)
  const [imagePath, setImagePath] = useState<string | null>(null)
  const [cropSrc, setCropSrc] = useState<string | null>(null)
  const [crop, setCrop] = useState({ x: 0, y: 0 })
  const [zoom, setZoom] = useState(1)
  const [croppedAreaPixels, setCroppedAreaPixels] = useState<Area | null>(null)

  useEffect(() => {
    // URL パラメータで初期タブを指定可能（例: ?tab=offers）
    if (typeof window !== 'undefined') {
      const p = new URLSearchParams(window.location.search).get('tab')
      if (p === 'offers' || p === 'settings' || p === 'preview' || p === 'company') setTab(p as Tab)
    }
  }, [])

  useEffect(() => {
    const supabase = createClient()
    const load = async () => {
      const { data: { user } } = await supabase.auth.getUser()
      if (!user) { router.replace('/auth/login'); return }

      const { data: own } = await supabase
        .from('salesperson_profiles')
        .select('*')
        .eq('user_id', user.id)
        .maybeSingle()
      if (!own) { router.replace('/'); return }

      setProfile(own)

      // company タブ初期化
      const affSt: 'affiliated' | 'unaffiliated' = own.affiliation_status === 'unaffiliated' ? 'unaffiliated' : 'affiliated'
      setCompAffiliationStatus(affSt)
      setCompBrandId(own.brand_id ?? '')
      setCompAppBrandName(own.application_brand_name ?? '')
      setCompCompanyId(own.company_id ?? '')
      setCompAppCompanyName(own.application_company_name ?? '')
      setCompFcType((own.application_fc_type as 'non_fc' | 'fc' | null) ?? null)
      setCompFcTypeExplicitlySelected(false)
      setCompDepartment(own.department ?? '')
      const savedEmail = own.application_email ?? ''
      const atIdx = savedEmail.lastIndexOf('@')
      setCompEmailAccount(atIdx > 0 ? savedEmail.substring(0, atIdx) : savedEmail)
      setCompEmailDomain(atIdx > 0 ? savedEmail.substring(atIdx + 1) : '')
      setCompanyExpected({
        status: own.status,
        affiliation_status: own.affiliation_status ?? null,
        brand_id: own.brand_id ?? null,
        application_brand_name: own.application_brand_name ?? null,
        company_id: own.company_id ?? null,
        application_company_name: own.application_company_name ?? null,
        application_email: own.application_email ?? null,
        application_fc_type: own.application_fc_type ?? null,
        department: own.department ?? null,
        company_email_verified_at: own.company_email_verified_at ?? null,
        is_verified: own.is_verified ?? null,
      })
      setSavedAffiliationInfo({
        affiliationStatus: affSt,
        brandId: own.brand_id ?? null,
        appBrandName: own.application_brand_name ?? null,
        companyId: own.company_id ?? null,
        appCompanyName: own.application_company_name ?? null,
        applicationEmail: own.application_email ?? null,
        fcType: (own.application_fc_type as 'non_fc' | 'fc' | null) ?? null,
      })

      // ブランド一覧
      const { data: brandsData } = await supabase.from('brands').select('id, name').order('name')
      if (brandsData) setBrands(brandsData as { id: string; name: string }[])

      // 既存ブランドがある場合、そのブランドの法人一覧を読み込む
      if (own.brand_id) {
        const { data: cbData } = await supabase
          .from('company_brands')
          .select('companies(id, name, domains)')
          .eq('brand_id', own.brand_id)
        if (cbData) {
          const compListRaw = (cbData as any[])
            .map((cb) => cb.companies)
            .filter(Boolean)
            .filter((c: any, i: number, arr: any[]) => arr.findIndex((x: any) => x.id === c.id) === i)
            .sort((a: any, b: any) => (a.name as string).localeCompare(b.name as string, 'ja'))
          setCompanyList(compListRaw)
        }
      }

      // 既存法人がある場合、そのドメイン一覧を読み込む
      if (own.company_id) {
        const { data: compData } = await supabase
          .from('companies').select('domains').eq('id', own.company_id).maybeSingle()
        if (compData?.domains) {
          setDomainOptions(compData.domains as string[])
        }
      }

      const ownPath = own.profile_image_url ?? null
      setImagePath(ownPath)
      if (ownPath) {
        const { data: signed } = await supabase.storage
          .from('profile-images').createSignedUrl(ownPath, 300)
        setImageUrl(signed?.signedUrl ?? null)
      } else {
        setImageUrl(null)
      }
      setQrToken(own.qr_token ?? '')
      const coreCity = own.core_city ?? ''
      setForm({
        family_name: own.family_name ?? '',
        given_name: own.given_name ?? '',
        family_name_kana: own.family_name_kana ?? '',
        given_name_kana: own.given_name_kana ?? '',
        bio: own.bio ?? '',
        core_city: coreCity,
        contract_count: own.contract_count ?? '',
        specialty_styles: own.specialty_styles ?? [],
        qualifications: own.qualifications ?? [],
        specialties: own.specialties ?? [],
        available_prefectures: own.available_prefectures ?? [],
        sales_styles: own.sales_styles ?? {},
      })
      // 既存のcore_cityから都道府県を逆引きして初期化
      if (coreCity) {
        const foundPref = PREFECTURES.find((pref) =>
          (MUNICIPALITIES[pref] ?? []).includes(coreCity)
        )
        if (foundPref) setCorePrefecture(foundPref)
      }

      // 本人の有効な口コミ（置き換え済みを除く）と運営の措置・履歴。投稿者を特定できる列は返らない
      const { data: ar, error: arError } = await supabase.rpc('get_my_salesperson_reviews')
      if (arError) {
        console.error('[dashboard] get_my_salesperson_reviews error', { code: arError.code })
        setReviewsLoadError(true)
      } else {
        setAnonReviews((ar ?? []) as MyReview[])
      }

      const { data: offersData } = await supabase
        .from('offers')
        .select('id, area, timing, message, contact_name, contact_email, status, created_at')
        .eq('salesperson_id', own.id)
        .order('created_at', { ascending: false })
      if (offersData) setOffersList(offersData)

      setLoading(false)
    }
    load()
  }, [])

  const handleToggleVisibility = async () => {
    // 公開設定の切替は承認済み（active）の場合のみ。運営による非公開（admin_hidden）等では操作させない
    if (!profile || visibilityUpdating || profile.status !== 'active') return
    setVisibilityUpdating(true)
    const supabase = createClient()
    const newVal = !profile.is_visible
    const { error } = await supabase
      .from('salesperson_profiles')
      .update({ is_visible: newVal })
      .eq('id', profile.id)
    if (!error) setProfile({ ...profile, is_visible: newVal })
    setVisibilityUpdating(false)
  }

  const handleReissueQr = async () => {
    if (!profile || qrReissuing) return
    if (!confirm('QRコードを再発行すると、以前のQRコードからの投稿ができなくなります。続けますか？')) return
    setQrReissuing(true)
    const newToken = crypto.randomUUID()
    const supabase = createClient()
    const { error } = await supabase.from('salesperson_profiles').update({ qr_token: newToken }).eq('id', profile.id)
    if (!error) setQrToken(newToken)
    setQrReissuing(false)
  }

  const handleCompAffiliationChange = (status: 'affiliated' | 'unaffiliated') => {
    setCompAffiliationStatus(status)
    if (status === 'unaffiliated') {
      savedAffiliatedStateRef.current = {
        compBrandId, compAppBrandName, compCompanyId, compAppCompanyName,
        compFcType, compFcTypeExplicitlySelected, compDepartment,
        compEmailAccount, compEmailDomain, domainOptions, companyList,
      }
      setCompBrandId('')
      setCompAppBrandName('')
      setCompCompanyId('')
      setCompAppCompanyName('')
      setCompFcType(null)
      setCompFcTypeExplicitlySelected(false)
      setCompDepartment('')
      setCompEmailAccount('')
      setCompEmailDomain('')
      setDomainOptions([])
      setCompanyList([])
    } else {
      const saved = savedAffiliatedStateRef.current
      if (saved) {
        setCompBrandId(saved.compBrandId)
        setCompAppBrandName(saved.compAppBrandName)
        setCompCompanyId(saved.compCompanyId)
        setCompAppCompanyName(saved.compAppCompanyName)
        setCompFcType(saved.compFcType)
        setCompFcTypeExplicitlySelected(saved.compFcTypeExplicitlySelected)
        setCompDepartment(saved.compDepartment)
        setCompEmailAccount(saved.compEmailAccount)
        setCompEmailDomain(saved.compEmailDomain)
        setDomainOptions(saved.domainOptions)
        setCompanyList(saved.companyList)
        savedAffiliatedStateRef.current = null
      }
    }
  }

  const handleCompBrandChange = async (newBrandId: string) => {
    setCompBrandId(newBrandId)
    setCompAppBrandName('')
    setCompCompanyId('')
    setCompAppCompanyName('')
    setCompFcType(null)
    setCompFcTypeExplicitlySelected(false)
    setDomainOptions([])
    if (newBrandId && newBrandId !== '__other__') {
      const supabase = createClient()
      const { data } = await supabase
        .from('company_brands')
        .select('companies(id, name, domains)')
        .eq('brand_id', newBrandId)
      if (data) {
        const list = (data as any[])
          .map((cb) => cb.companies)
          .filter(Boolean)
          .filter((c: any, i: number, arr: any[]) => arr.findIndex((x: any) => x.id === c.id) === i)
          .sort((a: any, b: any) => (a.name as string).localeCompare(b.name as string, 'ja'))
        setCompanyList(list)
      }
    } else {
      setCompanyList([])
    }
  }

  const handleCompCompanyChange = async (newCompanyId: string) => {
    setCompCompanyId(newCompanyId)
    setCompAppCompanyName('')
    setCompFcType(null)
    setCompFcTypeExplicitlySelected(false)
    setDomainOptions([])
    setCompEmailDomain('')
    if (newCompanyId && newCompanyId !== '__other__') {
      const supabase = createClient()
      const { data: compData } = await supabase
        .from('companies').select('domains').eq('id', newCompanyId).maybeSingle()
      if (compData?.domains) {
        const doms = compData.domains as string[]
        setDomainOptions(doms)
        if (doms.length === 1) setCompEmailDomain(doms[0])
      }
    }
  }

  const handleResendCompanyEmailInTab = async () => {
    if (compEmailSending) return
    setCompEmailSending(true)
    setCompEmailSendMsg(null)
    try {
      const res = await fetch('/api/salesperson/company-email/send', { method: 'POST' })
      const data = await res.json() as { ok?: boolean; error?: string; delivery?: string }
      const mockNote = data.delivery === 'mock' ? '（開発環境：メールは実際には送信されていません）' : ''
      setCompEmailSendMsg(res.ok && data.ok
        ? { ok: true, text: `確認メールを送りました${mockNote}。メール内のリンクを開き、ボタンを押すと確認が完了します。` }
        : { ok: false, text: data.error ?? '確認メールを送信できませんでした。' })
    } catch {
      setCompEmailSendMsg({ ok: false, text: '通信に失敗しました。時間をおいて再度お試しください。' })
    }
    setCompEmailSending(false)
  }

  const handleSaveCompany = async () => {
    if (companySaving || !companyExpected) return
    setCompanySaveMsg(null)

    const isUnaffiliated = compAffiliationStatus === 'unaffiliated'
    const resolvedBrandId = isUnaffiliated ? null : (compBrandId && compBrandId !== '__other__' ? compBrandId : null)
    const resolvedAppBrandName = isUnaffiliated ? null : (compBrandId === '__other__' ? compAppBrandName.trim() || null : null)
    const resolvedCompanyId = isUnaffiliated ? null : (compCompanyId && compCompanyId !== '__other__' ? compCompanyId : null)
    const resolvedAppCompanyName = isUnaffiliated ? null : (compCompanyId === '__other__' ? compAppCompanyName.trim() || null : null)
    const effectiveDomain = domainOptions.length === 1 ? domainOptions[0] : compEmailDomain
    const resolvedEmail = isUnaffiliated ? null : (compEmailAccount.trim() ? `${compEmailAccount.trim()}@${effectiveDomain}` : null)

    const affiliationValuesChanged = savedAffiliationInfo !== null && (
      compAffiliationStatus !== savedAffiliationInfo.affiliationStatus ||
      resolvedBrandId !== savedAffiliationInfo.brandId ||
      resolvedAppBrandName !== savedAffiliationInfo.appBrandName ||
      resolvedCompanyId !== savedAffiliationInfo.companyId ||
      resolvedAppCompanyName !== savedAffiliationInfo.appCompanyName ||
      resolvedEmail !== savedAffiliationInfo.applicationEmail
    )
    const sendAffiliation = affiliationValuesChanged || compFcTypeExplicitlySelected

    // 認証リセット警告（active → pending への遷移が発生する場合）
    if (affiliationValuesChanged && companyExpected.status === 'active') {
      if (!window.confirm('所属情報を変更すると、プロフィールが審査待ち（非公開）に戻り、企業認証がリセットされます。続けますか？')) return
    }

    const body: Record<string, unknown> = { expected: companyExpected }

    // department（変更がある場合のみ含める）
    const newDept = isUnaffiliated ? null : (compDepartment.trim() || null)
    if (newDept !== ((companyExpected.department as string | null) ?? null)) {
      body.department = newDept
    }

    // affiliation
    if (sendAffiliation) {
      if (isUnaffiliated) {
        body.affiliation = { affiliation_status: 'unaffiliated' }
      } else {
        const aff: Record<string, unknown> = {
          affiliation_status: 'affiliated',
          company_email: resolvedEmail,
        }
        if (resolvedCompanyId) {
          aff.company_id = resolvedCompanyId
        } else {
          aff.company_id = '__other__'
          if (resolvedAppCompanyName) aff.application_company_name = resolvedAppCompanyName
        }
        if (resolvedBrandId) {
          aff.brand_id = resolvedBrandId
        } else if (resolvedAppBrandName) {
          aff.brand_id = resolvedBrandId
          aff.application_brand_name = resolvedAppBrandName
        }
        if (compFcType && (affiliationValuesChanged || compFcTypeExplicitlySelected)) {
          aff.application_fc_type = compFcType
        }
        body.affiliation = aff
      }
    }

    if (!sendAffiliation && !('department' in body)) {
      setCompanySaveMsg({ ok: false, text: '変更がありません' })
      return
    }

    setCompanySaving(true)
    try {
      const res = await fetch('/api/salesperson/company-settings', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(body),
      })
      const data = await res.json() as {
        ok?: boolean; error?: string; status?: string
        affiliationChanged?: boolean; needsEmailVerification?: boolean
        verificationState?: string; profile?: Record<string, unknown>; updated?: boolean
        company_name?: string | null
      }
      if (!res.ok || !data.ok) {
        setCompanySaveMsg({ ok: false, text: data.error ?? '保存に失敗しました' })
        return
      }
      if (data.profile) {
        setCompanyExpected(data.profile)
        setSavedAffiliationInfo({
          affiliationStatus: (data.profile.affiliation_status as 'affiliated' | 'unaffiliated') ?? 'affiliated',
          brandId: (data.profile.brand_id as string | null) ?? null,
          appBrandName: (data.profile.application_brand_name as string | null) ?? null,
          companyId: (data.profile.company_id as string | null) ?? null,
          appCompanyName: (data.profile.application_company_name as string | null) ?? null,
          applicationEmail: (data.profile.application_email as string | null) ?? null,
          fcType: (data.profile.application_fc_type as 'non_fc' | 'fc' | null) ?? null,
        })
        setCompFcTypeExplicitlySelected(false)
        savedAffiliatedStateRef.current = null
        setProfile((prev: any) => ({
          ...prev,
          status: data.status ?? prev.status,
          company_email_verified_at: data.profile!.company_email_verified_at,
          is_verified: data.profile!.is_verified,
          affiliation_status: data.profile!.affiliation_status,
          application_email: data.profile!.application_email,
          department: data.profile!.department,
          company_name: data.company_name !== undefined ? data.company_name : prev.company_name,
        }))
      }
      if (data.needsEmailVerification) {
        setCompEmailSending(true)
        const sendRes = await fetch('/api/salesperson/company-email/send', { method: 'POST' })
        const sendData = await sendRes.json() as { ok?: boolean; error?: string; delivery?: string }
        setCompEmailSending(false)
        const mockNote = sendData.delivery === 'mock' ? '（開発環境）' : ''
        if (sendRes.ok && sendData.ok) {
          setCompanySaveMsg({ ok: true, text: `保存しました。会社メールアドレスに確認メールを送りました${mockNote}。` })
        } else {
          setCompanySaveMsg({ ok: true, text: `保存しました。確認メールの送信に失敗しましたが、保存は完了しています。「確認メールを再送する」から再送してください。` })
        }
      } else {
        const msg = data.updated ? '保存しました' : '変更はありませんでした'
        setCompanySaveMsg({ ok: true, text: msg })
        setTimeout(() => setCompanySaveMsg((m) => (m?.text === msg ? null : m)), 3000)
      }
    } catch {
      setCompanySaveMsg({ ok: false, text: '通信に失敗しました。時間をおいて再度お試しください。' })
    } finally {
      setCompanySaving(false)
    }
  }

  const handleCopyQrUrl = async () => {
    await navigator.clipboard.writeText(`${window.location.origin}/review/${qrToken}`)
    setQrCopied(true)
    setTimeout(() => setQrCopied(false), 2000)
  }

  const handleCopyRequestMessage = async (message: string) => {
    try {
      await navigator.clipboard.writeText(message)
      setRequestCopyState('copied')
    } catch {
      // クリップボードを使えない環境では、表示中の文面を手動でコピーしてもらう
      setRequestCopyState('failed')
    }
    setTimeout(() => setRequestCopyState('idle'), 3000)
  }

  // 口コミの表示状態の変更（未確認 → 公開／非表示、公開 → 非表示）。理由は不要。判定・記録は DB 関数が行う
  const handleSetReviewDisplay = async (reviewId: string, next: DisplayState) => {
    if (reviewActionId) return
    setReviewActionId(reviewId)
    setReviewActionError(null)
    const supabase = createClient()
    const { error } = await supabase.rpc('salesperson_set_review_display', { p_review_id: reviewId, p_display_state: next })
    if (error) {
      setReviewActionError({ id: reviewId, message: reviewRpcErrorMessage(error.message) })
    } else {
      const { data: fresh, error: freshError } = await supabase.rpc('get_my_salesperson_reviews')
      if (freshError) {
        // 変更は完了しているため、画面上の状態だけ更新する（履歴は再読み込みで表示）
        setAnonReviews((prev) => prev.map((r) => r.id === reviewId ? { ...r, display_state: next, status: next === 'visible' ? 'visible' : 'hidden' } : r))
      } else {
        setAnonReviews((fresh ?? []) as MyReview[])
      }
    }
    setReviewActionId(null)
  }

  const onCropComplete = useCallback((_: Area, areaPixels: Area) => {
    setCroppedAreaPixels(areaPixels)
  }, [])

  const getCroppedBlob = (src: string, area: Area, maxBytes: number): Promise<Blob> =>
    new Promise((resolve, reject) => {
      const img = new Image()
      img.onload = () => {
        const canvas = document.createElement('canvas')
        const SIZE = 400
        canvas.width = SIZE
        canvas.height = SIZE
        canvas.getContext('2d')!.drawImage(img, area.x, area.y, area.width, area.height, 0, 0, SIZE, SIZE)
        let quality = 0.85
        const tryExport = () => {
          canvas.toBlob((blob) => {
            if (!blob) return reject(new Error('変換失敗'))
            if (blob.size <= maxBytes || quality <= 0.3) return resolve(blob)
            quality -= 0.1
            tryExport()
          }, 'image/jpeg', quality)
        }
        tryExport()
      }
      img.onerror = reject
      img.src = src
    })

  const handleFileSelect = (file: File) => {
    const url = URL.createObjectURL(file)
    setCropSrc(url)
    setCrop({ x: 0, y: 0 })
    setZoom(1)
  }

  const handleCropConfirm = async () => {
    if (!cropSrc || !croppedAreaPixels) return
    setImageUploading(true)
    setCropSrc(null)

    const blob = await getCroppedBlob(cropSrc, croppedAreaPixels, 524288).catch(() => null)
    URL.revokeObjectURL(cropSrc)
    if (!blob) { setImageUploading(false); return }

    const supabase = createClient()
    const { data: { user } } = await supabase.auth.getUser()
    if (!user) { setImageUploading(false); return }

    const path = `${user.id}/avatar.jpg`
    const { error } = await supabase.storage
      .from('profile-images')
      .upload(path, blob, { upsert: true, contentType: 'image/jpeg' })
    if (error) { setImageUploading(false); return }

    await supabase.from('salesperson_profiles').update({ profile_image_url: path }).eq('id', profile.id)
    setImagePath(path)
    const { data: signed } = await supabase.storage.from('profile-images').createSignedUrl(path, 300)
    setImageUrl(signed?.signedUrl ?? null)
    setImageUploading(false)
  }

  const handleSaveSettings = async () => {
    if (profileStale) return
    setSaveMsg('')
    const familyName = (form.family_name ?? '').trim()
    const givenName = (form.given_name ?? '').trim()
    if (!familyName || !givenName) { setSaveMsg('保存に失敗しました：姓と名を入力してください'); return }

    // フリガナ: 未登録のまま触らず、姓名も変えない通常保存では送らない（NULL のまま維持）
    const kanaEmpty = normalizeKana(form.family_name_kana ?? '') === '' && normalizeKana(form.given_name_kana ?? '') === ''
    let kanaPayload: { family_name_kana: string; given_name_kana: string } | null = null
    if (kanaEmpty && kanaRegistered) {
      setSaveMsg('保存に失敗しました：登録済みのフリガナは削除できません'); return
    }
    if (!kanaEmpty || nameChanged) {
      const kana = validateKanaPair(form.family_name_kana ?? '', form.given_name_kana ?? '')
      setForm((p: typeof form) => ({ ...p, family_name_kana: kana.family, given_name_kana: kana.given }))
      if (kana.error) { setSaveMsg(`保存に失敗しました：${kana.error}`); return }
      kanaPayload = { family_name_kana: kana.family, given_name_kana: kana.given }
    }
    if (nameChanged && !kanaConfirmed) {
      setSaveMsg('保存に失敗しました：氏名を変更した場合は、フリガナを確認してチェックを入れてください'); return
    }

    setSaving(true)
    const supabase = createClient()
    // real_name / name_initials は送らない（DB トリガーが姓名・フリガナから設定する）
    // department は company タブで管理するためここでは送らない
    const { error } = await supabase.from('salesperson_profiles').update({
      family_name: familyName,
      given_name: givenName,
      ...(kanaPayload ?? {}),
      bio: form.bio || null,
      area_prefecture: corePrefecture || null,
      core_city: form.core_city || null,
      contract_count: form.contract_count !== '' ? Number(form.contract_count) : null,
      specialty_styles: form.specialty_styles,
      qualifications: form.qualifications,
      specialties: form.specialties ?? [],
      available_prefectures: form.available_prefectures,
      sales_styles: form.sales_styles,
    }).eq('id', profile.id)
    if (error) {
      setSaving(false)
      setSaveMsg(
        error.code === '23514' ? '保存に失敗しました：氏名・フリガナの入力内容を確認してください'
          : error.code === '42501' ? '保存に失敗しました：変更できない項目が含まれています'
            : '保存に失敗しました'
      )
      return
    }

    // DB で正規化・同期された最新の値を再取得し、姓名変更の比較基準とフォームを更新する
    const { data: fresh, error: freshError } = await supabase.from('salesperson_profiles').select('*').eq('id', profile.id).maybeSingle()
    setSaving(false)
    if (freshError || !fresh) {
      // 保存は成功している。送信値から保存状態を推測せず、ページ再読み込みまで設定の再保存を止める
      setProfileStale(true)
      setSaveMsg(PROFILE_STALE_MSG)
    } else {
      setProfile(fresh)
      setForm((p: typeof form) => ({
        ...p,
        family_name: fresh.family_name ?? '',
        given_name: fresh.given_name ?? '',
        family_name_kana: fresh.family_name_kana ?? '',
        given_name_kana: fresh.given_name_kana ?? '',
      }))
      setKanaConfirmedKey(null)
      setSaveMsg('保存しました')
      setTimeout(() => setSaveMsg((m) => (m === '保存しました' ? '' : m)), 3000)
    }
    if (!AI_INTRO_PAUSED) {
      setAiMsg('AI紹介文を更新中...')
      fetch('/api/ai/generate-own-intro', { method: 'POST' })
        .then(async (res) => {
          const json = await res.json()
          if (!res.ok) setAiMsg(`AI生成エラー: ${json.error ?? res.status}`)
          else setAiMsg('AI紹介文を更新しました')
          setTimeout(() => setAiMsg(''), 5000)
        })
        .catch((e) => { setAiMsg(`AI生成エラー: ${e.message}`); setTimeout(() => setAiMsg(''), 5000) })
    }
  }

  const toggleTag = (field: 'specialty_styles' | 'qualifications' | 'available_prefectures', value: string) => {
    setForm((prev: any) => {
      const arr: string[] = prev[field] ?? []
      return {
        ...prev,
        [field]: arr.includes(value) ? arr.filter((v: string) => v !== value) : [...arr, value],
      }
    })
  }

  const addCustomTag = (field: 'specialty_styles' | 'qualifications' | 'available_prefectures', value: string) => {
    const v = value.trim()
    if (!v) return
    setForm((prev: any) => {
      const arr: string[] = prev[field] ?? []
      if (arr.includes(v)) return prev
      return { ...prev, [field]: [...arr, v] }
    })
  }

  if (loading) return (
    <div className="min-h-screen bg-stone-100 flex items-center justify-center text-gray-400">読み込み中...</div>
  )
  if (!profile) return null

  // 姓名変更の判定は、最後に保存（再取得）した値を基準にする
  const nameChanged =
    (form.family_name ?? '').trim() !== (profile.family_name ?? '') ||
    (form.given_name ?? '').trim() !== (profile.given_name ?? '')
  const kanaRegistered = profile.family_name_kana != null || profile.given_name_kana != null
  const kanaKey = `${(form.family_name ?? '').trim()}|${(form.given_name ?? '').trim()}|${normalizeKana(form.family_name_kana ?? '')}|${normalizeKana(form.given_name_kana ?? '')}`
  const kanaConfirmed = kanaConfirmedKey === kanaKey

  // 会社メールの確認状態（migration 適用前は列が無い）
  const hasCompanyEmailColumn = 'company_email_verified_at' in profile
  const companyEmailVerified = !!profile.company_email_verified_at
  // 施主向けページは公開VIEW（status='active' AND is_visible=true）に含まれる場合だけ表示できる
  const canPreview = profile.status === 'active' && profile.is_visible === true

  const displayName = profile.family_name && profile.given_name
    ? `${profile.family_name} ${profile.given_name}`
    : profile.real_name

  const reviewsByPhase = PHASE_META.reduce((acc, p) => {
    acc[p.key] = anonReviews.filter((r) => r.phase === p.key)
    return acc
  }, {} as Record<string, MyReview[]>)
  // 未確認制限の対象（有効な未確認口コミ）。DB 関数 is_salesperson_review_restricted と同じ条件
  const unconfirmedReviewCount = anonReviews.filter((r) => r.display_state === 'unconfirmed' && r.moderation_state === 'none').length

  return (
    <main className="min-h-screen bg-stone-100">
      <Header />

      <div className="max-w-2xl mx-auto px-6 py-8 space-y-4">

        {/* ステータスバナー（会社メールの確認状態は company_email_verified_at で判定する。is_verified はドメイン一致のみを表す） */}
        {profile.affiliation_status === 'unaffiliated' && (
          <div className="bg-stone-100 border border-stone-200 rounded-2xl px-5 py-4">
            <p className="text-sm font-semibold text-stone-600">現在、プロフィールは公開されません</p>
            <p className="text-xs text-stone-500 mt-0.5 leading-relaxed">
              無所属として登録されているため、プロフィールは公開されません。QRコードからの口コミ受付は引き続き可能です。
              所属会社に就職・転職した場合は、<button onClick={() => setTab('company')} className="underline text-stone-600 hover:text-stone-800">会社情報設定</button>から所属情報を更新してください。
            </p>
          </div>
        )}
        {profile.status === 'pending' && !hasCompanyEmailColumn && profile.affiliation_status !== 'unaffiliated' && (
          <div className="bg-amber-50 border border-amber-200 rounded-2xl px-5 py-4">
            <p className="text-sm font-semibold text-amber-700">運営の確認待ちです</p>
            <p className="text-xs text-amber-600 mt-0.5">プロフィールは運営の確認後に公開されます</p>
          </div>
        )}
        {profile.status === 'pending' && hasCompanyEmailColumn && !companyEmailVerified && profile.affiliation_status !== 'unaffiliated' && (
          <div className="bg-amber-50 border border-amber-200 rounded-2xl px-5 py-4">
            <p className="text-sm font-semibold text-amber-700">会社メールアドレスの確認が必要です</p>
            {profile.application_email ? (
              <p className="text-xs text-amber-700 mt-0.5 leading-relaxed">
                下記の会社メールアドレスに届いた確認メールのリンクを開き、ボタンを押してください。
                所属会社の登録ドメインと一致すれば自動で公開され、一致しない場合や「その他の会社」の場合は運営の確認後に公開されます。
                メールが見つからない場合は「確認メールを再送する」から再送できます。
              </p>
            ) : (
              <p className="text-xs text-amber-700 mt-0.5 leading-relaxed">
                会社メールアドレスが登録されていません。<button onClick={() => setTab('company')} className="underline text-amber-700 hover:text-amber-900">会社情報設定</button>から会社メールアドレスを入力してください。
              </p>
            )}
          </div>
        )}
        {profile.status === 'pending' && hasCompanyEmailColumn && companyEmailVerified && profile.affiliation_status !== 'unaffiliated' && (
          <div className="bg-blue-50 border border-blue-200 rounded-2xl px-5 py-4">
            <p className="text-sm font-semibold text-blue-700">運営の確認待ちです</p>
            <p className="text-xs text-blue-700 mt-0.5 leading-relaxed">
              会社メールアドレスの確認は完了しています。所属会社の登録ドメインとの一致を確認できなかったため、運営が所属を確認してから公開します。
            </p>
          </div>
        )}
        {profile.status === 'suspended' && (
          <div className="bg-gray-100 border border-gray-300 rounded-2xl px-5 py-4">
            <p className="text-sm font-semibold text-gray-600">一時停止中</p>
            <p className="text-xs text-gray-500 mt-0.5">現在プロフィールは公開されていません。詳しくは運営までお問い合わせください。</p>
          </div>
        )}
        {profile.status === 'rejected' && (
          <div className="bg-red-50 border border-red-200 rounded-2xl px-5 py-4">
            <p className="text-sm font-semibold text-red-600">審査否認</p>
            <p className="text-xs text-red-500 mt-0.5">登録は承認されませんでした。詳しくは運営までお問い合わせください。</p>
          </div>
        )}
        {profile.status === 'admin_hidden' && (
          <div className="bg-orange-50 border border-orange-200 rounded-2xl px-5 py-4">
            <p className="text-sm font-semibold text-orange-700">運営によりプロフィールが非公開になっています</p>
            <p className="text-xs text-orange-600 mt-0.5 leading-relaxed">
              現在、検索結果やプロフィールページには表示されていません。QRコードからの口コミ受付は引き続き可能です。
              再公開には運営側の対応が必要です。ご不明な点は運営までお問い合わせください。
            </p>
          </div>
        )}

        {/* 会社情報・メール確認は会社情報設定タブで管理 */}

        {/* ヘッダー */}
        <div className="bg-stone-50 rounded-2xl shadow-sm border border-stone-200 px-6 py-5 flex items-center justify-between gap-3">
          <div className="min-w-0">
            <p className="text-lg font-bold text-gray-800">{displayName}</p>
            <p className="text-xs text-gray-500 mt-0.5">{profile.company_name}</p>
          </div>
          {profile.status === 'active' && (
            <div className="flex items-center gap-2 shrink-0">
              {profile.is_visible
                ? <span className="text-xs bg-green-100 text-green-700 font-medium px-3 py-1 rounded-full whitespace-nowrap">✓ 公開中</span>
                : <span className="text-xs bg-gray-100 text-gray-500 font-medium px-3 py-1 rounded-full whitespace-nowrap">本人設定で非公開</span>
              }
              <button
                onClick={handleToggleVisibility}
                disabled={visibilityUpdating}
                className={`text-xs px-3 py-1 rounded-full border transition font-medium whitespace-nowrap ${
                  profile.is_visible
                    ? 'border-gray-300 text-gray-500 hover:bg-gray-100'
                    : 'border-teal-400 text-teal-600 hover:bg-teal-50'
                }`}
              >
                {visibilityUpdating ? '...' : profile.is_visible ? '一時停止' : '公開再開'}
              </button>
            </div>
          )}
        </div>

        {/* タブ */}
        <div className="flex bg-stone-200 rounded-xl p-1 gap-1 overflow-x-auto">
          {([
            { key: 'reviews', label: '口コミ管理' },
            { key: 'offers', label: `相談リクエスト${offersList.filter(o => o.status === 'new').length > 0 ? ` (${offersList.filter(o => o.status === 'new').length})` : ''}` },
            { key: 'settings', label: 'プロフィール設定' },
            { key: 'company', label: '会社情報設定' },
            { key: 'preview', label: '施主プレビュー' },
          ] as { key: Tab; label: string }[]).map((t) => (
            <button
              key={t.key}
              onClick={() => setTab(t.key)}
              className={`flex-1 shrink-0 whitespace-nowrap text-xs font-medium px-3 py-2 rounded-lg transition ${
                tab === t.key ? 'bg-white text-gray-800 shadow-sm' : 'text-gray-500 hover:text-gray-700'
              }`}
            >
              {t.label}
            </button>
          ))}
        </div>

        {/* ===== 口コミ管理タブ ===== */}
        {tab === 'reviews' && (
          <div className="space-y-4">
            {/* QRコード */}
            {/* 受付条件は DB の QR 口コミ RPC と同じ status（src/lib/reviewRequest.ts で管理） */}
            {isQrReviewAccepting(profile.status) && qrToken && (
              <div className="bg-stone-50 rounded-2xl shadow-sm border border-stone-200 p-6">
                <div className="mb-4">
                  <div className="flex items-center gap-2">
                    <p className="text-sm font-bold text-gray-700">口コミ投稿用QRコード</p>
                    <span className="text-[10px] font-medium text-stone-500 bg-stone-200 px-1.5 py-0.5 rounded">任意</span>
                  </div>
                  <p className="text-xs text-gray-400 mt-0.5 leading-relaxed">
                    お客様にQRコードを読み取ってもらうか、URLを送ると口コミ投稿ページが開きます。
                    口コミの依頼は任意です。プロフィールの公開状況とは別に、現在受け付けています。
                  </p>
                </div>
                <div className="flex flex-col items-center gap-4">
                  <div className="bg-white p-4 rounded-xl border border-stone-200 shadow-sm">
                    <QRCodeSVG
                      value={`${typeof window !== 'undefined' ? window.location.origin : 'https://ie-hitooshi.jp'}/review/${qrToken}`}
                      size={160}
                      bgColor="#ffffff"
                      fgColor="#1c1917"
                    />
                  </div>
                  <div className="flex gap-2 w-full">
                    <button
                      onClick={handleCopyQrUrl}
                      className="flex-1 text-sm border border-stone-300 text-gray-600 hover:bg-stone-100 font-medium py-2.5 rounded-xl transition"
                    >
                      {qrCopied ? '✓ コピー済み' : 'URLをコピー'}
                    </button>
                    <button
                      onClick={handleReissueQr}
                      disabled={qrReissuing}
                      className="flex-1 text-sm border border-red-200 text-red-500 hover:bg-red-50 disabled:opacity-50 font-medium py-2.5 rounded-xl transition"
                    >
                      {qrReissuing ? '再発行中...' : 'QRを再発行'}
                    </button>
                  </div>
                </div>

                {/* 使い方・依頼文（折りたたみ。既定は閉じた状態） */}
                <div className="mt-5 space-y-2">
                  <details className="group rounded-xl border border-stone-200 bg-white">
                    <summary className="cursor-pointer list-none px-4 py-3 text-xs font-semibold text-gray-600 flex items-center justify-between">
                      お客様の投稿手順・依頼するときのお願い
                      <span className="text-stone-400 transition group-open:rotate-180">▾</span>
                    </summary>
                    <div className="px-4 pb-4 space-y-3 text-xs text-gray-600 leading-relaxed">
                      <div>
                        <p className="font-semibold text-gray-700 mb-1">お客様の投稿手順</p>
                        <ol className="list-decimal pl-5 space-y-0.5">
                          <li>QRコードを読み取るか、お送りしたURLを開きます</li>
                          <li>口コミの対象となる担当者（あなた）を確認します</li>
                          <li>メールアドレスを入力し、届いた認証メールで認証します（パスワードの設定は不要です）</li>
                          <li>検討の段階を選び、評価とコメントを入力・確認して投稿します</li>
                        </ol>
                        <p className="text-stone-400 mt-1">同じお客様が同じ段階で再度投稿した場合は、新しい内容に置き換わります。</p>
                      </div>
                      <div>
                        <p className="font-semibold text-gray-700 mb-1">依頼するときのお願い</p>
                        <ul className="list-disc pl-5 space-y-0.5">
                          <li>満足度にかかわらず、担当したお客様に同じように依頼してください</li>
                          <li>高い評価や、特定の内容を書くようお願いしないでください</li>
                          <li>お客様の代わりに入力したり、投稿画面を操作したりしないでください</li>
                          <li>謝礼や特典と引き換えに投稿を依頼しないでください</li>
                        </ul>
                      </div>
                    </div>
                  </details>

                  {(() => {
                    const reviewUrl = `${typeof window !== 'undefined' ? window.location.origin : ''}/review/${qrToken}`
                    const requestMessage = buildReviewRequestMessage({
                      name: displayName,
                      company: profile.affiliation_status === 'unaffiliated' ? null : profile.company_name,
                      url: reviewUrl,
                    })
                    return (
                      <details className="group rounded-xl border border-stone-200 bg-white">
                        <summary className="cursor-pointer list-none px-4 py-3 text-xs font-semibold text-gray-600 flex items-center justify-between">
                          口コミ依頼文のひな形（LINE・メール用）
                          <span className="text-stone-400 transition group-open:rotate-180">▾</span>
                        </summary>
                        <div className="px-4 pb-4 space-y-2">
                          <p className="text-xs text-gray-400">必要に応じて編集してお使いください。</p>
                          <textarea
                            readOnly
                            value={requestMessage}
                            rows={14}
                            className="w-full text-xs text-gray-800 bg-stone-50 border border-stone-200 rounded-xl px-3 py-2 leading-relaxed resize-y"
                          />
                          <button
                            onClick={() => handleCopyRequestMessage(requestMessage)}
                            className="w-full text-sm border border-stone-300 text-gray-600 hover:bg-stone-100 font-medium py-2.5 rounded-xl transition"
                          >
                            {requestCopyState === 'copied' ? '✓ コピー済み' : '依頼文をコピー'}
                          </button>
                          {requestCopyState === 'failed' && (
                            <p className="text-xs text-amber-700">コピーできませんでした。上の文面を選択してコピーしてください。</p>
                          )}
                        </div>
                      </details>
                    )
                  })()}
                </div>
              </div>
            )}

            {/* 未確認の口コミ（未確認制限） */}
            {reviewsLoadError ? (
              <div className="bg-red-50 border border-red-200 rounded-2xl p-4">
                <p className="text-sm text-red-700">口コミを読み込めませんでした。ページを再読み込みしてください。</p>
              </div>
            ) : unconfirmedReviewCount > 0 && (
              <div className="bg-amber-50 border border-amber-200 rounded-2xl p-5 space-y-1.5">
                <p className="text-sm font-bold text-amber-800">未確認の口コミが {unconfirmedReviewCount}件あります</p>
                <p className="text-xs text-amber-800 leading-relaxed">
                  内容を確認し、「公開する」または「非表示にする」を選んでください。未確認の口コミがある間は、施主による新しいプロフィール開示・相談の送信と、相談の受諾ができません（すべて確認すると自動で解除されます）。
                </p>
                <p className="text-[11px] text-amber-700 leading-relaxed">
                  非表示にした口コミも、件数と平均評価には含まれます。非表示の件数・割合は施主にも表示されます。公開・非表示はいつでも切り替えられます。
                </p>
              </div>
            )}

            {/* フェーズ別口コミ */}
            {PHASE_META.map(({ key, label, badge }) => {
              const phaseRevs = reviewsByPhase[key] ?? []
              const visibleCount = phaseRevs.filter((r) => r.status === 'visible').length
              return (
                <div key={key} className="bg-stone-50 rounded-2xl shadow-sm border border-stone-200 p-6">
                  <div className="flex items-center justify-between mb-4">
                    <div className="flex items-center gap-2">
                      <span className={`text-xs font-medium px-2 py-0.5 rounded-full ${badge}`}>{label}</span>
                      <span className="text-xs text-gray-400">{visibleCount}/{phaseRevs.length}件公開中</span>
                    </div>
                  </div>
                  {phaseRevs.length === 0 ? (
                    <p className="text-sm text-gray-400">まだ口コミはありません</p>
                  ) : (
                    <div className="space-y-4">
                      {phaseRevs.map((r) => {
                        const adminHidden = r.moderation_state === 'violation'
                        const options = salespersonDisplayOptions(r.display_state, r.moderation_state)
                        const displayLabel = DISPLAY_STATE_LABELS[r.display_state as DisplayState] ?? r.display_state
                        const history = r.history ?? []
                        const busy = reviewActionId === r.id
                        return (
                        <div
                          key={r.id}
                          className={`rounded-xl border p-4 transition ${
                            adminHidden ? 'border-red-200 bg-white'
                            : r.display_state === 'unconfirmed' ? 'border-amber-300 bg-white'
                            : r.status === 'visible' ? 'border-stone-200 bg-white'
                            : 'border-stone-100 bg-stone-50'}`}
                        >
                          <div className="flex items-start justify-between gap-3">
                            <div className="flex-1 min-w-0">
                              <div className="flex flex-wrap items-center gap-1.5 mb-1.5">
                                {adminHidden ? (
                                  <span className="text-[11px] font-medium px-2 py-0.5 rounded-full bg-red-100 text-red-700">運営により非表示</span>
                                ) : (
                                  <span className={`text-[11px] font-medium px-2 py-0.5 rounded-full ${
                                    r.display_state === 'unconfirmed' ? 'bg-amber-100 text-amber-800'
                                    : r.display_state === 'visible' ? 'bg-green-100 text-green-700'
                                    : 'bg-stone-200 text-stone-600'}`}>{displayLabel}</span>
                                )}
                              </div>
                              {r.rating != null && (
                                <p className="text-sm text-amber-400 mb-1">
                                  {'★'.repeat(r.rating)}{'☆'.repeat(5 - r.rating)}
                                </p>
                              )}
                              <p className={`text-sm leading-relaxed whitespace-pre-wrap ${r.status === 'visible' || r.display_state === 'unconfirmed' ? 'text-gray-700' : 'text-gray-500'}`}>
                                {r.content}
                              </p>
                              <p className="text-xs text-gray-400 mt-1.5">
                                投稿日 {new Date(r.created_at).toLocaleDateString('ja-JP')}
                              </p>
                            </div>
                            {options.length > 0 && (
                              <div className="shrink-0 flex flex-col gap-1.5">
                                {options.includes('visible') && (
                                  <button
                                    onClick={() => handleSetReviewDisplay(r.id, 'visible')}
                                    disabled={reviewActionId !== null}
                                    className="text-xs font-medium px-3 py-1.5 rounded-lg bg-green-500 hover:bg-green-400 disabled:bg-gray-200 disabled:text-gray-500 text-white transition"
                                  >
                                    {busy ? '処理中...' : '公開する'}
                                  </button>
                                )}
                                {options.includes('concealed') && (
                                  <button
                                    onClick={() => handleSetReviewDisplay(r.id, 'concealed')}
                                    disabled={reviewActionId !== null}
                                    className="text-xs font-medium px-3 py-1.5 rounded-lg border border-stone-300 text-gray-600 hover:bg-stone-100 disabled:opacity-50 transition"
                                  >
                                    {busy ? '処理中...' : '非表示にする'}
                                  </button>
                                )}
                              </div>
                            )}
                          </div>

                          {reviewActionError?.id === r.id && (
                            <p className="text-xs text-red-600 mt-2">{reviewActionError.message}</p>
                          )}

                          {!adminHidden && r.display_state === 'concealed' && (
                            <p className="text-[11px] text-gray-400 mt-2">
                              非表示中です（本文は施主に表示されません。件数・平均評価には含まれます）。「公開する」でいつでも公開に戻せます。
                            </p>
                          )}

                          {adminHidden && (
                            <div className="mt-3 rounded-lg bg-red-50 border border-red-100 px-3 py-2.5 space-y-1">
                              <p className="text-xs font-semibold text-red-700">
                                運営がこの口コミを非表示にしました{r.moderated_at ? `（${new Date(r.moderated_at).toLocaleDateString('ja-JP')}）` : ''}
                              </p>
                              {r.moderation_reason && (
                                <p className="text-xs text-red-700 whitespace-pre-wrap">理由：{r.moderation_reason}</p>
                              )}
                              <p className="text-[11px] text-red-600">
                                この口コミは本文を表示せず、件数・平均評価・表示割合の集計からも除外しています。ご本人による表示状態の変更はできません。
                              </p>
                              <p className="text-[11px] text-red-600">
                                この措置についてのお問い合わせは、運営（{OPERATOR_CONTACT_EMAIL}）までご連絡ください。
                              </p>
                            </div>
                          )}

                          {history.length > 0 && (
                            <details className="mt-2">
                              <summary className="cursor-pointer text-[11px] text-gray-400">変更履歴（{history.length}件）</summary>
                              <ul className="mt-1.5 space-y-1">
                                {history.map((h, i) => (
                                  <li key={i} className="text-[11px] text-gray-500 leading-relaxed">
                                    {new Date(h.recorded_at).toLocaleString('ja-JP', { timeZone: 'Asia/Tokyo', year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit' })}
                                    {'　'}{historyActionLabel(h.action, h.to_display_state)}
                                    {h.reason && <span className="block pl-3 text-gray-400">理由：{h.reason}</span>}
                                  </li>
                                ))}
                              </ul>
                            </details>
                          )}
                        </div>
                        )
                      })}
                    </div>
                  )}
                </div>
              )
            })}
          </div>
        )}

        {/* ===== プロフィール設定タブ ===== */}
        {tab === 'settings' && (
          <div className="bg-stone-50 rounded-2xl shadow-sm border border-stone-200 p-6 space-y-6">

            {/* 顔写真 */}
            <div>
              <label className="text-xs text-gray-500 mb-2 block">顔写真</label>
              <div className="flex items-center gap-4">
                <div className="w-16 h-16 rounded-full overflow-hidden bg-gray-100 flex items-center justify-center text-3xl shrink-0">
                  {imageUrl
                    ? <img
                        src={imageUrl}
                        alt="プロフィール"
                        className="w-full h-full object-cover"
                        onError={() => {
                          setImageUrl(null)
                          if (!imagePath) return
                          createClient().storage.from('profile-images').createSignedUrl(imagePath, 300)
                            .then(({ data }) => { if (data?.signedUrl) setImageUrl(data.signedUrl) })
                        }}
                      />
                    : '👤'}
                </div>
                <label className={`cursor-pointer text-sm border border-stone-300 text-gray-600 hover:bg-stone-100 font-medium px-4 py-2 rounded-xl transition ${imageUploading ? 'opacity-50 pointer-events-none' : ''}`}>
                  {imageUploading ? 'アップロード中...' : '写真を選択'}
                  <input
                    type="file"
                    accept="image/jpeg,image/png,image/webp"
                    className="hidden"
                    onChange={(e) => { const f = e.target.files?.[0]; if (f) handleFileSelect(f); e.target.value = '' }}
                  />
                </label>
              </div>
              <p className="text-xs text-gray-400 mt-1.5">JPG・PNG・WebP、500KB以内</p>
            </div>

            {/* 氏名 */}
            <div className="grid grid-cols-2 gap-3">
              <div>
                <label className="text-xs text-gray-500 mb-1 block">姓</label>
                <input
                  value={form.family_name}
                  onChange={(e) => setForm((p: any) => ({ ...p, family_name: e.target.value }))}
                  className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm bg-white focus:outline-none focus:ring-2 focus:ring-orange-300"
                  placeholder="山田"
                />
              </div>
              <div>
                <label className="text-xs text-gray-500 mb-1 block">名</label>
                <input
                  value={form.given_name}
                  onChange={(e) => setForm((p: any) => ({ ...p, given_name: e.target.value }))}
                  className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm bg-white focus:outline-none focus:ring-2 focus:ring-orange-300"
                  placeholder="太郎"
                />
              </div>
            </div>

            {/* フリガナ */}
            <div>
              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="text-xs text-gray-500 mb-1 block">セイ（フリガナ）</label>
                  <input
                    value={form.family_name_kana ?? ''}
                    onChange={(e) => setForm((p: typeof form) => ({ ...p, family_name_kana: e.target.value }))}
                    onBlur={() => setForm((p: typeof form) => ({ ...p, family_name_kana: normalizeKana(p.family_name_kana ?? '') }))}
                    className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm bg-white focus:outline-none focus:ring-2 focus:ring-orange-300"
                    placeholder="ヤマダ"
                  />
                </div>
                <div>
                  <label className="text-xs text-gray-500 mb-1 block">メイ（フリガナ）</label>
                  <input
                    value={form.given_name_kana ?? ''}
                    onChange={(e) => setForm((p: typeof form) => ({ ...p, given_name_kana: e.target.value }))}
                    onBlur={() => setForm((p: typeof form) => ({ ...p, given_name_kana: normalizeKana(p.given_name_kana ?? '') }))}
                    className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm bg-white focus:outline-none focus:ring-2 focus:ring-orange-300"
                    placeholder="タロウ"
                  />
                </div>
              </div>
              <p className="text-xs text-gray-400 mt-1.5">
                {kanaRegistered
                  ? '全角カタカナで保存されます。修正はできますが、削除はできません。'
                  : 'フリガナ未登録です。氏名を変更する場合は入力が必要です（ひらがな入力も可）。'}
              </p>
              {nameChanged && (
                <label className="flex items-start gap-2 mt-2 text-xs text-gray-600">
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

            {/* 会社情報・部署は会社情報設定タブで管理 */}

            {/* 自己紹介 */}
            <div>
              <label className="text-xs text-gray-500 mb-1 block">自己紹介</label>
              <textarea
                value={form.bio}
                onChange={(e) => setForm((p: any) => ({ ...p, bio: e.target.value }))}
                rows={4}
                className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm bg-white resize-none focus:outline-none focus:ring-2 focus:ring-orange-300"
                placeholder="お客様の理想の暮らしを一緒に実現します。"
              />
            </div>

            {/* 累計成約数 */}
            <div>
              <label className="text-xs text-gray-500 mb-1 block">累計成約数（棟）</label>
              <input
                type="number"
                value={form.contract_count}
                onChange={(e) => setForm((p: any) => ({ ...p, contract_count: e.target.value }))}
                className="w-40 border border-stone-200 rounded-xl px-4 py-3 text-sm bg-white focus:outline-none focus:ring-2 focus:ring-orange-300"
                placeholder="50"
                min={0}
              />
            </div>

            {/* コアエリア */}
            <div>
              <label className="text-xs text-gray-500 mb-2 block">コアエリア（市区町村）</label>
              <div className="flex gap-2 mb-2">
                <select
                  value={corePrefecture}
                  onChange={(e) => { setCorePrefecture(e.target.value); setForm((p: any) => ({ ...p, core_city: '' })) }}
                  className="flex-1 border border-stone-200 rounded-xl px-3 py-2.5 text-sm bg-white focus:outline-none focus:ring-2 focus:ring-orange-300"
                >
                  <option value="">都道府県を選択</option>
                  {PREFECTURES.map((pref) => (
                    <option key={pref} value={pref}>{pref}</option>
                  ))}
                </select>
                <select
                  value={form.core_city}
                  onChange={(e) => setForm((p: any) => ({ ...p, core_city: e.target.value }))}
                  disabled={!corePrefecture}
                  className="flex-1 border border-stone-200 rounded-xl px-3 py-2.5 text-sm bg-white focus:outline-none focus:ring-2 focus:ring-orange-300 disabled:opacity-50"
                >
                  <option value="">市区町村を選択</option>
                  {(MUNICIPALITIES[corePrefecture] ?? []).map((city) => (
                    <option key={city} value={city}>{city}</option>
                  ))}
                </select>
              </div>
              {form.core_city && (
                <p className="text-xs text-orange-600 font-medium">選択中: {form.core_city}</p>
              )}
            </div>

            {/* 対応可能エリア（都道府県） */}
            <div>
              <label className="text-xs text-gray-500 mb-2 block">対応可能エリア（都道府県）</label>
              <div className="flex flex-wrap gap-1.5 mb-2">
                {PREFECTURES.map((pref) => (
                  <button
                    key={pref}
                    onClick={() => toggleTag('available_prefectures', pref)}
                    className={`text-xs px-2.5 py-1 rounded-full border transition ${
                      (form.available_prefectures ?? []).includes(pref)
                        ? 'bg-orange-500 text-white border-orange-500'
                        : 'bg-white text-gray-500 border-stone-200 hover:border-orange-300'
                    }`}
                  >
                    {pref}
                  </button>
                ))}
              </div>
            </div>

            {/* 得意分野 */}
            <div>
              <label className="text-xs text-gray-500 mb-2 block">得意分野</label>
              <div className="flex flex-wrap gap-1.5 mb-2">
                {SPECIALTY_OPTIONS.map((s) => (
                  <button
                    key={s}
                    onClick={() => toggleTag('specialty_styles', s)}
                    className={`text-xs px-2.5 py-1 rounded-full border transition ${
                      (form.specialty_styles ?? []).includes(s)
                        ? 'bg-orange-500 text-white border-orange-500'
                        : 'bg-white text-gray-500 border-stone-200 hover:border-orange-300'
                    }`}
                  >
                    {s}
                  </button>
                ))}
              </div>
            </div>

            {/* 所持資格 */}
            <div>
              <label className="text-xs text-gray-500 mb-2 block">所持資格</label>
              <div className="flex flex-wrap gap-1.5 mb-2">
                {QUALIFICATION_OPTIONS.map((q) => (
                  <button
                    key={q}
                    onClick={() => toggleTag('qualifications', q)}
                    className={`text-xs px-2.5 py-1 rounded-full border transition ${
                      (form.qualifications ?? []).includes(q)
                        ? 'bg-blue-500 text-white border-blue-500'
                        : 'bg-white text-gray-500 border-stone-200 hover:border-blue-300'
                    }`}
                  >
                    {q}
                  </button>
                ))}
              </div>
              <div className="flex gap-2">
                <input
                  value={qualInput}
                  onChange={(e) => setQualInput(e.target.value)}
                  onKeyDown={(e) => { if (e.key === 'Enter') { addCustomTag('qualifications', qualInput); setQualInput('') } }}
                  className="flex-1 border border-stone-200 rounded-xl px-3 py-2 text-xs bg-white focus:outline-none focus:ring-2 focus:ring-orange-300"
                  placeholder="その他を入力してEnter"
                />
              </div>
              {(form.qualifications ?? []).filter((q: string) => !QUALIFICATION_OPTIONS.includes(q)).map((q: string) => (
                <span key={q} className="inline-flex items-center gap-1 text-xs bg-blue-100 text-blue-600 px-2 py-0.5 rounded-full mt-1 mr-1">
                  {q}
                  <button onClick={() => toggleTag('qualifications', q)} className="ml-0.5 hover:text-red-500">×</button>
                </span>
              ))}
            </div>

            {/* 得意分野（相談に乗りやすい分野） */}
            <div>
              <label className="text-xs text-gray-500 mb-1 block">得意分野（本人が選択した相談に乗りやすい分野）</label>
              <p className="text-xs text-gray-400 mb-3">最大{MAX_SPECIALTIES}つまで選択できます。</p>
              <div className="flex flex-wrap gap-2">
                {SPECIALTIES_OPTIONS.map((item) => {
                  const selected = (form.specialties ?? []).includes(item)
                  const atLimit = (form.specialties ?? []).length >= MAX_SPECIALTIES
                  return (
                    <button
                      key={item}
                      type="button"
                      onClick={() => {
                        setForm((prev: any) => {
                          const arr: string[] = prev.specialties ?? []
                          if (arr.includes(item)) return { ...prev, specialties: arr.filter((v: string) => v !== item) }
                          if (arr.length >= MAX_SPECIALTIES) return prev
                          return { ...prev, specialties: [...arr, item] }
                        })
                      }}
                      disabled={!selected && atLimit}
                      className={`px-3 py-2 rounded-xl text-xs border transition-colors ${
                        selected
                          ? 'bg-orange-500 text-white border-orange-500'
                          : atLimit
                          ? 'bg-stone-50 text-stone-300 border-stone-100 cursor-not-allowed'
                          : 'bg-white text-gray-500 border-stone-200 hover:border-orange-300'
                      }`}
                    >
                      {item}
                    </button>
                  )
                })}
              </div>
              <p className="text-xs text-gray-400 mt-2">{(form.specialties ?? []).length}/{MAX_SPECIALTIES}つ選択中</p>
            </div>

            {/* 会話スタイル */}
            <div>
              <label className="text-xs text-gray-500 mb-3 block">会話スタイル</label>
              <div className="space-y-4">
                {SALES_STYLE_AXES.map(({ key, left, right }) => {
                  const val = (form.sales_styles ?? {})[key] ?? 3
                  return (
                    <div key={key}>
                      <div className="flex justify-between text-xs text-stone-500 mb-2">
                        <span>{left}</span>
                        <span>{right}</span>
                      </div>
                      <input
                        type="range"
                        min={1}
                        max={6}
                        value={val}
                        onChange={(e) => setForm((p: any) => ({
                          ...p,
                          sales_styles: { ...(p.sales_styles ?? {}), [key]: Number(e.target.value) }
                        }))}
                        className="w-full accent-orange-500"
                      />
                    </div>
                  )
                })}
              </div>
            </div>

            {/* 保存 */}
            <div className="pt-2">
              {saveMsg && (
                <p className={`text-sm mb-3 ${saveMsg.includes('失敗') || profileStale ? 'text-red-500' : 'text-green-600'}`}>
                  {saveMsg}
                </p>
              )}
              <button
                onClick={handleSaveSettings}
                disabled={saving || profileStale}
                className="w-full bg-orange-500 hover:bg-orange-400 disabled:bg-orange-300 text-white font-bold py-3 rounded-xl transition text-sm"
              >
                {saving ? '保存中...' : '変更を保存する'}
              </button>
              {aiMsg && (
                <p className={`text-xs mt-2 ${aiMsg.includes('エラー') ? 'text-red-500' : 'text-gray-400'}`}>
                  {aiMsg}
                </p>
              )}
            </div>
          </div>
        )}

        {/* ===== 相談リクエストタブ ===== */}
        {tab === 'offers' && (
          <div className="space-y-4">
            {/* 未確認制限: 相談の受諾は制限中（現在、受諾の操作は画面にない。受諾機能を追加する際は is_salesperson_review_restricted でサーバー側も判定する） */}
            {unconfirmedReviewCount > 0 && (
              <div className="bg-amber-50 border border-amber-200 rounded-2xl p-4">
                <p className="text-xs text-amber-800 leading-relaxed">
                  未確認の口コミが {unconfirmedReviewCount}件あるため、新しい相談の受付と相談の受諾を制限しています。「口コミ」タブで確認すると自動で解除されます。
                </p>
              </div>
            )}
            {offersList.length === 0 ? (
              <div className="bg-stone-50 rounded-2xl shadow-sm border border-stone-200 p-10 text-center space-y-2">
                <p className="text-2xl">📬</p>
                <p className="text-sm font-bold text-gray-600">相談リクエストはまだありません</p>
                <p className="text-xs text-gray-400 leading-relaxed">
                  施主が「相談したい」を送信すると、ここに表示されます。
                </p>
              </div>
            ) : (
              offersList.map((o) => (
                <div key={o.id} className="bg-stone-50 rounded-2xl shadow-sm border border-stone-200 p-5 space-y-3">
                  <div className="flex items-center justify-between">
                    <div>
                      <p className="text-sm font-bold text-gray-800">{o.contact_name}</p>
                      <p className="text-xs text-gray-500">{new Date(o.created_at).toLocaleDateString('ja-JP')}</p>
                    </div>
                    <span className={`text-xs px-2 py-0.5 rounded-full font-medium ${
                      o.status === 'new' ? 'bg-teal-100 text-teal-700' : 'bg-stone-100 text-stone-500'
                    }`}>
                      {o.status === 'new' ? '新着' : '対応済み'}
                    </span>
                  </div>
                  {(o.area || o.timing) && (
                    <div className="flex flex-wrap gap-3 text-xs text-gray-600">
                      {o.area && <span>📍 {o.area}</span>}
                      {o.timing && <span>🕐 {o.timing}</span>}
                    </div>
                  )}
                  <div className="bg-white rounded-xl border border-stone-100 px-4 py-3">
                    <p className="text-xs text-gray-400 mb-1">相談内容</p>
                    <p className="text-sm text-gray-700 leading-relaxed whitespace-pre-wrap">{o.message}</p>
                  </div>
                  <div className="bg-white rounded-xl border border-stone-100 px-4 py-3">
                    <p className="text-xs text-gray-400 mb-1">連絡先</p>
                    <p className="text-sm text-gray-700">{o.contact_email}</p>
                  </div>
                </div>
              ))
            )}
          </div>
        )}

        {/* ===== 会社情報設定タブ ===== */}
        {tab === 'company' && (
          <div className="bg-stone-50 rounded-2xl shadow-sm border border-stone-200 p-6 space-y-6">
            {(['suspended', 'rejected'] as string[]).includes(profile.status) && (
              <p className="text-xs text-gray-500 bg-gray-100 rounded-xl px-4 py-3">
                現在のステータスでは会社情報を編集できません。
              </p>
            )}

            {/* 所属状況 */}
            <div>
              <label className="text-xs text-gray-500 mb-2 block font-medium">所属状況</label>
              <div className="flex gap-4">
                {(['affiliated', 'unaffiliated'] as const).map((v) => (
                  <label key={v} className="flex items-center gap-2 text-sm cursor-pointer">
                    <input
                      type="radio"
                      name="compAffiliationStatus"
                      value={v}
                      checked={compAffiliationStatus === v}
                      onChange={() => handleCompAffiliationChange(v)}
                      disabled={(['suspended', 'rejected'] as string[]).includes(profile.status)}
                      className="accent-teal-500"
                    />
                    {v === 'affiliated' ? '在籍中' : '無所属'}
                  </label>
                ))}
              </div>
              {compAffiliationStatus === 'unaffiliated' && (
                <p className="text-xs text-stone-500 mt-1.5 leading-relaxed">
                  無所属の場合、プロフィールは公開されません。QRコードからの口コミ受付は引き続き可能です。
                </p>
              )}
            </div>

            {compAffiliationStatus === 'affiliated' && (
              <>
                {/* 住宅ブランド */}
                <div>
                  <label className="text-xs text-gray-500 mb-1 block font-medium">住宅ブランド</label>
                  <select
                    value={compBrandId}
                    onChange={(e) => handleCompBrandChange(e.target.value)}
                    disabled={(['suspended', 'rejected'] as string[]).includes(profile.status)}
                    className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm bg-white focus:outline-none focus:ring-2 focus:ring-orange-300 disabled:bg-stone-100 disabled:text-gray-500"
                  >
                    <option value="">-- 選択してください --</option>
                    {brands.map((b) => (
                      <option key={b.id} value={b.id}>{b.name}</option>
                    ))}
                    <option value="__other__">その他・未登録ブランド</option>
                  </select>
                  {compBrandId === '__other__' && (
                    <input
                      value={compAppBrandName}
                      onChange={(e) => setCompAppBrandName(e.target.value)}
                      disabled={(['suspended', 'rejected'] as string[]).includes(profile.status)}
                      className="mt-1.5 w-full border border-stone-200 rounded-xl px-4 py-3 text-sm bg-white focus:outline-none focus:ring-2 focus:ring-orange-300 disabled:bg-stone-100"
                      placeholder="ブランド名を入力"
                    />
                  )}
                </div>

                {/* 所属法人 */}
                <div>
                  <label className="text-xs text-gray-500 mb-1 block font-medium">所属法人</label>
                  <select
                    value={compCompanyId}
                    onChange={(e) => handleCompCompanyChange(e.target.value)}
                    disabled={(['suspended', 'rejected'] as string[]).includes(profile.status)}
                    className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm bg-white focus:outline-none focus:ring-2 focus:ring-orange-300 disabled:bg-stone-100 disabled:text-gray-500"
                  >
                    <option value="">-- 選択してください --</option>
                    {companyList.map((c) => (
                      <option key={c.id} value={c.id}>{c.name}</option>
                    ))}
                    <option value="__other__">その他・未登録法人</option>
                  </select>
                  {compCompanyId === '__other__' && (
                    <input
                      value={compAppCompanyName}
                      onChange={(e) => setCompAppCompanyName(e.target.value)}
                      disabled={(['suspended', 'rejected'] as string[]).includes(profile.status)}
                      className="mt-1.5 w-full border border-stone-200 rounded-xl px-4 py-3 text-sm bg-white focus:outline-none focus:ring-2 focus:ring-orange-300 disabled:bg-stone-100"
                      placeholder="法人名を入力"
                    />
                  )}
                </div>

                {/* FC区分 */}
                <div>
                  <label className="text-xs text-gray-500 mb-2 block font-medium">勤務先の運営形態（FC区分）</label>
                  <div className="flex gap-4">
                    {([{ v: 'non_fc', label: '直営・グループ会社' }, { v: 'fc', label: 'FC加盟店' }] as const).map(({ v, label }) => (
                      <label key={v} className="flex items-center gap-2 text-sm cursor-pointer">
                        <input
                          type="radio"
                          name="compFcType"
                          value={v}
                          checked={compFcType === v}
                          onChange={() => { setCompFcType(v); setCompFcTypeExplicitlySelected(true) }}
                          disabled={(['suspended', 'rejected'] as string[]).includes(profile.status)}
                          className="accent-teal-500"
                        />
                        {label}
                      </label>
                    ))}
                  </div>
                </div>

                {/* 所属詳細・部署 */}
                <div>
                  <label className="text-xs text-gray-500 mb-1 block font-medium">所属詳細・部署（任意）</label>
                  <input
                    value={compDepartment}
                    onChange={(e) => setCompDepartment(e.target.value)}
                    disabled={(['suspended', 'rejected'] as string[]).includes(profile.status)}
                    className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm bg-white focus:outline-none focus:ring-2 focus:ring-orange-300 disabled:bg-stone-100 disabled:text-gray-500"
                    placeholder="住宅営業部"
                  />
                </div>

                {/* 会社メールアドレス */}
                {hasCompanyEmailColumn && (
                  <div>
                    <label className="text-xs text-gray-500 mb-1 block font-medium">会社メールアドレス</label>
                    <div className="flex flex-col sm:flex-row items-stretch gap-1.5">
                      <div className="flex items-stretch gap-1.5 sm:flex-[3]">
                        <input
                          value={compEmailAccount}
                          onChange={(e) => setCompEmailAccount(e.target.value)}
                          disabled={(['suspended', 'rejected'] as string[]).includes(profile.status)}
                          className="flex-1 min-w-0 border border-stone-200 rounded-xl px-4 py-3 text-sm bg-white focus:outline-none focus:ring-2 focus:ring-orange-300 disabled:bg-stone-100 disabled:text-gray-500"
                          placeholder="taro.yamada"
                        />
                        <span className="flex items-center text-stone-500 font-medium flex-shrink-0">@</span>
                      </div>
                      <div className="flex-1 min-w-0 sm:flex-[2]">
                        {domainOptions.length === 0 && (
                          <input
                            value={compEmailDomain}
                            onChange={(e) => setCompEmailDomain(e.target.value)}
                            disabled={(['suspended', 'rejected'] as string[]).includes(profile.status)}
                            className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm bg-white focus:outline-none focus:ring-2 focus:ring-orange-300 disabled:bg-stone-100 disabled:text-gray-500"
                            placeholder="example.co.jp"
                          />
                        )}
                        {domainOptions.length === 1 && (
                          <div className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm bg-stone-100 text-gray-500 cursor-not-allowed">
                            {domainOptions[0]}
                          </div>
                        )}
                        {domainOptions.length > 1 && (
                          <select
                            value={compEmailDomain}
                            onChange={(e) => setCompEmailDomain(e.target.value)}
                            disabled={(['suspended', 'rejected'] as string[]).includes(profile.status)}
                            className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm bg-white focus:outline-none focus:ring-2 focus:ring-orange-300 disabled:bg-stone-100 disabled:text-gray-500"
                          >
                            <option value="">-- ドメインを選択 --</option>
                            {domainOptions.map((d: string) => (
                              <option key={d} value={d}>{d}</option>
                            ))}
                          </select>
                        )}
                      </div>
                    </div>
                    <p className="text-xs text-gray-400 mt-1 leading-relaxed">
                      所属会社の登録ドメインと一致し、メールアドレスの確認が完了すると企業認証（ドメイン一致）になります。
                    </p>
                  </div>
                )}

                {/* 企業認証状態 */}
                {hasCompanyEmailColumn && (
                  <div>
                    <label className="text-xs text-gray-500 mb-1 block font-medium">企業認証状態</label>
                    {!profile.application_email ? (
                      <p className="text-sm text-stone-500">会社メールアドレス未登録</p>
                    ) : !companyEmailVerified ? (
                      <div>
                        <span className="inline-block text-xs bg-amber-100 text-amber-700 font-medium px-3 py-1 rounded-full">メール未確認</span>
                        <p className="text-xs text-gray-500 mt-1.5 leading-relaxed">
                          会社メールアドレスに届いた確認メールのリンクを開き、ボタンを押してください。
                        </p>
                        {compEmailSendMsg && (
                          <p className={`text-xs mt-1.5 ${compEmailSendMsg.ok ? 'text-green-700' : 'text-red-500'}`}>{compEmailSendMsg.text}</p>
                        )}
                        <button
                          onClick={handleResendCompanyEmailInTab}
                          disabled={compEmailSending}
                          className="mt-2 text-xs px-3 py-1.5 rounded-lg border border-teal-400 text-teal-600 hover:bg-teal-50 disabled:opacity-50 transition font-medium"
                        >
                          {compEmailSending ? '送信中...' : '確認メールを再送する'}
                        </button>
                      </div>
                    ) : profile.is_verified ? (
                      <span className="inline-block text-xs bg-green-100 text-green-700 font-medium px-3 py-1 rounded-full">会社ドメイン一致</span>
                    ) : (
                      <div>
                        <span className="inline-block text-xs bg-blue-100 text-blue-700 font-medium px-3 py-1 rounded-full">運営確認待ち</span>
                        <p className="text-xs text-gray-500 mt-1.5 leading-relaxed">
                          会社メールアドレスの確認は完了しています。所属会社の登録ドメインとの一致が確認できなかったため、運営が所属を確認してから公開します。
                        </p>
                      </div>
                    )}
                  </div>
                )}
              </>
            )}

            {/* 保存ボタン */}
            {!(['suspended', 'rejected'] as string[]).includes(profile.status) && (
              <div className="pt-2">
                {companySaveMsg && (
                  <p className={`text-xs mb-3 ${companySaveMsg.ok ? 'text-green-700' : 'text-red-500'}`}>{companySaveMsg.text}</p>
                )}
                <button
                  onClick={handleSaveCompany}
                  disabled={companySaving}
                  className="w-full bg-teal-500 hover:bg-teal-600 disabled:opacity-50 text-white text-sm font-medium py-3 rounded-xl transition"
                >
                  {companySaving ? '保存中...' : '会社情報を保存する'}
                </button>
              </div>
            )}
          </div>
        )}

        {/* ===== 施主プレビュータブ ===== */}
        {/* 公開VIEWに含まれない状態（承認待ち・本人非公開・運営による非公開など）では詳細ページを表示できないため、プレビューへの導線を出さない */}
        {tab === 'preview' && !canPreview && (
          <div className="bg-stone-50 rounded-2xl shadow-sm border border-stone-200 p-6 text-center space-y-2">
            <span className="text-4xl block">🔒</span>
            <p className="text-sm font-bold text-gray-700">現在、施主向けページは表示されません</p>
            <p className="text-xs text-gray-400 leading-relaxed">
              {profile.status === 'admin_hidden' ? (
                <>運営によりプロフィールが非公開のため、施主プレビューは利用できません。<br />運営による再公開後にご利用いただけます。</>
              ) : profile.status === 'pending' ? (
                '施主プレビューはプロフィールの公開後に利用できます。'
              ) : profile.status === 'active' ? (
                '本人設定で非公開にしているため、施主プレビューは利用できません。公開を再開すると利用できます。'
              ) : (
                '現在の状態では施主プレビューは利用できません。'
              )}
            </p>
          </div>
        )}
        {tab === 'preview' && canPreview && (
          <div className="space-y-4">
            <div className="bg-stone-50 rounded-2xl shadow-sm border border-stone-200 p-6 text-center space-y-4">
              <span className="text-4xl block">👁️</span>
              <div>
                <p className="text-sm font-bold text-gray-700">施主に表示される画面を確認する</p>
                <p className="text-xs text-gray-400 mt-1 leading-relaxed">
                  施主（購入検討者）がプロフィールページを開いたときの表示を確認できます。<br />
                  有料開示前の表示を確認できます。
                </p>
              </div>
              <Link
                href={`/salesperson/${profile.id}?preview=1`}
                className="block w-full bg-orange-500 hover:bg-orange-400 text-white font-bold py-3 rounded-xl transition text-sm"
              >
                プレビューを開く
              </Link>
            </div>

            <div className="bg-amber-50 border border-amber-200 rounded-xl px-4 py-3">
              <p className="text-xs text-amber-700 leading-relaxed">
                プレビューは施主（未開示）の視点で表示されます。有料開示後のコンテンツ（実名・自己紹介・口コミ詳細）はプレビューには含まれません。
              </p>
            </div>
          </div>
        )}

      </div>

      {/* トリミングモーダル */}
      {cropSrc && (
        <div className="fixed inset-0 z-50 bg-black/80 flex flex-col">
          <div className="relative flex-1">
            <Cropper
              image={cropSrc}
              crop={crop}
              zoom={zoom}
              aspect={1}
              cropShape="round"
              showGrid={false}
              onCropChange={setCrop}
              onZoomChange={setZoom}
              onCropComplete={onCropComplete}
            />
          </div>
          <div className="bg-gray-900 px-6 py-5 space-y-3">
            <div className="flex items-center gap-3">
              <span className="text-white text-xs shrink-0">拡大</span>
              <input
                type="range"
                min={1}
                max={3}
                step={0.05}
                value={zoom}
                onChange={(e) => setZoom(Number(e.target.value))}
                className="flex-1 accent-orange-500"
              />
            </div>
            <div className="flex gap-3">
              <button
                onClick={() => { setCropSrc(null); URL.revokeObjectURL(cropSrc) }}
                className="flex-1 border border-gray-600 text-gray-300 font-medium py-3 rounded-xl text-sm"
              >
                キャンセル
              </button>
              <button
                onClick={handleCropConfirm}
                className="flex-1 bg-orange-500 hover:bg-orange-400 text-white font-bold py-3 rounded-xl text-sm"
              >
                この範囲で登録する
              </button>
            </div>
          </div>
        </div>
      )}
    </main>
  )
}

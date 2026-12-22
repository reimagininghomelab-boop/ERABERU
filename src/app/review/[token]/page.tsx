'use client'
import { useEffect, useRef, useState } from 'react'
import { useParams } from 'next/navigation'
import { createClient } from '@/lib/supabase'
import {
  clearPendingReviewAuth,
  getEmailAuthTime,
  loadPendingReviewAuth,
  normalizeEmail,
  savePendingReviewAuth,
} from '@/lib/reviewEmailAuth'

// 端末の時計のずれを許容する幅（Magic Link の認証時刻と、送信時刻の比較に使う）
const AUTH_CLOCK_SKEW_MS = 5 * 60 * 1000

const EMAIL_LINK_FAILED_MESSAGE =
  'メール認証を確認できませんでした。認証メールを送信したブラウザで、最新の認証メールのリンクを開いてください。うまくいかない場合は、もう一度認証メールを送信してください。'

type Step = 'salesperson-confirm' | 'email' | 'email-sent' | 'verifying' | 'form' | 'confirm'

type BrandChoice =
  | { status: 'confirmed'; brandId: string | null; brandName: string }
  | { status: 'other'; brandName: string }
  | { status: 'unknown' }

type BrandOption = { id: string; name: string }

const PHASES = [
  { value: 'pre_contract',   label: '検討・商談中', description: '契約前の打ち合わせについて' },
  { value: 'post_contract',  label: '契約後',       description: '契約後の対応について' },
  { value: 'after_start',    label: '着工後',       description: '着工後の現場対応について' },
  { value: 'after_handover', label: '引渡後',       description: '引渡し後のアフターフォローについて' },
] as const

type Phase = typeof PHASES[number]['value']

const RATING_LABELS = ['', '不満', 'やや不満', '普通', '満足', 'とても満足']

export default function AnonymousReviewPage() {
  const { token } = useParams()
  const [salesperson, setSalesperson] = useState<any>(null)
  const [notFound, setNotFound] = useState(false)
  const [loading, setLoading] = useState(true)

  const [step, setStep] = useState<Step>('salesperson-confirm')
  const [email, setEmail] = useState('')
  const [accessToken, setAccessToken] = useState<string | null>(null)
  // 今回のメール認証で確認できたメールアドレス（投稿の名義。フォームに表示し、API で照合する）
  const [verifiedEmail, setVerifiedEmail] = useState('')
  const [sendingOtp, setSendingOtp] = useState(false)
  // OTP入力（email-sent状態）
  const [otpCode, setOtpCode] = useState('')
  const [verifyingOtp, setVerifyingOtp] = useState(false)
  const [resendCountdown, setResendCountdown] = useState(0)

  const [phase, setPhase] = useState<Phase>('pre_contract')
  const [rating, setRating] = useState(0)
  const [content, setContent] = useState('')
  const [submitting, setSubmitting] = useState(false)
  const [done, setDone] = useState(false)
  const [error, setError] = useState('')
  const [alreadySubmitted, setAlreadySubmitted] = useState(false)
  const [consentAccepted, setConsentAccepted] = useState(false)

  // Brand selection state
  const [brandChoice, setBrandChoice] = useState<BrandChoice | null>(null)
  const [brandList, setBrandList] = useState<BrandOption[]>([])
  const [brandMode, setBrandMode] = useState<'current' | 'other' | 'unknown' | null>(null)
  const [otherBrandInput, setOtherBrandInput] = useState('')
  const [selectedOtherBrandId, setSelectedOtherBrandId] = useState<string>('')

  // 初期化（Magic Link の確認・担当者の読み込み）を、QR トークンごとに1回だけ実行する（BUG-03）。
  // 開発モードの StrictMode は effect を2回実行する。Magic Link の確認が並行して2回動くと、
  // 1回目が送信記録を消した後に2回目が読み出して失敗し、正常な認証をエラー画面で上書きしていた。
  // 本番でも、画面の非表示→再表示で effect が再実行されることがあるため、ref で重複を防ぐ。
  const initializedTokenRef = useRef<string | null>(null)

  useEffect(() => {
    const currentToken = token as string
    if (initializedTokenRef.current === currentToken) return
    initializedTokenRef.current = currentToken

    const searchParams = new URLSearchParams(window.location.search)
    if (searchParams.get('v') === '1') {
      processEmailVerification()
    } else {
      load()
    }
  }, [token])

  const fetchBrandList = async (supabase: ReturnType<typeof createClient>) => {
    const { data } = await supabase.from('brands').select('id, name').order('name')
    if (data) setBrandList(data)
  }

  const load = async () => {
    const supabase = createClient()
    const { data } = await supabase.rpc('get_salesperson_by_qr_token', { p_token: token as string })
    const salespersonData = Array.isArray(data) ? data[0] : null

    if (!salespersonData) {
      setNotFound(true)
    } else {
      setSalesperson(salespersonData)
      setStep('salesperson-confirm')
      fetchBrandList(supabase)
    }
    setLoading(false)
  }

  const processEmailVerification = async () => {
    setStep('verifying')

    // 認証リンクの失敗（使用済み・期限切れなど）は、URL の error パラメータで返ってくる
    const query = new URLSearchParams(window.location.search)
    const fragment = new URLSearchParams(window.location.hash.replace(/^#/, ''))
    const linkFailed = Boolean(
      query.get('error') || query.get('error_code') || fragment.get('error') || fragment.get('error_code')
    )

    const supabase = createClient()
    // getSession() は、URL の code の交換（クライアントの初期化）が終わるまで待つ
    const { data: { session } } = await supabase.auth.getSession()

    // URLをクリーンアップ
    window.history.replaceState({}, '', `/review/${token}`)

    // BUG-03: ブラウザに残っている既存のセッションを投稿者として使わない。
    // code の交換に失敗しても既存のセッションは残るため、次の3点をすべて満たすときだけ進む。
    //   1. このブラウザで、この QR の認証メールを送信した記録がある
    //   2. セッションのメールアドレスが、送信したメールアドレスと一致する
    //   3. セッションが、送信の後にメール認証（Magic Link・OTP）で作られている
    // 満たさない場合も既存のセッションはログアウトさせない（その人のログインのため）。
    const pending = loadPendingReviewAuth()
    const sessionEmail = normalizeEmail(session?.user?.email)
    const emailAuthTime = session?.access_token ? getEmailAuthTime(session.access_token) : null
    const verified =
      !linkFailed &&
      pending !== null &&
      pending.token === token &&
      !!session?.access_token &&
      sessionEmail !== '' &&
      sessionEmail === pending.email &&
      emailAuthTime !== null &&
      emailAuthTime * 1000 >= pending.sentAt - AUTH_CLOCK_SKEW_MS

    if (!verified || !session) {
      await load()
      setError(EMAIL_LINK_FAILED_MESSAGE)
      setStep('email')
      return
    }
    clearPendingReviewAuth()

    // access_token を保持しておき、フォーム送信時にサーバーで検証させる
    // signOut はここではなく投稿成功後に行う（先にsignOutするとtokenが無効になるため）
    const token_jwt = session.access_token
    setEmail(sessionEmail)
    setVerifiedEmail(sessionEmail)

    const { data } = await supabase.rpc('get_salesperson_by_qr_token', { p_token: token as string })
    const salespersonData = Array.isArray(data) ? data[0] : null

    if (!salespersonData) {
      setNotFound(true)
      setLoading(false)
      return
    }

    setSalesperson(salespersonData)
    setAccessToken(token_jwt)
    fetchBrandList(supabase)
    setStep('form')
    setLoading(false)
  }

  // OTPカウントダウンタイマー
  useEffect(() => {
    if (resendCountdown <= 0) return
    const timer = setTimeout(() => setResendCountdown(c => c - 1), 1000)
    return () => clearTimeout(timer)
  }, [resendCountdown])

  const sendOtp = async () => {
    if (!email.trim() || !email.includes('@')) {
      setError('正しいメールアドレスを入力してください')
      return
    }
    setSendingOtp(true)
    setError('')

    try {
      const supabase = createClient()
      const normalizedEmail = normalizeEmail(email)

      // BUG-03: 送信の前に、このブラウザに残っているセッションを破棄する（他の端末のログインには影響しない）
      await supabase.auth.signOut({ scope: 'local' })
      setAccessToken(null)
      setVerifiedEmail('')

      const sentAt = Date.now()
      const { error: otpError } = await supabase.auth.signInWithOtp({
        email: normalizedEmail,
        options: {
          emailRedirectTo: `${window.location.origin}/review/${token}?v=1`,
          shouldCreateUser: true,
        },
      })

      if (otpError) throw otpError
      // Magic Link で戻ったときに、送信したメールアドレスと照合するための記録
      savePendingReviewAuth({ email: normalizedEmail, token: token as string, sentAt })
      setOtpCode('')
      setResendCountdown(60)
      setStep('email-sent')
    } catch {
      setError('メールの送信に失敗しました。もう一度お試しください。')
    } finally {
      setSendingOtp(false)
    }
  }

  const handleVerifyOtpForReview = async () => {
    if (otpCode.length < 8) return
    setVerifyingOtp(true)
    setError('')
    const supabase = createClient()
    const normalizedEmail = normalizeEmail(email)
    const { data, error } = await supabase.auth.verifyOtp({
      email: normalizedEmail,
      token: otpCode,
      type: 'email',
    })
    if (error) {
      setError('認証コードが正しくないか、有効期限が切れています。再送してお試しください。')
      setVerifyingOtp(false)
      return
    }
    const session = data?.session
    // verifyOtp が返すセッションは入力したメールのものだが、念のため照合する（BUG-03）
    if (!session?.access_token || normalizeEmail(session.user?.email) !== normalizedEmail) {
      setError('認証に失敗しました。もう一度お試しください。')
      setVerifyingOtp(false)
      return
    }
    clearPendingReviewAuth()
    setVerifiedEmail(normalizedEmail)
    // 担当者データを取得してフォームへ遷移
    const { data: qrData } = await supabase.rpc('get_salesperson_by_qr_token', { p_token: token as string })
    const salespersonData = Array.isArray(qrData) ? qrData[0] : null
    if (!salespersonData) {
      setNotFound(true)
      setVerifyingOtp(false)
      return
    }
    setSalesperson(salespersonData)
    setAccessToken(session.access_token)
    fetchBrandList(supabase)
    setStep('form')
    setVerifyingOtp(false)
  }

  const resolveBrandChoice = (): BrandChoice | null => {
    if (brandMode === 'current' && salesperson?.brand_name) {
      return { status: 'confirmed', brandId: salesperson.brand_id ?? null, brandName: salesperson.brand_name }
    }
    if (brandMode === 'other') {
      if (selectedOtherBrandId === '__other__') {
        if (!otherBrandInput.trim()) return null
        return { status: 'other', brandName: otherBrandInput.trim() }
      }
      if (selectedOtherBrandId) {
        const found = brandList.find(b => b.id === selectedOtherBrandId)
        if (found) return { status: 'confirmed', brandId: found.id, brandName: found.name }
      }
      return null
    }
    if (brandMode === 'unknown') return { status: 'unknown' }
    return null
  }

  const handleSubmit = async () => {
    if (!accessToken || !verifiedEmail) return
    const bc = resolveBrandChoice()
    if (!bc) return
    setSubmitting(true)
    setError('')
    try {
      const brandPayload = bc.status === 'confirmed'
        ? { review_brand_id: bc.brandId, review_brand_name: bc.brandName, review_brand_status: 'confirmed' }
        : bc.status === 'other'
        ? { review_brand_id: null, review_brand_name: bc.brandName, review_brand_status: 'other' }
        : { review_brand_id: null, review_brand_name: null, review_brand_status: 'unknown' }

      const res = await fetch('/api/review/submit-email-verified', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        // expected_email は照合用。投稿者は API がアクセストークンを検証して決める（BUG-03）
        body: JSON.stringify({ token, rating, content, phase, access_token: accessToken, expected_email: verifiedEmail, consentAccepted, ...brandPayload }),
      })
      const json = await res.json()
      if (!res.ok) {
        if (json.duplicate) {
          setAlreadySubmitted(true)
        } else if (res.status === 401 || json.authMismatch) {
          // 認証を確認できない・認証したメールと一致しない → メール認証からやり直す
          setAccessToken(null)
          setVerifiedEmail('')
          setError(json.error ?? 'メール認証が確認できませんでした。もう一度最初からお試しください。')
          setStep('email')
        } else {
          setError(json.error ?? '投稿に失敗しました')
          setStep('form')
        }
      } else {
        // 投稿成功後にサインアウト（先にするとaccess_tokenが無効になるため）。
        // このブラウザのセッションだけを破棄し、投稿者の他の端末のログインには影響させない（F-4）
        const supabase = createClient()
        await supabase.auth.signOut({ scope: 'local' })
        clearPendingReviewAuth()
        setDone(true)
      }
    } catch {
      setError('通信エラーが発生しました')
      setStep('form')
    } finally {
      setSubmitting(false)
    }
  }

  // ローディング
  if (loading) {
    return (
      <div className="min-h-screen bg-stone-100 flex items-center justify-center text-gray-400">
        {step === 'verifying' ? 'メール認証を確認中...' : '読み込み中...'}
      </div>
    )
  }

  // QR無効
  if (notFound) {
    return (
      <div className="min-h-screen bg-stone-100 flex flex-col items-center justify-center gap-4 px-6">
        <span className="text-5xl">🚫</span>
        <p className="text-lg font-bold text-gray-700">このQRコードは無効です</p>
        <p className="text-sm text-gray-400 text-center">
          QRコードが再発行されたか、URLが正しくない可能性があります。<br />
          担当者に新しいQRコードを発行してもらってください。
        </p>
      </div>
    )
  }

  // 投稿済み
  if (alreadySubmitted) {
    return (
      <div className="min-h-screen bg-stone-100 flex flex-col items-center justify-center gap-6 px-6">
        <div className="w-full max-w-sm bg-white rounded-2xl border border-stone-200 p-8 space-y-4 text-center">
          <span className="text-4xl block">📧</span>
          <p className="text-base font-bold text-gray-700">投稿済みの口コミがあります</p>
          <p className="text-sm text-gray-500 leading-relaxed">
            このメールアドレスでは、すでにこの担当者への口コミが投稿されています。<br />
            内容の修正や削除を希望する場合は、お問い合わせください。
          </p>
        </div>
      </div>
    )
  }

  const displayName = salesperson
    ? (salesperson.family_name && salesperson.given_name
        ? `${salesperson.family_name} ${salesperson.given_name}`
        : salesperson.real_name)
    : ''

  // 投稿完了
  if (done) {
    return (
      <div className="min-h-screen bg-stone-100 flex flex-col items-center justify-center gap-6 px-6">
        <div className="text-center space-y-2">
          <span className="text-5xl block mb-2">✅</span>
          <p className="text-lg font-bold text-gray-700">口コミを受け付けました</p>
          <p className="text-sm text-gray-400">
            確認後に公開されます。ご協力ありがとうございました。
          </p>
        </div>

        <div className="w-full max-w-sm bg-white rounded-2xl border border-stone-200 p-6 space-y-4">
          <div>
            <p className="text-sm font-bold text-gray-700 mb-1">いえづくりのヒト推しに会員登録する</p>
            <p className="text-xs text-gray-400 leading-relaxed">
              住宅営業マンを口コミで選べるサービスです。登録・利用は無料です。
            </p>
          </div>
          <a
            href={`/auth/login?from=qr&mode=signup`}
            className="block w-full bg-orange-500 hover:bg-orange-400 text-white font-bold py-3 rounded-xl transition text-sm text-center"
          >
            無料で会員登録する
          </a>
          <a
            href={`/auth/login?from=qr`}
            className="block w-full text-center text-xs text-gray-400 hover:text-gray-600 transition"
          >
            すでにアカウントをお持ちの方はログイン
          </a>
        </div>
      </div>
    )
  }

  // ステップ数（UI表示用）
  const STEPS: Step[] = ['salesperson-confirm', 'email', 'form', 'confirm']
  const stepIndex = STEPS.indexOf(step === 'email-sent' ? 'email' : step)

  return (
    <main className="min-h-screen bg-stone-100">
      <div className="max-w-lg mx-auto px-6 py-10 space-y-6">

        {/* ヘッダー */}
        <div className="text-center space-y-1">
          <div className="inline-block bg-orange-100 text-orange-600 text-xs font-bold px-3 py-1 rounded-full mb-2">
            口コミ投稿
          </div>
          <p className="text-xl font-bold text-gray-800">{displayName}</p>
          {(salesperson?.company_name || salesperson?.department) && (
            <p className="text-sm text-gray-500">
              {salesperson?.company_name}
              {salesperson?.department && `・${salesperson.department}`}
            </p>
          )}
        </div>

        {/* ステップインジケーター */}
        {step !== 'email-sent' && (
          <div className="flex items-center justify-center gap-1">
            {['担当者確認', 'メール認証', '口コミ入力', '確認'].map((label, i) => (
              <div key={i} className="flex items-center gap-1">
                <div className={`flex items-center gap-1 text-xs font-medium ${i === stepIndex ? 'text-orange-500' : i < stepIndex ? 'text-gray-400' : 'text-gray-300'}`}>
                  <span className={`w-5 h-5 rounded-full flex items-center justify-center text-xs font-bold ${
                    i < stepIndex ? 'bg-gray-300 text-white' : i === stepIndex ? 'bg-orange-500 text-white' : 'bg-gray-200 text-gray-400'
                  }`}>{i + 1}</span>
                  <span className="hidden sm:inline">{label}</span>
                </div>
                {i < 3 && <div className="w-4 h-px bg-stone-200 mx-0.5" />}
              </div>
            ))}
          </div>
        )}

        {/* STEP 1: 担当者確認 */}
        {step === 'salesperson-confirm' && (
          <div className="bg-white rounded-2xl shadow-sm border border-stone-200 p-6 space-y-5">
            <div className="space-y-3">
              <p className="text-sm font-bold text-gray-700">口コミ対象の担当者</p>
              <div className="bg-stone-50 rounded-xl p-4 space-y-1">
                <p className="text-base font-bold text-gray-800">{displayName}</p>
                {(salesperson?.company_name || salesperson?.department) && (
                  <p className="text-sm text-gray-500">
                    {salesperson?.company_name}
                    {salesperson?.department && ` / ${salesperson.department}`}
                  </p>
                )}
              </div>
              <p className="text-xs text-gray-400 leading-relaxed">
                上記の担当者に対して口コミを投稿します。お間違えでなければ、下のボタンを押してください。
              </p>
            </div>

            <button
              onClick={() => setStep('email')}
              className="w-full bg-orange-500 hover:bg-orange-400 text-white font-bold py-4 rounded-xl transition text-sm"
            >
              この担当者への口コミを投稿する
            </button>
          </div>
        )}

        {/* STEP 2: メールアドレス入力 */}
        {step === 'email' && (
          <div className="bg-white rounded-2xl shadow-sm border border-stone-200 p-6 space-y-5">
            <div className="space-y-2">
              <p className="text-sm font-bold text-gray-700">本人確認のためのメール認証</p>
              <div className="bg-blue-50 border border-blue-100 rounded-xl px-4 py-3">
                <p className="text-xs text-blue-700 leading-relaxed">
                  メールアドレスは、口コミの本人確認・重複投稿防止のためだけに使用します。営業担当者や住宅会社に開示されることはありません。
                </p>
              </div>
            </div>

            <div className="space-y-2">
              <label className="text-xs text-gray-500 font-medium">
                メールアドレス <span className="text-red-400">*</span>
              </label>
              <input
                type="email"
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                onKeyDown={(e) => e.key === 'Enter' && sendOtp()}
                placeholder="example@email.com"
                className="w-full text-sm text-gray-800 border border-stone-200 rounded-xl px-4 py-3 focus:outline-none focus:ring-2 focus:ring-orange-300"
              />
            </div>

            {error && (
              <p className="text-sm text-red-500 bg-red-50 rounded-xl px-4 py-3">{error}</p>
            )}

            <button
              onClick={sendOtp}
              disabled={sendingOtp || !email.trim()}
              className="w-full bg-orange-500 hover:bg-orange-400 disabled:bg-gray-200 disabled:text-gray-400 text-white font-bold py-4 rounded-xl transition text-sm"
            >
              {sendingOtp ? '送信中...' : '認証メールを送る'}
            </button>

            <button
              onClick={() => { setStep('salesperson-confirm'); setError('') }}
              className="w-full text-center text-xs text-gray-400 hover:text-gray-600 transition py-1"
            >
              戻る
            </button>
          </div>
        )}

        {/* STEP 2b: メール送信済み・OTP入力 */}
        {step === 'email-sent' && (
          <div className="bg-white rounded-2xl shadow-sm border border-stone-200 p-6 space-y-4">
            <div className="text-center space-y-2">
              <span className="text-5xl block">📧</span>
              <p className="text-base font-bold text-gray-700">認証メールを送信しました</p>
              <p className="text-sm text-gray-500 leading-relaxed">
                <span className="font-medium text-gray-700">{email}</span> に送りました。<br />
                メールに記載された認証コードを入力するか、認証リンクを開いてください。
              </p>
            </div>

            <div className="space-y-2">
              <label className="block text-xs text-gray-500 font-medium">認証コード（8桁）</label>
              <input
                type="text"
                inputMode="numeric"
                autoComplete="one-time-code"
                value={otpCode}
                onChange={(e) => {
                  setOtpCode(e.target.value.replace(/\D/g, '').slice(0, 8))
                  setError('')
                }}
                placeholder="00000000"
                maxLength={8}
                className="w-full text-sm text-gray-800 border border-stone-200 rounded-xl px-4 py-3 text-center tracking-[0.3em] text-lg focus:outline-none focus:ring-2 focus:ring-orange-300"
                disabled={verifyingOtp}
              />
            </div>

            {error && (
              <p className="text-sm text-red-500 bg-red-50 rounded-xl px-4 py-3">{error}</p>
            )}

            <button
              onClick={handleVerifyOtpForReview}
              disabled={verifyingOtp || otpCode.length < 8}
              className="w-full bg-orange-500 hover:bg-orange-400 disabled:bg-gray-200 disabled:text-gray-400 text-white font-bold py-4 rounded-xl transition text-sm"
            >
              {verifyingOtp ? '認証中...' : '認証コードで認証する'}
            </button>

            <div className="bg-amber-50 border border-amber-100 rounded-xl px-4 py-3">
              <p className="text-xs text-amber-700 leading-relaxed">
                メールが届かない場合は、迷惑メールフォルダをご確認ください。
              </p>
            </div>

            <div className="text-center space-y-2">
              {resendCountdown > 0 ? (
                <p className="text-xs text-gray-400">{resendCountdown}秒後に再送できます</p>
              ) : (
                <button
                  onClick={sendOtp}
                  disabled={verifyingOtp || sendingOtp}
                  className="text-xs text-orange-500 hover:text-orange-600 underline disabled:opacity-50"
                >
                  {sendingOtp ? '送信中...' : '認証メールを再送する'}
                </button>
              )}
              <button
                onClick={() => { setStep('email'); setError(''); setOtpCode('') }}
                className="block w-full text-center text-xs text-gray-400 hover:text-gray-600 transition"
              >
                メールアドレスを変更する
              </button>
            </div>
          </div>
        )}

        {/* STEP 3: 口コミ入力フォーム */}
        {step === 'form' && (
          <div className="bg-white rounded-2xl shadow-sm border border-stone-200 p-6 space-y-5">

            <div className="bg-green-50 border border-green-100 rounded-xl px-4 py-2 space-y-1">
              <p className="text-xs text-green-700">
                この口コミは、メール認証済みの投稿として扱われます。
              </p>
              {verifiedEmail && (
                <p className="text-xs text-green-700">
                  認証済みのメールアドレス: <span className="font-medium break-all">{verifiedEmail}</span>
                  <br />
                  このアドレスで認証したアカウントの投稿として記録されます。心当たりがない場合は投稿せず、メール認証からやり直してください。
                </p>
              )}
            </div>

            <div>
              <p className="text-xs text-gray-500 font-medium mb-2">
                投稿するフェーズ <span className="text-red-400">*</span>
              </p>
              <div className="grid grid-cols-2 gap-2">
                {PHASES.map((p) => (
                  <button
                    key={p.value}
                    onClick={() => setPhase(p.value)}
                    className={`text-left px-3 py-2.5 rounded-xl border text-sm transition ${
                      phase === p.value
                        ? 'border-orange-400 bg-orange-50 text-orange-700 font-medium'
                        : 'border-stone-200 text-gray-600 hover:border-stone-300'
                    }`}
                  >
                    <p className="font-medium text-xs">{p.label}</p>
                    <p className="text-xs text-gray-400 mt-0.5 leading-snug">{p.description}</p>
                  </button>
                ))}
              </div>
            </div>

            {/* 家づくり当時の住宅ブランド */}
            <div>
              <p className="text-xs text-gray-500 font-medium mb-2">
                家づくり当時の住宅ブランド <span className="text-red-400">*</span>
              </p>
              <div className="space-y-2">
                {salesperson?.brand_name && (
                  <label className={`flex items-center gap-3 px-3 py-2.5 rounded-xl border text-sm cursor-pointer transition ${
                    brandMode === 'current' ? 'border-orange-400 bg-orange-50 text-orange-700 font-medium' : 'border-stone-200 text-gray-600 hover:border-stone-300'
                  }`}>
                    <input type="radio" name="brand" checked={brandMode === 'current'} onChange={() => { setBrandMode('current'); setSelectedOtherBrandId(''); setOtherBrandInput('') }} className="accent-orange-500" />
                    <span>{salesperson.brand_name}</span>
                  </label>
                )}
                <label className={`flex items-center gap-3 px-3 py-2.5 rounded-xl border text-sm cursor-pointer transition ${
                  brandMode === 'other' ? 'border-orange-400 bg-orange-50 text-orange-700 font-medium' : 'border-stone-200 text-gray-600 hover:border-stone-300'
                }`}>
                  <input type="radio" name="brand" checked={brandMode === 'other'} onChange={() => setBrandMode('other')} className="accent-orange-500" />
                  <span>{salesperson?.brand_name ? '別のブランド' : 'ブランドを選択'}</span>
                </label>
                {brandMode === 'other' && (
                  <div className="pl-7 space-y-2">
                    <select
                      value={selectedOtherBrandId}
                      onChange={(e) => { setSelectedOtherBrandId(e.target.value); if (e.target.value !== '__other__') setOtherBrandInput('') }}
                      className="w-full text-sm text-gray-800 border border-stone-200 rounded-xl px-4 py-2.5 focus:outline-none focus:ring-2 focus:ring-orange-300"
                    >
                      <option value="">選択してください</option>
                      {brandList
                        .filter(b => !salesperson?.brand_id || b.id !== salesperson.brand_id)
                        .map(b => <option key={b.id} value={b.id}>{b.name}</option>)}
                      <option value="__other__">その他（直接入力）</option>
                    </select>
                    {selectedOtherBrandId === '__other__' && (
                      <input
                        type="text"
                        value={otherBrandInput}
                        onChange={(e) => setOtherBrandInput(e.target.value)}
                        placeholder="住宅ブランド名を入力"
                        className="w-full text-sm text-gray-800 border border-stone-200 rounded-xl px-4 py-2.5 focus:outline-none focus:ring-2 focus:ring-orange-300"
                      />
                    )}
                  </div>
                )}
                <label className={`flex items-center gap-3 px-3 py-2.5 rounded-xl border text-sm cursor-pointer transition ${
                  brandMode === 'unknown' ? 'border-orange-400 bg-orange-50 text-orange-700 font-medium' : 'border-stone-200 text-gray-600 hover:border-stone-300'
                }`}>
                  <input type="radio" name="brand" checked={brandMode === 'unknown'} onChange={() => { setBrandMode('unknown'); setSelectedOtherBrandId(''); setOtherBrandInput('') }} className="accent-orange-500" />
                  <span>わからない・覚えていない</span>
                </label>
              </div>
            </div>

            <div>
              <p className="text-xs text-gray-500 font-medium mb-2">
                評価 <span className="text-red-400">*</span>
              </p>
              <div className="flex gap-2">
                {[1, 2, 3, 4, 5].map((star) => (
                  <button
                    key={star}
                    onClick={() => setRating(star)}
                    className={`text-3xl transition-transform hover:scale-110 ${
                      star <= rating ? 'text-amber-400' : 'text-gray-200'
                    }`}
                  >
                    ★
                  </button>
                ))}
              </div>
              {rating > 0 && (
                <p className="text-xs text-gray-400 mt-1">{RATING_LABELS[rating]}</p>
              )}
            </div>

            <div>
              <p className="text-xs text-gray-500 font-medium mb-2">
                コメント <span className="text-red-400">*</span>
              </p>
              <textarea
                value={content}
                onChange={(e) => setContent(e.target.value)}
                placeholder={`${displayName}さんとの打ち合わせはいかがでしたか？率直なご意見をお聞かせください。`}
                rows={5}
                className="w-full text-sm text-gray-800 border border-stone-200 rounded-xl px-4 py-3 resize-none focus:outline-none focus:ring-2 focus:ring-orange-300"
              />
              <p className="text-xs text-gray-300 mt-1 text-right">{content.length} 文字</p>
            </div>

            {error && (
              <p className="text-sm text-red-500 bg-red-50 rounded-xl px-4 py-3">{error}</p>
            )}

            <button
              onClick={() => { setBrandChoice(resolveBrandChoice()); setStep('confirm') }}
              disabled={rating === 0 || !content.trim() || !resolveBrandChoice()}
              className="w-full bg-orange-500 hover:bg-orange-400 disabled:bg-gray-200 disabled:text-gray-400 text-white font-bold py-4 rounded-xl transition text-sm"
            >
              入力内容を確認する
            </button>

            <p className="text-xs text-gray-300 text-center leading-relaxed">
              投稿された口コミは管理者が確認してから公開されます。<br />
              個人を特定できる情報は記載しないようにしてください。
            </p>
          </div>
        )}

        {/* STEP 4: 確認画面 */}
        {step === 'confirm' && (
          <div className="space-y-4">
            <div className="bg-white rounded-2xl shadow-sm border border-stone-200 p-6 space-y-4">
              <p className="text-sm font-bold text-gray-700">投稿内容の確認</p>

              <div className="space-y-4 text-sm">
                <div className="flex items-center justify-between py-3 border-b border-stone-100">
                  <p className="text-xs text-gray-400 w-16 shrink-0">フェーズ</p>
                  <p className="text-gray-700 font-medium">{PHASES.find(p => p.value === phase)?.label}</p>
                </div>
                <div className="flex items-center justify-between py-3 border-b border-stone-100">
                  <p className="text-xs text-gray-400 w-16 shrink-0">ブランド</p>
                  <p className="text-gray-700 font-medium">
                    {brandChoice?.status === 'confirmed' ? brandChoice.brandName
                      : brandChoice?.status === 'other' ? brandChoice.brandName
                      : 'わからない・覚えていない'}
                  </p>
                </div>
                <div className="flex items-center justify-between py-3 border-b border-stone-100">
                  <p className="text-xs text-gray-400 w-16 shrink-0">評価</p>
                  <div className="text-right">
                    <p className="text-amber-400 text-lg tracking-wide">
                      {'★'.repeat(rating)}{'☆'.repeat(5 - rating)}
                    </p>
                    <p className="text-xs text-gray-400 mt-0.5">{RATING_LABELS[rating]}</p>
                  </div>
                </div>

                <div className="py-3">
                  <p className="text-xs text-gray-400 mb-2">コメント</p>
                  <p className="text-gray-700 leading-relaxed whitespace-pre-wrap">{content}</p>
                </div>
              </div>
            </div>

            <div className="bg-amber-50 border border-amber-200 rounded-xl px-4 py-3">
              <p className="text-xs text-amber-700 leading-relaxed">
                投稿後の編集・削除はできません。内容をご確認のうえ送信してください。
              </p>
            </div>

            {/* 同意UI */}
            <div className="bg-stone-50 border border-stone-200 rounded-xl p-4 space-y-3">
              <p className="text-xs font-bold text-gray-700">投稿前にご確認ください</p>
              <ul className="text-xs text-gray-600 leading-relaxed space-y-1.5 list-disc list-inside">
                <li>投稿内容は、営業担当者のプロフィール表示、口コミ要約、サービス改善に利用される場合があります。</li>
                <li>投稿した文章そのものが、あなたの許可なく住宅会社に個別提供されたり、書籍・広告等に掲載されたりすることはありません。</li>
                <li>投稿内容は、個人が特定されないよう配慮したうえで、統計化・要約化された分析データとして営業改善等に活用される場合があります。</li>
                <li>口コミ等の情報はAIその他の自動処理技術により紹介文・要約文等の作成に利用される場合があります。</li>
                <li>個人を特定できる情報、事実確認が困難な断定表現、誹謗中傷、虚偽の内容、実体験に基づかない投稿は掲載できません。</li>
              </ul>
              <label className="flex items-start gap-3 cursor-pointer">
                <input
                  type="checkbox"
                  checked={consentAccepted}
                  onChange={(e) => setConsentAccepted(e.target.checked)}
                  className="mt-0.5 w-4 h-4 accent-orange-500 shrink-0"
                />
                <span className="text-xs text-gray-700 leading-relaxed">
                  上記の内容を確認し、
                  <a href="/terms" target="_blank" rel="noopener noreferrer" className="text-teal-600 hover:underline">利用規約</a>・
                  <a href="/privacy" target="_blank" rel="noopener noreferrer" className="text-teal-600 hover:underline">プライバシーポリシー</a>
                  に同意して投稿します。
                </span>
              </label>
            </div>

            {error && (
              <p className="text-sm text-red-500 bg-red-50 rounded-xl px-4 py-3">{error}</p>
            )}

            <div className="flex gap-3">
              <button
                onClick={() => { setStep('form'); setError('') }}
                disabled={submitting}
                className="flex-1 bg-stone-100 hover:bg-stone-200 disabled:opacity-50 text-gray-600 font-bold py-4 rounded-xl transition text-sm"
              >
                修正する
              </button>
              <button
                onClick={handleSubmit}
                disabled={submitting || !consentAccepted}
                className="flex-1 bg-orange-500 hover:bg-orange-400 disabled:bg-gray-200 disabled:text-gray-400 text-white font-bold py-4 rounded-xl transition text-sm"
              >
                {submitting ? '送信中...' : '投稿する'}
              </button>
            </div>
          </div>
        )}

      </div>
    </main>
  )
}

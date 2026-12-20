'use client'
import { useState, useEffect, Suspense } from 'react'
import { useSearchParams } from 'next/navigation'
import Link from 'next/link'
import { createClient } from '@/lib/supabase'

function isSafeRedirect(url: string): boolean {
  if (!url) return false
  if (!url.startsWith('/')) return false
  if (url.startsWith('//')) return false
  if (url.startsWith('/\\')) return false
  try {
    const decoded = decodeURIComponent(url)
    if (!decoded.startsWith('/')) return false
    if (decoded.startsWith('//')) return false
    if (decoded.startsWith('/\\')) return false
  } catch {
    return false
  }
  return true
}
function toJapanese(msg: string): string {
  if (msg.includes('Invalid login credentials')) return 'メールアドレスまたはパスワードが正しくありません。'
  if (msg.includes('Email not confirmed')) return 'メールアドレスが確認されていません。登録時のメールをご確認ください。'
  if (msg.includes('User already registered')) return 'このメールアドレスはすでに登録されています。'
  if (msg.includes('Password should be at least')) return 'パスワードは6文字以上で入力してください。'
  if (msg.includes('breach') || msg.includes('leaked')) return 'このパスワードは過去のデータ漏洩で流出したものです。別のパスワードに変更してください。'
  if (msg.includes('rate limit') || msg.includes('too many')) return 'ログイン試行が多すぎます。しばらく待ってから再試行してください。'
  return msg
}

const DUPLICATE_ACCOUNT_NOTICE = '同じメールアドレスで複数のアカウントを作成することはできません。'

function LoginContent() {
  const searchParams = useSearchParams()
  const fromQr = searchParams.get('from') === 'qr'
  const initialMode = searchParams.get('mode') === 'signup' ? 'signup' : 'login'

  const [mode, setMode] = useState<'login' | 'signup' | 'reset'>(initialMode)
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [error, setError] = useState('')
  const [message, setMessage] = useState('')
  const [loading, setLoading] = useState(false)
  const [consentAccepted, setConsentAccepted] = useState(false)
  const [qrLinked, setQrLinked] = useState(false)
  // OTP認証（施主signup後）
  const [otpStep, setOtpStep] = useState(false)
  const [otpCode, setOtpCode] = useState('')
  const [verifyingOtp, setVerifyingOtp] = useState(false)
  const [signupEmail, setSignupEmail] = useState('')
  const [resendCountdown, setResendCountdown] = useState(0)

  // OTPカウントダウンタイマー
  useEffect(() => {
    if (resendCountdown <= 0) return
    const timer = setTimeout(() => setResendCountdown(c => c - 1), 1000)
    return () => clearTimeout(timer)
  }, [resendCountdown])

  // すでにログイン済みなら適切なページへリダイレクト。OTP入力中状態をリロード後に復元
  useEffect(() => {
    if (fromQr) return
    const supabase = createClient()
    // OTP入力中状態の復元（リロード対応）
    const savedOtpEmail = sessionStorage.getItem('buyer_otp_email')
    if (savedOtpEmail) {
      setSignupEmail(savedOtpEmail)
      setEmail(savedOtpEmail)
      setMode('signup')
      setOtpStep(true)
    }
    supabase.auth.getUser().then(async ({ data: { user } }) => {
      if (!user) return
      sessionStorage.removeItem('buyer_otp_email')
      const redirectParam = searchParams.get('redirect')
      if (redirectParam && isSafeRedirect(redirectParam)) { window.location.href = redirectParam; return }
      const { data: sp } = await supabase
        .from('salesperson_profiles').select('id').eq('user_id', user.id).maybeSingle()
      window.location.href = sp ? '/salesperson/dashboard' : '/search'
    })
  }, [fromQr, searchParams])

  // QR経由ログイン後: 口コミ紐づけ＋本サイトリンク表示
  useEffect(() => {
    if (!fromQr) return
    const supabase = createClient()
    const { data: { subscription } } = supabase.auth.onAuthStateChange(async (event, session) => {
      if ((event === 'SIGNED_IN') && session?.access_token) {
        try {
          await fetch('/api/review/link-to-user', {
            method: 'POST',
            headers: { Authorization: `Bearer ${session.access_token}` },
          })
        } catch {
          // 紐づけ失敗してもログイン自体は成功扱い
        }
        setQrLinked(true)
      }
    })
    return () => subscription.unsubscribe()
  }, [fromQr])

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault()
    setError('')
    setMessage('')
    setLoading(true)

    try {
      const supabase = createClient()

      if (mode === 'login') {
        const { data: signInData, error } = await supabase.auth.signInWithPassword({ email, password })
        if (error) {
          setError(toJapanese(error.message))
        } else if (!fromQr) {
          // セッション確立後にアカウント種別を判定して直接リダイレクト（race condition 回避）
          const user = signInData.user
          const redirectParam = searchParams.get('redirect')
          if (redirectParam && isSafeRedirect(redirectParam)) {
            window.location.href = redirectParam
            return
          } else if (user) {
            const { data: sp } = await supabase
              .from('salesperson_profiles')
              .select('id')
              .eq('user_id', user.id)
              .maybeSingle()
            window.location.href = sp ? '/salesperson/dashboard' : '/search'
            return
          } else {
            window.location.href = '/'
            return
          }
        }
        // fromQr の場合は onAuthStateChange が SIGNED_IN を拾って qrLinked = true にする
      } else if (mode === 'signup') {
        if (!consentAccepted) {
          setError('利用規約およびプライバシーポリシーへの同意が必要です')
          setLoading(false)
          return
        }
        const { error } = await supabase.auth.signUp({
          email,
          password,
          options: {
            data: {
              terms_agreed_at: new Date().toISOString(),
              terms_version: 'terms_1.0',
              privacy_version: 'privacy_1.0',
            },
          },
        })
        if (error && !error.message.includes('already registered')) {
          setError(error.message)
        } else {
          sessionStorage.setItem('buyer_otp_email', email)
          setSignupEmail(email)
          setOtpStep(true)
          setOtpCode('')
          setResendCountdown(60)
        }
      } else {
        const { error } = await supabase.auth.resetPasswordForEmail(email, {
          redirectTo: `${window.location.origin}/auth/reset`,
        })
        if (error) {
          setError(error.message)
        } else {
          setMessage('パスワードリセット用のメールを送信しました。')
        }
      }
    } catch {
      setError('エラーが発生しました。もう一度お試しください。')
    } finally {
      setLoading(false)
    }
  }

  const handleVerifyOtp = async () => {
    if (otpCode.length < 8) return
    setVerifyingOtp(true)
    setError('')
    const supabase = createClient()
    const { data, error } = await supabase.auth.verifyOtp({ email: signupEmail, token: otpCode, type: 'email' })
    if (error) {
      setError('認証コードが正しくないか、有効期限が切れています。再送してお試しください。')
      setVerifyingOtp(false)
      return
    }
    sessionStorage.removeItem('buyer_otp_email')
    const user = data?.user
    const redirectParam = searchParams.get('redirect')
    if (redirectParam && isSafeRedirect(redirectParam)) {
      window.location.href = redirectParam
      return
    } else if (user) {
      const { data: sp } = await supabase
        .from('salesperson_profiles').select('id').eq('user_id', user.id).maybeSingle()
      window.location.href = sp ? '/salesperson/dashboard' : '/search'
      return
    }
    window.location.href = '/'
  }

  const handleResendOtp = async () => {
    setOtpCode('')
    setError('')
    setResendCountdown(60)
    const supabase = createClient()
    const { error } = await supabase.auth.resend({ type: 'signup', email: signupEmail })
    if (error) {
      setError(error.message.includes('rate') || error.message.includes('too many')
        ? '再送まで少し時間をおいてください。'
        : '再送に失敗しました。')
      setResendCountdown(0)
    }
  }

  // QR経由でログイン成功後: 紐づけ完了 → 本サイトリンクを表示
  if (fromQr && qrLinked) {
    return (
      <main className="min-h-screen bg-stone-100 flex flex-col items-center justify-center gap-6 px-6">
        <div className="text-center space-y-2">
          <span className="text-5xl block mb-2">🎉</span>
          <p className="text-lg font-bold text-gray-700">ログイン完了！</p>
          <p className="text-sm text-gray-400">
            口コミがアカウントに紐づけられました。
          </p>
        </div>
        <div className="w-full max-w-sm bg-white rounded-2xl border border-stone-200 p-6 space-y-4">
          <p className="text-sm text-gray-600 leading-relaxed">
            いえづくりのヒト推しでは口コミをもとに住宅営業マンを比較・検索できます。
          </p>
          <a
            href="/"
            className="block w-full bg-orange-500 hover:bg-orange-400 text-white font-bold py-3 rounded-xl transition text-sm text-center"
          >
            いえづくりのヒト推しで営業マンを探す
          </a>
        </div>
      </main>
    )
  }

  return (
    <main className="min-h-screen bg-stone-100">
      {/* ヘッダー */}
      <header className="bg-gray-900 px-6 py-4">
        <div className="max-w-5xl mx-auto flex items-baseline gap-2">
          <Link href="/" className="text-lg font-black text-white tracking-tight">いえづくりのヒト推し</Link>
          <span className="text-xs text-gray-400">注文住宅の担当者選び</span>
        </div>
      </header>

      <div className="max-w-sm mx-auto px-6 py-16">
        {fromQr && (
          <div className="mb-6 bg-orange-50 border border-orange-200 rounded-xl px-4 py-3">
            <p className="text-xs text-orange-700 leading-relaxed">
              いえづくりのヒト推しに登録・ログインすると、投稿した口コミがアカウントに紐づけられます。
            </p>
          </div>
        )}

        <h2 className="text-2xl font-bold text-gray-800 mb-2">
          {mode === 'login' ? 'ログイン' : mode === 'signup' ? 'アカウント作成' : 'パスワードをお忘れですか？'}
        </h2>
        <p className="text-sm text-gray-500 mb-8">
          {mode === 'login'
            ? '営業マンへのオファーにはログインが必要です'
            : mode === 'signup' && otpStep
            ? 'メールに届いた認証コードを入力してください'
            : mode === 'signup'
            ? '無料でアカウントを作成できます'
            : 'メールアドレスを入力するとリセット用のリンクを送信します'}
        </p>

        {/* OTP入力UI（signup後） */}
        {mode === 'signup' && otpStep && (
          <div className="space-y-4">
            <div className="text-center">
              <div className="text-4xl mb-3">📧</div>
              <p className="text-sm text-gray-500 leading-relaxed">
                <span className="font-medium text-gray-700">{signupEmail}</span><br />
                に8桁の認証コードを記載したメールを送りました。
              </p>
            </div>
            <div>
              <label className="text-xs text-gray-500 mb-1 block">認証コード（8桁）</label>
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
                className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 bg-stone-50 text-center tracking-[0.3em] text-lg focus:outline-none focus:ring-2 focus:ring-orange-300"
                disabled={verifyingOtp}
              />
            </div>
            {error && <p className="text-sm text-red-500">{error}</p>}
            <button
              onClick={handleVerifyOtp}
              disabled={verifyingOtp || otpCode.length < 8}
              className="w-full bg-orange-500 hover:bg-orange-400 disabled:bg-orange-300 text-white font-bold py-3 rounded-xl transition text-sm"
            >
              {verifyingOtp ? '認証中...' : 'メールアドレスを認証する'}
            </button>
            <div className="text-center space-y-2">
              {resendCountdown > 0 ? (
                <p className="text-xs text-gray-400">{resendCountdown}秒後に再送できます</p>
              ) : (
                <button
                  onClick={handleResendOtp}
                  disabled={verifyingOtp}
                  className="text-xs text-orange-500 hover:text-orange-600 underline"
                >
                  認証コードを再送する
                </button>
              )}
              <button
                onClick={() => {
                  setOtpStep(false)
                  setOtpCode('')
                  setError('')
                  setResendCountdown(0)
                  sessionStorage.removeItem('buyer_otp_email')
                  setConsentAccepted(false)
                }}
                className="block w-full text-center text-xs text-gray-400 hover:text-gray-600"
              >
                メールアドレスを変更する
              </button>
            </div>
            <p className="text-xs text-gray-400 text-center">認証コードは60分間有効です。</p>
          </div>
        )}

        {/* 通常フォーム（OTP入力中は非表示） */}
        {!(mode === 'signup' && otpStep) && (
          <>
            <form onSubmit={handleSubmit} className="space-y-4">
              <div>
                <label className="text-xs text-gray-500 mb-1 block">メールアドレス</label>
                <input
                  type="email"
                  value={email}
                  onChange={(e) => setEmail(e.target.value)}
                  required
                  className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 bg-stone-50 focus:outline-none focus:ring-2 focus:ring-orange-300"
                  placeholder="example@mail.com"
                />
              </div>

              {mode !== 'reset' && (
                <div>
                  <label className="text-xs text-gray-500 mb-1 block">パスワード</label>
                  <input
                    type="password"
                    value={password}
                    onChange={(e) => setPassword(e.target.value)}
                    required
                    minLength={6}
                    className="w-full border border-stone-200 rounded-xl px-4 py-3 text-sm text-gray-800 bg-stone-50 focus:outline-none focus:ring-2 focus:ring-orange-300"
                    placeholder="6文字以上"
                  />
                </div>
              )}

              {mode === 'signup' && <p className="text-xs text-gray-500">{DUPLICATE_ACCOUNT_NOTICE}</p>}

              {mode === 'signup' && (
                <label className="flex items-start gap-3 cursor-pointer">
                  <input
                    type="checkbox"
                    checked={consentAccepted}
                    onChange={(e) => setConsentAccepted(e.target.checked)}
                    className="mt-0.5 w-4 h-4 accent-orange-500 shrink-0"
                  />
                  <span className="text-xs text-gray-600 leading-relaxed">
                    <a href="/terms" target="_blank" rel="noopener noreferrer" className="text-teal-600 hover:underline">利用規約</a>
                    および
                    <a href="/privacy" target="_blank" rel="noopener noreferrer" className="text-teal-600 hover:underline">プライバシーポリシー</a>
                    に同意して登録します。
                  </span>
                </label>
              )}

              {error && <p className="text-sm text-red-500">{error}</p>}
              {message && <p className="text-sm text-green-600">{message}</p>}

              <button
                type="submit"
                disabled={loading || (mode === 'signup' && !consentAccepted)}
                className="w-full bg-orange-500 hover:bg-orange-400 disabled:bg-orange-300 text-white font-bold py-3 rounded-xl transition text-sm"
              >
                {loading ? '処理中...' : mode === 'login' ? 'ログイン' : mode === 'signup' ? 'アカウントを作成' : 'リセットメールを送る'}
              </button>
            </form>

            {mode === 'login' && (
              <button
                onClick={() => { setMode('reset'); setError(''); setMessage('') }}
                className="w-full text-center text-xs text-gray-400 hover:text-gray-600 transition mt-4"
              >
                パスワードをお忘れの方はこちら
              </button>
            )}
            <button
              onClick={() => { setMode(mode === 'login' ? 'signup' : 'login'); setError(''); setMessage(''); setConsentAccepted(false) }}
              className="w-full text-center text-sm text-gray-400 hover:text-gray-600 transition mt-3"
            >
              {mode === 'login' ? 'アカウントをお持ちでない方はこちら →' : 'ログインはこちら →'}
            </button>
          </>
        )}
      </div>
    </main>
  )
}

export default function LoginPage() {
  return (
    <Suspense>
      <LoginContent />
    </Suspense>
  )
}

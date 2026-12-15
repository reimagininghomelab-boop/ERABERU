'use client'
import { useEffect, useRef, useState } from 'react'
import Link from 'next/link'
import Header from '@/components/Header'

const RESULT_MESSAGES: Record<string, string> = {
  published: '会社メールアドレスを確認しました。所属会社の登録ドメインと一致したため、プロフィールが公開されました。',
  verified_pending: '会社メールアドレスの確認が完了しました。登録内容を運営が確認します。確認が完了するまで、プロフィールは一般公開されません。',
  verified: '会社メールアドレスを確認しました。',
}

type PageState = 'loading' | 'ready' | 'missing' | 'submitting' | 'done' | 'error'

export default function CompanyEmailVerifyPage() {
  const tokenRef = useRef<string | null>(null)
  const tokenReadRef = useRef(false)
  const [state, setState] = useState<PageState>('loading')
  const [message, setMessage] = useState('')

  useEffect(() => {
    // トークンは # 以降にある。一度だけ読み取ってアドレス欄から消す（開いただけでは確認しない）
    if (!tokenReadRef.current) {
      tokenReadRef.current = true
      const match = window.location.hash.match(/token=([A-Za-z0-9_-]+)/)
      tokenRef.current = match ? match[1] : null
      window.history.replaceState(null, '', window.location.pathname)
    }
    const timer = window.setTimeout(() => setState(tokenRef.current ? 'ready' : 'missing'), 0)
    return () => window.clearTimeout(timer)
  }, [])

  const handleConfirm = async () => {
    const token = tokenRef.current
    if (!token || state === 'submitting') return
    setState('submitting')
    try {
      const res = await fetch('/api/salesperson/company-email/verify', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ token }),
      })
      const data = await res.json() as { result?: string; error?: string }
      if (res.ok && data.result && RESULT_MESSAGES[data.result]) {
        setMessage(RESULT_MESSAGES[data.result])
        setState('done')
      } else {
        setMessage(data.error ?? '確認できませんでした')
        setState('error')
      }
    } catch {
      setMessage('通信に失敗しました。時間をおいて再度お試しください。')
      setState('ready')
    }
  }

  return (
    <main className="min-h-screen bg-stone-100">
      <Header />
      <div className="max-w-xl mx-auto px-6 py-16">
        <div className="bg-white rounded-2xl shadow-sm p-8 text-center">
          <h1 className="text-lg font-bold text-stone-800 mb-3">会社メールアドレスの確認</h1>

          {state === 'loading' && <p className="text-sm text-stone-400">確認中...</p>}

          {(state === 'ready' || state === 'submitting') && (
            <>
              <p className="text-stone-500 text-sm leading-relaxed mb-6">
                営業プロフィールに登録した会社メールアドレスの確認を完了するには、下のボタンを押してください。
              </p>
              {message && <p className="text-sm text-red-500 mb-4">{message}</p>}
              <button
                onClick={handleConfirm}
                disabled={state === 'submitting'}
                className="bg-orange-500 hover:bg-orange-600 disabled:bg-orange-300 text-white font-bold px-6 py-3 rounded-xl transition text-sm"
              >
                {state === 'submitting' ? '確認中...' : '会社メールアドレスを確認する'}
              </button>
            </>
          )}

          {state === 'missing' && (
            <p className="text-stone-500 text-sm leading-relaxed">
              確認用のリンクを読み取れませんでした。確認メールのリンクをもう一度開いてください。
            </p>
          )}

          {(state === 'done' || state === 'error') && (
            <>
              <p className={`text-sm leading-relaxed mb-6 ${state === 'done' ? 'text-green-700' : 'text-red-500'}`}>{message}</p>
              <Link
                href="/salesperson/dashboard"
                className="inline-block bg-orange-500 hover:bg-orange-600 text-white font-bold px-6 py-3 rounded-xl transition text-sm"
              >
                ダッシュボードへ
              </Link>
            </>
          )}
        </div>
      </div>
    </main>
  )
}

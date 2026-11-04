'use client'
import Link from 'next/link'
import Header from '@/components/Header'

const SIGNUP_OPTIONS = [
  {
    heading: '住宅購入を検討中の方',
    description: '普段お使いのメールアドレスで登録できます',
    buttonLabel: '施主として登録する',
    href: '/auth/login?mode=signup',
  },
  {
    heading: '住宅営業の方',
    description: '会社情報とメールアドレスを登録します。Gmail等でも登録できますが、検索への公開には会社情報の確認が必要です。',
    buttonLabel: '営業担当者として登録する',
    href: '/salesperson/register',
  },
]

export default function SignupPage() {
  return (
    <main className="min-h-screen bg-stone-100">
      <Header />
      <div className="max-w-3xl mx-auto px-6 py-10 md:py-16">
        <div className="mb-8 text-center">
          <h1 className="text-2xl font-bold text-gray-800 mb-2">無料会員登録</h1>
          <p className="text-sm text-gray-500">ご利用目的をお選びください</p>
        </div>

        <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
          {SIGNUP_OPTIONS.map((option) => (
            <section key={option.href} className="flex flex-col bg-white rounded-2xl border border-stone-200 p-6">
              <h2 className="font-bold text-gray-800 mb-2">{option.heading}</h2>
              <p className="text-sm text-gray-500 leading-relaxed mb-6">{option.description}</p>
              <Link
                href={option.href}
                className="mt-auto block w-full bg-teal-500 hover:bg-teal-400 text-white font-bold py-3 rounded-xl text-sm text-center transition"
              >
                {option.buttonLabel}
              </Link>
            </section>
          ))}
        </div>
      </div>
    </main>
  )
}

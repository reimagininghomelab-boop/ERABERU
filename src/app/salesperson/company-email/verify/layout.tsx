import type { Metadata } from 'next'

export const metadata: Metadata = {
  title: '会社メールアドレスの確認 | いえづくりのヒト推し',
  robots: { index: false, follow: false },
}

export default function Layout({ children }: { children: React.ReactNode }) {
  return children
}

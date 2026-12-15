// 会社メール確認のサーバー専用処理（API ルートからのみ import する）
import { createHash, randomBytes } from 'crypto'
import { appendFile } from 'fs/promises'

export const VERIFICATION_TOKEN_PATTERN = /^[A-Za-z0-9_-]{43}$/

const SITE_URL = process.env.NEXT_PUBLIC_SITE_URL ?? 'https://ie-hitooshi.jp'

// 32バイトの乱数をトークンとし、DB には SHA-256 のハッシュだけを保存する
export function createVerificationToken() {
  const token = randomBytes(32).toString('base64url')
  return { token, tokenHash: hashVerificationToken(token) }
}

export function hashVerificationToken(token: string) {
  return createHash('sha256').update(token).digest('hex')
}

// トークンは # 以降に置き、サーバーのアクセスログやリファラーに残らないようにする
export function buildVerificationUrl(token: string) {
  return `${SITE_URL}/salesperson/company-email/verify#token=${token}`
}

// 模擬送信はローカル開発（next dev）で、出力先ファイルを明示した場合だけ使う。
// 本番ビルドでは NODE_ENV が 'production' に固定されるため、この分岐は使われない
function mockOutboxPath(): string | null {
  if (process.env.NODE_ENV !== 'development') return null
  if (process.env.VERCEL) return null
  return process.env.COMPANY_EMAIL_MOCK_OUTBOX || null
}

export type EmailSendResult =
  | { ok: true; delivery: 'mock' | 'resend' }
  | { ok: false }

export async function sendCompanyEmailVerification(to: string, url: string): Promise<EmailSendResult> {
  const subject = '会社メールアドレスの確認のお願い'
  const text = [
    '営業プロフィールに登録された会社メールアドレスの確認のため、このメールをお送りしています。',
    '',
    '下のリンクを開き、「会社メールアドレスを確認する」ボタンを押すと確認が完了します（有効期限：24時間）。',
    url,
    '',
    'このメールに心当たりがない場合は、このメールを破棄してください。',
  ].join('\n')

  const outbox = mockOutboxPath()
  if (outbox) {
    try {
      await appendFile(outbox, JSON.stringify({ to, subject, url, sentAt: new Date().toISOString() }) + '\n')
      return { ok: true, delivery: 'mock' }
    } catch {
      console.error('[company-email] mock outbox write failed')
      return { ok: false }
    }
  }

  const apiKey = process.env.RESEND_API_KEY
  const from = process.env.COMPANY_EMAIL_FROM
  if (!apiKey || !from) {
    console.error('[company-email] mail sender is not configured')
    return { ok: false }
  }
  try {
    const res = await fetch('https://api.resend.com/emails', {
      method: 'POST',
      headers: { Authorization: `Bearer ${apiKey}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ from, to: [to], subject, text }),
    })
    if (!res.ok) {
      console.error('[company-email] send failed', { status: res.status })
      return { ok: false }
    }
    return { ok: true, delivery: 'resend' }
  } catch {
    console.error('[company-email] send exception')
    return { ok: false }
  }
}

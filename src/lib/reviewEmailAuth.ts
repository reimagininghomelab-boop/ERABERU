// QR 口コミのメール認証で、画面と API の両方が使う処理（BUG-03）。
//
// 投稿者は「今回メールで認証したアカウント」でなければならない。ブラウザに残っている
// 既存のセッション（営業のダッシュボードのログインなど）を投稿者として使わないために、
// アクセストークンの amr クレーム（認証方式と、その方式で認証した時刻）を確認する。
// amr は Supabase Auth がセッションの作成時に記録し、トークンを更新しても時刻は変わらない。

// メールの所有を確かめた認証方式（OTP コード・Magic Link・signup 確認）
const EMAIL_AUTH_METHODS = new Set(['otp', 'magiclink', 'email/signup'])

export function normalizeEmail(value: unknown): string {
  return typeof value === 'string' ? value.trim().toLowerCase() : ''
}

function decodeJwtPayload(accessToken: string): Record<string, unknown> | null {
  const parts = accessToken.split('.')
  if (parts.length !== 3) return null
  try {
    const base64 = parts[1].replace(/-/g, '+').replace(/_/g, '/')
    const padded = base64 + '='.repeat((4 - (base64.length % 4)) % 4)
    const bytes = Uint8Array.from(atob(padded), (c) => c.charCodeAt(0))
    const payload: unknown = JSON.parse(new TextDecoder().decode(bytes))
    return payload && typeof payload === 'object' ? (payload as Record<string, unknown>) : null
  } catch {
    return null
  }
}

/**
 * アクセストークンの amr から、メール認証の最新の時刻（UNIX 秒）を返す。メール認証の記録がなければ null。
 * 署名は検証しない。API では auth.getUser() で検証済みのトークンにだけ使う。
 */
export function getEmailAuthTime(accessToken: string): number | null {
  const payload = decodeJwtPayload(accessToken)
  const amr = Array.isArray(payload?.amr) ? payload.amr : []
  let latest: number | null = null
  for (const entry of amr) {
    if (!entry || typeof entry !== 'object') continue
    const { method, timestamp } = entry as { method?: unknown; timestamp?: unknown }
    if (typeof method !== 'string' || !EMAIL_AUTH_METHODS.has(method)) continue
    if (typeof timestamp !== 'number' || !Number.isFinite(timestamp)) continue
    if (latest === null || timestamp > latest) latest = timestamp
  }
  return latest
}

// ---- 画面用: 認証メールの送信記録 ----
// Magic Link は新しいタブで開かれるため、sessionStorage ではなく localStorage に保存する。
// 値は、送信したメールアドレス・QR トークン・送信時刻だけ。

const PENDING_KEY = 'qr_review_pending_auth'

export type PendingReviewAuth = { email: string; token: string; sentAt: number }

export function savePendingReviewAuth(value: PendingReviewAuth): void {
  try {
    window.localStorage.setItem(PENDING_KEY, JSON.stringify(value))
  } catch {
    // 保存できない環境では、Magic Link の戻り時に認証を確認できずエラーになる（安全側）
  }
}

export function loadPendingReviewAuth(): PendingReviewAuth | null {
  try {
    const raw = window.localStorage.getItem(PENDING_KEY)
    if (!raw) return null
    const parsed = JSON.parse(raw) as Partial<PendingReviewAuth>
    if (typeof parsed.email !== 'string' || typeof parsed.token !== 'string' || typeof parsed.sentAt !== 'number') {
      return null
    }
    return { email: parsed.email, token: parsed.token, sentAt: parsed.sentAt }
  } catch {
    return null
  }
}

export function clearPendingReviewAuth(): void {
  try {
    window.localStorage.removeItem(PENDING_KEY)
  } catch {
    // 何もしない
  }
}

import { NextRequest, NextResponse } from 'next/server'
import { createClient } from '@supabase/supabase-js'

const TERMS_VERSION = 'terms_1.0'
const PRIVACY_VERSION = 'privacy_1.0'
const CONSENT_TEXT_VERSION = 'review_consent_2026-06-11'

function getAnonClient() {
  return createClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!
  )
}

function getServiceClient() {
  const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY
  if (!serviceKey) {
    // 環境変数が未設定の場合は早期にログを出す
    console.error('[submit-email-verified] SUPABASE_SERVICE_ROLE_KEY is not set in environment')
    return null
  }
  return createClient(process.env.NEXT_PUBLIC_SUPABASE_URL!, serviceKey, {
    auth: { persistSession: false },
  })
}

// inet 型として PostgreSQL に渡せる形式かチェックし、不正なら null を返す
function sanitizeIp(raw: string | null | undefined): string | null {
  if (!raw) return null
  const trimmed = raw.trim()
  // IPv4: 0.0.0.0 〜 255.255.255.255
  const ipv4 = /^(\d{1,3}\.){3}\d{1,3}$/
  // IPv6: コロン区切りの16進数（簡易）
  const ipv6 = /^[0-9a-fA-F:]+$/
  if (ipv4.test(trimmed) || ipv6.test(trimmed)) return trimmed
  console.warn('[submit-email-verified] sanitizeIp: invalid IP discarded:', JSON.stringify(trimmed))
  return null
}

async function generatePepperedHash(email: string, pepper: string): Promise<string> {
  const normalized = email.toLowerCase().trim()
  const encoder = new TextEncoder()
  const data = encoder.encode(normalized + pepper)
  const hashBuffer = await crypto.subtle.digest('SHA-256', data)
  const hashArray = Array.from(new Uint8Array(hashBuffer))
  return hashArray.map(b => b.toString(16).padStart(2, '0')).join('')
}

export async function POST(req: NextRequest) {
  try {
    const pepper = process.env.EMAIL_HASH_PEPPER
    if (!pepper) {
      console.error('[submit-email-verified] EMAIL_HASH_PEPPER is not set')
      return NextResponse.json({ error: '投稿に失敗しました' }, { status: 500 })
    }

    const VALID_PHASES = ['pre_contract', 'post_contract', 'after_start', 'after_handover']

    const body = await req.json()
    const { token, rating, content, access_token, phase, consentAccepted,
            review_brand_id, review_brand_name, review_brand_status } = body

    if (!token || !rating || !content?.trim() || !access_token) {
      return NextResponse.json({ error: '必須項目が不足しています' }, { status: 400 })
    }
    if (rating < 1 || rating > 5) {
      return NextResponse.json({ error: '評価は1〜5で指定してください' }, { status: 400 })
    }
    if (!consentAccepted) {
      return NextResponse.json({ error: '投稿前の確認事項に同意してください。' }, { status: 400 })
    }

    const resolvedPhase = VALID_PHASES.includes(phase) ? phase : 'pre_contract'

    const { data: { user }, error: authError } = await getAnonClient().auth.getUser(access_token)
    if (authError || !user?.email) {
      return NextResponse.json({ error: 'メール認証が確認できませんでした。もう一度最初からお試しください。' }, { status: 401 })
    }
    // メールアドレス確認済みのユーザーのみ投稿を受け付ける（投稿ごとの OTP は求めない）
    if (!user.email_confirmed_at) {
      return NextResponse.json({ error: 'メール認証が確認できませんでした。もう一度最初からお試しください。' }, { status: 401 })
    }

    // submit_email_verified_review は service_role 専用（anon / authenticated の EXECUTE は剥奪）。
    // 口コミ登録後に同意記録だけ失敗しないよう、RPC 呼び出し前に利用可否を確認する。
    const serviceClient = getServiceClient()
    if (!serviceClient) {
      // service role キー未設定はサーバー設定エラーとして口コミ投稿全体を失敗扱い
      return NextResponse.json({ error: '投稿に失敗しました' }, { status: 500 })
    }

    const emailHash = await generatePepperedHash(user.email, pepper)

    // 投稿者（p_user_id）とメールハッシュは、上記のサーバー側トークン検証とペッパーで確定した値のみを渡す
    const rpcParams: Record<string, unknown> = {
      p_token: token,
      p_rating: rating,
      p_content: content.trim(),
      p_email_hash: emailHash,
      p_phase: resolvedPhase,
      p_user_id: user.id,
    }
    if (review_brand_status) {
      rpcParams.p_review_brand_id = review_brand_id ?? null
      rpcParams.p_review_brand_name = review_brand_name ?? null
      rpcParams.p_review_brand_status = review_brand_status
    }
    const { data, error } = await serviceClient.rpc('submit_email_verified_review', rpcParams)

    if (error) throw error

    if (data?.error === 'invalid_token') {
      return NextResponse.json({ error: 'このQRコードは無効または期限切れです' }, { status: 404 })
    }
    if (data?.error === 'invalid_brand_status' || data?.error === 'invalid_brand_id' || data?.error === 'brand_name_required' || data?.error === 'invalid_brand_for_other') {
      return NextResponse.json({ error: 'ブランド情報が不正です' }, { status: 400 })
    }

    // RPC の戻り値 { success: true, reviewId: <uuid> } から口コミIDを取得（返さない場合は null）
    const reviewId: string | null = (typeof data?.reviewId === 'string' && data.reviewId) ? data.reviewId : null

    // IP は x-forwarded-for の先頭のみ取り出し、inet として不正な場合は null
    const rawIp = req.headers.get('x-forwarded-for')?.split(',')[0]
      ?? req.headers.get('x-real-ip')
      ?? null
    const ipAddress = sanitizeIp(rawIp)
    const userAgent = req.headers.get('user-agent') ?? null

    const { error: consentError } = await serviceClient.from('review_consents').insert({
      review_id: reviewId,
      user_id: user.id,
      email_hash: emailHash,
      terms_version: TERMS_VERSION,
      privacy_policy_version: PRIVACY_VERSION,
      consent_text_version: CONSENT_TEXT_VERSION,
      ip_address: ipAddress,
      user_agent: userAgent,
    })

    if (consentError) {
      console.error('[submit-email-verified] review_consents insert failed:', {
        message: consentError.message,
        details: consentError.details,
        hint: consentError.hint,
        code: consentError.code,
        reviewId,
        userId: user.id,
        ipAddress,
        hasUserAgent: !!userAgent,
        hasEmailHash: !!emailHash,
      })
      return NextResponse.json({ error: '投稿に失敗しました' }, { status: 500 })
    }

    return NextResponse.json({ success: true })
  } catch (e) {
    console.error('[review/submit-email-verified] unexpected error:', e)
    return NextResponse.json({ error: '投稿に失敗しました' }, { status: 500 })
  }
}

import { NextRequest, NextResponse } from 'next/server'
import { createClient } from '@supabase/supabase-js'
import { isIP } from 'node:net'

const TERMS_VERSION = 'terms_2026-06-11'
const PRIVACY_VERSION = 'privacy_2026-06-11'
const CONSENT_TEXT_VERSION = 'review_consent_2026-06-11'

function sanitizeIp(raw: string | null | undefined): string | null {
  if (!raw) return null
  const trimmed = raw.trim()
  if (isIP(trimmed) === 0) {
    console.warn('[submit-authenticated] sanitizeIp: invalid IP discarded:', JSON.stringify(trimmed))
    return null
  }
  return trimmed
}

export async function POST(req: NextRequest) {
  try {
    const accessToken = req.headers.get('authorization')?.replace('Bearer ', '')
    if (!accessToken) {
      return NextResponse.json({ error: '認証が必要です' }, { status: 401 })
    }

    const { salesperson_id, phase, rating, content, consentAccepted,
            review_brand_id, review_brand_name, review_brand_status } = await req.json()

    if (!salesperson_id || !phase || !rating || typeof content !== 'string' || !content.trim()) {
      return NextResponse.json({ error: '入力内容が不正です' }, { status: 400 })
    }
    if (consentAccepted !== true) {
      return NextResponse.json({ error: '投稿前の確認事項に同意してください。' }, { status: 400 })
    }

    const supabase = createClient(
      process.env.NEXT_PUBLIC_SUPABASE_URL!,
      process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
      { global: { headers: { Authorization: `Bearer ${accessToken}` } } }
    )

    const { data: { user }, error: userError } = await supabase.auth.getUser()
    if (userError || !user) {
      return NextResponse.json({ error: '認証トークンが無効です' }, { status: 401 })
    }

    if (!user.email_confirmed_at) {
      return NextResponse.json({ error: 'メール認証が確認できませんでした。' }, { status: 401 })
    }

    const rawIp = req.headers.get('x-forwarded-for')?.split(',')[0]
      ?? req.headers.get('x-real-ip')
      ?? null
    const ipAddress = sanitizeIp(rawIp)
    const userAgent = req.headers.get('user-agent') ?? null

    const rpcParams: Record<string, unknown> = {
      p_salesperson_id: salesperson_id,
      p_phase: phase,
      p_rating: rating,
      p_content: content.trim(),
      p_consent_accepted: consentAccepted,
      p_terms_version: TERMS_VERSION,
      p_privacy_version: PRIVACY_VERSION,
      p_consent_text_version: CONSENT_TEXT_VERSION,
      p_ip_address: ipAddress,
      p_user_agent: userAgent,
    }
    if (review_brand_status) {
      rpcParams.p_review_brand_id = review_brand_id ?? null
      rpcParams.p_review_brand_name = review_brand_name ?? null
      rpcParams.p_review_brand_status = review_brand_status
    }
    const { data, error } = await supabase.rpc('submit_authenticated_review', rpcParams)

    if (error) {
      const msg = error.message
      if (msg.includes('not_authenticated')) return NextResponse.json({ error: '認証が必要です' }, { status: 401 })
      if (msg.includes('email_not_confirmed')) return NextResponse.json({ error: 'メール認証が確認できませんでした。' }, { status: 401 })
      if (msg.includes('consent_required')) return NextResponse.json({ error: '投稿前の確認事項に同意してください。' }, { status: 400 })
      if (msg.includes('invalid_consent_version')) return NextResponse.json({ error: '規約バージョンが不正です。ページを再読み込みしてください。' }, { status: 400 })
      if (msg.includes('invalid_content')) return NextResponse.json({ error: 'コメントを入力してください' }, { status: 400 })
      if (msg.includes('invalid_phase')) return NextResponse.json({ error: 'フェーズが不正です' }, { status: 400 })
      if (msg.includes('invalid_rating')) return NextResponse.json({ error: '評価値が不正です' }, { status: 400 })
      if (msg.includes('salesperson_not_found')) return NextResponse.json({ error: '営業マンが見つかりません' }, { status: 404 })
      if (msg.includes('self_review_not_allowed')) return NextResponse.json({ error: '自分自身への口コミは投稿できません' }, { status: 403 })
      if (msg.includes('not_authorized')) return NextResponse.json({ error: '口コミ投稿にはやりとりの記録が必要です' }, { status: 403 })
      if (msg.includes('duplicate_review')) return NextResponse.json({ error: 'このフェーズの口コミはすでに投稿済みです' }, { status: 409 })
      if (msg.includes('invalid_brand_status') || msg.includes('invalid_brand_id') || msg.includes('brand_name_required')) return NextResponse.json({ error: 'ブランド情報が不正です' }, { status: 400 })
      throw error
    }

    const reviewId: string | null = (typeof data === 'string' && data) ? data : null

    return NextResponse.json({ success: true, id: reviewId })
  } catch (e) {
    console.error('[review/submit-authenticated] unexpected error:', e)
    return NextResponse.json({ error: '投稿に失敗しました' }, { status: 500 })
  }
}

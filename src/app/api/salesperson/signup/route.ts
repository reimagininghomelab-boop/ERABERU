import { createClient } from '@supabase/supabase-js'
import { createHash } from 'crypto'
import { NextRequest, NextResponse } from 'next/server'

const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/

function getServiceClient() {
  const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY
  if (!serviceKey) {
    console.error('[salesperson/signup] SUPABASE_SERVICE_ROLE_KEY is not set')
    return null
  }
  return createClient(process.env.NEXT_PUBLIC_SUPABASE_URL!, serviceKey, {
    auth: { persistSession: false },
  })
}

function hashWithPepper(value: string): string {
  const pepper = process.env.EMAIL_HASH_PEPPER
  if (!pepper) throw new Error('EMAIL_HASH_PEPPER is not set')
  return createHash('sha256').update(pepper + value).digest('hex')
}

// Vercel 環境での IP 取得:
//   x-vercel-forwarded-for: Vercel が設定。上流プロキシでも上書きされない（公式推奨）
//   x-real-ip: Vercel が設定。x-forwarded-for と同一
//   x-forwarded-for: Vercel が設定するが、上流プロキシが上書きする可能性がある
//   取得不能時は 'unknown' を返し、全 unknown リクエストが同一の IP 枠に集約される
// 参照: https://vercel.com/docs/edge-network/headers
function getClientIp(request: NextRequest): string {
  const vercelForwarded = request.headers.get('x-vercel-forwarded-for')
  if (vercelForwarded) {
    const first = vercelForwarded.split(',')[0]?.trim()
    if (first) return normalizeIp(first)
  }
  const realIp = request.headers.get('x-real-ip')
  if (realIp) return normalizeIp(realIp.trim())
  return 'unknown'
}

function normalizeIp(raw: string): string {
  const ip = raw.trim().toLowerCase()
  // IPv4-mapped IPv6 (::ffff:1.2.3.4) → IPv4 に正規化
  const v4Mapped = ip.match(/^::ffff:(\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3})$/)
  if (v4Mapped) return v4Mapped[1]
  return ip
}

const RATE_MESSAGES: Record<string, string> = {
  email_too_soon: '登録手続きは60秒以上あけてからお試しください',
  email_daily_limit: '24時間以内の登録回数の上限に達しました。時間をおいてお試しください',
  ip_hourly_limit: '一定時間内の登録回数の上限に達しました。時間をおいてお試しください',
}

export async function POST(request: NextRequest) {
  let body: Record<string, unknown>
  try {
    body = await request.json()
  } catch {
    return NextResponse.json({ error: 'リクエスト形式が不正です' }, { status: 400 })
  }

  const { email, password, company_id, application_company_name, company_email } = body

  const emailStr = typeof email === 'string' ? email.trim().toLowerCase() : ''
  const passwordStr = typeof password === 'string' ? password : ''
  const companyEmailStr = typeof company_email === 'string' ? company_email.trim().toLowerCase() : ''
  const companyIdStr = typeof company_id === 'string' ? company_id : ''
  const appCompanyName = typeof application_company_name === 'string' ? application_company_name.trim() : ''

  if (!emailStr || !EMAIL_PATTERN.test(emailStr) || emailStr.length > 254) {
    return NextResponse.json({ error: 'メールアドレスを入力してください' }, { status: 400 })
  }
  if (!passwordStr || passwordStr.length < 6) {
    return NextResponse.json({ error: 'パスワードは6文字以上で入力してください' }, { status: 400 })
  }
  if (!companyEmailStr || !EMAIL_PATTERN.test(companyEmailStr) || companyEmailStr.length > 254) {
    return NextResponse.json({ error: '会社メールアドレスを入力してください' }, { status: 400 })
  }

  const admin = getServiceClient()
  if (!admin) {
    return NextResponse.json({ error: 'サーバー設定エラーが発生しました' }, { status: 500 })
  }

  // レート制限チェック（DB 障害時はリクエストを拒否する）
  const clientIp = getClientIp(request)
  let emailHash: string
  let ipHash: string
  try {
    emailHash = hashWithPepper(emailStr)
    ipHash = hashWithPepper(clientIp)
  } catch {
    console.error('[salesperson/signup] hash error: EMAIL_HASH_PEPPER may be missing')
    return NextResponse.json({ error: 'サーバー設定エラーが発生しました' }, { status: 500 })
  }

  const { data: rateData, error: rateError } = await admin
    .rpc('check_signup_rate_limit', { p_email_hash: emailHash, p_ip_hash: ipHash })
    .single<{ result: string }>()

  if (rateError || !rateData) {
    console.error('[salesperson/signup] rate limit check failed', { code: rateError?.code })
    return NextResponse.json({ error: 'サーバーエラーが発生しました' }, { status: 500 })
  }

  if (rateData.result !== 'ok') {
    return NextResponse.json(
      { error: RATE_MESSAGES[rateData.result] ?? '登録できませんでした' },
      { status: 429 }
    )
  }

  // アカウント作成
  const { error: createError } = await admin.auth.admin.createUser({
    email: emailStr,
    password: passwordStr,
    email_confirm: false,
    app_metadata: { account_type: 'salesperson' },
    user_metadata: {
      selected_company_id: companyIdStr,
      application_company_name: appCompanyName,
      company_email: companyEmailStr,
    },
  })

  if (createError) {
    const alreadyExists =
      createError.message.includes('already been registered') ||
      createError.message.includes('already registered')
    if (alreadyExists) {
      // 既存ユーザーの場合、未確認の営業アカウントにのみ確認メールを再送する。
      // 施主・種別未設定・確認済みユーザーには送信しない。
      // lookup に失敗した場合も再送しない。応答は常に同一（登録有無を漏らさない）。
      try {
        const { data: lookupData, error: lookupError } = await admin
          .rpc('lookup_signup_user_for_resend', { p_email: emailStr })
          .single<{ account_type: string | null; is_confirmed: boolean }>()

        if (!lookupError && lookupData
            && lookupData.account_type === 'salesperson'
            && !lookupData.is_confirmed) {
          const anon = createClient(
            process.env.NEXT_PUBLIC_SUPABASE_URL!,
            process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
            { auth: { persistSession: false } }
          )
          await anon.auth.resend({
            type: 'signup',
            email: emailStr,
            options: {
              emailRedirectTo: `${process.env.NEXT_PUBLIC_SITE_URL}/salesperson/register`,
            },
          })
        }
      } catch {
        // lookup または resend の失敗は無視する（既存ユーザーの情報は変更しない）
      }
      return NextResponse.json({ accepted: true })
    }
    console.error('[salesperson/signup] createUser error', { message: createError.message })
    return NextResponse.json({ error: 'アカウント作成に失敗しました' }, { status: 500 })
  }

  // 確認メール送信
  const anon = createClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
    { auth: { persistSession: false } }
  )
  const { error: resendError } = await anon.auth.resend({
    type: 'signup',
    email: emailStr,
    options: {
      emailRedirectTo: `${process.env.NEXT_PUBLIC_SITE_URL}/salesperson/register`,
    },
  })

  if (resendError) {
    console.error('[salesperson/signup] resend error', { message: resendError.message })
  }

  return NextResponse.json({ accepted: true })
}

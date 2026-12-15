import { createServerClient } from '@supabase/ssr'
import { createClient } from '@supabase/supabase-js'
import { cookies } from 'next/headers'
import { NextResponse } from 'next/server'
import {
  buildVerificationUrl,
  createVerificationToken,
  sendCompanyEmailVerification,
} from '@/lib/companyEmailVerification'

// company_email_verifications と確認用関数は service_role のみ実行できる
function getServiceClient() {
  const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY
  if (!serviceKey) {
    console.error('[company-email/send] SUPABASE_SERVICE_ROLE_KEY is not set in environment')
    return null
  }
  return createClient(process.env.NEXT_PUBLIC_SUPABASE_URL!, serviceKey, {
    auth: { persistSession: false },
  })
}

const ISSUE_ERRORS: Record<string, { status: number; error: string }> = {
  not_found: { status: 404, error: '営業プロフィールが見つかりません' },
  no_email: { status: 400, error: '会社メールアドレスが登録されていません' },
  already_verified: { status: 409, error: '会社メールアドレスは確認済みです' },
  too_soon: { status: 429, error: '確認メールは60秒以上あけてから再送してください' },
  daily_limit: { status: 429, error: '24時間以内に送信できる回数の上限に達しました。時間をおいて再送してください' },
}

type IssueResult = { result: string; verification_id: string | null; email: string | null }

export async function POST() {
  const cookieStore = await cookies()
  const supabase = createServerClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
    {
      cookies: {
        getAll() {
          return cookieStore.getAll()
        },
        setAll() {},
      },
    }
  )

  const { data: { user }, error: userError } = await supabase.auth.getUser()
  if (userError || !user) {
    return NextResponse.json({ error: '認証が必要です' }, { status: 401 })
  }

  const admin = getServiceClient()
  if (!admin) {
    return NextResponse.json({ error: 'サーバー設定エラーが発生しました' }, { status: 500 })
  }

  // 送信先は本人の営業プロフィールに保存済みの会社メールだけ（リクエストから宛先を受け取らない）
  const { data: profile, error: profileError } = await admin
    .from('salesperson_profiles')
    .select('id')
    .eq('user_id', user.id)
    .maybeSingle()
  if (profileError) {
    console.error('[company-email/send] profile lookup error', { code: profileError.code })
    return NextResponse.json({ error: 'サーバーエラーが発生しました' }, { status: 500 })
  }
  if (!profile) {
    return NextResponse.json(ISSUE_ERRORS.not_found, { status: 404 })
  }

  const { token, tokenHash } = createVerificationToken()
  const { data, error } = await admin
    .rpc('issue_company_email_verification', { p_salesperson_id: profile.id, p_token_hash: tokenHash })
    .single<IssueResult>()
  if (error || !data) {
    console.error('[company-email/send] issue error', { code: error?.code })
    return NextResponse.json({ error: 'サーバーエラーが発生しました' }, { status: 500 })
  }
  if (data.result !== 'issued' || !data.email || !data.verification_id) {
    const mapped = ISSUE_ERRORS[data.result] ?? { status: 500, error: 'サーバーエラーが発生しました' }
    return NextResponse.json({ error: mapped.error }, { status: mapped.status })
  }

  const result = await sendCompanyEmailVerification(data.email, buildVerificationUrl(token))
  if (!result.ok) {
    // 届いていないトークンが後から使われないよう失効させる（失効できなくても期限で無効になる）
    const { error: invalidateError } = await admin
      .from('company_email_verifications')
      .update({ invalidated_at: new Date().toISOString() })
      .eq('id', data.verification_id)
      .is('used_at', null)
    if (invalidateError) {
      console.error('[company-email/send] invalidate error', { code: invalidateError.code })
    }
    return NextResponse.json(
      { error: '確認メールを送信できませんでした。60秒ほど待ってから再送してください' },
      { status: 502 }
    )
  }

  const responseBody: Record<string, unknown> = { ok: true }
  if (result.delivery === 'mock') {
    responseBody.delivery = 'mock'
  }
  return NextResponse.json(responseBody)
}

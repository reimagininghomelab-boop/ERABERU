import { createClient } from '@supabase/supabase-js'
import { NextRequest, NextResponse } from 'next/server'
import { hashVerificationToken, VERIFICATION_TOKEN_PATTERN } from '@/lib/companyEmailVerification'

// company_email_verifications と確認用関数は service_role のみ実行できる
function getServiceClient() {
  const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY
  if (!serviceKey) {
    console.error('[company-email/verify] SUPABASE_SERVICE_ROLE_KEY is not set in environment')
    return null
  }
  return createClient(process.env.NEXT_PUBLIC_SUPABASE_URL!, serviceKey, {
    auth: { persistSession: false },
  })
}

// 期限切れ・使用済み・失効・不正などの理由は区別して返さない
const INVALID_MESSAGE = 'このリンクは無効か、有効期限が切れています。ダッシュボードから確認メールを再送してください'
const RESULTS = ['published', 'verified', 'verified_pending']

// メールのリンクを開いただけでは呼ばれず、確認ページのボタン操作でのみ呼ばれる
export async function POST(req: NextRequest) {
  let token: unknown
  try {
    token = (await req.json())?.token
  } catch {
    return NextResponse.json({ error: INVALID_MESSAGE }, { status: 400 })
  }
  if (typeof token !== 'string' || !VERIFICATION_TOKEN_PATTERN.test(token)) {
    return NextResponse.json({ error: INVALID_MESSAGE }, { status: 400 })
  }

  const admin = getServiceClient()
  if (!admin) {
    return NextResponse.json({ error: 'サーバー設定エラーが発生しました' }, { status: 500 })
  }

  const { data, error } = await admin.rpc('confirm_company_email', { p_token_hash: hashVerificationToken(token) })
  if (error) {
    console.error('[company-email/verify] confirm error', { code: error.code })
    return NextResponse.json({ error: 'サーバーエラーが発生しました' }, { status: 500 })
  }
  if (typeof data !== 'string' || !RESULTS.includes(data)) {
    return NextResponse.json({ error: INVALID_MESSAGE }, { status: 400 })
  }

  return NextResponse.json({ result: data })
}

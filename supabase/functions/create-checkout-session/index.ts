import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import Stripe from 'https://esm.sh/stripe@14?target=deno'

const stripe = new Stripe(Deno.env.get('STRIPE_SECRET_KEY') ?? '', {
  apiVersion: '2024-06-20',
})

// 【一時停止】営業検証期間中は Checkout Session を作成しない。再開時は false に戻して再デプロイする
// 画面側（src/app/salesperson/[id]/page.tsx）でも同様に停止している
const UNLOCK_PAUSED = true

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', {
      headers: {
        'Access-Control-Allow-Origin': '*',
        'Access-Control-Allow-Headers': 'authorization, content-type',
      }
    })
  }

  if (UNLOCK_PAUSED) {
    return new Response(JSON.stringify({ error: 'プロフィール開示機能は現在準備中です' }), {
      status: 503,
      headers: {
        'Content-Type': 'application/json',
        'Access-Control-Allow-Origin': '*',
      },
    })
  }

  const authHeader = req.headers.get('Authorization')
  if (!authHeader?.startsWith('Bearer ')) {
    return new Response(JSON.stringify({ error: 'Unauthorized' }), {
      status: 401,
      headers: { 'Access-Control-Allow-Origin': '*' },
    })
  }
  const token = authHeader.slice(7)

  const supabaseAuth = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_ANON_KEY') ?? ''
  )
  const { data: { user }, error: authError } = await supabaseAuth.auth.getUser(token)
  if (authError || !user) {
    return new Response(JSON.stringify({ error: 'Unauthorized' }), {
      status: 401,
      headers: { 'Access-Control-Allow-Origin': '*' },
    })
  }

  try {
    const { salesperson_id } = await req.json()

    if (!salesperson_id) {
      return new Response(JSON.stringify({ error: 'salesperson_id is required' }), { status: 400 })
    }

    // 営業が公開状態かを確認（safe_salesperson_profiles: status='active', is_visible=true, affiliation_status='affiliated'）
    const { data: salesperson, error: spError } = await supabaseAuth
      .from('safe_salesperson_profiles')
      .select('id')
      .eq('id', salesperson_id)
      .maybeSingle()

    if (spError || !salesperson) {
      return new Response(JSON.stringify({ error: 'この営業マンのプロフィール開示は現在ご利用いただけません' }), {
        status: 403,
        headers: { 'Content-Type': 'application/json', 'Access-Control-Allow-Origin': '*' },
      })
    }

    // 未確認制限: 有効な未確認口コミ（本人未確認・運営措置なし・置き換えなし）がある営業は新規の有料開示を受け付けない。
    // 判定は DB 関数 is_salesperson_review_restricted（API・画面と共通）。呼び出し元のトークンで実行する。
    // 取得に失敗した場合は Checkout を作成しない（安全側）。
    // 注: Checkout 作成後〜決済完了までに新しい口コミが届いても、完了した決済は無効にしない（webhook は再判定しない）。
    const supabaseUser = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_ANON_KEY') ?? '',
      { global: { headers: { Authorization: authHeader } } }
    )
    const { data: restricted, error: restrictionError } = await supabaseUser
      .rpc('is_salesperson_review_restricted', { p_salesperson_id: salesperson_id })
    if (restrictionError || restricted !== false) {
      if (restrictionError) console.error('[create-checkout-session] review restriction check error', restrictionError.code)
      return new Response(JSON.stringify({ error: 'この担当者は現在、未確認の口コミがあるためプロフィール開示を受け付けていません' }), {
        status: restrictionError ? 500 : 409,
        headers: { 'Content-Type': 'application/json', 'Access-Control-Allow-Origin': '*' },
      })
    }

    const session = await stripe.checkout.sessions.create({
      payment_method_types: ['card'],
      line_items: [{
        price: 'price_1TJaCs2NjGKceYcpO5dp3nS2',
        quantity: 1,
      }],
      mode: 'payment',
      client_reference_id: user.id,
      metadata: { salesperson_id },
      success_url: `${req.headers.get('origin')}/salesperson/${salesperson_id}?payment=success`,
      cancel_url: `${req.headers.get('origin')}/salesperson/${salesperson_id}?payment=cancelled`,
    })

    return new Response(JSON.stringify({ url: session.url }), {
      headers: {
        'Content-Type': 'application/json',
        'Access-Control-Allow-Origin': '*',
      }
    })
  } catch (err) {
    console.error(err)
    return new Response(JSON.stringify({ error: 'Internal server error' }), { status: 500 })
  }
})

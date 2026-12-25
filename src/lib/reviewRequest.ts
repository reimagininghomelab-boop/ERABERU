// 口コミ依頼の案内に使う共通の定義（営業ダッシュボード・登録完了画面）

// QR 口コミを受け付ける営業の status。
// DB の get_salesperson_by_qr_token / submit_email_verified_review の受付条件
// （migration 20261207000000・20261216000000 の status IN ('pending', 'active', 'admin_hidden')）と合わせる。
// DB の条件を変えたときは、ここも合わせて変更する。
export const QR_REVIEW_ACCEPTING_STATUSES: readonly string[] = ['pending', 'active', 'admin_hidden']

export function isQrReviewAccepting(status: string | null | undefined): boolean {
  return !!status && QR_REVIEW_ACCEPTING_STATUSES.includes(status)
}

// 口コミ依頼文のひな形（2026-12-25 ユーザー指定の文面）
// 評価の要求・内容の誘導・謝礼の提示を含めない。メール認証を身元確認と誤認させる表現・完全な匿名性を保証する表現は使わない。
// 「メールアドレスが伝わらない」の根拠: anonymous_reviews はメールアドレスを保存せず email_hash のみを持ち、
// email_hash / user_id / ip_address は authenticated から SELECT 不可。review_consents はクライアント権限なし
// （プライバシーポリシー第3条第2項）。この前提を変える場合は文面も見直す。
// 無所属の場合は呼び出し側で company を渡さない（会社名を表示しない）。
export function buildReviewRequestMessage(params: {
  name: string | null | undefined
  company: string | null | undefined
  url: string
}): string {
  const name = (params.name ?? '').trim()
  const company = (params.company ?? '').trim()
  const selfLine = name ? `${company ? `${company}の` : ''}${name}です。` : null
  return [
    'お世話になっております。',
    ...(selfLine ? [selfLine] : []),
    '',
    '現在、「いえづくりのヒト推し」という住宅営業担当者の口コミサービスを利用しています。',
    '',
    'よろしければ、これまでの私の対応について、率直なご感想をお聞かせいただけると幸いです。',
    '',
    '投稿は任意ですので、ご無理のない範囲でお願いいたします。',
    '',
    'なお、投稿にはメールアドレスの認証が必要ですが、投稿者のメールアドレスが私に伝わることはありません。',
    '',
    '▼口コミ投稿ページ',
    params.url,
  ].join('\n')
}

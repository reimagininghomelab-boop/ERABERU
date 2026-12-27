// 口コミ管理・モデレーション（3軸モデル）の共通定義
//
// 正本は DB（migration 20261225000000_review_moderation_3axis.sql）。ここは画面・API で使う型・表示・判定の写し。
//   - 状態の変更は RPC（salesperson_set_review_display / admin_moderate_review）だけが行う
//   - 未確認制限の判定は RPC（is_salesperson_review_restricted）または集計（get_salesperson_review_summary）の値を使う
//     画面だけで判定せず、API・Edge Function でも同じ RPC で確認する
// 遷移の許可条件を変える場合は、DB 関数・このファイル・テスト（docs/review-moderation/unit-test.mjs）を合わせて更新する

import type { SupabaseClient } from '@supabase/supabase-js'

export type DisplayState = 'unconfirmed' | 'visible' | 'concealed'
export type ModerationState = 'none' | 'violation'
// 運営の操作は非表示（violate）とその解除（clear）のみ。営業本人の非表示を運営が公開に戻す操作（restore_display）は廃止（2026-12-25）
export type AdminModerationAction = 'violate' | 'clear'

// get_salesperson_review_summary の戻り値（施主向けの集計。運営非表示・置き換え済みは含まない）
export type ReviewSummary = {
  // 口コミ総数 = 公開 + 担当者が非表示 + 未確認
  total_count: number
  visible_count: number
  concealed_count: number
  unconfirmed_count: number
  // 評価の集計対象 = 公開 + 担当者が非表示（評価のあるもの）。未確認は含まない
  rated_count: number
  avg_rating: number | null
  visible_rate: number | null
  concealed_rate: number | null
  unconfirmed_rate: number | null
  is_restricted: boolean
}

const toCount = (v: unknown): number | null => {
  const n = typeof v === 'string' ? Number(v) : v
  return typeof n === 'number' && Number.isInteger(n) && n >= 0 ? n : null
}
const toNullableNumber = (v: unknown): number | null | undefined => {
  if (v === null || v === undefined) return null
  const n = typeof v === 'string' ? Number(v) : v
  return typeof n === 'number' && Number.isFinite(n) ? n : undefined
}

// RPC の戻り値を検証する。形が合わない場合は null（集計を表示しない。0件として扱わない）
export function parseReviewSummary(raw: unknown): ReviewSummary | null {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null
  const r = raw as Record<string, unknown>
  const total = toCount(r.total_count)
  const visible = toCount(r.visible_count)
  const concealed = toCount(r.concealed_count)
  const unconfirmed = toCount(r.unconfirmed_count)
  const rated = toCount(r.rated_count)
  const avg = toNullableNumber(r.avg_rating)
  const vr = toNullableNumber(r.visible_rate)
  const cr = toNullableNumber(r.concealed_rate)
  const ur = toNullableNumber(r.unconfirmed_rate)
  if (total === null || visible === null || concealed === null || unconfirmed === null || rated === null) return null
  if (avg === undefined || vr === undefined || cr === undefined || ur === undefined) return null
  if (total !== visible + concealed + unconfirmed) return null
  if (typeof r.is_restricted !== 'boolean') return null
  return {
    total_count: total,
    visible_count: visible,
    concealed_count: concealed,
    unconfirmed_count: unconfirmed,
    rated_count: rated,
    avg_rating: avg,
    visible_rate: vr,
    concealed_rate: cr,
    unconfirmed_rate: ur,
    is_restricted: r.is_restricted,
  }
}

// 未確認制限（有効な未確認口コミが1件以上）。集計を取得できない場合は制限中として扱う（安全側）
export function isReviewRestricted(summary: ReviewSummary | null): boolean {
  if (!summary) return true
  return summary.is_restricted || summary.unconfirmed_count > 0
}

// 営業本人が選べる表示状態（DB 関数 salesperson_set_review_display と同じ条件）
export function salespersonDisplayOptions(
  display: string | null | undefined,
  moderation: string | null | undefined,
): DisplayState[] {
  if (moderation !== 'none') return []
  if (display === 'unconfirmed') return ['visible', 'concealed']
  if (display === 'visible') return ['concealed']
  // 営業本人は非表示にした口コミを自分で再公開できる（回数制限なし・理由不要）
  if (display === 'concealed') return ['visible']
  return []
}

// 運営が実行できる操作（DB 関数 admin_moderate_review と同じ条件。置き換え済みは不可）
export function adminModerationOptions(
  moderation: string | null | undefined,
  reviewState: string | null | undefined,
): AdminModerationAction[] {
  if (reviewState !== 'active') return []
  const actions: AdminModerationAction[] = []
  if (moderation === 'none') actions.push('violate')
  if (moderation === 'violation') actions.push('clear')
  return actions
}

export const DISPLAY_STATE_LABELS: Record<DisplayState, string> = {
  unconfirmed: '未確認',
  visible: '公開中',
  concealed: '非表示',
}

export const ADMIN_ACTION_LABELS: Record<AdminModerationAction, string> = {
  violate: '運営として非表示にする',
  clear: '運営の非表示を解除する',
}

const HISTORY_ACTION_LABELS: Record<string, string> = {
  salesperson_set_display: 'ご本人が表示状態を変更',
  admin_violate: '運営が非表示に変更',
  admin_clear: '運営が非表示を解除',
  // 過去の記録の表示用（restore_display の操作は廃止済み。履歴は保持される）
  admin_restore_display: '運営が公開に変更',
  system_supersede: '同じ投稿者の再投稿により置き換え',
  direct_change: '運営が状態を変更',
}

export function historyActionLabel(action: string, toDisplay?: string | null): string {
  if (action === 'salesperson_set_display' && (toDisplay === 'visible' || toDisplay === 'concealed')) {
    return `ご本人が「${DISPLAY_STATE_LABELS[toDisplay]}」に変更`
  }
  return HISTORY_ACTION_LABELS[action] ?? '状態を変更'
}

// 利用者向けの文言（施主・営業）
export const REVIEW_RESTRICTION_BUYER_MESSAGE =
  'この担当者には、本人がまだ確認していない口コミがあるため、現在プロフィール開示・相談の受付を一時的に停止しています。'

export const REVIEW_RESTRICTION_API_ERROR =
  'この担当者は現在、未確認の口コミがあるため受付を停止しています'

// RPC のエラーメッセージ（DB 関数が RAISE するコード）を利用者向けの文言にする
const RPC_ERROR_MESSAGES: Record<string, string> = {
  not_authenticated: 'ログインが必要です。再度ログインしてください。',
  invalid_display_state: '操作内容が正しくありません。',
  review_not_found: '口コミが見つかりません。ページを再読み込みしてください。',
  review_superseded: 'この口コミは同じ投稿者の再投稿で置き換えられたため、操作できません。',
  admin_moderated: '運営により非表示になっている口コミは操作できません。',
  transition_not_allowed: 'この口コミは現在の状態から変更できません。ページを再読み込みしてください。',
  admin_only: '運営のみ実行できます。',
  invalid_action: '操作内容が正しくありません。',
  reason_required: '理由を入力してください。',
  reason_too_long: '理由は1000文字以内で入力してください。',
}

export function reviewRpcErrorMessage(message: string | null | undefined): string {
  if (message && RPC_ERROR_MESSAGES[message]) return RPC_ERROR_MESSAGES[message]
  return '処理に失敗しました。時間をおいて再度お試しください。'
}

// サーバー側（API ルート）の未確認制限チェック。取得できない場合は制限中として扱う（安全側）。
// client は呼び出し元の認証情報を持つクライアント（authenticated）を渡す。
export async function fetchReviewRestriction(
  client: SupabaseClient,
  salespersonId: string,
): Promise<{ restricted: boolean; error: string | null }> {
  const { data, error } = await client.rpc('is_salesperson_review_restricted', { p_salesperson_id: salespersonId })
  if (error) return { restricted: true, error: error.code || error.message || 'unknown' }
  if (typeof data !== 'boolean') return { restricted: true, error: 'unexpected_response' }
  return { restricted: data, error: null }
}

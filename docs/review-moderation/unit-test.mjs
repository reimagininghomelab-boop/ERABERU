// 口コミ管理・モデレーション（3軸モデル）のユニットテスト（2026-12-25）
//
// 対象: src/lib/reviewModeration.ts（集計の検証・未確認制限・遷移の許可・エラー文言）
//       src/lib/adminKpi.ts（computeReviewStateBreakdown: 運営非表示の分離）
// 実行: リポジトリのルートで  node docs/review-moderation/unit-test.mjs
//   - Node.js 22.18 以上（TypeScript の型除去で .ts を直接読み込む）。DB・ネットワークには接続しない
//   - 末尾に「N PASS / 0 FAIL」と出れば合格。失敗時は AssertionError で止まる
// 遷移条件は DB 関数（salesperson_set_review_display / admin_moderate_review）の写し。DB 側の確認は
// docs/review-moderation/verification.sql の B で行う

import assert from 'node:assert/strict'
import { fileURLToPath, pathToFileURL } from 'node:url'

const root = fileURLToPath(new URL('../../', import.meta.url))
const rm = await import(pathToFileURL(`${root}src/lib/reviewModeration.ts`).href)
const kpi = await import(pathToFileURL(`${root}src/lib/adminKpi.ts`).href)

let passed = 0
const t = (name, fn) => { fn(); passed++; console.log('PASS', name) }

const summary = (over = {}) => ({
  total_count: 6, visible_count: 3, concealed_count: 2, unconfirmed_count: 1,
  rated_count: 5, avg_rating: '4.2', visible_rate: '50', concealed_rate: '33', unconfirmed_rate: '17',
  is_restricted: true, ...over,
})

// --- 集計の検証 ---
t('集計: 正しい形を数値に変換する（numeric は文字列でも受け付ける）', () => {
  const s = rm.parseReviewSummary(summary())
  assert.equal(s.total_count, 6)
  assert.equal(s.avg_rating, 4.2)
  assert.equal(s.visible_rate, 50)
  assert.equal(s.is_restricted, true)
})
t('集計: 口コミ総数が 公開+非表示+未確認 と一致しない場合は null', () => {
  assert.equal(rm.parseReviewSummary(summary({ total_count: 7 })), null)
})
t('集計: 欠損・不正な値・NULL（対象外の営業）は null', () => {
  assert.equal(rm.parseReviewSummary(null), null)
  assert.equal(rm.parseReviewSummary([]), null)
  assert.equal(rm.parseReviewSummary(summary({ visible_count: -1 })), null)
  assert.equal(rm.parseReviewSummary(summary({ is_restricted: 'true' })), null)
  assert.equal(rm.parseReviewSummary(summary({ avg_rating: 'abc' })), null)
})
t('集計: 口コミ0件（平均・割合は NULL）', () => {
  const s = rm.parseReviewSummary({
    total_count: 0, visible_count: 0, concealed_count: 0, unconfirmed_count: 0, rated_count: 0,
    avg_rating: null, visible_rate: null, concealed_rate: null, unconfirmed_rate: null, is_restricted: false,
  })
  assert.equal(s.total_count, 0)
  assert.equal(s.avg_rating, null)
  assert.equal(rm.isReviewRestricted(s), false)
})

// --- 未確認制限 ---
t('未確認制限: 未確認1件以上で制限、0件で解除、取得失敗は制限（安全側）', () => {
  assert.equal(rm.isReviewRestricted(rm.parseReviewSummary(summary())), true)
  assert.equal(rm.isReviewRestricted(rm.parseReviewSummary(summary({ unconfirmed_count: 0, total_count: 5, is_restricted: false }))), false)
  assert.equal(rm.isReviewRestricted(null), true)
})

// --- 営業本人の遷移 ---
t('営業: unconfirmed → visible / concealed、visible → concealed、concealed → visible（再公開）', () => {
  assert.deepEqual(rm.salespersonDisplayOptions('unconfirmed', 'none'), ['visible', 'concealed'])
  assert.deepEqual(rm.salespersonDisplayOptions('visible', 'none'), ['concealed'])
  assert.deepEqual(rm.salespersonDisplayOptions('concealed', 'none'), ['visible'])
  assert.deepEqual(rm.salespersonDisplayOptions('unknown', 'none'), [])
})
t('営業: 運営非表示中は操作できない', () => {
  assert.deepEqual(rm.salespersonDisplayOptions('unconfirmed', 'violation'), [])
  assert.deepEqual(rm.salespersonDisplayOptions('visible', 'violation'), [])
  assert.deepEqual(rm.salespersonDisplayOptions(undefined, undefined), [])
})

// --- 運営の操作 ---
t('運営: 措置なし → 非表示、措置中 → 解除のみ（restore_display は廃止）', () => {
  // 営業の表示状態（公開・非表示・未確認）にかかわらず、運営の操作は措置の有無だけで決まる
  assert.deepEqual(rm.adminModerationOptions('none', 'active'), ['violate'])
  assert.deepEqual(rm.adminModerationOptions('violation', 'active'), ['clear'])
  for (const a of [rm.adminModerationOptions('none', 'active'), rm.adminModerationOptions('violation', 'active')]) {
    assert.ok(!a.includes('restore_display'))
  }
})
t('運営: 置き換え済み・状態不明は操作できない', () => {
  assert.deepEqual(rm.adminModerationOptions('none', 'superseded'), [])
  assert.deepEqual(rm.adminModerationOptions(undefined, undefined), [])
})

// --- 文言 ---
t('RPC エラー: 既知のコードは利用者向け文言、未知は汎用文言', () => {
  assert.match(rm.reviewRpcErrorMessage('admin_moderated'), /運営により非表示/)
  assert.match(rm.reviewRpcErrorMessage('reason_required'), /理由/)
  assert.match(rm.reviewRpcErrorMessage('permission denied for function x'), /処理に失敗しました/)
  assert.match(rm.reviewRpcErrorMessage(undefined), /処理に失敗しました/)
})
t('履歴: 営業の変更は変更後の状態を表示', () => {
  assert.equal(rm.historyActionLabel('salesperson_set_display', 'concealed'), 'ご本人が「非表示」に変更')
  assert.equal(rm.historyActionLabel('admin_violate'), '運営が非表示に変更')
  assert.equal(rm.historyActionLabel('unknown_action'), '状態を変更')
})

// --- 管理画面 KPI: 状態別内訳 ---
t('KPI: 運営非表示を営業の状態と分けて数え、置き換え済みは除く', () => {
  const rows = [
    { id: 'a', salesperson_id: 's1', status: 'visible', created_at: null },
    { id: 'b', salesperson_id: 's1', status: 'hidden', created_at: null },
    { id: 'c', salesperson_id: 's1', status: 'hidden', created_at: null },
    { id: 'd', salesperson_id: 's2', status: 'hidden', created_at: null },
    { id: 'e', salesperson_id: 's2', status: 'superseded', created_at: null },
    { id: 'f', salesperson_id: 's2', status: 'hidden', created_at: null },
  ]
  const states = [
    { id: 'a', display_state: 'visible', moderation_state: 'none', review_state: 'active' },
    { id: 'b', display_state: 'concealed', moderation_state: 'none', review_state: 'active' },
    { id: 'c', display_state: 'unconfirmed', moderation_state: 'none', review_state: 'active' },
    { id: 'd', display_state: 'visible', moderation_state: 'violation', review_state: 'active' },
    { id: 'e', display_state: 'visible', moderation_state: 'none', review_state: 'superseded' },
    // f は状態が取得できない
  ]
  assert.deepEqual(kpi.computeReviewStateBreakdown(rows, states),
    { visible: 1, concealed: 1, unconfirmed: 1, adminHidden: 1, unknown: 1 })
})

// --- サーバー側の未確認制限チェック（API ルートで使う。停止フラグを解除せずに単体で確認する） ---
const mockClient = (result) => ({ rpc: async (fn, args) => { mockClient.last = { fn, args }; return result } })
await (async () => {
  let r = await rm.fetchReviewRestriction(mockClient({ data: true, error: null }), 'sp-1')
  assert.deepEqual(r, { restricted: true, error: null })
  assert.deepEqual(mockClient.last, { fn: 'is_salesperson_review_restricted', args: { p_salesperson_id: 'sp-1' } })
  r = await rm.fetchReviewRestriction(mockClient({ data: false, error: null }), 'sp-1')
  assert.deepEqual(r, { restricted: false, error: null })
  // 判定失敗・想定外の応答は拒否（安全側）
  r = await rm.fetchReviewRestriction(mockClient({ data: null, error: { code: '42501', message: 'permission denied' } }), 'sp-1')
  assert.equal(r.restricted, true); assert.equal(r.error, '42501')
  r = await rm.fetchReviewRestriction(mockClient({ data: 'false', error: null }), 'sp-1')
  assert.equal(r.restricted, true); assert.equal(r.error, 'unexpected_response')
  passed++; console.log('PASS 未確認制限: 判定 true / false、判定失敗・想定外の応答は拒否')
})()

console.log(`\n${passed} PASS / 0 FAIL`)

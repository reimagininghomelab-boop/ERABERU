// P3（管理画面 運営KPI）・P4（口コミ依頼文・QR受付条件）のユニットテスト（2026-12-25・11件）
//
// 対象: src/lib/adminKpi.ts（JST期間・営業KPI・口コミKPI）、src/lib/reviewRequest.ts（QR受付条件・依頼文）
// 実行: リポジトリのルートで  node docs/launch-prep/p3-p4-kpi-unit-test.mjs
//   - Node.js 22.18 以上（TypeScript の型除去を使って .ts を直接読み込む）。DB・ネットワークには接続しない
//   - 末尾に「11 PASS / 0 FAIL」と出れば合格。失敗時は AssertionError で止まる
//   - 「Reparsing as ES module ...」の警告は package.json に "type" 指定がないためで、結果には影響しない
// 定義を変更したときは、このテストの期待値も合わせて更新する

import assert from 'node:assert/strict'
import { fileURLToPath, pathToFileURL } from 'node:url'

// リポジトリのルート（このファイルは docs/launch-prep/ にある）
const root = fileURLToPath(new URL("../../", import.meta.url))
const kpi = await import(pathToFileURL(`${root}src/lib/adminKpi.ts`).href)
const rr = await import(pathToFileURL(`${root}src/lib/reviewRequest.ts`).href)

let passed = 0
const t = (name, fn) => { fn(); passed++; console.log('PASS', name) }
const iso = (ms) => new Date(ms).toISOString()

// --- JST 期間境界 ---
t('JST: 金曜 00:30 JST（UTC では前日）', () => {
  const p = kpi.getJstPeriodStarts(new Date('2026-12-24T15:30:00Z')) // JST 12/25(金) 00:30
  assert.equal(iso(p.today), '2026-12-24T15:00:00.000Z')
  assert.equal(iso(p.week), '2026-12-20T15:00:00.000Z') // 月曜 12/21 JST
  assert.equal(iso(p.month), '2026-11-30T15:00:00.000Z') // 12/1 JST
})
t('JST: 日曜は同じ週（月曜始まり）', () => {
  const p = kpi.getJstPeriodStarts(new Date('2026-12-27T14:59:59Z')) // JST 12/27(日) 23:59:59
  assert.equal(iso(p.week), '2026-12-20T15:00:00.000Z')
})
t('JST: 月曜 0:00 ちょうどは新しい週', () => {
  const p = kpi.getJstPeriodStarts(new Date('2026-12-27T15:00:00Z')) // JST 12/28(月) 00:00
  assert.equal(iso(p.week), '2026-12-27T15:00:00.000Z')
  assert.equal(iso(p.today), '2026-12-27T15:00:00.000Z')
})
t('JST: 年をまたぐ月初（1/1 JST）', () => {
  const p = kpi.getJstPeriodStarts(new Date('2026-12-31T15:10:00Z')) // JST 2027/1/1(金) 00:10
  assert.equal(iso(p.month), '2026-12-31T15:00:00.000Z')
  assert.equal(iso(p.week), '2026-12-27T15:00:00.000Z') // 月曜 12/28 JST
})

// --- 営業 KPI ---
const now = new Date('2026-12-24T03:00:00Z') // JST 12/24(木) 12:00
const P = kpi.getJstPeriodStarts(now)
const sp = [
  { id: 'a', status: 'active', is_visible: true, affiliation_status: 'affiliated', company_email_verified_at: '2026-12-20T00:00:00Z', created_at: '2026-12-24T01:00:00Z' }, // 本日
  { id: 'b', status: 'active', is_visible: false, affiliation_status: 'affiliated', company_email_verified_at: null, created_at: '2026-12-23T14:59:59Z' }, // JST 12/23 23:59:59 → 今週・今月
  { id: 'c', status: 'pending', is_visible: true, affiliation_status: 'unaffiliated', company_email_verified_at: null, created_at: '2026-12-20T15:00:00Z' }, // 月曜 0:00 JST → 今週
  { id: 'd', status: 'admin_hidden', is_visible: true, affiliation_status: null, company_email_verified_at: '2026-11-01T00:00:00Z', created_at: '2026-11-30T14:59:59Z' }, // 11月
  { id: 'e', status: 'active', is_visible: true, affiliation_status: null, company_email_verified_at: null, created_at: 'not-a-date' },
  { id: 'f', status: 'active', is_visible: null, affiliation_status: 'affiliated', company_email_verified_at: null, created_at: '2026-12-25T00:00:00Z' }, // 未来
]
t('営業: 期間別・会社メール・公開条件', () => {
  const r = kpi.computeSalespersonKpi(sp, P)
  assert.equal(r.total, 6)
  assert.deepEqual(r.newProfiles, { today: 1, week: 3, month: 3 })
  assert.equal(r.invalidDates, 1)
  assert.equal(r.companyEmailTarget, 5) // c（無所属）以外
  assert.equal(r.companyEmailTargetWithNullAffiliation, 2) // d, e
  assert.equal(r.companyEmailVerified, 2) // a, d
  assert.equal(r.visibilityOn, 4)
  assert.equal(r.visibilityOff, 1)
  assert.equal(r.visibilityUnknown, 1)
  assert.equal(r.meetsPublicCondition, 1) // a のみ（e は affiliation null、f は is_visible null）
  assert.deepEqual(r.statusCounts, { active: 4, pending: 1, admin_hidden: 1 })
})

// --- 口コミ KPI ---
const ids = new Set(sp.map((r) => r.id)) // a〜f（6名）
const rv = [
  { id: "1", salesperson_id: "a", status: "superseded", created_at: "2026-12-24T00:00:00Z" },
  { id: "2", salesperson_id: "a", status: "visible", created_at: "2026-12-24T02:00:00Z" },
  { id: "3", salesperson_id: "b", status: "hidden", created_at: "2026-12-22T00:00:00Z" },
  { id: "4", salesperson_id: "c", status: "superseded", created_at: "2026-12-01T00:00:00Z" },
]
t("口コミ: 累計投稿回数・最新版・非表示・保有営業・割合", () => {
  const r = kpi.computeReviewKpi(rv, ids, P)
  assert.equal(r.submissions, 4)
  assert.equal(r.latest, 2)
  assert.equal(r.latestHidden, 1)
  assert.equal(r.unexpectedStatus, 0)
  assert.deepEqual(r.statusCounts, { superseded: 2, visible: 1, hidden: 1 })
  assert.equal(r.holders, 2) // a, b（c は旧版だけ）。非表示の b も保有に含む
  assert.equal(r.holderDenominator, 6)
  assert.equal(r.holdersOutsideDenominator, 0)
  assert.deepEqual(r.submissionsByPeriod, { today: 2, week: 3, month: 4 })
  assert.deepEqual(r.latestByPeriod, { today: 1, week: 2, month: 2 })
  assert.equal(kpi.formatRatio(r.holders, r.holderDenominator), "33.3%")
})
t("口コミ: status NULL・想定外の値は最新版に含め、件数を数える", () => {
  const r = kpi.computeReviewKpi([
    { id: "5", salesperson_id: "a", status: null, created_at: "2026-12-24T02:00:00Z" },
    { id: "6", salesperson_id: "b", status: "pending_review", created_at: "2026-12-24T02:00:00Z" },
  ], ids, P)
  assert.equal(r.latest, 2)
  assert.equal(r.unexpectedStatus, 2)
  assert.deepEqual(r.statusCounts, { "(NULL)": 1, pending_review: 1 })
  assert.equal(r.holders, 2)
})
t("口コミ: 分母にない営業・営業IDなしは保有営業の分子に含めない", () => {
  const r = kpi.computeReviewKpi([
    { id: "7", salesperson_id: "zzz", status: "visible", created_at: "2026-12-24T02:00:00Z" },
    { id: "8", salesperson_id: null, status: "visible", created_at: "2026-12-24T02:00:00Z" },
    { id: "9", salesperson_id: "a", status: "visible", created_at: "2026-12-24T02:00:00Z" },
  ], ids, P)
  assert.equal(r.holders, 1)
  assert.equal(r.holdersOutsideDenominator, 1)
  assert.equal(r.latestWithoutSalesperson, 1)
  assert.ok(r.holders <= r.holderDenominator)
})
t("口コミ: 0件・分母0", () => {
  const r = kpi.computeReviewKpi([], new Set(), P)
  assert.equal(r.submissions, 0)
  assert.equal(r.holders, 0)
  assert.equal(kpi.formatRatio(0, 0), "—")
  assert.equal(kpi.formatRatio(0, 3), "0%")
})

// --- QR 受付条件・依頼文 ---
t("QR 受付条件は pending / active / admin_hidden のみ", () => {
  for (const s of ["pending", "active", "admin_hidden"]) assert.equal(rr.isQrReviewAccepting(s), true)
  for (const s of ["suspended", "rejected", "retired", "", null, undefined]) assert.equal(rr.isQrReviewAccepting(s), false)
})
t("依頼文: 指定文面・所属あり・無所属・氏名なし", () => {
  const url = "https://example.invalid/review/TOKEN"
  const a = rr.buildReviewRequestMessage({ name: "山田 太郎", company: "〇〇ホーム", url })
  assert.equal(a, [
    "お世話になっております。",
    "〇〇ホームの山田 太郎です。",
    "",
    "現在、「いえづくりのヒト推し」という住宅営業担当者の口コミサービスを利用しています。",
    "",
    "よろしければ、これまでの私の対応について、率直なご感想をお聞かせいただけると幸いです。",
    "",
    "投稿は任意ですので、ご無理のない範囲でお願いいたします。",
    "",
    "なお、投稿にはメールアドレスの認証が必要ですが、投稿者のメールアドレスが私に伝わることはありません。",
    "",
    "▼口コミ投稿ページ",
    url,
  ].join("\n"))
  const b = rr.buildReviewRequestMessage({ name: "山田 太郎", company: null, url })
  assert.match(b, /^お世話になっております。\n山田 太郎です。\n/)
  const c = rr.buildReviewRequestMessage({ name: null, company: "〇〇ホーム", url })
  assert.match(c, /^お世話になっております。\n\n現在、/)
  assert.doesNotMatch(c, /〇〇ホーム/)
  for (const m of [a, b, c]) {
    assert.doesNotMatch(m, /本人確認|身元|匿名|星5|高評価|満点|謝礼|特典|プレゼント|お礼に/)
    assert.match(m, /任意/)
  }
})

console.log(`\n${passed} PASS / 0 FAIL`)

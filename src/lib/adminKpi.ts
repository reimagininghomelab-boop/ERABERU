// 管理画面の KPI 集計（純粋関数。データ取得は src/components/AdminKpiSummary.tsx）
//
// 集計の基準:
//   - 期間は JST（UTC+9、夏時間なし）。本日 = JST 0:00 から、今週 = 月曜 JST 0:00 から、今月 = 1日 JST 0:00 から
//   - 期間の終わりは集計時点（未来の日時の行は期間に含めない）
//   - テストデータの除外はしない（既存に明確な識別方法がないため）
//   - 退会・削除された営業は行ごと削除される（論理削除の列はない）ため、集計に現れない

const JST_OFFSET_MS = 9 * 60 * 60 * 1000
const DAY_MS = 24 * 60 * 60 * 1000

export type PeriodStarts = { today: number; week: number; month: number; now: number }

// 集計時点 now における、本日・今週（月曜始まり）・今月の開始時刻（UTC のミリ秒）
export function getJstPeriodStarts(now: Date): PeriodStarts {
  const jst = new Date(now.getTime() + JST_OFFSET_MS)
  const y = jst.getUTCFullYear()
  const m = jst.getUTCMonth()
  const d = jst.getUTCDate()
  const today = Date.UTC(y, m, d) - JST_OFFSET_MS
  const daysSinceMonday = (jst.getUTCDay() + 6) % 7
  return {
    today,
    week: today - daysSinceMonday * DAY_MS,
    month: Date.UTC(y, m, 1) - JST_OFFSET_MS,
    now: now.getTime(),
  }
}

export type PeriodCounts = { today: number; week: number; month: number }

// created_at が解釈できない行は期間の件数に含めず、invalidDates として数える
function countByPeriod(createdAts: (string | null | undefined)[], p: PeriodStarts): PeriodCounts & { invalidDates: number } {
  const result = { today: 0, week: 0, month: 0, invalidDates: 0 }
  for (const v of createdAts) {
    const t = v ? Date.parse(v) : NaN
    if (Number.isNaN(t)) { result.invalidDates++; continue }
    if (t > p.now) continue
    if (t >= p.today) result.today++
    if (t >= p.week) result.week++
    if (t >= p.month) result.month++
  }
  return result
}

export type KpiSalespersonRow = {
  id: string
  status: string | null
  is_visible: boolean | null
  affiliation_status: string | null
  company_email_verified_at: string | null
  created_at: string | null
}

export type KpiReviewRow = {
  id: string
  salesperson_id: string | null
  status: string | null
  created_at: string | null
}

export type SalespersonKpi = {
  total: number
  newProfiles: PeriodCounts
  // 会社メール確認の対象 = 無所属（affiliation_status = 'unaffiliated'）以外。既存画面の判定と同じ
  companyEmailTarget: number
  companyEmailTargetWithNullAffiliation: number
  companyEmailVerified: number
  // 本人の公開設定（is_visible）。status とは独立
  visibilityOn: number
  visibilityOff: number
  visibilityUnknown: number
  // 公開ビュー safe_salesperson_profiles の WHERE 句と同じ条件
  meetsPublicCondition: number
  statusCounts: Record<string, number>
  invalidDates: number
}

export function computeSalespersonKpi(rows: KpiSalespersonRow[], p: PeriodStarts): SalespersonKpi {
  const periods = countByPeriod(rows.map((r) => r.created_at), p)
  const statusCounts: Record<string, number> = {}
  let companyEmailTarget = 0
  let companyEmailTargetWithNullAffiliation = 0
  let companyEmailVerified = 0
  let visibilityOn = 0
  let visibilityOff = 0
  let visibilityUnknown = 0
  let meetsPublicCondition = 0

  for (const r of rows) {
    const key = r.status ?? '(未設定)'
    statusCounts[key] = (statusCounts[key] ?? 0) + 1

    if (r.affiliation_status !== 'unaffiliated') {
      companyEmailTarget++
      if (r.affiliation_status == null) companyEmailTargetWithNullAffiliation++
      if (r.company_email_verified_at) companyEmailVerified++
    }

    if (r.is_visible === true) visibilityOn++
    else if (r.is_visible === false) visibilityOff++
    else visibilityUnknown++

    if (r.status === 'active' && r.is_visible === true && r.affiliation_status === 'affiliated') {
      meetsPublicCondition++
    }
  }

  return {
    total: rows.length,
    newProfiles: { today: periods.today, week: periods.week, month: periods.month },
    companyEmailTarget,
    companyEmailTargetWithNullAffiliation,
    companyEmailVerified,
    visibilityOn,
    visibilityOff,
    visibilityUnknown,
    meetsPublicCondition,
    statusCounts,
    invalidDates: periods.invalidDates,
  }
}

// anonymous_reviews.status の既知の値（visible: 表示 / hidden: 非表示 / superseded: 上書き前の旧版）
export const KNOWN_REVIEW_STATUSES: readonly string[] = ['visible', 'hidden', 'superseded']

export type ReviewKpi = {
  // 累計投稿回数: anonymous_reviews の全行（上書き前の旧版 superseded・非表示 hidden を含む）
  submissions: number
  // 最新版口コミ: superseded 以外のすべて（非表示 hidden、status が NULL・想定外の値の行も含む）
  latest: number
  // 最新版口コミのうち非表示（status = 'hidden'）
  latestHidden: number
  // status が NULL または既知の値以外の行（最新版口コミに含めて数え、件数を注記する）
  unexpectedStatus: number
  statusCounts: Record<string, number>
  // 口コミ保有営業（分子）: 最新版口コミを1件以上持ち、かつ営業プロフィールの集計対象（分母）に含まれる営業
  holders: number
  // 分母: 営業プロフィール登録総数
  holderDenominator: number
  // 最新版口コミの営業IDが分母に含まれない営業の数（通常は0。取得の不一致などの確認用）
  holdersOutsideDenominator: number
  // 営業IDが NULL の最新版口コミの件数（保有営業の分子に含めない）
  latestWithoutSalesperson: number
  submissionsByPeriod: PeriodCounts
  latestByPeriod: PeriodCounts
  invalidDates: number
}

export function computeReviewKpi(rows: KpiReviewRow[], salespersonIds: ReadonlySet<string>, p: PeriodStarts): ReviewKpi {
  const latestRows = rows.filter((r) => r.status !== 'superseded')
  const submissionsByPeriod = countByPeriod(rows.map((r) => r.created_at), p)
  const latestByPeriod = countByPeriod(latestRows.map((r) => r.created_at), p)

  const statusCounts: Record<string, number> = {}
  let unexpectedStatus = 0
  for (const r of rows) {
    const key = r.status ?? '(NULL)'
    statusCounts[key] = (statusCounts[key] ?? 0) + 1
    if (r.status == null || !KNOWN_REVIEW_STATUSES.includes(r.status)) unexpectedStatus++
  }

  const holderIds = new Set<string>()
  const outsideIds = new Set<string>()
  let latestWithoutSalesperson = 0
  for (const r of latestRows) {
    if (!r.salesperson_id) { latestWithoutSalesperson++; continue }
    if (salespersonIds.has(r.salesperson_id)) holderIds.add(r.salesperson_id)
    else outsideIds.add(r.salesperson_id)
  }

  return {
    submissions: rows.length,
    latest: latestRows.length,
    latestHidden: latestRows.filter((r) => r.status === 'hidden').length,
    unexpectedStatus,
    statusCounts,
    holders: holderIds.size,
    holderDenominator: salespersonIds.size,
    holdersOutsideDenominator: outsideIds.size,
    latestWithoutSalesperson,
    submissionsByPeriod: { today: submissionsByPeriod.today, week: submissionsByPeriod.week, month: submissionsByPeriod.month },
    latestByPeriod: { today: latestByPeriod.today, week: latestByPeriod.week, month: latestByPeriod.month },
    invalidDates: submissionsByPeriod.invalidDates,
  }
}

// 口コミの3軸（admin_get_review_states の戻り値の一部）
export type KpiReviewStateRow = {
  id: string
  display_state: string | null
  moderation_state: string | null
  review_state: string | null
}

// 最新版口コミ（status ≠ superseded）の状態別内訳。運営非表示は施主向け集計と分けて数える
export type ReviewStateBreakdown = {
  // 営業が公開（施主に本文を表示）
  visible: number
  // 営業が非表示（本文は非表示。施主向けの件数・評価には含む）
  concealed: number
  // 営業が未確認（未確認制限の対象）
  unconfirmed: number
  // 運営が非表示（施主向けの件数・評価から除外。営業の表示状態は問わない）
  adminHidden: number
  // 3軸を取得できない・想定外の値（取得の不一致の確認用。通常は0）
  unknown: number
}

export function computeReviewStateBreakdown(rows: KpiReviewRow[], states: KpiReviewStateRow[]): ReviewStateBreakdown {
  const stateMap = new Map(states.map((s) => [s.id, s]))
  const result: ReviewStateBreakdown = { visible: 0, concealed: 0, unconfirmed: 0, adminHidden: 0, unknown: 0 }
  for (const r of rows) {
    if (r.status === 'superseded') continue
    const st = stateMap.get(r.id)
    if (!st || st.review_state !== 'active') { result.unknown++; continue }
    if (st.moderation_state === 'violation') { result.adminHidden++; continue }
    if (st.moderation_state !== 'none') { result.unknown++; continue }
    if (st.display_state === 'visible') result.visible++
    else if (st.display_state === 'concealed') result.concealed++
    else if (st.display_state === 'unconfirmed') result.unconfirmed++
    else result.unknown++
  }
  return result
}

export function formatRatio(numerator: number, denominator: number): string {
  if (denominator === 0) return '—'
  return `${Math.round((numerator / denominator) * 1000) / 10}%`
}

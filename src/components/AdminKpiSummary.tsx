'use client'
// 管理画面の KPI サマリー。管理者の確認後（admin/page.tsx の読み込み完了後）にだけ描画する。
// データは既存の管理者 RLS の範囲でブラウザから取得する（service_role は使わない）。
// 口コミの3軸（営業の表示状態・運営の措置）は管理者専用 RPC admin_get_review_states で取得する。
// 取得する列は集計に必要なものだけ（氏名・メールアドレス・本文などは取得しない）。
import { useCallback, useEffect, useState } from 'react'
import { createClient } from '@/lib/supabase'
import {
  computeReviewKpi,
  computeReviewStateBreakdown,
  computeSalespersonKpi,
  formatRatio,
  getJstPeriodStarts,
  type KpiReviewRow,
  type KpiReviewStateRow,
  type KpiSalespersonRow,
  type ReviewStateBreakdown,
  type PeriodCounts,
  type ReviewKpi,
  type SalespersonKpi,
} from '@/lib/adminKpi'

import { SEARCH_PAUSED } from '@/lib/featureFlags'

// 1回の取得件数。Supabase の API は既定で1回あたり最大1,000行のため、ページに分けて全件を取得する
const PAGE_SIZE = 1000
// 取得の上限（安全弁）。これを超える場合は集計を確定せず、上限に達したことを表示する
const MAX_PAGES = 50

type FetchResult<T> =
  | { ok: true; rows: T[]; count: number; complete: boolean }
  | { ok: false; error: string }

// 件数（count: 'exact'）を取得しながら、全件をページに分けて取得する。
// 取得した行数が件数と一致しない場合（取得中の追加・削除、上限到達）は complete = false
async function fetchAllRows<T>(table: string, columns: string): Promise<FetchResult<T>> {
  try {
    const supabase = createClient()
    const rows: T[] = []
    let total: number | null = null
    for (let page = 0; page < MAX_PAGES; page++) {
      const from = rows.length
      const { data, error, count } = await supabase
        .from(table)
        .select(columns, { count: 'exact' })
        .order('id', { ascending: true })
        .range(from, from + PAGE_SIZE - 1)
      if (error) {
        console.error('[admin-kpi] load error', { table, code: error.code })
        return { ok: false, error: `${table} の取得に失敗しました（${error.code || 'unknown'}）` }
      }
      if (count == null) return { ok: false, error: `${table} の件数を取得できませんでした` }
      total = count
      const pageRows = (data ?? []) as T[]
      rows.push(...pageRows)
      if (pageRows.length === 0 || rows.length >= total) break
    }
    return { ok: true, rows, count: total ?? rows.length, complete: total !== null && rows.length === total }
  } catch (e) {
    console.error('[admin-kpi] load exception', { table, e })
    return { ok: false, error: `${table} の取得中にエラーが発生しました` }
  }
}

// RPC（admin_get_review_states）の全件取得。fetchAllRows と同じく件数と取得行数を照合する
async function fetchAllReviewStates(): Promise<FetchResult<KpiReviewStateRow>> {
  try {
    const supabase = createClient()
    const rows: KpiReviewStateRow[] = []
    let total: number | null = null
    for (let page = 0; page < MAX_PAGES; page++) {
      const from = rows.length
      const { data, error, count } = await supabase
        .rpc('admin_get_review_states', {}, { count: 'exact' })
        .range(from, from + PAGE_SIZE - 1)
      if (error) {
        console.error('[admin-kpi] review states load error', { code: error.code })
        return { ok: false, error: `口コミの状態の取得に失敗しました（${error.code || 'unknown'}）` }
      }
      if (count == null) return { ok: false, error: '口コミの状態の件数を取得できませんでした' }
      total = count
      const pageRows = (data ?? []) as KpiReviewStateRow[]
      rows.push(...pageRows)
      if (pageRows.length === 0 || rows.length >= total) break
    }
    return { ok: true, rows, count: total ?? rows.length, complete: total !== null && rows.length === total }
  } catch (e) {
    console.error('[admin-kpi] review states load exception', { e })
    return { ok: false, error: '口コミの状態の取得中にエラーが発生しました' }
  }
}

type KpiState =
  | { phase: 'loading' }
  | {
      phase: 'loaded'
      collectedAt: Date
      salesperson: { kpi: SalespersonKpi; complete: boolean; count: number } | { error: string }
      review: { kpi: ReviewKpi; complete: boolean; count: number } | { error: string } | null
      reviewStates: { breakdown: ReviewStateBreakdown; complete: boolean } | { error: string } | null
    }

const STATUS_LABELS: Record<string, string> = {
  pending: '承認待ち・確認待ち（pending）',
  active: '承認済み（active）',
  admin_hidden: '管理者非公開（admin_hidden）',
  suspended: '一時停止（suspended）',
  rejected: '審査否認（rejected）',
}

const REVIEW_STATUS_LABELS: Record<string, string> = {
  visible: '表示（visible）',
  hidden: '非表示（hidden）',
  superseded: '上書き前の旧版（superseded）',
}

function PeriodRow({ label, counts }: { label: string; counts: PeriodCounts }) {
  return (
    <tr className="border-t border-stone-100">
      <th className="text-left font-normal text-gray-600 py-1.5 pr-2">{label}</th>
      <td className="text-right font-semibold text-gray-800 py-1.5 px-2">{counts.today}</td>
      <td className="text-right font-semibold text-gray-800 py-1.5 px-2">{counts.week}</td>
      <td className="text-right font-semibold text-gray-800 py-1.5 pl-2">{counts.month}</td>
    </tr>
  )
}

function PeriodTable({ children }: { children: React.ReactNode }) {
  return (
    <table className="w-full text-xs">
      <thead>
        <tr className="text-gray-400">
          <th className="text-left font-normal pb-1" />
          <th className="text-right font-normal pb-1 px-2">本日</th>
          <th className="text-right font-normal pb-1 px-2">今週</th>
          <th className="text-right font-normal pb-1 pl-2">今月</th>
        </tr>
      </thead>
      <tbody>{children}</tbody>
    </table>
  )
}

function Stat({ label, value, note }: { label: string; value: string; note?: string }) {
  return (
    <div className="bg-white rounded-xl border border-stone-200 px-3 py-2.5">
      <p className="text-[11px] text-gray-500 leading-snug">{label}</p>
      <p className="text-lg font-bold text-gray-800 leading-tight mt-0.5">{value}</p>
      {note && <p className="text-[10px] text-gray-400 leading-snug mt-0.5">{note}</p>}
    </div>
  )
}

function ErrorBox({ message }: { message: string }) {
  return (
    <p className="text-xs text-red-700 bg-red-50 border border-red-200 rounded-xl px-3 py-2">
      {message}。件数を確定できないため表示していません（0件ではありません）。
    </p>
  )
}

function IncompleteNote({ fetched, count }: { fetched: number; count: number }) {
  return (
    <p className="text-xs text-amber-700 bg-amber-50 border border-amber-200 rounded-xl px-3 py-2">
      取得件数（{fetched}件）が総件数（{count}件）と一致しません。取得中にデータが変わったか、取得上限に達した可能性があります。再集計してください。
    </p>
  )
}

const formatJst = (d: Date) =>
  d.toLocaleString('ja-JP', { timeZone: 'Asia/Tokyo', year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit' })

// 取得と集計（state は更新しない）
async function collectKpi(): Promise<KpiState> {
    const [sp, rv, st] = await Promise.all([
      fetchAllRows<KpiSalespersonRow>('salesperson_profiles', 'id, status, is_visible, affiliation_status, company_email_verified_at, created_at'),
      fetchAllRows<KpiReviewRow>('anonymous_reviews', 'id, salesperson_id, status, created_at'),
      fetchAllReviewStates(),
    ])
    const collectedAt = new Date()
    const periods = getJstPeriodStarts(collectedAt)

    const salesperson = sp.ok
      ? { kpi: computeSalespersonKpi(sp.rows, periods), complete: sp.complete, count: sp.count }
      : { error: sp.error }
    // 口コミ保有割合の分母に営業の件数を使うため、営業の取得に失敗した場合は口コミ側も確定しない
    const review = !rv.ok
      ? { error: rv.error }
      : !sp.ok
        ? null
        : { kpi: computeReviewKpi(rv.rows, new Set(sp.rows.map((r) => r.id)), periods), complete: rv.complete, count: rv.count }

    const reviewStates = !rv.ok
      ? null
      : !st.ok
        ? { error: st.error }
        : { breakdown: computeReviewStateBreakdown(rv.rows, st.rows), complete: rv.complete && st.complete && st.count === rv.count }

    return { phase: 'loaded', collectedAt, salesperson, review, reviewStates }
}

export default function AdminKpiSummary() {
  const [state, setState] = useState<KpiState>({ phase: 'loading' })

  useEffect(() => {
    let cancelled = false
    collectKpi().then((next) => { if (!cancelled) setState(next) })
    return () => { cancelled = true }
  }, [])

  const load = useCallback(async () => {
    setState({ phase: 'loading' })
    setState(await collectKpi())
  }, [])

  return (
    <section className="bg-stone-50 rounded-2xl border border-stone-200 p-5 mb-6">
      <div className="flex items-center justify-between mb-3 gap-3">
        <div>
          <h2 className="text-sm font-bold text-gray-800">運営KPI</h2>
          <p className="text-[11px] text-gray-400">
            {state.phase === 'loaded' ? `集計時点 ${formatJst(state.collectedAt)}（JST・週は月曜始まり）` : '集計中...'}
          </p>
          <p className="text-[11px] text-amber-700">テストデータを含む集計です（除外していません）。</p>
        </div>
        <button
          onClick={load}
          disabled={state.phase === 'loading'}
          className="text-xs border border-stone-300 text-gray-600 hover:bg-stone-100 disabled:opacity-50 font-medium px-3 py-1.5 rounded-lg transition"
        >
          再集計
        </button>
      </div>

      {state.phase === 'loading' ? (
        <p className="text-xs text-gray-500 py-4 text-center">読み込み中...</p>
      ) : (
        <div className="space-y-4">
          {/* 営業プロフィール */}
          <div className="space-y-2">
            <p className="text-xs font-semibold text-gray-600">営業プロフィール</p>
            {'error' in state.salesperson ? (
              <ErrorBox message={state.salesperson.error} />
            ) : (() => {
              const { kpi, complete, count } = state.salesperson
              return (
                <>
                  {!complete && <IncompleteNote fetched={kpi.total} count={count} />}
                  <div className="grid grid-cols-2 sm:grid-cols-4 gap-2">
                    <Stat label="登録総数" value={`${kpi.total}`} note="全 status を含む" />
                    <Stat
                      label="会社メール確認済み"
                      value={`${kpi.companyEmailVerified} / ${kpi.companyEmailTarget}`}
                      note={`分母は確認対象（無所属を除く）${kpi.companyEmailTargetWithNullAffiliation > 0 ? `。所属状態未設定 ${kpi.companyEmailTargetWithNullAffiliation}件を含む` : ''}`}
                    />
                    <Stat
                      label="本人の公開設定"
                      value={`ON ${kpi.visibilityOn} / OFF ${kpi.visibilityOff}`}
                      note={kpi.visibilityUnknown > 0 ? `未設定 ${kpi.visibilityUnknown}件` : '公開条件の充足とは別'}
                    />
                    <Stat
                      label="公開条件を満たす"
                      value={`${kpi.meetsPublicCondition}`}
                      note="active・公開設定ON・所属あり"
                    />
                  </div>
                  {SEARCH_PAUSED && (
                    <p className="text-[11px] text-amber-700">
                      営業検索は停止中です。「公開条件を満たす」は、施主が検索で閲覧できる人数ではありません。
                    </p>
                  )}
                  <div className="bg-white rounded-xl border border-stone-200 px-3 py-2">
                    <PeriodTable>
                      <PeriodRow label="新規プロフィール登録" counts={kpi.newProfiles} />
                    </PeriodTable>
                  </div>
                  <p className="text-[11px] text-gray-500 leading-relaxed">
                    status 内訳：
                    {Object.entries(kpi.statusCounts)
                      .sort(([a], [b]) => a.localeCompare(b))
                      .map(([s, n]) => `${STATUS_LABELS[s] ?? s} ${n}件`)
                      .join('・') || 'なし'}
                    {kpi.invalidDates > 0 && `（登録日時を解釈できない ${kpi.invalidDates}件は期間別に含めていません）`}
                  </p>
                </>
              )
            })()}
          </div>

          {/* 口コミ */}
          <div className="space-y-2">
            <p className="text-xs font-semibold text-gray-600">口コミ</p>
            <p className="text-[11px] text-gray-500">
              対象は anonymous_reviews（QR経由・ログイン施主の投稿）のみ。旧形式の成約後レビュー（contract_reviews）は含みません。
            </p>
            {state.review === null ? (
              <ErrorBox message="営業プロフィールを取得できなかったため、口コミの集計を確定できません" />
            ) : 'error' in state.review ? (
              <ErrorBox message={state.review.error} />
            ) : (() => {
              const { kpi, complete, count } = state.review
              return (
                <>
                  {!complete && <IncompleteNote fetched={kpi.submissions} count={count} />}
                  <div className="grid grid-cols-3 gap-2">
                    <Stat label="累計投稿回数" value={`${kpi.submissions}`} note="上書き前の旧版・非表示を含む" />
                    <Stat label="最新版口コミ件数" value={`${kpi.latest}`} note="上書き前の旧版を除く。非表示を含む" />
                    <Stat label="うち非表示" value={`${kpi.latestHidden}`} note="最新版のうち status = hidden（未確認・営業非表示・運営非表示）" />
                  </div>
                  {state.reviewStates && ('error' in state.reviewStates ? (
                    <ErrorBox message={state.reviewStates.error} />
                  ) : (() => {
                    const { breakdown: b, complete: stComplete } = state.reviewStates
                    return (
                      <>
                        {!stComplete && (
                          <p className="text-xs text-amber-700 bg-amber-50 border border-amber-200 rounded-xl px-3 py-2">
                            口コミと状態の取得件数が一致しません。再集計してください。
                          </p>
                        )}
                        <div className="grid grid-cols-4 gap-2">
                          <Stat label="営業が公開" value={`${b.visible}`} note="施主に本文を表示" />
                          <Stat label="営業が非表示" value={`${b.concealed}`} note="件数・評価には含む" />
                          <Stat label="営業が未確認" value={`${b.unconfirmed}`} note="未確認制限の対象" />
                          <Stat label="運営が非表示" value={`${b.adminHidden}`} note="施主向け集計から除外" />
                        </div>
                        {b.unknown > 0 && (
                          <p className="text-[11px] text-amber-700">状態を判定できない最新版口コミが {b.unknown}件あります。再集計しても残る場合はデータを確認してください。</p>
                        )}
                      </>
                    )
                  })())}
                  <div className="grid grid-cols-2 gap-2">
                    <Stat label="口コミ保有営業" value={`${kpi.holders}`} note="最新版口コミが1件以上（非表示を含む）" />
                    <Stat
                      label="口コミ保有割合"
                      value={formatRatio(kpi.holders, kpi.holderDenominator)}
                      note={`${kpi.holders} / ${kpi.holderDenominator}（保有営業 / 営業プロフィール登録総数）`}
                    />
                  </div>
                  <div className="bg-white rounded-xl border border-stone-200 px-3 py-2">
                    <PeriodTable>
                      <PeriodRow label="投稿回数" counts={kpi.submissionsByPeriod} />
                      <PeriodRow label="最新版口コミ" counts={kpi.latestByPeriod} />
                    </PeriodTable>
                  </div>
                  <p className="text-[11px] text-gray-500 leading-relaxed">
                    status 内訳：
                    {Object.entries(kpi.statusCounts)
                      .sort(([a], [b]) => a.localeCompare(b))
                      .map(([s, n]) => `${REVIEW_STATUS_LABELS[s] ?? s} ${n}件`)
                      .join('・') || 'なし'}
                  </p>
                  {kpi.unexpectedStatus > 0 && (
                    <p className="text-[11px] text-amber-700">
                      status が NULL または想定外の値の口コミが {kpi.unexpectedStatus}件あります（最新版口コミ件数に含めています）。データを確認してください。
                    </p>
                  )}
                  {(kpi.holdersOutsideDenominator > 0 || kpi.latestWithoutSalesperson > 0) && (
                    <p className="text-[11px] text-amber-700">
                      口コミ保有営業の分子に含めていない口コミがあります
                      （営業プロフィールが見つからない営業 {kpi.holdersOutsideDenominator}名・営業IDなし {kpi.latestWithoutSalesperson}件）。再集計しても残る場合はデータを確認してください。
                    </p>
                  )}
                  {kpi.invalidDates > 0 && (
                    <p className="text-[11px] text-gray-500">投稿日時を解釈できない {kpi.invalidDates}件は期間別に含めていません。</p>
                  )}
                </>
              )
            })()}
          </div>

          <p className="text-[10px] text-gray-400 leading-relaxed">
            削除された営業プロフィールと、その口コミは集計に含まれません（行ごと削除されるため）。
            「最新版口コミ」の期間別は、現在の最新版が投稿された日時で数えます。
          </p>
        </div>
      )}
    </section>
  )
}

// 画面間で共有する機能停止フラグ
//
// 【一時停止】施主向け一般公開まで営業検索画面を準備中表示にする。再開時は false に戻す
// 参照箇所: src/app/search/page.tsx（検索画面の準備中表示）、src/components/AdminKpiSummary.tsx（管理画面KPIの注記）
export const SEARCH_PAUSED = true

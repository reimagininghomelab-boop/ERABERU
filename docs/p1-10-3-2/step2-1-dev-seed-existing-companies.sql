-- ============================================================
-- P1-10-3-2 STEP2-1 dev専用 既存20社事前投入SQL
-- 対象環境: ERABERU-dev（iesvkpkvuylkgqxdikbi）のみ
-- 実行場所: dev SQL Editor
-- 本番環境には実行しない。supabase/migrations/に配置しない。
-- ============================================================
--
-- 目的:
--   dev DBには住宅会社20社が存在しないため、本番用の
--   R-key UPDATE migration（20261208200000）を適用するために
--   事前にINSERTする。
--
-- 取得元:
--   会社名: 20261208200000_p1_10_insert_companies.sql の
--           UPDATE文のWHERE条件（完全一致）から取得。
--   反映前 domains: dev DBにこれらの会社は存在したことがなく、
--           ローカル資料から反映前の正確なdomains値を復元する
--           手段がない。
--           → 初期値 '{}' を使用する。理由: R-key UPDATE
--           migrationが domains を上書きするため、初期値は
--           検証結果に影響しない。
--
-- 実行後の状態:
--   companies: 21件（ERABERU検証住宅株式会社 + 20社）
--
-- 注意:
--   - 既存の ERABERU検証住宅株式会社 は変更しない
--   - 同名の会社が既に存在する場合はINSERTをスキップする
--     （重複防止のためNOT EXISTSを使用）
--   - このSQLの実行後にP1-10 migration（Phase 1 DDL → Phase 2 データ）
--     を順番に適用すること
-- ============================================================

INSERT INTO public.companies (name, domains)
SELECT v.company_name, '{}'::text[]
FROM (VALUES
  ('アイフルホーム'),
  ('アイ工務店'),
  ('アキュラホーム'),
  ('クレバリーホーム'),
  ('タマホーム'),
  ('トヨタホーム'),
  ('パナソニック ホームズ'),
  ('ミサワホーム'),
  ('ヤマダホームズ'),
  ('ユニバーサルホーム'),
  ('一条工務店'),
  ('三井ホーム'),
  ('住友不動産'),
  ('住友林業'),
  ('大和ハウス工業'),
  ('日本ハウスホールディングス'),
  ('ヘーベルハウス'),
  ('桧家住宅'),
  ('積水ハウス'),
  ('セキスイハイム')
) AS v(company_name)
WHERE NOT EXISTS (
  SELECT 1 FROM public.companies c WHERE c.name = v.company_name
);

-- 適用確認クエリ:
SELECT COUNT(*)::int AS total_companies FROM public.companies;
-- → 21（ERABERU検証住宅株式会社 + 20社）

SELECT name, id, domains
FROM public.companies
WHERE name IN (
  'アイフルホーム', 'アイ工務店', 'アキュラホーム', 'クレバリーホーム', 'タマホーム',
  'トヨタホーム', 'パナソニック ホームズ', 'ミサワホーム', 'ヤマダホームズ', 'ユニバーサルホーム',
  '一条工務店', '三井ホーム', '住友不動産', '住友林業', '大和ハウス工業',
  '日本ハウスホールディングス', 'ヘーベルハウス', '桧家住宅', '積水ハウス', 'セキスイハイム'
)
ORDER BY name;
-- → 20行。重複なし。domains は全行 '{}'

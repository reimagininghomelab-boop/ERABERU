-- ============================================================
-- P1-10-3-2 STEP3-1 dev専用 GRANT残存権限修正SQL
-- 対象環境: ERABERU-dev（iesvkpkvuylkgqxdikbi）のみ
-- 実行場所: dev SQL Editor
-- 本番環境には実行しない（本番はDDL migration修正版を適用）。
-- ============================================================
--
-- 問題:
--   Phase 1適用後、companies の anon/authenticated に
--   INSERT/UPDATE/DELETE/TRUNCATE/TRIGGER/REFERENCES の
--   テーブルレベル権限が残存している。
--   原因: 20261208100000 の REVOKE が SELECT のみ対象だった。
--
-- 修正:
--   dev では既にPhase 1適用済みのため、差分のみ実行する。
--   DDL全体の再実行は不要。
--
-- 本番migrationの修正（20261208100000）:
--   REVOKE SELECT → REVOKE ALL に変更済み。
--   本番はPhase 1未適用のため、修正済みmigrationをそのまま適用する。
-- ============================================================

-- companies: 残存する書き込み系テーブルレベル権限を剥奪
-- PUBLIC 経由の継承も遮断するため PUBLIC からも剥奪する
REVOKE INSERT, UPDATE, DELETE, TRUNCATE, TRIGGER, REFERENCES
  ON public.companies FROM PUBLIC, anon, authenticated;

-- カラムレベル SELECT（設計どおり付与済み）は維持する
-- 以下は変更不要（確認のみ）:
--   GRANT SELECT (id, name, domains, company_key, legal_name, corporate_number,
--     postal_code, headquarters_address, website_url,
--     verification_status, verified_at, updated_at)
--   ON public.companies TO anon, authenticated;

-- 新規3テーブル（brands/company_brands/company_licenses）:
--   REVOKE ALL ... FROM PUBLIC, anon, authenticated が適用済みのため対象外。
--   step3-1-dev-grant-verify.sql で実効権限を確認する。

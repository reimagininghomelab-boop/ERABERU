-- P1-10 companies テーブルに承認済み10項目 + company_key を追加
--
-- 承認済み追加項目:
--   legal_name, corporate_number, postal_code, headquarters_address,
--   website_url, verification_status, verified_at,
--   verification_source_url, admin_note, updated_at
--
-- 追加項目（正規化キー）:
--   company_key — 調査原本7シート横断の識別子。必要性は STEP2 に記載。
--
-- 管理者専用列（anon/authenticated からは SELECT 不可）:
--   verification_source_url, admin_note
--
-- 触れないもの:
--   既存列（id, name, domains）・RLS ポリシー・
--   confirm_company_email RPC・safe_salesperson_profiles VIEW
--
-- 既存 API 互換性:
--   register/page.tsx の select('id, name, domains') はカラムレベル GRANT で引き続き動作

-- 1. 列追加
ALTER TABLE public.companies
  ADD COLUMN company_key text UNIQUE,
  ADD COLUMN legal_name text,
  ADD COLUMN corporate_number text UNIQUE,
  ADD COLUMN postal_code text,
  ADD COLUMN headquarters_address text,
  ADD COLUMN website_url text,
  ADD COLUMN verification_status text NOT NULL DEFAULT 'unverified'
    CHECK (verification_status IN ('verified', 'needs_review', 'unverified')),
  ADD COLUMN verified_at date,
  ADD COLUMN verification_source_url text,
  ADD COLUMN admin_note text,
  ADD COLUMN updated_at timestamptz NOT NULL DEFAULT now();

-- 2. カラムレベル GRANT
--    既存のテーブルレベル権限をすべて剥奪し、公開列のみに再付与する。
--    verification_source_url, admin_note は service_role のみ読める。
--    PUBLIC 経由の継承も遮断するため PUBLIC からも剥奪する。
REVOKE ALL ON public.companies FROM PUBLIC, anon, authenticated;

GRANT SELECT (
  id, name, domains, company_key, legal_name, corporate_number,
  postal_code, headquarters_address, website_url,
  verification_status, verified_at, updated_at
) ON public.companies TO anon, authenticated;

-- 適用後確認クエリ:
--   SELECT column_name, data_type, is_nullable
--   FROM information_schema.columns
--   WHERE table_schema = 'public' AND table_name = 'companies'
--   ORDER BY ordinal_position;
--   → 14列（id, name, domains + 11列）
--
--   SELECT grantee, column_name, privilege_type
--   FROM information_schema.column_privileges
--   WHERE table_schema = 'public' AND table_name = 'companies'
--     AND grantee IN ('anon','authenticated')
--   ORDER BY grantee, column_name;
--   → verification_source_url, admin_note が含まれないこと
--
-- ロールバック:
--   GRANT SELECT ON public.companies TO anon, authenticated;
--   ALTER TABLE public.companies
--     DROP COLUMN IF EXISTS company_key,
--     DROP COLUMN IF EXISTS legal_name,
--     DROP COLUMN IF EXISTS corporate_number,
--     DROP COLUMN IF EXISTS postal_code,
--     DROP COLUMN IF EXISTS headquarters_address,
--     DROP COLUMN IF EXISTS website_url,
--     DROP COLUMN IF EXISTS verification_status,
--     DROP COLUMN IF EXISTS verified_at,
--     DROP COLUMN IF EXISTS verification_source_url,
--     DROP COLUMN IF EXISTS admin_note,
--     DROP COLUMN IF EXISTS updated_at;

-- P1-10 company_licenses テーブル作成
--
-- 調査原本 company_licenses シート（65行）に基づく。
-- 管理者専用列: verification_source_url, admin_note

CREATE TABLE public.company_licenses (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id),
  license_type text NOT NULL
    CHECK (license_type IN ('construction', 'real_estate', 'architect_office', 'other')),
  license_number text,
  issuing_authority text,
  office_name text,
  license_classification text,
  expires_on date,
  verification_status text NOT NULL DEFAULT 'unverified'
    CHECK (verification_status IN ('verified', 'needs_review', 'unverified')),
  verified_at date,
  verification_source_url text,
  admin_note text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_company_licenses_company ON public.company_licenses(company_id);

-- RLS
ALTER TABLE public.company_licenses ENABLE ROW LEVEL SECURITY;

CREATE POLICY "allow select for all" ON public.company_licenses
  FOR SELECT USING (true);

CREATE POLICY "service_role full access" ON public.company_licenses
  FOR ALL USING (
    (SELECT auth.role()) = 'service_role'
  );

-- 権限: テーブルレベル SELECT は付与しない
REVOKE ALL ON public.company_licenses FROM PUBLIC, anon, authenticated;

GRANT SELECT (
  id, company_id, license_type, license_number, issuing_authority,
  office_name, license_classification, expires_on,
  verification_status, verified_at, created_at
) ON public.company_licenses TO anon, authenticated;

GRANT ALL ON public.company_licenses TO service_role;

-- 適用後確認クエリ:
--   SELECT column_name, data_type FROM information_schema.columns
--   WHERE table_schema = 'public' AND table_name = 'company_licenses'
--   ORDER BY ordinal_position;
--   → 13列
--
--   SELECT grantee, column_name FROM information_schema.column_privileges
--   WHERE table_schema = 'public' AND table_name = 'company_licenses'
--     AND grantee IN ('anon','authenticated')
--   ORDER BY column_name;
--   → verification_source_url, admin_note が含まれないこと
--
-- ロールバック:
--   DROP TABLE IF EXISTS public.company_licenses;

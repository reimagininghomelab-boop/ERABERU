-- ============================================================
-- P1-10-3-2 STEP3 Phase 1 DDL適用SQL（dev専用）
-- 対象環境: ERABERU-dev（iesvkpkvuylkgqxdikbi）のみ
-- 実行場所: dev SQL Editor
-- 本番環境には実行しない。既存migrationファイルは変更しない。
-- ============================================================
--
-- 対象migration（適用順）:
--   1. 20261208100000_p1_10_companies_extend.sql
--   2. 20261208100100_p1_10_brands_table.sql
--   3. 20261208100200_p1_10_company_brands_table.sql
--   4. 20261208100300_p1_10_company_licenses_table.sql
--   5. 20261208100400_p1_10_salesperson_brand.sql
--
-- トランザクション境界:
--   Phase 1 全体を単一トランザクションで実行する。
--   PostgreSQL はトランザクション DDL をサポートするため、
--   5ファイルの内容をBEGIN〜COMMITで囲んで途中失敗時の
--   部分適用を防ぐ。エラー発生時はトランザクション全体が
--   ロールバックされる（COMMIT前の状態に戻る）。
--
-- 実行方法:
--   このファイル全体を dev SQL Editor に貼り付け、一括実行する。
--   成功時は "COMMIT" が表示される。
--   失敗時は "ERROR" が表示され、DBは変更前の状態を維持する。
--   失敗後に手動で ROLLBACK を送信する必要はない（自動ロールバック）。
--
-- 実行前確認:
--   step2-dev-preflight.sql の全セクションが期待値どおりであること
--   (特に 04: 新規テーブル未存在, 05: 新規列未存在)
-- ============================================================

BEGIN;

-- ============================================================
-- [1/5] 20261208100000_p1_10_companies_extend.sql
-- companies に承認済み10列 + company_key 追加・カラムレベルGRANT
-- ============================================================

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

REVOKE ALL ON public.companies FROM PUBLIC, anon, authenticated;

GRANT SELECT (
  id, name, domains, company_key, legal_name, corporate_number,
  postal_code, headquarters_address, website_url,
  verification_status, verified_at, updated_at
) ON public.companies TO anon, authenticated;

-- ============================================================
-- [2/5] 20261208100100_p1_10_brands_table.sql
-- brands テーブル作成・RLS・カラムレベルGRANT
-- ============================================================

CREATE TABLE public.brands (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  brand_key text UNIQUE NOT NULL,
  name text NOT NULL,
  brand_website_url text,
  operator_legal_name text,
  business_model text CHECK (business_model IN ('direct', 'franchise', 'mixed', 'group_sales')),
  direct_sales text CHECK (direct_sales IN ('yes', 'no', 'unknown')),
  franchise_sales text CHECK (franchise_sales IN ('yes', 'no', 'unknown')),
  group_company_sales text CHECK (group_company_sales IN ('yes', 'no', 'unknown')),
  notes text,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.brands ENABLE ROW LEVEL SECURITY;

CREATE POLICY "allow select for all" ON public.brands
  FOR SELECT USING (true);

CREATE POLICY "service_role full access" ON public.brands
  FOR ALL USING (
    (SELECT auth.role()) = 'service_role'
  );

REVOKE ALL ON public.brands FROM PUBLIC, anon, authenticated;

GRANT SELECT (
  id, brand_key, name, brand_website_url, operator_legal_name,
  business_model, direct_sales, franchise_sales, group_company_sales,
  created_at
) ON public.brands TO anon, authenticated;

GRANT ALL ON public.brands TO service_role;

-- ============================================================
-- [3/5] 20261208100200_p1_10_company_brands_table.sql
-- company_brands テーブル作成・RLS・カラムレベルGRANT
-- ============================================================

CREATE TABLE public.company_brands (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id),
  brand_id uuid NOT NULL REFERENCES public.brands(id),
  relationship_type text NOT NULL
    CHECK (relationship_type IN ('operator', 'sales_company', 'group', 'direct', 'franchise')),
  sales_area text,
  source_url text,
  checked_at date,
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (company_id, brand_id, relationship_type)
);

CREATE INDEX idx_company_brands_company ON public.company_brands(company_id);
CREATE INDEX idx_company_brands_brand ON public.company_brands(brand_id);

ALTER TABLE public.company_brands ENABLE ROW LEVEL SECURITY;

CREATE POLICY "allow select for all" ON public.company_brands
  FOR SELECT USING (true);

CREATE POLICY "service_role full access" ON public.company_brands
  FOR ALL USING (
    (SELECT auth.role()) = 'service_role'
  );

REVOKE ALL ON public.company_brands FROM PUBLIC, anon, authenticated;

GRANT SELECT (
  id, company_id, brand_id, relationship_type, sales_area, created_at
) ON public.company_brands TO anon, authenticated;

GRANT ALL ON public.company_brands TO service_role;

-- ============================================================
-- [4/5] 20261208100300_p1_10_company_licenses_table.sql
-- company_licenses テーブル作成・RLS・カラムレベルGRANT
-- ============================================================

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

ALTER TABLE public.company_licenses ENABLE ROW LEVEL SECURITY;

CREATE POLICY "allow select for all" ON public.company_licenses
  FOR SELECT USING (true);

CREATE POLICY "service_role full access" ON public.company_licenses
  FOR ALL USING (
    (SELECT auth.role()) = 'service_role'
  );

REVOKE ALL ON public.company_licenses FROM PUBLIC, anon, authenticated;

GRANT SELECT (
  id, company_id, license_type, license_number, issuing_authority,
  office_name, license_classification, expires_on,
  verification_status, verified_at, created_at
) ON public.company_licenses TO anon, authenticated;

GRANT ALL ON public.company_licenses TO service_role;

-- ============================================================
-- [5/5] 20261208100400_p1_10_salesperson_brand.sql
-- salesperson_profiles に brand_id / application_brand_name 追加
-- brands テーブルが既に存在することが前提
-- ============================================================

ALTER TABLE public.salesperson_profiles
  ADD COLUMN brand_id uuid REFERENCES public.brands(id),
  ADD COLUMN application_brand_name text;

COMMIT;

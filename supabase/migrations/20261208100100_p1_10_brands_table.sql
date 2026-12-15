-- P1-10 brands テーブル作成
--
-- 調査原本 brands シート（20行）に基づく。
-- 管理者専用列: notes
--
-- テーブルレベル SELECT は付与しない。公開列にのみカラムレベル GRANT を設定。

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

-- RLS
ALTER TABLE public.brands ENABLE ROW LEVEL SECURITY;

CREATE POLICY "allow select for all" ON public.brands
  FOR SELECT USING (true);

CREATE POLICY "service_role full access" ON public.brands
  FOR ALL USING (
    (SELECT auth.role()) = 'service_role'
  );

-- 権限: テーブルレベル SELECT は付与しない
REVOKE ALL ON public.brands FROM PUBLIC, anon, authenticated;

GRANT SELECT (
  id, brand_key, name, brand_website_url, operator_legal_name,
  business_model, direct_sales, franchise_sales, group_company_sales,
  created_at
) ON public.brands TO anon, authenticated;

GRANT ALL ON public.brands TO service_role;

-- 適用後確認クエリ:
--   SELECT column_name, data_type FROM information_schema.columns
--   WHERE table_schema = 'public' AND table_name = 'brands'
--   ORDER BY ordinal_position;
--   → 11列
--
--   SELECT grantee, column_name FROM information_schema.column_privileges
--   WHERE table_schema = 'public' AND table_name = 'brands'
--     AND grantee IN ('anon','authenticated')
--   ORDER BY column_name;
--   → notes が含まれないこと
--
-- ロールバック:
--   DROP TABLE IF EXISTS public.brands;

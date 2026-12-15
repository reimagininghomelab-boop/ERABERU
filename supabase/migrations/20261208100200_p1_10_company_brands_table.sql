-- P1-10 company_brands テーブル作成
--
-- 会社とブランドの多対多関係。同一ペアでも relationship_type が異なれば別レコード。
-- 調査原本 company_brands シート（78行）に基づく。
-- 管理者専用列: source_url, checked_at, notes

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

-- RLS
ALTER TABLE public.company_brands ENABLE ROW LEVEL SECURITY;

CREATE POLICY "allow select for all" ON public.company_brands
  FOR SELECT USING (true);

CREATE POLICY "service_role full access" ON public.company_brands
  FOR ALL USING (
    (SELECT auth.role()) = 'service_role'
  );

-- 権限: テーブルレベル SELECT は付与しない
REVOKE ALL ON public.company_brands FROM PUBLIC, anon, authenticated;

GRANT SELECT (
  id, company_id, brand_id, relationship_type, sales_area, created_at
) ON public.company_brands TO anon, authenticated;

GRANT ALL ON public.company_brands TO service_role;

-- 適用後確認クエリ:
--   SELECT column_name, data_type FROM information_schema.columns
--   WHERE table_schema = 'public' AND table_name = 'company_brands'
--   ORDER BY ordinal_position;
--   → 9列
--
--   SELECT grantee, column_name FROM information_schema.column_privileges
--   WHERE table_schema = 'public' AND table_name = 'company_brands'
--     AND grantee IN ('anon','authenticated')
--   ORDER BY column_name;
--   → source_url, checked_at, notes が含まれないこと
--
-- ロールバック:
--   DROP TABLE IF EXISTS public.company_brands;

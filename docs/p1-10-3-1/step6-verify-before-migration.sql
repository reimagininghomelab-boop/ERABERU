-- P1-10 migration 適用前検証 SQL
-- dev SQL Editor で読み取り専用で実行する。
-- 適用前の状態を記録しておき、適用後と比較する。

-- 1. companies の現状列
SELECT column_name, data_type, udt_name, is_nullable, column_default
FROM information_schema.columns
WHERE table_schema = 'public' AND table_name = 'companies'
ORDER BY ordinal_position;
-- → 適用前は id/name/domains の 3 列

-- 2. companies の行数
SELECT COUNT(*) AS company_count FROM public.companies;
-- → 適用後も DDL では行数不変。Phase 2 で 52 社追加の見込み

-- 3. brands / company_brands / company_licenses が存在しないこと
SELECT table_name FROM information_schema.tables
WHERE table_schema = 'public'
  AND table_name IN ('brands', 'company_brands', 'company_licenses');
-- → 0 行であること

-- 4. salesperson_profiles に brand_id / application_brand_name がないこと
SELECT column_name FROM information_schema.columns
WHERE table_schema = 'public' AND table_name = 'salesperson_profiles'
  AND column_name IN ('brand_id', 'application_brand_name');
-- → 0 行であること

-- 5. companies の権限確認（現状のテーブルレベル GRANT）
SELECT grantee, privilege_type FROM information_schema.role_table_grants
WHERE table_schema = 'public' AND table_name = 'companies'
ORDER BY grantee, privilege_type;

-- 6. companies の RLS 状態
SELECT relrowsecurity AS rls_enabled
FROM pg_class WHERE oid = 'public.companies'::regclass;

-- 7. confirm_company_email のドメイン照合ロジック確認
SELECT pg_get_functiondef('public.confirm_company_email(text)'::regprocedure);
-- → domains を text[] → to_jsonb() → ? 演算子で照合していること

-- 8. safe_salesperson_profiles の列構成
SELECT a.attnum, a.attname, format_type(a.atttypid, a.atttypmod) AS col_type
FROM pg_attribute a
WHERE a.attrelid = 'public.safe_salesperson_profiles'::regclass
  AND a.attnum > 0 AND NOT a.attisdropped
ORDER BY a.attnum;
-- → 14 列。適用後も変わらないこと

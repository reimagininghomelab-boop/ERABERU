-- P1-10 migration 適用後検証 SQL
-- DDL（Phase 1）とデータ（Phase 2）それぞれの適用後に dev SQL Editor で実行する。
-- 読み取り専用（SELECT / pg_get_functiondef / information_schema のみ）。

-- ============================================================
-- Phase 1（DDL）適用後
-- ============================================================

-- 1. companies 追加列の確認
SELECT column_name, data_type, is_nullable, column_default
FROM information_schema.columns
WHERE table_schema = 'public' AND table_name = 'companies'
ORDER BY ordinal_position;
-- → 14 列（id/name/domains + company_key, legal_name, corporate_number,
--   postal_code, headquarters_address, website_url, verification_status,
--   verified_at, verification_source_url, admin_note, updated_at）

-- 2. 新規テーブルの存在確認
SELECT table_name FROM information_schema.tables
WHERE table_schema = 'public'
  AND table_name IN ('brands', 'company_brands', 'company_licenses')
ORDER BY table_name;
-- → 3 行

-- 3. brands テーブルの列確認
SELECT column_name, data_type, is_nullable
FROM information_schema.columns
WHERE table_schema = 'public' AND table_name = 'brands'
ORDER BY ordinal_position;
-- → 11 列

-- 4. company_brands テーブルの列確認
SELECT column_name, data_type, is_nullable
FROM information_schema.columns
WHERE table_schema = 'public' AND table_name = 'company_brands'
ORDER BY ordinal_position;
-- → 9 列

-- 5. company_licenses テーブルの列確認
SELECT column_name, data_type, is_nullable
FROM information_schema.columns
WHERE table_schema = 'public' AND table_name = 'company_licenses'
ORDER BY ordinal_position;
-- → 13 列

-- 6. 新規テーブルの RLS 確認
SELECT relname, relrowsecurity AS rls_enabled
FROM pg_class
WHERE oid IN (
  'public.brands'::regclass,
  'public.company_brands'::regclass,
  'public.company_licenses'::regclass
);
-- → 全て rls_enabled = true

-- 7. companies のカラムレベル権限確認
SELECT grantee, column_name, privilege_type
FROM information_schema.column_privileges
WHERE table_schema = 'public' AND table_name = 'companies'
  AND grantee IN ('anon','authenticated')
ORDER BY grantee, column_name;
-- → 12列（id, name, domains, company_key, legal_name, corporate_number,
--   postal_code, headquarters_address, website_url, verification_status,
--   verified_at, updated_at）が SELECT で返ること
-- → verification_source_url, admin_note が含まれないこと

-- 8. brands のカラムレベル権限確認
SELECT grantee, column_name, privilege_type
FROM information_schema.column_privileges
WHERE table_schema = 'public' AND table_name = 'brands'
  AND grantee IN ('anon','authenticated')
ORDER BY grantee, column_name;
-- → 10列。notes が含まれないこと

-- 9. company_brands のカラムレベル権限確認
SELECT grantee, column_name, privilege_type
FROM information_schema.column_privileges
WHERE table_schema = 'public' AND table_name = 'company_brands'
  AND grantee IN ('anon','authenticated')
ORDER BY grantee, column_name;
-- → 6列（id, company_id, brand_id, relationship_type, sales_area, created_at）
-- → source_url, checked_at, notes が含まれないこと

-- 10. company_licenses のカラムレベル権限確認
SELECT grantee, column_name, privilege_type
FROM information_schema.column_privileges
WHERE table_schema = 'public' AND table_name = 'company_licenses'
  AND grantee IN ('anon','authenticated')
ORDER BY grantee, column_name;
-- → 11列。verification_source_url, admin_note が含まれないこと

-- 11. salesperson_profiles の brand_id / application_brand_name 確認
SELECT column_name, data_type, is_nullable
FROM information_schema.columns
WHERE table_schema = 'public' AND table_name = 'salesperson_profiles'
  AND column_name IN ('brand_id', 'application_brand_name');
-- → 2行。brand_id: uuid/YES, application_brand_name: text/YES

-- 12. companies CHECK 制約確認
SELECT tc.constraint_name, cc.check_clause
FROM information_schema.table_constraints tc
JOIN information_schema.check_constraints cc
  ON tc.constraint_name = cc.constraint_name
WHERE tc.table_schema = 'public' AND tc.table_name = 'companies';
-- → verification_status IN ('verified','needs_review','unverified') の制約があること

-- 13. 既存機能への影響なし確認
SELECT COUNT(*) AS verified_count
FROM public.salesperson_profiles
WHERE company_email_verified_at IS NOT NULL;
-- → Phase 1 適用前と同数であること

-- 14. safe_salesperson_profiles VIEW が変わっていないこと
SELECT a.attnum, a.attname, format_type(a.atttypid, a.atttypmod) AS col_type
FROM pg_attribute a
WHERE a.attrelid = 'public.safe_salesperson_profiles'::regclass
  AND a.attnum > 0 AND NOT a.attisdropped
ORDER BY a.attnum;
-- → 14 列。Phase 1 適用前と同一

-- ============================================================
-- Phase 2（データ）適用後
-- ============================================================

-- 15. レコード件数確認
SELECT 'companies' AS tbl, COUNT(*) AS cnt FROM public.companies
UNION ALL SELECT 'brands', COUNT(*) FROM public.brands
UNION ALL SELECT 'company_brands', COUNT(*) FROM public.company_brands
UNION ALL SELECT 'company_licenses', COUNT(*) FROM public.company_licenses;
-- → companies: 70（既存20 + 新規50）, brands: 20, company_brands: 76, company_licenses: 65
-- ※ S021（トヨタホーム販売会社グループ）・S046（法人名未特定）は除外済み

-- 16. company_key の重複・NULL チェック
SELECT company_key, COUNT(*) AS cnt
FROM public.companies GROUP BY company_key HAVING COUNT(*) > 1;
-- → 0 行（重複なし）

SELECT COUNT(*) AS null_keys FROM public.companies WHERE company_key IS NULL;
-- → 0（全件設定済み）

-- 17. brand_key の重複チェック
SELECT brand_key, COUNT(*) AS cnt
FROM public.brands GROUP BY brand_key HAVING COUNT(*) > 1;
-- → 0 行

-- 18. company_brands の FK 整合性
SELECT cb.company_id FROM public.company_brands cb
  WHERE NOT EXISTS (SELECT 1 FROM public.companies c WHERE c.id = cb.company_id);
-- → 0 行

SELECT cb.brand_id FROM public.company_brands cb
  WHERE NOT EXISTS (SELECT 1 FROM public.brands b WHERE b.id = cb.brand_id);
-- → 0 行

-- 19. company_licenses の FK 整合性
SELECT cl.company_id FROM public.company_licenses cl
  WHERE NOT EXISTS (SELECT 1 FROM public.companies c WHERE c.id = cl.company_id);
-- → 0 行

-- 20. domains の内容確認（認証候補ドメインが設定されているか）
SELECT id, name, company_key, domains
FROM public.companies
WHERE array_length(domains, 1) > 0
ORDER BY company_key;
-- → 47社・49エントリ（R-key 16社17件、S-key 31社32件）
-- → ドメイン割り当て先の会社を確認

-- 21. confirm_company_email のドメイン照合が引き続き動作すること（関数定義変更なし）
SELECT pg_get_functiondef('public.confirm_company_email(text)'::regprocedure);
-- → 変更前と同一であること

-- 22. salesperson_profiles の既存データへの影響なし
SELECT COUNT(*) AS active_count
FROM public.salesperson_profiles
WHERE status = 'active';
-- → Phase 2 適用前と同数

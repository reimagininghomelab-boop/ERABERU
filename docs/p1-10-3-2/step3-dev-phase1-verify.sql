-- ============================================================
-- P1-10-3-2 STEP3 Phase 1 適用後検証SQL（dev専用）
-- 対象環境: ERABERU-dev（iesvkpkvuylkgqxdikbi）のみ
-- 実行場所: dev SQL Editor（step3-dev-phase1-apply.sql 適用後）
-- 読み取り専用。DBへの変更なし。
-- step6-verify-after-migration.sql の Phase 1 部分を dev 用に調整済み。
-- ============================================================
--
-- 実行方法:
--   このファイル全体を dev SQL Editor に貼り付け、一括実行する。
--   結果は section 列（01〜17）+ result 列（JSONB）の 17行で返る。
--
-- dev 差異:
--   companies 列数: 15（本番想定14 + dev固有のcreated_at）
--   companies 行数: 21（本番想定20 + 検証用会社1件）
--   company_key NULL: 1行（検証用会社は company_key が NULL のまま）
--
-- 期待値サマリー（Phase 1 適用後）:
--   01: companies 15列（dev） / 本番想定14列との差は created_at のみ
--   02: companies 21行維持（Phase 1 はDDLのみ。行数変化なし）
--   03: brands / company_brands / company_licenses が存在し 0件
--   04: brands 11列
--   05: company_brands 9列
--   06: company_licenses 13列
--   07: 新規3テーブルの RLS すべて有効
--   08: companies カラムレベル GRANT — 公開12列のみ。admin_note等なし
--   09: brands カラムレベル GRANT — 公開10列のみ。notes なし
--   10: company_brands カラムレベル GRANT — 公開6列のみ。source_url等なし
--   11: company_licenses カラムレベル GRANT — 公開11列のみ。admin_note等なし
--   12: has_function_privilege(anon/authenticated) = false for companies table
--   13: salesperson_profiles に brand_id(uuid/YES) と application_brand_name(text/YES) 追加済み
--   14: safe_salesperson_profiles 14列維持（VIEW定義変化なし）
--   15: 既存会社認証RPCの実効権限維持（anon=false, service_role=true）
--   16: 既存7営業・7口コミ・認証状態・QRハッシュが反映前と一致
--   17: P1-5のQR受付status条件維持（admin_hidden含む）
-- ============================================================

WITH

/* ── 01: companies 列構成 ───────────────────────────────────
   dev: 15列（created_at が既存 + 11列追加 = 15）
   verification_source_url / admin_note は存在するがGRANT対象外 */
c01 AS (
  SELECT jsonb_agg(
    jsonb_build_object(
      'pos',      ordinal_position,
      'col',      column_name,
      'type',     data_type,
      'nullable', is_nullable,
      'default',  column_default
    ) ORDER BY ordinal_position
  ) AS v
  FROM information_schema.columns
  WHERE table_schema = 'public' AND table_name = 'companies'
),

/* ── 02: companies 行数 ─────────────────────────────────────
   Phase 1 はDDLのみ。21行維持（seed20社 + 検証用会社1件）。   */
c02 AS (
  SELECT jsonb_build_object('company_count', COUNT(*)::int) AS v
  FROM public.companies
),

/* ── 03: 新規テーブル存在・件数確認 ────────────────────────
   3テーブル存在・各0件。                                      */
c03 AS (
  SELECT jsonb_build_object(
    'tables_exist',  (
      SELECT jsonb_agg(table_name ORDER BY table_name)
      FROM information_schema.tables
      WHERE table_schema = 'public'
        AND table_name IN ('brands', 'company_brands', 'company_licenses')
    ),
    'brands_count',         (SELECT COUNT(*)::int FROM public.brands),
    'company_brands_count', (SELECT COUNT(*)::int FROM public.company_brands),
    'company_licenses_count', (SELECT COUNT(*)::int FROM public.company_licenses)
  ) AS v
),

/* ── 04: brands 列構成（11列） ──────────────────────────── */
c04 AS (
  SELECT jsonb_agg(
    jsonb_build_object('pos', ordinal_position, 'col', column_name, 'type', data_type, 'nullable', is_nullable)
    ORDER BY ordinal_position
  ) AS v
  FROM information_schema.columns
  WHERE table_schema = 'public' AND table_name = 'brands'
),

/* ── 05: company_brands 列構成（9列） ───────────────────── */
c05 AS (
  SELECT jsonb_agg(
    jsonb_build_object('pos', ordinal_position, 'col', column_name, 'type', data_type, 'nullable', is_nullable)
    ORDER BY ordinal_position
  ) AS v
  FROM information_schema.columns
  WHERE table_schema = 'public' AND table_name = 'company_brands'
),

/* ── 06: company_licenses 列構成（13列） ────────────────── */
c06 AS (
  SELECT jsonb_agg(
    jsonb_build_object('pos', ordinal_position, 'col', column_name, 'type', data_type, 'nullable', is_nullable)
    ORDER BY ordinal_position
  ) AS v
  FROM information_schema.columns
  WHERE table_schema = 'public' AND table_name = 'company_licenses'
),

/* ── 07: 新規3テーブルのRLS確認（全て有効） ────────────── */
c07 AS (
  SELECT jsonb_agg(
    jsonb_build_object('table', relname, 'rls_enabled', relrowsecurity)
    ORDER BY relname
  ) AS v
  FROM pg_class
  WHERE oid IN (
    'public.brands'::regclass,
    'public.company_brands'::regclass,
    'public.company_licenses'::regclass
  )
),

/* ── 08: companies カラムレベルGRANT確認 ───────────────────
   公開12列のみ。verification_source_url / admin_note が含まれないこと。
   テーブルレベルGRANTはREVOKE済みのためここに現れないこと。  */
c08 AS (
  SELECT jsonb_build_object(
    'column_grants', (
      SELECT jsonb_agg(
        jsonb_build_object('grantee', grantee, 'col', column_name)
        ORDER BY grantee, column_name
      )
      FROM information_schema.column_privileges
      WHERE table_schema = 'public' AND table_name = 'companies'
        AND grantee IN ('anon', 'authenticated')
        AND privilege_type = 'SELECT'
    ),
    'admin_col_exposed', (
      SELECT COUNT(*)::int
      FROM information_schema.column_privileges
      WHERE table_schema = 'public' AND table_name = 'companies'
        AND grantee IN ('anon', 'authenticated')
        AND column_name IN ('verification_source_url', 'admin_note')
        AND privilege_type = 'SELECT'
    )
  ) AS v
),

/* ── 09: brands カラムレベルGRANT確認 ──────────────────────
   公開10列のみ。notes が含まれないこと。                      */
c09 AS (
  SELECT jsonb_build_object(
    'column_grants', (
      SELECT jsonb_agg(
        jsonb_build_object('grantee', grantee, 'col', column_name)
        ORDER BY grantee, column_name
      )
      FROM information_schema.column_privileges
      WHERE table_schema = 'public' AND table_name = 'brands'
        AND grantee IN ('anon', 'authenticated')
        AND privilege_type = 'SELECT'
    ),
    'notes_exposed', (
      SELECT COUNT(*)::int
      FROM information_schema.column_privileges
      WHERE table_schema = 'public' AND table_name = 'brands'
        AND grantee IN ('anon', 'authenticated')
        AND column_name = 'notes'
        AND privilege_type = 'SELECT'
    )
  ) AS v
),

/* ── 10: company_brands カラムレベルGRANT確認 ───────────────
   公開6列のみ。source_url / checked_at / notes が含まれないこと。*/
c10 AS (
  SELECT jsonb_build_object(
    'column_grants', (
      SELECT jsonb_agg(
        jsonb_build_object('grantee', grantee, 'col', column_name)
        ORDER BY grantee, column_name
      )
      FROM information_schema.column_privileges
      WHERE table_schema = 'public' AND table_name = 'company_brands'
        AND grantee IN ('anon', 'authenticated')
        AND privilege_type = 'SELECT'
    ),
    'admin_cols_exposed', (
      SELECT COUNT(*)::int
      FROM information_schema.column_privileges
      WHERE table_schema = 'public' AND table_name = 'company_brands'
        AND grantee IN ('anon', 'authenticated')
        AND column_name IN ('source_url', 'checked_at', 'notes')
        AND privilege_type = 'SELECT'
    )
  ) AS v
),

/* ── 11: company_licenses カラムレベルGRANT確認 ─────────────
   公開11列のみ。verification_source_url / admin_note が含まれないこと。*/
c11 AS (
  SELECT jsonb_build_object(
    'column_grants', (
      SELECT jsonb_agg(
        jsonb_build_object('grantee', grantee, 'col', column_name)
        ORDER BY grantee, column_name
      )
      FROM information_schema.column_privileges
      WHERE table_schema = 'public' AND table_name = 'company_licenses'
        AND grantee IN ('anon', 'authenticated')
        AND privilege_type = 'SELECT'
    ),
    'admin_cols_exposed', (
      SELECT COUNT(*)::int
      FROM information_schema.column_privileges
      WHERE table_schema = 'public' AND table_name = 'company_licenses'
        AND grantee IN ('anon', 'authenticated')
        AND column_name IN ('verification_source_url', 'admin_note')
        AND privilege_type = 'SELECT'
    )
  ) AS v
),

/* ── 12: companies テーブルレベルGRANT確認（REVOKE済み） ─────
   anon / authenticated にテーブルレベルSELECTがないこと。
   既存APIの select('id,name,domains') はカラムレベルで動作。  */
c12 AS (
  SELECT jsonb_build_object(
    'table_level_grants', (
      SELECT jsonb_agg(
        jsonb_build_object('grantee', grantee, 'privilege', privilege_type)
        ORDER BY grantee, privilege_type
      )
      FROM information_schema.role_table_grants
      WHERE table_schema = 'public' AND table_name = 'companies'
        AND grantee IN ('anon', 'authenticated')
    ),
    'api_cols_accessible', (
      SELECT jsonb_agg(column_name ORDER BY column_name)
      FROM information_schema.column_privileges
      WHERE table_schema = 'public' AND table_name = 'companies'
        AND grantee = 'anon'
        AND column_name IN ('id', 'name', 'domains')
        AND privilege_type = 'SELECT'
    )
  ) AS v
),

/* ── 13: salesperson_profiles 新規列確認 ────────────────────
   brand_id(uuid/nullable) と application_brand_name(text/nullable)
   が追加済みであること。                                      */
c13 AS (
  SELECT jsonb_agg(
    jsonb_build_object('col', column_name, 'type', data_type, 'nullable', is_nullable)
    ORDER BY column_name
  ) AS v
  FROM information_schema.columns
  WHERE table_schema = 'public' AND table_name = 'salesperson_profiles'
    AND column_name IN ('brand_id', 'application_brand_name')
),

/* ── 14: safe_salesperson_profiles 列数維持確認（14列） ──── */
c14 AS (
  SELECT jsonb_build_object(
    'col_count', COUNT(*)::int,
    'cols', jsonb_agg(
      jsonb_build_object('pos', a.attnum, 'col', a.attname)
      ORDER BY a.attnum
    )
  ) AS v
  FROM pg_attribute a
  WHERE a.attrelid = 'public.safe_salesperson_profiles'::regclass
    AND a.attnum > 0 AND NOT a.attisdropped
),

/* ── 15: 会社認証RPC権限維持確認 ───────────────────────────
   anon=false, authenticated=false, service_role=true を維持。 */
c15 AS (
  SELECT jsonb_agg(
    jsonb_build_object(
      'routine',              proname,
      'args',                 pg_get_function_arguments(oid),
      'exec_anon',            has_function_privilege('anon',          oid, 'EXECUTE'),
      'exec_authenticated',   has_function_privilege('authenticated', oid, 'EXECUTE'),
      'exec_service_role',    has_function_privilege('service_role',  oid, 'EXECUTE')
    ) ORDER BY proname, pg_get_function_arguments(oid)
  ) AS v
  FROM pg_proc
  WHERE pronamespace = 'public'::regnamespace
    AND proname IN ('confirm_company_email', 'issue_company_email_verification')
),

/* ── 16: 既存データ維持確認（7営業・7口コミ・認証状態） ─────
   Phase 1 はDDLのみ。既存行・認証状態・QRハッシュは不変。
   preflight（section 12/13）の値と比較すること。              */
c16 AS (
  SELECT jsonb_build_object(
    'salesperson_count', (SELECT COUNT(*)::int FROM public.salesperson_profiles),
    'anonymous_reviews_total', (SELECT COUNT(*)::int FROM public.anonymous_reviews),
    'anonymous_reviews_ids',   (SELECT jsonb_agg(id ORDER BY id) FROM public.anonymous_reviews),
    'contract_reviews_total',  (SELECT COUNT(*)::int FROM public.contract_reviews),
    'salesperson_snapshot', (
      SELECT jsonb_agg(
        jsonb_build_object(
          'profile_id',          sp.id,
          'is_verified',         sp.is_verified,
          'email_verified_at',   sp.company_email_verified_at,
          'email_verified_hash', CASE
                                   WHEN sp.company_email_verified_at IS NOT NULL
                                   THEN md5(sp.company_email_verified_at::text)
                                   ELSE NULL
                                 END,
          'status',              sp.status,
          'is_visible',          sp.is_visible,
          'qr_token_hash',       CASE
                                   WHEN sp.qr_token IS NOT NULL THEN md5(sp.qr_token::text)
                                   ELSE NULL
                                 END
        ) ORDER BY sp.created_at
      )
      FROM public.salesperson_profiles sp
    )
  ) AS v
),

/* ── 17: P1-5 QR受付status条件維持確認 ─────────────────────
   get_salesperson_by_qr_token の status 条件が変化していないこと。*/
c17 AS (
  SELECT jsonb_build_object(
    'p1_5_still_applied',
    pg_get_functiondef('public.get_salesperson_by_qr_token(text)'::regprocedure)
      LIKE '%admin_hidden%',
    'status_condition',
    (regexp_match(
      pg_get_functiondef('public.get_salesperson_by_qr_token(text)'::regprocedure),
      'status\s+IN\s*\([^)]+\)'
    ))[1]
  ) AS v
)

SELECT section, result
FROM (
  SELECT '01_companies_columns'               AS section, (SELECT v FROM c01)                    AS result
  UNION ALL
  SELECT '02_companies_row_count',                        (SELECT v FROM c02)
  UNION ALL
  SELECT '03_new_tables_exist_and_counts',                (SELECT v FROM c03)
  UNION ALL
  SELECT '04_brands_columns',                             (SELECT v FROM c04)
  UNION ALL
  SELECT '05_company_brands_columns',                     (SELECT v FROM c05)
  UNION ALL
  SELECT '06_company_licenses_columns',                   (SELECT v FROM c06)
  UNION ALL
  SELECT '07_new_tables_rls',                             (SELECT v FROM c07)
  UNION ALL
  SELECT '08_companies_column_grants',                    (SELECT v FROM c08)
  UNION ALL
  SELECT '09_brands_column_grants',                       (SELECT v FROM c09)
  UNION ALL
  SELECT '10_company_brands_column_grants',               (SELECT v FROM c10)
  UNION ALL
  SELECT '11_company_licenses_column_grants',             (SELECT v FROM c11)
  UNION ALL
  SELECT '12_companies_table_grant_revoked',              (SELECT v FROM c12)
  UNION ALL
  SELECT '13_sp_new_columns_added',                       COALESCE((SELECT v FROM c13), '[]'::jsonb)
  UNION ALL
  SELECT '14_safe_view_columns_unchanged',                (SELECT v FROM c14)
  UNION ALL
  SELECT '15_rpc_execute_grants_unchanged',               COALESCE((SELECT v FROM c15), '[]'::jsonb)
  UNION ALL
  SELECT '16_existing_data_preserved',                    (SELECT v FROM c16)
  UNION ALL
  SELECT '17_p1_5_qr_condition_unchanged',                (SELECT v FROM c17)
) t
ORDER BY section;

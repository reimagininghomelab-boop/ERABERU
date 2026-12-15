-- ============================================================
-- P1-10-3-2 STEP3-1 GRANT修正後 権限確認SQL（dev専用）
-- 対象環境: ERABERU-dev（iesvkpkvuylkgqxdikbi）のみ
-- 実行場所: dev SQL Editor（step3-1-dev-grant-fix.sql 適用後）
-- 読み取り専用。DBへの変更なし。
-- ============================================================
--
-- 確認対象: companies / brands / company_brands / company_licenses
-- 確認項目:
--   書き込み系: INSERT/UPDATE/DELETE/TRUNCATE/TRIGGER/REFERENCES = false
--   テーブルSELECT: false（カラムレベルのみで制御）
--   公開カラムSELECT: true（anon/authenticated で参照可能）
--   管理者専用カラムSELECT: false
--   service_role: 必要な権限が維持されていること
--
-- 期待値サマリー:
--   anon/authenticatedの全書き込み系権限 = false
--   anon/authenticatedのテーブルSELECT = false
--   anon/authenticatedの公開カラムSELECT = true
--   anon/authenticatedの管理者専用カラムSELECT = false
--   service_roleのALL権限 = true（brands/company_brands/company_licenses）
-- ============================================================

WITH

/* ── 01: テーブルレベル実効権限（has_table_privilege） ─────
   PUBLIC継承を含む実効権限を確認する。
   anon/authenticated: 全権限 false が期待値。
   service_role: SELECT/INSERT/UPDATE/DELETE = true が期待値。 */
c01 AS (
  SELECT jsonb_agg(
    jsonb_build_object(
      'role',       r,
      'table',      t,
      'insert',     has_table_privilege(r, 'public.' || t, 'INSERT'),
      'update',     has_table_privilege(r, 'public.' || t, 'UPDATE'),
      'delete',     has_table_privilege(r, 'public.' || t, 'DELETE'),
      'truncate',   has_table_privilege(r, 'public.' || t, 'TRUNCATE'),
      'trigger',    has_table_privilege(r, 'public.' || t, 'TRIGGER'),
      'references', has_table_privilege(r, 'public.' || t, 'REFERENCES'),
      'select',     has_table_privilege(r, 'public.' || t, 'SELECT')
    ) ORDER BY r, t
  ) AS v
  FROM (VALUES
    ('anon',          'companies'),
    ('anon',          'brands'),
    ('anon',          'company_brands'),
    ('anon',          'company_licenses'),
    ('authenticated', 'companies'),
    ('authenticated', 'brands'),
    ('authenticated', 'company_brands'),
    ('authenticated', 'company_licenses'),
    ('service_role',  'companies'),
    ('service_role',  'brands'),
    ('service_role',  'company_brands'),
    ('service_role',  'company_licenses')
  ) AS roles(r, t)
),

/* ── 02: 公開カラムのSELECT権限（has_column_privilege） ─────
   anon/authenticated: 公開カラムで true、管理者専用カラムで false。
   representative sample を確認する。                          */
c02 AS (
  SELECT jsonb_agg(
    jsonb_build_object(
      'role',   r,
      'table',  t,
      'col',    col,
      'select', has_column_privilege(r, 'public.' || t, col, 'SELECT')
    ) ORDER BY r, t, col
  ) AS v
  FROM (VALUES
    -- companies 公開列
    ('anon', 'companies', 'id'),
    ('anon', 'companies', 'name'),
    ('anon', 'companies', 'domains'),
    ('anon', 'companies', 'company_key'),
    ('anon', 'companies', 'verification_status'),
    ('anon', 'companies', 'updated_at'),
    -- companies 管理者専用列（false が期待値）
    ('anon', 'companies', 'admin_note'),
    ('anon', 'companies', 'verification_source_url'),
    -- brands 公開列
    ('anon', 'brands', 'id'),
    ('anon', 'brands', 'brand_key'),
    ('anon', 'brands', 'name'),
    -- brands 管理者専用列（false が期待値）
    ('anon', 'brands', 'notes'),
    -- company_brands 公開列
    ('anon', 'company_brands', 'id'),
    ('anon', 'company_brands', 'company_id'),
    ('anon', 'company_brands', 'brand_id'),
    ('anon', 'company_brands', 'relationship_type'),
    -- company_brands 管理者専用列（false が期待値）
    ('anon', 'company_brands', 'source_url'),
    ('anon', 'company_brands', 'notes'),
    -- company_licenses 公開列
    ('anon', 'company_licenses', 'id'),
    ('anon', 'company_licenses', 'company_id'),
    ('anon', 'company_licenses', 'license_type'),
    -- company_licenses 管理者専用列（false が期待値）
    ('anon', 'company_licenses', 'admin_note'),
    ('anon', 'company_licenses', 'verification_source_url')
  ) AS checks(r, t, col)
),

/* ── 03: 書き込み系カラムレベル権限の非存在確認 ──────────────
   INSERT/UPDATE は列単位でも付与されていないこと。             */
c03 AS (
  SELECT jsonb_build_object(
    'write_col_privileges_count',
    COUNT(*)::int,
    'detail',
    CASE WHEN COUNT(*) > 0
      THEN jsonb_agg(jsonb_build_object(
        'table', table_name, 'grantee', grantee,
        'col', column_name, 'privilege', privilege_type
      ))
      ELSE '[]'::jsonb
    END
  ) AS v
  FROM information_schema.column_privileges
  WHERE table_schema = 'public'
    AND table_name IN ('companies', 'brands', 'company_brands', 'company_licenses')
    AND grantee IN ('anon', 'authenticated', 'PUBLIC')
    AND privilege_type IN ('INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'TRIGGER', 'REFERENCES')
),

/* ── 04: 情報スキーマ上の残存テーブルレベルGRANT一覧 ──────────
   anon/authenticated/PUBLIC に残る権限を列挙する。
   修正後は全行が SELECT 以外の権限を持たないこと。            */
c04 AS (
  SELECT jsonb_agg(
    jsonb_build_object(
      'grantee',   grantee,
      'table',     table_name,
      'privilege', privilege_type
    ) ORDER BY grantee, table_name, privilege_type
  ) AS v
  FROM information_schema.role_table_grants
  WHERE table_schema = 'public'
    AND table_name IN ('companies', 'brands', 'company_brands', 'company_licenses')
    AND grantee IN ('anon', 'authenticated', 'PUBLIC')
)

SELECT section, result
FROM (
  SELECT '01_table_level_effective_privileges' AS section, (SELECT v FROM c01) AS result
  UNION ALL
  SELECT '02_column_select_by_col',                        (SELECT v FROM c02)
  UNION ALL
  SELECT '03_write_column_privileges_none',                (SELECT v FROM c03)
  UNION ALL
  SELECT '04_role_table_grants_remaining',                 COALESCE((SELECT v FROM c04), '[]'::jsonb)
) t
ORDER BY section;

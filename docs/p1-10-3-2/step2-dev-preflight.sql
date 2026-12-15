-- ============================================================
-- P1-10-3-2 STEP2 適用前検証SQL（統合版）
-- 対象環境: ERABERU-dev（iesvkpkvuylkgqxdikbi）
-- 実行場所: dev SQL Editor
-- 読み取り専用。DBへの変更なし。
-- step6-verify-before-migration.sql と補足SQL A〜H を統合済み。
-- ============================================================
--
-- 実行方法:
--   このファイル全体をコピーして dev SQL Editor に貼り付け、一括実行する。
--   結果は section 列（01〜16）+ result 列（JSONB）の 16行で返る。
--
-- 期待値サマリー（migration適用前の正常状態）:
--   ★ dev環境差異: dev DBは companies 4列（id/name/domains/created_at）・
--     既存20社なし・検証用会社1件のみ。step2-1-dev-seed実行後に本SQLを実行すること。
--
--   01: db_name 確認 + ダッシュボードのproject refがiesvkpkvuylkgqxdikbiであること
--   02: companies は 4列（id/name/domains/created_at）★devはcreated_at列あり
--   03: companies の行数は 21（seed後: 20社 + ERABERU検証住宅株式会社）
--   04: brands / company_brands / company_licenses は存在しない（[]）
--   05: brand_id / application_brand_name は存在しない（[]）
--   06: companies に anon / authenticated のテーブルレベル SELECT があること（REVOKE前）
--   07: companies の RLS は true
--   08: safe_salesperson_profiles は 14列
--   09: 20社すべて 1行ずつ存在（unique_check = 1）
--   10: exec_anon=false, exec_authenticated=false, exec_service_role=true
--   11: salesperson_profiles に brand_id / application_brand_name がない
--   12: 営業スナップショット取得済み（件数 0 以上）
--   13: anonymous_reviews / contract_reviews 件数・ID 一覧（比較用）
--   14: p1_5_applied=true、status_conditionに'pending'と'admin_hidden'が含まれること
--   15: schema_migrations_existsの値を記録（参考情報）
--   16: 既存FKに brand_id 関連制約なし
-- ============================================================

WITH

/* ── 01: DB接続先確認 ───────────────────────────────────────
   current_database() だけでは dev と本番を確実に区別できない。
   接続先は必ず Supabase ダッシュボードの project ref
   （URL: app.supabase.com/project/<ref>）で目視確認すること。
   期待値: dev = iesvkpkvuylkgqxdikbi（本番と異なること）    */
c01 AS (
  SELECT jsonb_build_object(
    'db_name',            current_database(),
    'pg_version',         current_setting('server_version'),
    'verify_project_ref', 'ダッシュボードURLのproject refがiesvkpkvuylkgqxdikbiであること'
  ) AS v
),

/* ── 02: companies 既存列構造 ─────────────────────────────
   dev は id / name / domains / created_at の 4列。
   本番は id / name / domains の 3列の想定。
   migration では created_at を追加しないため互換性あり。
   Phase 1 後は +11列 = dev 15列、本番 14列になる。           */
c02 AS (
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

/* ── 03: companies 行数 ───────────────────────────────────
   step2-1 seed 後・Phase 2 前: 21行（20社 + 検証用会社1件）。
   Phase 2 後: 71行（70法人マスタ + 検証用会社1件）。          */
c03 AS (
  SELECT jsonb_build_object('company_count', COUNT(*)::int) AS v
  FROM public.companies
),

/* ── 04: 新規テーブルの非存在確認 ─────────────────────────
   brands / company_brands / company_licenses は
   Phase 1 適用後に初めて作成される。適用前は 0行であること。  */
c04 AS (
  SELECT jsonb_agg(table_name ORDER BY table_name) AS v
  FROM information_schema.tables
  WHERE table_schema = 'public'
    AND table_name IN ('brands', 'company_brands', 'company_licenses')
),

/* ── 05: salesperson_profiles 新規列の非存在確認 ───────────
   brand_id / application_brand_name は Phase 1 適用後に追加。
   適用前は 0行であること。                                    */
c05 AS (
  SELECT jsonb_agg(column_name ORDER BY column_name) AS v
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'salesperson_profiles'
    AND column_name IN ('brand_id', 'application_brand_name')
),

/* ── 06: companies テーブルレベル GRANT（REVOKE 前の状態） ──
   Phase 1 の 100000 ファイルで REVOKE → カラムレベル再付与。
   適用前は anon / authenticated に SELECT があること。
   適用後は service_role のみ（anon/authenticated は列レベル）。*/
c06 AS (
  SELECT jsonb_agg(
    jsonb_build_object('grantee', grantee, 'privilege', privilege_type)
    ORDER BY grantee, privilege_type
  ) AS v
  FROM information_schema.role_table_grants
  WHERE table_schema = 'public' AND table_name = 'companies'
),

/* ── 07: companies RLS 状態 ───────────────────────────────
   RLS が有効（true）であること。migration では変更しない。    */
c07 AS (
  SELECT jsonb_build_object('rls_enabled', relrowsecurity) AS v
  FROM pg_class WHERE oid = 'public.companies'::regclass
),

/* ── 08: safe_salesperson_profiles 列構成 ─────────────────
   14列。Phase 1 で salesperson_profiles に 2列追加後も
   VIEW 定義は変わらず 14列のままであること。                 */
c08 AS (
  SELECT jsonb_agg(
    jsonb_build_object(
      'pos',  a.attnum,
      'col',  a.attname,
      'type', format_type(a.atttypid, a.atttypmod)
    ) ORDER BY a.attnum
  ) AS v
  FROM pg_attribute a
  WHERE a.attrelid = 'public.safe_salesperson_profiles'::regclass
    AND a.attnum > 0 AND NOT a.attisdropped
),

/* ── 09: 既存20社の存在・一意性・UUID・現在 domains ─────────
   UPDATE 対象20社が各1行のみ存在すること（unique_check = 1）。
   id（UUID）は migration 後も変わらないことを比較用に記録。
   domains は特に アイフルホーム・クレバリーホームが
   Phase 2 で '{}' に上書きされる点を記録しておく。          */
c09 AS (
  SELECT jsonb_agg(
    jsonb_build_object(
      'name',         name,
      'id',           id,
      'domains',      to_jsonb(domains),
      'unique_check', cnt
    ) ORDER BY name
  ) AS v
  FROM (
    SELECT name, id, domains,
           COUNT(*) OVER (PARTITION BY name) AS cnt
    FROM public.companies
    WHERE name IN (
      'アイフルホーム', 'アイ工務店', 'アキュラホーム', 'クレバリーホーム', 'タマホーム',
      'トヨタホーム', 'パナソニック ホームズ', 'ミサワホーム', 'ヤマダホームズ', 'ユニバーサルホーム',
      '一条工務店', '三井ホーム', '住友不動産', '住友林業', '大和ハウス工業',
      '日本ハウスホールディングス', 'ヘーベルハウス', '桧家住宅', '積水ハウス', 'セキスイハイム'
    )
  ) sub
),

/* ── 10: RPC EXECUTE 権限（proacl + has_function_privilege） ─
   confirm_company_email / issue_company_email_verification は
   service_role のみ EXECUTE であること（step1確認済み仕様）。
   anon / authenticated = false、service_role = true が期待値。
   proacl が NULL の場合はデフォルト権限（PUBLIC EXECUTE）が
   残っている可能性があるため報告すること。                   */
c10 AS (
  SELECT jsonb_agg(
    jsonb_build_object(
      'routine',          proname,
      'args',             pg_get_function_arguments(oid),
      'proacl',           proacl::text,
      'exec_anon',        has_function_privilege('anon',          oid, 'EXECUTE'),
      'exec_authenticated', has_function_privilege('authenticated', oid, 'EXECUTE'),
      'exec_service_role',  has_function_privilege('service_role',  oid, 'EXECUTE')
    ) ORDER BY proname, pg_get_function_arguments(oid)
  ) AS v
  FROM pg_proc
  WHERE pronamespace = 'public'::regnamespace
    AND proname IN ('confirm_company_email', 'issue_company_email_verification')
),

/* ── 11: salesperson_profiles 全列構造 ────────────────────
   brand_id / application_brand_name が存在しないことを含め
   全列を記録しておく（Phase 1 後との比較用）。               */
c11 AS (
  SELECT jsonb_agg(
    jsonb_build_object(
      'pos',      ordinal_position,
      'col',      column_name,
      'type',     data_type,
      'nullable', is_nullable
    ) ORDER BY ordinal_position
  ) AS v
  FROM information_schema.columns
  WHERE table_schema = 'public' AND table_name = 'salesperson_profiles'
),

/* ── 12: 営業スナップショット（個人情報最小化） ─────────────
   氏名・メールアドレス等の個人情報は取得しない。
   QR トークンは md5 ハッシュで同一性確認のみ。
   migration 前後でこれらの値が変わらないことを比較する。     */
c12 AS (
  SELECT jsonb_agg(
    jsonb_build_object(
      'profile_id',     sp.id,
      'user_id',        sp.user_id,
      'company_id',     sp.company_id,
      'company_name',   c.name,
      'is_verified',    sp.is_verified,
      'email_verified_at', sp.company_email_verified_at,
      'email_verified_hash', CASE
                               WHEN sp.company_email_verified_at IS NOT NULL
                               THEN md5(sp.company_email_verified_at::text)
                               ELSE NULL
                             END,
      'status',         sp.status,
      'is_visible',     sp.is_visible,
      'qr_token_hash',  CASE
                          WHEN sp.qr_token IS NOT NULL THEN md5(sp.qr_token::text)
                          ELSE NULL
                        END
    ) ORDER BY sp.created_at
  ) AS v
  FROM public.salesperson_profiles sp
  LEFT JOIN public.companies c ON c.id = sp.company_id
),

/* ── 13: 口コミ件数・ID 一覧（同一性比較用） ─────────────
   migration 前後で件数・ID が変わらないことを確認する。
   ID 一覧は id で ORDER BY して順序を固定する。              */
c13 AS (
  SELECT jsonb_build_object(
    'anonymous_reviews_total', (SELECT COUNT(*)::int FROM public.anonymous_reviews),
    'anonymous_reviews_ids',   (SELECT jsonb_agg(id ORDER BY id) FROM public.anonymous_reviews),
    'contract_reviews_total',  (SELECT COUNT(*)::int FROM public.contract_reviews),
    'contract_reviews_ids',    (SELECT jsonb_agg(id ORDER BY id) FROM public.contract_reviews)
  ) AS v
),

/* ── 14: P1-5 適用確認（QR 受付 status 条件を抽出） ─────────
   get_salesperson_by_qr_token の関数定義から status 条件行を
   正規表現で抽出して返す。
   期待値: status_condition に 'pending' と 'admin_hidden' が
   含まれること。p1_5_applied = true であること。             */
c14 AS (
  SELECT jsonb_build_object(
    'p1_5_applied',
    pg_get_functiondef('public.get_salesperson_by_qr_token(text)'::regprocedure)
      LIKE '%admin_hidden%',
    'status_condition',
    (regexp_match(
      pg_get_functiondef('public.get_salesperson_by_qr_token(text)'::regprocedure),
      'status\s+IN\s*\([^)]+\)'
    ))[1]
  ) AS v
),

/* ── 15: migration 履歴テーブル存在確認 ──────────────────
   本プロジェクトは SQL Editor 手動適用のため、
   supabase_migrations.schema_migrations は存在しない可能性がある。
   to_regclass で存在確認のみ行い、直接参照しない。
   実際の適用状況はDB実態（02〜05, 14）で判断する方針。     */
c15 AS (
  SELECT jsonb_build_object(
    'schema_migrations_exists',
    to_regclass('supabase_migrations.schema_migrations') IS NOT NULL,
    'note',
    'SQL Editor手動適用分は記録されない。適用状況はDB実態（02〜05, 14）で確認する'
  ) AS v
),

/* ── 16: 既存 FK 制約（brands/brand_id 関連の非存在確認） ──
   companies / salesperson_profiles の既存 FK を記録。
   brand_id FK（→ brands）は Phase 1 後に追加される。
   適用前は company_id FK のみであること。                    */
c16 AS (
  SELECT jsonb_agg(
    jsonb_build_object(
      'table',      tc.table_name,
      'constraint', tc.constraint_name,
      'type',       tc.constraint_type,
      'col',        kcu.column_name,
      'ref_table',  ccu.table_name,
      'ref_col',    ccu.column_name
    ) ORDER BY tc.table_name, tc.constraint_name
  ) AS v
  FROM information_schema.table_constraints tc
  JOIN information_schema.key_column_usage kcu
    ON tc.constraint_name = kcu.constraint_name
    AND tc.table_schema   = kcu.table_schema
  LEFT JOIN information_schema.referential_constraints rc
    ON tc.constraint_name = rc.constraint_name
    AND tc.table_schema   = rc.constraint_schema
  LEFT JOIN information_schema.constraint_column_usage ccu
    ON rc.unique_constraint_name = ccu.constraint_name
    AND rc.unique_constraint_schema = ccu.table_schema
  WHERE tc.table_schema = 'public'
    AND tc.table_name IN ('companies', 'salesperson_profiles')
    AND tc.constraint_type IN ('PRIMARY KEY', 'FOREIGN KEY', 'UNIQUE')
)

SELECT section, result
FROM (
  SELECT '01_db_identity'                   AS section, (SELECT v FROM c01)                              AS result
  UNION ALL
  SELECT '02_companies_columns',                        (SELECT v FROM c02)
  UNION ALL
  SELECT '03_companies_row_count',                      (SELECT v FROM c03)
  UNION ALL
  SELECT '04_new_tables_exist',                         COALESCE((SELECT v FROM c04), '[]'::jsonb)
  UNION ALL
  SELECT '05_sp_new_cols_exist',                        COALESCE((SELECT v FROM c05), '[]'::jsonb)
  UNION ALL
  SELECT '06_companies_grants',                         COALESCE((SELECT v FROM c06), '[]'::jsonb)
  UNION ALL
  SELECT '07_companies_rls',                            (SELECT v FROM c07)
  UNION ALL
  SELECT '08_safe_view_columns',                        (SELECT v FROM c08)
  UNION ALL
  SELECT '09_existing_20_companies',                    COALESCE((SELECT v FROM c09), '[]'::jsonb)
  UNION ALL
  SELECT '10_rpc_execute_grants',                       COALESCE((SELECT v FROM c10), '[]'::jsonb)
  UNION ALL
  SELECT '11_salesperson_profiles_columns',             (SELECT v FROM c11)
  UNION ALL
  SELECT '12_salesperson_snapshot',                     COALESCE((SELECT v FROM c12), '[]'::jsonb)
  UNION ALL
  SELECT '13_reviews',                                  (SELECT v FROM c13)
  UNION ALL
  SELECT '14_p1_5_check',                               (SELECT v FROM c14)
  UNION ALL
  SELECT '15_migration_history_cli_only',               COALESCE((SELECT v FROM c15), '[]'::jsonb)
  UNION ALL
  SELECT '16_existing_fk_constraints',                  COALESCE((SELECT v FROM c16), '[]'::jsonb)
) t
ORDER BY section;

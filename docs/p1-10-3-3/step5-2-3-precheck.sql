-- P1-10-3-3 STEP5-2-3 適用前確認（dev の SQL Editor で実行する。読み取り専用）
--
-- 対象 migration:
--   supabase/migrations/20261210000000_p1_10_3_3_affiliation_status_fc_type.sql（①）
--   supabase/migrations/20261210000100_p1_10_3_3_affiliation_log.sql（②）
--
-- 出力は1行1項目（check_id / title / result）。氏名・メールアドレス・口コミ本文・トークン・ハッシュは出力しない。
-- すべての項目が「期待値」と一致した場合だけ ① ② を適用する。1つでも違えば適用せず、結果を共有する。

SELECT * FROM (

-- P-01 作成予定のオブジェクトが未作成であること
-- 期待値: すべて false
SELECT 'P-01' AS check_id, '作成予定のオブジェクトが未作成' AS title,
  jsonb_build_object(
    'col_affiliation_status', EXISTS (SELECT 1 FROM information_schema.columns
       WHERE table_schema = 'public' AND table_name = 'salesperson_profiles' AND column_name = 'affiliation_status'),
    'col_application_fc_type', EXISTS (SELECT 1 FROM information_schema.columns
       WHERE table_schema = 'public' AND table_name = 'salesperson_profiles' AND column_name = 'application_fc_type'),
    'table_affiliation_log', to_regclass('public.salesperson_affiliation_log') IS NOT NULL,
    'fn_record', to_regprocedure('public.record_salesperson_affiliation_change()') IS NOT NULL,
    'fn_log_guard', to_regprocedure('public.prevent_salesperson_affiliation_log_change()') IS NOT NULL,
    'constraint_names_taken', (SELECT count(*) FROM pg_constraint
       WHERE conname IN ('salesperson_profiles_affiliation_status_check',
                         'salesperson_profiles_application_fc_type_check',
                         'salesperson_profiles_company_name_by_affiliation_check',
                         'salesperson_profiles_unaffiliated_consistency_check')) > 0,
    'trigger_names_taken', (SELECT count(*) FROM pg_trigger
       WHERE tgname IN ('record_affiliation_log_on_insert', 'record_affiliation_log_on_update')) > 0
  ) AS result

UNION ALL
-- P-02 salesperson_profiles の既存制約
-- 期待値: CHECK 2・FOREIGN KEY 3・PRIMARY KEY 1（Q02・Q03 と同じ）
SELECT 'P-02', 'salesperson_profiles の既存制約',
  (SELECT jsonb_build_object(
     'by_type', jsonb_object_agg(t, n),
     'names', (SELECT jsonb_agg(conname::text || ':' || contype::text ORDER BY conname)
                 FROM pg_constraint WHERE conrelid = 'public.salesperson_profiles'::regclass))
     FROM (SELECT CASE contype WHEN 'c' THEN 'check' WHEN 'f' THEN 'foreign_key'
                               WHEN 'p' THEN 'primary_key' WHEN 'u' THEN 'unique' ELSE contype::text END AS t,
                  count(*) AS n
             FROM pg_constraint WHERE conrelid = 'public.salesperson_profiles'::regclass
            GROUP BY 1) s)

UNION ALL
-- P-03 salesperson_profiles の既存トリガー
-- 期待値: 5件・すべて enabled = 'O'
SELECT 'P-03', 'salesperson_profiles の既存トリガー',
  (SELECT jsonb_agg(jsonb_build_object('name', t.tgname, 'enabled', t.tgenabled::text,
                                       'function', p.proname) ORDER BY t.tgname)
     FROM pg_trigger t JOIN pg_proc p ON p.oid = t.tgfoid
    WHERE t.tgrelid = 'public.salesperson_profiles'::regclass AND NOT t.tgisinternal)

UNION ALL
-- P-04 置き換える3関数がリポジトリの定義（20261209000000）と同じであること
-- 期待値: matches_repo がすべて true・security_definer false・config に search_path=""
SELECT 'P-04', '置き換える3関数の現行定義',
  (SELECT jsonb_agg(jsonb_build_object(
            'function', p.proname,
            'matches_repo', md5(replace(p.prosrc, E'\r\n', E'\n')) = CASE p.proname
                WHEN 'confirm_company_email'                   THEN '92ca45c03ebe2c50928ec9f20fbe66b8'
                WHEN 'prevent_salesperson_company_change'      THEN '3795cbd3a71042a7702193711d629e09'
                WHEN 'invalidate_tokens_on_affiliation_change' THEN '30806786e67dcbb8c1da55adbec571b1'
              END,
            'security_definer', p.prosecdef,
            'config', p.proconfig) ORDER BY p.proname)
     FROM pg_proc p
    WHERE p.pronamespace = 'public'::regnamespace
      AND p.proname IN ('confirm_company_email', 'prevent_salesperson_company_change',
                        'invalidate_tokens_on_affiliation_change'))

UNION ALL
-- P-05 公開ビューの現行定義
-- 期待値: reloptions NULL・14列・WHERE が status = 'active' AND is_visible = true のみ
--         （viewdef は 20261126010000 の定義と照合する。個人情報は含まれない）
SELECT 'P-05', '公開ビューの現行定義',
  jsonb_build_object(
    'reloptions', (SELECT c.reloptions FROM pg_class c WHERE c.oid = 'public.safe_salesperson_profiles'::regclass),
    'owner', (SELECT pg_get_userbyid(c.relowner) FROM pg_class c WHERE c.oid = 'public.safe_salesperson_profiles'::regclass),
    'columns', (SELECT jsonb_agg(a.attname || ':' || format_type(a.atttypid, a.atttypmod) ORDER BY a.attnum)
                  FROM pg_attribute a
                 WHERE a.attrelid = 'public.safe_salesperson_profiles'::regclass AND a.attnum > 0 AND NOT a.attisdropped),
    'viewdef', pg_get_viewdef('public.safe_salesperson_profiles'::regclass, true),
    'depending_views', (SELECT count(*) FROM pg_depend d JOIN pg_rewrite r ON r.oid = d.objid
                         WHERE d.refobjid = 'public.safe_salesperson_profiles'::regclass
                           AND r.ev_class <> 'public.safe_salesperson_profiles'::regclass)
  )

UNION ALL
-- P-06 既存データ
-- 期待値: total 7・company_name_null 0・status は active 5 / pending 2
SELECT 'P-06', '既存の営業データ',
  (SELECT jsonb_build_object(
     'total', count(*),
     'company_name_null', count(*) FILTER (WHERE company_name IS NULL),
     'is_verified_null', count(*) FILTER (WHERE is_verified IS NULL),
     'status', (SELECT jsonb_object_agg(status, n) FROM
                 (SELECT status, count(*) n FROM public.salesperson_profiles GROUP BY status) s),
     'reviews_total', (SELECT count(*) FROM public.anonymous_reviews))
     FROM public.salesperson_profiles)

UNION ALL
-- P-07 salesperson_profiles のテーブル権限・列単位の権限（新しい列が API ロールに見えるかの前提）
-- 期待値: anon の SELECT の有無を確認（true の場合は RLS ポリシーも共有する）。
--         authenticated は SELECT・UPDATE のみ（Q21）
SELECT 'P-07', 'salesperson_profiles の権限',
  jsonb_build_object(
    'anon',          jsonb_build_object(
       'select', has_table_privilege('anon', 'public.salesperson_profiles', 'SELECT'),
       'update', has_table_privilege('anon', 'public.salesperson_profiles', 'UPDATE'),
       'column_grants', (SELECT count(*) FROM information_schema.column_privileges
                          WHERE table_schema = 'public' AND table_name = 'salesperson_profiles' AND grantee = 'anon')),
    'authenticated', jsonb_build_object(
       'select', has_table_privilege('authenticated', 'public.salesperson_profiles', 'SELECT'),
       'insert', has_table_privilege('authenticated', 'public.salesperson_profiles', 'INSERT'),
       'update', has_table_privilege('authenticated', 'public.salesperson_profiles', 'UPDATE'),
       'delete', has_table_privilege('authenticated', 'public.salesperson_profiles', 'DELETE')),
    'anon_policies', (SELECT jsonb_agg(policyname || ':' || cmd) FROM pg_policies
                       WHERE schemaname = 'public' AND tablename = 'salesperson_profiles'
                         AND ('anon' = ANY (roles) OR 'public' = ANY (roles)))
  )

UNION ALL
-- P-08 public スキーマの既定権限（新規テーブル・シーケンス・関数に自動付与される権限）
-- 期待値: 内容を確認する（migration ② の REVOKE の対象範囲の確認）
SELECT 'P-08', 'public スキーマの既定権限',
  (SELECT jsonb_agg(jsonb_build_object(
            'owner', pg_get_userbyid(d.defaclrole),
            'type', d.defaclobjtype,
            'acl', d.defaclacl::text))
     FROM pg_default_acl d
    WHERE d.defaclnamespace = 'public'::regnamespace)

UNION ALL
-- P-09 JWT クレーム・ロールを書き換えうる関数が API から実行できないこと（変更者判定の信頼境界）
-- 期待値: 0件
SELECT 'P-09', 'set_config を含み API ロールが実行できる関数',
  (SELECT jsonb_build_object('count', count(*), 'functions', jsonb_agg(n.nspname || '.' || p.proname))
     FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname IN ('public', 'graphql_public')
      AND p.prosrc ILIKE '%set_config%'
      AND (has_function_privilege('anon', p.oid, 'EXECUTE')
           OR has_function_privilege('authenticated', p.oid, 'EXECUTE')))

UNION ALL
-- P-10 SQL Editor の接続情報（変更者判定の期待値の確定に使う）
-- 期待値: session_user が postgres または supabase_admin、role が none
SELECT 'P-10', 'SQL Editor の接続情報',
  jsonb_build_object(
    'session_user', session_user,
    'current_user', current_user,
    'role_setting', current_setting('role', true),
    'jwt_claims_set', nullif(current_setting('request.jwt.claims', true), '') IS NOT NULL,
    'roles_exist', (SELECT jsonb_object_agg(r, EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r))
                      FROM unnest(ARRAY['authenticator', 'anon', 'authenticated', 'service_role',
                                        'postgres', 'supabase_admin']) r),
    'server_version', current_setting('server_version')
  )

UNION ALL
-- P-11 company_email_verifications の未使用・未失効トークン（適用時の失効対象の把握）
-- 期待値: 件数のみ確認（T-35 後は 0 件の見込み）
SELECT 'P-11', '未使用・未失効の確認トークン',
  (SELECT jsonb_build_object('live', count(*))
     FROM public.company_email_verifications
    WHERE used_at IS NULL AND invalidated_at IS NULL AND expires_at > now())

) checks
ORDER BY check_id;

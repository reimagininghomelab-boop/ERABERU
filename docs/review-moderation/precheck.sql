-- 口コミ管理・モデレーション migration（20261225000000_review_moderation_3axis.sql）適用前の事前確認
-- dev の SQL Editor で実行する。読み取り専用（SELECT のみ）。
-- 結果を確認してから migration を適用する。中止条件は各項目の「期待」を参照。

-- ------------------------------------------------------------
-- P-01 status の分布（期待: visible / superseded のみ。hidden・NULL・その他が1件でもあれば migration は中止される）
-- ------------------------------------------------------------
SELECT coalesce(status, '(NULL)') AS status, count(*) AS rows
FROM public.anonymous_reviews
GROUP BY 1
ORDER BY 1;

-- ------------------------------------------------------------
-- P-02 列の型と既存の3軸列の有無
--   期待: display_state / moderation_state / review_state が存在しない
--         id = uuid、rating = 整数型、status = text
-- ------------------------------------------------------------
SELECT column_name, data_type, is_nullable, column_default
FROM information_schema.columns
WHERE table_schema = 'public' AND table_name = 'anonymous_reviews'
ORDER BY ordinal_position;

-- ------------------------------------------------------------
-- P-03 同名オブジェクトの有無（期待: 0 行）
-- ------------------------------------------------------------
SELECT 'table' AS kind, c.relname AS name
FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public' AND c.relname IN ('review_moderation_logs')
UNION ALL
SELECT 'function', p.proname
FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public' AND p.proname IN (
  'sync_anonymous_review_status', 'record_review_state_change', 'prevent_review_moderation_log_change',
  'salesperson_set_review_display', 'admin_moderate_review', 'get_my_salesperson_reviews',
  'is_salesperson_review_restricted', 'get_salesperson_review_summary', 'admin_get_review_states',
  'derive_review_status'
);

-- ------------------------------------------------------------
-- P-04 anonymous_reviews のトリガー（期待: 既存トリガーの把握。backfill の UPDATE で発火するものがないか確認）
-- ------------------------------------------------------------
SELECT t.tgname, pg_get_triggerdef(t.oid) AS definition
FROM pg_trigger t
WHERE t.tgrelid = 'public.anonymous_reviews'::regclass AND NOT t.tgisinternal
ORDER BY t.tgname;

-- ------------------------------------------------------------
-- P-05 anonymous_reviews の RLS ポリシー（期待: 7件。admin 系はメール判定）
-- ------------------------------------------------------------
SELECT policyname, cmd, roles, qual, with_check
FROM pg_policies
WHERE schemaname = 'public' AND tablename = 'anonymous_reviews'
ORDER BY policyname;

-- ------------------------------------------------------------
-- P-06 anonymous_reviews のテーブル権限・列権限（anon / authenticated）
--   確認: UPDATE（status 列）などの書き込み権限が残っているか。migration で INSERT / UPDATE / DELETE / TRUNCATE を剥奪する
-- ------------------------------------------------------------
SELECT 'table' AS level, grantee, privilege_type, NULL::text AS column_name
FROM information_schema.role_table_grants
WHERE table_schema = 'public' AND table_name = 'anonymous_reviews'
  AND grantee IN ('anon', 'authenticated', 'PUBLIC')
UNION ALL
SELECT 'column', grantee, privilege_type, column_name
FROM information_schema.column_privileges
WHERE table_schema = 'public' AND table_name = 'anonymous_reviews'
  AND grantee IN ('anon', 'authenticated', 'PUBLIC')
ORDER BY 1, 2, 3, 4;

-- ------------------------------------------------------------
-- P-07 anonymous_reviews を参照・更新する関数（状態変更経路の洗い出し）
--   確認: INSERT / UPDATE を含む関数がすべて SECURITY DEFINER（所有者 postgres）であること
--         status を 'visible' / 'hidden' に UPDATE する関数がないこと（あればトリガーで拒否されるため要対応）
-- ------------------------------------------------------------
SELECT p.proname,
       pg_get_function_identity_arguments(p.oid) AS args,
       p.prosecdef AS security_definer,
       pg_get_userbyid(p.proowner) AS owner,
       p.proconfig AS config,
       (p.prosrc ~* 'update\s+public\.anonymous_reviews|update\s+anonymous_reviews') AS has_update,
       (p.prosrc ~* 'insert\s+into\s+public\.anonymous_reviews|insert\s+into\s+anonymous_reviews') AS has_insert,
       (p.prosrc ~* 'delete\s+from\s+public\.anonymous_reviews|delete\s+from\s+anonymous_reviews') AS has_delete
FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public' AND p.prosrc ILIKE '%anonymous_reviews%'
ORDER BY p.proname;

-- ------------------------------------------------------------
-- P-08 現行の集計関数 get_salesperson_review_stats の定義（リポジトリに定義がないため実物を確認する）
--   新しい集計は get_salesperson_review_summary で提供し、画面からの呼び出しはなくなる。
--   定義を確認した上で、廃止（DROP）するかを別途判断する
-- ------------------------------------------------------------
SELECT p.proname, pg_get_function_identity_arguments(p.oid) AS args,
       p.prosecdef, p.proconfig, pg_get_functiondef(p.oid) AS definition
FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public' AND p.proname = 'get_salesperson_review_stats';

-- ------------------------------------------------------------
-- P-09 anonymous_reviews を参照するビュー（期待: 状態列の意味が変わる影響の把握）
-- ------------------------------------------------------------
SELECT DISTINCT view_schema, view_name
FROM information_schema.view_table_usage
WHERE table_schema = 'public' AND table_name = 'anonymous_reviews'
ORDER BY 1, 2;

-- ------------------------------------------------------------
-- P-10 anonymous_reviews の所有者と外部キー（期待: 所有者 postgres。salesperson_id の削除時動作を把握）
-- ------------------------------------------------------------
SELECT pg_get_userbyid(c.relowner) AS owner, c.relrowsecurity AS rls_enabled
FROM pg_class c WHERE c.oid = 'public.anonymous_reviews'::regclass;

SELECT conname, pg_get_constraintdef(oid) AS definition
FROM pg_constraint
WHERE conrelid = 'public.anonymous_reviews'::regclass
ORDER BY conname;

-- ============================================================
-- 追加の事前確認（2026-12-25 dev 検証指示）
-- ============================================================

-- ------------------------------------------------------------
-- P-00 接続先が dev であること（最初に実行する）
--   1. ブラウザのアドレスバーが https://supabase.com/dashboard/project/iesvkpkvuylkgqxdikbi/... であること
--      （本番 jydawtmlshofviszztbu なら直ちに中止）
--   2. 参考: dev の件数（2026-12-25 KPI 検証時点: 営業 10・口コミ 10。本番は口コミ 0 件程度の想定）
-- ------------------------------------------------------------
SELECT (SELECT count(*) FROM public.salesperson_profiles) AS salesperson_profiles,
       (SELECT count(*) FROM public.anonymous_reviews)    AS anonymous_reviews,
       (SELECT count(*) FROM public.review_consents)      AS review_consents,
       current_database() AS db;

-- ------------------------------------------------------------
-- P-11 migration の適用履歴（CLI 経由の適用だけが記録される。SQL Editor で適用した分は載らない）
--   期待: 20261225000000 が存在しない
-- ------------------------------------------------------------
SELECT CASE WHEN to_regclass('supabase_migrations.schema_migrations') IS NULL
            THEN 'schema_migrations なし（SQL Editor 適用のため履歴なし）' ELSE 'schema_migrations あり（次のクエリで確認）' END AS note;
-- 上が「あり」の場合のみ実行:
-- SELECT version, name FROM supabase_migrations.schema_migrations ORDER BY version DESC LIMIT 15;

-- ------------------------------------------------------------
-- P-12 投稿関数の定義と実行権限
--   期待: submit_email_verified_review は service_role のみ（anon / authenticated 不可）
--         submit_authenticated_review は authenticated 可・anon 不可
--         どちらも SECURITY DEFINER・所有者 postgres（トリガーで「信頼できるロール」として扱われる前提）
-- ------------------------------------------------------------
SELECT p.oid::regprocedure AS function,
       p.prosecdef AS security_definer,
       pg_get_userbyid(p.proowner) AS owner,
       has_function_privilege('anon', p.oid, 'EXECUTE') AS anon_exec,
       has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated_exec,
       has_function_privilege('service_role', p.oid, 'EXECUTE') AS service_role_exec
FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.proname IN ('submit_email_verified_review', 'submit_authenticated_review',
                    'get_my_reviews', 'get_salesperson_review_stats', 'link_anonymous_reviews_by_ip')
ORDER BY 1;

-- ------------------------------------------------------------
-- P-13 投稿関数の本文が status を 'superseded' 以外に UPDATE していないこと（期待: 0 行）
--   migration 後のトリガーは superseded 以外の status 直接変更を拒否するため
-- ------------------------------------------------------------
SELECT p.oid::regprocedure AS function
FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.prosrc ~* 'update\s+(public\.)?anonymous_reviews'
  AND p.prosrc ~* 'set\s+status\s*=\s*''(visible|hidden)''';

-- ------------------------------------------------------------
-- P-14 監査ログの操作主体の前提: PostgREST 経由の接続ロールが authenticator であること
--   （migration の記録関数は session_user = 'authenticator' のときだけ auth.uid() を記録する。
--     SQL Editor からの実行は postgres のため、ここでは存在だけを確認する）
-- ------------------------------------------------------------
SELECT rolname, rolcanlogin FROM pg_roles WHERE rolname IN ('authenticator', 'authenticated', 'anon', 'service_role') ORDER BY 1;

-- ------------------------------------------------------------
-- P-15 offers のトリガー（参考: 相談の通知などの副作用の把握。検証 SQL では offers に書き込まない）
-- ------------------------------------------------------------
SELECT t.tgname, pg_get_triggerdef(t.oid) AS definition
FROM pg_trigger t
WHERE t.tgrelid = 'public.offers'::regclass AND NOT t.tgisinternal;

-- ------------------------------------------------------------
-- P-16 旧集計関数 get_salesperson_review_stats を参照する DB オブジェクト（2026-12-25 追加分。この項目だけ実行する）
--   期待: 0 行（関数本文・ビューからの参照なし）。行がある場合は、migration の実行権限剥奪の影響を確認する
--   注: plpgsql の本文からの参照は pg_depend に載らないため、本文の文字列でも探す
-- ------------------------------------------------------------
SELECT 'function_body' AS kind, p.oid::regprocedure::text AS object
FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname NOT IN ('pg_catalog', 'information_schema')
  AND p.proname <> 'get_salesperson_review_stats'
  AND p.prosrc ILIKE '%get_salesperson_review_stats%'
UNION ALL
SELECT 'view', c.oid::regclass::text
FROM pg_depend d
JOIN pg_rewrite r ON r.oid = d.objid
JOIN pg_class c ON c.oid = r.ev_class
WHERE d.refobjid = to_regprocedure('public.get_salesperson_review_stats(uuid)')
UNION ALL
SELECT 'policy', pol.polname || ' ON ' || pol.polrelid::regclass::text
FROM pg_policy pol
WHERE pg_get_expr(pol.polqual, pol.polrelid) ILIKE '%get_salesperson_review_stats%'
   OR pg_get_expr(pol.polwithcheck, pol.polrelid) ILIKE '%get_salesperson_review_stats%';

-- ------------------------------------------------------------
-- P-17 link_anonymous_reviews_by_ip(text) の定義（2026-12-25 追加分・読み取り専用。今回の migration とは無関係の別課題の確認）
--   本番は 2026-12-22 に無効化（常に 0 を返す・本文 59 文字・UPDATE なし）を確認済み。dev が同じ状態かを確認する
--   期待: body_has_update = false、body_mentions_reviews = false
-- ------------------------------------------------------------
SELECT p.oid::regprocedure AS function,
       p.prosecdef AS security_definer,
       (p.prosrc ~* 'update') AS body_has_update,
       (p.prosrc ILIKE '%anonymous_reviews%') AS body_mentions_reviews,
       length(p.prosrc) AS body_length,
       pg_get_functiondef(p.oid) AS definition
FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public' AND p.proname = 'link_anonymous_reviews_by_ip';

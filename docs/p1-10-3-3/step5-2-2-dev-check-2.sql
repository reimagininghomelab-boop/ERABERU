-- P1-10-3-3 STEP5-2-2 dev DB 追加確認（一括実行版・その2）
--
-- 実行先: dev Supabase（project ref: iesvkpkvuylkgqxdikbi）の SQL Editor
-- 性質  : 読み取り専用（SELECT のみ）
-- 出力  : 1行 = 1確認項目（check_id・title・result）
-- 秘密情報: 氏名・メールアドレス・口コミ本文・トークンのハッシュ・メールハッシュは出力しない
--           （Q20 はテストデータの特定のためにメールアドレスで絞り込むが、出力には含めない）
--
-- 各項目の目的: docs/p1-10-3-3/step5-2-2-final-design.md §9
-- T-35 の事前・事後確認（T35-A・T35-B）は実行のタイミングが異なるため、本ファイルには含めない

SELECT check_id, title, result
FROM (

  -- Q15 offers のテーブル単位の権限
  SELECT 'Q15' AS check_id, 'offers のテーブル権限' AS title,
         coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.grantee, t.privilege_type), '[]'::jsonb) AS result
  FROM (
    SELECT grantee::text AS grantee, privilege_type::text AS privilege_type
    FROM information_schema.role_table_grants
    WHERE table_schema = 'public' AND table_name = 'offers'
      AND grantee IN ('anon', 'authenticated', 'service_role', 'PUBLIC')
  ) t

  UNION ALL
  -- Q16 offers の列単位の INSERT・UPDATE 権限（テーブル単位の REVOKE では消えないため確認する）
  SELECT 'Q16', 'offers の列単位の INSERT/UPDATE 権限',
         coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.grantee, t.privilege_type, t.column_name), '[]'::jsonb)
  FROM (
    SELECT grantee::text AS grantee, column_name::text AS column_name, privilege_type::text AS privilege_type
    FROM information_schema.column_privileges
    WHERE table_schema = 'public' AND table_name = 'offers'
      AND grantee IN ('anon', 'authenticated', 'PUBLIC')
      AND privilege_type IN ('INSERT', 'UPDATE')
  ) t

  UNION ALL
  -- Q17 offers への実効権限（anon・authenticated から直接書き込めるか）
  SELECT 'Q17', 'offers への実効権限',
         jsonb_build_array(jsonb_build_object(
           'authenticated_insert', has_table_privilege('authenticated', 'public.offers', 'INSERT'),
           'authenticated_update', has_table_privilege('authenticated', 'public.offers', 'UPDATE'),
           'authenticated_delete', has_table_privilege('authenticated', 'public.offers', 'DELETE'),
           'anon_insert',          has_table_privilege('anon', 'public.offers', 'INSERT'),
           'anon_update',          has_table_privilege('anon', 'public.offers', 'UPDATE'),
           'anon_delete',          has_table_privilege('anon', 'public.offers', 'DELETE'),
           'rls_enabled',          (SELECT c.relrowsecurity FROM pg_class c WHERE c.oid = 'public.offers'::regclass)
         ))

  UNION ALL
  -- Q18 offers のトリガーと制約
  SELECT 'Q18', 'offers のトリガーと制約',
         jsonb_build_object(
           'triggers', (
             SELECT coalesce(jsonb_agg(jsonb_build_object(
                      'tgname', tr.tgname::text,
                      'function_name', p.proname::text,
                      'definition', pg_get_triggerdef(tr.oid)) ORDER BY tr.tgname), '[]'::jsonb)
             FROM pg_trigger tr JOIN pg_proc p ON p.oid = tr.tgfoid
             WHERE tr.tgrelid = 'public.offers'::regclass AND NOT tr.tgisinternal),
           'constraints', (
             SELECT coalesce(jsonb_agg(jsonb_build_object(
                      'conname', conname::text,
                      'contype', contype::text,
                      'definition', pg_get_constraintdef(oid)) ORDER BY conname), '[]'::jsonb)
             FROM pg_constraint WHERE conrelid = 'public.offers'::regclass)
         )

  UNION ALL
  -- Q19 offers に書き込む可能性のある public 関数（SECURITY DEFINER 経由の迂回の確認。関数本文は出力しない）
  SELECT 'Q19', 'offers を参照する public 関数',
         coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.function_name), '[]'::jsonb)
  FROM (
    SELECT p.proname::text AS function_name,
           pg_get_function_identity_arguments(p.oid) AS arguments,
           p.prosecdef AS security_definer,
           (p.prosrc ~* 'insert\s+into\s+(public\.)?offers') AS inserts_offers,
           (p.prosrc ~* 'update\s+(public\.)?offers')         AS updates_offers,
           has_function_privilege('anon', p.oid, 'EXECUTE')          AS anon_execute,
           has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated_execute
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.prosrc ~* '\moffers\M'
  ) t

  UNION ALL
  -- Q20 STEP5-2 テスト営業の口コミの作成経緯（本文・メールハッシュは出力しない）
  SELECT 'Q20', 'テスト営業の口コミの作成経緯',
         coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.review_created_at), '[]'::jsonb)
  FROM (
    SELECT sp.id                                  AS salesperson_id,
           sp.created_at                          AS profile_created_at,
           r.id                                   AS review_id,
           r.created_at                           AS review_created_at,
           (r.created_at >= sp.created_at)        AS review_after_profile_created,
           r.phase,
           r.source,
           r.status,
           r.rating,
           char_length(coalesce(r.content, ''))   AS content_length,
           (r.user_id IS NOT NULL)                AS has_reviewer_user_id,
           (r.user_id IS NOT DISTINCT FROM sp.user_id) AS reviewer_is_salesperson_self,
           (r.email_hash IS NOT NULL)             AS has_email_hash,
           (r.qr_token::text IS NOT DISTINCT FROM sp.qr_token::text) AS posted_with_current_qr_token,
           (SELECT count(*) FROM public.anonymous_reviews r2
             WHERE r2.email_hash = r.email_hash AND r2.salesperson_id <> sp.id) AS same_reviewer_reviews_for_other_salespersons
    FROM public.salesperson_profiles sp
    JOIN public.anonymous_reviews r ON r.salesperson_id = sp.id
    WHERE lower(trim(sp.application_email)) = 'ie.hitooshi+sales02@gmail.com'
  ) t

  UNION ALL
  -- Q21 salesperson_profiles の権限（新しい列の権限設計用）
  SELECT 'Q21', 'salesperson_profiles の権限',
         jsonb_build_object(
           'table_privileges', (
             SELECT coalesce(jsonb_agg(jsonb_build_object('grantee', grantee::text, 'privilege', privilege_type::text)
                    ORDER BY grantee, privilege_type), '[]'::jsonb)
             FROM information_schema.role_table_grants
             WHERE table_schema = 'public' AND table_name = 'salesperson_profiles'
               AND grantee IN ('anon', 'authenticated', 'service_role', 'PUBLIC')),
           'column_privilege_counts', (
             SELECT coalesce(jsonb_agg(jsonb_build_object('grantee', g, 'privilege', pt, 'columns', n)
                    ORDER BY g, pt), '[]'::jsonb)
             FROM (
               SELECT grantee::text AS g, privilege_type::text AS pt, count(*) AS n
               FROM information_schema.column_privileges
               WHERE table_schema = 'public' AND table_name = 'salesperson_profiles'
                 AND grantee IN ('anon', 'authenticated')
               GROUP BY 1, 2
             ) x)
         )

  UNION ALL
  -- Q22 status・is_verified の NULL 可否（CHECK 制約を NULL で迂回できないかの確認用。Q01 の再掲）
  SELECT 'Q22', 'status・is_verified・company_name の NULL 可否',
         coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.column_name), '[]'::jsonb)
  FROM (
    SELECT column_name::text AS column_name, is_nullable::text AS is_nullable, column_default::text AS column_default
    FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'salesperson_profiles'
      AND column_name IN ('status', 'is_verified', 'is_visible', 'company_name')
  ) t

) all_checks
ORDER BY check_id;

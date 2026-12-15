-- cross-cutting セキュリティ検証（2026-12-15 改訂: SELECT結果テーブル方式）
-- P1-9・P1-10・P1-12 の個別検証を補完する統合検証。
-- dev SQL Editor で実行。読み取り専用・データ変更なし。
-- 結果は check_id / result / detail の3列テーブルで表示。最終行に集計。
--
-- 既存検証結果:
--   P1-9  verification.sql: 14/14 PASS
--   P1-10 STEP5-2-3:        67/67 PASS
--   P1-12 verification.sql: 13/14 PASS（T-08 は別CHECK制約で拒否=正常動作）

WITH
-- V-01〜V-02 用: safe_salesperson_profiles VIEW 定義を1回だけ取得
view_def AS (
  SELECT pg_get_viewdef('public.safe_salesperson_profiles'::regclass, true) AS def
),

checks AS (

  -- V-01: safe_salesperson_profiles WHERE条件
  SELECT 'V-01' AS check_id,
    CASE WHEN def LIKE '%affiliation_status%'
          AND def LIKE '%is_visible%'
          AND def LIKE '%active%'
      THEN 'PASS' ELSE 'FAIL' END AS result,
    'safe_salesperson_profiles WHERE: affiliation_status・is_visible・status=active' AS detail
  FROM view_def

  UNION ALL

  -- V-02: profile_image_url が NULL::text
  SELECT 'V-02',
    CASE WHEN def LIKE '%NULL::text%' AND def LIKE '%profile_image_url%'
      THEN 'PASS' ELSE 'FAIL' END,
    'profile_image_url は NULL::text（実カラム値を公開しない）'
  FROM view_def

  UNION ALL

  -- V-03: safe_salesperson_profiles 列数 = 14
  SELECT 'V-03',
    CASE WHEN count(*) = 14 THEN 'PASS' ELSE 'FAIL' END,
    'safe_salesperson_profiles 列数 = ' || count(*)::text || '（期待: 14）'
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'safe_salesperson_profiles'

  UNION ALL

  -- V-04: snapshot 5列は authenticated に SELECT 未付与
  SELECT 'V-04',
    CASE WHEN count(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
    'snapshot 5列の authenticated SELECT GRANT 件数 = ' || count(*)::text || '（期待: 0）'
  FROM information_schema.column_privileges
  WHERE table_schema = 'public'
    AND table_name = 'anonymous_reviews'
    AND grantee = 'authenticated'
    AND privilege_type = 'SELECT'
    AND column_name IN (
      'snapshot_company_id', 'snapshot_company_name',
      'snapshot_brand_id', 'snapshot_brand_name',
      'snapshot_affiliation_status'
    )

  UNION ALL

  -- V-05: review_brand 2列は authenticated に SELECT 付与済み
  SELECT 'V-05',
    CASE WHEN count(*) = 2 THEN 'PASS' ELSE 'FAIL' END,
    'review_brand_name・review_brand_status の authenticated SELECT GRANT 件数 = ' || count(*)::text || '（期待: 2）'
  FROM information_schema.column_privileges
  WHERE table_schema = 'public'
    AND table_name = 'anonymous_reviews'
    AND grantee = 'authenticated'
    AND privilege_type = 'SELECT'
    AND column_name IN ('review_brand_name', 'review_brand_status')

  UNION ALL

  -- V-06: is_salesperson_viewable_by_buyer — authenticated EXECUTE あり、anon なし
  SELECT 'V-06',
    CASE WHEN has_function_privilege('authenticated',
            'public.is_salesperson_viewable_by_buyer(uuid)', 'EXECUTE') = true
          AND has_function_privilege('anon',
            'public.is_salesperson_viewable_by_buyer(uuid)', 'EXECUTE') = false
      THEN 'PASS' ELSE 'FAIL' END,
    'is_salesperson_viewable_by_buyer: authenticated='
      || has_function_privilege('authenticated', 'public.is_salesperson_viewable_by_buyer(uuid)', 'EXECUTE')::text
      || ', anon='
      || has_function_privilege('anon', 'public.is_salesperson_viewable_by_buyer(uuid)', 'EXECUTE')::text

  UNION ALL

  -- V-07: submit_email_verified_review — service_role EXECUTE あり、authenticated なし
  SELECT 'V-07',
    CASE WHEN has_function_privilege('service_role',
            'public.submit_email_verified_review(uuid,integer,text,text,text,uuid,uuid,text,text)', 'EXECUTE') = true
          AND has_function_privilege('authenticated',
            'public.submit_email_verified_review(uuid,integer,text,text,text,uuid,uuid,text,text)', 'EXECUTE') = false
      THEN 'PASS' ELSE 'FAIL' END,
    'submit_email_verified_review(9引数): service_role='
      || has_function_privilege('service_role', 'public.submit_email_verified_review(uuid,integer,text,text,text,uuid,uuid,text,text)', 'EXECUTE')::text
      || ', authenticated='
      || has_function_privilege('authenticated', 'public.submit_email_verified_review(uuid,integer,text,text,text,uuid,uuid,text,text)', 'EXECUTE')::text

  UNION ALL

  -- V-08: submit_authenticated_review — authenticated EXECUTE あり、anon なし
  SELECT 'V-08',
    CASE WHEN has_function_privilege('authenticated',
            'public.submit_authenticated_review(uuid,text,integer,text,boolean,text,text,text,inet,text,uuid,text,text)', 'EXECUTE') = true
          AND has_function_privilege('anon',
            'public.submit_authenticated_review(uuid,text,integer,text,boolean,text,text,text,inet,text,uuid,text,text)', 'EXECUTE') = false
      THEN 'PASS' ELSE 'FAIL' END,
    'submit_authenticated_review(13引数): authenticated='
      || has_function_privilege('authenticated', 'public.submit_authenticated_review(uuid,text,integer,text,boolean,text,text,text,inet,text,uuid,text,text)', 'EXECUTE')::text
      || ', anon='
      || has_function_privilege('anon', 'public.submit_authenticated_review(uuid,text,integer,text,boolean,text,text,text,inet,text,uuid,text,text)', 'EXECUTE')::text

  UNION ALL

  -- V-09: get_review_target_brand — authenticated EXECUTE あり、anon なし
  SELECT 'V-09',
    CASE WHEN has_function_privilege('authenticated',
            'public.get_review_target_brand(uuid)', 'EXECUTE') = true
          AND has_function_privilege('anon',
            'public.get_review_target_brand(uuid)', 'EXECUTE') = false
      THEN 'PASS' ELSE 'FAIL' END,
    'get_review_target_brand: authenticated='
      || has_function_privilege('authenticated', 'public.get_review_target_brand(uuid)', 'EXECUTE')::text
      || ', anon='
      || has_function_privilege('anon', 'public.get_review_target_brand(uuid)', 'EXECUTE')::text

  UNION ALL

  -- V-10: get_salesperson_name_for_reviewer — anon EXECUTE なし
  SELECT 'V-10',
    CASE WHEN has_function_privilege('anon',
            'public.get_salesperson_name_for_reviewer(uuid)', 'EXECUTE') = false
      THEN 'PASS' ELSE 'FAIL' END,
    'get_salesperson_name_for_reviewer: anon='
      || has_function_privilege('anon', 'public.get_salesperson_name_for_reviewer(uuid)', 'EXECUTE')::text
      || '（期待: false）'

  UNION ALL

  -- V-11: 旧 submit_email_verified_review(6引数) が存在しない
  SELECT 'V-11',
    CASE WHEN count(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
    '旧 submit_email_verified_review(6引数) 存在数 = ' || count(*)::text || '（期待: 0）'
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'submit_email_verified_review'
    AND array_length(p.proargtypes, 1) = 6

  UNION ALL

  -- V-12: 旧 submit_authenticated_review(10引数) が存在しない
  SELECT 'V-12',
    CASE WHEN count(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
    '旧 submit_authenticated_review(10引数) 存在数 = ' || count(*)::text || '（期待: 0）'
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'submit_authenticated_review'
    AND array_length(p.proargtypes, 1) = 10

  UNION ALL

  -- V-13: brands テーブル RLS 有効
  SELECT 'V-13',
    CASE WHEN relrowsecurity = true THEN 'PASS' ELSE 'FAIL' END,
    'brands テーブル RLS 有効 = ' || relrowsecurity::text
  FROM pg_class
  WHERE oid = 'public.brands'::regclass

  UNION ALL

  -- V-14: P1-10+P1-12 CHECK制約 7件
  SELECT 'V-14',
    CASE WHEN count(*) = 7 THEN 'PASS' ELSE 'FAIL' END,
    'P1-10(4件)+P1-12(3件) CHECK制約 件数 = ' || count(*)::text || '（期待: 7）'
  FROM information_schema.table_constraints
  WHERE table_schema = 'public'
    AND constraint_type = 'CHECK'
    AND (
      (table_name = 'salesperson_profiles' AND constraint_name IN (
        'salesperson_profiles_affiliation_status_check',
        'salesperson_profiles_unaffiliated_consistency_check',
        'salesperson_profiles_company_name_by_affiliation_check',
        'salesperson_profiles_application_fc_type_check'
      ))
      OR
      (table_name = 'anonymous_reviews' AND constraint_name IN (
        'anonymous_reviews_review_brand_status_check',
        'anonymous_reviews_review_brand_consistency_check',
        'anonymous_reviews_snapshot_affiliation_check'
      ))
    )
),

-- 集計行
summary AS (
  SELECT
    '---'    AS check_id,
    'TOTAL=' || count(*)::text
      || ' PASS=' || sum(CASE WHEN result = 'PASS' THEN 1 ELSE 0 END)::text
      || ' FAIL=' || sum(CASE WHEN result = 'FAIL' THEN 1 ELSE 0 END)::text
      AS result,
    '' AS detail
  FROM checks
)

SELECT * FROM checks
UNION ALL
SELECT * FROM summary;

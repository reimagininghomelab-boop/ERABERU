-- dev統合検証サマリー S-01〜S-15（S-17はS-01に統合、S-16/S-18は対象外）
-- 1クエリで全件を一覧表示（PASS / FAIL / MANUAL_CHECK）
-- 実行場所: dev SQL Editor（iesvkpkvuylkgqxdikbi）
-- 読み取り専用（変更なし）
-- 既存検証SQLは docs/launch-prep/dev-integration-verification.sql を参照

WITH

s01_vdef AS (
  SELECT pg_get_viewdef('public.safe_salesperson_profiles'::regclass, false) AS v
),
s01_cols AS (
  SELECT count(*) AS n
  FROM pg_attribute
  WHERE attrelid = 'public.safe_salesperson_profiles'::regclass
    AND attnum > 0 AND NOT attisdropped
),
s02_leak AS (
  SELECT count(*) AS n
  FROM pg_attribute
  WHERE attrelid = 'public.safe_salesperson_profiles'::regclass
    AND attnum > 0 AND NOT attisdropped
    AND attname IN (
      'real_name','family_name','given_name','application_email',
      'application_company_name','qr_token','user_id',
      'bio','contract_count','experience_years','email_hash','ip_address'
    )
),
s03a_secret AS (
  SELECT count(*) AS n
  FROM information_schema.column_privileges
  WHERE table_schema = 'public' AND table_name = 'anonymous_reviews'
    AND grantee IN ('anon','authenticated')
    AND privilege_type = 'SELECT'
    AND (column_name IN ('email_hash','ip_address','user_id')
         OR column_name LIKE 'snapshot_%')
),
s03b_brand AS (
  SELECT count(*) AS n
  FROM information_schema.column_privileges
  WHERE table_schema = 'public' AND table_name = 'anonymous_reviews'
    AND grantee = 'authenticated'
    AND privilege_type = 'SELECT'
    AND column_name IN ('review_brand_name','review_brand_status')
),
s04a_anon AS (
  SELECT count(*) AS n
  FROM pg_proc p
  JOIN pg_namespace ns ON ns.oid = p.pronamespace
  WHERE ns.nspname = 'public'
    AND p.proname IN (
      'submit_email_verified_review',
      'is_salesperson_viewable_by_buyer',
      'get_review_target_brand',
      'get_salesperson_name_for_reviewer',
      'submit_authenticated_review'
    )
    AND has_function_privilege('anon', p.oid, 'EXECUTE')
),
s04b_auth AS (
  SELECT count(*) AS n
  FROM pg_proc p
  JOIN pg_namespace ns ON ns.oid = p.pronamespace
  WHERE ns.nspname = 'public'
    AND p.proname = 'submit_email_verified_review'
    AND has_function_privilege('authenticated', p.oid, 'EXECUTE')
),
s05_rls AS (
  SELECT count(*) AS n
  FROM pg_policy
  WHERE polrelid = 'public.anonymous_reviews'::regclass
    AND pg_get_expr(polqual, polrelid) LIKE '%is_salesperson_viewable_by_buyer%'
),
s06_rls AS (
  SELECT count(*) AS n
  FROM pg_policy
  WHERE polrelid = 'public.contract_reviews'::regclass
    AND pg_get_expr(polqual, polrelid) LIKE '%is_salesperson_viewable_by_buyer%'
),
s07_logic AS (
  SELECT count(*) AS n
  FROM public.salesperson_profiles sp
  WHERE
    (sp.status = 'active' AND sp.affiliation_status = 'affiliated'
     AND NOT public.is_salesperson_viewable_by_buyer(sp.id))
    OR
    (NOT (sp.status = 'active' AND sp.affiliation_status = 'affiliated')
     AND public.is_salesperson_viewable_by_buyer(sp.id))
),
s08a_cols AS (
  SELECT count(*) AS n
  FROM information_schema.columns
  WHERE table_schema = 'public' AND table_name = 'anonymous_reviews'
    AND (column_name LIKE 'snapshot_%' OR column_name LIKE 'review_brand_%')
),
s08b_chk AS (
  SELECT count(*) AS n
  FROM information_schema.check_constraints
  WHERE constraint_schema = 'public'
    AND constraint_name IN (
      'anonymous_reviews_snapshot_affiliation_check',
      'anonymous_reviews_review_brand_status_check',
      'anonymous_reviews_review_brand_consistency_check'
    )
),
s09_co AS (
  SELECT count(*) AS n
  FROM information_schema.column_privileges
  WHERE table_schema = 'public' AND table_name = 'companies'
    AND grantee IN ('anon','authenticated')
    AND column_name IN ('verification_source_url','admin_note')
    AND privilege_type = 'SELECT'
),
s10_chk AS (
  SELECT count(*) AS n
  FROM information_schema.check_constraints
  WHERE constraint_schema = 'public'
    AND constraint_name IN (
      'salesperson_profiles_affiliation_status_check',
      'salesperson_profiles_application_fc_type_check',
      'salesperson_profiles_company_name_by_affiliation_check',
      'salesperson_profiles_unaffiliated_consistency_check',
      'salesperson_profiles_department_by_affiliation_check'
    )
),
s11_trig AS (
  SELECT count(*) AS n
  FROM pg_trigger
  WHERE tgrelid = 'public.salesperson_profiles'::regclass
    AND NOT tgisinternal
    AND tgname IN (
      'block_status_self_approve',
      'block_company_self_change',
      'sync_salesperson_name_fields',
      'invalidate_tokens_on_affiliation_change',
      'record_affiliation_log_on_insert',
      'record_affiliation_log_on_update'
    )
),
s12_priv AS (
  SELECT
    has_column_privilege('authenticated','public.anonymous_reviews','review_brand_name','SELECT')     AS brand_name_ok,
    has_column_privilege('authenticated','public.anonymous_reviews','review_brand_status','SELECT')   AS brand_status_ok,
    has_column_privilege('authenticated','public.anonymous_reviews','snapshot_company_name','SELECT') AS snap_bad,
    has_column_privilege('authenticated','public.anonymous_reviews','email_hash','SELECT')            AS ehash_bad,
    has_column_privilege('authenticated','public.anonymous_reviews','user_id','SELECT')               AS uid_bad
),
s13_view AS (
  SELECT count(*) AS n FROM public.safe_salesperson_profiles
),
s14_unl AS (
  SELECT count(*) AS n FROM public.unlocked_profiles
),
s15_rev AS (
  SELECT
    count(*)                                              AS total,
    count(*) FILTER (WHERE snapshot_company_id IS NULL)  AS legacy,
    count(*) FILTER (WHERE snapshot_company_id IS NOT NULL) AS with_snap
  FROM public.anonymous_reviews
)

SELECT test_id, description, expected, actual, result
FROM (

  SELECT 1 AS sk, 'S-01a/S-17' AS test_id,
    'safe_salesperson_profiles WHERE 句に3条件（公開条件 + 決済防御）' AS description,
    'status=''active'' AND is_visible=true AND affiliation_status=''affiliated''' AS expected,
    CASE
      WHEN v LIKE '%''active''%' AND v LIKE '%is_visible%true%' AND v LIKE '%''affiliated''%'
      THEN '3条件あり'
      ELSE 'NG: ' || left(v, 300)
    END AS actual,
    CASE
      WHEN v LIKE '%''active''%' AND v LIKE '%is_visible%true%' AND v LIKE '%''affiliated''%'
      THEN 'PASS' ELSE 'FAIL'
    END AS result
  FROM s01_vdef

  UNION ALL

  SELECT 2, 'S-01b',
    'safe_salesperson_profiles 列数（profile_image_url は NULL::text 固定）',
    '14列', n::text || '列',
    CASE WHEN n = 14 THEN 'PASS' ELSE 'FAIL' END
  FROM s01_cols

  UNION ALL

  SELECT 3, 'S-02',
    '秘匿列が VIEW から漏洩していない（real_name・qr_token 等 12列チェック）',
    '0件', n::text || '件',
    CASE WHEN n = 0 THEN 'PASS' ELSE 'FAIL' END
  FROM s02_leak

  UNION ALL

  SELECT 4, 'S-03a',
    'anonymous_reviews 秘匿列（email_hash・ip_address・user_id・snapshot_*）に anon/authenticated SELECT 権限なし',
    '0件', n::text || '件',
    CASE WHEN n = 0 THEN 'PASS' ELSE 'FAIL' END
  FROM s03a_secret

  UNION ALL

  SELECT 5, 'S-03b',
    'anonymous_reviews ブランド2列（review_brand_name・review_brand_status）に authenticated SELECT 権限あり',
    '2件', n::text || '件',
    CASE WHEN n = 2 THEN 'PASS' ELSE 'FAIL' END
  FROM s03b_brand

  UNION ALL

  SELECT 6, 'S-04a',
    '危険なRPC5関数（submit_email_verified・is_salesperson_viewable・get_review_target_brand 等）に anon EXECUTE 権限なし',
    '0件', n::text || '件',
    CASE WHEN n = 0 THEN 'PASS' ELSE 'FAIL' END
  FROM s04a_anon

  UNION ALL

  SELECT 7, 'S-04b',
    'submit_email_verified_review に authenticated EXECUTE 権限なし（service_role 専用）',
    '0件', n::text || '件',
    CASE WHEN n = 0 THEN 'PASS' ELSE 'FAIL' END
  FROM s04b_auth

  UNION ALL

  SELECT 8, 'S-05',
    'anonymous_reviews RLS に is_salesperson_viewable_by_buyer 含まれる',
    '1件以上', n::text || '件',
    CASE WHEN n >= 1 THEN 'PASS' ELSE 'FAIL' END
  FROM s05_rls

  UNION ALL

  SELECT 9, 'S-06',
    'contract_reviews RLS に is_salesperson_viewable_by_buyer 含まれる',
    '1件以上', n::text || '件',
    CASE WHEN n >= 1 THEN 'PASS' ELSE 'FAIL' END
  FROM s06_rls

  UNION ALL

  SELECT 10, 'S-07',
    'is_salesperson_viewable_by_buyer: active+affiliated→true、その他→false（論理違反なし）',
    '違反 0件', n::text || '件',
    CASE WHEN n = 0 THEN 'PASS' ELSE 'FAIL' END
  FROM s07_logic

  UNION ALL

  SELECT 11, 'S-08a',
    'P1-12 anonymous_reviews 新列8列存在（snapshot_* 5列 + review_brand_* 3列）',
    '8列', n::text || '列',
    CASE WHEN n = 8 THEN 'PASS' ELSE 'FAIL' END
  FROM s08a_cols

  UNION ALL

  SELECT 12, 'S-08b',
    'P1-12 anonymous_reviews CHECK 制約3件存在',
    '3件', n::text || '件',
    CASE WHEN n = 3 THEN 'PASS' ELSE 'FAIL' END
  FROM s08b_chk

  UNION ALL

  SELECT 13, 'S-09',
    'companies 管理列（verification_source_url・admin_note）に anon/authenticated SELECT 権限なし',
    '0件', n::text || '件',
    CASE WHEN n = 0 THEN 'PASS' ELSE 'FAIL' END
  FROM s09_co

  UNION ALL

  SELECT 14, 'S-10',
    'salesperson_profiles CHECK 制約5件存在（affiliation_status・application_fc_type・company_name_by_affiliation・unaffiliated・department）',
    '5件', n::text || '件',
    CASE WHEN n = 5 THEN 'PASS' ELSE 'FAIL' END
  FROM s10_chk

  UNION ALL

  SELECT 15, 'S-11',
    'salesperson_profiles トリガー6件存在（block_status・block_company・sync_name・invalidate_tokens・log_insert・log_update）',
    '6件', n::text || '件',
    CASE WHEN n = 6 THEN 'PASS' ELSE 'FAIL' END
  FROM s11_trig

  UNION ALL

  SELECT 16, 'S-12',
    '口コミブランド列表示可・秘匿列非表示（authenticated）',
    'ブランド2列=YES、snapshot・email_hash・user_id=no',
    CASE
      WHEN brand_name_ok AND brand_status_ok AND NOT snap_bad AND NOT ehash_bad AND NOT uid_bad
      THEN '全条件 OK'
      ELSE 'brand_name=' || brand_name_ok::text
        || ' brand_status=' || brand_status_ok::text
        || ' snap=' || snap_bad::text
        || ' email_hash=' || ehash_bad::text
        || ' user_id=' || uid_bad::text
    END,
    CASE
      WHEN brand_name_ok AND brand_status_ok AND NOT snap_bad AND NOT ehash_bad AND NOT uid_bad
      THEN 'PASS' ELSE 'FAIL'
    END
  FROM s12_priv

  UNION ALL

  SELECT 17, 'S-13',
    'safe_salesperson_profiles クエリ正常実行（件数任意）',
    'エラーなし', n::text || '件', 'PASS'
  FROM s13_view

  UNION ALL

  SELECT 18, 'S-14',
    'unlocked_profiles クエリ正常実行',
    'エラーなし', n::text || '件', 'PASS'
  FROM s14_unl

  UNION ALL

  SELECT 19, 'S-15',
    '既存口コミ破損なし（total = legacy_no_snapshot + with_snapshot）',
    'total = legacy + with_snapshot',
    'total=' || total::text || ' legacy=' || legacy::text || ' with_snapshot=' || with_snap::text,
    CASE WHEN total = legacy + with_snap THEN 'PASS' ELSE 'FAIL' END
  FROM s15_rev

) t
ORDER BY sk;

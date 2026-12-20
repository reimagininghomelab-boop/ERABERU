-- ==========================================================
-- 本番反映前 追加確認クエリ（2026-12-18）
-- 本番 Supabase SQL Editor で全体を選択して 1 回で実行する
-- 氏名・メールアドレス・トークン・ハッシュは出力しない
-- ==========================================================

SELECT * FROM (

-- ============================================================
-- ADD-01: PC-04 再確認（本番実名での domains 空化4社の営業数）
-- ============================================================
-- 期待値: 件数を確認して判断
-- アイフルホーム・クレバリーホームは短縮名で既存。住友不動産・セキスイハイムは法人名で登録。
SELECT 'ADD-01' AS check_id, 'PC-04再確認(実名)' AS title,
  jsonb_build_object(
    'total', count(*),
    'pending', count(*) FILTER (WHERE sp.status = 'pending'),
    'is_verified', count(*) FILTER (WHERE sp.is_verified),
    'company_email_unverified', count(*) FILTER (WHERE sp.company_email_verified_at IS NULL)
  ) AS result
FROM public.salesperson_profiles sp
JOIN public.companies c ON c.id = sp.company_id
WHERE c.name IN (
  'アイフルホーム',          -- migration #6 短縮名（本番一致）
  'クレバリーホーム',        -- migration #6 短縮名（本番一致）
  '住友不動産株式会社',      -- 本番法人名（migration #6: '住友不動産' → 不一致）
  '積水化学工業株式会社（セキスイハイム）'  -- 本番法人名（migration #6: 'セキスイハイム' → 不一致）
)

UNION ALL

-- ============================================================
-- ADD-02: 既存営業と会社マスタの関連付け状況
-- ============================================================
-- 期待値: 既存1名の会社名を確認
-- 注意: company_key 列は migration #1 適用後に存在するため、ここでは参照しない
SELECT 'ADD-02', '既存営業と会社マスタの関連付け',
  (SELECT jsonb_build_object(
    'total', count(*),
    'with_company', count(*) FILTER (WHERE sp.company_id IS NOT NULL),
    'company_name', (
      SELECT jsonb_agg(c2.name)
      FROM (
        SELECT DISTINCT c.name
        FROM public.salesperson_profiles sp2
        JOIN public.companies c ON c.id = sp2.company_id
      ) c2
    )
  ) FROM public.salesperson_profiles sp)

UNION ALL

-- ============================================================
-- ADD-03: submit_authenticated_review の全シグネチャと実行権限
-- ============================================================
-- 期待値: 10引数版のみ存在・authenticated に EXECUTE あり
-- PC-07 で「旧RPCが複数残存」とあるため、全overloadを確認
SELECT 'ADD-03', 'submit_authenticated_review シグネチャ・権限',
  (SELECT jsonb_agg(jsonb_build_object(
    'signature', p.oid::regprocedure::text,
    'security_definer', p.prosecdef,
    'auth_execute', has_function_privilege('authenticated', p.oid, 'EXECUTE'),
    'anon_execute', has_function_privilege('anon', p.oid, 'EXECUTE'),
    'srole_execute', has_function_privilege('service_role', p.oid, 'EXECUTE')
  ) ORDER BY p.oid::regprocedure::text)
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.proname = 'submit_authenticated_review')

UNION ALL

-- ============================================================
-- ADD-04: submit_email_verified_review の全シグネチャと実行権限
-- ============================================================
-- 期待値: 6引数版のみ存在・service_role のみ EXECUTE
-- migration #15 は DROP(6args) + CREATE(9args) を行う
SELECT 'ADD-04', 'submit_email_verified_review シグネチャ・権限',
  (SELECT jsonb_agg(jsonb_build_object(
    'signature', p.oid::regprocedure::text,
    'security_definer', p.prosecdef,
    'auth_execute', has_function_privilege('authenticated', p.oid, 'EXECUTE'),
    'anon_execute', has_function_privilege('anon', p.oid, 'EXECUTE'),
    'srole_execute', has_function_privilege('service_role', p.oid, 'EXECUTE')
  ) ORDER BY p.oid::regprocedure::text)
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.proname = 'submit_email_verified_review')

UNION ALL

-- ============================================================
-- ADD-05: get_salesperson_by_qr_token の全シグネチャと実行権限
-- ============================================================
SELECT 'ADD-05', 'get_salesperson_by_qr_token シグネチャ・権限',
  (SELECT jsonb_agg(jsonb_build_object(
    'signature', p.oid::regprocedure::text,
    'security_definer', p.prosecdef,
    'auth_execute', has_function_privilege('authenticated', p.oid, 'EXECUTE'),
    'anon_execute', has_function_privilege('anon', p.oid, 'EXECUTE'),
    'srole_execute', has_function_privilege('service_role', p.oid, 'EXECUTE')
  ) ORDER BY p.oid::regprocedure::text)
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.proname = 'get_salesperson_by_qr_token')

UNION ALL

-- ============================================================
-- ADD-06: migration #15/#16 対象 RPC の全シグネチャ一覧
-- ============================================================
-- （上記ADD-03〜05の補完: 全対象関数を一覧で確認）
SELECT 'ADD-06', '全対象RPC シグネチャ一覧',
  (SELECT jsonb_agg(p.oid::regprocedure::text ORDER BY p.proname, p.oid::regprocedure::text)
   FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public'
     AND p.proname IN (
       'submit_authenticated_review',
       'submit_email_verified_review',
       'get_salesperson_by_qr_token',
       'get_salesperson_name_for_reviewer',
       'get_unlocked_salesperson_profile',
       'get_my_unlocked_salesperson_profiles',
       'confirm_company_email',
       'prevent_salesperson_company_change'
     ))

UNION ALL

-- ============================================================
-- ADD-07: 規約同意バージョン別件数（review_consents）
-- ============================================================
-- 期待値: terms_2026-06-11 の既存件数を確認
-- 本番反映後は terms_1.0 の新規記録が追加される（既存は変更しない）
SELECT 'ADD-07', '規約同意バージョン別件数',
  (SELECT jsonb_object_agg(
    COALESCE(terms_version, 'NULL'), cnt
  )
  FROM (
    SELECT terms_version, count(*) AS cnt
    FROM public.review_consents
    GROUP BY terms_version
  ) v)

UNION ALL

-- ============================================================
-- ADD-08: 口コミ・同意記録の欠落確認
-- ============================================================
-- 期待値: missing_consents = 0（全レコードが一致）
-- anonymous_reviews のうち source = 'authenticated_user' のものは review_consents が必須
SELECT 'ADD-08', '口コミ・同意記録の欠落確認',
  (SELECT jsonb_build_object(
    'anonymous_reviews_total', count(*),
    'authenticated_source', count(*) FILTER (WHERE ar.source = 'authenticated_user'),
    'missing_consents', count(*) FILTER (
      WHERE ar.source = 'authenticated_user'
        AND NOT EXISTS (
          SELECT 1 FROM public.review_consents rc WHERE rc.review_id = ar.id
        )
    ),
    'qr_source', count(*) FILTER (WHERE ar.source = 'qr_email_verified'),
    'qr_missing_consents', count(*) FILTER (
      WHERE ar.source = 'qr_email_verified'
        AND NOT EXISTS (
          SELECT 1 FROM public.review_consents rc WHERE rc.review_id = ar.id
        )
    )
  ) FROM public.anonymous_reviews ar)

) checks
ORDER BY check_id;

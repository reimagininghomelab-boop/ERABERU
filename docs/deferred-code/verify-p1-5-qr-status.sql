-- P1-5 migration適用後 確認SQL（読み取り専用）
-- 本番Supabase SQL Editorで実行する
-- 適用対象: 本番Supabase（jydawtmlshofviszztbu）
--
-- 期待値:
--   get_salesperson_by_qr_token (1引数)       → status_check: OK: pending / active / admin_hidden
--   submit_email_verified_review (6引数版)    → status_check: OK: pending / active / admin_hidden
--   submit_email_verified_review (4・5引数版) → status_check: OK: 変更対象外（activeのみ）
--   get_salesperson_by_qr_token               → anon/authenticated/public: true、service_role: true
--   submit_email_verified_review 全3版        → anon/authenticated/public: false、service_role: true
--   safe_salesperson_profiles                 → status = 'active' AND is_visible = true のまま

-- ========== セクション1: status条件・定義・ACL・実行権限（1テーブルにまとめ） ==========
SELECT
  p.oid::regprocedure                                                    AS signature,
  -- 変更対象2関数（get_salesperson_by_qr_token / submit_email_verified_review 6引数版）と
  -- 変更対象外2関数（submit_email_verified_review 4・5引数版）を明確に区別して判定
  CASE
    WHEN pg_get_functiondef(p.oid) LIKE '%status IN (''pending'', ''active'', ''admin_hidden'')%'
      THEN 'OK: pending / active / admin_hidden'
    WHEN p.proname = 'submit_email_verified_review'
      AND p.pronargs IN (4, 5)
      AND pg_get_functiondef(p.oid) LIKE '%status = ''active''%'
      THEN 'OK: 変更対象外（activeのみ）'
    WHEN pg_get_functiondef(p.oid) LIKE '%status = ''active''%'
      THEN 'NG: まだ active のみ'
    ELSE '要確認'
  END                                                                    AS status_check,
  pg_get_userbyid(p.proowner)                                            AS owner,
  p.prosecdef                                                            AS security_definer,
  p.proconfig                                                            AS proconfig,
  p.proacl                                                               AS acl,
  has_function_privilege('anon',          p.oid, 'EXECUTE')             AS anon_execute,
  has_function_privilege('authenticated', p.oid, 'EXECUTE')             AS authenticated_execute,
  has_function_privilege('service_role',  p.oid, 'EXECUTE')             AS service_role_execute,
  -- PUBLIC権限: grantee = 0（PUBLIC擬似ロール）かつ EXECUTE を持つエントリが存在するか
  EXISTS (
    SELECT 1
    FROM aclexplode(
      COALESCE(
        p.proacl,
        acldefault('f', p.proowner)
      )
    ) AS a
    WHERE a.grantee = 0
      AND a.privilege_type = 'EXECUTE'
  )                                                                      AS public_execute,
  pg_get_functiondef(p.oid)                                             AS definition
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.proname IN ('get_salesperson_by_qr_token', 'submit_email_verified_review')
ORDER BY p.proname, p.pronargs;

-- ========== セクション2: safe_salesperson_profiles VIEW定義（変更なし確認） ==========
SELECT
  viewname,
  CASE
    WHEN definition LIKE '%status = ''active''%' AND definition LIKE '%is_visible = true%'
      THEN 'OK: status=active AND is_visible=true'
    ELSE 'NG: 要確認'
  END AS where_check,
  definition
FROM pg_views
WHERE schemaname = 'public'
  AND viewname = 'safe_salesperson_profiles';

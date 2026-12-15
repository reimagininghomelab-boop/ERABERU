-- 公開準備フェーズ1: dev統合検証SQL
-- 目的: P1-10・P1-9・P1-12の完了済み検証を繰り返さず、
--       公開前統合検証に移管した事項を中心に確認する。
-- 実行場所: dev SQL Editor（読み取り専用。変更なし）
-- 日付: 2026-12-15

-- ============================================================
-- S-01: safe_salesperson_profiles の公開条件と列構成
-- ============================================================
-- 期待: WHERE に status='active' AND is_visible=true AND affiliation_status='affiliated'
-- 期待: 14列。profile_image_url は NULL::text。秘匿列なし。
SELECT pg_get_viewdef('public.safe_salesperson_profiles'::regclass, true);

SELECT a.attnum, a.attname, format_type(a.atttypid, a.atttypmod) AS type
FROM pg_attribute a
WHERE a.attrelid = 'public.safe_salesperson_profiles'::regclass
  AND a.attnum > 0 AND NOT a.attisdropped
ORDER BY a.attnum;

-- ============================================================
-- S-02: 秘匿列がVIEWから漏洩していないことの確認
-- ============================================================
-- 期待: 0件（real_name, family_name, given_name 等がVIEW定義に含まれない）
SELECT a.attname
FROM pg_attribute a
WHERE a.attrelid = 'public.safe_salesperson_profiles'::regclass
  AND a.attnum > 0 AND NOT a.attisdropped
  AND a.attname IN (
    'real_name', 'family_name', 'given_name', 'application_email',
    'application_company_name', 'qr_token', 'user_id',
    'bio', 'contract_count', 'experience_years',
    'email_hash', 'ip_address'
  );

-- ============================================================
-- S-03: anonymous_reviews のカラム権限（秘匿列の漏洩防止）
-- ============================================================
-- 期待: email_hash, ip_address, user_id に authenticated/anon の SELECT がない
-- 期待: review_brand_name, review_brand_status に authenticated の SELECT がある
-- 期待: snapshot_* 列に authenticated/anon の SELECT がない
SELECT column_name, grantee, privilege_type
FROM information_schema.column_privileges
WHERE table_schema = 'public' AND table_name = 'anonymous_reviews'
  AND grantee IN ('anon', 'authenticated')
  AND privilege_type = 'SELECT'
ORDER BY column_name, grantee;

-- ============================================================
-- S-04: RPC EXECUTE 権限の最小化
-- ============================================================
-- 期待: submit_email_verified_review → service_role のみ
-- 期待: submit_authenticated_review → authenticated のみ
-- 期待: get_salesperson_name_for_reviewer → authenticated, postgres, service_role のみ（anon なし）
-- 期待: is_salesperson_viewable_by_buyer → authenticated のみ
-- 期待: get_review_target_brand → authenticated のみ
SELECT
  p.proname,
  CASE WHEN has_function_privilege('anon', p.oid, 'EXECUTE') THEN 'YES' ELSE 'no' END AS anon,
  CASE WHEN has_function_privilege('authenticated', p.oid, 'EXECUTE') THEN 'YES' ELSE 'no' END AS authenticated,
  CASE WHEN has_function_privilege('service_role', p.oid, 'EXECUTE') THEN 'YES' ELSE 'no' END AS service_role
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.proname IN (
    'submit_email_verified_review',
    'submit_authenticated_review',
    'is_salesperson_viewable_by_buyer',
    'get_salesperson_name_for_reviewer',
    'get_review_target_brand',
    'get_unlocked_salesperson_profile',
    'get_my_unlocked_salesperson_profiles',
    'get_salesperson_by_qr_token',
    'check_authenticated_review_permission',
    'get_my_submitted_phases',
    'confirm_company_email',
    'issue_company_email_verification'
  )
ORDER BY p.proname;

-- ============================================================
-- S-05: anonymous_reviews RLS ポリシー一覧
-- ============================================================
-- 期待: "unlocked buyers can select visible anonymous_reviews" に
--       is_salesperson_viewable_by_buyer が含まれる
SELECT polname, polcmd, pg_get_expr(polqual, polrelid) AS using_expr
FROM pg_policy
WHERE polrelid = 'public.anonymous_reviews'::regclass
ORDER BY polname;

-- ============================================================
-- S-06: contract_reviews RLS ポリシー一覧
-- ============================================================
-- 期待: unlocked_profiles 参照の SELECT ポリシーに
--       is_salesperson_viewable_by_buyer が含まれる
SELECT polname, polcmd, pg_get_expr(polqual, polrelid) AS using_expr
FROM pg_policy
WHERE polrelid = 'public.contract_reviews'::regclass
ORDER BY polname;

-- ============================================================
-- S-07: P1-9 ヘルパー関数の動作確認
-- ============================================================
-- 期待: active + affiliated → true、それ以外 → false
-- （dev に存在する営業IDを使う。結果は手動で照合）
SELECT
  sp.id,
  sp.status,
  sp.affiliation_status,
  sp.is_visible,
  public.is_salesperson_viewable_by_buyer(sp.id) AS viewable
FROM public.salesperson_profiles sp
ORDER BY sp.status, sp.affiliation_status;

-- ============================================================
-- S-08: P1-12 anonymous_reviews の新列とCHECK制約
-- ============================================================
-- 期待: 8列が存在。3つのCHECK制約が存在。
SELECT column_name, data_type, is_nullable
FROM information_schema.columns
WHERE table_schema = 'public' AND table_name = 'anonymous_reviews'
  AND column_name LIKE 'snapshot_%' OR column_name LIKE 'review_brand_%'
ORDER BY ordinal_position;

SELECT constraint_name, check_clause
FROM information_schema.check_constraints
WHERE constraint_schema = 'public'
  AND constraint_name LIKE '%snapshot%' OR constraint_name LIKE '%review_brand%';

-- ============================================================
-- S-09: companies テーブルのカラム権限
-- ============================================================
-- 期待: verification_source_url, admin_note が anon/authenticated に付与されていない
SELECT column_name, grantee, privilege_type
FROM information_schema.column_privileges
WHERE table_schema = 'public' AND table_name = 'companies'
  AND grantee IN ('anon', 'authenticated')
ORDER BY column_name, grantee;

-- ============================================================
-- S-10: salesperson_profiles のCHECK制約一覧
-- ============================================================
-- 期待: affiliation_status_check, fc_type_check,
--       unaffiliated_consistency_check, affiliated_requires_company_check,
--       department_by_affiliation_check が存在
SELECT constraint_name, check_clause
FROM information_schema.check_constraints
WHERE constraint_schema = 'public'
  AND constraint_name LIKE 'salesperson_profiles_%'
ORDER BY constraint_name;

-- ============================================================
-- S-11: salesperson_profiles のトリガー一覧
-- ============================================================
-- 期待: prevent_salesperson_company_change, invalidate_tokens_on_affiliation_change,
--       block_status_self_approve, record_affiliation_change, sync_salesperson_name_fields 等
SELECT tgname, tgtype, pg_get_triggerdef(oid) AS definition
FROM pg_trigger
WHERE tgrelid = 'public.salesperson_profiles'::regclass
  AND NOT tgisinternal
ORDER BY tgname;

-- ============================================================
-- S-12: 口コミブランド表示と匿名性
-- ============================================================
-- 期待: review_brand_name と review_brand_status が表示可能。
--       snapshot_* はカラム権限なし。email_hash, user_id はカラム権限なし。
-- （S-03 で既に確認しているが、ブランド列と匿名性の両立を明示的に確認）
SELECT
  CASE WHEN has_column_privilege('authenticated', 'public.anonymous_reviews', 'review_brand_name', 'SELECT') THEN 'YES' ELSE 'no' END AS review_brand_name_readable,
  CASE WHEN has_column_privilege('authenticated', 'public.anonymous_reviews', 'review_brand_status', 'SELECT') THEN 'YES' ELSE 'no' END AS review_brand_status_readable,
  CASE WHEN has_column_privilege('authenticated', 'public.anonymous_reviews', 'snapshot_company_name', 'SELECT') THEN 'YES' ELSE 'no' END AS snapshot_company_name_readable,
  CASE WHEN has_column_privilege('authenticated', 'public.anonymous_reviews', 'email_hash', 'SELECT') THEN 'YES' ELSE 'no' END AS email_hash_readable,
  CASE WHEN has_column_privilege('authenticated', 'public.anonymous_reviews', 'user_id', 'SELECT') THEN 'YES' ELSE 'no' END AS user_id_readable;

-- ============================================================
-- S-13: 停止フラグの前提条件確認（safe_salesperson_profiles による非公開防止）
-- ============================================================
-- 期待: safe_salesperson_profiles に返る行は全て active + is_visible=true + affiliated
-- （UNLOCK_PAUSED=true 中は Edge Function が 503 を返すが、解除後に
--   safe_salesperson_profiles 経由のチェックが正しく機能することを事前に確認）
SELECT
  count(*) AS total,
  count(*) FILTER (WHERE company_name IS NOT NULL) AS has_company,
  count(*) FILTER (WHERE is_verified = true) AS verified
FROM public.safe_salesperson_profiles;

-- ============================================================
-- S-14: unlocked_profiles の既存データ確認
-- ============================================================
-- 目的: 本番反映後に購入済み施主の閲覧権限が維持されることの前提確認
SELECT count(*) AS total_unlocked FROM public.unlocked_profiles;

-- ============================================================
-- S-15: 既存口コミの保護確認
-- ============================================================
-- 期待: 既存口コミが P1-12 の新列追加後も破損していない
SELECT
  count(*) AS total,
  count(*) FILTER (WHERE snapshot_company_id IS NULL) AS legacy_no_snapshot,
  count(*) FILTER (WHERE snapshot_company_id IS NOT NULL) AS with_snapshot,
  count(*) FILTER (WHERE review_brand_status IS NOT NULL) AS with_brand_choice
FROM public.anonymous_reviews;

-- ============================================================
-- S-16: salesperson_affiliation_log の記録状態
-- ============================================================
-- 期待: baseline レコードが既存営業分存在する
SELECT change_type, count(*) AS n
FROM public.salesperson_affiliation_log
GROUP BY change_type
ORDER BY change_type;

-- ============================================================
-- S-17: Edge Function create-checkout-session の前提（VIEWによるアクセス制御）
-- ============================================================
-- Edge Function は safe_salesperson_profiles にクエリし、ヒットしなければ 403 を返す。
-- affiliation_status='affiliated' が WHERE 句にあることで、
-- 無所属・非公開営業への決済が DB レベルで防止される。
-- （S-01 のビュー定義確認と重複するが、決済導線の防御として明示）
-- 確認: S-01 の結果で WHERE に affiliation_status = 'affiliated' があること。

-- ============================================================
-- S-18: P1-6 公開前確認事項
-- ============================================================
-- otp-implementation.md の「未検証・省略」項目の dev 確認
-- 以下は SQL では確認できない項目。ブラウザ検証またはコードレビューで対応:
--   - 匿名口コミ: 既存認証済みメールでの Magic Link 認証・投稿 → P1-14 で記録済み
--   - 匿名口コミ: 既存未認証メールでの認証・投稿 → ブラウザ検証推奨
--   - 重複口コミの上書き処理（superseded）実動作 → ブラウザ検証推奨
--   - OTP 期限切れの本番実動作 → dev 代替検証済み
--   - 認可の本番否定系再検証 → 公開後

-- END

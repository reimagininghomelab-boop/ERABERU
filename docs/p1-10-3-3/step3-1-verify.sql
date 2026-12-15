-- P1-10-3-3 STEP3-1 検証SQL
-- 対象環境: ERABERU-dev（iesvkpkvuylkgqxdikbi）
-- 実行方法: dev SQL Editor で実行する。
--           セクション A〜E は個別に実行可能。
--           セクション F（機能テスト）は一括実行する（テスト後に自動クリーンアップ）。
--
-- ※ セクション A〜E は読み取り専用。セクション F はテスト用データを作成し、
--    テスト完了後にクリーンアップする。結果は F-4 の SELECT で確認する。

-- ============================================================
-- A. 関数定義の確認
-- ============================================================

-- A-1. confirm_company_email の関数定義に brand_id / application_brand_name / company_brands が含まれること
SELECT
  'confirm_company_email' AS function_name,
  prosrc LIKE '%v_brand_id%' AS has_brand_id_var,
  prosrc LIKE '%v_app_brand_name%' AS has_app_brand_name_var,
  prosrc LIKE '%v_can_auto_verify%' AS has_can_auto_verify_var,
  prosrc LIKE '%company_brands%' AS has_company_brands_check,
  prosrc NOT LIKE '%v_domain_match%' AS old_var_removed
FROM pg_proc
WHERE proname = 'confirm_company_email'
  AND pronamespace = 'public'::regnamespace;
-- 期待値: 全て true

-- A-2. prevent_salesperson_company_change の関数定義に brand_id / application_brand_name が含まれること
-- （is_verified は block_status_self_approve で保護済みのため、ここには含めない）
SELECT
  'prevent_salesperson_company_change' AS function_name,
  prosrc LIKE '%brand_id%' AS has_brand_id_check,
  prosrc LIKE '%application_brand_name%' AS has_app_brand_name_check
FROM pg_proc
WHERE proname = 'prevent_salesperson_company_change'
  AND pronamespace = 'public'::regnamespace;
-- 期待値: 全て true

-- A-3. invalidate_tokens_on_affiliation_change 関数が存在すること
SELECT
  'invalidate_tokens_on_affiliation_change' AS function_name,
  prosrc LIKE '%application_email%' AS has_email_check,
  prosrc LIKE '%company_id%' AS has_company_check,
  prosrc LIKE '%brand_id%' AS has_brand_check,
  prosrc LIKE '%company_email_verifications%' AS has_token_invalidation
FROM pg_proc
WHERE proname = 'invalidate_tokens_on_affiliation_change'
  AND pronamespace = 'public'::regnamespace;
-- 期待値: 1行、全て true

-- A-4. トリガーが salesperson_profiles に紐づいていること（BEFORE UPDATE + AFTER UPDATE）
SELECT
  tgname,
  CASE WHEN tgtype & 2 = 2 THEN 'BEFORE' ELSE 'AFTER' END AS timing,
  tgenabled
FROM pg_trigger
WHERE tgrelid = 'public.salesperson_profiles'::regclass
  AND tgname IN ('block_company_self_change', 'invalidate_tokens_on_affiliation_change')
ORDER BY tgname;
-- 期待値: 2行
--   block_company_self_change: BEFORE
--   invalidate_tokens_on_affiliation_change: AFTER

-- ============================================================
-- B. GRANT/REVOKE の維持確認
-- ============================================================

-- B-1. confirm_company_email の実行権限
SELECT
  grantee,
  privilege_type,
  is_grantable
FROM information_schema.routine_privileges
WHERE routine_schema = 'public'
  AND routine_name = 'confirm_company_email'
ORDER BY grantee;
-- 期待値: service_role のみ EXECUTE あり。anon / authenticated は不在

-- B-2. issue_company_email_verification の実行権限（変更なしの確認）
SELECT
  grantee,
  privilege_type,
  is_grantable
FROM information_schema.routine_privileges
WHERE routine_schema = 'public'
  AND routine_name = 'issue_company_email_verification'
ORDER BY grantee;
-- 期待値: service_role のみ EXECUTE あり（変更前と同一）

-- B-3. salesperson_profiles の INSERT 権限が剥奪済みであること（20261021064226 で剥奪）
SELECT
  p AS privilege,
  has_table_privilege('authenticated', 'public.salesperson_profiles', p) AS authenticated,
  has_table_privilege('anon', 'public.salesperson_profiles', p) AS anon
FROM unnest(ARRAY['SELECT','INSERT','UPDATE','DELETE']) p;
-- 期待値:
--   SELECT: authenticated=true, anon=true（安全列のカラム権限経由）
--   INSERT: authenticated=false, anon=false
--   UPDATE: authenticated=true, anon=false
--   DELETE: authenticated=false, anon=false

-- ============================================================
-- C. 戻り値互換性の確認（関数シグネチャ）
-- ============================================================

SELECT
  p.proname,
  pg_get_function_arguments(p.oid) AS arguments,
  pg_get_function_result(p.oid) AS return_type
FROM pg_proc p
WHERE p.proname IN ('confirm_company_email', 'issue_company_email_verification')
  AND p.pronamespace = 'public'::regnamespace
ORDER BY p.proname;
-- 期待値:
--   confirm_company_email(p_token_hash text) → text
--   issue_company_email_verification(p_salesperson_id uuid, p_token_hash text) → text

-- ============================================================
-- D. 既存営業への影響確認
-- ============================================================

-- D-1. 既存営業のブランド設定状態（全員 brand_id = NULL のはず）
SELECT
  id,
  brand_id,
  application_brand_name,
  is_verified,
  status,
  company_email_verified_at IS NOT NULL AS has_email_verified
FROM public.salesperson_profiles
ORDER BY created_at;
-- 期待値: 既存7件全て brand_id = NULL, application_brand_name = NULL
--         is_verified / status / company_email_verified_at は migration 適用前と同一

-- ============================================================
-- E. company_brands データ存在確認（テスト前提条件）
-- ============================================================

-- E-1. ドメインを持つ法人 × ブランドの関係数
SELECT count(*) AS domain_company_brand_count
FROM public.company_brands cb
JOIN public.companies c ON c.id = cb.company_id
WHERE array_length(c.domains, 1) > 0;
-- 期待値: 0 より大きい（テスト対象が存在する）

-- E-2. テストに使える法人・ブランドの組み合わせ（上位3件を表示）
SELECT
  c.name AS company_name,
  c.domains,
  b.name AS brand_name,
  cb.relationship_type,
  cb.company_id,
  cb.brand_id
FROM public.company_brands cb
JOIN public.companies c ON c.id = cb.company_id
JOIN public.brands b ON b.id = cb.brand_id
WHERE array_length(c.domains, 1) > 0
ORDER BY c.name, b.name
LIMIT 3;
-- 期待値: ドメインを持つ法人とブランドの組み合わせが表示される


-- ============================================================
-- F. 機能テスト（DOブロック内サブトランザクション）
-- ============================================================
-- 全テストデータを DO ブロック内のサブトランザクション（PL/pgSQL EXCEPTION 句の
-- implicit savepoint）に収める。テスト完了後に意図的な例外を発生させてロールバック。
-- ローカル変数 v_results はサブトランザクションのロールバック後も保持されるため、
-- EXCEPTION ハンドラで _test_results テーブルへ書き込んで SELECT で確認する。
--
-- ロールバック対象: auth.users・salesperson_profiles・company_email_verifications
-- ロールバック後も維持: _test_results（DO ブロック外で作成）・SELECT 結果
--
-- ※ Supabase SQL Editor は最後のステートメントの結果のみを表示する。
--   F-3（DROP TABLE）をコメントアウトのまま実行すれば F-2 の SELECT 結果が表示される。
--   _test_results はセッション終了時に自動削除される一時テーブルのため、省略は安全。

-- F-0. 結果テーブル作成（DO ブロック外に置くことでサブトランザクションのロールバック後も維持）
CREATE TEMP TABLE IF NOT EXISTS _test_results (
  seq serial,
  test_id text NOT NULL,
  result text NOT NULL,
  detail text
);
TRUNCATE _test_results;

-- F-1. 全テスト実行（統合 DO ブロック）
-- auth.users・テストデータ作成・全テスト・意図的ロールバックをひとつの DO ブロックに収める
DO $$
DECLARE
  v_test_company_id   uuid;
  v_test_brand_id     uuid;
  v_test_domain       text;
  v_test_company_name text;
  v_other_brand_id    uuid;
  v_result            text;
  v_update_count      int;
  v_token_count       int;
  v_results           jsonb := '[]'::jsonb;
BEGIN
  -- ===== テスト用ユーザーの作成（サブトランザクション内 → ロールバックで削除） =====
  INSERT INTO auth.users (
    id, instance_id, aud, role, email,
    encrypted_password, email_confirmed_at, created_at, updated_at
  ) VALUES
    ('aaaaaaaa-0001-4000-a000-000000000001', '00000000-0000-0000-0000-000000000000',
     'authenticated', 'authenticated', 'test-legacy@example.com',
     '$2a$10$dummyhash000000000000000000000000000000000000000000', now(), now(), now()),
    ('aaaaaaaa-0001-4000-a000-000000000002', '00000000-0000-0000-0000-000000000000',
     'authenticated', 'authenticated', 'test-newbrand@example.com',
     '$2a$10$dummyhash000000000000000000000000000000000000000000', now(), now(), now()),
    ('aaaaaaaa-0001-4000-a000-000000000003', '00000000-0000-0000-0000-000000000000',
     'authenticated', 'authenticated', 'test-unreg@example.com',
     '$2a$10$dummyhash000000000000000000000000000000000000000000', now(), now(), now()),
    ('aaaaaaaa-0001-4000-a000-000000000004', '00000000-0000-0000-0000-000000000000',
     'authenticated', 'authenticated', 'test-nomatch@example.com',
     '$2a$10$dummyhash000000000000000000000000000000000000000000', now(), now(), now()),
    ('aaaaaaaa-0001-4000-a000-000000000005', '00000000-0000-0000-0000-000000000000',
     'authenticated', 'authenticated', 'test-nocb@example.com',
     '$2a$10$dummyhash000000000000000000000000000000000000000000', now(), now(), now()),
    ('aaaaaaaa-0001-4000-a000-000000000006', '00000000-0000-0000-0000-000000000000',
     'authenticated', 'authenticated', 'test-nocompany@example.com',
     '$2a$10$dummyhash000000000000000000000000000000000000000000', now(), now(), now());

  -- ===== テスト前提データの取得（全テスト共有） =====
  SELECT cb.company_id, cb.brand_id, (c.domains)[1], c.name
    INTO v_test_company_id, v_test_brand_id, v_test_domain, v_test_company_name
    FROM public.company_brands cb
    JOIN public.companies c ON c.id = cb.company_id
   WHERE array_length(c.domains, 1) > 0
   LIMIT 1;

  IF v_test_company_id IS NULL THEN
    RAISE EXCEPTION 'テスト前提条件不足: ドメイン付き法人 + ブランドの関係が見つかりません';
  END IF;

  SELECT b.id INTO v_other_brand_id
    FROM public.brands b
   WHERE NOT EXISTS (
     SELECT 1 FROM public.company_brands cb
      WHERE cb.company_id = v_test_company_id AND cb.brand_id = b.id
   )
   LIMIT 1;

  RAISE NOTICE 'テスト用法人: %（%）, ブランド: %, ドメイン: %, 無関係ブランド: %',
    v_test_company_id, v_test_company_name, v_test_brand_id, v_test_domain, v_other_brand_id;

  -- ===== テスト用営業プロフィールの作成 =====

  -- SP1: レガシー（brand_id=NULL, application_brand_name=NULL）+ ドメイン一致法人
  INSERT INTO public.salesperson_profiles (
    id, user_id, status, is_verified, is_visible,
    company_id, company_name, application_email, brand_id, application_brand_name,
    family_name, given_name, real_name
  ) VALUES (
    'bbbbbbbb-0001-4000-b000-000000000001',
    'aaaaaaaa-0001-4000-a000-000000000001',
    'pending', false, false,
    v_test_company_id, v_test_company_name, 'test@' || v_test_domain, NULL, NULL,
    'テスト', '営業1', 'テスト 営業1'
  );

  -- SP2: 登録済みブランド + ドメイン一致 + company_brands あり
  INSERT INTO public.salesperson_profiles (
    id, user_id, status, is_verified, is_visible,
    company_id, company_name, application_email, brand_id, application_brand_name,
    family_name, given_name, real_name
  ) VALUES (
    'bbbbbbbb-0001-4000-b000-000000000002',
    'aaaaaaaa-0001-4000-a000-000000000002',
    'pending', false, false,
    v_test_company_id, v_test_company_name, 'test@' || v_test_domain, v_test_brand_id, NULL,
    'テスト', '営業2', 'テスト 営業2'
  );

  -- SP3: 未登録ブランド（application_brand_name 設定あり）+ ドメイン一致
  INSERT INTO public.salesperson_profiles (
    id, user_id, status, is_verified, is_visible,
    company_id, company_name, application_email, brand_id, application_brand_name,
    family_name, given_name, real_name
  ) VALUES (
    'bbbbbbbb-0001-4000-b000-000000000003',
    'aaaaaaaa-0001-4000-a000-000000000003',
    'pending', false, false,
    v_test_company_id, v_test_company_name, 'test@' || v_test_domain, NULL, '未登録テストブランド',
    'テスト', '営業3', 'テスト 営業3'
  );

  -- SP4: 登録済みブランド + ドメイン不一致
  INSERT INTO public.salesperson_profiles (
    id, user_id, status, is_verified, is_visible,
    company_id, company_name, application_email, brand_id, application_brand_name,
    family_name, given_name, real_name
  ) VALUES (
    'bbbbbbbb-0001-4000-b000-000000000004',
    'aaaaaaaa-0001-4000-a000-000000000004',
    'pending', false, false,
    v_test_company_id, v_test_company_name, 'test@nomatch-domain.example.com', v_test_brand_id, NULL,
    'テスト', '営業4', 'テスト 営業4'
  );

  -- SP5: 登録済みブランド + ドメイン一致 + company_brands 関係なし（条件付き）
  IF v_other_brand_id IS NOT NULL THEN
    INSERT INTO public.salesperson_profiles (
      id, user_id, status, is_verified, is_visible,
      company_id, company_name, application_email, brand_id, application_brand_name,
      family_name, given_name, real_name
    ) VALUES (
      'bbbbbbbb-0001-4000-b000-000000000005',
      'aaaaaaaa-0001-4000-a000-000000000005',
      'pending', false, false,
      v_test_company_id, v_test_company_name, 'test@' || v_test_domain, v_other_brand_id, NULL,
      'テスト', '営業5', 'テスト 営業5'
    );
  END IF;

  -- SP6: 未登録法人（company_id=NULL）
  INSERT INTO public.salesperson_profiles (
    id, user_id, status, is_verified, is_visible,
    company_id, company_name, application_email, brand_id, application_brand_name,
    family_name, given_name, real_name
  ) VALUES (
    'bbbbbbbb-0001-4000-b000-000000000006',
    'aaaaaaaa-0001-4000-a000-000000000006',
    'pending', false, false,
    NULL, '未登録テスト会社', 'test@unknown-domain.example.com', NULL, NULL,
    'テスト', '営業6', 'テスト 営業6'
  );

  -- ===== テスト用トークンの作成 =====

  INSERT INTO public.company_email_verifications (id, salesperson_id, email, token_hash, expires_at) VALUES
    ('cccccccc-0001-4000-c000-000000000001', 'bbbbbbbb-0001-4000-b000-000000000001',
     'test@' || v_test_domain, '1111111111111111111111111111111111111111111111111111111111111111', now() + interval '1 hour'),
    ('cccccccc-0001-4000-c000-000000000002', 'bbbbbbbb-0001-4000-b000-000000000002',
     'test@' || v_test_domain, '2222222222222222222222222222222222222222222222222222222222222222', now() + interval '1 hour'),
    ('cccccccc-0001-4000-c000-000000000003', 'bbbbbbbb-0001-4000-b000-000000000003',
     'test@' || v_test_domain, '3333333333333333333333333333333333333333333333333333333333333333', now() + interval '1 hour'),
    ('cccccccc-0001-4000-c000-000000000004', 'bbbbbbbb-0001-4000-b000-000000000004',
     'test@nomatch-domain.example.com', '4444444444444444444444444444444444444444444444444444444444444444', now() + interval '1 hour');

  IF v_other_brand_id IS NOT NULL THEN
    INSERT INTO public.company_email_verifications (id, salesperson_id, email, token_hash, expires_at) VALUES
      ('cccccccc-0001-4000-c000-000000000005', 'bbbbbbbb-0001-4000-b000-000000000005',
       'test@' || v_test_domain, '5555555555555555555555555555555555555555555555555555555555555555', now() + interval '1 hour');
  END IF;

  INSERT INTO public.company_email_verifications (id, salesperson_id, email, token_hash, expires_at) VALUES
    ('cccccccc-0001-4000-c000-000000000008', 'bbbbbbbb-0001-4000-b000-000000000006',
     'test@unknown-domain.example.com', '8888888888888888888888888888888888888888888888888888888888888888', now() + interval '1 hour');

  -- =============================================================
  -- confirm_company_email テスト
  -- =============================================================

  -- F1-1: レガシー（brand_id=NULL）+ ドメイン一致 → published
  SELECT public.confirm_company_email('1111111111111111111111111111111111111111111111111111111111111111') INTO v_result;
  PERFORM 1 FROM public.salesperson_profiles
   WHERE id = 'bbbbbbbb-0001-4000-b000-000000000001'
     AND is_verified = true AND status = 'active';
  IF v_result = 'published' AND FOUND THEN
    v_results := v_results || jsonb_build_object('id', 'F1-1', 'result', 'PASS', 'detail', 'レガシー + ドメイン一致 → ' || v_result);
  ELSE
    v_results := v_results || jsonb_build_object('id', 'F1-1', 'result', 'FAIL', 'detail', '期待 published, 実際 ' || coalesce(v_result, 'NULL') || ', FOUND=' || FOUND::text);
  END IF;

  -- F1-2: 登録済みブランド + ドメイン一致 + company_brands あり → published
  SELECT public.confirm_company_email('2222222222222222222222222222222222222222222222222222222222222222') INTO v_result;
  PERFORM 1 FROM public.salesperson_profiles
   WHERE id = 'bbbbbbbb-0001-4000-b000-000000000002'
     AND is_verified = true AND status = 'active';
  IF v_result = 'published' AND FOUND THEN
    v_results := v_results || jsonb_build_object('id', 'F1-2', 'result', 'PASS', 'detail', '登録済みブランド + ドメイン一致 → ' || v_result);
  ELSE
    v_results := v_results || jsonb_build_object('id', 'F1-2', 'result', 'FAIL', 'detail', '期待 published, 実際 ' || coalesce(v_result, 'NULL') || ', FOUND=' || FOUND::text);
  END IF;

  -- F1-3: 未登録ブランド + ドメイン一致 → verified_pending
  SELECT public.confirm_company_email('3333333333333333333333333333333333333333333333333333333333333333') INTO v_result;
  PERFORM 1 FROM public.salesperson_profiles
   WHERE id = 'bbbbbbbb-0001-4000-b000-000000000003'
     AND is_verified = false AND status = 'pending'
     AND company_email_verified_at IS NOT NULL;
  IF v_result = 'verified_pending' AND FOUND THEN
    v_results := v_results || jsonb_build_object('id', 'F1-3', 'result', 'PASS', 'detail', '未登録ブランド + ドメイン一致 → ' || v_result);
  ELSE
    v_results := v_results || jsonb_build_object('id', 'F1-3', 'result', 'FAIL', 'detail', '期待 verified_pending, 実際 ' || coalesce(v_result, 'NULL') || ', FOUND=' || FOUND::text);
  END IF;

  -- F1-4: 登録済みブランド + ドメイン不一致 → verified_pending
  SELECT public.confirm_company_email('4444444444444444444444444444444444444444444444444444444444444444') INTO v_result;
  PERFORM 1 FROM public.salesperson_profiles
   WHERE id = 'bbbbbbbb-0001-4000-b000-000000000004'
     AND is_verified = false AND status = 'pending';
  IF v_result = 'verified_pending' AND FOUND THEN
    v_results := v_results || jsonb_build_object('id', 'F1-4', 'result', 'PASS', 'detail', 'ドメイン不一致 → ' || v_result);
  ELSE
    v_results := v_results || jsonb_build_object('id', 'F1-4', 'result', 'FAIL', 'detail', '期待 verified_pending, 実際 ' || coalesce(v_result, 'NULL') || ', FOUND=' || FOUND::text);
  END IF;

  -- F1-5: 登録済みブランド + ドメイン一致 + company_brands 関係なし → verified_pending
  IF v_other_brand_id IS NOT NULL THEN
    SELECT public.confirm_company_email('5555555555555555555555555555555555555555555555555555555555555555') INTO v_result;
    PERFORM 1 FROM public.salesperson_profiles
     WHERE id = 'bbbbbbbb-0001-4000-b000-000000000005'
       AND is_verified = false AND status = 'pending';
    IF v_result = 'verified_pending' AND FOUND THEN
      v_results := v_results || jsonb_build_object('id', 'F1-5', 'result', 'PASS', 'detail', 'company_brands 関係なし → ' || v_result);
    ELSE
      v_results := v_results || jsonb_build_object('id', 'F1-5', 'result', 'FAIL', 'detail', '期待 verified_pending, 実際 ' || coalesce(v_result, 'NULL') || ', FOUND=' || FOUND::text);
    END IF;
  ELSE
    v_results := v_results || jsonb_build_object('id', 'F1-5', 'result', 'SKIP', 'detail', '無関係ブランドが見つからず');
  END IF;

  -- F1-6: 未登録法人（company_id=NULL）→ verified_pending
  SELECT public.confirm_company_email('8888888888888888888888888888888888888888888888888888888888888888') INTO v_result;
  PERFORM 1 FROM public.salesperson_profiles
   WHERE id = 'bbbbbbbb-0001-4000-b000-000000000006'
     AND is_verified = false AND status = 'pending'
     AND company_email_verified_at IS NOT NULL;
  IF v_result = 'verified_pending' AND FOUND THEN
    v_results := v_results || jsonb_build_object('id', 'F1-6', 'result', 'PASS', 'detail', '未登録法人 → ' || v_result);
  ELSE
    v_results := v_results || jsonb_build_object('id', 'F1-6', 'result', 'FAIL', 'detail', '期待 verified_pending, 実際 ' || coalesce(v_result, 'NULL') || ', FOUND=' || FOUND::text);
  END IF;

  -- F1-7: 使用済みトークンの再利用 → invalid
  SELECT public.confirm_company_email('1111111111111111111111111111111111111111111111111111111111111111') INTO v_result;
  IF v_result = 'invalid' THEN
    v_results := v_results || jsonb_build_object('id', 'F1-7', 'result', 'PASS', 'detail', '使用済みトークン再利用 → ' || v_result);
  ELSE
    v_results := v_results || jsonb_build_object('id', 'F1-7', 'result', 'FAIL', 'detail', '期待 invalid, 実際 ' || coalesce(v_result, 'NULL'));
  END IF;

  -- =============================================================
  -- BEFORE UPDATE トリガーテスト（authenticated ロール）
  -- =============================================================
  -- JWT claims を設定して auth.uid() がテストユーザー1 の UUID を返すようにする。
  -- RLS（user_id = auth.uid()）が対象行を可視化し、BEFORE UPDATE トリガーが発火する。

  PERFORM set_config(
    'request.jwt.claims',
    '{"sub": "aaaaaaaa-0001-4000-a000-000000000001", "role": "authenticated"}',
    true
  );
  SET LOCAL ROLE authenticated;

  -- F2-1: brand_id 変更 → ブロック（block_company_self_change）
  BEGIN
    UPDATE public.salesperson_profiles
       SET brand_id = v_test_brand_id
     WHERE id = 'bbbbbbbb-0001-4000-b000-000000000001';
    GET DIAGNOSTICS v_update_count = ROW_COUNT;
    IF v_update_count = 0 THEN
      v_results := v_results || jsonb_build_object('id', 'F2-1', 'result', 'FAIL', 'detail', 'UPDATE 0件（RLS/JWT claims の問題）');
    ELSE
      v_results := v_results || jsonb_build_object('id', 'F2-1', 'result', 'FAIL', 'detail', 'brand_id 変更がブロックされなかった（' || v_update_count || '件更新）');
    END IF;
  EXCEPTION
    WHEN insufficient_privilege THEN
      v_results := v_results || jsonb_build_object('id', 'F2-1', 'result', 'PASS', 'detail', 'brand_id 変更がブロックされた（42501）');
  END;

  -- F2-2: application_brand_name 変更 → ブロック（block_company_self_change）
  BEGIN
    UPDATE public.salesperson_profiles
       SET application_brand_name = '不正な変更'
     WHERE id = 'bbbbbbbb-0001-4000-b000-000000000001';
    GET DIAGNOSTICS v_update_count = ROW_COUNT;
    IF v_update_count = 0 THEN
      v_results := v_results || jsonb_build_object('id', 'F2-2', 'result', 'FAIL', 'detail', 'UPDATE 0件（RLS/JWT claims の問題）');
    ELSE
      v_results := v_results || jsonb_build_object('id', 'F2-2', 'result', 'FAIL', 'detail', 'application_brand_name 変更がブロックされなかった');
    END IF;
  EXCEPTION
    WHEN insufficient_privilege THEN
      v_results := v_results || jsonb_build_object('id', 'F2-2', 'result', 'PASS', 'detail', 'application_brand_name 変更がブロックされた（42501）');
  END;

  -- F2-3: is_verified 変更 → ブロック（block_status_self_approve）
  BEGIN
    UPDATE public.salesperson_profiles
       SET is_verified = NOT is_verified
     WHERE id = 'bbbbbbbb-0001-4000-b000-000000000001';
    GET DIAGNOSTICS v_update_count = ROW_COUNT;
    IF v_update_count = 0 THEN
      v_results := v_results || jsonb_build_object('id', 'F2-3', 'result', 'FAIL', 'detail', 'UPDATE 0件（RLS/JWT claims の問題）');
    ELSE
      v_results := v_results || jsonb_build_object('id', 'F2-3', 'result', 'FAIL', 'detail', 'is_verified 変更がブロックされなかった');
    END IF;
  EXCEPTION
    WHEN insufficient_privilege THEN
      v_results := v_results || jsonb_build_object('id', 'F2-3', 'result', 'PASS', 'detail', 'is_verified 変更がブロックされた（block_status_self_approve, 42501）');
  END;

  -- F2-4: status 変更 → ブロック（block_status_self_approve）
  BEGIN
    UPDATE public.salesperson_profiles
       SET status = 'pending'
     WHERE id = 'bbbbbbbb-0001-4000-b000-000000000001';
    GET DIAGNOSTICS v_update_count = ROW_COUNT;
    IF v_update_count = 0 THEN
      v_results := v_results || jsonb_build_object('id', 'F2-4', 'result', 'FAIL', 'detail', 'UPDATE 0件（RLS/JWT claims の問題）');
    ELSE
      v_results := v_results || jsonb_build_object('id', 'F2-4', 'result', 'FAIL', 'detail', 'status 変更がブロックされなかった');
    END IF;
  EXCEPTION
    WHEN insufficient_privilege THEN
      v_results := v_results || jsonb_build_object('id', 'F2-4', 'result', 'PASS', 'detail', 'status 変更がブロックされた（block_status_self_approve, 42501）');
  END;

  -- F2-5: company_email_verified_at 変更 → ブロック（block_company_self_change）
  -- now() + interval '1 day' を使用: F1-1 の confirm が設定した値と確実に IS DISTINCT FROM になる
  BEGIN
    UPDATE public.salesperson_profiles
       SET company_email_verified_at = now() + interval '1 day'
     WHERE id = 'bbbbbbbb-0001-4000-b000-000000000001';
    GET DIAGNOSTICS v_update_count = ROW_COUNT;
    IF v_update_count = 0 THEN
      v_results := v_results || jsonb_build_object('id', 'F2-5', 'result', 'FAIL', 'detail', 'UPDATE 0件（RLS/JWT claims の問題）');
    ELSE
      v_results := v_results || jsonb_build_object('id', 'F2-5', 'result', 'FAIL', 'detail', 'company_email_verified_at 変更がブロックされなかった');
    END IF;
  EXCEPTION
    WHEN insufficient_privilege THEN
      v_results := v_results || jsonb_build_object('id', 'F2-5', 'result', 'PASS', 'detail', 'company_email_verified_at 変更がブロックされた（42501）');
  END;

  -- F2-6: display_name 変更 → 許可（UPDATE 件数確認）
  BEGIN
    UPDATE public.salesperson_profiles
       SET display_name = 'テスト名前変更'
     WHERE id = 'bbbbbbbb-0001-4000-b000-000000000001';
    GET DIAGNOSTICS v_update_count = ROW_COUNT;
    IF v_update_count = 1 THEN
      v_results := v_results || jsonb_build_object('id', 'F2-6', 'result', 'PASS', 'detail', 'display_name 変更が許可された（1件更新）');
    ELSIF v_update_count = 0 THEN
      v_results := v_results || jsonb_build_object('id', 'F2-6', 'result', 'FAIL', 'detail', 'UPDATE 0件（RLS/JWT claims の問題）');
    ELSE
      v_results := v_results || jsonb_build_object('id', 'F2-6', 'result', 'FAIL', 'detail', '予期しない更新件数: ' || v_update_count);
    END IF;
  EXCEPTION
    WHEN insufficient_privilege THEN
      v_results := v_results || jsonb_build_object('id', 'F2-6', 'result', 'FAIL', 'detail', 'display_name 変更がブロックされた（許可されるべき）');
  END;

  -- ロールと JWT claims を復元
  RESET ROLE;
  PERFORM set_config('request.jwt.claims', '', true);

  -- =============================================================
  -- AFTER UPDATE トリガーテスト（トークン自動失効）
  -- =============================================================
  -- SP2（status='active', brand_id=v_test_brand_id）を使用。
  -- F1-2 の confirm で残余トークンは失効済みなので、新規トークンを作成。

  -- F3-1: 所属情報変更でトークンが自動失効すること
  INSERT INTO public.company_email_verifications (id, salesperson_id, email, token_hash, expires_at) VALUES
    ('cccccccc-0001-4000-c000-000000000006', 'bbbbbbbb-0001-4000-b000-000000000002',
     'test@' || v_test_domain, '6666666666666666666666666666666666666666666666666666666666666666', now() + interval '1 hour');

  UPDATE public.salesperson_profiles
     SET brand_id = NULL,
         application_brand_name = '変更テスト用ブランド'
   WHERE id = 'bbbbbbbb-0001-4000-b000-000000000002';

  SELECT count(*) INTO v_token_count
    FROM public.company_email_verifications
   WHERE id = 'cccccccc-0001-4000-c000-000000000006'
     AND invalidated_at IS NOT NULL;

  IF v_token_count = 1 THEN
    v_results := v_results || jsonb_build_object('id', 'F3-1', 'result', 'PASS', 'detail', '所属情報変更でトークンが自動失効した');
  ELSE
    v_results := v_results || jsonb_build_object('id', 'F3-1', 'result', 'FAIL', 'detail', 'トークンが失効していない（invalidated count=' || v_token_count || '）');
  END IF;

  -- F3-2: 所属情報未変更ではトークンが失効しないこと
  UPDATE public.salesperson_profiles
     SET brand_id = v_test_brand_id,
         application_brand_name = NULL
   WHERE id = 'bbbbbbbb-0001-4000-b000-000000000002';

  INSERT INTO public.company_email_verifications (id, salesperson_id, email, token_hash, expires_at) VALUES
    ('cccccccc-0001-4000-c000-000000000007', 'bbbbbbbb-0001-4000-b000-000000000002',
     'test@' || v_test_domain, '7777777777777777777777777777777777777777777777777777777777777777', now() + interval '1 hour');

  UPDATE public.salesperson_profiles
     SET bio = '無関係な変更テスト'
   WHERE id = 'bbbbbbbb-0001-4000-b000-000000000002';

  SELECT count(*) INTO v_token_count
    FROM public.company_email_verifications
   WHERE id = 'cccccccc-0001-4000-c000-000000000007'
     AND used_at IS NULL
     AND invalidated_at IS NULL;

  IF v_token_count = 1 THEN
    v_results := v_results || jsonb_build_object('id', 'F3-2', 'result', 'PASS', 'detail', '所属情報未変更ではトークンが維持された');
  ELSE
    v_results := v_results || jsonb_build_object('id', 'F3-2', 'result', 'FAIL', 'detail', 'トークンが意図せず失効した（valid count=' || v_token_count || '）');
  END IF;

  -- F3-3: 失効済みトークンで confirm → invalid
  SELECT public.confirm_company_email('6666666666666666666666666666666666666666666666666666666666666666') INTO v_result;
  IF v_result = 'invalid' THEN
    v_results := v_results || jsonb_build_object('id', 'F3-3', 'result', 'PASS', 'detail', '失効済みトークンで confirm → ' || v_result);
  ELSE
    v_results := v_results || jsonb_build_object('id', 'F3-3', 'result', 'FAIL', 'detail', '期待 invalid, 実際 ' || coalesce(v_result, 'NULL'));
  END IF;

  -- ===== テスト完了: 意図的な例外でサブトランザクションをロールバック =====
  -- auth.users・salesperson_profiles・company_email_verifications がすべて削除される。
  -- ローカル変数 v_results は PL/pgSQL の仕様により保持される（DBの変更のみロールバック）。
  RAISE EXCEPTION 'test_complete_sentinel';

EXCEPTION WHEN OTHERS THEN
  IF SQLERRM <> 'test_complete_sentinel' THEN
    -- 予期しないエラー: FATAL として結果に追記
    v_results := v_results || jsonb_build_object('id', 'FATAL', 'result', 'FAIL', 'detail', SQLERRM);
  END IF;
  -- サブトランザクションのロールバック後、v_results から _test_results へ書き込む
  -- この INSERT は savepoint 外の操作のため、ロールバックされない
  INSERT INTO _test_results (test_id, result, detail)
  SELECT r->>'id', r->>'result', r->>'detail'
  FROM jsonb_array_elements(v_results) AS r;
END;
$$;

-- F-2. 結果一覧（PASS / FAIL / SKIP）
-- ※ Supabase SQL Editor は最後のステートメントの結果のみを表示する。
--   F-3（DROP TABLE）をコメントアウトのまま実行すること。
SELECT test_id, result, detail FROM _test_results ORDER BY seq;

-- F-3. 結果テーブル削除（省略可能）
-- _test_results はセッション終了時に自動削除される。次回実行前に F-0 の TRUNCATE が走る。
-- DROP TABLE IF EXISTS _test_results;

-- ============================================================
-- G. safe_salesperson_profiles VIEW の is_verified 表示条件確認
-- ============================================================

-- VIEW 定義の確認（is_verified の表示条件に変更がないこと）
SELECT
  pg_get_viewdef('public.safe_salesperson_profiles'::regclass, true) AS view_definition;
-- 期待値: (sp.is_verified AND (sp.company_email_verified_at IS NOT NULL)) AS is_verified が含まれる
-- migration で VIEW は変更していないため、既存定義がそのまま維持されていること

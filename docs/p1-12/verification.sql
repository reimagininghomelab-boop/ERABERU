-- P1-12 口コミデータ基盤強化 — dev SQL Editor 一括検証
--
-- migration 20261216000000_p1_12_review_brand_snapshot.sql 適用後に実行する。
--
-- 構成:
--   Part 1: 静的属性・権限・制約チェック (V-01〜V-06)
--   Part 2: 動的テスト DO ブロック (T-01〜T-14)
--   Part 3: データ残留チェック
--
-- テスト設計:
--   P1-9 と同じ DO ブロック・サブトランザクション・T5END 方式を使用する。
--   - テストデータは DO ブロック内で postgres 権限で作成する
--   - 各テストは BEGIN...EXCEPTION...END のサブトランザクションで実行する
--   - 結果は PL/pgSQL の text[] 変数に蓄積する
--   - 最後の T5END の例外で全変更を取り消す
--   - DELETE ではなく ROLLBACK で既存データを保護する
--
-- 合格条件: FAIL=0 かつ SKIP=0。
-- 実行方法: 本ファイル全体を dev SQL Editor に貼り付けて実行する。

-- ================================================================
-- Part 1: 静的属性・権限・制約チェック
-- ================================================================
SELECT * FROM (

  -- V-01: 8列の存在確認
  SELECT 'V-01' AS check_id,
    'anonymous_reviews P1-12 columns' AS title,
    (SELECT jsonb_build_object('column_count', count(*))
     FROM information_schema.columns
     WHERE table_schema = 'public'
       AND table_name = 'anonymous_reviews'
       AND column_name IN (
         'snapshot_company_id', 'snapshot_company_name', 'snapshot_brand_id',
         'snapshot_brand_name', 'snapshot_affiliation_status',
         'review_brand_id', 'review_brand_name', 'review_brand_status'
       )) AS result
  -- 期待値: column_count=8

  UNION ALL
  -- V-02: CHECK 制約の存在確認
  SELECT 'V-02', 'P1-12 CHECK constraints',
    (SELECT jsonb_build_object(
       'constraint_count', count(*),
       'names', jsonb_agg(constraint_name ORDER BY constraint_name))
     FROM information_schema.table_constraints
     WHERE table_schema = 'public'
       AND table_name = 'anonymous_reviews'
       AND constraint_type = 'CHECK'
       AND constraint_name IN (
         'anonymous_reviews_snapshot_affiliation_check',
         'anonymous_reviews_review_brand_status_check',
         'anonymous_reviews_review_brand_consistency_check'
       ))
  -- 期待値: constraint_count=3

  UNION ALL
  -- V-03: 関数シグネチャ・権限確認
  SELECT 'V-03', 'P1-12 function permissions',
    (SELECT coalesce(jsonb_agg(jsonb_build_object(
       'function', p.oid::regprocedure::text,
       'anon', has_function_privilege('anon', p.oid, 'EXECUTE'),
       'auth', has_function_privilege('authenticated', p.oid, 'EXECUTE'),
       'sr', has_function_privilege('service_role', p.oid, 'EXECUTE'))
       ORDER BY p.proname, p.pronargs), '[]'::jsonb)
     FROM pg_proc p
     JOIN pg_namespace n ON n.oid = p.pronamespace
     WHERE n.nspname = 'public'
       AND (
         (p.proname = 'get_salesperson_by_qr_token' AND p.pronargs = 1)
         OR (p.proname = 'get_review_target_brand' AND p.pronargs = 1)
         OR (p.proname = 'submit_email_verified_review' AND p.pronargs = 9)
         OR (p.proname = 'submit_authenticated_review' AND p.pronargs >= 13)
       ))
  -- 期待値:
  --   get_salesperson_by_qr_token(text): anon=true, auth=true, sr=true
  --   get_review_target_brand(uuid): anon=false, auth=true
  --   submit_email_verified_review(9引数): anon=false, auth=false, sr=true
  --   submit_authenticated_review(13引数): anon=false, auth=true, sr=false

  UNION ALL
  -- V-04: カラムレベル権限（表示用列 vs スナップショット列）
  SELECT 'V-04', 'column-level SELECT grants',
    jsonb_build_object(
      'auth_review_brand_name',
        has_column_privilege('authenticated', 'public.anonymous_reviews', 'review_brand_name', 'SELECT'),
      'auth_review_brand_status',
        has_column_privilege('authenticated', 'public.anonymous_reviews', 'review_brand_status', 'SELECT'),
      'auth_snapshot_company_id',
        has_column_privilege('authenticated', 'public.anonymous_reviews', 'snapshot_company_id', 'SELECT'),
      'auth_snapshot_brand_name',
        has_column_privilege('authenticated', 'public.anonymous_reviews', 'snapshot_brand_name', 'SELECT'))
  -- 期待値: review_brand_name=true, review_brand_status=true, snapshot_*=false

  UNION ALL
  -- V-05: get_salesperson_by_qr_token の戻り列（9列確認）
  SELECT 'V-05', 'get_salesperson_by_qr_token return columns',
    (SELECT jsonb_build_object(
       'column_count', count(*),
       'columns', jsonb_agg(a.attname ORDER BY a.attnum))
     FROM pg_proc p
     JOIN pg_namespace n ON n.oid = p.pronamespace
     CROSS JOIN LATERAL unnest(p.proargnames) WITH ORDINALITY AS a(attname, attnum)
     WHERE n.nspname = 'public'
       AND p.proname = 'get_salesperson_by_qr_token'
       AND p.pronargs = 1
       AND a.attnum > p.pronargs)
  -- 期待値: column_count=9（戻り列: id〜brand_name）。pronargs=1 以降が RETURNS TABLE 列

  UNION ALL
  -- V-06: 既存口コミに影響がないこと
  SELECT 'V-06', 'existing reviews unchanged',
    (SELECT jsonb_build_object(
       'total_reviews', count(*),
       'reviews_with_brand', count(review_brand_status))
     FROM public.anonymous_reviews)
  -- 期待値: reviews_with_brand=0

) checks
ORDER BY check_id;


-- ================================================================
-- Part 2: 動的テスト（DO ブロック — 全変更は T5END で取り消される）
-- ================================================================
--
-- 実行すると最後に次のエラーが表示される（想定どおり。SQLSTATE T5END）:
--   ERROR: P1-12 TEST RESULTS [TOTAL=14 PASS=.. FAIL=.. SKIP=..] (...): T-01:PASS | ...
-- 合格条件: FAIL=0。
-- 「TEST RESULTS」以外のエラーが表示された場合は、その内容を共有する。
DO $$
DECLARE
  v_sp_id             uuid;
  v_sp_qr             uuid;
  v_sp_status         text;
  v_sp_brand_id       uuid;
  v_brand_id          uuid;
  v_brand_name        text;
  v_review_id         uuid;
  v_n                 integer;
  v_snap_company_name text;
  v_snap_brand_name   text;
  v_snap_aff_status   text;
  v_rbname            text;
  v_rbstatus          text;
  v_state             text;
  v_msg               text;
  v_constraint_name   text;
  v_res               text[] := ARRAY[]::text[];
BEGIN
  -- ============================================================
  -- 前提条件の確認
  -- ============================================================

  -- pending/active/admin_hidden の営業（QR口コミ受付可能）
  SELECT sp.id, sp.qr_token, sp.status, sp.brand_id
  INTO v_sp_id, v_sp_qr, v_sp_status, v_sp_brand_id
  FROM public.salesperson_profiles sp
  WHERE sp.status IN ('pending', 'active', 'admin_hidden')
    AND sp.qr_token IS NOT NULL
  ORDER BY sp.created_at LIMIT 1;

  IF v_sp_id IS NULL THEN
    RAISE EXCEPTION 'precondition: dev に pending/active/admin_hidden かつ qr_token 付きの営業が必要';
  END IF;

  -- brands テーブルから実在するブランドを取得
  SELECT b.id, b.name INTO v_brand_id, v_brand_name
  FROM public.brands b ORDER BY b.created_at LIMIT 1;

  IF v_brand_id IS NULL THEN
    RAISE EXCEPTION 'precondition: dev の brands テーブルにデータが必要';
  END IF;

  RAISE NOTICE '=== P1-12 検証前提 ===';
  RAISE NOTICE 'sp_id    = % (status=%, brand_id=%)', v_sp_id, v_sp_status, v_sp_brand_id;
  RAISE NOTICE 'sp_qr    = %', v_sp_qr;
  RAISE NOTICE 'brand_id = % (name=%)', v_brand_id, v_brand_name;


  -- ============================================================
  -- T-01: CHECK 制約 — confirmed + brand_name → 成功
  -- ============================================================
  BEGIN
    INSERT INTO public.anonymous_reviews
      (salesperson_id, qr_token, rating, content, ip_address, email_hash,
       phase, source, status,
       review_brand_id, review_brand_name, review_brand_status)
    VALUES
      (v_sp_id, v_sp_qr, 5, 'P12TEST-T01', 'email_verified', md5('p12t01'),
       'pre_contract', 'qr_email_verified', 'visible',
       v_brand_id, v_brand_name, 'confirmed');
    v_res := array_append(v_res, 'T-01:PASS(confirmed+brand_name accepted)');
    RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-01';
  EXCEPTION
    WHEN SQLSTATE 'T5RB1' THEN NULL;
    WHEN others THEN
      GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
      v_res := array_append(v_res, 'T-01:FAIL(' || v_state || '/' || left(v_msg, 80) || ')');
  END;


  -- ============================================================
  -- T-02: CHECK 制約 — other + brand_name + no brand_id → 成功
  -- ============================================================
  BEGIN
    INSERT INTO public.anonymous_reviews
      (salesperson_id, qr_token, rating, content, ip_address, email_hash,
       phase, source, status,
       review_brand_id, review_brand_name, review_brand_status)
    VALUES
      (v_sp_id, v_sp_qr, 5, 'P12TEST-T02', 'email_verified', md5('p12t02'),
       'pre_contract', 'qr_email_verified', 'visible',
       NULL, '手入力ブランド名', 'other');
    v_res := array_append(v_res, 'T-02:PASS(other+brand_name accepted)');
    RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-02';
  EXCEPTION
    WHEN SQLSTATE 'T5RB1' THEN NULL;
    WHEN others THEN
      GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
      v_res := array_append(v_res, 'T-02:FAIL(' || v_state || '/' || left(v_msg, 80) || ')');
  END;


  -- ============================================================
  -- T-03: CHECK 制約 — unknown → 成功
  -- ============================================================
  BEGIN
    INSERT INTO public.anonymous_reviews
      (salesperson_id, qr_token, rating, content, ip_address, email_hash,
       phase, source, status,
       review_brand_status)
    VALUES
      (v_sp_id, v_sp_qr, 5, 'P12TEST-T03', 'email_verified', md5('p12t03'),
       'pre_contract', 'qr_email_verified', 'visible',
       'unknown');
    v_res := array_append(v_res, 'T-03:PASS(unknown accepted)');
    RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-03';
  EXCEPTION
    WHEN SQLSTATE 'T5RB1' THEN NULL;
    WHEN others THEN
      GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
      v_res := array_append(v_res, 'T-03:FAIL(' || v_state || '/' || left(v_msg, 80) || ')');
  END;


  -- ============================================================
  -- T-04: CHECK 制約 — NULL (レガシー) → 成功
  -- ============================================================
  BEGIN
    INSERT INTO public.anonymous_reviews
      (salesperson_id, qr_token, rating, content, ip_address, email_hash,
       phase, source, status)
    VALUES
      (v_sp_id, v_sp_qr, 5, 'P12TEST-T04', 'email_verified', md5('p12t04'),
       'pre_contract', 'qr_email_verified', 'visible');
    v_res := array_append(v_res, 'T-04:PASS(NULL legacy accepted)');
    RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-04';
  EXCEPTION
    WHEN SQLSTATE 'T5RB1' THEN NULL;
    WHEN others THEN
      GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
      v_res := array_append(v_res, 'T-04:FAIL(' || v_state || '/' || left(v_msg, 80) || ')');
  END;


  -- ============================================================
  -- T-05: CHECK 拒否 — confirmed + brand_name NULL
  -- 期待: check_violation + anonymous_reviews_review_brand_consistency_check
  -- ============================================================
  BEGIN
    INSERT INTO public.anonymous_reviews
      (salesperson_id, qr_token, rating, content, ip_address, email_hash,
       phase, source, status,
       review_brand_status)
    VALUES
      (v_sp_id, v_sp_qr, 5, 'P12TEST-T05', 'email_verified', md5('p12t05'),
       'pre_contract', 'qr_email_verified', 'visible',
       'confirmed');
    v_res := array_append(v_res, 'T-05:FAIL(confirmed without brand_name was accepted)');
    RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-05';
  EXCEPTION
    WHEN SQLSTATE 'T5RB1' THEN NULL;
    WHEN check_violation THEN
      GET STACKED DIAGNOSTICS v_constraint_name = CONSTRAINT_NAME;
      IF v_constraint_name = 'anonymous_reviews_review_brand_consistency_check' THEN
        v_res := array_append(v_res, 'T-05:PASS(rejected: ' || v_constraint_name || ')');
      ELSE
        v_res := array_append(v_res, 'T-05:FAIL(wrong constraint: ' || coalesce(v_constraint_name, 'NULL') || ')');
      END IF;
    WHEN others THEN
      GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
      v_res := array_append(v_res, 'T-05:FAIL(' || v_state || '/' || left(v_msg, 80) || ')');
  END;


  -- ============================================================
  -- T-06: CHECK 拒否 — other + brand_id NOT NULL
  -- 期待: check_violation + anonymous_reviews_review_brand_consistency_check
  -- ============================================================
  BEGIN
    INSERT INTO public.anonymous_reviews
      (salesperson_id, qr_token, rating, content, ip_address, email_hash,
       phase, source, status,
       review_brand_id, review_brand_name, review_brand_status)
    VALUES
      (v_sp_id, v_sp_qr, 5, 'P12TEST-T06', 'email_verified', md5('p12t06'),
       'pre_contract', 'qr_email_verified', 'visible',
       v_brand_id, 'テスト', 'other');
    v_res := array_append(v_res, 'T-06:FAIL(other with brand_id was accepted)');
    RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-06';
  EXCEPTION
    WHEN SQLSTATE 'T5RB1' THEN NULL;
    WHEN check_violation THEN
      GET STACKED DIAGNOSTICS v_constraint_name = CONSTRAINT_NAME;
      IF v_constraint_name = 'anonymous_reviews_review_brand_consistency_check' THEN
        v_res := array_append(v_res, 'T-06:PASS(rejected: ' || v_constraint_name || ')');
      ELSE
        v_res := array_append(v_res, 'T-06:FAIL(wrong constraint: ' || coalesce(v_constraint_name, 'NULL') || ')');
      END IF;
    WHEN others THEN
      GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
      v_res := array_append(v_res, 'T-06:FAIL(' || v_state || '/' || left(v_msg, 80) || ')');
  END;


  -- ============================================================
  -- T-07: CHECK 拒否 — other + brand_name NULL
  -- 期待: check_violation + anonymous_reviews_review_brand_consistency_check
  -- ============================================================
  BEGIN
    INSERT INTO public.anonymous_reviews
      (salesperson_id, qr_token, rating, content, ip_address, email_hash,
       phase, source, status,
       review_brand_status)
    VALUES
      (v_sp_id, v_sp_qr, 5, 'P12TEST-T07', 'email_verified', md5('p12t07'),
       'pre_contract', 'qr_email_verified', 'visible',
       'other');
    v_res := array_append(v_res, 'T-07:FAIL(other without brand_name was accepted)');
    RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-07';
  EXCEPTION
    WHEN SQLSTATE 'T5RB1' THEN NULL;
    WHEN check_violation THEN
      GET STACKED DIAGNOSTICS v_constraint_name = CONSTRAINT_NAME;
      IF v_constraint_name = 'anonymous_reviews_review_brand_consistency_check' THEN
        v_res := array_append(v_res, 'T-07:PASS(rejected: ' || v_constraint_name || ')');
      ELSE
        v_res := array_append(v_res, 'T-07:FAIL(wrong constraint: ' || coalesce(v_constraint_name, 'NULL') || ')');
      END IF;
    WHEN others THEN
      GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
      v_res := array_append(v_res, 'T-07:FAIL(' || v_state || '/' || left(v_msg, 80) || ')');
  END;


  -- ============================================================
  -- T-08: CHECK 拒否 — invalid status 値
  -- 期待: check_violation + anonymous_reviews_review_brand_status_check
  -- ============================================================
  BEGIN
    INSERT INTO public.anonymous_reviews
      (salesperson_id, qr_token, rating, content, ip_address, email_hash,
       phase, source, status,
       review_brand_name, review_brand_status)
    VALUES
      (v_sp_id, v_sp_qr, 5, 'P12TEST-T08', 'email_verified', md5('p12t08'),
       'pre_contract', 'qr_email_verified', 'visible',
       'ブランド名', 'invalid_status');
    v_res := array_append(v_res, 'T-08:FAIL(invalid status was accepted)');
    RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-08';
  EXCEPTION
    WHEN SQLSTATE 'T5RB1' THEN NULL;
    WHEN check_violation THEN
      GET STACKED DIAGNOSTICS v_constraint_name = CONSTRAINT_NAME;
      IF v_constraint_name = 'anonymous_reviews_review_brand_status_check' THEN
        v_res := array_append(v_res, 'T-08:PASS(rejected: ' || v_constraint_name || ')');
      ELSE
        v_res := array_append(v_res, 'T-08:FAIL(wrong constraint: ' || coalesce(v_constraint_name, 'NULL') || ')');
      END IF;
    WHEN others THEN
      GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
      v_res := array_append(v_res, 'T-08:FAIL(' || v_state || '/' || left(v_msg, 80) || ')');
  END;


  -- ============================================================
  -- T-09: CHECK 拒否 — invalid snapshot_affiliation_status
  -- 期待: check_violation + anonymous_reviews_snapshot_affiliation_check
  -- ============================================================
  BEGIN
    INSERT INTO public.anonymous_reviews
      (salesperson_id, qr_token, rating, content, ip_address, email_hash,
       phase, source, status,
       snapshot_affiliation_status)
    VALUES
      (v_sp_id, v_sp_qr, 5, 'P12TEST-T09', 'email_verified', md5('p12t09'),
       'pre_contract', 'qr_email_verified', 'visible',
       'invalid_affiliation');
    v_res := array_append(v_res, 'T-09:FAIL(invalid affiliation_status was accepted)');
    RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-09';
  EXCEPTION
    WHEN SQLSTATE 'T5RB1' THEN NULL;
    WHEN check_violation THEN
      GET STACKED DIAGNOSTICS v_constraint_name = CONSTRAINT_NAME;
      IF v_constraint_name = 'anonymous_reviews_snapshot_affiliation_check' THEN
        v_res := array_append(v_res, 'T-09:PASS(rejected: ' || v_constraint_name || ')');
      ELSE
        v_res := array_append(v_res, 'T-09:FAIL(wrong constraint: ' || coalesce(v_constraint_name, 'NULL') || ')');
      END IF;
    WHEN others THEN
      GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
      v_res := array_append(v_res, 'T-09:FAIL(' || v_state || '/' || left(v_msg, 80) || ')');
  END;


  -- ============================================================
  -- T-10: get_salesperson_by_qr_token — ブランド列が返る
  -- ============================================================
  BEGIN
    SELECT r.brand_id, r.brand_name
    INTO v_sp_brand_id, v_snap_brand_name
    FROM public.get_salesperson_by_qr_token(v_sp_qr::text) r
    LIMIT 1;

    IF FOUND THEN
      v_res := array_append(v_res,
        'T-10:PASS(brand_id=' || coalesce(v_sp_brand_id::text, 'NULL')
        || ' brand_name=' || coalesce(left(v_snap_brand_name, 20), 'NULL') || ')');
    ELSE
      v_res := array_append(v_res, 'T-10:FAIL(no row returned)');
    END IF;
    RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-10';
  EXCEPTION
    WHEN SQLSTATE 'T5RB1' THEN NULL;
    WHEN others THEN
      GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
      v_res := array_append(v_res, 'T-10:FAIL(' || v_state || '/' || left(v_msg, 80) || ')');
  END;


  -- ============================================================
  -- T-11: submit_email_verified_review — ブランド confirmed でスナップショット記録
  -- service_role 相当（postgres 権限で直接呼び出し）
  -- ============================================================
  BEGIN
    SELECT (r.result->>'reviewId')::uuid INTO v_review_id
    FROM (
      SELECT public.submit_email_verified_review(
        v_sp_qr,                   -- p_token
        5,                          -- p_rating
        'P12TEST-T11-RPC',          -- p_content
        md5('p12t11rpc'),           -- p_email_hash
        'pre_contract',             -- p_phase
        NULL::uuid,                 -- p_user_id
        v_brand_id,                 -- p_review_brand_id
        NULL::text,                 -- p_review_brand_name (resolved by RPC)
        'confirmed'                 -- p_review_brand_status
      ) AS result
    ) r;

    IF v_review_id IS NOT NULL THEN
      -- スナップショットと施主確認ブランドの保存を確認
      SELECT ar.snapshot_company_name, ar.snapshot_brand_name,
             ar.snapshot_affiliation_status,
             ar.review_brand_name, ar.review_brand_status
      INTO v_snap_company_name, v_snap_brand_name,
           v_snap_aff_status,
           v_rbname, v_rbstatus
      FROM public.anonymous_reviews ar WHERE ar.id = v_review_id;

      IF v_rbstatus = 'confirmed' AND v_rbname IS NOT NULL THEN
        v_res := array_append(v_res,
          'T-11:PASS(snap_company=' || coalesce(left(v_snap_company_name, 15), 'NULL')
          || ' snap_brand=' || coalesce(left(v_snap_brand_name, 15), 'NULL')
          || ' snap_aff=' || coalesce(v_snap_aff_status, 'NULL')
          || ' review_brand=' || left(v_rbname, 15)
          || ' review_status=' || v_rbstatus || ')');
      ELSE
        v_res := array_append(v_res,
          'T-11:FAIL(brand not saved: status=' || coalesce(v_rbstatus, 'NULL')
          || ' name=' || coalesce(v_rbname, 'NULL') || ')');
      END IF;
    ELSE
      v_res := array_append(v_res, 'T-11:FAIL(no reviewId returned)');
    END IF;
    RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-11';
  EXCEPTION
    WHEN SQLSTATE 'T5RB1' THEN NULL;
    WHEN others THEN
      GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
      v_res := array_append(v_res, 'T-11:FAIL(' || v_state || '/' || left(v_msg, 80) || ')');
  END;


  -- ============================================================
  -- T-12: submit_email_verified_review — ブランド other でスナップショット記録
  -- ============================================================
  BEGIN
    SELECT (r.result->>'reviewId')::uuid INTO v_review_id
    FROM (
      SELECT public.submit_email_verified_review(
        v_sp_qr,                   -- p_token
        4,                          -- p_rating
        'P12TEST-T12-RPC',          -- p_content
        md5('p12t12rpc'),           -- p_email_hash
        'pre_contract',             -- p_phase
        NULL::uuid,                 -- p_user_id
        NULL::uuid,                 -- p_review_brand_id
        '手入力テストブランド',      -- p_review_brand_name
        'other'                     -- p_review_brand_status
      ) AS result
    ) r;

    IF v_review_id IS NOT NULL THEN
      SELECT ar.review_brand_id, ar.review_brand_name, ar.review_brand_status
      INTO v_sp_brand_id, v_rbname, v_rbstatus
      FROM public.anonymous_reviews ar WHERE ar.id = v_review_id;

      IF v_rbstatus = 'other' AND v_sp_brand_id IS NULL AND v_rbname = '手入力テストブランド' THEN
        v_res := array_append(v_res,
          'T-12:PASS(other saved: brand_id=NULL name=' || v_rbname || ')');
      ELSE
        v_res := array_append(v_res,
          'T-12:FAIL(other incorrect: status=' || coalesce(v_rbstatus, 'NULL')
          || ' id=' || coalesce(v_sp_brand_id::text, 'NULL')
          || ' name=' || coalesce(v_rbname, 'NULL') || ')');
      END IF;
    ELSE
      v_res := array_append(v_res, 'T-12:FAIL(no reviewId returned)');
    END IF;
    RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-12';
  EXCEPTION
    WHEN SQLSTATE 'T5RB1' THEN NULL;
    WHEN others THEN
      GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
      v_res := array_append(v_res, 'T-12:FAIL(' || v_state || '/' || left(v_msg, 80) || ')');
  END;


  -- ============================================================
  -- T-13: submit_email_verified_review — ブランド unknown
  -- ============================================================
  BEGIN
    SELECT (r.result->>'reviewId')::uuid INTO v_review_id
    FROM (
      SELECT public.submit_email_verified_review(
        v_sp_qr,                   -- p_token
        3,                          -- p_rating
        'P12TEST-T13-RPC',          -- p_content
        md5('p12t13rpc'),           -- p_email_hash
        'pre_contract',             -- p_phase
        NULL::uuid,                 -- p_user_id
        NULL::uuid,                 -- p_review_brand_id
        NULL::text,                 -- p_review_brand_name
        'unknown'                   -- p_review_brand_status
      ) AS result
    ) r;

    IF v_review_id IS NOT NULL THEN
      SELECT ar.review_brand_id, ar.review_brand_name, ar.review_brand_status
      INTO v_sp_brand_id, v_rbname, v_rbstatus
      FROM public.anonymous_reviews ar WHERE ar.id = v_review_id;

      IF v_rbstatus = 'unknown' AND v_sp_brand_id IS NULL AND v_rbname IS NULL THEN
        v_res := array_append(v_res, 'T-13:PASS(unknown saved correctly)');
      ELSE
        v_res := array_append(v_res,
          'T-13:FAIL(unknown incorrect: status=' || coalesce(v_rbstatus, 'NULL')
          || ' id=' || coalesce(v_sp_brand_id::text, 'NULL')
          || ' name=' || coalesce(v_rbname, 'NULL') || ')');
      END IF;
    ELSE
      v_res := array_append(v_res, 'T-13:FAIL(no reviewId returned)');
    END IF;
    RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-13';
  EXCEPTION
    WHEN SQLSTATE 'T5RB1' THEN NULL;
    WHEN others THEN
      GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
      v_res := array_append(v_res, 'T-13:FAIL(' || v_state || '/' || left(v_msg, 80) || ')');
  END;


  -- ============================================================
  -- T-14: submit_email_verified_review — invalid brand_status → エラー返却
  -- RPC は CHECK 制約に到達する前にバリデーションする
  -- ============================================================
  BEGIN
    SELECT r.result INTO v_msg
    FROM (
      SELECT public.submit_email_verified_review(
        v_sp_qr,                   -- p_token
        5,                          -- p_rating
        'P12TEST-T14-RPC',          -- p_content
        md5('p12t14rpc'),           -- p_email_hash
        'pre_contract',             -- p_phase
        NULL::uuid,                 -- p_user_id
        NULL::uuid,                 -- p_review_brand_id
        NULL::text,                 -- p_review_brand_name
        'invalid_status'            -- p_review_brand_status
      )::text AS result
    ) r;

    IF v_msg LIKE '%invalid_brand_status%' THEN
      v_res := array_append(v_res, 'T-14:PASS(RPC returned error: invalid_brand_status)');
    ELSE
      v_res := array_append(v_res, 'T-14:FAIL(unexpected result: ' || left(coalesce(v_msg, 'NULL'), 80) || ')');
    END IF;
    RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-14';
  EXCEPTION
    WHEN SQLSTATE 'T5RB1' THEN NULL;
    WHEN others THEN
      GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
      v_res := array_append(v_res, 'T-14:FAIL(' || v_state || '/' || left(v_msg, 80) || ')');
  END;


  -- ============================================================
  -- テスト結果出力（DO ブロック全体を取り消し）
  -- ============================================================
  RAISE EXCEPTION USING ERRCODE = 'T5END', MESSAGE = format(
    'P1-12 TEST RESULTS [TOTAL=%s PASS=%s FAIL=%s SKIP=%s] '
    '(expected error; all row changes rolled back): %s',
    cardinality(v_res),
    (SELECT count(*) FROM unnest(v_res) r WHERE r LIKE '%:PASS%'),
    (SELECT count(*) FROM unnest(v_res) r WHERE r LIKE '%:FAIL%'),
    (SELECT count(*) FROM unnest(v_res) r WHERE r LIKE '%:SKIP%'),
    array_to_string(v_res, ' | '));
END;
$$;


-- ================================================================
-- Part 3: データ残留チェック（T5END で取り消されたことの確認）
-- ================================================================
SELECT
  (SELECT count(*) FROM public.anonymous_reviews WHERE content LIKE 'P12TEST-%') AS ar_test_rows;
-- 期待値: ar_test_rows=0

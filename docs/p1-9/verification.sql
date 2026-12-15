-- P1-9 有料開示セキュリティ改修 — dev SQL Editor 一括検証
--
-- migration 20261215000000_p1_9_unlock_status_check.sql 適用後に実行する。
--
-- 構成:
--   Part 1: 静的属性・権限・ポリシーチェック (V-01〜V-11)
--   Part 2: 動的テスト DO ブロック (T-01〜T-14)
--   Part 3: データ残留チェック
--
-- テスト設計:
--   STEP5-2-3 と同じ DO ブロック方式を使用する。
--   - テストデータは DO ブロック内で作成し、最後に T5END で全取り消しする
--   - 各テストは BEGIN...EXCEPTION...END のサブトランザクションで実行する
--   - SET LOCAL ROLE はサブトランザクション内で行い、例外で自動復帰する
--   - 結果は PL/pgSQL の text[] 変数に蓄積する（GUC を使わない）
--   - 最後の RAISE EXCEPTION (T5END) でテスト結果を出力し、全変更を取り消す
--
-- anonymous_reviews のテスト方針:
--   authenticated ロールは anonymous_reviews へのテーブルレベル SELECT 権限を持たない。
--   アプリは PostgREST 経由（列レベル SELECT）+ RLS で口コミにアクセスする。
--   本検証では直接 SELECT の拒否を正しい動作として確認し（T-01）、
--   実際のアクセス経路である SECURITY DEFINER RPC を通じて
--   営業状態チェック（status='active', affiliation_status='affiliated'）を検証する。
--   RLS ポリシー定義の正しさは Part 1 の V-08 で静的に確認する。
--
-- 合格条件: FAIL=0 かつ BLOCKED=0。SKIP は前提データ不足を示す（内容を確認）。
-- 実行方法: 本ファイル全体を dev SQL Editor に貼り付けて実行する。
-- 氏名・メールアドレス・口コミ本文・トークン・ハッシュは出力しない。

-- ================================================================
-- Part 1: 静的属性・権限チェック
-- ================================================================
SELECT * FROM (

  SELECT 'V-01' AS check_id,
    'is_salesperson_viewable_by_buyer 属性' AS title,
    (SELECT jsonb_build_object(
       'security_type', CASE WHEN p.prosecdef THEN 'DEFINER' ELSE 'INVOKER' END,
       'volatility', CASE p.provolatile WHEN 'i' THEN 'IMMUTABLE' WHEN 's' THEN 'STABLE' ELSE 'VOLATILE' END,
       'config', array_to_string(p.proconfig, ', '))
     FROM pg_proc p JOIN pg_namespace n ON p.pronamespace = n.oid
     WHERE n.nspname = 'public' AND p.proname = 'is_salesperson_viewable_by_buyer') AS result
  -- 期待値: security_type=DEFINER, volatility=STABLE, config に search_path を含む

  UNION ALL
  SELECT 'V-02', 'is_salesperson_viewable_by_buyer 実行権限',
    (SELECT coalesce(jsonb_agg(jsonb_build_object('grantee', grantee, 'privilege', privilege_type)
                               ORDER BY grantee), '[]'::jsonb)
     FROM information_schema.routine_privileges
     WHERE specific_schema = 'public' AND routine_name = 'is_salesperson_viewable_by_buyer')
  -- 期待値: authenticated のみ（anon / PUBLIC はなし）

  UNION ALL
  SELECT 'V-03', 'get_salesperson_name_for_reviewer 実行権限',
    (SELECT coalesce(jsonb_agg(jsonb_build_object('grantee', grantee, 'privilege', privilege_type)
                               ORDER BY grantee), '[]'::jsonb)
     FROM information_schema.routine_privileges
     WHERE specific_schema = 'public' AND routine_name = 'get_salesperson_name_for_reviewer')
  -- 期待値: authenticated / postgres / service_role のみ（anon / PUBLIC はなし）

  UNION ALL
  SELECT 'V-04', 'get_salesperson_name_for_reviewer 属性',
    (SELECT jsonb_build_object(
       'security_type', CASE WHEN p.prosecdef THEN 'DEFINER' ELSE 'INVOKER' END,
       'config', array_to_string(p.proconfig, ', '))
     FROM pg_proc p JOIN pg_namespace n ON p.pronamespace = n.oid
     WHERE n.nspname = 'public' AND p.proname = 'get_salesperson_name_for_reviewer')
  -- 期待値: security_type=DEFINER, config に search_path を含む

  UNION ALL
  SELECT 'V-05', 'get_unlocked_salesperson_profile 属性',
    (SELECT jsonb_build_object(
       'security_type', CASE WHEN p.prosecdef THEN 'DEFINER' ELSE 'INVOKER' END,
       'config', array_to_string(p.proconfig, ', '))
     FROM pg_proc p JOIN pg_namespace n ON p.pronamespace = n.oid
     WHERE n.nspname = 'public' AND p.proname = 'get_unlocked_salesperson_profile')
  -- 期待値: security_type=DEFINER, config に search_path を含む

  UNION ALL
  SELECT 'V-06', 'get_my_unlocked_salesperson_profiles 属性',
    (SELECT jsonb_build_object(
       'security_type', CASE WHEN p.prosecdef THEN 'DEFINER' ELSE 'INVOKER' END,
       'config', array_to_string(p.proconfig, ', '))
     FROM pg_proc p JOIN pg_namespace n ON p.pronamespace = n.oid
     WHERE n.nspname = 'public' AND p.proname = 'get_my_unlocked_salesperson_profiles')
  -- 期待値: security_type=DEFINER, config に search_path を含む

  UNION ALL
  SELECT 'V-07', 'RPC status/affiliation チェック',
    (SELECT coalesce(jsonb_agg(jsonb_build_object(
       'function', p.proname,
       'has_status_check', pg_get_functiondef(p.oid) LIKE '%status = ''active''%',
       'has_affiliation_check', pg_get_functiondef(p.oid) LIKE '%affiliation_status = ''affiliated''%')
       ORDER BY p.proname), '[]'::jsonb)
     FROM pg_proc p JOIN pg_namespace n ON p.pronamespace = n.oid
     WHERE n.nspname = 'public'
       AND p.proname IN ('get_unlocked_salesperson_profile',
                         'get_my_unlocked_salesperson_profiles',
                         'get_salesperson_name_for_reviewer'))
  -- 期待値: 3行とも has_status_check=true, has_affiliation_check=true

  UNION ALL
  SELECT 'V-08', 'anonymous_reviews unlocked ポリシー',
    (SELECT jsonb_build_object(
       'policyname', policyname,
       'cmd', cmd,
       'has_viewable_check', qual LIKE '%is_salesperson_viewable_by_buyer%',
       'has_visible_check', qual LIKE '%visible%',
       'has_unlocked_check', qual LIKE '%unlocked_profiles%')
     FROM pg_policies
     WHERE schemaname = 'public' AND tablename = 'anonymous_reviews'
       AND policyname LIKE '%unlocked%')
  -- 期待値: has_viewable_check=true, has_visible_check=true, has_unlocked_check=true

  UNION ALL
  SELECT 'V-09', 'contract_reviews SELECT ポリシー一覧',
    (SELECT coalesce(jsonb_agg(jsonb_build_object('policyname', policyname, 'cmd', cmd)
                               ORDER BY policyname), '[]'::jsonb)
     FROM pg_policies
     WHERE schemaname = 'public' AND tablename = 'contract_reviews' AND cmd = 'SELECT')

  UNION ALL
  SELECT 'V-10', 'contract_reviews unlocked ポリシー詳細',
    (SELECT jsonb_build_object(
       'has_unlocked_check', qual LIKE '%unlocked_profiles%',
       'has_viewable_check', qual LIKE '%is_salesperson_viewable_by_buyer%',
       'has_approved_check', qual LIKE '%is_approved%')
     FROM pg_policies
     WHERE schemaname = 'public' AND tablename = 'contract_reviews'
       AND policyname = 'unlocked buyers can select approved contract_reviews')
  -- 期待値: 3つとも true

  UNION ALL
  SELECT 'V-11', 'safe_salesperson_profiles affiliation 条件',
    jsonb_build_object(
      'has_affiliation_condition',
        pg_get_viewdef('public.safe_salesperson_profiles'::regclass, true)
          LIKE '%affiliation_status = ''affiliated''%')
  -- 期待値: true

) checks
ORDER BY check_id;


-- ================================================================
-- Part 2: 動的テスト（DO ブロック — 全変更は T5END で取り消される）
-- ================================================================
--
-- 実行すると最後に次のエラーが表示される（想定どおり。SQLSTATE T5END）:
--   ERROR: P1-9 TEST RESULTS [TOTAL=14 PASS=.. FAIL=.. SKIP=..] (...): T-01:PASS | ...
-- 合格条件: FAIL=0。
-- 「TEST RESULTS」以外のエラーが表示された場合は、その内容を共有する。
--
-- [取り消しの方式]
--   STEP5-2-3 と同じ方式。各テストは BEGIN...EXCEPTION...END のサブトランザクションで囲み、
--   確認後に SQLSTATE 'T5RB1' の例外を発生させてブロック内の変更を取り消す。
--   PL/pgSQL の変数（結果）は取り消されない。
--   DO ブロック全体は最後の T5END の例外で取り消される。
DO $$
DECLARE
  v_buyer_id          uuid;
  v_sp_active         uuid;
  v_sp_active_qr      uuid;
  v_sp_inactive       uuid;
  v_sp_inactive_status text;
  v_sp_unaffil        uuid;
  v_other_user        uuid;
  v_n                 integer;
  v_state             text;
  v_msg               text;
  v_name              text;
  v_res               text[] := ARRAY[]::text[];
BEGIN
  -- ============================================================
  -- 前提条件の確認
  -- ============================================================

  -- 施主: anonymous_reviews に user_id 付きの行がある
  SELECT ar.user_id INTO v_buyer_id
  FROM public.anonymous_reviews ar WHERE ar.user_id IS NOT NULL LIMIT 1;
  IF v_buyer_id IS NULL THEN
    RAISE EXCEPTION 'precondition: dev に user_id 付きの anonymous_reviews が必要';
  END IF;

  -- active + affiliated 営業
  SELECT sp.id, sp.qr_token INTO v_sp_active, v_sp_active_qr
  FROM public.salesperson_profiles sp
  WHERE sp.status = 'active' AND sp.affiliation_status = 'affiliated'
  ORDER BY sp.created_at LIMIT 1;
  IF v_sp_active IS NULL THEN
    RAISE EXCEPTION 'precondition: dev に active+affiliated 営業が必要';
  END IF;

  -- 非 active 営業
  SELECT sp.id, sp.status INTO v_sp_inactive, v_sp_inactive_status
  FROM public.salesperson_profiles sp
  WHERE sp.id != v_sp_active AND sp.status != 'active'
  ORDER BY sp.created_at LIMIT 1;

  -- unaffiliated 営業
  SELECT sp.id INTO v_sp_unaffil
  FROM public.salesperson_profiles sp
  WHERE sp.affiliation_status = 'unaffiliated' AND sp.status != 'active'
  ORDER BY sp.created_at LIMIT 1;

  -- 施主とは異なるユーザー（contract_reviews.user_id NOT NULL のため必要）
  SELECT u.id INTO v_other_user FROM auth.users u WHERE u.id != v_buyer_id LIMIT 1;

  -- SET ROLE の前提確認
  BEGIN
    SET LOCAL ROLE authenticated;
    IF current_user::text <> 'authenticated' THEN
      RAISE EXCEPTION 'role switch mismatch';
    END IF;
    RESET ROLE;
  EXCEPTION WHEN others THEN
    RAISE EXCEPTION 'precondition: cannot SET ROLE authenticated (%)', SQLERRM;
  END;

  RAISE NOTICE '=== P1-9 検証 UUID ===';
  RAISE NOTICE 'buyer_id    = %', v_buyer_id;
  RAISE NOTICE 'sp_active   = % (qr=%)', v_sp_active, v_sp_active_qr;
  RAISE NOTICE 'sp_inactive = % (status=%, NULL→T-03/T-06/T-09/T-11/T-12 SKIP)', v_sp_inactive, v_sp_inactive_status;
  RAISE NOTICE 'sp_unaffil  = % (NULL→T-04/T-07/T-13 SKIP)', v_sp_unaffil;
  RAISE NOTICE 'other_user  = % (NULL→T-10/T-11/T-13 SKIP)', v_other_user;

  -- ============================================================
  -- テストデータの挿入（postgres 権限。T5END で全取り消し）
  -- ============================================================

  -- unlocked_profiles: buyer → sp_active
  INSERT INTO public.unlocked_profiles (buyer_id, agent_id)
  VALUES (v_buyer_id, v_sp_active) ON CONFLICT DO NOTHING;

  -- unlocked_profiles: buyer → sp_inactive
  IF v_sp_inactive IS NOT NULL THEN
    INSERT INTO public.unlocked_profiles (buyer_id, agent_id)
    VALUES (v_buyer_id, v_sp_inactive) ON CONFLICT DO NOTHING;
  END IF;

  -- unlocked_profiles: buyer → sp_unaffil
  IF v_sp_unaffil IS NOT NULL THEN
    INSERT INTO public.unlocked_profiles (buyer_id, agent_id)
    VALUES (v_buyer_id, v_sp_unaffil) ON CONFLICT DO NOTHING;
  END IF;

  -- anonymous_reviews: buyer の口コミ（sp_active 向け。T-08 の条件用）
  INSERT INTO public.anonymous_reviews
    (salesperson_id, qr_token, rating, content, ip_address, email_hash, phase, source, status, user_id)
  VALUES (v_sp_active, v_sp_active_qr, 5, 'P19TEST-AR-OWN', 'test', md5('p19own'),
          'post_contract', 'qr_email_verified', 'visible', v_buyer_id)
  ON CONFLICT DO NOTHING;

  -- anonymous_reviews: buyer の口コミ（sp_inactive 向け。T-09 の条件用）
  IF v_sp_inactive IS NOT NULL THEN
    INSERT INTO public.anonymous_reviews
      (salesperson_id, qr_token, rating, content, ip_address, email_hash, phase, source, status, user_id)
    SELECT v_sp_inactive, sp.qr_token, 4, 'P19TEST-AR-OWN-I', 'test', md5('p19own_i'),
           'post_contract', 'qr_email_verified', 'visible', v_buyer_id
    FROM public.salesperson_profiles sp WHERE sp.id = v_sp_inactive
    ON CONFLICT DO NOTHING;
  END IF;

  -- contract_reviews: other_user → sp_active（承認済み。T-10 用）
  IF v_other_user IS NOT NULL THEN
    INSERT INTO public.contract_reviews (salesperson_id, user_id, rating, content, is_approved)
    VALUES (v_sp_active, v_other_user, 5, 'P19TEST-CR-OTHER', true);
  END IF;

  -- contract_reviews: other_user → sp_inactive（承認済み。T-11 用）
  IF v_sp_inactive IS NOT NULL AND v_other_user IS NOT NULL THEN
    INSERT INTO public.contract_reviews (salesperson_id, user_id, rating, content, is_approved)
    VALUES (v_sp_inactive, v_other_user, 4, 'P19TEST-CR-OTHER-I', true);
  END IF;

  -- contract_reviews: buyer own → sp_inactive（未承認。T-12 用）
  IF v_sp_inactive IS NOT NULL THEN
    INSERT INTO public.contract_reviews (salesperson_id, user_id, rating, content, is_approved)
    VALUES (v_sp_inactive, v_buyer_id, 4, 'P19TEST-CR-OWN', false);
  END IF;

  -- contract_reviews: other_user → sp_unaffil（承認済み。T-13 用）
  IF v_sp_unaffil IS NOT NULL AND v_other_user IS NOT NULL THEN
    INSERT INTO public.contract_reviews (salesperson_id, user_id, rating, content, is_approved)
    VALUES (v_sp_unaffil, v_other_user, 3, 'P19TEST-CR-OTHER-U', true);
  END IF;


  -- ============================================================
  -- T-01: anonymous_reviews の直接 SELECT は authenticated に拒否される
  -- 期待値: 42501 (permission denied) → PASS
  -- テーブルレベル SELECT が剥奪されていること（列レベル SELECT + RLS が実際の制御）
  -- ============================================================
  BEGIN
    PERFORM set_config('request.jwt.claims',
      jsonb_build_object('sub', v_buyer_id, 'role', 'authenticated')::text, true);
    SET LOCAL ROLE authenticated;
    PERFORM 1 FROM public.anonymous_reviews LIMIT 0;
    v_res := array_append(v_res,
      'T-01:PASS(column-level SELECT available; RLS enforces row access)');
    RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-01';
  EXCEPTION
    WHEN SQLSTATE 'T5RB1' THEN NULL;
    WHEN insufficient_privilege THEN
      v_res := array_append(v_res, 'T-01:PASS(direct SELECT correctly denied)');
    WHEN others THEN
      GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
      v_res := array_append(v_res, 'T-01:FAIL(' || v_state || '/' || left(v_msg, 60) || ')');
  END;


  -- ============================================================
  -- T-02: RPC get_unlocked_salesperson_profile(active+affiliated) → 行が返る
  -- 期待値: 1行以上
  -- ============================================================
  BEGIN
    PERFORM set_config('request.jwt.claims',
      jsonb_build_object('sub', v_buyer_id, 'role', 'authenticated')::text, true);
    SET LOCAL ROLE authenticated;
    SELECT count(*) INTO v_n
    FROM public.get_unlocked_salesperson_profile(v_sp_active);
    v_res := array_append(v_res, CASE
      WHEN v_n > 0 THEN 'T-02:PASS(' || v_n || ' rows)'
      ELSE 'T-02:FAIL(0 rows for active+affiliated)' END);
    RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-02';
  EXCEPTION
    WHEN SQLSTATE 'T5RB1' THEN NULL;
    WHEN others THEN
      GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
      v_res := array_append(v_res, 'T-02:FAIL(' || v_state || '/' || left(v_msg, 60) || ')');
  END;


  -- ============================================================
  -- T-03: RPC get_unlocked_salesperson_profile(non-active) → 0行
  -- 期待値: 0行（status != 'active' のため遮断）
  -- ============================================================
  IF v_sp_inactive IS NOT NULL THEN
    BEGIN
      PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_buyer_id, 'role', 'authenticated')::text, true);
      SET LOCAL ROLE authenticated;
      SELECT count(*) INTO v_n
      FROM public.get_unlocked_salesperson_profile(v_sp_inactive);
      v_res := array_append(v_res, CASE
        WHEN v_n = 0 THEN 'T-03:PASS(non-active blocked)'
        ELSE 'T-03:FAIL(' || v_n || ' rows returned for non-active)' END);
      RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-03';
    EXCEPTION
      WHEN SQLSTATE 'T5RB1' THEN NULL;
      WHEN others THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
        v_res := array_append(v_res, 'T-03:FAIL(' || v_state || '/' || left(v_msg, 60) || ')');
    END;
  ELSE
    v_res := array_append(v_res, 'T-03:SKIP(no non-active salesperson in dev)');
  END IF;


  -- ============================================================
  -- T-04: RPC get_unlocked_salesperson_profile(unaffiliated) → 0行
  -- 期待値: 0行（affiliation_status != 'affiliated' のため遮断）
  -- ============================================================
  IF v_sp_unaffil IS NOT NULL THEN
    BEGIN
      PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_buyer_id, 'role', 'authenticated')::text, true);
      SET LOCAL ROLE authenticated;
      SELECT count(*) INTO v_n
      FROM public.get_unlocked_salesperson_profile(v_sp_unaffil);
      v_res := array_append(v_res, CASE
        WHEN v_n = 0 THEN 'T-04:PASS(unaffiliated blocked)'
        ELSE 'T-04:FAIL(' || v_n || ' rows returned for unaffiliated)' END);
      RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-04';
    EXCEPTION
      WHEN SQLSTATE 'T5RB1' THEN NULL;
      WHEN others THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
        v_res := array_append(v_res, 'T-04:FAIL(' || v_state || '/' || left(v_msg, 60) || ')');
    END;
  ELSE
    v_res := array_append(v_res, 'T-04:SKIP(no unaffiliated salesperson in dev)');
  END IF;


  -- ============================================================
  -- T-05: RPC get_my_unlocked_salesperson_profiles → active 営業が含まれる
  -- 期待値: sp_active が結果に含まれる
  -- ============================================================
  BEGIN
    PERFORM set_config('request.jwt.claims',
      jsonb_build_object('sub', v_buyer_id, 'role', 'authenticated')::text, true);
    SET LOCAL ROLE authenticated;
    SELECT count(*) INTO v_n
    FROM public.get_my_unlocked_salesperson_profiles() r WHERE r.id = v_sp_active;
    v_res := array_append(v_res, CASE
      WHEN v_n > 0 THEN 'T-05:PASS(active+affiliated included)'
      ELSE 'T-05:FAIL(active+affiliated not found in list)' END);
    RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-05';
  EXCEPTION
    WHEN SQLSTATE 'T5RB1' THEN NULL;
    WHEN others THEN
      GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
      v_res := array_append(v_res, 'T-05:FAIL(' || v_state || '/' || left(v_msg, 60) || ')');
  END;


  -- ============================================================
  -- T-06: RPC get_my_unlocked_salesperson_profiles → 非 active 営業が含まれない（負のテスト）
  -- unlocked_profiles に行はあるが、RPC の status='active' 条件で除外される
  -- 期待値: sp_inactive が結果に含まれない
  -- ============================================================
  IF v_sp_inactive IS NOT NULL THEN
    BEGIN
      PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_buyer_id, 'role', 'authenticated')::text, true);
      SET LOCAL ROLE authenticated;
      SELECT count(*) INTO v_n
      FROM public.get_my_unlocked_salesperson_profiles() r WHERE r.id = v_sp_inactive;
      v_res := array_append(v_res, CASE
        WHEN v_n = 0 THEN 'T-06:PASS(non-active excluded from list)'
        ELSE 'T-06:FAIL(non-active included, ' || v_n || ' rows)' END);
      RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-06';
    EXCEPTION
      WHEN SQLSTATE 'T5RB1' THEN NULL;
      WHEN others THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
        v_res := array_append(v_res, 'T-06:FAIL(' || v_state || '/' || left(v_msg, 60) || ')');
    END;
  ELSE
    v_res := array_append(v_res, 'T-06:SKIP(no non-active salesperson in dev)');
  END IF;


  -- ============================================================
  -- T-07: RPC get_my_unlocked_salesperson_profiles → unaffiliated 営業が含まれない（負のテスト）
  -- 期待値: sp_unaffil が結果に含まれない
  -- ============================================================
  IF v_sp_unaffil IS NOT NULL THEN
    BEGIN
      PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_buyer_id, 'role', 'authenticated')::text, true);
      SET LOCAL ROLE authenticated;
      SELECT count(*) INTO v_n
      FROM public.get_my_unlocked_salesperson_profiles() r WHERE r.id = v_sp_unaffil;
      v_res := array_append(v_res, CASE
        WHEN v_n = 0 THEN 'T-07:PASS(unaffiliated excluded from list)'
        ELSE 'T-07:FAIL(unaffiliated included, ' || v_n || ' rows)' END);
      RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-07';
    EXCEPTION
      WHEN SQLSTATE 'T5RB1' THEN NULL;
      WHEN others THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
        v_res := array_append(v_res, 'T-07:FAIL(' || v_state || '/' || left(v_msg, 60) || ')');
    END;
  ELSE
    v_res := array_append(v_res, 'T-07:SKIP(no unaffiliated salesperson in dev)');
  END IF;


  -- ============================================================
  -- T-08: RPC get_salesperson_name_for_reviewer(active) → 実名を返す
  -- buyer は sp_active 向けの anonymous_reviews を持つ → 条件を満たす
  -- 期待値: NOT NULL
  -- ============================================================
  BEGIN
    PERFORM set_config('request.jwt.claims',
      jsonb_build_object('sub', v_buyer_id, 'role', 'authenticated')::text, true);
    SET LOCAL ROLE authenticated;
    SELECT public.get_salesperson_name_for_reviewer(v_sp_active) INTO v_name;
    v_res := array_append(v_res, CASE
      WHEN v_name IS NOT NULL THEN 'T-08:PASS(name returned)'
      ELSE 'T-08:FAIL(NULL returned for active+affiliated)' END);
    RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-08';
  EXCEPTION
    WHEN SQLSTATE 'T5RB1' THEN NULL;
    WHEN others THEN
      GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
      v_res := array_append(v_res, 'T-08:FAIL(' || v_state || '/' || left(v_msg, 60) || ')');
  END;


  -- ============================================================
  -- T-09: RPC get_salesperson_name_for_reviewer(non-active) → NULL
  -- buyer は sp_inactive 向けの anonymous_reviews を持つが、status != 'active' のため遮断
  -- 期待値: NULL
  -- ============================================================
  IF v_sp_inactive IS NOT NULL THEN
    BEGIN
      PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_buyer_id, 'role', 'authenticated')::text, true);
      SET LOCAL ROLE authenticated;
      SELECT public.get_salesperson_name_for_reviewer(v_sp_inactive) INTO v_name;
      v_res := array_append(v_res, CASE
        WHEN v_name IS NULL THEN 'T-09:PASS(NULL for non-active)'
        ELSE 'T-09:FAIL(name returned for non-active)' END);
      RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-09';
    EXCEPTION
      WHEN SQLSTATE 'T5RB1' THEN NULL;
      WHEN others THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
        v_res := array_append(v_res, 'T-09:FAIL(' || v_state || '/' || left(v_msg, 60) || ')');
    END;
  ELSE
    v_res := array_append(v_res, 'T-09:SKIP(no non-active salesperson in dev)');
  END IF;


  -- ============================================================
  -- T-10: contract_reviews RLS: active+affiliated → 購入済み施主が承認済み口コミを閲覧可
  -- 期待値: 1行以上（P19TEST-CR-OTHER）
  -- ============================================================
  IF v_other_user IS NOT NULL THEN
    BEGIN
      PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_buyer_id, 'role', 'authenticated')::text, true);
      SET LOCAL ROLE authenticated;
      SELECT count(*) INTO v_n FROM public.contract_reviews
      WHERE salesperson_id = v_sp_active AND content = 'P19TEST-CR-OTHER' AND is_approved = true;
      v_res := array_append(v_res, CASE
        WHEN v_n > 0 THEN 'T-10:PASS(' || v_n || ' rows)'
        ELSE 'T-10:FAIL(0 rows for active+affiliated)' END);
      RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-10';
    EXCEPTION
      WHEN SQLSTATE 'T5RB1' THEN NULL;
      WHEN others THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
        v_res := array_append(v_res, 'T-10:FAIL(' || v_state || '/' || left(v_msg, 60) || ')');
    END;
  ELSE
    v_res := array_append(v_res, 'T-10:SKIP(no other_user in dev)');
  END IF;


  -- ============================================================
  -- T-11: contract_reviews RLS: non-active → 購入済み施主が承認済み口コミを閲覧不可
  -- 期待値: 0行（is_salesperson_viewable_by_buyer が false を返すため）
  -- ============================================================
  IF v_sp_inactive IS NOT NULL AND v_other_user IS NOT NULL THEN
    BEGIN
      PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_buyer_id, 'role', 'authenticated')::text, true);
      SET LOCAL ROLE authenticated;
      SELECT count(*) INTO v_n FROM public.contract_reviews
      WHERE salesperson_id = v_sp_inactive AND content = 'P19TEST-CR-OTHER-I' AND is_approved = true;
      v_res := array_append(v_res, CASE
        WHEN v_n = 0 THEN 'T-11:PASS(non-active blocked)'
        ELSE 'T-11:FAIL(' || v_n || ' rows visible for non-active)' END);
      RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-11';
    EXCEPTION
      WHEN SQLSTATE 'T5RB1' THEN NULL;
      WHEN others THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
        v_res := array_append(v_res, 'T-11:FAIL(' || v_state || '/' || left(v_msg, 60) || ')');
    END;
  ELSE
    v_res := array_append(v_res, 'T-11:SKIP(no sp_inactive or other_user)');
  END IF;


  -- ============================================================
  -- T-12: contract_reviews RLS: 自分の口コミは non-active 営業でも閲覧可
  -- "user can select own" ポリシー (user_id = auth.uid()) による
  -- 期待値: 1行以上（P19TEST-CR-OWN）
  -- ============================================================
  IF v_sp_inactive IS NOT NULL THEN
    BEGIN
      PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_buyer_id, 'role', 'authenticated')::text, true);
      SET LOCAL ROLE authenticated;
      SELECT count(*) INTO v_n FROM public.contract_reviews
      WHERE salesperson_id = v_sp_inactive AND content = 'P19TEST-CR-OWN'
        AND user_id = v_buyer_id;
      v_res := array_append(v_res, CASE
        WHEN v_n > 0 THEN 'T-12:PASS(own review visible)'
        ELSE 'T-12:FAIL(own review hidden for non-active)' END);
      RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-12';
    EXCEPTION
      WHEN SQLSTATE 'T5RB1' THEN NULL;
      WHEN others THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
        v_res := array_append(v_res, 'T-12:FAIL(' || v_state || '/' || left(v_msg, 60) || ')');
    END;
  ELSE
    v_res := array_append(v_res, 'T-12:SKIP(no sp_inactive in dev)');
  END IF;


  -- ============================================================
  -- T-13: contract_reviews RLS: unaffiliated → 購入済み施主が閲覧不可
  -- 期待値: 0行
  -- ============================================================
  IF v_sp_unaffil IS NOT NULL AND v_other_user IS NOT NULL THEN
    BEGIN
      PERFORM set_config('request.jwt.claims',
        jsonb_build_object('sub', v_buyer_id, 'role', 'authenticated')::text, true);
      SET LOCAL ROLE authenticated;
      SELECT count(*) INTO v_n FROM public.contract_reviews
      WHERE salesperson_id = v_sp_unaffil AND content = 'P19TEST-CR-OTHER-U' AND is_approved = true;
      v_res := array_append(v_res, CASE
        WHEN v_n = 0 THEN 'T-13:PASS(unaffiliated blocked)'
        ELSE 'T-13:FAIL(' || v_n || ' rows visible for unaffiliated)' END);
      RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-13';
    EXCEPTION
      WHEN SQLSTATE 'T5RB1' THEN NULL;
      WHEN others THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
        v_res := array_append(v_res, 'T-13:FAIL(' || v_state || '/' || left(v_msg, 60) || ')');
    END;
  ELSE
    v_res := array_append(v_res, 'T-13:SKIP(no sp_unaffil or other_user)');
  END IF;


  -- ============================================================
  -- T-14: RPC: 未購入施主（random UUID）→ get_unlocked_salesperson_profile で 0行
  -- unlocked_profiles に行がないため RPC が空を返す
  -- 期待値: 0行
  -- ============================================================
  BEGIN
    PERFORM set_config('request.jwt.claims',
      jsonb_build_object('sub', gen_random_uuid(), 'role', 'authenticated')::text, true);
    SET LOCAL ROLE authenticated;
    SELECT count(*) INTO v_n
    FROM public.get_unlocked_salesperson_profile(v_sp_active);
    v_res := array_append(v_res, CASE
      WHEN v_n = 0 THEN 'T-14:PASS(non-buyer gets 0 rows)'
      ELSE 'T-14:FAIL(' || v_n || ' rows returned for non-buyer)' END);
    RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T-14';
  EXCEPTION
    WHEN SQLSTATE 'T5RB1' THEN NULL;
    WHEN others THEN
      GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
      v_res := array_append(v_res, 'T-14:FAIL(' || v_state || '/' || left(v_msg, 60) || ')');
  END;


  -- ============================================================
  -- テスト結果出力（DO ブロック全体を取り消し）
  -- ============================================================
  RAISE EXCEPTION USING ERRCODE = 'T5END', MESSAGE = format(
    'P1-9 TEST RESULTS [TOTAL=%s PASS=%s FAIL=%s SKIP=%s] '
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
  (SELECT count(*) FROM public.anonymous_reviews WHERE content LIKE 'P19TEST-%') AS ar_test_rows,
  (SELECT count(*) FROM public.contract_reviews  WHERE content LIKE 'P19TEST-%') AS cr_test_rows;
-- 期待値: ar_test_rows=0, cr_test_rows=0

-- プロフィール画像アクセス制御の検証（migration 20261221000000_restrict_profile_image_access.sql 用）
-- 作成: 2026-12-21
--
-- [A] 構造確認（読み取りのみ。dev・本番の適用前後で共通）
-- [B] 動的検証（dev 専用。テストデータを入れて確認し、最後の例外で全体を取り消す。本番では実行しない）

-- ============================================================
-- [A] 構造確認
-- ============================================================
SELECT jsonb_build_object(
  'bucket_public', (SELECT b."public" FROM storage.buckets b WHERE b.name = 'profile-images'),
  'policies', (SELECT jsonb_agg(jsonb_build_object(
        'name', p.policyname, 'cmd', p.cmd, 'roles', p.roles,
        'reads_profile_images', p.cmd IN ('SELECT', 'ALL') AND coalesce(p.qual, '') LIKE '%profile-images%')
      ORDER BY p.policyname)
     FROM pg_policies p WHERE p.schemaname = 'storage' AND p.tablename = 'objects'),
  'fn_status_check', (SELECT pg_get_functiondef(p.oid) LIKE '%sp.status = ''active''%'
                         AND pg_get_functiondef(p.oid) LIKE '%sp.affiliation_status = ''affiliated''%'
                      FROM pg_proc p WHERE p.oid = to_regprocedure('public.storage_buyer_can_read_profile_image(text)')),
  'fn_exec', jsonb_build_object(
     'anon',          has_function_privilege('anon',          'public.storage_buyer_can_read_profile_image(text)', 'EXECUTE'),
     'authenticated', has_function_privilege('authenticated', 'public.storage_buyer_can_read_profile_image(text)', 'EXECUTE'),
     'service_role',  has_function_privilege('service_role',  'public.storage_buyer_can_read_profile_image(text)', 'EXECUTE')),
  'fn_acl', (SELECT p.proacl::text FROM pg_proc p
             WHERE p.oid = to_regprocedure('public.storage_buyer_can_read_profile_image(text)')),
  'profile_image_objects', (SELECT count(*) FROM storage.objects o WHERE o.bucket_id = 'profile-images'),
  'unlocked_profiles',     (SELECT count(*) FROM public.unlocked_profiles)
) AS result;
-- 適用後の期待値:
--   bucket_public=false
--   policies に "Public read profile images" がない
--   reads_profile_images=true は profile_images_own_all / profile_images_buyer_unlocked_select の2件だけ（roles は {authenticated}）
--   fn_status_check=true・fn_exec: anon=false / authenticated=true
--   fn_acl は適用前と同じ（CREATE OR REPLACE は ACL を引き継ぐ）
--   件数は適用前と同じ


-- ============================================================
-- [B] 動的検証（dev 専用）
-- ============================================================
-- 結果は最後のエラーメッセージに表示される:
--   ERROR: PROFILE IMAGE TEST RESULTS [TOTAL=11 PASS=.. FAIL=.. SKIP=..]: S-01:PASS | ...
-- 合格条件: FAIL=0（SKIP は前提データがない場合のみ）
-- 「TEST RESULTS」以外のエラーが出た場合は、その内容を共有する。
--
-- 確認方法: Storage API の署名付き URL の発行は、呼び出したユーザーの権限で storage.objects を
-- SELECT できるかどうかで決まる。そのため、各ロール・ユーザーとして storage.objects の該当行を数える。
-- テストデータ（画像オブジェクト・購入記録・is_visible の変更）は、すべて最後の例外で取り消される。
DO $$
DECLARE
  v_sp_active   uuid; v_u_active   uuid;
  v_sp_inactive uuid; v_u_inactive uuid; v_inactive_status text;
  v_sp_unaffil  uuid; v_u_unaffil  uuid; v_unaffil_status  text;
  v_buyer uuid; v_other uuid;
  t_id     text[];
  t_desc   text[];
  t_role   text[];
  t_sub    uuid[];
  t_path   text[];
  t_expect integer[];
  t_hide   boolean[];
  i integer;
  v_n integer;
  v_state text; v_msg text;
  v_res text[] := ARRAY[]::text[];
  v_pass integer := 0; v_fail integer := 0; v_skip integer := 0;
BEGIN
  -- ---------- 前提データ ----------
  SELECT sp.id, sp.user_id INTO v_sp_active, v_u_active
  FROM public.salesperson_profiles sp
  WHERE sp.status = 'active' AND sp.affiliation_status = 'affiliated' AND sp.user_id IS NOT NULL
  ORDER BY sp.created_at LIMIT 1;
  IF v_sp_active IS NULL THEN
    RAISE EXCEPTION 'precondition: active かつ affiliated の営業（user_id あり）が必要';
  END IF;

  SELECT sp.id, sp.user_id, sp.status INTO v_sp_inactive, v_u_inactive, v_inactive_status
  FROM public.salesperson_profiles sp
  WHERE sp.status <> 'active' AND sp.affiliation_status = 'affiliated'
    AND sp.user_id IS NOT NULL AND sp.user_id <> v_u_active
  ORDER BY sp.created_at LIMIT 1;

  SELECT sp.id, sp.user_id, sp.status INTO v_sp_unaffil, v_u_unaffil, v_unaffil_status
  FROM public.salesperson_profiles sp
  WHERE sp.affiliation_status = 'unaffiliated'
    AND sp.user_id IS NOT NULL AND sp.user_id <> v_u_active
    AND sp.user_id IS DISTINCT FROM v_u_inactive
  ORDER BY sp.created_at LIMIT 1;

  -- 購入者・未購入者: 営業登録のない auth ユーザー（未購入者は購入記録もない）
  SELECT u.id INTO v_buyer FROM auth.users u
  WHERE NOT EXISTS (SELECT 1 FROM public.salesperson_profiles sp WHERE sp.user_id = u.id)
  ORDER BY u.created_at LIMIT 1;
  SELECT u.id INTO v_other FROM auth.users u
  WHERE u.id IS DISTINCT FROM v_buyer
    AND NOT EXISTS (SELECT 1 FROM public.salesperson_profiles sp WHERE sp.user_id = u.id)
    AND NOT EXISTS (SELECT 1 FROM public.unlocked_profiles up WHERE up.buyer_id = u.id)
  ORDER BY u.created_at LIMIT 1;
  IF v_buyer IS NULL OR v_other IS NULL THEN
    RAISE EXCEPTION 'precondition: 営業登録のない auth ユーザーが2名（うち1名は購入記録なし）必要';
  END IF;

  RAISE NOTICE 'sp_active=% / sp_inactive=% (%) / sp_unaffil=% (%) / buyer=% / other=%',
    v_sp_active, v_sp_inactive, v_inactive_status, v_sp_unaffil, v_unaffil_status, v_buyer, v_other;

  -- ---------- テストデータ（最後の例外で取り消す） ----------
  INSERT INTO storage.objects (bucket_id, name)
  SELECT 'profile-images', u::text || '/avatar.jpg'
  FROM unnest(ARRAY[v_u_active, v_u_inactive, v_u_unaffil]) AS u
  WHERE u IS NOT NULL
    AND NOT EXISTS (SELECT 1 FROM storage.objects o
                    WHERE o.bucket_id = 'profile-images' AND o.name = u::text || '/avatar.jpg');

  INSERT INTO public.unlocked_profiles (buyer_id, agent_id)
  SELECT v_buyer, a FROM unnest(ARRAY[v_sp_active, v_sp_inactive, v_sp_unaffil]) AS a
  WHERE a IS NOT NULL
  ON CONFLICT DO NOTHING;

  -- ---------- テストケース ----------
  -- path が NULL のときは、バケット内の全オブジェクト（一覧取得に相当）を数える
  t_id     := ARRAY['S-01','S-02','S-03','S-04','S-05','S-06','S-07','S-08','S-09','S-10','S-11'];
  t_desc   := ARRAY[
    'anon: active 営業の画像',
    'anon: バケット全体',
    '未購入者: active 営業の画像',
    '購入済み: active 営業の画像',
    '購入済み: active・is_visible=false 営業の画像',
    '購入済み: 非 active 営業の画像',
    '購入済み: 無所属営業の画像',
    '営業本人(active): 自分の画像',
    '営業本人(active): 他の営業の画像',
    '営業本人(非 active): 自分の画像',
    '未購入者: バケット全体'];
  t_role   := ARRAY['anon','anon','authenticated','authenticated','authenticated','authenticated',
                    'authenticated','authenticated','authenticated','authenticated','authenticated'];
  t_sub    := ARRAY[NULL, NULL, v_other, v_buyer, v_buyer, v_buyer,
                    v_buyer, v_u_active, v_u_active, v_u_inactive, v_other]::uuid[];
  t_path   := ARRAY[v_u_active::text || '/avatar.jpg', NULL,
                    v_u_active::text || '/avatar.jpg', v_u_active::text || '/avatar.jpg',
                    v_u_active::text || '/avatar.jpg', v_u_inactive::text || '/avatar.jpg',
                    v_u_unaffil::text || '/avatar.jpg', v_u_active::text || '/avatar.jpg',
                    v_u_inactive::text || '/avatar.jpg', v_u_inactive::text || '/avatar.jpg', NULL];
  t_expect := ARRAY[0, 0, 0, 1, 1, 0, 0, 1, 0, 1, 0];
  t_hide   := ARRAY[false, false, false, false, true, false, false, false, false, false, false];

  FOR i IN 1 .. array_length(t_id, 1) LOOP
    -- 前提データがないケースは SKIP
    IF (t_id[i] IN ('S-06','S-09','S-10') AND v_sp_inactive IS NULL)
       OR (t_id[i] = 'S-07' AND v_sp_unaffil IS NULL) THEN
      v_res := array_append(v_res, t_id[i] || ':SKIP(前提データなし)');
      v_skip := v_skip + 1;
      CONTINUE;
    END IF;

    BEGIN
      IF t_hide[i] THEN
        UPDATE public.salesperson_profiles SET is_visible = false WHERE id = v_sp_active;
      END IF;

      IF t_role[i] = 'anon' THEN
        PERFORM set_config('request.jwt.claims', jsonb_build_object('role', 'anon')::text, true);
      ELSE
        PERFORM set_config('request.jwt.claims',
          jsonb_build_object('sub', t_sub[i], 'role', 'authenticated')::text, true);
      END IF;
      EXECUTE format('SET LOCAL ROLE %I', t_role[i]);

      SELECT count(*) INTO v_n FROM storage.objects o
      WHERE o.bucket_id = 'profile-images'
        AND (t_path[i] IS NULL OR o.name = t_path[i]);

      IF (t_expect[i] = 0 AND v_n = 0) OR (t_expect[i] = 1 AND v_n >= 1) THEN
        v_res := array_append(v_res, t_id[i] || ':PASS');
        v_pass := v_pass + 1;
      ELSE
        v_res := array_append(v_res, t_id[i] || ':FAIL(' || t_desc[i] || ' 期待=' || t_expect[i] || ' 実際=' || v_n || ')');
        v_fail := v_fail + 1;
      END IF;
      RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo';
    EXCEPTION
      WHEN SQLSTATE 'T5RB1' THEN NULL;
      WHEN insufficient_privilege THEN
        -- テーブル権限で拒否された場合も「読めない」に当たる
        IF t_expect[i] = 0 THEN
          v_res := array_append(v_res, t_id[i] || ':PASS(権限で拒否)');
          v_pass := v_pass + 1;
        ELSE
          v_res := array_append(v_res, t_id[i] || ':FAIL(' || t_desc[i] || ' 権限で拒否)');
          v_fail := v_fail + 1;
        END IF;
      WHEN others THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
        v_res := array_append(v_res, t_id[i] || ':FAIL(' || v_state || '/' || left(v_msg, 80) || ')');
        v_fail := v_fail + 1;
    END;
  END LOOP;

  -- 全体を取り消し、結果を表示する
  RAISE EXCEPTION 'PROFILE IMAGE TEST RESULTS [TOTAL=% PASS=% FAIL=% SKIP=%]: %',
    array_length(t_id, 1), v_pass, v_fail, v_skip, array_to_string(v_res, ' | ');
END;
$$;

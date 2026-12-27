-- 口コミ管理・モデレーション migration 適用後の確認（dev のみ）
--
-- A. 構造・権限の確認（読み取り専用）
-- B. 状態遷移・認可・集計・未確認制限の確認（書き込みを含むが、最後に意図的に例外を出してすべて取り消す）
--    B は dev の SQL Editor で「B だけ」を選択して実行する。表示されるエラーの本文が結果
--    （例: VERIFY_RESULT TOTAL=30 PASS=30 FAIL=0 | ...）。dev にデータは残らない。
--    前提: user_id を持つ営業プロフィールが dev に2件以上あること（1件は QR トークンを持ち、QR 受付中の status）。
--    結果の見分け方: エラー本文が「VERIFY_RESULT」で始まれば意図した例外（全件ロールバック済み）。
--      「VERIFY_ABORT」は前提不足で中止（ロールバック済み）。それ以外のエラーは想定外の失敗（同じくロールバック済み）で、本文を共有してください。
--    外部への副作用: offers には書き込まない。anonymous_reviews に本 migration 以外のトリガーがある場合は中止する（通知等の副作用を避けるため）。
--
-- 実行前に migration 20261225000000_review_moderation_3axis.sql と 20261225010000_review_moderation_self_republish.sql（営業本人の再公開・restore_display 廃止）が dev に適用済みであること。
--   2026-12-25 の仕様変更で B-08・B-14・B-17・B-18 の内容と期待値を変更した（旧: 再公開は不可・運営が代理で公開に戻す）。初回の B（35/35 PASS）は旧仕様の結果で、履歴として残す。
--   変更後は B 全体を再実行する（A・C・D・F は再実行不要）。

-- ============================================================
-- A. 構造・権限（読み取り専用）
-- ============================================================
SELECT check_id, result, detail FROM (
  -- A-01 status と3軸の不一致（期待: 0）
  SELECT 'A-01' AS check_id,
         CASE WHEN count(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS result,
         'status と3軸の不一致 = ' || count(*) AS detail
  FROM public.anonymous_reviews
  WHERE status IS DISTINCT FROM (
    CASE WHEN review_state = 'superseded' THEN 'superseded'
         WHEN display_state = 'visible' AND moderation_state = 'none' THEN 'visible'
         ELSE 'hidden' END)

  UNION ALL
  -- A-02 トリガー2件
  SELECT 'A-02',
         CASE WHEN count(*) = 2 THEN 'PASS' ELSE 'FAIL' END,
         'sync / record トリガー = ' || count(*)
  FROM pg_trigger
  WHERE tgrelid = 'public.anonymous_reviews'::regclass
    AND tgname IN ('sync_anonymous_review_status', 'record_review_state_change')

  UNION ALL
  -- A-03 authenticated / anon に書き込み権限がない
  SELECT 'A-03',
         CASE WHEN NOT has_table_privilege('authenticated', 'public.anonymous_reviews', 'INSERT')
               AND NOT has_table_privilege('authenticated', 'public.anonymous_reviews', 'UPDATE')
               AND NOT has_table_privilege('authenticated', 'public.anonymous_reviews', 'DELETE')
               AND NOT has_any_column_privilege('authenticated', 'public.anonymous_reviews', 'UPDATE')
               AND NOT has_any_column_privilege('authenticated', 'public.anonymous_reviews', 'INSERT')
               AND NOT has_table_privilege('anon', 'public.anonymous_reviews', 'INSERT')
               AND NOT has_any_column_privilege('anon', 'public.anonymous_reviews', 'UPDATE')
              THEN 'PASS' ELSE 'FAIL' END,
         'anonymous_reviews の書き込み権限（anon / authenticated）'

  UNION ALL
  -- A-04 3軸列は authenticated に SELECT 不可（投稿者本人に判断が伝わらない）
  SELECT 'A-04',
         CASE WHEN NOT has_column_privilege('authenticated', 'public.anonymous_reviews', 'display_state', 'SELECT')
               AND NOT has_column_privilege('authenticated', 'public.anonymous_reviews', 'moderation_state', 'SELECT')
               AND NOT has_column_privilege('authenticated', 'public.anonymous_reviews', 'review_state', 'SELECT')
              THEN 'PASS' ELSE 'FAIL' END,
         '3軸列の authenticated SELECT なし'

  UNION ALL
  -- A-05 秘匿列の SELECT 権限が広がっていない（期待: email_hash / user_id / ip_address / qr_token は authenticated 不可）
  SELECT 'A-05',
         CASE WHEN NOT has_column_privilege('authenticated', 'public.anonymous_reviews', 'email_hash', 'SELECT')
               AND NOT has_column_privilege('authenticated', 'public.anonymous_reviews', 'user_id', 'SELECT')
               AND NOT has_column_privilege('authenticated', 'public.anonymous_reviews', 'ip_address', 'SELECT')
              THEN 'PASS' ELSE 'FAIL' END,
         '秘匿列（email_hash / user_id / ip_address）の authenticated SELECT なし'

  UNION ALL
  -- A-06 履歴テーブルは anon / authenticated / service_role から参照不可、RLS 有効
  SELECT 'A-06',
         CASE WHEN NOT has_table_privilege('authenticated', 'public.review_moderation_logs', 'SELECT')
               AND NOT has_table_privilege('anon', 'public.review_moderation_logs', 'SELECT')
               AND NOT has_table_privilege('service_role', 'public.review_moderation_logs', 'SELECT')
               AND (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.review_moderation_logs'::regclass)
              THEN 'PASS' ELSE 'FAIL' END,
         'review_moderation_logs の権限・RLS'

  UNION ALL
  -- A-07 関数の EXECUTE 権限
  SELECT 'A-07',
         CASE WHEN has_function_privilege('authenticated', 'public.salesperson_set_review_display(uuid, text)', 'EXECUTE')
               AND NOT has_function_privilege('anon', 'public.salesperson_set_review_display(uuid, text)', 'EXECUTE')
               AND has_function_privilege('authenticated', 'public.admin_moderate_review(uuid, text, text)', 'EXECUTE')
               AND NOT has_function_privilege('anon', 'public.admin_moderate_review(uuid, text, text)', 'EXECUTE')
               AND has_function_privilege('authenticated', 'public.get_my_salesperson_reviews()', 'EXECUTE')
               AND NOT has_function_privilege('anon', 'public.get_my_salesperson_reviews()', 'EXECUTE')
               AND has_function_privilege('authenticated', 'public.admin_get_review_states()', 'EXECUTE')
               AND NOT has_function_privilege('anon', 'public.admin_get_review_states()', 'EXECUTE')
               AND has_function_privilege('authenticated', 'public.is_salesperson_review_restricted(uuid)', 'EXECUTE')
               AND has_function_privilege('service_role', 'public.is_salesperson_review_restricted(uuid)', 'EXECUTE')
               AND NOT has_function_privilege('anon', 'public.is_salesperson_review_restricted(uuid)', 'EXECUTE')
               AND has_function_privilege('anon', 'public.get_salesperson_review_summary(uuid)', 'EXECUTE')
               AND has_function_privilege('authenticated', 'public.get_salesperson_review_summary(uuid)', 'EXECUTE')
               AND NOT has_function_privilege('anon', 'public.sync_anonymous_review_status()', 'EXECUTE')
               AND NOT has_function_privilege('authenticated', 'public.record_review_state_change()', 'EXECUTE')
              THEN 'PASS' ELSE 'FAIL' END,
         '新しい関数の EXECUTE 権限（anon は集計のみ）'

  UNION ALL
  -- A-08 SECURITY DEFINER 関数の search_path 固定
  SELECT 'A-08',
         CASE WHEN count(*) FILTER (WHERE p.proconfig IS NULL
                                     OR NOT EXISTS (SELECT 1 FROM unnest(p.proconfig) c WHERE c LIKE 'search_path=%')) = 0
               AND count(*) = 7
              THEN 'PASS' ELSE 'FAIL' END,
         'SECURITY DEFINER 7関数の search_path 固定（件数 = ' || count(*) || '）'
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.prosecdef
    AND p.proname IN ('record_review_state_change', 'salesperson_set_review_display', 'admin_moderate_review',
                      'get_my_salesperson_reviews', 'is_salesperson_review_restricted',
                      'get_salesperson_review_summary', 'admin_get_review_states')

  UNION ALL
  -- A-10 列単位の書き込み権限が残っていない（dev で適用前に authenticated の UPDATE (status) を確認済み。期待: 0）
  SELECT 'A-10',
         CASE WHEN count(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
         '列単位の INSERT / UPDATE 権限（anon / authenticated / PUBLIC）= ' || count(*)
         || coalesce('（' || string_agg(grantee || ':' || privilege_type || '(' || column_name || ')', ', ') || '）', '')
  FROM information_schema.column_privileges
  WHERE table_schema = 'public' AND table_name = 'anonymous_reviews'
    AND grantee IN ('anon', 'authenticated', 'PUBLIC')
    AND privilege_type IN ('INSERT', 'UPDATE')

  UNION ALL
  -- A-11 旧集計関数は外部（anon / authenticated）から実行できない（関数は残す）
  SELECT 'A-11',
         CASE WHEN to_regprocedure('public.get_salesperson_review_stats(uuid)') IS NULL THEN 'INFO'
              WHEN NOT has_function_privilege('anon', 'public.get_salesperson_review_stats(uuid)', 'EXECUTE')
               AND NOT has_function_privilege('authenticated', 'public.get_salesperson_review_stats(uuid)', 'EXECUTE')
              THEN 'PASS' ELSE 'FAIL' END,
         CASE WHEN to_regprocedure('public.get_salesperson_review_stats(uuid)') IS NULL
              THEN '旧集計関数なし' ELSE '旧集計関数 get_salesperson_review_stats の anon / authenticated EXECUTE なし（関数は存在）' END

  UNION ALL
  -- A-09 既存の公開中口コミが維持されている（参考: 件数を表示）
  SELECT 'A-09', 'INFO',
         'visible/none/active = ' || count(*) FILTER (WHERE display_state = 'visible' AND moderation_state = 'none' AND review_state = 'active')
         || ', unconfirmed(有効) = ' || count(*) FILTER (WHERE display_state = 'unconfirmed' AND moderation_state = 'none' AND review_state = 'active')
         || ', superseded = ' || count(*) FILTER (WHERE review_state = 'superseded')
         || ', violation = ' || count(*) FILTER (WHERE moderation_state = 'violation')
  FROM public.anonymous_reviews
) r
ORDER BY check_id;


-- ============================================================
-- B. 状態遷移・認可・集計・未確認制限（すべて取り消される）
-- ============================================================
-- 注: SQL Editor は session_user = postgres のため、履歴の actor_user_id は NULL になる（PostgREST 経由では記録される）。
DO $$
DECLARE
  v_sp_a uuid; v_user_a uuid; v_sp_b uuid; v_user_b uuid;
  v_review uuid; v_review2 uuid;
  v_row record;
  v_err text;
  v_json jsonb;
  v_base_unconfirmed int;
  v_total_before int;
  v_n int;
  v_bool boolean;
  v_res text := '';
  v_pass int := 0;
  v_fail int := 0;
  v_admin_claims text := json_build_object('sub', gen_random_uuid(), 'role', 'authenticated',
                                           'email', 'reimagining.home.lab@gmail.com')::text;
  v_claims_a text;
  v_claims_b text;
  v_qr uuid;
  v_hash text := 'verify_' || md5(random()::text);
  v_qr_review1 uuid;
  v_qr_review2 uuid;
  v_sp_z uuid; v_user_z uuid; v_claims_z text; v_review_z uuid;
  v_triggers text;
BEGIN
  -- 本 migration 以外のトリガーがあれば中止（INSERT・UPDATE で外部への副作用が起きる可能性を排除する）
  SELECT string_agg(tgname, ', ') INTO v_triggers
  FROM pg_trigger
  WHERE tgrelid = 'public.anonymous_reviews'::regclass AND NOT tgisinternal
    AND tgname NOT IN ('sync_anonymous_review_status', 'record_review_state_change');
  IF v_triggers IS NOT NULL THEN
    RAISE EXCEPTION 'VERIFY_ABORT anonymous_reviews に確認していないトリガーがあります: %（内容を確認してから実行してください）', v_triggers;
  END IF;

  SELECT id, user_id, qr_token INTO v_sp_a, v_user_a, v_qr
  FROM public.salesperson_profiles
  WHERE user_id IS NOT NULL AND qr_token IS NOT NULL AND status IN ('pending', 'active', 'admin_hidden')
  ORDER BY created_at LIMIT 1;
  IF v_sp_a IS NULL THEN
    RAISE EXCEPTION 'VERIFY_ABORT QR トークンを持ち QR 受付中の営業プロフィールが必要です';
  END IF;
  SELECT id, user_id INTO v_sp_b, v_user_b
  FROM public.salesperson_profiles WHERE user_id IS NOT NULL AND id <> v_sp_a ORDER BY created_at LIMIT 1;
  IF v_sp_b IS NULL THEN
    RAISE EXCEPTION 'VERIFY_ABORT user_id を持つ営業プロフィールが2件以上必要です';
  END IF;
  v_claims_a := json_build_object('sub', v_user_a, 'role', 'authenticated', 'email', 'verify-a@example.invalid')::text;
  v_claims_b := json_build_object('sub', v_user_b, 'role', 'authenticated', 'email', 'verify-b@example.invalid')::text;

  SELECT count(*) INTO v_base_unconfirmed FROM public.anonymous_reviews
  WHERE salesperson_id = v_sp_a AND display_state = 'unconfirmed' AND moderation_state = 'none' AND review_state = 'active';

  -- 投稿関数と同じ形の INSERT（status = 'visible' を指定）
  INSERT INTO public.anonymous_reviews (salesperson_id, phase, rating, content, status, source, ip_address)
  VALUES (v_sp_a, 'pre_contract', 4, '[検証用] 取り消される口コミ', 'visible', 'authenticated_user', 'authenticated_user')
  RETURNING id INTO v_review;

  -- B-01 新しい口コミは未確認で始まり、status は hidden
  SELECT * INTO v_row FROM public.anonymous_reviews WHERE id = v_review;
  IF v_row.display_state = 'unconfirmed' AND v_row.moderation_state = 'none' AND v_row.review_state = 'active' AND v_row.status = 'hidden'
  THEN v_pass := v_pass + 1; v_res := v_res || ' B01:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B01:FAIL'; END IF;

  -- B-02 未確認制限が有効
  IF public.is_salesperson_review_restricted(v_sp_a)
  THEN v_pass := v_pass + 1; v_res := v_res || ' B02:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B02:FAIL'; END IF;

  -- B-03 営業本人の集計: 未確認を総数に含め、評価には含めない
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', v_claims_a, true);
  v_json := public.get_salesperson_review_summary(v_sp_a);
  EXECUTE 'RESET ROLE';
  IF v_json IS NOT NULL AND (v_json->>'unconfirmed_count')::int = v_base_unconfirmed + 1
     AND (v_json->>'is_restricted')::boolean
     AND (v_json->>'total_count')::int = (v_json->>'visible_count')::int + (v_json->>'concealed_count')::int + (v_json->>'unconfirmed_count')::int
  THEN v_pass := v_pass + 1; v_res := v_res || ' B03:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B03:FAIL'; END IF;
  v_total_before := (v_json->>'total_count')::int;

  -- B-04 他の営業は操作できない（存在しない扱い）
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', v_claims_b, true);
  v_err := NULL;
  BEGIN
    PERFORM public.salesperson_set_review_display(v_review, 'concealed');
  EXCEPTION WHEN OTHERS THEN v_err := SQLERRM;
  END;
  EXECUTE 'RESET ROLE';
  IF v_err = 'review_not_found'
  THEN v_pass := v_pass + 1; v_res := v_res || ' B04:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B04:FAIL(' || coalesce(v_err, 'no error') || ')'; END IF;

  -- B-05 営業本人: unconfirmed → visible
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', v_claims_a, true);
  v_err := NULL;
  BEGIN
    PERFORM public.salesperson_set_review_display(v_review, 'visible');
  EXCEPTION WHEN OTHERS THEN v_err := SQLERRM;
  END;
  EXECUTE 'RESET ROLE';
  SELECT * INTO v_row FROM public.anonymous_reviews WHERE id = v_review;
  IF v_err IS NULL AND v_row.display_state = 'visible' AND v_row.status = 'visible'
  THEN v_pass := v_pass + 1; v_res := v_res || ' B05:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B05:FAIL(' || coalesce(v_err, v_row.status) || ')'; END IF;

  -- B-06 確認後、未確認制限は他の未確認がなければ解除
  v_bool := public.is_salesperson_review_restricted(v_sp_a);
  IF v_bool = (v_base_unconfirmed > 0)
  THEN v_pass := v_pass + 1; v_res := v_res || ' B06:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B06:FAIL'; END IF;

  -- B-07 営業本人: visible → concealed（理由不要）
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', v_claims_a, true);
  v_err := NULL;
  BEGIN
    PERFORM public.salesperson_set_review_display(v_review, 'concealed');
  EXCEPTION WHEN OTHERS THEN v_err := SQLERRM;
  END;
  v_json := public.get_salesperson_review_summary(v_sp_a);
  EXECUTE 'RESET ROLE';
  SELECT * INTO v_row FROM public.anonymous_reviews WHERE id = v_review;
  IF v_err IS NULL AND v_row.display_state = 'concealed' AND v_row.status = 'hidden'
     AND (v_json->>'total_count')::int = v_total_before
  THEN v_pass := v_pass + 1; v_res := v_res || ' B07:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B07:FAIL(' || coalesce(v_err, v_row.display_state) || ')'; END IF;

  -- B-08 営業本人: concealed → visible（再公開。仕様変更 2026-12-25）。本文・評価は不変、集計の総数は不変、再度 concealed にも戻せる
  --      同じ状態への変更（visible → visible）は拒否される。anonymous_reviews の読み取りは RESET ROLE（postgres）で行う
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', v_claims_a, true);
  v_err := NULL;
  BEGIN
    PERFORM public.salesperson_set_review_display(v_review, 'visible');
  EXCEPTION WHEN OTHERS THEN v_err := SQLERRM;
  END;
  v_json := public.get_salesperson_review_summary(v_sp_a);
  EXECUTE 'RESET ROLE';
  SELECT * INTO v_row FROM public.anonymous_reviews WHERE id = v_review;
  IF v_err IS NULL AND v_row.display_state = 'visible' AND v_row.status = 'visible'
     AND v_row.rating = 4 AND v_row.content = '[検証用] 取り消される口コミ'
     AND (v_json->>'total_count')::int = v_total_before
  THEN
    EXECUTE 'SET LOCAL ROLE authenticated';
    v_err := NULL;
    BEGIN
      PERFORM public.salesperson_set_review_display(v_review, 'visible');
    EXCEPTION WHEN OTHERS THEN v_err := SQLERRM;
    END;
    EXECUTE 'RESET ROLE';
    IF v_err = 'transition_not_allowed' THEN
      EXECUTE 'SET LOCAL ROLE authenticated';
      v_err := NULL;
      BEGIN
        PERFORM public.salesperson_set_review_display(v_review, 'concealed');
      EXCEPTION WHEN OTHERS THEN v_err := SQLERRM;
      END;
      EXECUTE 'RESET ROLE';
      SELECT * INTO v_row FROM public.anonymous_reviews WHERE id = v_review;
      IF v_err IS NULL AND v_row.display_state = 'concealed'
      THEN v_pass := v_pass + 1; v_res := v_res || ' B08:PASS';
      ELSE v_fail := v_fail + 1; v_res := v_res || ' B08:FAIL(re-conceal ' || coalesce(v_err, v_row.display_state) || ')'; END IF;
    ELSE
      v_fail := v_fail + 1; v_res := v_res || ' B08:FAIL(same-state ' || coalesce(v_err, 'no error') || ')';
    END IF;
  ELSE
    v_fail := v_fail + 1; v_res := v_res || ' B08:FAIL(republish ' || coalesce(v_err, v_row.display_state) || ')';
  END IF;

  -- B-09 営業は運営操作を実行できない
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', v_claims_a, true);
  v_err := NULL;
  BEGIN
    PERFORM public.admin_moderate_review(v_review, 'violate', '検証');
  EXCEPTION WHEN OTHERS THEN v_err := SQLERRM;
  END;
  EXECUTE 'RESET ROLE';
  IF v_err = 'admin_only'
  THEN v_pass := v_pass + 1; v_res := v_res || ' B09:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B09:FAIL(' || coalesce(v_err, 'no error') || ')'; END IF;

  -- B-10 運営: 理由なしは不可
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', v_admin_claims, true);
  v_err := NULL;
  BEGIN
    PERFORM public.admin_moderate_review(v_review, 'violate', '   ');
  EXCEPTION WHEN OTHERS THEN v_err := SQLERRM;
  END;
  EXECUTE 'RESET ROLE';
  IF v_err = 'reason_required'
  THEN v_pass := v_pass + 1; v_res := v_res || ' B10:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B10:FAIL(' || coalesce(v_err, 'no error') || ')'; END IF;

  -- B-11 運営: 非表示（violation）。display_state は変わらない
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', v_admin_claims, true);
  v_err := NULL;
  BEGIN
    PERFORM public.admin_moderate_review(v_review, 'violate', '[検証] 第三者の個人情報を含むため');
  EXCEPTION WHEN OTHERS THEN v_err := SQLERRM;
  END;
  EXECUTE 'RESET ROLE';
  SELECT * INTO v_row FROM public.anonymous_reviews WHERE id = v_review;
  IF v_err IS NULL AND v_row.moderation_state = 'violation' AND v_row.display_state = 'concealed' AND v_row.status = 'hidden'
  THEN v_pass := v_pass + 1; v_res := v_res || ' B11:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B11:FAIL(' || coalesce(v_err, v_row.moderation_state) || ')'; END IF;

  -- B-12 運営非表示は総数・評価から除外
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', v_claims_a, true);
  v_json := public.get_salesperson_review_summary(v_sp_a);
  EXECUTE 'RESET ROLE';
  IF (v_json->>'total_count')::int = v_total_before - 1
  THEN v_pass := v_pass + 1; v_res := v_res || ' B12:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B12:FAIL'; END IF;

  -- B-13 営業は運営非表示中の口コミを操作できない
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', v_claims_a, true);
  v_err := NULL;
  BEGIN
    PERFORM public.salesperson_set_review_display(v_review, 'concealed');
  EXCEPTION WHEN OTHERS THEN v_err := SQLERRM;
  END;
  EXECUTE 'RESET ROLE';
  IF v_err = 'admin_moderated'
  THEN v_pass := v_pass + 1; v_res := v_res || ' B13:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B13:FAIL(' || coalesce(v_err, 'no error') || ')'; END IF;

  -- B-14 営業ダッシュボード: 運営非表示の理由・日時・履歴を返す。秘匿列は返さない
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', v_claims_a, true);
  SELECT * INTO v_row FROM public.get_my_salesperson_reviews() WHERE id = v_review;
  EXECUTE 'RESET ROLE';
  IF v_row.moderation_reason = '[検証] 第三者の個人情報を含むため' AND v_row.moderated_at IS NOT NULL
     AND jsonb_array_length(v_row.history) = 5 AND v_row.content = '[検証用] 取り消される口コミ' AND v_row.rating = 4
  THEN v_pass := v_pass + 1; v_res := v_res || ' B14:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B14:FAIL'; END IF;

  -- B-15 他の営業のダッシュボードには出ない
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', v_claims_b, true);
  SELECT count(*) INTO v_n FROM public.get_my_salesperson_reviews() WHERE id = v_review;
  EXECUTE 'RESET ROLE';
  IF v_n = 0
  THEN v_pass := v_pass + 1; v_res := v_res || ' B15:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B15:FAIL'; END IF;

  -- B-16 運営: 解除（clear）。display_state は concealed のまま
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', v_admin_claims, true);
  v_err := NULL;
  BEGIN
    PERFORM public.admin_moderate_review(v_review, 'clear', '[検証] 再確認の結果、問題なし');
  EXCEPTION WHEN OTHERS THEN v_err := SQLERRM;
  END;
  EXECUTE 'RESET ROLE';
  SELECT * INTO v_row FROM public.anonymous_reviews WHERE id = v_review;
  IF v_err IS NULL AND v_row.moderation_state = 'none' AND v_row.display_state = 'concealed'
  THEN v_pass := v_pass + 1; v_res := v_res || ' B16:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B16:FAIL(' || coalesce(v_err, v_row.display_state) || ')'; END IF;

  -- B-17 運営による代理再公開（restore_display）は廃止: invalid_action で拒否され、状態は変わらない。
  --      そのうえで解除後（運営の措置なし）は営業本人が再公開できる（concealed → visible）
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', v_admin_claims, true);
  v_err := NULL;
  BEGIN
    PERFORM public.admin_moderate_review(v_review, 'restore_display', '[検証] 営業担当者の依頼');
  EXCEPTION WHEN OTHERS THEN v_err := SQLERRM;
  END;
  EXECUTE 'RESET ROLE';
  SELECT * INTO v_row FROM public.anonymous_reviews WHERE id = v_review;
  IF v_err = 'invalid_action' AND v_row.display_state = 'concealed' THEN
    EXECUTE 'SET LOCAL ROLE authenticated';
    PERFORM set_config('request.jwt.claims', v_claims_a, true);
    v_err := NULL;
    BEGIN
      PERFORM public.salesperson_set_review_display(v_review, 'visible');
    EXCEPTION WHEN OTHERS THEN v_err := SQLERRM;
    END;
    EXECUTE 'RESET ROLE';
    SELECT * INTO v_row FROM public.anonymous_reviews WHERE id = v_review;
    IF v_err IS NULL AND v_row.display_state = 'visible' AND v_row.status = 'visible' AND v_row.moderation_state = 'none'
    THEN v_pass := v_pass + 1; v_res := v_res || ' B17:PASS';
    ELSE v_fail := v_fail + 1; v_res := v_res || ' B17:FAIL(republish ' || coalesce(v_err, v_row.display_state) || ')'; END IF;
  ELSE
    v_fail := v_fail + 1; v_res := v_res || ' B17:FAIL(admin ' || coalesce(v_err, 'no error') || ')';
  END IF;

  -- B-18 履歴: 7件（営業5: 公開・非表示・再公開・再非表示・解除後の再公開／運営2: 非表示・解除）、運営は理由あり、運営の restore_display の記録なし、本文・評価は不変
  SELECT count(*) INTO v_n FROM public.review_moderation_logs WHERE review_id = v_review;
  IF v_n = 7
     AND (SELECT count(*) FROM public.review_moderation_logs WHERE review_id = v_review AND actor_role = 'salesperson' AND action = 'salesperson_set_display') = 5
     AND (SELECT count(*) FROM public.review_moderation_logs WHERE review_id = v_review AND actor_role = 'admin' AND reason IS NOT NULL) = 2
     AND NOT EXISTS (SELECT 1 FROM public.review_moderation_logs WHERE review_id = v_review AND action = 'admin_restore_display')
     AND (SELECT count(*) FROM public.anonymous_reviews WHERE id = v_review AND rating = 4 AND content = '[検証用] 取り消される口コミ') = 1
  THEN v_pass := v_pass + 1; v_res := v_res || ' B18:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B18:FAIL(' || v_n || ')'; END IF;

  -- B-19 authenticated の直接 UPDATE は不可
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', v_admin_claims, true);
  v_err := NULL;
  BEGIN
    UPDATE public.anonymous_reviews SET status = 'hidden' WHERE id = v_review;
  EXCEPTION WHEN OTHERS THEN v_err := SQLSTATE;
  END;
  EXECUTE 'RESET ROLE';
  IF v_err = '42501'
  THEN v_pass := v_pass + 1; v_res := v_res || ' B19:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B19:FAIL(' || coalesce(v_err, 'no error') || ')'; END IF;

  -- B-20 信頼ロールでも status の直接変更（superseded 以外）は不可
  v_err := NULL;
  BEGIN
    UPDATE public.anonymous_reviews SET status = 'hidden' WHERE id = v_review;
  EXCEPTION WHEN OTHERS THEN v_err := SQLSTATE;
  END;
  IF v_err = '42501'
  THEN v_pass := v_pass + 1; v_res := v_res || ' B20:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B20:FAIL(' || coalesce(v_err, 'no error') || ')'; END IF;

  -- B-21 履歴は追記専用（UPDATE 不可）
  v_err := NULL;
  BEGIN
    UPDATE public.review_moderation_logs SET reason = 'x' WHERE review_id = v_review;
  EXCEPTION WHEN OTHERS THEN v_err := SQLSTATE;
  END;
  IF v_err = '42501'
  THEN v_pass := v_pass + 1; v_res := v_res || ' B21:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B21:FAIL(' || coalesce(v_err, 'no error') || ')'; END IF;

  -- B-22 投稿関数の再投稿処理（status = 'superseded'）は review_state に写り、system_supersede が記録される
  UPDATE public.anonymous_reviews SET status = 'superseded'
  WHERE id = v_review AND status != 'superseded';
  SELECT * INTO v_row FROM public.anonymous_reviews WHERE id = v_review;
  IF v_row.review_state = 'superseded' AND v_row.status = 'superseded' AND v_row.display_state = 'visible'
     AND EXISTS (SELECT 1 FROM public.review_moderation_logs WHERE review_id = v_review AND action = 'system_supersede' AND actor_role = 'system')
  THEN v_pass := v_pass + 1; v_res := v_res || ' B22:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B22:FAIL'; END IF;

  -- B-23 置き換え済みは営業・運営とも操作不可、ダッシュボードに出ない
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', v_claims_a, true);
  v_err := NULL;
  BEGIN
    PERFORM public.salesperson_set_review_display(v_review, 'concealed');
  EXCEPTION WHEN OTHERS THEN v_err := SQLERRM;
  END;
  SELECT count(*) INTO v_n FROM public.get_my_salesperson_reviews() WHERE id = v_review;
  EXECUTE 'RESET ROLE';
  IF v_err = 'review_superseded' AND v_n = 0
  THEN v_pass := v_pass + 1; v_res := v_res || ' B23:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B23:FAIL(' || coalesce(v_err, 'no error') || ')'; END IF;

  -- B-24 置き換え済みを有効に戻せない（信頼ロールでも）
  v_err := NULL;
  BEGIN
    UPDATE public.anonymous_reviews SET review_state = 'active' WHERE id = v_review;
  EXCEPTION WHEN OTHERS THEN v_err := SQLSTATE;
  END;
  IF v_err = '42501'
  THEN v_pass := v_pass + 1; v_res := v_res || ' B24:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B24:FAIL(' || coalesce(v_err, 'no error') || ')'; END IF;

  -- B-25 anon は営業・運営・判定関数を実行できず、集計のみ実行できる
  EXECUTE 'SET LOCAL ROLE anon';
  PERFORM set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  v_n := 0;
  BEGIN PERFORM public.salesperson_set_review_display(v_review, 'concealed'); EXCEPTION WHEN insufficient_privilege THEN v_n := v_n + 1; END;
  BEGIN PERFORM public.admin_moderate_review(v_review, 'violate', 'x'); EXCEPTION WHEN insufficient_privilege THEN v_n := v_n + 1; END;
  BEGIN PERFORM public.is_salesperson_review_restricted(v_sp_a); EXCEPTION WHEN insufficient_privilege THEN v_n := v_n + 1; END;
  BEGIN PERFORM * FROM public.admin_get_review_states(); EXCEPTION WHEN insufficient_privilege THEN v_n := v_n + 1; END;
  BEGIN PERFORM * FROM public.get_my_salesperson_reviews(); EXCEPTION WHEN insufficient_privilege THEN v_n := v_n + 1; END;
  v_err := NULL;
  BEGIN PERFORM public.get_salesperson_review_summary(v_sp_a); EXCEPTION WHEN OTHERS THEN v_err := SQLERRM; END;
  EXECUTE 'RESET ROLE';
  IF v_n = 5 AND v_err IS NULL
  THEN v_pass := v_pass + 1; v_res := v_res || ' B25:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B25:FAIL(' || v_n || ',' || coalesce(v_err, '-') || ')'; END IF;

  -- B-26 authenticated は履歴テーブルを直接参照できない
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', v_admin_claims, true);
  v_err := NULL;
  BEGIN
    PERFORM count(*) FROM public.review_moderation_logs;
  EXCEPTION WHEN OTHERS THEN v_err := SQLSTATE;
  END;
  EXECUTE 'RESET ROLE';
  IF v_err = '42501'
  THEN v_pass := v_pass + 1; v_res := v_res || ' B26:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B26:FAIL(' || coalesce(v_err, 'no error') || ')'; END IF;

  -- B-27 管理画面用の一覧: 運営は取得でき、営業は不可
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', v_admin_claims, true);
  SELECT count(*) INTO v_n FROM public.admin_get_review_states() WHERE id = v_review;
  PERFORM set_config('request.jwt.claims', v_claims_a, true);
  v_err := NULL;
  BEGIN PERFORM * FROM public.admin_get_review_states(); EXCEPTION WHEN OTHERS THEN v_err := SQLERRM; END;
  EXECUTE 'RESET ROLE';
  IF v_n = 1 AND v_err = 'admin_only'
  THEN v_pass := v_pass + 1; v_res := v_res || ' B27:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B27:FAIL'; END IF;

  -- B-28 未確認→非表示（unconfirmed → concealed）も可能で、評価の集計に入る
  INSERT INTO public.anonymous_reviews (salesperson_id, phase, rating, content, status, source, ip_address)
  VALUES (v_sp_a, 'after_start', 2, '[検証用] 取り消される口コミ2', 'visible', 'authenticated_user', 'authenticated_user')
  RETURNING id INTO v_review2;
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', v_claims_a, true);
  v_json := public.get_salesperson_review_summary(v_sp_a);
  v_n := (v_json->>'rated_count')::int;
  v_err := NULL;
  BEGIN
    PERFORM public.salesperson_set_review_display(v_review2, 'concealed');
  EXCEPTION WHEN OTHERS THEN v_err := SQLERRM;
  END;
  v_json := public.get_salesperson_review_summary(v_sp_a);
  EXECUTE 'RESET ROLE';
  IF v_err IS NULL AND (v_json->>'rated_count')::int = v_n + 1
  THEN v_pass := v_pass + 1; v_res := v_res || ' B28:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B28:FAIL(' || coalesce(v_err, '-') || ')'; END IF;

  -- B-29 運営非表示中の未確認は未確認制限の対象外
  UPDATE public.anonymous_reviews SET display_state = 'unconfirmed' WHERE id = v_review2;  -- 信頼ロールで状態を用意（履歴は direct_change）
  PERFORM set_config('eraberu.review_action', '', true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', v_admin_claims, true);
  PERFORM public.admin_moderate_review(v_review2, 'violate', '[検証] 制限対象外の確認');
  EXECUTE 'RESET ROLE';
  v_bool := public.is_salesperson_review_restricted(v_sp_a);
  IF v_bool = (v_base_unconfirmed > 0)
     AND EXISTS (SELECT 1 FROM public.review_moderation_logs WHERE review_id = v_review2 AND action = 'direct_change' AND actor_role = 'operator')
  THEN v_pass := v_pass + 1; v_res := v_res || ' B29:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B29:FAIL'; END IF;

  -- B-30 authenticated は3軸の列を直接読めない（投稿者本人の RLS でも判断が伝わらない）
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', v_claims_b, true);
  v_err := NULL;
  BEGIN
    PERFORM ar.display_state FROM public.anonymous_reviews ar LIMIT 1;
  EXCEPTION WHEN OTHERS THEN v_err := SQLSTATE;
  END;
  EXECUTE 'RESET ROLE';
  IF v_err = '42501'
  THEN v_pass := v_pass + 1; v_res := v_res || ' B30:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B30:FAIL(' || coalesce(v_err, 'no error') || ')'; END IF;

  -- B-31 営業でない利用者（投稿者など）には営業ダッシュボード用の一覧・履歴が返らない
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', json_build_object('sub', gen_random_uuid(), 'role', 'authenticated', 'email', 'verify-poster@example.invalid')::text, true);
  SELECT count(*) INTO v_n FROM public.get_my_salesperson_reviews();
  EXECUTE 'RESET ROLE';
  IF v_n = 0
  THEN v_pass := v_pass + 1; v_res := v_res || ' B31:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B31:FAIL(' || v_n || ')'; END IF;

  -- B-32 混在状態の集計が定義どおり（有効 = 措置なし・置き換えなし、評価 = 公開 + 営業非表示）
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', v_claims_a, true);
  v_json := public.get_salesperson_review_summary(v_sp_a);
  EXECUTE 'RESET ROLE';
  SELECT * INTO v_row FROM (
    SELECT
      count(*) FILTER (WHERE display_state = 'visible')     AS vis,
      count(*) FILTER (WHERE display_state = 'concealed')   AS con,
      count(*) FILTER (WHERE display_state = 'unconfirmed') AS unc,
      count(rating) FILTER (WHERE display_state IN ('visible', 'concealed')) AS rated,
      round(avg(rating) FILTER (WHERE display_state IN ('visible', 'concealed'))::numeric, 1) AS avg_r
    FROM public.anonymous_reviews
    WHERE salesperson_id = v_sp_a AND moderation_state = 'none' AND review_state = 'active'
  ) x;
  IF (v_json->>'visible_count')::int = v_row.vis AND (v_json->>'concealed_count')::int = v_row.con
     AND (v_json->>'unconfirmed_count')::int = v_row.unc AND (v_json->>'rated_count')::int = v_row.rated
     AND (v_json->>'avg_rating')::numeric IS NOT DISTINCT FROM v_row.avg_r
     AND (v_json->>'total_count')::int = v_row.vis + v_row.con + v_row.unc
  THEN v_pass := v_pass + 1; v_res := v_res || ' B32:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B32:FAIL(' || v_json::text || ')'; END IF;

  -- B-33 QR 投稿関数（service_role 専用・本番と同じ関数）で投稿すると未確認で始まる
  --   現行 API（/api/review/submit-email-verified）と同じく名前付き引数で p_user_id を渡し、9引数版に解決させる
  --   （位置指定の5引数では旧5引数版と9引数版（既定値あり）の両方が候補になり 42725 になる）。
  --   実行ロールも API と同じ service_role にする。p_user_id は実在の投稿者を使わないため NULL（ブランド指定なし）
  EXECUTE 'SET LOCAL ROLE service_role';
  PERFORM set_config('request.jwt.claims', json_build_object('role', 'service_role')::text, true);
  v_json := public.submit_email_verified_review(
    p_token => v_qr, p_rating => 5, p_content => '[検証用] QR投稿1'::text,
    p_email_hash => v_hash, p_phase => 'post_contract'::text, p_user_id => NULL::uuid);
  EXECUTE 'RESET ROLE';
  v_qr_review1 := (v_json->>'reviewId')::uuid;
  SELECT * INTO v_row FROM public.anonymous_reviews WHERE id = v_qr_review1;
  IF (v_json->>'success')::boolean AND v_row.display_state = 'unconfirmed' AND v_row.moderation_state = 'none'
     AND v_row.review_state = 'active' AND v_row.status = 'hidden' AND v_row.source = 'qr_email_verified'
  THEN v_pass := v_pass + 1; v_res := v_res || ' B33:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B33:FAIL(' || coalesce(v_json::text, '-') || ')'; END IF;

  -- B-34 同じメール・同じ段階で再投稿すると旧版は置き換え済み（system_supersede を記録）、新版は未確認
  --   ブランド指定ありの経路（API がブランドを送る場合と同じ3引数を追加。'unknown' はブランド名不要）
  EXECUTE 'SET LOCAL ROLE service_role';
  PERFORM set_config('request.jwt.claims', json_build_object('role', 'service_role')::text, true);
  v_json := public.submit_email_verified_review(
    p_token => v_qr, p_rating => 3, p_content => '[検証用] QR投稿2'::text,
    p_email_hash => v_hash, p_phase => 'post_contract'::text, p_user_id => NULL::uuid,
    p_review_brand_id => NULL::uuid, p_review_brand_name => NULL::text, p_review_brand_status => 'unknown'::text);
  EXECUTE 'RESET ROLE';
  v_qr_review2 := (v_json->>'reviewId')::uuid;
  SELECT * INTO v_row FROM public.anonymous_reviews WHERE id = v_qr_review1;
  IF (v_json->>'success')::boolean AND v_row.review_state = 'superseded' AND v_row.status = 'superseded'
     AND v_row.content = '[検証用] QR投稿1' AND v_row.rating = 5
     AND EXISTS (SELECT 1 FROM public.review_moderation_logs WHERE review_id = v_qr_review1 AND action = 'system_supersede')
     AND (SELECT display_state FROM public.anonymous_reviews WHERE id = v_qr_review2) = 'unconfirmed'
  THEN v_pass := v_pass + 1; v_res := v_res || ' B34:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B34:FAIL(' || coalesce(v_json::text, '-') || ')'; END IF;

  -- B-35 口コミ0件・評価0件・置き換えによる未確認制限の解除（有効な口コミのない営業で確認）
  SELECT sp.id, sp.user_id INTO v_sp_z, v_user_z
  FROM public.salesperson_profiles sp
  WHERE sp.user_id IS NOT NULL AND sp.id NOT IN (v_sp_a, v_sp_b)
    AND NOT EXISTS (SELECT 1 FROM public.anonymous_reviews ar
                    WHERE ar.salesperson_id = sp.id AND ar.moderation_state = 'none' AND ar.review_state = 'active')
  ORDER BY sp.created_at LIMIT 1;
  IF v_sp_z IS NULL THEN
    v_res := v_res || ' B35:N/A(有効な口コミのない営業がいない)';
  ELSE
    v_claims_z := json_build_object('sub', v_user_z, 'role', 'authenticated', 'email', 'verify-z@example.invalid')::text;
    EXECUTE 'SET LOCAL ROLE authenticated';
    PERFORM set_config('request.jwt.claims', v_claims_z, true);
    v_json := public.get_salesperson_review_summary(v_sp_z);
    EXECUTE 'RESET ROLE';
    v_bool := (v_json->>'total_count')::int = 0 AND v_json->'avg_rating' = 'null'::jsonb
              AND v_json->'visible_rate' = 'null'::jsonb AND NOT (v_json->>'is_restricted')::boolean;

    INSERT INTO public.anonymous_reviews (salesperson_id, phase, rating, content, status, source, ip_address)
    VALUES (v_sp_z, 'pre_contract', 1, '[検証用] 取り消される口コミ3', 'visible', 'authenticated_user', 'authenticated_user')
    RETURNING id INTO v_review_z;
    EXECUTE 'SET LOCAL ROLE authenticated';
    PERFORM set_config('request.jwt.claims', v_claims_z, true);
    v_json := public.get_salesperson_review_summary(v_sp_z);
    EXECUTE 'RESET ROLE';
    v_bool := v_bool AND (v_json->>'total_count')::int = 1 AND (v_json->>'rated_count')::int = 0
              AND v_json->'avg_rating' = 'null'::jsonb AND (v_json->>'unconfirmed_rate')::numeric = 100
              AND (v_json->>'is_restricted')::boolean AND public.is_salesperson_review_restricted(v_sp_z);

    UPDATE public.anonymous_reviews SET status = 'superseded' WHERE id = v_review_z AND status != 'superseded';
    v_bool := v_bool AND NOT public.is_salesperson_review_restricted(v_sp_z);
    IF v_bool
    THEN v_pass := v_pass + 1; v_res := v_res || ' B35:PASS'; ELSE v_fail := v_fail + 1; v_res := v_res || ' B35:FAIL(' || coalesce(v_json::text, '-') || ')'; END IF;
  END IF;

  -- 結果を表示し、例外ですべて取り消す
  RAISE EXCEPTION 'VERIFY_RESULT TOTAL=% PASS=% FAIL=% |%', v_pass + v_fail, v_pass, v_fail, v_res;
END;
$$;


-- ============================================================
-- C. B の実行後: テストデータが残っていないこと（読み取り専用。期待: すべて 0）
-- ============================================================
SELECT
  (SELECT count(*) FROM public.anonymous_reviews WHERE content LIKE '[検証用]%') AS test_reviews,
  (SELECT count(*) FROM public.anonymous_reviews WHERE email_hash LIKE 'verify\_%') AS test_qr_reviews,
  (SELECT count(*) FROM public.review_moderation_logs l
     WHERE NOT EXISTS (SELECT 1 FROM public.anonymous_reviews ar WHERE ar.id = l.review_id)) AS orphan_logs,
  (SELECT count(*) FROM public.review_moderation_logs WHERE reason LIKE '[検証]%') AS test_logs;

-- ============================================================
-- D. 旧集計関数 get_salesperson_review_stats と新集計の比較（読み取り専用・参考。SQL Editor の postgres で実行）
--   旧関数の定義（dev 確認済み）: total = visible + hidden。3軸適用後の hidden は未確認・営業非表示・運営非表示を含む。
--   migration で anon / authenticated の実行権限を剥奪済み（A-11）。ここでは値の違いを参考として確認する。
-- ============================================================
SELECT sp.id,
       public.get_salesperson_review_stats(sp.id) AS old_stats,
       public.get_salesperson_review_summary(sp.id) AS new_summary_as_postgres_public_only,
       (SELECT count(*) FROM public.anonymous_reviews ar WHERE ar.salesperson_id = sp.id AND ar.review_state = 'active') AS active_rows,
       (SELECT count(*) FROM public.anonymous_reviews ar WHERE ar.salesperson_id = sp.id AND ar.moderation_state = 'violation') AS violation_rows
FROM public.salesperson_profiles sp
ORDER BY sp.created_at;

-- ============================================================
-- E. ブラウザ検証の後: 履歴に操作主体が記録されていること（読み取り専用）
--   期待: PostgREST 経由（db_session_user = 'authenticator'）の営業・運営の操作は actor_user_id が NULL でない（missing_actor = 0）
-- ============================================================
SELECT action, actor_role, db_session_user,
       count(*) AS rows,
       count(*) FILTER (WHERE actor_user_id IS NULL) AS missing_actor,
       count(*) FILTER (WHERE actor_role = 'admin' AND (reason IS NULL OR btrim(reason) = '')) AS admin_without_reason,
       max(recorded_at) AS last_recorded
FROM public.review_moderation_logs
GROUP BY 1, 2, 3
ORDER BY 1, 2, 3;

-- ============================================================
-- F. pending 営業の本人による集計の取得（読み取り専用。SQL Editor で実行。2026-12-25 追加）
--   期待: 結果の本文が「VERIFY_F」で始まり、own_pending が非 NULL（本人は取得できる）、
--         other_user と anon が NULL（他の営業・匿名には返らない）
--   D の new_summary が pending で NULL だったのは、SQL Editor（auth.uid なし）の実行のため。本人が呼べば返ることを確認する
-- ============================================================
DO $$
DECLARE
  v_sp uuid; v_user uuid; v_other uuid;
  v_own jsonb; v_oth jsonb; v_anon jsonb;
BEGIN
  SELECT id, user_id INTO v_sp, v_user
  FROM public.salesperson_profiles WHERE status = 'pending' AND user_id IS NOT NULL ORDER BY created_at LIMIT 1;
  IF v_sp IS NULL THEN RAISE EXCEPTION 'VERIFY_F_ABORT pending の営業（user_id あり）がいません'; END IF;
  SELECT user_id INTO v_other FROM public.salesperson_profiles WHERE user_id IS NOT NULL AND id <> v_sp ORDER BY created_at LIMIT 1;

  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_user, 'role', 'authenticated')::text, true);
  v_own := public.get_salesperson_review_summary(v_sp);
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_other, 'role', 'authenticated')::text, true);
  v_oth := public.get_salesperson_review_summary(v_sp);
  EXECUTE 'RESET ROLE';
  EXECUTE 'SET LOCAL ROLE anon';
  PERFORM set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  v_anon := public.get_salesperson_review_summary(v_sp);
  EXECUTE 'RESET ROLE';

  RAISE EXCEPTION 'VERIFY_F result=% | own_pending=% | other_user=% | anon=%',
    CASE WHEN v_own IS NOT NULL AND v_oth IS NULL AND v_anon IS NULL THEN 'PASS' ELSE 'FAIL' END,
    coalesce(v_own::text, 'NULL'), coalesce(v_oth::text, 'NULL'), coalesce(v_anon::text, 'NULL');
END;
$$;

-- P1-10-3-3 STEP5-2-3 適用後確認（dev の SQL Editor で実行する）
--
-- Part A と Part B は別々に実行する（それぞれ全体を選択して1回で実行）。
-- 氏名・メールアドレス・口コミ本文・トークン・ハッシュは出力しない。

-- ############################################################
-- Part A 構造・権限・baseline の確認（読み取り専用）
-- ############################################################
SELECT * FROM (

-- A-01 追加列
-- 期待値: affiliation_status text NOT NULL DEFAULT 'affiliated'・application_fc_type text NULL・company_name NULL 可
SELECT 'A-01' AS check_id, '追加列と company_name' AS title,
  (SELECT jsonb_agg(jsonb_build_object('column', column_name, 'type', data_type,
                                       'nullable', is_nullable, 'default', column_default) ORDER BY column_name)
     FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'salesperson_profiles'
      AND column_name IN ('affiliation_status', 'application_fc_type', 'company_name')) AS result

UNION ALL
-- A-02 追加した CHECK 制約
-- 期待値: 4件・validated すべて true
SELECT 'A-02', '追加した CHECK 制約',
  (SELECT jsonb_agg(jsonb_build_object('name', conname, 'validated', convalidated) ORDER BY conname)
     FROM pg_constraint
    WHERE conrelid = 'public.salesperson_profiles'::regclass
      AND conname IN ('salesperson_profiles_affiliation_status_check',
                      'salesperson_profiles_application_fc_type_check',
                      'salesperson_profiles_company_name_by_affiliation_check',
                      'salesperson_profiles_unaffiliated_consistency_check'))

UNION ALL
-- A-03 salesperson_profiles のトリガー
-- 期待値: 7件（既存5件＋record_affiliation_log_on_insert / _on_update）・すべて enabled = 'O'
SELECT 'A-03', 'salesperson_profiles のトリガー',
  (SELECT jsonb_agg(jsonb_build_object('name', t.tgname, 'enabled', t.tgenabled::text, 'function', p.proname)
                    ORDER BY t.tgname)
     FROM pg_trigger t JOIN pg_proc p ON p.oid = t.tgfoid
    WHERE t.tgrelid = 'public.salesperson_profiles'::regclass AND NOT t.tgisinternal)

UNION ALL
-- A-04 記録テーブルのトリガー・RLS・ポリシー・外部キー
-- 期待値: block_affiliation_log_update / _truncate が有効・rls true・policies 0・on_delete 'c'（CASCADE）
SELECT 'A-04', '記録テーブルの保護',
  jsonb_build_object(
    'triggers', (SELECT jsonb_agg(t.tgname || ':' || t.tgenabled::text ORDER BY t.tgname)
                   FROM pg_trigger t
                  WHERE t.tgrelid = 'public.salesperson_affiliation_log'::regclass AND NOT t.tgisinternal),
    'rls', (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.salesperson_affiliation_log'::regclass),
    'policies', (SELECT count(*) FROM pg_policies
                  WHERE schemaname = 'public' AND tablename = 'salesperson_affiliation_log'),
    'owner', (SELECT pg_get_userbyid(relowner) FROM pg_class WHERE oid = 'public.salesperson_affiliation_log'::regclass),
    'fk_on_delete', (SELECT confdeltype::text FROM pg_constraint
                      WHERE conrelid = 'public.salesperson_affiliation_log'::regclass AND contype = 'f')
  )

UNION ALL
-- A-05 API ロールの権限（記録テーブル・シーケンス・関数）
-- 期待値: すべて false
SELECT 'A-05', 'API ロールの権限（記録）',
  (SELECT jsonb_object_agg(r, jsonb_build_object(
       'table', has_table_privilege(r, 'public.salesperson_affiliation_log',
                                    'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'),
       'sequence', has_sequence_privilege(r, pg_get_serial_sequence('public.salesperson_affiliation_log', 'id'),
                                          'USAGE,SELECT,UPDATE'),
       'fn_record', has_function_privilege(r, 'public.record_salesperson_affiliation_change()', 'EXECUTE'),
       'fn_guard', has_function_privilege(r, 'public.prevent_salesperson_affiliation_log_change()', 'EXECUTE')))
     FROM unnest(ARRAY['anon', 'authenticated', 'service_role']) r)

UNION ALL
-- A-06 関数の属性
-- 期待値: record_salesperson_affiliation_change のみ security_definer true・owner postgres・
--         config search_path=pg_catalog, pg_temp。ほかは security_definer false・search_path=""
SELECT 'A-06', '関数の属性',
  (SELECT jsonb_agg(jsonb_build_object('function', p.proname, 'security_definer', p.prosecdef,
                                       'owner', pg_get_userbyid(p.proowner), 'config', p.proconfig)
                    ORDER BY p.proname)
     FROM pg_proc p
    WHERE p.pronamespace = 'public'::regnamespace
      AND p.proname IN ('record_salesperson_affiliation_change', 'prevent_salesperson_affiliation_log_change',
                        'confirm_company_email', 'prevent_salesperson_company_change',
                        'invalidate_tokens_on_affiliation_change'))

UNION ALL
-- A-07 公開ビュー
-- 期待値: 14列・reloptions NULL・viewdef に affiliation_status の条件・anon / authenticated の SELECT は維持
SELECT 'A-07', '公開ビュー',
  jsonb_build_object(
    'column_count', (SELECT count(*) FROM pg_attribute a
                      WHERE a.attrelid = 'public.safe_salesperson_profiles'::regclass AND a.attnum > 0 AND NOT a.attisdropped),
    'columns', (SELECT jsonb_agg(a.attname || ':' || format_type(a.atttypid, a.atttypmod) ORDER BY a.attnum)
                  FROM pg_attribute a
                 WHERE a.attrelid = 'public.safe_salesperson_profiles'::regclass AND a.attnum > 0 AND NOT a.attisdropped),
    'reloptions', (SELECT reloptions FROM pg_class WHERE oid = 'public.safe_salesperson_profiles'::regclass),
    'has_affiliation_condition',
      pg_get_viewdef('public.safe_salesperson_profiles'::regclass, true) LIKE '%affiliation_status = ''affiliated''%',
    'anon_select', has_table_privilege('anon', 'public.safe_salesperson_profiles', 'SELECT'),
    'authenticated_select', has_table_privilege('authenticated', 'public.safe_salesperson_profiles', 'SELECT'),
    'rows', (SELECT count(*) FROM public.safe_salesperson_profiles)
  )

UNION ALL
-- A-08 新しい列の API ロールからの見え方（参考。テーブル単位の権限がある場合は新しい列にも及ぶ）
-- 期待値: anon は P-07 の結果と同じ（anon に SELECT がなければ false）
SELECT 'A-08', '新しい列の列権限',
  (SELECT jsonb_object_agg(r, jsonb_build_object(
       'affiliation_status_select', has_column_privilege(r, 'public.salesperson_profiles', 'affiliation_status', 'SELECT'),
       'affiliation_status_update', has_column_privilege(r, 'public.salesperson_profiles', 'affiliation_status', 'UPDATE'),
       'fc_type_select', has_column_privilege(r, 'public.salesperson_profiles', 'application_fc_type', 'SELECT')))
     FROM unnest(ARRAY['anon', 'authenticated']) r)

UNION ALL
-- A-09 baseline
-- 期待値: baseline 7件・actor_source すべて migration・現在のプロフィールとの不一致 0・ドメインに @ なし
SELECT 'A-09', 'baseline',
  jsonb_build_object(
    'by_event_actor', (SELECT jsonb_object_agg(k, n) FROM
        (SELECT event_type || '/' || actor_source AS k, count(*) AS n
           FROM public.salesperson_affiliation_log GROUP BY 1) s),
    'baseline_profiles', (SELECT count(DISTINCT salesperson_id) FROM public.salesperson_affiliation_log
                           WHERE event_type = 'baseline'),
    'mismatch_with_profile', (SELECT count(*)
        FROM public.salesperson_affiliation_log l
        JOIN public.salesperson_profiles sp ON sp.id = l.salesperson_id
       WHERE l.event_type = 'baseline'
         AND (l.affiliation_status        IS DISTINCT FROM sp.affiliation_status
           OR l.brand_id                  IS DISTINCT FROM sp.brand_id
           OR l.application_brand_name    IS DISTINCT FROM sp.application_brand_name
           OR l.company_id                IS DISTINCT FROM sp.company_id
           OR l.application_company_name  IS DISTINCT FROM sp.application_company_name
           OR l.company_name              IS DISTINCT FROM sp.company_name
           OR l.application_fc_type       IS DISTINCT FROM sp.application_fc_type
           OR l.company_email_verified_at IS DISTINCT FROM sp.company_email_verified_at
           OR l.is_verified               IS DISTINCT FROM sp.is_verified
           OR l.company_email_domain      IS DISTINCT FROM
              nullif(split_part(lower(trim(sp.application_email)), '@', 2), ''))),
    'domain_with_at', (SELECT count(*) FROM public.salesperson_affiliation_log
                        WHERE strpos(coalesce(company_email_domain, ''), '@') > 0),
    'db_session_user', (SELECT jsonb_agg(DISTINCT db_session_user) FROM public.salesperson_affiliation_log)
  )

UNION ALL
-- A-10 既存データへの影響
-- 期待値: total 7・affiliated 7・fc_type_set 0・company_name_null 0・status active 5 / pending 2・
--         is_visible は適用前と同じ・reviews_total は適用前（P-06）と同じ
SELECT 'A-10', '既存データ',
  (SELECT jsonb_build_object(
     'total', count(*),
     'affiliated', count(*) FILTER (WHERE affiliation_status = 'affiliated'),
     'fc_type_set', count(*) FILTER (WHERE application_fc_type IS NOT NULL),
     'company_name_null', count(*) FILTER (WHERE company_name IS NULL),
     'is_visible_true', count(*) FILTER (WHERE is_visible),
     'status', (SELECT jsonb_object_agg(status, n) FROM
                 (SELECT status, count(*) n FROM public.salesperson_profiles GROUP BY status) s),
     'reviews_total', (SELECT count(*) FROM public.anonymous_reviews))
     FROM public.salesperson_profiles)

) checks
ORDER BY check_id;


-- ############################################################
-- Part B 制約・トリガーのテスト（行の変更はすべて取り消される）
-- ############################################################
-- 対象: テスト営業 6beff707-9298-46bb-8021-5a0df52885bd（T-35 の対象。affiliated・pending）
--
-- 実行すると最後に必ず次のエラーが表示される（想定どおり。SQLSTATE T5END）:
--   ERROR: STEP5-2-3 TEST RESULTS [TOTAL=38 PASS=.. FAIL=.. SKIP=.. INCONCLUSIVE=.. BLOCKED=..] (...): T01:PASS | ...
-- 合格条件: FAIL=0 かつ BLOCKED=0。SKIP・INCONCLUSIVE は PASS と同等に扱わない（理由を確認して個別に判断する）。
-- 「TEST RESULTS」以外のエラーが表示された場合は、その内容を共有する（その場合も行の変更は残らない）。
--
-- [取り消しの方式]
--   PL/pgSQL は SAVEPOINT / ROLLBACK TO SAVEPOINT / RELEASE SAVEPOINT をサポートしない
--   （PostgreSQL 17 文書 41.8。EXECUTE で囲んでも SQLSTATE 0A000 で拒否される）。
--   一時的な状態を作るテストは BEGIN ... EXCEPTION ... END のブロック（サブトランザクション）で囲み、
--   確認の最後に専用の SQLSTATE 'T5RB1' の例外を発生させ、その例外だけを捕捉してブロック内の DB の変更を取り消す。
--   PL/pgSQL の変数（確認結果）は取り消されない。T5RB1 以外の例外は予期しないエラーとして FAIL にする。
--   拒否されるはずの更新が成功した場合も、FAIL を記録したうえで T5RB1 により取り消し、後続のテストに影響させない。
--   DO ブロック全体は最後の T5END の例外で取り消される。
--
-- [シーケンス]
--   所属変更記録の id（IDENTITY）の採番は、トランザクションを取り消しても戻らない
--   （nextval はロールバックされない。PostgreSQL 17 文書 9.17）。
--   本テストの後、プロフィール・トークン・所属変更記録の行は残らないが、記録の id に欠番が生じる。
--   欠番は許容し、シーケンスを戻す処理はしない。
--
-- [前提の依存関係]
--   T04〜T17 は T03（無所属化）の成功、T22〜T33 は T17（再所属）の成功を前提とする。
--   前提が成立しない場合、依存するテストは実行せず BLOCKED とする（PASS と判定しない）。
--
-- [ロック]
--   T33 は記録テーブルに一時的な CHECK 制約を追加するため、そのブロックの間だけ記録テーブルの
--   ACCESS EXCLUSIVE ロックを取る（ブロックの取り消しで解放される）。実行中は dev のアプリを操作しない。
--
-- [出力] 氏名・メールアドレス・口コミ本文・トークン・ハッシュは出力しない。
--   テスト用トークンは乱数から作るハッシュで、テスト用メールアドレスは example.com。メールは送信されない。
DO $$
DECLARE
  c_id          CONSTANT uuid := '6beff707-9298-46bb-8021-5a0df52885bd';
  c_admin       CONSTANT uuid := 'edef7d9e-b268-4c7f-9500-73210d5547c2';
  c_test_email  CONSTANT text := 'p1-10-3-3-test@example.com';
  c_chk_status  CONSTANT text := 'salesperson_profiles_affiliation_status_check';
  c_chk_fc      CONSTANT text := 'salesperson_profiles_application_fc_type_check';
  c_chk_name    CONSTANT text := 'salesperson_profiles_company_name_by_affiliation_check';
  c_chk_unaff   CONSTANT text := 'salesperson_profiles_unaffiliated_consistency_check';
  c_msg_company CONSTANT text := 'permission denied: company information can only be changed by the operator';
  c_msg_log     CONSTANT text := 'salesperson_affiliation_log is append-only';
  c_msg_log_acl CONSTANT text := 'permission denied for table salesperson_affiliation_log';
  c_issue_sig   CONSTANT text := 'TABLE(result text, verification_id uuid, email text)';
  v_user_id     uuid;
  v_status0     text;
  v_aff0        text;
  v_visible0    boolean;
  v_email0      text;
  v_ready_unaff boolean := false;
  v_ready_reaff boolean := false;
  v_case        record;
  v_log         record;
  v_role        text;
  v_n           integer;
  v_log_before  integer;
  v_snap0       jsonb;      -- プロフィール全体（ブロックに入る前）
  v_snap        jsonb;      -- プロフィール全体（ブロック内の基準時点）
  v_tok         jsonb;      -- トークンの状態（基準時点）
  v_hash        text;
  v_ok          boolean;
  v_note        text;
  v_result      text;
  v_vid         uuid;
  v_out_email   text;
  v_state       text;
  v_cons        text;
  v_col         text;
  v_tab         text;
  v_msg         text;
  v_sub         text[];
  v_res         text[] := ARRAY[]::text[];
BEGIN
  -- ============================================================
  -- 前提
  -- ============================================================
  SELECT sp.user_id, sp.status, sp.affiliation_status, sp.is_visible, sp.application_email
    INTO v_user_id, v_status0, v_aff0, v_visible0, v_email0
    FROM public.salesperson_profiles sp WHERE sp.id = c_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'precondition failed: target profile not found';
  END IF;
  IF v_status0 IS DISTINCT FROM 'pending' OR v_aff0 IS DISTINCT FROM 'affiliated' THEN
    RAISE EXCEPTION 'precondition failed: status=% affiliation=%', v_status0, v_aff0;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.brands) THEN
    RAISE EXCEPTION 'precondition failed: no brands';
  END IF;

  -- SQL Editor の接続ロールが各 API ロールに SET ROLE できること。
  -- できない場合、以降の 42501 を「期待どおりの拒否」と誤判定するため、ここで中止する
  FOREACH v_role IN ARRAY ARRAY['anon', 'authenticated', 'service_role'] LOOP
    BEGIN
      EXECUTE format('SET LOCAL ROLE %I', v_role);
      IF current_user::text <> v_role THEN
        RAISE EXCEPTION 'role switch mismatch';
      END IF;
      RESET ROLE;
    EXCEPTION WHEN others THEN
      RAISE EXCEPTION 'precondition failed: cannot SET ROLE % (%)', v_role, SQLERRM;
    END;
  END LOOP;

  -- ============================================================
  -- T01〜T02 所属ありの行への不正な更新（制約名まで照合）
  -- ============================================================
  FOR v_case IN
    SELECT * FROM (VALUES
      ('T01', 'company_name = NULL',                 '23514', c_chk_name),
      ('T02', 'application_fc_type = ''franchise''', '23514', c_chk_fc)
    ) AS t(test_id, set_clause, exp_state, exp_object)
  LOOP
    BEGIN
      EXECUTE format('UPDATE public.salesperson_profiles SET %s WHERE id = $1', v_case.set_clause) USING c_id;
      GET DIAGNOSTICS v_n = ROW_COUNT;
      v_res := array_append(v_res, v_case.test_id || ':FAIL(no error, rows=' || v_n || ')');
      RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo unexpected success';
    EXCEPTION
      WHEN SQLSTATE 'T5RB1' THEN NULL;
      WHEN others THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_cons = CONSTRAINT_NAME, v_col = COLUMN_NAME;
        v_res := array_append(v_res, v_case.test_id || CASE
          WHEN v_state = v_case.exp_state AND coalesce(nullif(v_cons, ''), v_col) = v_case.exp_object THEN ':PASS'
          ELSE ':FAIL(' || v_state || '/' || coalesce(nullif(v_cons, ''), nullif(v_col, ''), '-') || ')' END);
    END;
  END LOOP;

  -- ============================================================
  -- T03 正しい無所属化（以降の T04〜T17 の前提。成功した場合だけ状態を残す）
  -- ============================================================
  -- is_visible が変わらないこと・記録が1件追加されること・メール全文が残らないこと・
  -- 有効なトークンが同じトランザクションで失効することを確認する。
  -- 失効の確認用に、有効なテスト用トークンを1件作る（最後の T5END で取り消される）
  v_hash := encode(sha256(convert_to(gen_random_uuid()::text, 'UTF8')), 'hex');
  INSERT INTO public.company_email_verifications (salesperson_id, email, token_hash, expires_at)
  VALUES (c_id, c_test_email, v_hash, now() + interval '1 hour');
  SELECT count(*)::int INTO v_log_before FROM public.salesperson_affiliation_log l WHERE l.salesperson_id = c_id;
  BEGIN
    UPDATE public.salesperson_profiles
       SET affiliation_status = 'unaffiliated',
           company_id = NULL, company_name = NULL, application_company_name = NULL,
           brand_id = NULL, application_brand_name = NULL, application_fc_type = NULL,
           application_email = NULL, company_email_verified_at = NULL, is_verified = false
     WHERE id = c_id;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    SELECT l.* INTO v_log FROM public.salesperson_affiliation_log l
     WHERE l.salesperson_id = c_id ORDER BY l.id DESC LIMIT 1;

    v_note := CASE
      WHEN v_n <> 1 THEN 'rows ' || v_n
      WHEN NOT EXISTS (SELECT 1 FROM public.salesperson_profiles sp
                        WHERE sp.id = c_id AND sp.affiliation_status = 'unaffiliated'
                          AND sp.company_name IS NULL AND sp.application_email IS NULL AND sp.is_verified IS FALSE)
        THEN 'profile not unaffiliated'
      WHEN (SELECT sp.is_visible FROM public.salesperson_profiles sp WHERE sp.id = c_id) IS DISTINCT FROM v_visible0
        THEN 'is_visible changed'
      WHEN (SELECT count(*) FROM public.salesperson_affiliation_log l WHERE l.salesperson_id = c_id) <> v_log_before + 1
        THEN 'log count'
      WHEN v_log.event_type IS DISTINCT FROM 'update'
        OR NOT coalesce('affiliation_status' = ANY (v_log.changed_columns), false)
        OR v_log.affiliation_status IS DISTINCT FROM 'unaffiliated'
        OR v_log.company_email_domain IS NOT NULL
        OR coalesce(v_log.previous_values ? 'application_email', true)
        THEN 'log content'
      WHEN v_email0 IS NOT NULL
       AND (NOT coalesce('application_email' = ANY (v_log.changed_columns), false)
            OR NOT (v_log.previous_values ? 'application_email_domain'))
        THEN 'log email domain'
      WHEN v_log.actor_source IS DISTINCT FROM 'db_operator' OR v_log.actor_user_id IS NOT NULL
        OR v_log.db_session_user IS DISTINCT FROM session_user::text
        THEN 'actor ' || coalesce(v_log.actor_source, '-')
      WHEN NOT EXISTS (SELECT 1 FROM public.company_email_verifications v
                        WHERE v.token_hash = v_hash AND v.invalidated_at IS NOT NULL AND v.used_at IS NULL)
        THEN 'test token not invalidated'
      WHEN EXISTS (SELECT 1 FROM public.company_email_verifications v
                    WHERE v.salesperson_id = c_id AND v.used_at IS NULL AND v.invalidated_at IS NULL)
        THEN 'live token remains'
      ELSE NULL END;

    IF v_note IS NOT NULL THEN
      v_res := array_append(v_res, 'T03:FAIL(' || v_note || ')');
      RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo failed T03';
    END IF;
    v_res := array_append(v_res, 'T03:PASS');
    v_ready_unaff := true;
  EXCEPTION
    WHEN SQLSTATE 'T5RB1' THEN NULL;
    WHEN others THEN
      GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_cons = CONSTRAINT_NAME, v_msg = MESSAGE_TEXT;
      v_res := array_append(v_res, 'T03:FAIL(' || v_state || '/' || coalesce(nullif(v_cons, ''), left(v_msg, 80)) || ')');
  END;

  IF v_ready_unaff THEN
    -- ============================================================
    -- T04〜T13 無所属の行への不正な更新（制約名・列名まで照合）
    -- ============================================================
    FOR v_case IN
      SELECT * FROM (VALUES
        ('T04', 'status = ''active''',                       '23514', c_chk_unaff),
        ('T05', 'is_verified = NULL',                        '23514', c_chk_unaff),
        ('T06', 'is_verified = true',                        '23514', c_chk_unaff),
        ('T07', 'company_email_verified_at = now()',         '23514', c_chk_unaff),
        ('T08', 'company_name = ''TEST''',                   '23514', c_chk_name),
        ('T09', format('application_email = %L', c_test_email), '23514', c_chk_unaff),
        ('T10', 'application_fc_type = ''fc''',              '23514', c_chk_unaff),
        ('T11', 'brand_id = (SELECT b.id FROM public.brands b ORDER BY b.id LIMIT 1)', '23514', c_chk_unaff),
        ('T12', 'affiliation_status = NULL',                 '23502', 'affiliation_status'),
        ('T13', 'affiliation_status = ''unknown''',          '23514', c_chk_status)
      ) AS t(test_id, set_clause, exp_state, exp_object)
    LOOP
      BEGIN
        EXECUTE format('UPDATE public.salesperson_profiles SET %s WHERE id = $1', v_case.set_clause) USING c_id;
        GET DIAGNOSTICS v_n = ROW_COUNT;
        v_res := array_append(v_res, v_case.test_id || ':FAIL(no error, rows=' || v_n || ')');
        RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo unexpected success';
      EXCEPTION
        WHEN SQLSTATE 'T5RB1' THEN NULL;
        WHEN others THEN
          GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_cons = CONSTRAINT_NAME, v_col = COLUMN_NAME;
          v_res := array_append(v_res, v_case.test_id || CASE
            WHEN v_state = v_case.exp_state AND coalesce(nullif(v_cons, ''), v_col) = v_case.exp_object THEN ':PASS'
            ELSE ':FAIL(' || v_state || '/' || coalesce(nullif(v_cons, ''), nullif(v_col, ''), '-') || ')' END);
      END;
    END LOOP;

    -- ============================================================
    -- T14〜T16 authenticated（PostgREST の権限判定を SET ROLE で模擬）
    -- ============================================================
    -- ロール・クレームの設定はブロックの取り消しで元に戻る
    -- T14 営業本人による所属状態の直接変更 → block_company_self_change の 42501（メッセージまで照合）
    BEGIN
      PERFORM set_config('request.jwt.claims',
        jsonb_build_object('role', 'authenticated', 'sub', v_user_id)::text, true);
      SET LOCAL ROLE authenticated;
      UPDATE public.salesperson_profiles SET affiliation_status = 'affiliated' WHERE id = c_id;
      GET DIAGNOSTICS v_n = ROW_COUNT;
      v_res := array_append(v_res, CASE WHEN v_n = 0 THEN 'T14:INCONCLUSIVE(0 rows, RLS)' ELSE 'T14:FAIL(no error)' END);
      RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo';
    EXCEPTION
      WHEN SQLSTATE 'T5RB1' THEN NULL;
      WHEN others THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_cons = CONSTRAINT_NAME, v_msg = MESSAGE_TEXT;
        v_res := array_append(v_res, CASE WHEN v_state = '42501' AND v_msg = c_msg_company THEN 'T14:PASS'
          ELSE 'T14:FAIL(' || v_state || '/' || coalesce(nullif(v_cons, ''), left(v_msg, 80)) || ')' END);
    END;

    -- T15 営業本人による FC区分の直接変更 → 42501（メッセージまで照合）
    BEGIN
      PERFORM set_config('request.jwt.claims',
        jsonb_build_object('role', 'authenticated', 'sub', v_user_id)::text, true);
      SET LOCAL ROLE authenticated;
      UPDATE public.salesperson_profiles SET application_fc_type = 'non_fc' WHERE id = c_id;
      GET DIAGNOSTICS v_n = ROW_COUNT;
      v_res := array_append(v_res, CASE WHEN v_n = 0 THEN 'T15:INCONCLUSIVE(0 rows, RLS)' ELSE 'T15:FAIL(no error)' END);
      RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo';
    EXCEPTION
      WHEN SQLSTATE 'T5RB1' THEN NULL;
      WHEN others THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_cons = CONSTRAINT_NAME, v_msg = MESSAGE_TEXT;
        v_res := array_append(v_res, CASE WHEN v_state = '42501' AND v_msg = c_msg_company THEN 'T15:PASS'
          ELSE 'T15:FAIL(' || v_state || '/' || coalesce(nullif(v_cons, ''), left(v_msg, 80)) || ')' END);
    END;

    -- T16 管理者（authenticated・管理者 UUID）による無所属営業の承認 → CHECK (4) 違反（制約名まで照合）
    --     dev で管理者として扱われない場合は block_status_self_approve の 42501、RLS で 0 行の場合は INCONCLUSIVE
    BEGIN
      PERFORM set_config('request.jwt.claims',
        jsonb_build_object('role', 'authenticated', 'sub', c_admin)::text, true);
      SET LOCAL ROLE authenticated;
      UPDATE public.salesperson_profiles SET status = 'active' WHERE id = c_id AND status = 'pending';
      GET DIAGNOSTICS v_n = ROW_COUNT;
      v_res := array_append(v_res, CASE WHEN v_n = 0 THEN 'T16:INCONCLUSIVE(0 rows, RLS)' ELSE 'T16:FAIL(no error)' END);
      RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo';
    EXCEPTION
      WHEN SQLSTATE 'T5RB1' THEN NULL;
      WHEN others THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_cons = CONSTRAINT_NAME, v_msg = MESSAGE_TEXT;
        v_res := array_append(v_res, CASE
          WHEN v_state = '23514' AND v_cons = c_chk_unaff THEN 'T16:PASS'
          WHEN v_state = '42501' AND v_msg LIKE '管理者のみ%' THEN 'T16:INCONCLUSIVE(42501 not admin in dev)'
          ELSE 'T16:FAIL(' || v_state || '/' || coalesce(nullif(v_cons, ''), left(v_msg, 80)) || ')' END);
    END;

    -- ============================================================
    -- T17 service_role（SET ROLE で模擬）による再所属と記録（以降の T22〜T33 の前提。成功した場合だけ状態を残す）
    -- ============================================================
    -- EXECUTE 剥奪後も記録トリガーが動くこと・SQL Editor からの模擬は API 経由とみなされない
    -- （db_operator・db_request_role = service_role）ことを確認する
    SELECT count(*)::int INTO v_log_before FROM public.salesperson_affiliation_log l WHERE l.salesperson_id = c_id;
    BEGIN
      PERFORM set_config('request.jwt.claims', jsonb_build_object('role', 'service_role')::text, true);
      SET LOCAL ROLE service_role;
      UPDATE public.salesperson_profiles
         SET affiliation_status = 'affiliated', company_name = 'TEST'
       WHERE id = c_id;
      GET DIAGNOSTICS v_n = ROW_COUNT;
      RESET ROLE;
      PERFORM set_config('request.jwt.claims', '', true);
      SELECT l.* INTO v_log FROM public.salesperson_affiliation_log l
       WHERE l.salesperson_id = c_id ORDER BY l.id DESC LIMIT 1;

      v_note := CASE
        WHEN v_n <> 1 THEN 'rows ' || v_n
        WHEN NOT EXISTS (SELECT 1 FROM public.salesperson_profiles sp
                          WHERE sp.id = c_id AND sp.affiliation_status = 'affiliated' AND sp.company_name = 'TEST')
          THEN 'profile not reaffiliated'
        WHEN (SELECT count(*) FROM public.salesperson_affiliation_log l WHERE l.salesperson_id = c_id) <> v_log_before + 1
          THEN 'log count'
        WHEN v_log.actor_source IS DISTINCT FROM 'db_operator'
          OR v_log.db_request_role IS DISTINCT FROM 'service_role'
          OR v_log.actor_user_id IS NOT NULL
          THEN 'actor ' || coalesce(v_log.actor_source, '-') || '/' || coalesce(v_log.db_request_role, '-')
        ELSE NULL END;

      IF v_note IS NOT NULL THEN
        v_res := array_append(v_res, 'T17:FAIL(' || v_note || ')');
        RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo failed T17';
      END IF;
      v_res := array_append(v_res, 'T17:PASS');
      v_ready_reaff := true;
    EXCEPTION
      WHEN SQLSTATE 'T5RB1' THEN NULL;
      WHEN others THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_cons = CONSTRAINT_NAME, v_msg = MESSAGE_TEXT;
        v_res := array_append(v_res, 'T17:FAIL(' || v_state || '/' || coalesce(nullif(v_cons, ''), left(v_msg, 80)) || ')');
    END;
  ELSE
    v_res := v_res || ARRAY['T04:BLOCKED(T03)', 'T05:BLOCKED(T03)', 'T06:BLOCKED(T03)', 'T07:BLOCKED(T03)',
                            'T08:BLOCKED(T03)', 'T09:BLOCKED(T03)', 'T10:BLOCKED(T03)', 'T11:BLOCKED(T03)',
                            'T12:BLOCKED(T03)', 'T13:BLOCKED(T03)', 'T14:BLOCKED(T03)', 'T15:BLOCKED(T03)',
                            'T16:BLOCKED(T03)', 'T17:BLOCKED(T03)'];
  END IF;

  -- ============================================================
  -- T18〜T20 記録テーブルの保護（拒否理由まで照合）
  -- ============================================================
  -- T18 UPDATE の拒否（所有者 postgres でも拒否）
  BEGIN
    UPDATE public.salesperson_affiliation_log SET status = 'x' WHERE salesperson_id = c_id;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    v_res := array_append(v_res, 'T18:FAIL(no error, rows=' || v_n || ')');
    RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo';
  EXCEPTION
    WHEN SQLSTATE 'T5RB1' THEN NULL;
    WHEN others THEN
      GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
      v_res := array_append(v_res, CASE WHEN v_state = '42501' AND v_msg = c_msg_log THEN 'T18:PASS'
        ELSE 'T18:FAIL(' || v_state || '/' || left(v_msg, 80) || ')' END);
  END;

  -- T19 TRUNCATE の拒否
  BEGIN
    TRUNCATE public.salesperson_affiliation_log;
    v_res := array_append(v_res, 'T19:FAIL(no error)');
    RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo';
  EXCEPTION
    WHEN SQLSTATE 'T5RB1' THEN NULL;
    WHEN others THEN
      GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
      v_res := array_append(v_res, CASE WHEN v_state = '42501' AND v_msg = c_msg_log THEN 'T19:PASS'
        ELSE 'T19:FAIL(' || v_state || '/' || left(v_msg, 80) || ')' END);
  END;

  -- T20 API ロールからの参照・書き込みの拒否（テーブル権限の不足であること）
  FOREACH v_role IN ARRAY ARRAY['anon', 'authenticated', 'service_role'] LOOP
    BEGIN
      EXECUTE format('SET LOCAL ROLE %I', v_role);
      PERFORM 1 FROM public.salesperson_affiliation_log LIMIT 1;
      v_res := array_append(v_res, 'T20-' || v_role || '-select:FAIL(readable)');
      RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo';
    EXCEPTION
      WHEN SQLSTATE 'T5RB1' THEN NULL;
      WHEN others THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
        v_res := array_append(v_res, 'T20-' || v_role || '-select' || CASE
          WHEN v_state = '42501' AND v_msg = c_msg_log_acl THEN ':PASS'
          ELSE ':FAIL(' || v_state || '/' || left(v_msg, 80) || ')' END);
    END;
    BEGIN
      EXECUTE format('SET LOCAL ROLE %I', v_role);
      INSERT INTO public.salesperson_affiliation_log
        (salesperson_id, event_type, affiliation_status, actor_source, db_session_user)
      VALUES (c_id, 'insert', 'affiliated', 'api_authenticated', 'authenticator');
      v_res := array_append(v_res, 'T20-' || v_role || '-insert:FAIL(writable)');
      RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo';
    EXCEPTION
      WHEN SQLSTATE 'T5RB1' THEN NULL;
      WHEN others THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
        v_res := array_append(v_res, 'T20-' || v_role || '-insert' || CASE
          WHEN v_state = '42501' AND v_msg = c_msg_log_acl THEN ':PASS'
          ELSE ':FAIL(' || v_state || '/' || left(v_msg, 80) || ')' END);
    END;
  END LOOP;

  -- T21 公開ビューに対象営業が出ないこと（pending のため、所属状態に関係なく 0 件）
  v_res := array_append(v_res, CASE
    WHEN (SELECT count(*) FROM public.safe_salesperson_profiles WHERE id = c_id) = 0 THEN 'T21:PASS'
    ELSE 'T21:FAIL(visible)' END);

  IF v_ready_reaff THEN
    -- ============================================================
    -- T22〜T24 CHECK 制約の正常系（所属あり。値が保存され、記録が1件ずつ追加されること）
    -- ============================================================
    -- [状態] T17 の後: affiliated・company_name = 'TEST'・application_fc_type = NULL
    FOR v_case IN
      SELECT * FROM (VALUES ('T22', 'non_fc'::text), ('T23', 'fc'), ('T24', NULL)) AS t(test_id, fc)
    LOOP
      BEGIN
        SELECT count(*)::int INTO v_log_before FROM public.salesperson_affiliation_log l WHERE l.salesperson_id = c_id;
        UPDATE public.salesperson_profiles SET application_fc_type = v_case.fc WHERE id = c_id;
        GET DIAGNOSTICS v_n = ROW_COUNT;
        v_note := CASE
          WHEN v_n <> 1 THEN 'rows ' || v_n
          WHEN (SELECT sp.application_fc_type FROM public.salesperson_profiles sp WHERE sp.id = c_id)
               IS DISTINCT FROM v_case.fc THEN 'value not stored'
          WHEN (SELECT count(*) FROM public.salesperson_affiliation_log l WHERE l.salesperson_id = c_id)
               <> v_log_before + 1 THEN 'log count'
          ELSE NULL END;
        v_res := array_append(v_res, v_case.test_id || CASE WHEN v_note IS NULL THEN ':PASS'
                                                            ELSE ':FAIL(' || v_note || ')' END);
      EXCEPTION WHEN others THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_cons = CONSTRAINT_NAME, v_msg = MESSAGE_TEXT;
        v_res := array_append(v_res, v_case.test_id || ':FAIL(' || v_state || '/'
                                     || coalesce(nullif(v_cons, ''), left(v_msg, 80)) || ')');
      END;
    END LOOP;

    -- ============================================================
    -- T25〜T27 CHECK 制約の正常系（無所属。ブロック内で確認し、T5RB1 で取り消す）
    -- ============================================================
    -- is_visible は CHECK 制約の対象外のため、無所属でも true / false に設定できること。
    -- 無所属は pending のまま保存できること。
    SELECT to_jsonb(sp) INTO v_snap0 FROM public.salesperson_profiles sp WHERE sp.id = c_id;
    SELECT count(*)::int INTO v_log_before FROM public.salesperson_affiliation_log l WHERE l.salesperson_id = c_id;
    v_sub := ARRAY[]::text[];
    BEGIN
      UPDATE public.salesperson_profiles
         SET affiliation_status = 'unaffiliated',
             company_id = NULL, company_name = NULL, application_company_name = NULL,
             brand_id = NULL, application_brand_name = NULL, application_fc_type = NULL,
             application_email = NULL, company_email_verified_at = NULL, is_verified = false
       WHERE id = c_id;
      GET DIAGNOSTICS v_n = ROW_COUNT;
      IF v_n <> 1 THEN
        v_sub := ARRAY['T25:FAIL(setup rows=' || v_n || ')', 'T26:BLOCKED(setup)', 'T27:BLOCKED(setup)'];
      ELSE
        UPDATE public.salesperson_profiles SET is_visible = true WHERE id = c_id;
        GET DIAGNOSTICS v_n = ROW_COUNT;
        v_sub := array_append(v_sub, CASE WHEN v_n = 1 AND EXISTS (
            SELECT 1 FROM public.salesperson_profiles sp
             WHERE sp.id = c_id AND sp.affiliation_status = 'unaffiliated' AND sp.is_visible IS TRUE)
          THEN 'T25:PASS' ELSE 'T25:FAIL(rows=' || v_n || ')' END);

        UPDATE public.salesperson_profiles SET is_visible = false WHERE id = c_id;
        GET DIAGNOSTICS v_n = ROW_COUNT;
        v_sub := array_append(v_sub, CASE WHEN v_n = 1 AND EXISTS (
            SELECT 1 FROM public.salesperson_profiles sp
             WHERE sp.id = c_id AND sp.affiliation_status = 'unaffiliated' AND sp.is_visible IS FALSE)
          THEN 'T26:PASS' ELSE 'T26:FAIL(rows=' || v_n || ')' END);

        UPDATE public.salesperson_profiles SET status = 'pending' WHERE id = c_id;
        GET DIAGNOSTICS v_n = ROW_COUNT;
        v_sub := array_append(v_sub, CASE WHEN v_n = 1 AND EXISTS (
            SELECT 1 FROM public.salesperson_profiles sp
             WHERE sp.id = c_id AND sp.affiliation_status = 'unaffiliated' AND sp.status = 'pending')
          THEN 'T27:PASS' ELSE 'T27:FAIL(rows=' || v_n || ')' END);
      END IF;
      RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T25-T27';
    EXCEPTION
      WHEN SQLSTATE 'T5RB1' THEN
        v_res := v_res || v_sub;
      WHEN others THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_cons = CONSTRAINT_NAME, v_msg = MESSAGE_TEXT;
        v_note := v_state || '/' || coalesce(nullif(v_cons, ''), left(v_msg, 80));
        v_res := v_res || ARRAY['T25:FAIL(' || v_note || ')', 'T26:FAIL(' || v_note || ')', 'T27:FAIL(' || v_note || ')'];
    END;
    IF (SELECT to_jsonb(sp) FROM public.salesperson_profiles sp WHERE sp.id = c_id) IS DISTINCT FROM v_snap0
    OR (SELECT count(*) FROM public.salesperson_affiliation_log l WHERE l.salesperson_id = c_id) <> v_log_before THEN
      v_res := array_append(v_res, 'T25-T27:FAIL(not rolled back)');
    END IF;

    -- ============================================================
    -- T28 原子性①: CHECK 違反でプロフィールの更新が失敗したとき、プロフィール・記録件数が変わらないこと
    -- ============================================================
    SELECT to_jsonb(sp) INTO v_snap0 FROM public.salesperson_profiles sp WHERE sp.id = c_id;
    SELECT count(*)::int INTO v_log_before FROM public.salesperson_affiliation_log l WHERE l.salesperson_id = c_id;
    BEGIN
      UPDATE public.salesperson_profiles SET application_fc_type = 'invalid_value' WHERE id = c_id;
      GET DIAGNOSTICS v_n = ROW_COUNT;
      v_res := array_append(v_res, 'T28:FAIL(no error, rows=' || v_n || ')');
      RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo unexpected success';
    EXCEPTION
      WHEN SQLSTATE 'T5RB1' THEN NULL;
      WHEN others THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_cons = CONSTRAINT_NAME;
        v_res := array_append(v_res, CASE
          WHEN v_state <> '23514' OR v_cons IS DISTINCT FROM c_chk_fc
            THEN 'T28:FAIL(' || v_state || '/' || coalesce(nullif(v_cons, ''), '-') || ')'
          WHEN (SELECT to_jsonb(sp) FROM public.salesperson_profiles sp WHERE sp.id = c_id) IS DISTINCT FROM v_snap0
            THEN 'T28:FAIL(profile changed)'
          WHEN (SELECT count(*) FROM public.salesperson_affiliation_log l WHERE l.salesperson_id = c_id) <> v_log_before
            THEN 'T28:FAIL(log count changed)'
          ELSE 'T28:PASS' END);
    END;

    -- ============================================================
    -- T29 原子性②: 更新の成功時に記録が追加され、取り消すとプロフィール・記録の双方が元に戻ること
    -- ============================================================
    SELECT to_jsonb(sp) INTO v_snap0 FROM public.salesperson_profiles sp WHERE sp.id = c_id;
    SELECT count(*)::int INTO v_log_before FROM public.salesperson_affiliation_log l WHERE l.salesperson_id = c_id;
    v_ok := false; v_note := NULL;
    BEGIN
      UPDATE public.salesperson_profiles SET application_fc_type = 'non_fc' WHERE id = c_id;
      GET DIAGNOSTICS v_n = ROW_COUNT;
      SELECT l.* INTO v_log FROM public.salesperson_affiliation_log l
       WHERE l.salesperson_id = c_id ORDER BY l.id DESC LIMIT 1;
      v_note := CASE
        WHEN v_n <> 1 THEN 'inside rows ' || v_n
        WHEN (SELECT sp.application_fc_type FROM public.salesperson_profiles sp WHERE sp.id = c_id)
             IS DISTINCT FROM 'non_fc' THEN 'inside value'
        WHEN (SELECT count(*) FROM public.salesperson_affiliation_log l WHERE l.salesperson_id = c_id)
             <> v_log_before + 1 THEN 'inside log count'
        WHEN v_log.event_type IS DISTINCT FROM 'update'
          OR NOT coalesce('application_fc_type' = ANY (v_log.changed_columns), false)
          OR v_log.application_fc_type IS DISTINCT FROM 'non_fc'
          OR v_log.previous_values -> 'application_fc_type' IS DISTINCT FROM (v_snap0 -> 'application_fc_type')
          THEN 'inside log content'
        ELSE NULL END;
      v_ok := v_note IS NULL;
      RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T29';
    EXCEPTION
      WHEN SQLSTATE 'T5RB1' THEN NULL;
      WHEN others THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_cons = CONSTRAINT_NAME, v_msg = MESSAGE_TEXT;
        v_ok := false;
        v_note := 'unexpected ' || v_state || '/' || coalesce(nullif(v_cons, ''), left(v_msg, 80));
    END;
    IF v_ok AND (SELECT to_jsonb(sp) FROM public.salesperson_profiles sp WHERE sp.id = c_id) IS DISTINCT FROM v_snap0 THEN
      v_ok := false; v_note := 'profile not rolled back';
    END IF;
    IF v_ok AND (SELECT count(*) FROM public.salesperson_affiliation_log l WHERE l.salesperson_id = c_id) <> v_log_before THEN
      v_ok := false; v_note := 'log not rolled back';
    END IF;
    v_res := array_append(v_res, CASE WHEN v_ok THEN 'T29:PASS' ELSE 'T29:FAIL(' || v_note || ')' END);

    -- ============================================================
    -- T30 原子性③: トークン発行後の状態を基準に、プロフィールの更新でトークンが失効し、
    --              更新と失効を含む内側のブロックを取り消すと、プロフィール・トークンが更新前に戻ること
    -- ============================================================
    -- 外側のブロック: テスト用トークンの作成（最後に取り消す）
    -- 内側のブロック: プロフィールの更新とトークンの失効（確認後に取り消す）
    SELECT to_jsonb(sp) INTO v_snap0 FROM public.salesperson_profiles sp WHERE sp.id = c_id;
    v_hash := encode(sha256(convert_to(gen_random_uuid()::text, 'UTF8')), 'hex');
    v_ok := false; v_note := NULL;
    BEGIN
      INSERT INTO public.company_email_verifications (salesperson_id, email, token_hash, expires_at)
      VALUES (c_id, c_test_email, v_hash, now() + interval '1 hour');
      SELECT to_jsonb(sp) INTO v_snap FROM public.salesperson_profiles sp WHERE sp.id = c_id;
      SELECT to_jsonb(v) INTO v_tok FROM public.company_email_verifications v WHERE v.token_hash = v_hash;

      BEGIN
        -- [状態] application_email = NULL（T03 の後）。テスト用アドレスに変更する
        UPDATE public.salesperson_profiles SET application_email = c_test_email WHERE id = c_id;
        GET DIAGNOSTICS v_n = ROW_COUNT;
        v_note := CASE
          WHEN v_n <> 1 THEN 'inside rows ' || v_n
          WHEN (SELECT sp.application_email FROM public.salesperson_profiles sp WHERE sp.id = c_id)
               IS DISTINCT FROM c_test_email THEN 'inside value'
          WHEN NOT EXISTS (SELECT 1 FROM public.company_email_verifications v
                            WHERE v.token_hash = v_hash AND v.invalidated_at IS NOT NULL AND v.used_at IS NULL)
            THEN 'inside token not invalidated'
          ELSE NULL END;
        v_ok := v_note IS NULL;
        RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T30 inner';
      EXCEPTION
        WHEN SQLSTATE 'T5RB1' THEN NULL;
        WHEN others THEN
          GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_cons = CONSTRAINT_NAME, v_msg = MESSAGE_TEXT;
          v_ok := false;
          v_note := 'inner unexpected ' || v_state || '/' || coalesce(nullif(v_cons, ''), left(v_msg, 80));
      END;

      -- 内側の取り消し後: トークン作成直後の状態に戻っていること
      IF v_ok AND (SELECT to_jsonb(sp) FROM public.salesperson_profiles sp WHERE sp.id = c_id) IS DISTINCT FROM v_snap THEN
        v_ok := false; v_note := 'profile not restored';
      END IF;
      IF v_ok AND (SELECT to_jsonb(v) FROM public.company_email_verifications v WHERE v.token_hash = v_hash)
                  IS DISTINCT FROM v_tok THEN
        v_ok := false; v_note := 'token state not restored';
      END IF;
      RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T30 outer';
    EXCEPTION
      WHEN SQLSTATE 'T5RB1' THEN NULL;
      WHEN others THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_cons = CONSTRAINT_NAME, v_msg = MESSAGE_TEXT;
        v_ok := false;
        v_note := coalesce(v_note || '; ', '') || 'outer unexpected ' || v_state || '/'
                  || coalesce(nullif(v_cons, ''), left(v_msg, 80));
    END;
    -- 外側の取り消し後: テスト用トークンが残らず、プロフィールが T30 の前と同じであること
    IF v_ok AND EXISTS (SELECT 1 FROM public.company_email_verifications v WHERE v.token_hash = v_hash) THEN
      v_ok := false; v_note := 'test token not rolled back';
    END IF;
    IF v_ok AND (SELECT to_jsonb(sp) FROM public.salesperson_profiles sp WHERE sp.id = c_id) IS DISTINCT FROM v_snap0 THEN
      v_ok := false; v_note := 'profile changed after T30';
    END IF;
    v_res := array_append(v_res, CASE WHEN v_ok THEN 'T30:PASS' ELSE 'T30:FAIL(' || v_note || ')' END);

    -- ============================================================
    -- T31 confirm_company_email の防御: 無所属営業に残ったトークンで認証が成立しないこと
    -- ============================================================
    -- 通常は無所属化でトークンが失効するため、この状態は起きない。正規手順では作れない状態を
    -- ブロック内で作り（無所属化の後にトークンを直接追加）、関数の防御的条件を確認する。
    -- 'invalid' に加え、トークンが関数内で使用済みになったこと（＝無所属の判定まで到達したこと）、
    -- 認証日時が NULL のまま・is_verified = false のまま・status が変わらないことを確認する。
    -- トークンが使用済みになっていない場合は、別の理由で早期に 'invalid' が返ったとみなし FAIL とする。
    SELECT to_jsonb(sp) INTO v_snap0 FROM public.salesperson_profiles sp WHERE sp.id = c_id;
    v_hash := encode(sha256(convert_to(gen_random_uuid()::text, 'UTF8')), 'hex');
    v_ok := false; v_note := NULL;
    BEGIN
      UPDATE public.salesperson_profiles
         SET affiliation_status = 'unaffiliated',
             company_id = NULL, company_name = NULL, application_company_name = NULL,
             brand_id = NULL, application_brand_name = NULL, application_fc_type = NULL,
             application_email = NULL, company_email_verified_at = NULL, is_verified = false
       WHERE id = c_id;
      GET DIAGNOSTICS v_n = ROW_COUNT;
      IF v_n <> 1 THEN
        v_note := 'setup rows ' || v_n;
        RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T31 setup';
      END IF;
      INSERT INTO public.company_email_verifications (salesperson_id, email, token_hash, expires_at)
      VALUES (c_id, c_test_email, v_hash, now() + interval '1 hour');
      SELECT to_jsonb(sp) INTO v_snap FROM public.salesperson_profiles sp WHERE sp.id = c_id;

      v_result := public.confirm_company_email(v_hash);
      SELECT to_jsonb(v) INTO v_tok FROM public.company_email_verifications v WHERE v.token_hash = v_hash;

      v_note := CASE
        WHEN v_result IS DISTINCT FROM 'invalid' THEN 'returned ' || coalesce(v_result, 'NULL')
        WHEN v_tok ->> 'used_at' IS NULL THEN 'token not consumed (early invalid)'
        WHEN v_tok ->> 'invalidated_at' IS NOT NULL THEN 'token invalidated'
        WHEN NOT EXISTS (SELECT 1 FROM public.salesperson_profiles sp
                          WHERE sp.id = c_id AND sp.affiliation_status = 'unaffiliated'
                            AND sp.company_email_verified_at IS NULL AND sp.is_verified IS FALSE
                            AND sp.status = v_status0)
          THEN 'verification state changed'
        WHEN (SELECT to_jsonb(sp) FROM public.salesperson_profiles sp WHERE sp.id = c_id) IS DISTINCT FROM v_snap
          THEN 'profile changed'
        ELSE NULL END;
      v_ok := v_note IS NULL;
      RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T31';
    EXCEPTION
      WHEN SQLSTATE 'T5RB1' THEN NULL;
      WHEN others THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_cons = CONSTRAINT_NAME, v_msg = MESSAGE_TEXT;
        v_ok := false;
        v_note := CASE
          WHEN v_state = '42501' AND v_msg = 'permission denied for function confirm_company_email' THEN 'SKIP'
          ELSE 'unexpected ' || v_state || '/' || coalesce(nullif(v_cons, ''), left(v_msg, 80)) END;
    END;
    IF v_ok AND ((SELECT to_jsonb(sp) FROM public.salesperson_profiles sp WHERE sp.id = c_id) IS DISTINCT FROM v_snap0
                 OR EXISTS (SELECT 1 FROM public.company_email_verifications v WHERE v.token_hash = v_hash)) THEN
      v_ok := false; v_note := 'not rolled back';
    END IF;
    v_res := array_append(v_res, CASE
      WHEN v_ok THEN 'T31:PASS'
      WHEN v_note = 'SKIP' THEN 'T31:SKIP(no EXECUTE on confirm_company_email for ' || session_user || ')'
      ELSE 'T31:FAIL(' || v_note || ')' END);

    -- ============================================================
    -- T32 issue_company_email_verification の実動作: 無所属営業にはトークンが発行されないこと
    -- ============================================================
    -- 戻り値の型・列名を既存定義（20261105000000: TABLE(result text, verification_id uuid, email text)）と照合し、
    -- 'no_email' が返ること・呼び出しの前後で対象営業のトークン件数と状態・プロフィールが変わらないことを確認する。
    SELECT to_jsonb(sp) INTO v_snap0 FROM public.salesperson_profiles sp WHERE sp.id = c_id;
    v_ok := false; v_note := NULL;
    IF to_regprocedure('public.issue_company_email_verification(uuid, text)') IS NULL THEN
      v_note := 'function not found';
    ELSIF pg_get_function_result(to_regprocedure('public.issue_company_email_verification(uuid, text)'))
          IS DISTINCT FROM c_issue_sig THEN
      v_note := 'signature ' || coalesce(pg_get_function_result(
                  to_regprocedure('public.issue_company_email_verification(uuid, text)')), 'NULL');
    END IF;
    IF v_note IS NULL THEN
      BEGIN
        UPDATE public.salesperson_profiles
           SET affiliation_status = 'unaffiliated',
               company_id = NULL, company_name = NULL, application_company_name = NULL,
               brand_id = NULL, application_brand_name = NULL, application_fc_type = NULL,
               application_email = NULL, company_email_verified_at = NULL, is_verified = false
         WHERE id = c_id;
        GET DIAGNOSTICS v_n = ROW_COUNT;
        IF v_n <> 1 THEN
          v_note := 'setup rows ' || v_n;
          RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T32 setup';
        END IF;
        SELECT to_jsonb(sp) INTO v_snap FROM public.salesperson_profiles sp WHERE sp.id = c_id;
        SELECT coalesce(jsonb_agg(to_jsonb(v) ORDER BY v.id), '[]'::jsonb) INTO v_tok
          FROM public.company_email_verifications v WHERE v.salesperson_id = c_id;

        SELECT i.result, i.verification_id, i.email INTO v_result, v_vid, v_out_email
          FROM public.issue_company_email_verification(
                 c_id, encode(sha256(convert_to(gen_random_uuid()::text, 'UTF8')), 'hex')) AS i;

        v_note := CASE
          WHEN v_result IS DISTINCT FROM 'no_email' THEN 'returned ' || coalesce(v_result, 'NULL')
          WHEN v_vid IS NOT NULL OR v_out_email IS NOT NULL THEN 'returned id or email'
          WHEN (SELECT coalesce(jsonb_agg(to_jsonb(v) ORDER BY v.id), '[]'::jsonb)
                  FROM public.company_email_verifications v WHERE v.salesperson_id = c_id) IS DISTINCT FROM v_tok
            THEN 'tokens changed'
          WHEN (SELECT to_jsonb(sp) FROM public.salesperson_profiles sp WHERE sp.id = c_id) IS DISTINCT FROM v_snap
            THEN 'profile changed'
          ELSE NULL END;
        v_ok := v_note IS NULL;
        RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T32';
      EXCEPTION
        WHEN SQLSTATE 'T5RB1' THEN NULL;
        WHEN others THEN
          GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_cons = CONSTRAINT_NAME, v_msg = MESSAGE_TEXT;
          v_ok := false;
          v_note := CASE
            WHEN v_state = '42501' AND v_msg = 'permission denied for function issue_company_email_verification' THEN 'SKIP'
            ELSE 'unexpected ' || v_state || '/' || coalesce(nullif(v_cons, ''), left(v_msg, 80)) END;
      END;
      IF v_ok AND (SELECT to_jsonb(sp) FROM public.salesperson_profiles sp WHERE sp.id = c_id) IS DISTINCT FROM v_snap0 THEN
        v_ok := false; v_note := 'not rolled back';
      END IF;
    END IF;
    v_res := array_append(v_res, CASE
      WHEN v_ok THEN 'T32:PASS'
      WHEN v_note = 'SKIP' THEN 'T32:SKIP(no EXECUTE on issue_company_email_verification for ' || session_user || ')'
      ELSE 'T32:FAIL(' || v_note || ')' END);

    -- ============================================================
    -- T33 原子性④: 所属変更記録の書き込みが失敗したとき、プロフィールの更新とトークンの失効も取り消されること
    -- ============================================================
    -- 記録テーブルに常に偽の CHECK 制約（NOT VALID: 既存行は検証しない）を一時追加して記録の INSERT を失敗させる。
    -- 有効なテスト用トークンを用意したうえで FC区分の変更を試み、
    --   発生した例外が test_log_always_fail（記録テーブル）による 23514 であること（GET STACKED DIAGNOSTICS）、
    --   プロフィール・記録件数・テスト用トークンの状態が変更前と一致すること
    -- を確認する。一時的な制約・テスト用トークンは外側のブロックの取り消しですべて消える。
    v_hash := encode(sha256(convert_to(gen_random_uuid()::text, 'UTF8')), 'hex');
    v_ok := false; v_note := NULL;
    BEGIN
      INSERT INTO public.company_email_verifications (salesperson_id, email, token_hash, expires_at)
      VALUES (c_id, c_test_email, v_hash, now() + interval '1 hour');
      SELECT to_jsonb(sp) INTO v_snap FROM public.salesperson_profiles sp WHERE sp.id = c_id;
      SELECT count(*)::int INTO v_log_before FROM public.salesperson_affiliation_log l WHERE l.salesperson_id = c_id;
      SELECT to_jsonb(v) INTO v_tok FROM public.company_email_verifications v WHERE v.token_hash = v_hash;

      ALTER TABLE public.salesperson_affiliation_log
        ADD CONSTRAINT test_log_always_fail CHECK (false) NOT VALID;

      BEGIN
        -- [状態] application_fc_type = NULL → 'non_fc'（記録対象・トークン失効の対象）
        UPDATE public.salesperson_profiles SET application_fc_type = 'non_fc' WHERE id = c_id;
        GET DIAGNOSTICS v_n = ROW_COUNT;
        v_note := 'no error, rows=' || v_n;
        RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo unexpected success';
      EXCEPTION
        WHEN SQLSTATE 'T5RB1' THEN NULL;
        WHEN others THEN
          GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_cons = CONSTRAINT_NAME, v_tab = TABLE_NAME;
          v_ok := v_state = '23514' AND v_cons = 'test_log_always_fail' AND v_tab = 'salesperson_affiliation_log';
          IF NOT v_ok THEN
            v_note := 'unexpected ' || v_state || '/' || coalesce(nullif(v_cons, ''), '-') || '/' || coalesce(nullif(v_tab, ''), '-');
          END IF;
      END;

      IF v_ok AND (SELECT to_jsonb(sp) FROM public.salesperson_profiles sp WHERE sp.id = c_id) IS DISTINCT FROM v_snap THEN
        v_ok := false; v_note := 'profile changed';
      END IF;
      IF v_ok AND (SELECT count(*) FROM public.salesperson_affiliation_log l WHERE l.salesperson_id = c_id) <> v_log_before THEN
        v_ok := false; v_note := 'log count changed';
      END IF;
      IF v_ok AND (SELECT to_jsonb(v) FROM public.company_email_verifications v WHERE v.token_hash = v_hash)
                  IS DISTINCT FROM v_tok THEN
        v_ok := false; v_note := 'token state changed';
      END IF;
      RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo T33';
    EXCEPTION
      WHEN SQLSTATE 'T5RB1' THEN NULL;
      WHEN others THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_cons = CONSTRAINT_NAME, v_msg = MESSAGE_TEXT;
        v_ok := false;
        v_note := coalesce(v_note || '; ', '') || 'outer unexpected ' || v_state || '/'
                  || coalesce(nullif(v_cons, ''), left(v_msg, 80));
    END;
    IF v_ok AND (EXISTS (SELECT 1 FROM pg_catalog.pg_constraint c
                          WHERE c.conrelid = 'public.salesperson_affiliation_log'::regclass
                            AND c.conname = 'test_log_always_fail')
                 OR EXISTS (SELECT 1 FROM public.company_email_verifications v WHERE v.token_hash = v_hash)) THEN
      v_ok := false; v_note := 'temporary constraint or token not rolled back';
    END IF;
    v_res := array_append(v_res, CASE WHEN v_ok THEN 'T33:PASS' ELSE 'T33:FAIL(' || v_note || ')' END);
  ELSE
    v_res := v_res || ARRAY['T22:BLOCKED(T17)', 'T23:BLOCKED(T17)', 'T24:BLOCKED(T17)', 'T25:BLOCKED(T17)',
                            'T26:BLOCKED(T17)', 'T27:BLOCKED(T17)', 'T28:BLOCKED(T17)', 'T29:BLOCKED(T17)',
                            'T30:BLOCKED(T17)', 'T31:BLOCKED(T17)', 'T32:BLOCKED(T17)', 'T33:BLOCKED(T17)'];
  END IF;

  -- ============================================================
  -- 結果（DO ブロック全体を取り消す）
  -- ============================================================
  RAISE EXCEPTION USING ERRCODE = 'T5END', MESSAGE = format(
    'STEP5-2-3 TEST RESULTS [TOTAL=%s PASS=%s FAIL=%s SKIP=%s INCONCLUSIVE=%s BLOCKED=%s] '
    '(expected error; all row changes rolled back; identity numbers may be consumed): %s',
    cardinality(v_res),
    (SELECT count(*) FROM unnest(v_res) r WHERE r LIKE '%:PASS'),
    (SELECT count(*) FROM unnest(v_res) r WHERE r LIKE '%:FAIL(%'),
    (SELECT count(*) FROM unnest(v_res) r WHERE r LIKE '%:SKIP(%'),
    (SELECT count(*) FROM unnest(v_res) r WHERE r LIKE '%:INCONCLUSIVE(%'),
    (SELECT count(*) FROM unnest(v_res) r WHERE r LIKE '%:BLOCKED(%'),
    array_to_string(v_res, ' | '));
END;
$$;

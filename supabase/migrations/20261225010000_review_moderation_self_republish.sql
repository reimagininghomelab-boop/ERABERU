-- 口コミ管理・モデレーション: 営業本人による再公開の許可（仕様変更 2026-12-25）
--
-- 【状態】dev 適用済み（2026-12-25・検証 PASS）・本番未適用。本番はユーザーが SQL Editor で適用する（docs/review-moderation/production-release-runbook.md）。
-- 前提: 20261225000000_review_moderation_3axis.sql が適用済みであること（本ファイルはその後に適用する。本番では2本を順に適用する）。
--       適用済みの 20261225000000 は変更・再適用しない。
--
-- 仕様変更:
--   運営の関与を減らし、営業本人による口コミの自主管理を原則とする。
--   - 営業本人の遷移に concealed → visible（再公開）を追加する。公開・非表示の回数に制限はない。理由は不要。履歴は従来どおり記録する
--     許可される遷移: unconfirmed → visible / concealed、visible → concealed、concealed → visible
--   - 運営非表示（moderation_state = violation）中は、営業本人の変更を引き続き拒否する（admin_moderated）。置き換え済み（superseded）の拒否も維持する
--   - 運営の restore_display（営業本人の非表示を運営が代理で公開に戻す操作）を廃止する。p_action に指定すると invalid_action
--   - 運営の violate / clear は従来どおり。clear（解除）しても営業本人が設定した display_state は変わらない
--
-- 変更しないもの:
--   - 履歴テーブルの CHECK 制約（action に admin_restore_display を残す）と、既存の履歴（過去の restore_display の記録）
--   - 認可（営業本人のみ・運営のみ）、監査ログの記録、集計、未確認制限、権限（CREATE OR REPLACE は所有者・権限を保持する。念のため再指定する）
--   - 画面の履歴表示は action 名で表示するため、過去の admin_restore_display も表示できる
--
-- ロールバック: 旧定義（20261225000000 の 5・6）で CREATE OR REPLACE し直す。履歴は削除されない。

SET LOCAL lock_timeout = '5s';

-- ============================================================
-- 1. 営業本人の表示操作（concealed → visible を追加）
-- ============================================================
CREATE OR REPLACE FUNCTION public.salesperson_set_review_display(p_review_id uuid, p_display_state text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_review record;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'not_authenticated' USING ERRCODE = '42501';
  END IF;
  IF p_display_state IS NULL OR p_display_state NOT IN ('visible', 'concealed') THEN
    RAISE EXCEPTION 'invalid_display_state' USING ERRCODE = '22023';
  END IF;

  -- 本人の営業プロフィールに紐づく口コミだけを対象にする（他人の口コミは存在しないものとして扱う）
  SELECT ar.id, ar.display_state, ar.moderation_state, ar.review_state
    INTO v_review
  FROM public.anonymous_reviews ar
  JOIN public.salesperson_profiles sp ON sp.id = ar.salesperson_id
  WHERE ar.id = p_review_id
    AND sp.user_id = v_uid
  FOR UPDATE OF ar;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'review_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF v_review.review_state <> 'active' THEN
    RAISE EXCEPTION 'review_superseded' USING ERRCODE = '42501';
  END IF;
  IF v_review.moderation_state <> 'none' THEN
    RAISE EXCEPTION 'admin_moderated' USING ERRCODE = '42501';
  END IF;
  IF NOT (
       (v_review.display_state = 'unconfirmed' AND p_display_state IN ('visible', 'concealed'))
    OR (v_review.display_state = 'visible' AND p_display_state = 'concealed')
    OR (v_review.display_state = 'concealed' AND p_display_state = 'visible')
  ) THEN
    RAISE EXCEPTION 'transition_not_allowed' USING ERRCODE = '42501';
  END IF;

  PERFORM pg_catalog.set_config('eraberu.review_action', 'salesperson_set_display', true);
  PERFORM pg_catalog.set_config('eraberu.review_actor_role', 'salesperson', true);
  PERFORM pg_catalog.set_config('eraberu.review_reason', '', true);

  UPDATE public.anonymous_reviews
  SET display_state = p_display_state
  WHERE id = p_review_id;

  PERFORM pg_catalog.set_config('eraberu.review_action', '', true);
  PERFORM pg_catalog.set_config('eraberu.review_actor_role', '', true);

  RETURN jsonb_build_object('id', p_review_id, 'display_state', p_display_state);
END;
$$;

ALTER FUNCTION public.salesperson_set_review_display(uuid, text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.salesperson_set_review_display(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.salesperson_set_review_display(uuid, text) TO authenticated;

-- ============================================================
-- 2. 運営のモデレーション（restore_display を廃止）
-- ============================================================
CREATE OR REPLACE FUNCTION public.admin_moderate_review(p_review_id uuid, p_action text, p_reason text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_reason text := btrim(coalesce(p_reason, ''));
  v_review record;
  v_log_action text;
BEGIN
  IF auth.uid() IS NULL
     OR NOT (coalesce(auth.email(), '') = ANY (ARRAY['reimagining.home.lab@gmail.com', '1989yo55@gmail.com'])) THEN
    RAISE EXCEPTION 'admin_only' USING ERRCODE = '42501';
  END IF;
  IF p_action IS NULL OR p_action NOT IN ('violate', 'clear') THEN
    RAISE EXCEPTION 'invalid_action' USING ERRCODE = '22023';
  END IF;
  IF v_reason = '' THEN
    RAISE EXCEPTION 'reason_required' USING ERRCODE = '22023';
  END IF;
  IF char_length(v_reason) > 1000 THEN
    RAISE EXCEPTION 'reason_too_long' USING ERRCODE = '22023';
  END IF;

  SELECT ar.id, ar.display_state, ar.moderation_state, ar.review_state
    INTO v_review
  FROM public.anonymous_reviews ar
  WHERE ar.id = p_review_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'review_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF v_review.review_state <> 'active' THEN
    RAISE EXCEPTION 'review_superseded' USING ERRCODE = '42501';
  END IF;

  IF p_action = 'violate' THEN
    IF v_review.moderation_state <> 'none' THEN
      RAISE EXCEPTION 'transition_not_allowed' USING ERRCODE = '42501';
    END IF;
    v_log_action := 'admin_violate';
  ELSIF p_action = 'clear' THEN
    IF v_review.moderation_state <> 'violation' THEN
      RAISE EXCEPTION 'transition_not_allowed' USING ERRCODE = '42501';
    END IF;
    v_log_action := 'admin_clear';
  END IF;

  PERFORM pg_catalog.set_config('eraberu.review_action', v_log_action, true);
  PERFORM pg_catalog.set_config('eraberu.review_actor_role', 'admin', true);
  PERFORM pg_catalog.set_config('eraberu.review_reason', v_reason, true);

  -- violate / clear は display_state を変更しない
  IF p_action = 'violate' THEN
    UPDATE public.anonymous_reviews SET moderation_state = 'violation' WHERE id = p_review_id;
  ELSE
    UPDATE public.anonymous_reviews SET moderation_state = 'none' WHERE id = p_review_id;
  END IF;

  PERFORM pg_catalog.set_config('eraberu.review_action', '', true);
  PERFORM pg_catalog.set_config('eraberu.review_actor_role', '', true);
  PERFORM pg_catalog.set_config('eraberu.review_reason', '', true);

  RETURN (
    SELECT jsonb_build_object(
      'id', ar.id, 'display_state', ar.display_state,
      'moderation_state', ar.moderation_state, 'status', ar.status)
    FROM public.anonymous_reviews ar WHERE ar.id = p_review_id
  );
END;
$$;

ALTER FUNCTION public.admin_moderate_review(uuid, text, text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.admin_moderate_review(uuid, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_moderate_review(uuid, text, text) TO authenticated;

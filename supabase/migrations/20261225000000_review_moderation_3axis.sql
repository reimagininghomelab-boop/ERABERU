-- 口コミ管理・モデレーション（3軸モデル）
--
-- 【状態】dev 適用済み（2026-12-25・検証 PASS）・本番未適用。本番はユーザーが SQL Editor で適用する（docs/review-moderation/production-release-runbook.md）。
-- 本ファイルの後に 20261225010000_review_moderation_self_republish.sql を必ず適用する（5・6 の遷移と restore_display は同ファイルで変更）。
-- 事前確認: docs/review-moderation/precheck.sql（読み取り専用）を dev で実行し、結果を確認してから適用する。
-- 適用後の確認: docs/review-moderation/verification.sql
-- 仕様の正本: 2026-12-25 運営確定仕様（口コミ管理・モデレーション）。旧ドラフト（2026-07 の P1-2 第二段階案）より優先する。
--
-- ============================================================
-- 設計
-- ============================================================
-- 3軸:
--   display_state    : unconfirmed（営業未確認）/ visible（営業が公開）/ concealed（営業が非表示）
--   moderation_state : none / violation（運営が非表示）
--   review_state     : active / superseded（同じ投稿者・同じ段階の再投稿で置き換え）
--
-- status（既存列）は 3軸から導出する（BEFORE トリガー＋CHECK 制約で常に一致させる）:
--   review_state = superseded                      → 'superseded'
--   display_state = visible AND moderation = none  → 'visible'（施主に本文を表示してよい唯一の状態）
--   それ以外                                       → 'hidden'
--   既存の RLS（"unlocked buyers can select visible anonymous_reviews"）・部分一意インデックス・
--   投稿関数の superseded 判定は status を参照したまま意味が変わらない。
--
-- 投稿関数（submit_email_verified_review / submit_authenticated_review）は再定義しない:
--   - INSERT 時の status 指定（'visible'）は使わず、3軸の既定値（unconfirmed / none / active）から導出する
--     → 新しい口コミは「未確認」で始まり、本文は施主に表示されない
--   - 再投稿時の UPDATE ... SET status = 'superseded' は、トリガーで review_state = 'superseded' に写す
--   - それ以外の status の直接変更は拒否する（新旧不一致の防止）
--
-- 状態変更の経路（すべて SECURITY DEFINER RPC。クライアントの直接書き込み権限は剥奪する）:
--   salesperson_set_review_display : 営業本人。unconfirmed → visible / concealed、visible → concealed
--   admin_moderate_review          : 運営。violate（非表示・理由必須）/ clear（解除・理由必須）/
--                                    restore_display（concealed → visible・理由必須）
--   ※ 20261225010000 で変更: 営業本人の concealed → visible を許可し、restore_display は廃止（invalid_action）
--   violate / clear は display_state を変更しない。営業は運営の措置を解除できない。
--   口コミの本文・評価・投稿日・元の行は変更・削除しない。
--
-- 履歴: review_moderation_logs（追記専用）。3軸が変わった UPDATE を AFTER トリガーで同じトランザクション内に記録する。
--   RPC はトランザクション内の設定値（eraberu.review_*）で操作種別・操作者の役割・理由を渡す。
--   設定値がない変更は system_supersede（再投稿）または direct_change（DB 直接操作）として記録する。
--   変更者 ID は PostgREST 経由（session_user = 'authenticator'）の場合だけ auth.uid() を記録する
--   （salesperson_affiliation_log と同じ判定）。
--   口コミの削除（営業プロフィール削除の連鎖）に合わせて連鎖削除する。UPDATE・TRUNCATE は拒否する。
--
-- 集計（get_salesperson_review_summary）:
--   有効な口コミ = moderation_state = none AND review_state = active
--   口コミ総数 = 有効な口コミ（公開 + 営業非表示 + 未確認）
--   評価の集計 = 公開 + 営業非表示（評価のあるもの）。未確認は評価に含めない
--   表示割合 = 公開 / 営業非表示 / 未確認 それぞれの口コミ総数に対する割合
--   運営非表示・置き換え済みはすべての集計から除外する
--
-- 未確認制限（is_salesperson_review_restricted）:
--   有効な未確認口コミ（display_state = unconfirmed AND moderation_state = none AND review_state = active）が
--   1件以上ある営業は、新規の有料開示・開示済み施主の新規相談・営業による相談の受諾を制限する。
--   0件になれば自動で解除される（状態を保存しない）。判定条件はこの関数とサマリー関数の FILTER で同一。
--
-- 既存データの分類:
--   status = 'visible'    → visible / none / active（現在の公開状態を維持）
--   status = 'superseded' → unconfirmed / none / superseded
--                           （置き換え前の表示状態は記録がない。新モデルで営業が確認した事実がないため unconfirmed。
--                             置き換え済みはすべての集計・表示から除外されるため結果に影響しない）
--   status = 'hidden'・NULL・その他 → 運営の措置か営業の非表示かを判別する根拠がないため、本 migration を中止する
--
-- 管理者判定:
--   anonymous_reviews の既存の管理者 RLS（auth.email() 判定）・管理画面の ADMIN_EMAILS と同じメールアドレスで判定する。
--   salesperson_profiles の UUID 判定との混在は既存課題（TODO.md「管理者判定の一元化」）として残る。
--
-- 権限:
--   anonymous_reviews: anon / authenticated から INSERT・UPDATE・DELETE・TRUNCATE を剥奪する
--     （既存の書き込み経路はすべて SECURITY DEFINER 関数。管理画面・営業画面の直接 UPDATE は RPC に置き換える）
--   3軸の列は authenticated に SELECT を付与しない（投稿者本人に営業・運営の判断が伝わらないよう、参照は RPC のみ）。
--   新しい関数は PUBLIC / anon から EXECUTE を剥奪する（本番の既定権限で anon に付与されるため。BUG-02）。
--   サマリー関数のみ anon にも付与する（詳細ページが anon キーで取得するため）。
--   旧集計関数 get_salesperson_review_stats(uuid) は削除せず、PUBLIC / anon / authenticated の EXECUTE を剥奪する（12 を参照）。
--
-- ロールバック: 末尾のコメントを参照。

SET LOCAL lock_timeout = '5s';

-- ============================================================
-- 0. 事前確認: 根拠なく分類できない行があれば中止する
-- ============================================================
DO $$
DECLARE
  v_unclassifiable bigint;
BEGIN
  SELECT count(*) INTO v_unclassifiable
  FROM public.anonymous_reviews
  WHERE status IS NULL OR status NOT IN ('visible', 'superseded');

  IF v_unclassifiable > 0 THEN
    RAISE EXCEPTION
      'anonymous_reviews に分類できない行が % 件あります（status が visible / superseded 以外）。運営の措置か営業の非表示かを判別できないため中止します',
      v_unclassifiable;
  END IF;
END;
$$;

-- ============================================================
-- 1. 3軸の列と既存データの移行
-- ============================================================
-- IF NOT EXISTS は付けない（旧ドラフトが適用済みなら失敗させて気づけるようにする）
ALTER TABLE public.anonymous_reviews
  ADD COLUMN display_state    text NOT NULL DEFAULT 'unconfirmed',
  ADD COLUMN moderation_state text NOT NULL DEFAULT 'none',
  ADD COLUMN review_state     text NOT NULL DEFAULT 'active';

UPDATE public.anonymous_reviews SET display_state = 'visible'   WHERE status = 'visible';
UPDATE public.anonymous_reviews SET review_state = 'superseded' WHERE status = 'superseded';

ALTER TABLE public.anonymous_reviews
  ADD CONSTRAINT anonymous_reviews_display_state_check
    CHECK (display_state IN ('unconfirmed', 'visible', 'concealed')),
  ADD CONSTRAINT anonymous_reviews_moderation_state_check
    CHECK (moderation_state IN ('none', 'violation')),
  ADD CONSTRAINT anonymous_reviews_review_state_check
    CHECK (review_state IN ('active', 'superseded')),
  -- status は 3軸から導出した値と常に一致する
  ADD CONSTRAINT anonymous_reviews_status_derived_check
    CHECK (status IS NOT DISTINCT FROM (
      CASE
        WHEN review_state = 'superseded' THEN 'superseded'
        WHEN display_state = 'visible' AND moderation_state = 'none' THEN 'visible'
        ELSE 'hidden'
      END
    ));

COMMENT ON COLUMN public.anonymous_reviews.display_state IS
  '営業による表示状態: unconfirmed（未確認）/ visible（公開）/ concealed（営業が非表示）。変更は salesperson_set_review_display / admin_moderate_review のみ';
COMMENT ON COLUMN public.anonymous_reviews.moderation_state IS
  '運営の措置: none / violation（運営が非表示）。変更は admin_moderate_review のみ。violation はすべての集計から除外';
COMMENT ON COLUMN public.anonymous_reviews.review_state IS
  'active / superseded（同じ投稿者・同じ段階の再投稿で置き換え）。superseded はすべての集計から除外';
COMMENT ON COLUMN public.anonymous_reviews.status IS
  '3軸から導出する互換列（superseded / visible / hidden）。直接変更しない（superseded への変更のみ review_state に写す）';

-- 未確認制限の判定用
CREATE INDEX anonymous_reviews_unconfirmed_active_idx
  ON public.anonymous_reviews (salesperson_id)
  WHERE display_state = 'unconfirmed' AND moderation_state = 'none' AND review_state = 'active';

-- ============================================================
-- 2. status の導出と直接変更の防止（BEFORE トリガー）
-- ============================================================
-- SECURITY INVOKER: current_user で呼び出し元を判定する。
--   SECURITY DEFINER の投稿関数・RPC 内では current_user が所有者（postgres）になり「信頼できるロール」として扱われる。
--   クライアント（anon / authenticated）からの直接書き込みは権限剥奪で到達しないが、二重の防御として拒否する。
CREATE FUNCTION public.sync_anonymous_review_status()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_trusted boolean := current_user IN ('postgres', 'service_role', 'supabase_admin');
  v_axes_changed boolean;
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NOT v_trusted THEN
      NEW.display_state    := 'unconfirmed';
      NEW.moderation_state := 'none';
      NEW.review_state     := 'active';
    END IF;
    -- 従来形式で superseded を指定した INSERT は review_state に写す（現行コードに該当なし）
    IF NEW.status = 'superseded' THEN
      NEW.review_state := 'superseded';
    END IF;
  ELSE
    v_axes_changed :=
         NEW.display_state    IS DISTINCT FROM OLD.display_state
      OR NEW.moderation_state IS DISTINCT FROM OLD.moderation_state
      OR NEW.review_state     IS DISTINCT FROM OLD.review_state;

    IF NOT v_trusted THEN
      IF v_axes_changed OR NEW.status IS DISTINCT FROM OLD.status THEN
        RAISE EXCEPTION '口コミの表示状態は専用の操作からのみ変更できます' USING ERRCODE = '42501';
      END IF;
      IF NEW.rating         IS DISTINCT FROM OLD.rating
      OR NEW.content        IS DISTINCT FROM OLD.content
      OR NEW.salesperson_id IS DISTINCT FROM OLD.salesperson_id
      OR NEW.phase          IS DISTINCT FROM OLD.phase
      OR NEW.created_at     IS DISTINCT FROM OLD.created_at THEN
        RAISE EXCEPTION '口コミの内容は変更できません' USING ERRCODE = '42501';
      END IF;
    END IF;

    -- 従来形式の status 変更（投稿関数の再投稿処理）
    IF NEW.status IS DISTINCT FROM OLD.status AND NOT v_axes_changed THEN
      IF NEW.status = 'superseded' AND OLD.review_state = 'active' THEN
        NEW.review_state := 'superseded';
      ELSE
        RAISE EXCEPTION 'status は直接変更できません（display_state / moderation_state / review_state で変更します）'
          USING ERRCODE = '42501';
      END IF;
    END IF;

    -- 置き換え済みは元に戻さない
    IF OLD.review_state = 'superseded' AND NEW.review_state = 'active' THEN
      RAISE EXCEPTION '置き換え済みの口コミは有効に戻せません' USING ERRCODE = '42501';
    END IF;
  END IF;

  NEW.status := CASE
    WHEN NEW.review_state = 'superseded' THEN 'superseded'
    WHEN NEW.display_state = 'visible' AND NEW.moderation_state = 'none' THEN 'visible'
    ELSE 'hidden'
  END;
  RETURN NEW;
END;
$$;

ALTER FUNCTION public.sync_anonymous_review_status() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.sync_anonymous_review_status() FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER sync_anonymous_review_status
  BEFORE INSERT OR UPDATE ON public.anonymous_reviews
  FOR EACH ROW
  EXECUTE FUNCTION public.sync_anonymous_review_status();

-- ============================================================
-- 3. 履歴テーブル review_moderation_logs（追記専用）
-- ============================================================
CREATE TABLE public.review_moderation_logs (
  id                     bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  review_id              uuid        NOT NULL REFERENCES public.anonymous_reviews(id) ON DELETE CASCADE,
  salesperson_id         uuid        NOT NULL,
  recorded_at            timestamptz NOT NULL DEFAULT now(),
  action                 text        NOT NULL,
  actor_role             text        NOT NULL,
  actor_user_id          uuid,
  db_session_user        text        NOT NULL,
  reason                 text,
  from_display_state     text        NOT NULL,
  to_display_state       text        NOT NULL,
  from_moderation_state  text        NOT NULL,
  to_moderation_state    text        NOT NULL,
  from_review_state      text        NOT NULL,
  to_review_state        text        NOT NULL,
  rating_snapshot        integer,

  CONSTRAINT review_moderation_logs_action_check
    CHECK (action IN ('salesperson_set_display', 'admin_violate', 'admin_clear',
                      'admin_restore_display', 'system_supersede', 'direct_change')),
  CONSTRAINT review_moderation_logs_actor_role_check
    CHECK (actor_role IN ('salesperson', 'admin', 'system', 'operator')),
  -- 運営の操作は理由を必ず持つ
  CONSTRAINT review_moderation_logs_admin_reason_check
    CHECK (actor_role <> 'admin' OR (reason IS NOT NULL AND btrim(reason) <> '')),
  CONSTRAINT review_moderation_logs_reason_length_check
    CHECK (reason IS NULL OR char_length(reason) <= 1000)
);

CREATE INDEX review_moderation_logs_review_idx
  ON public.review_moderation_logs (review_id, id);

COMMENT ON TABLE public.review_moderation_logs IS
  '口コミの3軸の変更履歴（追記専用）。参照は SECURITY DEFINER RPC と SQL Editor のみ。口コミの削除で連鎖削除される';

ALTER TABLE public.review_moderation_logs OWNER TO postgres;
REVOKE ALL ON TABLE public.review_moderation_logs FROM PUBLIC, anon, authenticated, service_role;

DO $$
BEGIN
  EXECUTE format(
    'REVOKE ALL ON SEQUENCE %s FROM PUBLIC, anon, authenticated, service_role',
    pg_catalog.pg_get_serial_sequence('public.review_moderation_logs', 'id')
  );
END;
$$;

ALTER TABLE public.review_moderation_logs ENABLE ROW LEVEL SECURITY;
-- ポリシーは作らない

CREATE FUNCTION public.prevent_review_moderation_log_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  RAISE EXCEPTION 'review_moderation_logs is append-only' USING ERRCODE = '42501';
END;
$$;

ALTER FUNCTION public.prevent_review_moderation_log_change() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.prevent_review_moderation_log_change() FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER block_review_moderation_log_update
  BEFORE UPDATE ON public.review_moderation_logs
  FOR EACH ROW
  EXECUTE FUNCTION public.prevent_review_moderation_log_change();

CREATE TRIGGER block_review_moderation_log_truncate
  BEFORE TRUNCATE ON public.review_moderation_logs
  FOR EACH STATEMENT
  EXECUTE FUNCTION public.prevent_review_moderation_log_change();

-- ============================================================
-- 4. 履歴の記録（AFTER トリガー）
-- ============================================================
-- AFTER UPDATE OF <列> は BEFORE トリガーが書き換えた列では発火しないため、
-- 列指定なしの AFTER UPDATE と WHEN 条件（最終的な OLD / NEW の比較）で判定する。
CREATE FUNCTION public.record_review_state_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_action  text := nullif(current_setting('eraberu.review_action', true), '');
  v_role    text := nullif(current_setting('eraberu.review_actor_role', true), '');
  v_reason  text := nullif(current_setting('eraberu.review_reason', true), '');
  v_session text := session_user;
  v_actor   uuid;
BEGIN
  IF v_action IS NULL OR v_role IS NULL THEN
    v_reason := NULL;
    IF OLD.review_state = 'active' AND NEW.review_state = 'superseded'
       AND NEW.display_state = OLD.display_state
       AND NEW.moderation_state = OLD.moderation_state THEN
      v_action := 'system_supersede';
      v_role   := 'system';
    ELSE
      v_action := 'direct_change';
      v_role   := 'operator';
    END IF;
  END IF;

  IF v_session = 'authenticator' AND v_role IN ('salesperson', 'admin') THEN
    v_actor := auth.uid();
  END IF;

  INSERT INTO public.review_moderation_logs (
    review_id, salesperson_id, action, actor_role, actor_user_id, db_session_user, reason,
    from_display_state, to_display_state,
    from_moderation_state, to_moderation_state,
    from_review_state, to_review_state,
    rating_snapshot
  ) VALUES (
    NEW.id, NEW.salesperson_id, v_action, v_role, v_actor, v_session, v_reason,
    OLD.display_state, NEW.display_state,
    OLD.moderation_state, NEW.moderation_state,
    OLD.review_state, NEW.review_state,
    NEW.rating
  );
  RETURN NULL;
END;
$$;

ALTER FUNCTION public.record_review_state_change() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.record_review_state_change() FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER record_review_state_change
  AFTER UPDATE ON public.anonymous_reviews
  FOR EACH ROW
  WHEN (
       OLD.display_state    IS DISTINCT FROM NEW.display_state
    OR OLD.moderation_state IS DISTINCT FROM NEW.moderation_state
    OR OLD.review_state     IS DISTINCT FROM NEW.review_state
  )
  EXECUTE FUNCTION public.record_review_state_change();

-- ============================================================
-- 5. 営業本人の表示操作
-- ============================================================
CREATE FUNCTION public.salesperson_set_review_display(p_review_id uuid, p_display_state text)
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
-- 6. 運営のモデレーション
-- ============================================================
CREATE FUNCTION public.admin_moderate_review(p_review_id uuid, p_action text, p_reason text)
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
  IF p_action IS NULL OR p_action NOT IN ('violate', 'clear', 'restore_display') THEN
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
  ELSE
    IF v_review.display_state <> 'concealed' THEN
      RAISE EXCEPTION 'transition_not_allowed' USING ERRCODE = '42501';
    END IF;
    v_log_action := 'admin_restore_display';
  END IF;

  PERFORM pg_catalog.set_config('eraberu.review_action', v_log_action, true);
  PERFORM pg_catalog.set_config('eraberu.review_actor_role', 'admin', true);
  PERFORM pg_catalog.set_config('eraberu.review_reason', v_reason, true);

  -- violate / clear は display_state を変更しない
  IF p_action = 'violate' THEN
    UPDATE public.anonymous_reviews SET moderation_state = 'violation' WHERE id = p_review_id;
  ELSIF p_action = 'clear' THEN
    UPDATE public.anonymous_reviews SET moderation_state = 'none' WHERE id = p_review_id;
  ELSE
    UPDATE public.anonymous_reviews SET display_state = 'visible' WHERE id = p_review_id;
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

-- ============================================================
-- 7. 営業ダッシュボード用: 本人の口コミと措置の履歴
-- ============================================================
-- 投稿者を特定できる列（email_hash・user_id・ip_address・qr_token）と運営の操作者 ID は返さない。
CREATE FUNCTION public.get_my_salesperson_reviews()
RETURNS TABLE (
  id                  uuid,
  phase               text,
  rating              integer,
  content             text,
  source              text,
  created_at          timestamptz,
  review_brand_name   text,
  review_brand_status text,
  display_state       text,
  moderation_state    text,
  status              text,
  moderated_at        timestamptz,
  moderation_reason   text,
  history             jsonb
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT
    ar.id,
    ar.phase::text,
    ar.rating::integer,
    ar.content::text,
    ar.source::text,
    ar.created_at,
    ar.review_brand_name,
    ar.review_brand_status,
    ar.display_state,
    ar.moderation_state,
    ar.status,
    CASE WHEN ar.moderation_state = 'violation' THEN lv.recorded_at END,
    CASE WHEN ar.moderation_state = 'violation' THEN lv.reason END,
    coalesce(h.items, '[]'::jsonb)
  FROM public.anonymous_reviews ar
  JOIN public.salesperson_profiles sp
    ON sp.id = ar.salesperson_id
   AND sp.user_id = auth.uid()
  LEFT JOIN LATERAL (
    SELECT l.recorded_at, l.reason
    FROM public.review_moderation_logs l
    WHERE l.review_id = ar.id AND l.action = 'admin_violate'
    ORDER BY l.id DESC
    LIMIT 1
  ) lv ON true
  LEFT JOIN LATERAL (
    SELECT jsonb_agg(
             jsonb_build_object(
               'recorded_at', l.recorded_at,
               'action', l.action,
               'actor_role', l.actor_role,
               'from_display_state', l.from_display_state,
               'to_display_state', l.to_display_state,
               'from_moderation_state', l.from_moderation_state,
               'to_moderation_state', l.to_moderation_state,
               'reason', CASE WHEN l.actor_role = 'admin' THEN l.reason END
             ) ORDER BY l.id
           ) AS items
    FROM public.review_moderation_logs l
    WHERE l.review_id = ar.id
  ) h ON true
  WHERE auth.uid() IS NOT NULL
    AND ar.review_state = 'active'
  ORDER BY ar.created_at DESC
$$;

ALTER FUNCTION public.get_my_salesperson_reviews() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.get_my_salesperson_reviews() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_salesperson_reviews() TO authenticated;

-- ============================================================
-- 8. 未確認制限の判定（API・Edge Function・RPC 共通）
-- ============================================================
CREATE FUNCTION public.is_salesperson_review_restricted(p_salesperson_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.anonymous_reviews ar
    WHERE ar.salesperson_id = p_salesperson_id
      AND ar.display_state = 'unconfirmed'
      AND ar.moderation_state = 'none'
      AND ar.review_state = 'active'
  )
$$;

ALTER FUNCTION public.is_salesperson_review_restricted(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.is_salesperson_review_restricted(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_salesperson_review_restricted(uuid) TO authenticated, service_role;

-- ============================================================
-- 9. 施主向けの口コミ集計
-- ============================================================
-- 対象: 施主が閲覧できる営業（active かつ所属あり、かつ 公開設定 ON または本人が開示済み）、または営業本人。
-- それ以外は NULL を返す。運営非表示・置き換え済みは数えない。
CREATE FUNCTION public.get_salesperson_review_summary(p_salesperson_id uuid)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  WITH target AS (
    SELECT sp.id
    FROM public.salesperson_profiles sp
    WHERE sp.id = p_salesperson_id
      AND (
        (sp.status = 'active'
         AND sp.affiliation_status = 'affiliated'
         AND (sp.is_visible = true
              OR EXISTS (SELECT 1 FROM public.unlocked_profiles up
                         WHERE up.agent_id = sp.id AND up.buyer_id = auth.uid())))
        OR (auth.uid() IS NOT NULL AND sp.user_id = auth.uid())
      )
  ),
  counts AS (
    SELECT
      count(*) FILTER (WHERE ar.display_state = 'visible')     AS visible_count,
      count(*) FILTER (WHERE ar.display_state = 'concealed')   AS concealed_count,
      count(*) FILTER (WHERE ar.display_state = 'unconfirmed') AS unconfirmed_count,
      count(ar.rating) FILTER (WHERE ar.display_state IN ('visible', 'concealed')) AS rated_count,
      avg(ar.rating)   FILTER (WHERE ar.display_state IN ('visible', 'concealed')) AS avg_rating
    FROM public.anonymous_reviews ar
    JOIN target t ON t.id = ar.salesperson_id
    WHERE ar.moderation_state = 'none'
      AND ar.review_state = 'active'
  )
  SELECT jsonb_build_object(
    'total_count',       c.visible_count + c.concealed_count + c.unconfirmed_count,
    'visible_count',     c.visible_count,
    'concealed_count',   c.concealed_count,
    'unconfirmed_count', c.unconfirmed_count,
    'rated_count',       c.rated_count,
    'avg_rating',        round(c.avg_rating::numeric, 1),
    'visible_rate',      CASE WHEN c.visible_count + c.concealed_count + c.unconfirmed_count > 0
                           THEN round(100.0 * c.visible_count / (c.visible_count + c.concealed_count + c.unconfirmed_count)) END,
    'concealed_rate',    CASE WHEN c.visible_count + c.concealed_count + c.unconfirmed_count > 0
                           THEN round(100.0 * c.concealed_count / (c.visible_count + c.concealed_count + c.unconfirmed_count)) END,
    'unconfirmed_rate',  CASE WHEN c.visible_count + c.concealed_count + c.unconfirmed_count > 0
                           THEN round(100.0 * c.unconfirmed_count / (c.visible_count + c.concealed_count + c.unconfirmed_count)) END,
    'is_restricted',     c.unconfirmed_count > 0
  )
  FROM counts c
  WHERE EXISTS (SELECT 1 FROM target)
$$;

ALTER FUNCTION public.get_salesperson_review_summary(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.get_salesperson_review_summary(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_salesperson_review_summary(uuid) TO anon, authenticated;

-- ============================================================
-- 10. 管理画面用: 全口コミの3軸と直近の運営措置
-- ============================================================
-- 3軸の列は authenticated に SELECT を付与しない。
--   既存 RLS「user can select own anonymous_reviews」で投稿者本人が自分の行を読めるため、
--   列を付与すると営業の非表示・運営の措置が投稿者に伝わる（投稿者への通知はしない仕様）。
--   管理画面はこの関数、営業本人は get_my_salesperson_reviews、施主は集計関数で参照する。
-- 件数が多い場合は呼び出し側で range（PostgREST の行数上限）を使って分割取得する。
CREATE FUNCTION public.admin_get_review_states()
RETURNS TABLE (
  id                uuid,
  salesperson_id    uuid,
  display_state     text,
  moderation_state  text,
  review_state      text,
  moderated_at      timestamptz,
  moderation_reason text
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF auth.uid() IS NULL
     OR NOT (coalesce(auth.email(), '') = ANY (ARRAY['reimagining.home.lab@gmail.com', '1989yo55@gmail.com'])) THEN
    RAISE EXCEPTION 'admin_only' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT
    ar.id,
    ar.salesperson_id,
    ar.display_state,
    ar.moderation_state,
    ar.review_state,
    CASE WHEN ar.moderation_state = 'violation' THEN lv.recorded_at END,
    CASE WHEN ar.moderation_state = 'violation' THEN lv.reason END
  FROM public.anonymous_reviews ar
  LEFT JOIN LATERAL (
    SELECT l.recorded_at, l.reason
    FROM public.review_moderation_logs l
    WHERE l.review_id = ar.id AND l.action = 'admin_violate'
    ORDER BY l.id DESC
    LIMIT 1
  ) lv ON true
  ORDER BY ar.created_at DESC, ar.id;
END;
$$;

ALTER FUNCTION public.admin_get_review_states() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.admin_get_review_states() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_get_review_states() TO authenticated;

-- ============================================================
-- 11. anonymous_reviews の書き込み権限
-- ============================================================
-- 書き込みはすべて SECURITY DEFINER 関数経由にする（営業の直接 status 更新の停止を維持し、管理画面の直接更新も廃止）
-- テーブル単位の REVOKE は列単位の権限（dev で確認済みの authenticated の UPDATE (status) を含む）も各列で剥奪する
-- （PostgreSQL REVOKE の仕様）。念のため列単位でも明示的に剥奪し、残っていれば適用を失敗させる。
REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON TABLE public.anonymous_reviews FROM PUBLIC, anon, authenticated;

DO $$
DECLARE
  v_col text;
BEGIN
  FOR v_col IN
    SELECT DISTINCT column_name FROM information_schema.column_privileges
    WHERE table_schema = 'public' AND table_name = 'anonymous_reviews'
      AND grantee IN ('PUBLIC', 'anon', 'authenticated')
      AND privilege_type IN ('INSERT', 'UPDATE')
  LOOP
    EXECUTE format('REVOKE INSERT (%1$I), UPDATE (%1$I) ON public.anonymous_reviews FROM PUBLIC, anon, authenticated', v_col);
  END LOOP;

  IF has_table_privilege('anon', 'public.anonymous_reviews', 'INSERT')
     OR has_table_privilege('anon', 'public.anonymous_reviews', 'UPDATE')
     OR has_table_privilege('anon', 'public.anonymous_reviews', 'DELETE')
     OR has_table_privilege('authenticated', 'public.anonymous_reviews', 'INSERT')
     OR has_table_privilege('authenticated', 'public.anonymous_reviews', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.anonymous_reviews', 'DELETE')
     OR has_any_column_privilege('anon', 'public.anonymous_reviews', 'INSERT')
     OR has_any_column_privilege('anon', 'public.anonymous_reviews', 'UPDATE')
     OR has_any_column_privilege('authenticated', 'public.anonymous_reviews', 'INSERT')
     OR has_any_column_privilege('authenticated', 'public.anonymous_reviews', 'UPDATE')
  THEN
    RAISE EXCEPTION 'anonymous_reviews の書き込み権限が anon / authenticated に残っています（ロールの継承などを確認してください）';
  END IF;
END;
$$;

-- ============================================================
-- 12. 旧集計関数 get_salesperson_review_stats(uuid) の実行権限の制限
-- ============================================================
-- dev で確認した定義: total = status IN ('visible','hidden')、hidden = status = 'hidden'、avg_rating = visible と hidden の平均。
-- 3軸適用後の hidden は 未確認・営業非表示・運営非表示 を含むため、旧関数は
--   - 運営非表示・未確認の評価を平均に含める（新仕様と異なる値を返す）
--   - 新集計（get_salesperson_review_summary）との差から運営非表示の件数を推測できる
-- 画面からの呼び出しは本変更でなくなる（詳細・検索とも新集計へ切替）。DB 内の参照は precheck P-16 で確認する。
-- 削除はせず（取り消し・切替期間に備える）、外部（PUBLIC / anon / authenticated）からの実行だけを止める。
-- 切替時の影響: 本番で migration 適用からアプリ更新までの間、旧アプリの詳細ページは集計を表示しない（取得失敗は非表示として扱う既存実装）。
DO $$
BEGIN
  IF to_regprocedure('public.get_salesperson_review_stats(uuid)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.get_salesperson_review_stats(uuid) FROM PUBLIC, anon, authenticated;
  END IF;
END;
$$;

-- ============================================================
-- ロールバック（参考・dev のみ。履歴が消えるため本番では実行前に退避する）
-- ============================================================
-- DROP FUNCTION IF EXISTS public.admin_get_review_states();
-- DROP FUNCTION IF EXISTS public.get_salesperson_review_summary(uuid);
-- DROP FUNCTION IF EXISTS public.is_salesperson_review_restricted(uuid);
-- DROP FUNCTION IF EXISTS public.get_my_salesperson_reviews();
-- DROP FUNCTION IF EXISTS public.admin_moderate_review(uuid, text, text);
-- DROP FUNCTION IF EXISTS public.salesperson_set_review_display(uuid, text);
-- DROP TRIGGER IF EXISTS record_review_state_change ON public.anonymous_reviews;
-- DROP FUNCTION IF EXISTS public.record_review_state_change();
-- DROP TABLE IF EXISTS public.review_moderation_logs;
-- DROP FUNCTION IF EXISTS public.prevent_review_moderation_log_change();
-- DROP TRIGGER IF EXISTS sync_anonymous_review_status ON public.anonymous_reviews;
-- DROP FUNCTION IF EXISTS public.sync_anonymous_review_status();
-- ALTER TABLE public.anonymous_reviews
--   DROP CONSTRAINT IF EXISTS anonymous_reviews_status_derived_check,
--   DROP CONSTRAINT IF EXISTS anonymous_reviews_display_state_check,
--   DROP CONSTRAINT IF EXISTS anonymous_reviews_moderation_state_check,
--   DROP CONSTRAINT IF EXISTS anonymous_reviews_review_state_check;
-- DROP INDEX IF EXISTS public.anonymous_reviews_unconfirmed_active_idx;
-- ALTER TABLE public.anonymous_reviews
--   DROP COLUMN IF EXISTS display_state, DROP COLUMN IF EXISTS moderation_state, DROP COLUMN IF EXISTS review_state;
-- 注: 剥奪した INSERT / UPDATE / DELETE の権限は戻さない（適用前の権限は precheck.sql の結果で確認する）。
--     旧集計関数の実行権限は、旧アプリに戻す場合のみ戻す:
--     GRANT EXECUTE ON FUNCTION public.get_salesperson_review_stats(uuid) TO anon, authenticated;
--     ロールバック後は、移行期間中の新しい口コミ（status = 'hidden'）の扱いを別途判断する。

-- P1-12 口コミ投稿時の所属スナップショットとブランド選択
--
-- 目的:
--   口コミ投稿時に営業の所属情報を自動記録（スナップショット）し、
--   施主が家づくり当時の住宅ブランドを選択・確認できるようにする。
--   営業の転職・退職後も口コミの所属情報を維持する。
--
-- 設計:
--   anonymous_reviews に 8 列追加（2グループ）:
--   [A] スナップショット列（投稿時の営業所属を自動記録・内部参照用）
--     snapshot_company_id, snapshot_company_name, snapshot_brand_id,
--     snapshot_brand_name, snapshot_affiliation_status
--   [B] 施主確認ブランド列（施主が選択した家づくり当時のブランド・表示用）
--     review_brand_id, review_brand_name, review_brand_status
--
-- 施主確認ブランドの3状態:
--   'confirmed' — 施主がブランドを確認した（brands テーブルにある場合は review_brand_id も設定）
--   'other'     — マスタにないブランド名を施主が入力した（review_brand_id = NULL）
--   'unknown'   — 施主がブランドを覚えていない
--   NULL        — 既存口コミ（移行前のレガシー）
--
-- 既存口コミ: 全8列 NULL のまま（現在の所属を機械的に割り当てない）
--
-- RPC 変更:
--   get_salesperson_by_qr_token — DROP + CREATE（RETURNS TABLE に brand_id, brand_name 追加）
--   submit_email_verified_review — DROP 6引数 + CREATE 9引数（ブランド3パラメータ追加）
--   submit_authenticated_review — DROP 10引数 + CREATE 13引数（ブランド3パラメータ追加）
--   get_review_target_brand — 新規作成（認証済み口コミ画面用のブランド情報取得）
--
-- ロールバック:
--   本 migration を逆順で DROP + 旧定義の CREATE を実行し、ALTER TABLE DROP COLUMN する

-- ============================================================
-- 1. anonymous_reviews テーブルに 8 列追加
-- ============================================================

ALTER TABLE public.anonymous_reviews
  ADD COLUMN IF NOT EXISTS snapshot_company_id          uuid,
  ADD COLUMN IF NOT EXISTS snapshot_company_name        text,
  ADD COLUMN IF NOT EXISTS snapshot_brand_id            uuid,
  ADD COLUMN IF NOT EXISTS snapshot_brand_name          text,
  ADD COLUMN IF NOT EXISTS snapshot_affiliation_status  text,
  ADD COLUMN IF NOT EXISTS review_brand_id              uuid,
  ADD COLUMN IF NOT EXISTS review_brand_name            text,
  ADD COLUMN IF NOT EXISTS review_brand_status          text;

-- ============================================================
-- 2. CHECK 制約
-- ============================================================

ALTER TABLE public.anonymous_reviews
  ADD CONSTRAINT anonymous_reviews_snapshot_affiliation_check
    CHECK (snapshot_affiliation_status IS NULL
           OR snapshot_affiliation_status IN ('affiliated', 'unaffiliated'));

ALTER TABLE public.anonymous_reviews
  ADD CONSTRAINT anonymous_reviews_review_brand_status_check
    CHECK (review_brand_status IS NULL
           OR review_brand_status IN ('confirmed', 'other', 'unknown'));

ALTER TABLE public.anonymous_reviews
  ADD CONSTRAINT anonymous_reviews_review_brand_consistency_check
    CHECK (
      review_brand_status IS NULL
      OR (review_brand_status = 'confirmed' AND review_brand_name IS NOT NULL)
      OR (review_brand_status = 'other' AND review_brand_id IS NULL AND review_brand_name IS NOT NULL)
      OR (review_brand_status = 'unknown')
    );

-- ============================================================
-- 3. カラムレベル SELECT 権限（表示用列のみ）
-- ============================================================
-- anonymous_reviews はテーブルレベル SELECT が authenticated から剥奪済み。
-- 既存の表示可能列: id, rating, content, phase, source, created_at, salesperson_id, status
-- 追加: review_brand_name, review_brand_status（表示に必要な 2 列のみ）
-- スナップショット列は内部参照用のため権限付与しない

GRANT SELECT (review_brand_name, review_brand_status) ON public.anonymous_reviews TO authenticated;

-- ============================================================
-- 4. get_salesperson_by_qr_token（DROP + CREATE: ブランド列追加）
-- ============================================================
-- 旧定義: RETURNS TABLE(id uuid, family_name text, given_name text, real_name text,
--          company_name text, department text, status text)
-- 新定義: brand_id uuid, brand_name text を末尾に追加
-- RETURNS TABLE の変更は CREATE OR REPLACE 不可のため DROP + CREATE

DROP FUNCTION IF EXISTS public.get_salesperson_by_qr_token(text);

CREATE FUNCTION public.get_salesperson_by_qr_token(p_token text)
RETURNS TABLE(
  id uuid,
  family_name text,
  given_name text,
  real_name text,
  company_name text,
  department text,
  status text,
  brand_id uuid,
  brand_name text
)
LANGUAGE sql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
  SELECT
    sp.id,
    sp.family_name,
    sp.given_name,
    sp.real_name,
    COALESCE(c.name, sp.company_name) AS company_name,
    sp.department,
    sp.status,
    sp.brand_id,
    COALESCE(b.name, sp.application_brand_name) AS brand_name
  FROM salesperson_profiles sp
  LEFT JOIN companies c ON c.id = sp.company_id
  LEFT JOIN brands b ON b.id = sp.brand_id
  WHERE sp.qr_token::text = p_token
    AND sp.status IN ('pending', 'active', 'admin_hidden')
  LIMIT 1;
$function$;

-- DROP 後の CREATE で PUBLIC に EXECUTE が付く（anon から呼び出す既存動作を維持）

-- ============================================================
-- 5. get_review_target_brand（新規: 認証済み口コミ画面用）
-- ============================================================
-- 認証済み口コミ投稿画面が営業の現在のブランドを初期候補として表示するため。
-- safe_salesperson_profiles にブランド情報はないため、SECURITY DEFINER で取得する。

CREATE OR REPLACE FUNCTION public.get_review_target_brand(p_salesperson_id uuid)
RETURNS TABLE(brand_id uuid, brand_name text)
LANGUAGE sql
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT sp.brand_id, COALESCE(b.name, sp.application_brand_name) AS brand_name
  FROM public.salesperson_profiles sp
  LEFT JOIN public.brands b ON b.id = sp.brand_id
  WHERE sp.id = p_salesperson_id
    AND sp.status IN ('pending', 'active', 'admin_hidden')
  LIMIT 1;
$$;

REVOKE ALL ON FUNCTION public.get_review_target_brand(uuid) FROM PUBLIC;
-- 関数用デフォルト権限（postgres / public スキーマ）が anon に EXECUTE を付与する環境があるため、明示的に剥奪する
REVOKE ALL ON FUNCTION public.get_review_target_brand(uuid) FROM anon;
GRANT EXECUTE ON FUNCTION public.get_review_target_brand(uuid) TO authenticated;

-- ============================================================
-- 6. submit_email_verified_review（DROP 6引数 + CREATE 9引数）
-- ============================================================
-- 新パラメータ: p_review_brand_id, p_review_brand_name, p_review_brand_status
-- 全て DEFAULT NULL でレガシー呼び出しに対応
-- スナップショットは RPC 内で自動取得

DROP FUNCTION IF EXISTS public.submit_email_verified_review(uuid, integer, text, text, text, uuid);

CREATE FUNCTION public.submit_email_verified_review(
  p_token              uuid,
  p_rating             integer,
  p_content            text,
  p_email_hash         text,
  p_phase              text    DEFAULT 'pre_contract'::text,
  p_user_id            uuid    DEFAULT NULL::uuid,
  p_review_brand_id    uuid    DEFAULT NULL::uuid,
  p_review_brand_name  text    DEFAULT NULL::text,
  p_review_brand_status text   DEFAULT NULL::text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_salesperson_id          UUID;
  v_review_id               UUID;
  v_snap_company_id         uuid;
  v_snap_company_name       text;
  v_snap_brand_id           uuid;
  v_snap_brand_name         text;
  v_snap_affiliation_status text;
  v_review_brand_id         uuid;
  v_review_brand_name       text;
BEGIN
  -- 1. 営業検索 + スナップショット取得
  SELECT sp.id,
         sp.company_id,
         COALESCE(c.name, sp.company_name),
         sp.brand_id,
         COALESCE(b.name, sp.application_brand_name),
         sp.affiliation_status
  INTO v_salesperson_id,
       v_snap_company_id, v_snap_company_name,
       v_snap_brand_id, v_snap_brand_name,
       v_snap_affiliation_status
  FROM public.salesperson_profiles sp
  LEFT JOIN public.companies c ON c.id = sp.company_id
  LEFT JOIN public.brands b ON b.id = sp.brand_id
  WHERE sp.qr_token = p_token
    AND sp.status IN ('pending', 'active', 'admin_hidden')
  LIMIT 1;

  IF v_salesperson_id IS NULL THEN
    RETURN jsonb_build_object('error', 'invalid_token');
  END IF;

  -- 2. ブランド検証と名前解決
  v_review_brand_id := p_review_brand_id;
  v_review_brand_name := NULL;

  IF p_review_brand_status IS NOT NULL THEN
    IF p_review_brand_status NOT IN ('confirmed', 'other', 'unknown') THEN
      RETURN jsonb_build_object('error', 'invalid_brand_status');
    END IF;

    IF p_review_brand_status = 'confirmed' THEN
      IF p_review_brand_id IS NOT NULL THEN
        SELECT b.name INTO v_review_brand_name
        FROM public.brands b WHERE b.id = p_review_brand_id;
        IF v_review_brand_name IS NULL THEN
          RETURN jsonb_build_object('error', 'invalid_brand_id');
        END IF;
      ELSIF p_review_brand_name IS NOT NULL AND btrim(p_review_brand_name) <> '' THEN
        v_review_brand_name := btrim(p_review_brand_name);
      ELSE
        RETURN jsonb_build_object('error', 'brand_name_required');
      END IF;
    ELSIF p_review_brand_status = 'other' THEN
      IF p_review_brand_name IS NULL OR btrim(p_review_brand_name) = '' THEN
        RETURN jsonb_build_object('error', 'brand_name_required');
      END IF;
      v_review_brand_id := NULL;
      v_review_brand_name := btrim(p_review_brand_name);
    END IF;
    -- 'unknown': v_review_brand_id = NULL, v_review_brand_name = NULL
  END IF;

  -- 3. 同一メール × 同一担当者 × 同一フェーズの既存レビューを上書き済みに変更
  UPDATE public.anonymous_reviews
  SET status = 'superseded'
  WHERE email_hash = p_email_hash AND salesperson_id = v_salesperson_id
    AND phase = p_phase AND status != 'superseded';

  -- 4. 口コミ挿入（スナップショット + ブランド）
  INSERT INTO public.anonymous_reviews
    (salesperson_id, qr_token, rating, content, ip_address, email_hash, phase, source, status, user_id,
     snapshot_company_id, snapshot_company_name, snapshot_brand_id, snapshot_brand_name, snapshot_affiliation_status,
     review_brand_id, review_brand_name, review_brand_status)
  VALUES
    (v_salesperson_id, p_token, p_rating, p_content, 'email_verified', p_email_hash,
     p_phase, 'qr_email_verified', 'visible', p_user_id,
     v_snap_company_id, v_snap_company_name, v_snap_brand_id, v_snap_brand_name, v_snap_affiliation_status,
     v_review_brand_id, v_review_brand_name, p_review_brand_status)
  RETURNING id INTO v_review_id;

  RETURN jsonb_build_object('success', true, 'reviewId', v_review_id);
END;
$function$;

-- submit_email_verified_review は service_role 専用
-- (M3 migration で anon EXECUTE が剥奪済みだが、DROP 後の再作成で PUBLIC に戻るため再設定)
REVOKE ALL ON FUNCTION public.submit_email_verified_review(
  uuid, integer, text, text, text, uuid, uuid, text, text
) FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION public.submit_email_verified_review(
  uuid, integer, text, text, text, uuid, uuid, text, text
) FROM anon;
REVOKE EXECUTE ON FUNCTION public.submit_email_verified_review(
  uuid, integer, text, text, text, uuid, uuid, text, text
) FROM authenticated;
GRANT EXECUTE ON FUNCTION public.submit_email_verified_review(
  uuid, integer, text, text, text, uuid, uuid, text, text
) TO service_role;

-- ============================================================
-- 7. submit_authenticated_review（DROP 10引数 + CREATE 13引数）
-- ============================================================
-- 新パラメータ: p_review_brand_id, p_review_brand_name, p_review_brand_status
-- 全て DEFAULT NULL でレガシー呼び出しに対応

DROP FUNCTION IF EXISTS public.submit_authenticated_review(
  uuid, text, integer, text, boolean, text, text, text, inet, text
);

CREATE FUNCTION public.submit_authenticated_review(
  p_salesperson_id       uuid,
  p_phase                text,
  p_rating               integer,
  p_content              text,
  p_consent_accepted     boolean,
  p_terms_version        text,
  p_privacy_version      text,
  p_consent_text_version text,
  p_ip_address           inet    DEFAULT NULL,
  p_user_agent           text    DEFAULT NULL,
  p_review_brand_id      uuid    DEFAULT NULL,
  p_review_brand_name    text    DEFAULT NULL,
  p_review_brand_status  text    DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  c_terms    CONSTANT text := 'terms_1.0';
  c_privacy  CONSTANT text := 'privacy_1.0';
  c_consent  CONSTANT text := 'review_consent_2026-06-11';
  c_ws CONSTANT text :=
    chr(9) || chr(10) || chr(11) || chr(12) || chr(13) || chr(32)
    || chr(160) || chr(5760)
    || chr(8192) || chr(8193) || chr(8194) || chr(8195) || chr(8196)
    || chr(8197) || chr(8198) || chr(8199) || chr(8200) || chr(8201) || chr(8202)
    || chr(8232) || chr(8233) || chr(8239) || chr(8287)
    || chr(12288) || chr(65279);
  v_content                 text;
  v_review_id               uuid;
  v_snap_company_id         uuid;
  v_snap_company_name       text;
  v_snap_brand_id           uuid;
  v_snap_brand_name         text;
  v_snap_affiliation_status text;
  v_review_brand_id         uuid;
  v_review_brand_name       text;
BEGIN
  -- 1. 認証確認
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'not_authenticated';
  END IF;

  -- 2. メール認証確認
  IF NOT EXISTS (
    SELECT 1 FROM auth.users
    WHERE id = auth.uid() AND email_confirmed_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'email_not_confirmed';
  END IF;

  -- 3. 同意確認
  IF p_consent_accepted IS NOT TRUE THEN
    RAISE EXCEPTION 'consent_required';
  END IF;

  -- 4. 規約バージョン確認
  IF p_terms_version IS NULL OR p_terms_version <> c_terms
     OR p_privacy_version IS NULL OR p_privacy_version <> c_privacy
     OR p_consent_text_version IS NULL OR p_consent_text_version <> c_consent
  THEN
    RAISE EXCEPTION 'invalid_consent_version';
  END IF;

  -- 5. 入力値検証
  IF p_salesperson_id IS NULL THEN
    RAISE EXCEPTION 'salesperson_not_found';
  END IF;

  IF p_phase IS NULL OR p_phase NOT IN ('post_contract', 'after_start', 'after_handover') THEN
    RAISE EXCEPTION 'invalid_phase';
  END IF;

  IF p_rating IS NULL OR p_rating < 1 OR p_rating > 5 THEN
    RAISE EXCEPTION 'invalid_rating';
  END IF;

  IF p_content IS NULL THEN
    RAISE EXCEPTION 'invalid_content';
  END IF;
  v_content := btrim(p_content, c_ws);
  IF v_content = '' THEN
    RAISE EXCEPTION 'invalid_content';
  END IF;

  -- 6. 営業の存在確認（active のみ）+ スナップショット取得
  SELECT sp.company_id,
         COALESCE(c.name, sp.company_name),
         sp.brand_id,
         COALESCE(b.name, sp.application_brand_name),
         sp.affiliation_status
  INTO v_snap_company_id, v_snap_company_name,
       v_snap_brand_id, v_snap_brand_name,
       v_snap_affiliation_status
  FROM public.salesperson_profiles sp
  LEFT JOIN public.companies c ON c.id = sp.company_id
  LEFT JOIN public.brands b ON b.id = sp.brand_id
  WHERE sp.id = p_salesperson_id AND sp.status = 'active';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'salesperson_not_found';
  END IF;

  -- 7. 自己評価防止
  IF EXISTS (
    SELECT 1 FROM public.salesperson_profiles
    WHERE id = p_salesperson_id AND user_id = auth.uid()
  ) THEN
    RAISE EXCEPTION 'self_review_not_allowed';
  END IF;

  -- 8. 投稿資格確認
  IF NOT (
    EXISTS (
      SELECT 1 FROM public.offers
      WHERE buyer_id = auth.uid()
        AND salesperson_id = p_salesperson_id
    )
    OR EXISTS (
      SELECT 1 FROM public.anonymous_reviews ar
      JOIN public.review_consents rc
        ON rc.review_id = ar.id
       AND rc.user_id = ar.user_id
      WHERE ar.user_id = auth.uid()
        AND ar.salesperson_id = p_salesperson_id
        AND ar.phase IN ('post_contract', 'after_start', 'after_handover')
        AND ar.status IS DISTINCT FROM 'superseded'
    )
  ) THEN
    RAISE EXCEPTION 'not_authorized';
  END IF;

  -- 9. 同一フェーズの重複確認（superseded 除外）
  IF EXISTS (
    SELECT 1 FROM public.anonymous_reviews
    WHERE user_id = auth.uid()
      AND salesperson_id = p_salesperson_id
      AND phase = p_phase
      AND status IS DISTINCT FROM 'superseded'
  ) THEN
    RAISE EXCEPTION 'duplicate_review';
  END IF;

  -- 10. ブランド検証と名前解決
  v_review_brand_id := p_review_brand_id;
  v_review_brand_name := NULL;

  IF p_review_brand_status IS NOT NULL THEN
    IF p_review_brand_status NOT IN ('confirmed', 'other', 'unknown') THEN
      RAISE EXCEPTION 'invalid_brand_status';
    END IF;

    IF p_review_brand_status = 'confirmed' THEN
      IF p_review_brand_id IS NOT NULL THEN
        SELECT b.name INTO v_review_brand_name
        FROM public.brands b WHERE b.id = p_review_brand_id;
        IF v_review_brand_name IS NULL THEN
          RAISE EXCEPTION 'invalid_brand_id';
        END IF;
      ELSIF p_review_brand_name IS NOT NULL AND btrim(p_review_brand_name) <> '' THEN
        v_review_brand_name := btrim(p_review_brand_name);
      ELSE
        RAISE EXCEPTION 'brand_name_required';
      END IF;
    ELSIF p_review_brand_status = 'other' THEN
      IF p_review_brand_name IS NULL OR btrim(p_review_brand_name) = '' THEN
        RAISE EXCEPTION 'brand_name_required';
      END IF;
      v_review_brand_id := NULL;
      v_review_brand_name := btrim(p_review_brand_name);
    END IF;
  END IF;

  -- 11. 口コミ挿入（スナップショット + ブランド）
  INSERT INTO public.anonymous_reviews (
    salesperson_id, user_id, phase, rating, content, status, source, ip_address,
    snapshot_company_id, snapshot_company_name, snapshot_brand_id, snapshot_brand_name, snapshot_affiliation_status,
    review_brand_id, review_brand_name, review_brand_status
  ) VALUES (
    p_salesperson_id, auth.uid(), p_phase, p_rating, v_content,
    'visible', 'authenticated_user', 'authenticated_user',
    v_snap_company_id, v_snap_company_name, v_snap_brand_id, v_snap_brand_name, v_snap_affiliation_status,
    v_review_brand_id, v_review_brand_name, p_review_brand_status
  )
  RETURNING id INTO v_review_id;

  -- 12. 同意記録挿入
  INSERT INTO public.review_consents (
    review_id, user_id, email_hash,
    terms_version, privacy_policy_version, consent_text_version,
    ip_address, user_agent
  ) VALUES (
    v_review_id, auth.uid(), NULL,
    p_terms_version, p_privacy_version, p_consent_text_version,
    p_ip_address, left(p_user_agent, 1000)
  );

  RETURN v_review_id;
END;
$$;

-- 新13引数版の権限設定
REVOKE ALL ON FUNCTION public.submit_authenticated_review(
  uuid, text, integer, text, boolean, text, text, text, inet, text, uuid, text, text
) FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION public.submit_authenticated_review(
  uuid, text, integer, text, boolean, text, text, text, inet, text, uuid, text, text
) FROM anon;
REVOKE EXECUTE ON FUNCTION public.submit_authenticated_review(
  uuid, text, integer, text, boolean, text, text, text, inet, text, uuid, text, text
) FROM service_role;
GRANT EXECUTE ON FUNCTION public.submit_authenticated_review(
  uuid, text, integer, text, boolean, text, text, text, inet, text, uuid, text, text
) TO authenticated;

-- ============================================================
-- 8. 適用後の自己検証
-- ============================================================

DO $$
DECLARE
  v_col_count integer;
  v_constraint_count integer;
  v_func_count integer;
BEGIN
  -- 8列の存在確認
  SELECT count(*) INTO v_col_count
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'anonymous_reviews'
    AND column_name IN (
      'snapshot_company_id', 'snapshot_company_name', 'snapshot_brand_id',
      'snapshot_brand_name', 'snapshot_affiliation_status',
      'review_brand_id', 'review_brand_name', 'review_brand_status'
    );
  ASSERT v_col_count = 8,
    format('Expected 8 new columns, found %s', v_col_count);

  -- CHECK 制約の存在確認
  SELECT count(*) INTO v_constraint_count
  FROM information_schema.table_constraints
  WHERE table_schema = 'public'
    AND table_name = 'anonymous_reviews'
    AND constraint_type = 'CHECK'
    AND constraint_name IN (
      'anonymous_reviews_snapshot_affiliation_check',
      'anonymous_reviews_review_brand_status_check',
      'anonymous_reviews_review_brand_consistency_check'
    );
  ASSERT v_constraint_count = 3,
    format('Expected 3 CHECK constraints, found %s', v_constraint_count);

  -- 関数の存在確認
  SELECT count(*) INTO v_func_count
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'get_review_target_brand';
  ASSERT v_func_count = 1,
    format('Expected get_review_target_brand function, found %s', v_func_count);

  -- get_salesperson_by_qr_token の戻り列数確認（9列）
  SELECT count(*) INTO v_col_count
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'get_salesperson_by_qr_token'
    AND p.pronargs = 1;
  ASSERT v_col_count = 1,
    'get_salesperson_by_qr_token(text) not found after recreation';

  -- 権限確認: submit_email_verified_review は service_role のみ
  ASSERT has_function_privilege('service_role',
    'public.submit_email_verified_review(uuid,integer,text,text,text,uuid,uuid,text,text)',
    'EXECUTE'),
    'service_role should have EXECUTE on submit_email_verified_review';
  ASSERT NOT has_function_privilege('anon',
    'public.submit_email_verified_review(uuid,integer,text,text,text,uuid,uuid,text,text)',
    'EXECUTE'),
    'anon should NOT have EXECUTE on submit_email_verified_review';
  ASSERT NOT has_function_privilege('authenticated',
    'public.submit_email_verified_review(uuid,integer,text,text,text,uuid,uuid,text,text)',
    'EXECUTE'),
    'authenticated should NOT have EXECUTE on submit_email_verified_review';

  -- 権限確認: submit_authenticated_review 13引数は authenticated のみ
  ASSERT has_function_privilege('authenticated',
    'public.submit_authenticated_review(uuid,text,integer,text,boolean,text,text,text,inet,text,uuid,text,text)',
    'EXECUTE'),
    'authenticated should have EXECUTE on submit_authenticated_review(13)';
  ASSERT NOT has_function_privilege('anon',
    'public.submit_authenticated_review(uuid,text,integer,text,boolean,text,text,text,inet,text,uuid,text,text)',
    'EXECUTE'),
    'anon should NOT have EXECUTE on submit_authenticated_review(13)';

  -- 権限確認: get_review_target_brand は authenticated のみ
  ASSERT has_function_privilege('authenticated',
    'public.get_review_target_brand(uuid)', 'EXECUTE'),
    'authenticated should have EXECUTE on get_review_target_brand';
  ASSERT NOT has_function_privilege('anon',
    'public.get_review_target_brand(uuid)', 'EXECUTE'),
    'anon should NOT have EXECUTE on get_review_target_brand';

  -- カラムレベル権限確認
  ASSERT has_column_privilege('authenticated',
    'public.anonymous_reviews', 'review_brand_name', 'SELECT'),
    'authenticated should have SELECT on review_brand_name';
  ASSERT has_column_privilege('authenticated',
    'public.anonymous_reviews', 'review_brand_status', 'SELECT'),
    'authenticated should have SELECT on review_brand_status';

  RAISE NOTICE 'P1-12 migration self-verification: ALL PASSED';
END;
$$;

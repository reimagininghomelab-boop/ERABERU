-- ==========================================================
-- BUG-01 修正: submit_authenticated_review の規約バージョン定数を更新
-- ==========================================================
-- 背景:
--   migration 20261216000000_p1_12_review_brand_snapshot.sql は
--   dev 環境に適用済みの時点では c_terms = 'terms_2026-06-11' / c_privacy = 'privacy_2026-06-11' を
--   含んでいた。規約バージョン同期（terms_1.0 / privacy_1.0 への移行）後に不整合が発生。
--   本 migration はその修正として CREATE OR REPLACE で正しい定数を設定する。
--
-- 適用対象:
--   dev  : 20261216 が誤定数で適用済み → 本 migration で上書き
--   prod : 20261216 はソース修正済み（本 migration はそのまま再確認・冪等）
--
-- 変更対象:
--   submit_authenticated_review (13引数版) の
--     c_terms   'terms_2026-06-11' → 'terms_1.0'
--     c_privacy 'privacy_2026-06-11' → 'privacy_1.0'
--
-- 変更しないもの:
--   c_consent ('review_consent_2026-06-11') は変更しない
--   submit_email_verified_review は対象外（バージョンチェックなし）
--   既存の review_consents レコードは変更しない
-- ==========================================================

CREATE OR REPLACE FUNCTION public.submit_authenticated_review(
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

  -- 4. 規約バージョン確認（terms_1.0 / privacy_1.0 / review_consent_2026-06-11 のみ受付）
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
    -- 'unknown': v_review_brand_id = NULL, v_review_brand_name = NULL（設定なし）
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

  -- 12. 同意記録挿入（terms_1.0 / privacy_1.0 / review_consent_2026-06-11）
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

-- 権限設定（20261216 と同一）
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

-- 適用後確認クエリ（dev SQL Editor でそのまま実行可）
-- 期待値: c_terms = 'terms_1.0', c_privacy = 'privacy_1.0' が定義に含まれること
-- SELECT pg_get_functiondef(
--   'public.submit_authenticated_review(uuid,text,integer,text,boolean,text,text,text,inet,text,uuid,text,text)'::regprocedure
-- );

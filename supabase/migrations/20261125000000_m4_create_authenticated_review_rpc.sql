-- M4: 認可完結型 submit_authenticated_review（新10引数オーバーロード）と
--     check_authenticated_review_permission の作成
--
-- 目的:
--   submit_authenticated_review の旧4引数版は以下の認可チェックを欠いている:
--     - auth.uid() IS NULL（未認証）チェック
--     - email_confirmed_at（メール認証）チェック
--     - 投稿資格（offers or 同意記録付き既存口コミ）チェック
--     - 自己評価防止チェック
--     - 同意確認・規約バージョン検証
--   新10引数オーバーロードでこれらを全て DB 層で完結させ、同意記録（review_consents）も
--   同一トランザクション内で作成する。
--
-- 旧RPCとの互換性:
--   口コミ INSERT の status / source / ip_address は旧4引数版と同じ値を使用する。
--     status     = 'visible'
--     source     = 'authenticated_user'
--     ip_address = 'authenticated_user'（anonymous_reviews.ip_address カラム。旧 RPC の固定値）
--   review_consents の ip_address には API から渡された実 IP（p_ip_address）を記録する。
--
-- PostgreSQL の関数オーバーロード:
--   旧4引数版と新10引数版は引数の型リストが異なるため別関数として共存する。
--   PostgREST は呼び出し時の JSON キー名から正しいオーバーロードを解決する。
--
-- 適用順序:
--   ステップ1（本migration）: 新 RPC 作成（additive）→ 既存機能に影響なし
--   ステップ2（Vercel deploy）: API が新 RPC を呼ぶよう変更
--   ステップ3（20261125010000）: 旧4引数版の EXECUTE 剥奪
--
-- 触れないもの:
--   旧4引数 submit_authenticated_review の定義・権限
--   submit_email_verified_review（M3）
--   anonymous_reviews / review_consents のテーブル定義・RLS・ポリシー
--   他のテーブル・関数・VIEW

-- ============================================================
-- 1. submit_authenticated_review（10引数・新オーバーロード）
-- ============================================================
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
  p_user_agent           text    DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  c_terms    CONSTANT text := 'terms_2026-06-11';
  c_privacy  CONSTANT text := 'privacy_2026-06-11';
  c_consent  CONSTANT text := 'review_consent_2026-06-11';
  -- JavaScript trim() が除去する空白文字と同等の文字セット
  -- ASCII: HT(9) LF(10) VT(11) FF(12) CR(13) SP(32)
  -- Unicode: NBSP(160) OGHAM(5760) EN QUAD..HAIR SPACE(8192-8202)
  --          LINE SEP(8232) PARA SEP(8233) NARROW NBSP(8239)
  --          MEDIUM MATH SP(8287) IDEOGRAPHIC SP(12288) BOM/ZWNBSP(65279)
  c_ws CONSTANT text :=
    chr(9) || chr(10) || chr(11) || chr(12) || chr(13) || chr(32)
    || chr(160) || chr(5760)
    || chr(8192) || chr(8193) || chr(8194) || chr(8195) || chr(8196)
    || chr(8197) || chr(8198) || chr(8199) || chr(8200) || chr(8201) || chr(8202)
    || chr(8232) || chr(8233) || chr(8239) || chr(8287)
    || chr(12288) || chr(65279);
  v_content  text;
  v_review_id uuid;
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

  -- 6. 営業の存在確認（active のみ）
  IF NOT EXISTS (
    SELECT 1 FROM public.salesperson_profiles
    WHERE id = p_salesperson_id AND status = 'active'
  ) THEN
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
  --    (a) offers に buyer_id = auth.uid() の行がある（有料開示経由）、または
  --    (b) 同意記録付きの既存口コミがある（review_consents JOIN、user_id 一致も確認）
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

  -- 10. 口コミ挿入（旧 RPC と同じ status / source / ip_address 値を維持）
  INSERT INTO public.anonymous_reviews (
    salesperson_id, user_id, phase, rating, content, status, source, ip_address
  ) VALUES (
    p_salesperson_id, auth.uid(), p_phase, p_rating, v_content,
    'visible', 'authenticated_user', 'authenticated_user'
  )
  RETURNING id INTO v_review_id;

  -- 11. 同意記録挿入（同一トランザクション — 失敗時は口コミもロールバック）
  --     review_consents.ip_address には API から渡された実 IP を記録する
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

-- 新オーバーロードの権限設定
-- CREATE FUNCTION のデフォルトで PUBLIC に EXECUTE が付くため、明示的に剥奪
REVOKE ALL ON FUNCTION public.submit_authenticated_review(
  uuid, text, integer, text, boolean, text, text, text, inet, text
) FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION public.submit_authenticated_review(
  uuid, text, integer, text, boolean, text, text, text, inet, text
) FROM anon;
REVOKE EXECUTE ON FUNCTION public.submit_authenticated_review(
  uuid, text, integer, text, boolean, text, text, text, inet, text
) FROM service_role;
GRANT EXECUTE ON FUNCTION public.submit_authenticated_review(
  uuid, text, integer, text, boolean, text, text, text, inet, text
) TO authenticated;

-- ============================================================
-- 2. check_authenticated_review_permission（フロント用）
-- ============================================================
-- 投稿画面が DB 側と同じ投稿資格判定を行うための RPC。
-- submit_authenticated_review のチェック 1-2, 6-8 と同じ条件で判定する。
-- SECURITY DEFINER で review_consents を参照するため、
-- 一般ユーザーへの review_consents 閲覧権限は不要。
CREATE OR REPLACE FUNCTION public.check_authenticated_review_permission(
  p_salesperson_id uuid
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  -- 未認証
  IF auth.uid() IS NULL THEN
    RETURN FALSE;
  END IF;

  -- メール未認証
  IF NOT EXISTS (
    SELECT 1 FROM auth.users
    WHERE id = auth.uid() AND email_confirmed_at IS NOT NULL
  ) THEN
    RETURN FALSE;
  END IF;

  -- 対象営業が active でない
  IF NOT EXISTS (
    SELECT 1 FROM public.salesperson_profiles
    WHERE id = p_salesperson_id AND status = 'active'
  ) THEN
    RETURN FALSE;
  END IF;

  -- 自己評価防止
  IF EXISTS (
    SELECT 1 FROM public.salesperson_profiles
    WHERE id = p_salesperson_id AND user_id = auth.uid()
  ) THEN
    RETURN FALSE;
  END IF;

  -- offers 経由（buyer_id を明示照合）
  IF EXISTS (
    SELECT 1 FROM public.offers
    WHERE buyer_id = auth.uid()
      AND salesperson_id = p_salesperson_id
  ) THEN
    RETURN TRUE;
  END IF;

  -- 同意記録付き既存口コミ経由（user_id の整合性も確認）
  IF EXISTS (
    SELECT 1 FROM public.anonymous_reviews ar
    JOIN public.review_consents rc
      ON rc.review_id = ar.id
     AND rc.user_id = ar.user_id
    WHERE ar.user_id = auth.uid()
      AND ar.salesperson_id = p_salesperson_id
      AND ar.phase IN ('post_contract', 'after_start', 'after_handover')
      AND ar.status IS DISTINCT FROM 'superseded'
  ) THEN
    RETURN TRUE;
  END IF;

  RETURN FALSE;
END;
$$;

REVOKE ALL ON FUNCTION public.check_authenticated_review_permission(uuid) FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION public.check_authenticated_review_permission(uuid) FROM anon;
REVOKE EXECUTE ON FUNCTION public.check_authenticated_review_permission(uuid) FROM service_role;
GRANT EXECUTE ON FUNCTION public.check_authenticated_review_permission(uuid) TO authenticated;

-- ============================================================
-- 適用後の確認クエリ（dev SQL Editor で手動実行）
-- ============================================================
--
-- (1) has_function_privilege によるロール別の実効権限確認
--   SELECT
--     p.oid::regprocedure AS signature,
--     has_function_privilege('anon', p.oid, 'EXECUTE') AS anon_can_execute,
--     has_function_privilege('authenticated', p.oid, 'EXECUTE') AS auth_can_execute,
--     has_function_privilege('service_role', p.oid, 'EXECUTE') AS sr_can_execute
--   FROM pg_proc p
--   JOIN pg_namespace n ON n.oid = p.pronamespace
--   WHERE n.nspname = 'public'
--     AND p.proname IN ('submit_authenticated_review', 'check_authenticated_review_permission')
--   ORDER BY p.oid;
--
-- 期待値:
--   旧4引数版: 適用前と同一（この migration では触れない）
--   新10引数版: anon=false, auth=true, sr=false
--   check_authenticated_review_permission: anon=false, auth=true, sr=false
--
-- (2) offers の INSERT 実効権限（M4 の投稿資格チェックの安全性確認）
--   SELECT
--     has_table_privilege('authenticated', 'public.offers', 'INSERT') AS auth_insert,
--     has_table_privilege('anon', 'public.offers', 'INSERT') AS anon_insert;
--   → auth_insert = false, anon_insert = false
--   根拠: migration 20261015073913 で REVOKE INSERT ON offers FROM authenticated を実行。
--         ただし dev への適用済みは migration ファイルの存在だけでは確定できないため、
--         上記クエリで実際の権限を確認すること。

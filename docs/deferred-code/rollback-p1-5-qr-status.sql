-- P1-5 ロールバック用SQL
-- 本番DB定義（2026-12-07取得）を元に作成
--
-- 適用条件: P1-5 migration適用後に問題が発生した場合のみ実行する
-- 適用先: 本番Supabase SQL Editor
-- 注意: 適用後に投稿された口コミデータの削除・巻き戻しは行わない
--
-- ACL・実行権限: CREATE OR REPLACE FUNCTION は既存ACLを引き継ぐため
-- GRANT/REVOKEの追記は不要。
--   - get_salesperson_by_qr_token: PUBLIC/anon/authenticated/service_role EXECUTE可
--   - submit_email_verified_review 6引数版: service_roleのみ EXECUTE可

BEGIN;

-- 1. get_salesperson_by_qr_token: status条件を 'active' のみに戻す
CREATE OR REPLACE FUNCTION public.get_salesperson_by_qr_token(p_token text)
 RETURNS TABLE(id uuid, family_name text, given_name text, real_name text, company_name text, department text, status text)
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
    sp.status
  FROM salesperson_profiles sp
  LEFT JOIN companies c ON c.id = sp.company_id
  WHERE sp.qr_token::text = p_token
    AND sp.status = 'active'
  LIMIT 1;
$function$;

-- 2. submit_email_verified_review（6引数版）: status条件を 'active' のみに戻す
CREATE OR REPLACE FUNCTION public.submit_email_verified_review(p_token uuid, p_rating integer, p_content text, p_email_hash text, p_phase text DEFAULT 'pre_contract'::text, p_user_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_salesperson_id UUID;
  v_review_id      UUID;
BEGIN
  SELECT id INTO v_salesperson_id
  FROM public.salesperson_profiles
  WHERE qr_token = p_token AND status = 'active'
  LIMIT 1;

  IF v_salesperson_id IS NULL THEN
    RETURN jsonb_build_object('error', 'invalid_token');
  END IF;

  -- 同一メール × 同一担当者 × 同一フェーズの既存レビューを上書き済みに変更
  UPDATE public.anonymous_reviews
  SET status = 'superseded'
  WHERE email_hash = p_email_hash AND salesperson_id = v_salesperson_id
    AND phase = p_phase AND status != 'superseded';

  INSERT INTO public.anonymous_reviews
    (salesperson_id, qr_token, rating, content, ip_address, email_hash, phase, source, status, user_id)
  VALUES
    (v_salesperson_id, p_token, p_rating, p_content, 'email_verified', p_email_hash,
     p_phase, 'qr_email_verified', 'visible', p_user_id)
  RETURNING id INTO v_review_id;

  RETURN jsonb_build_object('success', true, 'reviewId', v_review_id);
END;
$function$;

COMMIT;

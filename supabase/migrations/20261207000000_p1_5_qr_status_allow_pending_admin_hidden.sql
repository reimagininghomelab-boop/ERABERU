-- P1-5 QR口コミ受付のstatus条件を拡張する
--
-- 確定仕様（2026-10-30）: pending / active / admin_hidden でQR口コミ受付可能
-- admin_hidden は検索掲載の停止であり、QR口コミ受付停止ではない
--
-- 修正前: status = 'active' のみ許可
-- 修正後: status IN ('pending', 'active', 'admin_hidden')
--
-- 修正対象:
--   1. get_salesperson_by_qr_token（1引数・QRトークン照合・名前取得）
--      anon EXECUTE 権限あり（QRページが anon クライアントから呼び出すため維持）
--   2. submit_email_verified_review（6引数版）
--      superseded上書き処理あり・src/app/api/review/submit-email-verified/route.ts から呼び出す現行経路
--
-- 変更しないもの:
--   - submit_email_verified_review 4引数版・5引数版（未使用のため対象外）
--   - 関数シグネチャ・デフォルト引数・戻り値
--   - SECURITY DEFINER・search_path（各関数の既存設定を維持）
--   - 実行権限（CREATE OR REPLACE FUNCTION は既存 ACL を引き継ぐ）
--   - 口コミ重複判定・上書き処理（superseded）・メール認証処理
--   - 検索公開条件（safe_salesperson_profiles の WHERE 句）
--   - 会社メール認証によるactive移行（confirm_company_email）
--
-- ロールバック:
--   status = 'active' を元の条件に戻す同一形式の CREATE OR REPLACE FUNCTION を実行する

-- 1. get_salesperson_by_qr_token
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
    AND sp.status IN ('pending', 'active', 'admin_hidden')
  LIMIT 1;
$function$;

-- 2. submit_email_verified_review（6引数版：superseded上書き処理あり・現行呼び出し経路）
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
  WHERE qr_token = p_token AND status IN ('pending', 'active', 'admin_hidden')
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

-- 営業アカウント登録のレート制限と再送判定
--
-- 目的:
--   POST /api/salesperson/signup のレート制限を DB で管理する。
--   メール単位（60秒間隔・24時間5回）と IP 単位（1時間10回）の2軸で制限し、
--   advisory lock で同時リクエストによるすり抜けを防ぐ。
--   既存ユーザーへの確認メール再送は、未確認の営業アカウントにのみ許可する。
--
-- 個人情報の取り扱い:
--   メールアドレスと IP アドレスは平文で保存せず、EMAIL_HASH_PEPPER を加えた
--   SHA-256 ハッシュのみ保存する。ハッシュからの復元は計算上不可能。
--   lookup_signup_user_for_resend はメールアドレスを受け取るが、保存せず、
--   結果は account_type と確認有無のみ返す。
--
-- 保存期間と削除:
--   レート制限の判定に使うのは最新24時間分のみ。7日以上経過したレコードは
--   以下のクエリで安全に削除できる（判定に影響しない）:
--     DELETE FROM public.signup_rate_limits WHERE created_at < now() - interval '7 days';
--   定期削除の自動化は pg_cron 等で行う。自動化前は手動で実行する。
--
-- 権限:
--   テーブル・関数ともに service_role のみ。anon / authenticated からは
--   テーブルの全操作と関数の実行が不可。
--
-- DB 障害時の挙動:
--   RPC が失敗した場合、API 側はリクエストを拒否する（レート制限を迂回させない）。

-- 1. レート制限記録テーブル
CREATE TABLE public.signup_rate_limits (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  email_hash text NOT NULL,
  ip_hash    text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX signup_rate_limits_email_created_idx
  ON public.signup_rate_limits (email_hash, created_at DESC);

CREATE INDEX signup_rate_limits_ip_created_idx
  ON public.signup_rate_limits (ip_hash, created_at DESC);

ALTER TABLE public.signup_rate_limits ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.signup_rate_limits FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT, INSERT ON TABLE public.signup_rate_limits TO service_role;

-- 2. レート制限チェック関数
--    戻り値 result: ok / email_too_soon / email_daily_limit / ip_hourly_limit
--
--    排他制御:
--      メール単位とIP単位の両方に advisory xact lock を取る。
--      名前空間を分けたうえで（第1引数: 1=メール, 2=IP）、
--      常にメール → IP の順で取得することでデッドロックを防止する。
--      制限チェックと試行記録は同一トランザクション内で実行される。
CREATE OR REPLACE FUNCTION public.check_signup_rate_limit(
  p_email_hash text,
  p_ip_hash    text
)
RETURNS TABLE (result text)
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_last_email  timestamptz;
  v_email_count integer;
  v_ip_count    integer;
BEGIN
  -- 同一メール・同一IPの同時リクエストで制限がすり抜けないよう advisory lock を取る。
  -- 名前空間を分けて取得順序を固定し、デッドロックを防止する。
  -- トランザクション終了時に自動解放される（xact lock）。
  PERFORM pg_advisory_xact_lock(1, hashtext(p_email_hash));
  PERFORM pg_advisory_xact_lock(2, hashtext(p_ip_hash));

  -- メール単位の制限
  SELECT max(r.created_at),
         count(*) FILTER (WHERE r.created_at > now() - interval '24 hours')
    INTO v_last_email, v_email_count
    FROM public.signup_rate_limits r
   WHERE r.email_hash = p_email_hash;

  IF v_last_email IS NOT NULL AND v_last_email > now() - interval '60 seconds' THEN
    RETURN QUERY SELECT 'email_too_soon'::text;
    RETURN;
  END IF;

  IF v_email_count >= 5 THEN
    RETURN QUERY SELECT 'email_daily_limit'::text;
    RETURN;
  END IF;

  -- IP 単位の制限
  SELECT count(*)
    INTO v_ip_count
    FROM public.signup_rate_limits r
   WHERE r.ip_hash = p_ip_hash
     AND r.created_at > now() - interval '1 hour';

  IF v_ip_count >= 10 THEN
    RETURN QUERY SELECT 'ip_hourly_limit'::text;
    RETURN;
  END IF;

  -- 制限内：試行を記録する（同一トランザクション内）
  INSERT INTO public.signup_rate_limits (email_hash, ip_hash)
  VALUES (p_email_hash, p_ip_hash);

  RETURN QUERY SELECT 'ok'::text;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.check_signup_rate_limit(text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.check_signup_rate_limit(text, text) TO service_role;

-- 3. 既存ユーザーの再送判定関数
--    確認メール再送の可否を判定するために、auth.users から最小限の情報を返す。
--    結果は account_type（text, nullable）と is_confirmed（boolean）のみ。
--    メールアドレスは引数として受け取るが保存しない。
--
--    SECURITY DEFINER を使用する理由:
--      auth.users は auth スキーマにあり、service_role から直接 SELECT できない。
--      この関数は postgres（マイグレーション実行者）が所有し、postgres の権限で
--      auth.users を参照する。EXECUTE は service_role のみに付与する。
--      返却する情報は認可判定に必要な最小限（account_type と確認有無）に限定する。
CREATE OR REPLACE FUNCTION public.lookup_signup_user_for_resend(p_email text)
RETURNS TABLE (account_type text, is_confirmed boolean)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  RETURN QUERY
  SELECT
    (u.raw_app_meta_data->>'account_type')::text,
    (u.email_confirmed_at IS NOT NULL)
  FROM auth.users u
  WHERE lower(u.email) = lower(p_email)
  LIMIT 1;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.lookup_signup_user_for_resend(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lookup_signup_user_for_resend(text) TO service_role;

-- 適用後の確認クエリ（手動・読み取り専用）:
--
--   SELECT p.oid::regprocedure, p.prosecdef, p.proacl FROM pg_proc p
--   WHERE p.proname IN ('check_signup_rate_limit', 'lookup_signup_user_for_resend');
--   → check_signup_rate_limit: prosecdef = false
--   → lookup_signup_user_for_resend: prosecdef = true
--   → いずれも proacl に anon / authenticated / PUBLIC が無いこと
--
--   SELECT grantee, privilege_type FROM information_schema.role_table_grants
--   WHERE table_name = 'signup_rate_limits';
--   → service_role の SELECT / INSERT のみ
--
-- ロールバック（必要な場合のみ手動実行）:
--   DROP FUNCTION IF EXISTS public.lookup_signup_user_for_resend(text);
--   DROP FUNCTION IF EXISTS public.check_signup_rate_limit(text, text);
--   DROP TABLE IF EXISTS public.signup_rate_limits;

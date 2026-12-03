-- 会社メール（営業用メール）の独立した所有確認と、確認結果による自動公開
--
-- 目的:
--   ログイン用メール（Supabase Auth）とは別に、営業プロフィールに登録した会社メール
--   （salesperson_profiles.application_email）へ確認メールを送り、本人のボタン操作で所有を確認する。
--   確認済みの会社メールのドメインが、選択した会社の登録ドメイン（companies.domains）と一致した場合のみ
--   is_verified = true とし、運営確認待ち（pending）なら active にする。
--
-- このマイグレーションで行うこと:
--   1. salesperson_profiles に company_email_verified_at を追加（既存行は NULL のまま。一括補完しない）
--   2. 確認用トークン管理テーブル company_email_verifications を追加（サーバー専用。anon / authenticated は権限なし）
--   3. 会社情報の本人変更防止トリガー関数に company_email_verified_at を追加
--   4. 送信受付関数 issue_company_email_verification（再送制限・旧トークン失効を行の排他ロック下で実行）
--   5. 確認関数 confirm_company_email（営業の行をロックしてからトークンを使用済みにし、確認日時記録・公開判定を1トランザクションで実行）
--
-- 権限の考え方:
--   - 関数は SECURITY INVOKER とし、EXECUTE は service_role のみに付与する（サーバーの API からのみ実行）。
--     anon / authenticated から呼べず、仮に呼べてもテーブル権限がないため処理できない。
--   - service_role は auth.uid() が NULL となり、既存トリガー block_status_self_approve を通過する
--     （20261021064226 の調査結果による）。prevent_salesperson_company_change は current_user で判定するため
--     service_role は対象外。
--
-- 既存データへの影響:
--   既存行の status / is_verified / application_email は変更しない。
--   旧 is_verified（ログイン用メールのドメイン一致で付いたもの）は company_email_verified_at が NULL のまま残る。
--
-- 適用前に本番で確認すること（読み取り専用）:
--   - companies.domains の型（text[] / jsonb）と、値が小文字で保存されているか
--       SELECT data_type, udt_name FROM information_schema.columns
--       WHERE table_schema = 'public' AND table_name = 'companies' AND column_name = 'domains';
--   - authenticated の salesperson_profiles への SELECT が表単位か列単位か
--       SELECT privilege_type FROM information_schema.role_table_grants
--       WHERE table_schema = 'public' AND table_name = 'salesperson_profiles' AND grantee = 'authenticated';
--       SELECT column_name FROM information_schema.column_privileges
--       WHERE table_schema = 'public' AND table_name = 'salesperson_profiles'
--         AND grantee = 'authenticated' AND privilege_type = 'SELECT';
--   - salesperson_profiles.status の CHECK 制約の有無と許可値

-- 1. 会社メールの確認日時
ALTER TABLE public.salesperson_profiles
  ADD COLUMN company_email_verified_at timestamptz;

-- 本人・管理者の画面（dashboard の select('*')、管理画面）が列単位の SELECT 権限でも読めるようにする。
-- 行の範囲は既存の RLS（本人と管理者のみ）で制限される。anon には付与しない。
GRANT SELECT (company_email_verified_at) ON public.salesperson_profiles TO authenticated;

-- 2. 確認用トークン（平文は保存せず SHA-256 のハッシュのみ保存）
CREATE TABLE public.company_email_verifications (
  id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  salesperson_id uuid NOT NULL REFERENCES public.salesperson_profiles(id) ON DELETE CASCADE,
  email          text NOT NULL,
  token_hash     text NOT NULL UNIQUE CHECK (token_hash ~ '^[0-9a-f]{64}$'),
  expires_at     timestamptz NOT NULL,
  created_at     timestamptz NOT NULL DEFAULT now(),
  used_at        timestamptz,
  invalidated_at timestamptz
);

CREATE INDEX company_email_verifications_salesperson_created_idx
  ON public.company_email_verifications (salesperson_id, created_at DESC);

ALTER TABLE public.company_email_verifications ENABLE ROW LEVEL SECURITY;
-- ポリシーは作らない（anon / authenticated からは常に0件）。Supabase の既定権限も剥奪する。
-- service_role も既定権限（ALL）を一度剥奪し、アプリと関数が使う SELECT / INSERT / UPDATE だけを付与する
-- （DELETE / TRUNCATE 等の呼び出し元は無い。営業削除時の ON DELETE CASCADE は参照整合性の内部処理で行われ、service_role の DELETE 権限は不要）
REVOKE ALL ON TABLE public.company_email_verifications FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT, INSERT, UPDATE ON TABLE public.company_email_verifications TO service_role;

-- 3. 会社情報の本人変更防止に company_email_verified_at を追加（20261021064226 の関数を置き換え）
CREATE OR REPLACE FUNCTION public.prevent_salesperson_company_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  -- service_role（登録 API）・postgres（SQL エディタ）は対象外
  IF current_user NOT IN ('authenticated', 'anon') THEN
    RETURN NEW;
  END IF;

  IF NEW.company_id                IS DISTINCT FROM OLD.company_id
  OR NEW.company_name              IS DISTINCT FROM OLD.company_name
  OR NEW.application_company_name  IS DISTINCT FROM OLD.application_company_name
  OR NEW.application_email         IS DISTINCT FROM OLD.application_email
  OR NEW.company_email_verified_at IS DISTINCT FROM OLD.company_email_verified_at
  OR NEW.user_id                   IS DISTINCT FROM OLD.user_id THEN
    RAISE EXCEPTION 'permission denied: company information can only be changed by the operator'
      USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END;
$$;

-- 4. 確認メールの送信受付
--    戻り値 result: issued / not_found / no_email / already_verified / too_soon / daily_limit
CREATE OR REPLACE FUNCTION public.issue_company_email_verification(
  p_salesperson_id uuid,
  p_token_hash     text
)
RETURNS TABLE (result text, verification_id uuid, email text)
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_email       text;
  v_verified_at timestamptz;
  v_last        timestamptz;
  v_count       integer;
  v_id          uuid;
BEGIN
  -- 同じ営業への同時送信で再送制限がずれないよう、営業の行を排他ロックする
  SELECT lower(trim(sp.application_email)), sp.company_email_verified_at
    INTO v_email, v_verified_at
    FROM public.salesperson_profiles sp
   WHERE sp.id = p_salesperson_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RETURN QUERY SELECT 'not_found'::text, NULL::uuid, NULL::text;
    RETURN;
  END IF;
  IF v_email IS NULL OR v_email = '' THEN
    RETURN QUERY SELECT 'no_email'::text, NULL::uuid, NULL::text;
    RETURN;
  END IF;
  IF v_verified_at IS NOT NULL THEN
    RETURN QUERY SELECT 'already_verified'::text, NULL::uuid, NULL::text;
    RETURN;
  END IF;

  SELECT max(v.created_at),
         count(*) FILTER (WHERE v.created_at > now() - interval '24 hours')
    INTO v_last, v_count
    FROM public.company_email_verifications v
   WHERE v.salesperson_id = p_salesperson_id;

  IF v_last IS NOT NULL AND v_last > now() - interval '60 seconds' THEN
    RETURN QUERY SELECT 'too_soon'::text, NULL::uuid, NULL::text;
    RETURN;
  END IF;
  IF v_count >= 5 THEN
    RETURN QUERY SELECT 'daily_limit'::text, NULL::uuid, NULL::text;
    RETURN;
  END IF;

  -- 未使用の古いトークンは失効させ、有効なトークンを常に1つにする
  UPDATE public.company_email_verifications v
     SET invalidated_at = now()
   WHERE v.salesperson_id = p_salesperson_id
     AND v.used_at IS NULL
     AND v.invalidated_at IS NULL;

  INSERT INTO public.company_email_verifications (salesperson_id, email, token_hash, expires_at)
  VALUES (p_salesperson_id, v_email, p_token_hash, now() + interval '24 hours')
  RETURNING id INTO v_id;

  RETURN QUERY SELECT 'issued'::text, v_id, v_email;
END;
$$;

-- 5. 会社メールの確認と公開判定
--    戻り値: invalid / published / verified / verified_pending
--      published        … 確認済み＋ドメイン一致で pending から active にした
--      verified         … 確認済み。状態は変更していない（active・admin_hidden 等。ドメイン一致の有無は is_verified）
--      verified_pending … 確認済みだがドメイン不一致・未登録のため pending のまま
--    ロック順序: issue_company_email_verification と同じく「営業の行 → トークン行」とする（デッドロック防止）
CREATE OR REPLACE FUNCTION public.confirm_company_email(p_token_hash text)
RETURNS text
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_salesperson_id uuid;
  v_email          text;
  v_status         text;
  v_current_email  text;
  v_company_id     uuid;
  v_domains        jsonb;
  v_domain_match   boolean;
BEGIN
  -- (1) ロックせずに対象の営業を特定する。
  --     ここでの条件は無効なトークンで営業の行をロックしないための事前絞り込みで、最終判定は (3) で行う
  SELECT v.salesperson_id
    INTO v_salesperson_id
    FROM public.company_email_verifications v
   WHERE v.token_hash = p_token_hash
     AND v.used_at IS NULL
     AND v.invalidated_at IS NULL
     AND v.expires_at > now();

  IF NOT FOUND THEN
    RETURN 'invalid';
  END IF;

  -- (2) 営業の行を先に排他ロックする（送信受付・他の確認処理と直列化される）
  SELECT sp.status, lower(trim(sp.application_email)), sp.company_id
    INTO v_status, v_current_email, v_company_id
    FROM public.salesperson_profiles sp
   WHERE sp.id = v_salesperson_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RETURN 'invalid';
  END IF;

  -- (3) 営業の行のロック下で、未使用・未失効・期限内を改めて判定し、成立した場合のみ使用済みにする
  --     （(1) の後に再送で失効・別の確認で使用済みになった場合はここで 0 件となる）
  --     期限はロック待ちの後の実時刻（clock_timestamp）で判定し、待機中に期限切れになったトークンを認証しない
  UPDATE public.company_email_verifications v
     SET used_at = now()
   WHERE v.token_hash = p_token_hash
     AND v.salesperson_id = v_salesperson_id
     AND v.used_at IS NULL
     AND v.invalidated_at IS NULL
     AND v.expires_at > clock_timestamp()
  RETURNING v.email INTO v_email;

  IF NOT FOUND THEN
    RETURN 'invalid';
  END IF;

  -- 送信後に会社メールが変更されていたら、このトークンでは確認しない（トークンは使用済みのまま）
  IF v_current_email IS DISTINCT FROM v_email THEN
    RETURN 'invalid';
  END IF;

  -- companies.domains の型（text[] / jsonb）に依存しないよう jsonb にそろえて比較する
  SELECT to_jsonb(c.domains) INTO v_domains
    FROM public.companies c
   WHERE c.id = v_company_id;

  v_domain_match :=
    v_company_id IS NOT NULL
    AND split_part(v_email, '@', 2) <> ''
    AND COALESCE(v_domains ? split_part(v_email, '@', 2), false);

  UPDATE public.salesperson_profiles sp
     SET company_email_verified_at = now(),
         is_verified = v_domain_match,
         -- 自動で active にするのは pending のみ。admin_hidden / suspended / rejected / active は変更しない
         status = CASE WHEN v_domain_match AND sp.status = 'pending' THEN 'active' ELSE sp.status END
   WHERE sp.id = v_salesperson_id;

  UPDATE public.company_email_verifications v
     SET invalidated_at = now()
   WHERE v.salesperson_id = v_salesperson_id
     AND v.used_at IS NULL
     AND v.invalidated_at IS NULL;

  IF v_domain_match AND v_status = 'pending' THEN
    RETURN 'published';
  ELSIF v_status = 'pending' THEN
    RETURN 'verified_pending';
  END IF;
  RETURN 'verified';
END;
$$;

REVOKE EXECUTE ON FUNCTION public.issue_company_email_verification(uuid, text) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.confirm_company_email(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.issue_company_email_verification(uuid, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.confirm_company_email(text) TO service_role;

-- 適用後の確認クエリ（手動・読み取り専用）:
--   SELECT p.oid::regprocedure, p.prosecdef, p.proacl FROM pg_proc p
--   WHERE p.proname IN ('issue_company_email_verification', 'confirm_company_email');
--   → prosecdef = false、proacl に anon / authenticated / PUBLIC が無いこと
--   SELECT grantee, privilege_type FROM information_schema.role_table_grants
--   WHERE table_name = 'company_email_verifications';
--   → service_role のみ
--
-- ロールバック（必要な場合のみ手動実行。必ず 1 トランザクションで実行する）
--
-- 注意:
--   - 確認処理で変更された status / is_verified は元に戻らない（データとして残る）。
--   - company_email_verifications のトークン、company_email_verified_at の値は失われる。
--   - アプリ側（register-profile の再送信時の company_email_verified_at 更新、
--     /api/salesperson/company-email/*）を先に旧版へ戻すか停止してから実行する。
--
-- BEGIN;
--
-- -- (1) 会社情報の本人変更防止トリガー関数を 20261021064226 の定義に戻す。
-- --     company_email_verified_at を参照しない定義に戻してから列を削除すること。
-- --     順序を逆にすると、本人による salesperson_profiles の UPDATE が全件エラーになる。
-- CREATE OR REPLACE FUNCTION public.prevent_salesperson_company_change()
-- RETURNS trigger
-- LANGUAGE plpgsql
-- SECURITY INVOKER
-- SET search_path = ''
-- AS $$
-- BEGIN
--   -- service_role（登録 API）・postgres（SQL エディタ）は対象外
--   IF current_user NOT IN ('authenticated', 'anon') THEN
--     RETURN NEW;
--   END IF;
--
--   IF NEW.company_id               IS DISTINCT FROM OLD.company_id
--   OR NEW.company_name             IS DISTINCT FROM OLD.company_name
--   OR NEW.application_company_name IS DISTINCT FROM OLD.application_company_name
--   OR NEW.application_email        IS DISTINCT FROM OLD.application_email
--   OR NEW.user_id                  IS DISTINCT FROM OLD.user_id THEN
--     RAISE EXCEPTION 'permission denied: company information can only be changed by the operator'
--       USING ERRCODE = '42501';
--   END IF;
--
--   RETURN NEW;
-- END;
-- $$;
--
-- -- (2) 確認用の関数を削除
-- DROP FUNCTION IF EXISTS public.confirm_company_email(text);
-- DROP FUNCTION IF EXISTS public.issue_company_email_verification(uuid, text);
--
-- -- (3) トークンテーブルを削除（インデックス・権限も同時に削除される）
-- DROP TABLE IF EXISTS public.company_email_verifications;
--
-- -- (4) 最後に列を削除（列単位の GRANT も同時に削除される）
-- ALTER TABLE public.salesperson_profiles DROP COLUMN IF EXISTS company_email_verified_at;
--
-- COMMIT;
--
-- ロールバック後の確認:
--   SELECT pg_get_functiondef('public.prevent_salesperson_company_change'::regprocedure);
--   → company_email_verified_at を含まないこと
--   SELECT tgname, tgenabled FROM pg_trigger
--   WHERE tgrelid = 'public.salesperson_profiles'::regclass AND NOT tgisinternal;
--   → block_company_self_change / block_status_self_approve / sync_salesperson_name_fields が有効

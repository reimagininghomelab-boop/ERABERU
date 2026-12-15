-- P1-10-3-3 認証のブランド・法人関係検証を追加
--
-- 目的:
--   confirm_company_email の自動所属認証（is_verified = true、pending → active）を、
--   登録済みブランド + 登録済み法人 + company_brands 関係 + ドメイン完全一致の
--   すべてを満たす場合に限定する。
--   未登録ブランド（application_brand_name 設定あり）は管理者確認待ちとする。
--   既存ブランド未設定営業（brand_id = NULL, application_brand_name = NULL）は
--   旧動作（ドメイン一致のみで自動認証）を維持する。
--
-- 変更内容:
--   1. confirm_company_email: brand_id・application_brand_name・company_brands を検証に追加
--   2. prevent_salesperson_company_change: brand_id・application_brand_name を保護対象に追加
--   3. invalidate_tokens_on_affiliation_change: 所属情報変更時にトークンを自動失効（AFTER UPDATE）
--
-- 既存機能の維持:
--   - トークン管理（発行・使用済み・失効・有効期限24時間）
--   - 排他ロック順序（営業の行 → トークン行）
--   - 60秒再送間隔・24時間5回制限（issue 側。本 migration では変更なし）
--   - service_role 限定実行（GRANT/REVOKE は既存のまま維持）
--   - 戻り値互換性（published / verified / verified_pending / invalid）
--   - issue_company_email_verification は変更なし
--
-- 既存データへの影響:
--   - 認証済み営業の is_verified / status は変更しない（本 migration は関数定義の置き換えのみ）
--   - 既存ブランド未設定営業（brand_id = NULL, application_brand_name = NULL）は旧動作を維持
--
-- 自動所属認証の判定ロジック（v_can_auto_verify）:
--   以下のすべてを満たす場合に is_verified = true かつ pending → active:
--     (a) 登録済み法人が選択されている（company_id IS NOT NULL）
--     (b) メールにドメインが含まれている
--     (c) companies.domains にドメインが完全一致する
--     (d) 以下のいずれか:
--         - レガシー: brand_id = NULL AND application_brand_name = NULL（旧動作維持）
--         - 新規: brand_id IS NOT NULL AND company_brands に (company_id, brand_id) の関係が存在
--   未登録ブランド（application_brand_name が設定されている）の場合:
--     ドメイン一致であっても is_verified = false、status は変更しない（管理者確認待ち）
--
-- 既存の防御（本 migration では変更しない）:
--   - authenticated の INSERT 権限は 20261021064226 で剥奪済み
--   - DELETE / TRUNCATE / TRIGGER / REFERENCES は 20261105120000 で剥奪済み
--   - is_verified / status は block_status_self_approve トリガーで保護済み
--   - authenticated に残る権限は SELECT / UPDATE のみ
--
-- 所属情報変更とトークン失効の原子性:
--   invalidate_tokens_on_affiliation_change トリガー（本 migration で追加）により、
--   salesperson_profiles の所属情報 UPDATE と company_email_verifications の失効が
--   同一トランザクション内で実行される。API 側の明示的なトークン失効は冗長になるが、
--   防御的に維持してもよい（STEP3-3 への申し送り）。
--   ロック順序: salesperson_profiles UPDATE → AFTER UPDATE → company_email_verifications UPDATE
--   既存の「営業の行 → トークン行」の順序と一致。デッドロックなし。

-- ============================================================
-- 1. confirm_company_email の更新
-- ============================================================
CREATE OR REPLACE FUNCTION public.confirm_company_email(p_token_hash text)
RETURNS text
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_salesperson_id  uuid;
  v_email           text;
  v_status          text;
  v_current_email   text;
  v_company_id      uuid;
  v_brand_id        uuid;
  v_app_brand_name  text;
  v_domains         jsonb;
  v_can_auto_verify boolean;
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
  SELECT sp.status,
         lower(trim(sp.application_email)),
         sp.company_id,
         sp.brand_id,
         sp.application_brand_name
    INTO v_status,
         v_current_email,
         v_company_id,
         v_brand_id,
         v_app_brand_name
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

  -- 自動所属認証の判定
  v_can_auto_verify :=
    v_company_id IS NOT NULL
    AND split_part(v_email, '@', 2) <> ''
    AND COALESCE(v_domains ? split_part(v_email, '@', 2), false)
    AND (
      -- レガシー: ブランド情報なし → 既存動作（ドメイン一致で自動認証）
      (v_brand_id IS NULL AND v_app_brand_name IS NULL)
      OR
      -- 新規: 登録済みブランド かつ company_brands に正当な関係が存在
      (v_brand_id IS NOT NULL AND EXISTS (
        SELECT 1 FROM public.company_brands cb
         WHERE cb.company_id = v_company_id
           AND cb.brand_id = v_brand_id
      ))
    );

  UPDATE public.salesperson_profiles sp
     SET company_email_verified_at = now(),
         is_verified = v_can_auto_verify,
         -- 自動で active にするのは pending のみ。admin_hidden / suspended / rejected / active は変更しない
         status = CASE WHEN v_can_auto_verify AND sp.status = 'pending' THEN 'active' ELSE sp.status END
   WHERE sp.id = v_salesperson_id;

  UPDATE public.company_email_verifications v
     SET invalidated_at = now()
   WHERE v.salesperson_id = v_salesperson_id
     AND v.used_at IS NULL
     AND v.invalidated_at IS NULL;

  IF v_can_auto_verify AND v_status = 'pending' THEN
    RETURN 'published';
  ELSIF v_status = 'pending' THEN
    RETURN 'verified_pending';
  END IF;
  RETURN 'verified';
END;
$$;

-- ============================================================
-- 2. prevent_salesperson_company_change にブランド列を追加
-- ============================================================
-- is_verified は追加しない（block_status_self_approve トリガーで管理者 UUID を許可する
-- 形で既に保護されており、ここに追加すると管理者の手動認証がブロックされる）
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
  OR NEW.brand_id                  IS DISTINCT FROM OLD.brand_id
  OR NEW.application_brand_name    IS DISTINCT FROM OLD.application_brand_name
  OR NEW.user_id                   IS DISTINCT FROM OLD.user_id THEN
    RAISE EXCEPTION 'permission denied: company information can only be changed by the operator'
      USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END;
$$;

-- トリガー自体の再作成は不要（同名関数の置き換えで既存トリガーに反映される）
-- 既存トリガー: block_company_self_change BEFORE UPDATE ON salesperson_profiles

-- ============================================================
-- 3. 所属情報変更時のトークン自動失効（AFTER UPDATE トリガー）
-- ============================================================
-- 認証対象の5項目（application_email, company_id, brand_id,
-- application_company_name, application_brand_name）のいずれかが実質変更された場合、
-- 未使用の認証トークンを同一トランザクション内で失効させる。
-- これにより、API 側のプロフィール更新とトークン失効の原子性が DB レベルで保証される。
-- ロック順序: salesperson_profiles UPDATE → AFTER UPDATE → company_email_verifications UPDATE
-- 既存の「営業の行 → トークン行」の順序と一致する。
-- 全ロール対象（authenticated の所属変更は block_company_self_change でブロックされるため、
-- 実質 service_role / postgres のみが到達する）。
CREATE OR REPLACE FUNCTION public.invalidate_tokens_on_affiliation_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  IF NEW.application_email         IS DISTINCT FROM OLD.application_email
  OR NEW.company_id                IS DISTINCT FROM OLD.company_id
  OR NEW.brand_id                  IS DISTINCT FROM OLD.brand_id
  OR NEW.application_company_name  IS DISTINCT FROM OLD.application_company_name
  OR NEW.application_brand_name    IS DISTINCT FROM OLD.application_brand_name THEN

    UPDATE public.company_email_verifications
       SET invalidated_at = now()
     WHERE salesperson_id = NEW.id
       AND used_at IS NULL
       AND invalidated_at IS NULL;
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER invalidate_tokens_on_affiliation_change
  AFTER UPDATE ON public.salesperson_profiles
  FOR EACH ROW
  EXECUTE FUNCTION public.invalidate_tokens_on_affiliation_change();

-- GRANT/REVOKE の変更なし（既存の service_role 限定実行を維持）

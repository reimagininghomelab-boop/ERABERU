-- P1-10-3-3 STEP5-2-3 ① 所属状態・FC区分の追加と無所属営業の公開防止
--
-- 【ドラフト】dev 未適用。適用はユーザーが dev の SQL Editor で行う。
-- 設計の正本: docs/p1-10-3-3/step5-2-2-final-design.md §3-1〜§3-4
-- レビュー:   docs/p1-10-3-3/step5-2-3-migration-review.md
--
-- 目的:
--   1. 所属状態 affiliation_status（affiliated / unaffiliated）と
--      FC区分 application_fc_type（non_fc / fc、NULL は申告なし）を追加する
--   2. 無所属の営業が公開（active）・企業認証済み・所属情報ありの状態にならないことを
--      CHECK 制約で保証する。管理画面の承認（status を直接 active に更新）や
--      SQL Editor・service_role による更新も含め、すべての更新経路に効く
--   3. 所属状態・FC区分を、本人による直接変更の防止とトークン自動失効の対象に加える
--   4. 公開ビューの公開条件に affiliation_status = 'affiliated' を加える（多層防御）
--
-- 適用方法（重要）:
--   本ファイルと 20261210000100_p1_10_3_3_affiliation_log.sql を、
--   SQL Editor の1回の実行で次の形にまとめて適用する（①と②の間に所属変更記録の空白を作らない）:
--     BEGIN;
--     <本ファイルの全文>
--     <20261210000100 の全文>
--     COMMIT;
--   途中でエラーになった場合はすべて取り消される（ROLLBACK される）。
--   適用前に docs/p1-10-3-3/step5-2-3-precheck.sql を実行し、すべて期待値であることを確認する。
--
-- 既存データへの影響:
--   - 既存の営業は DEFAULT により affiliation_status = 'affiliated' になる（在籍確認済みの意味ではない）
--   - application_fc_type は既存行すべて NULL（company_brands から推定して補完しない）
--   - is_visible・status・is_verified・所属列・会社メールは変更しない
--   - ブランド欠損（6件）・法人IDと未登録法人名の併存（active 2件）はレガシーとしてそのまま維持する
--   - 既存の口コミ・QRトークン・確認トークンは変更しない
--   - 公開ビューの列・列順・型は変えない。対象行は既存営業が全員 affiliated のため変わらない
--
-- 変更しないもの:
--   prevent_salesperson_status_change（block_status_self_approve）・issue_company_email_verification・
--   QR口コミ RPC・RLS ポリシー・テーブル／列の GRANT・offers
--
-- CHECK 制約と NULL:
--   CHECK 制約は式が NULL のとき成立とみなされる。すべての条件を NULL でも真偽が確定する形
--   （IS NULL / IS FALSE / IS DISTINCT FROM）で書き、NULL による迂回を防ぐ。
--   - is_verified は NULL 許容（Q22）。無所属では IS FALSE を要求し、NULL も違反にする
--   - status は NOT NULL（Q22）だが、念のため IS DISTINCT FROM で書く
--
-- ロック:
--   ALTER TABLE は salesperson_profiles に ACCESS EXCLUSIVE ロックを取る（CHECK の検証は全行走査。
--   dev 7件・本番も小規模のため短時間）。長時間の待ちで他の処理を止めないよう lock_timeout を設定する。
--   関数・ビューの置き換えは実行中のトランザクションとの競合のみ。

SET LOCAL lock_timeout = '5s';

-- ============================================================
-- 1. 列の追加
-- ============================================================
ALTER TABLE public.salesperson_profiles
  ADD COLUMN affiliation_status  text NOT NULL DEFAULT 'affiliated',
  ADD COLUMN application_fc_type text;

COMMENT ON COLUMN public.salesperson_profiles.affiliation_status IS
  '所属状態（affiliated / unaffiliated）。登録情報上の区分で、在籍確認済みを意味しない。'
  ' unaffiliated は公開・企業認証・所属情報を持てない（CHECK 制約）';
COMMENT ON COLUMN public.salesperson_profiles.application_fc_type IS
  'FC区分（入力分岐の2区分）。non_fc = 本部・直営・グループ会社、fc = FC加盟店・地域販売会社。'
  ' NULL は申告なし。法人とブランドの関係種別は company_brands.relationship_type を正とする';

-- ============================================================
-- 2. company_name の NOT NULL 解除（所属ありの必須は CHECK (3) で維持）
-- ============================================================
ALTER TABLE public.salesperson_profiles
  ALTER COLUMN company_name DROP NOT NULL;

-- ============================================================
-- 3. CHECK 制約
-- ============================================================
-- (1) 所属状態の値（NOT NULL と合わせて NULL を許さない）
ALTER TABLE public.salesperson_profiles
  ADD CONSTRAINT salesperson_profiles_affiliation_status_check
  CHECK (affiliation_status IN ('affiliated', 'unaffiliated'));

-- (2) FC区分の値（NULL は申告なしとして許容）
ALTER TABLE public.salesperson_profiles
  ADD CONSTRAINT salesperson_profiles_application_fc_type_check
  CHECK (application_fc_type IS NULL OR application_fc_type IN ('non_fc', 'fc'));

-- (3) 会社名: 所属ありは必須、無所属は NULL（両分岐とも NULL にならない式）
ALTER TABLE public.salesperson_profiles
  ADD CONSTRAINT salesperson_profiles_company_name_by_affiliation_check
  CHECK (
       (affiliation_status = 'affiliated'   AND company_name IS NOT NULL)
    OR (affiliation_status = 'unaffiliated' AND company_name IS NULL)
  );

-- (4) 無所属の整合性（is_visible は本人の公開意思のため含めない。R4 案(c)）
ALTER TABLE public.salesperson_profiles
  ADD CONSTRAINT salesperson_profiles_unaffiliated_consistency_check
  CHECK (
    affiliation_status = 'affiliated'
    OR (
          status IS DISTINCT FROM 'active'
      AND is_verified IS FALSE
      AND company_id IS NULL
      AND application_company_name IS NULL
      AND brand_id IS NULL
      AND application_brand_name IS NULL
      AND application_fc_type IS NULL
      AND application_email IS NULL
      AND company_email_verified_at IS NULL
    )
  );

-- ============================================================
-- 4. 本人・管理者（authenticated）による所属情報の直接変更の防止
-- ============================================================
-- 20261209000000 の定義に affiliation_status・application_fc_type を追加する。
-- SECURITY INVOKER のため current_user は PostgREST が SET LOCAL ROLE で切り替えた
-- リクエストロール（authenticated / anon / service_role）になる。
-- is_verified は追加しない（block_status_self_approve で管理者 UUID を許可する形で保護済み）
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
  OR NEW.affiliation_status        IS DISTINCT FROM OLD.affiliation_status
  OR NEW.application_fc_type       IS DISTINCT FROM OLD.application_fc_type
  OR NEW.user_id                   IS DISTINCT FROM OLD.user_id THEN
    RAISE EXCEPTION 'permission denied: company information can only be changed by the operator'
      USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END;
$$;

-- ============================================================
-- 5. 所属変更時の確認トークン自動失効（5項目 → 7項目）
-- ============================================================
-- 無所属への変更（application_email も NULL になる）・FC区分の変更で、
-- 未使用トークンを同じトランザクションで失効させる。
-- ロック順序: salesperson_profiles UPDATE → AFTER UPDATE → company_email_verifications UPDATE
-- （既存の「営業の行 → トークン行」の順序と同じ）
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
  OR NEW.application_brand_name    IS DISTINCT FROM OLD.application_brand_name
  OR NEW.affiliation_status        IS DISTINCT FROM OLD.affiliation_status
  OR NEW.application_fc_type       IS DISTINCT FROM OLD.application_fc_type THEN

    UPDATE public.company_email_verifications
       SET invalidated_at = now()
     WHERE salesperson_id = NEW.id
       AND used_at IS NULL
       AND invalidated_at IS NULL;
  END IF;

  RETURN NEW;
END;
$$;

-- ============================================================
-- 6. confirm_company_email に所属状態の防御的条件を追加
-- ============================================================
-- 20261209000000 の定義からの変更点:
--   - affiliation_status を営業の行のロック下で取得する
--   - 無所属なら 'invalid' を返す（トークンは使用済みのまま。会社メールの確認状態を設定しない）
--   - v_can_auto_verify に affiliation_status = 'affiliated' を追加
-- 無所属は application_email が NULL のため、現行でも「メール不一致」で 'invalid' になる。
-- 本変更は CHECK (4) 違反の例外（500）ではなく 'invalid' で終わらせるための防御。
-- SECURITY INVOKER・search_path・戻り値・ロック順序・GRANT は変更しない
-- （CREATE OR REPLACE は既存の権限を維持する）
CREATE OR REPLACE FUNCTION public.confirm_company_email(p_token_hash text)
RETURNS text
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_salesperson_id     uuid;
  v_email              text;
  v_status             text;
  v_current_email      text;
  v_company_id         uuid;
  v_brand_id           uuid;
  v_app_brand_name     text;
  v_affiliation_status text;
  v_domains            jsonb;
  v_can_auto_verify    boolean;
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

  -- (2) 営業の行を先に排他ロックする（送信受付・他の確認処理・登録 API の更新と直列化される）
  SELECT sp.status,
         lower(trim(sp.application_email)),
         sp.company_id,
         sp.brand_id,
         sp.application_brand_name,
         sp.affiliation_status
    INTO v_status,
         v_current_email,
         v_company_id,
         v_brand_id,
         v_app_brand_name,
         v_affiliation_status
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

  -- 無所属の営業は会社メールの確認状態を持てない（CHECK (4)）。トークンは使用済みのまま終える
  IF v_affiliation_status IS DISTINCT FROM 'affiliated' THEN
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
    v_affiliation_status = 'affiliated'
    AND v_company_id IS NOT NULL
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
-- 7. 公開ビューの公開条件に所属状態を追加
-- ============================================================
-- 20261126010000 の定義に WHERE 条件を1つ加えるだけで、列・列順・型・式は変えない。
-- CREATE OR REPLACE VIEW はオーナー・GRANT を維持する。
-- 注意: WITH 句を書かない CREATE OR REPLACE VIEW はビューのオプション（reloptions）を置き換えるため、
--       事前確認（precheck P-05）で reloptions が NULL であることを確認してから適用する。

-- 置き換え前の列定義を保存し、置き換え後に一致を確認する（§8）
CREATE TEMP TABLE p1_10_3_3_view_cols_before ON COMMIT DROP AS
SELECT string_agg(a.attname || ':' || format_type(a.atttypid, a.atttypmod), ',' ORDER BY a.attnum) AS cols,
       (SELECT c.reloptions FROM pg_catalog.pg_class c
         WHERE c.oid = 'public.safe_salesperson_profiles'::regclass)                  AS reloptions
  FROM pg_catalog.pg_attribute a
 WHERE a.attrelid = 'public.safe_salesperson_profiles'::regclass
   AND a.attnum > 0
   AND NOT a.attisdropped;

CREATE OR REPLACE VIEW public.safe_salesperson_profiles AS
SELECT
  sp.id,
  COALESCE(c.name, sp.company_name)                             AS company_name,
  sp.status,
  (sp.is_verified AND sp.company_email_verified_at IS NOT NULL) AS is_verified,
  sp.department,
  sp.core_city,
  sp.available_prefectures,
  sp.specialty_styles,
  sp.qualifications,
  sp.sales_styles,
  sp.area_prefecture,
  sp.ai_summary,
  CASE
    WHEN sp.name_initials ~ '^[A-Za-z]\.[A-Za-z]\.$' THEN sp.name_initials
    ELSE NULL::text
  END                                                           AS name_initials,
  NULL::text                                                    AS profile_image_url
FROM  public.salesperson_profiles sp
LEFT JOIN public.companies c ON sp.company_id = c.id
WHERE sp.status    = 'active'
  AND sp.is_visible = true
  AND sp.affiliation_status = 'affiliated';

-- ============================================================
-- 8. 適用時の自己検証（失敗した場合は例外で全体を取り消す）
-- ============================================================
DO $$
DECLARE
  v_cols        text;
  v_cols_before text;
  v_opts_before text[];
  v_count       integer;
  v_bad         integer;
BEGIN
  SELECT b.cols, b.reloptions INTO v_cols_before, v_opts_before
    FROM pg_temp.p1_10_3_3_view_cols_before b;

  -- 置き換え前のビューにオプションがあった場合は、置き換えで失われるため中止する
  IF v_opts_before IS NOT NULL THEN
    RAISE EXCEPTION 'safe_salesperson_profiles had reloptions %, aborting', v_opts_before;
  END IF;

  -- 公開ビューの列・列順・型が置き換え前と同じで、14列であること
  SELECT string_agg(a.attname || ':' || format_type(a.atttypid, a.atttypmod), ',' ORDER BY a.attnum),
         count(*)
    INTO v_cols, v_count
    FROM pg_catalog.pg_attribute a
   WHERE a.attrelid = 'public.safe_salesperson_profiles'::regclass
     AND a.attnum > 0
     AND NOT a.attisdropped;

  IF v_cols IS DISTINCT FROM v_cols_before OR v_count <> 14 THEN
    RAISE EXCEPTION 'safe_salesperson_profiles columns changed: before=% after=%', v_cols_before, v_cols;
  END IF;

  -- 既存の営業がすべて affiliated で、会社名があること
  SELECT count(*) INTO v_bad
    FROM public.salesperson_profiles
   WHERE affiliation_status IS DISTINCT FROM 'affiliated'
      OR company_name IS NULL
      OR application_fc_type IS NOT NULL;

  IF v_bad <> 0 THEN
    RAISE EXCEPTION 'unexpected rows after migration: %', v_bad;
  END IF;
END;
$$;

-- ============================================================
-- 適用後の確認: docs/p1-10-3-3/step5-2-3-postcheck.sql（読み取り専用部分と BEGIN/ROLLBACK テスト）
-- ============================================================
--
-- ロールバック（必要な場合のみ。②を先に戻すこと）:
--   前提: 無所属の行が 0 件であること（company_name の NOT NULL を戻せないため）
--     SELECT count(*) FROM public.salesperson_profiles WHERE affiliation_status = 'unaffiliated';  → 0
--   BEGIN;
--   -- (a) 公開ビューを 20261126010000 の定義に戻す（WHERE の affiliation_status 条件を外す）
--   -- (b) 3関数を 20261209000000 の定義に戻す（同ファイルの CREATE OR REPLACE FUNCTION を再実行）
--   ALTER TABLE public.salesperson_profiles
--     DROP CONSTRAINT IF EXISTS salesperson_profiles_unaffiliated_consistency_check,
--     DROP CONSTRAINT IF EXISTS salesperson_profiles_company_name_by_affiliation_check,
--     DROP CONSTRAINT IF EXISTS salesperson_profiles_application_fc_type_check,
--     DROP CONSTRAINT IF EXISTS salesperson_profiles_affiliation_status_check;
--   ALTER TABLE public.salesperson_profiles ALTER COLUMN company_name SET NOT NULL;
--   ALTER TABLE public.salesperson_profiles
--     DROP COLUMN IF EXISTS application_fc_type,
--     DROP COLUMN IF EXISTS affiliation_status;
--   COMMIT;
--   ※ (a) を先に実行しないと、ビューが affiliation_status に依存しているため列を削除できない

-- P1-10-3-3 STEP5-2-3 ロールバック SQL
--
-- 【ドラフト】実行禁止（作成のみ）。ユーザーの判断・承認のもとで、必要な場合のみ実行する。
-- 設計の正本: docs/p1-10-3-3/step5-2-3-migration-review.md
--
-- 目的: migration ① と ② を適用した状態を、適用前の状態に戻す。
--
-- 実行方法:
--   本ファイルの全文を SQL Editor の1回の実行で実行する（BEGIN / COMMIT は本ファイルに含まれている。追加しない）。
--   安全チェックまたは復元後の自己検証に失敗した場合は、例外で全体が取り消され、何も反映されない。
--   エラーが表示された場合は、続けて ROLLBACK; を1回実行してから、エラー内容を共有する（再実行しない）。
--   実行中は dev のアプリを操作しない。
--
-- 順序: ② → ① の順に戻す（適用の逆順）。1つのトランザクションで行う。
--
-- 同時更新との競合の防止（ロック）:
--   安全チェックとロールバックの間に、別のトランザクションが営業プロフィール・所属変更記録を更新すると、
--   チェックの結果が古くなる。そのため、最初に対象を ACCESS EXCLUSIVE でロックし、COMMIT まで保持する。
--   ロックの順序: 公開ビュー → 営業プロフィール（ビューのロックにより、ビューが参照する companies も同じモードで
--   ロックされる）→ 所属変更記録。
--     - 公開ビューの読み取りは「ビュー → 営業プロフィール」の順にロックするため、ビューを先にロックする
--     - アプリの更新は「営業プロフィールの行 → 確認トークン・所属変更記録」の順にロックするため、
--       営業プロフィールを所属変更記録より先にロックする
--     - 確認トークン（company_email_verifications）はロックしない。本ロールバックはその行も構造も変更せず、
--       書き込む処理（送信受付・確認・トークン失効トリガー）はいずれも先に営業プロフィールの行をロックするため、
--       営業プロフィールのロックで止まる
--   lock_timeout は 5秒。ロックを取れない場合は失敗して全体が取り消される（再実行の前に原因を確認する）。
--
-- ロールバックを中止する状態（安全チェック。条件は変更しない）:
--   (1) 無所属の営業が存在する（company_name の NOT NULL を復元できない）
--   (2) company_name が NULL の営業が存在する（同上）
--   (3) application_fc_type が設定されている営業が存在する（申告値が失われる）
--   (4) baseline 以外の所属変更記録が蓄積されている（記録が失われる）
--   安全チェックをコメントアウトして実行することを、通常の復旧方法としない。
--   中止された場合は、該当データの退避・扱いをユーザーと決めてから、別途手順を作成して承認を得る。
--
-- 運用開始後のロールバックについて:
--   本番で無所属への変更や FC 区分の申告が行われた後は、本ファイルは安全チェックで中止される。
--   個別に影響を評価し、データの退避・扱いを決めたうえで、別の手順として承認を得る。
--
-- 復元する定義の出典（いずれも確定済み・本文はそのまま転記）:
--   公開ビュー: 20261126010000_b_restrict_profile_image_view_rpc.sql
--   3 関数:     20261209000000_p1_10_3_3_auth_brand_check.sql
--   dev の現行定義との一致: 適用前確認 P-04（改行コードを正規化した MD5 が 20261209000000 と一致）・
--   P-05（ビュー定義が 20261126010000 と一致）。復元後の自己検証で、3関数の MD5 が同じ値になることを確認する。

-- ============================================================
-- ロールバック前の確認（読み取り専用。任意。本ファイルの実行前に別途実行して状態を把握する）
-- ============================================================
--   SELECT
--     (SELECT count(*) FROM public.salesperson_profiles WHERE affiliation_status = 'unaffiliated') AS unaffiliated_count,
--     (SELECT count(*) FROM public.salesperson_profiles WHERE company_name IS NULL)                AS company_name_null_count,
--     (SELECT count(*) FROM public.salesperson_profiles WHERE application_fc_type IS NOT NULL)     AS fc_type_set_count,
--     (SELECT count(*) FROM public.salesperson_affiliation_log WHERE event_type <> 'baseline')     AS non_baseline_log_count;
--   SELECT p.proname, md5(replace(p.prosrc, E'\r\n', E'\n')) AS prosrc_md5_lf, p.proconfig
--     FROM pg_proc p
--    WHERE p.pronamespace = 'public'::regnamespace
--      AND p.proname IN ('confirm_company_email', 'prevent_salesperson_company_change',
--                        'invalidate_tokens_on_affiliation_change');

BEGIN;

SET LOCAL lock_timeout = '5s';

-- ============================================================
-- 1. ロック（COMMIT まで保持する）
-- ============================================================
LOCK TABLE public.safe_salesperson_profiles   IN ACCESS EXCLUSIVE MODE;
LOCK TABLE public.salesperson_profiles        IN ACCESS EXCLUSIVE MODE;
LOCK TABLE public.salesperson_affiliation_log IN ACCESS EXCLUSIVE MODE;

-- ============================================================
-- 2. 安全チェック（ロックの下で行う。1件でも該当すれば中止する）
-- ============================================================
DO $$
DECLARE
  v_unaffiliated integer;
  v_company_null integer;
  v_fc_type_set  integer;
  v_non_baseline integer;
BEGIN
  SELECT count(*)::int INTO v_unaffiliated
    FROM public.salesperson_profiles WHERE affiliation_status = 'unaffiliated';
  SELECT count(*)::int INTO v_company_null
    FROM public.salesperson_profiles WHERE company_name IS NULL;
  SELECT count(*)::int INTO v_fc_type_set
    FROM public.salesperson_profiles WHERE application_fc_type IS NOT NULL;
  SELECT count(*)::int INTO v_non_baseline
    FROM public.salesperson_affiliation_log WHERE event_type <> 'baseline';

  IF v_unaffiliated > 0 THEN
    RAISE EXCEPTION 'ROLLBACK ABORTED: % unaffiliated salesperson(s) exist. '
      'company_name NOT NULL cannot be restored.', v_unaffiliated;
  END IF;
  IF v_company_null > 0 THEN
    RAISE EXCEPTION 'ROLLBACK ABORTED: % salesperson(s) have NULL company_name. '
      'NOT NULL cannot be restored.', v_company_null;
  END IF;
  IF v_fc_type_set > 0 THEN
    RAISE EXCEPTION 'ROLLBACK ABORTED: % salesperson(s) have application_fc_type set. '
      'The declared values would be lost.', v_fc_type_set;
  END IF;
  IF v_non_baseline > 0 THEN
    RAISE EXCEPTION 'ROLLBACK ABORTED: % non-baseline log entries exist. '
      'These records would be LOST. Back up or evaluate the records with the user before proceeding.', v_non_baseline;
  END IF;
END;
$$;

-- 復元後の比較用（公開ビューの列定義と営業の件数。COMMIT で消える一時テーブル）
CREATE TEMP TABLE p1_10_3_3_rollback_before ON COMMIT DROP AS
SELECT (SELECT string_agg(a.attname || ':' || format_type(a.atttypid, a.atttypmod), ',' ORDER BY a.attnum)
          FROM pg_catalog.pg_attribute a
         WHERE a.attrelid = 'public.safe_salesperson_profiles'::regclass
           AND a.attnum > 0 AND NOT a.attisdropped)          AS view_cols,
       (SELECT count(*) FROM public.salesperson_profiles)    AS profile_count;

-- ============================================================
-- 3. ② のロールバック（先に行う）
-- ============================================================
DROP TRIGGER IF EXISTS record_affiliation_log_on_update ON public.salesperson_profiles;
DROP TRIGGER IF EXISTS record_affiliation_log_on_insert ON public.salesperson_profiles;
DROP FUNCTION IF EXISTS public.record_salesperson_affiliation_change();
-- block_affiliation_log_update・block_affiliation_log_truncate はテーブルとともに削除される
DROP TABLE IF EXISTS public.salesperson_affiliation_log;
DROP FUNCTION IF EXISTS public.prevent_salesperson_affiliation_log_change();

-- ============================================================
-- 4. ① のロールバック
-- ============================================================
-- 4-1. 公開ビューを 20261126010000 の定義に戻す（列・列順・型は変わらない。オーナー・GRANT は維持される）
--      ビューが affiliation_status に依存しているため、列の削除より先に行う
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
  AND sp.is_visible = true;

-- 4-2. 3関数を 20261209000000 の定義に戻す（本文はそのまま転記。GRANT は CREATE OR REPLACE で維持される）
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

-- 4-3. CHECK 制約・列を削除し、company_name の NOT NULL を戻す（前提: company_name が NULL の行が 0 件）
ALTER TABLE public.salesperson_profiles
  DROP CONSTRAINT IF EXISTS salesperson_profiles_unaffiliated_consistency_check,
  DROP CONSTRAINT IF EXISTS salesperson_profiles_company_name_by_affiliation_check,
  DROP CONSTRAINT IF EXISTS salesperson_profiles_application_fc_type_check,
  DROP CONSTRAINT IF EXISTS salesperson_profiles_affiliation_status_check;

ALTER TABLE public.salesperson_profiles
  ALTER COLUMN company_name SET NOT NULL;

ALTER TABLE public.salesperson_profiles
  DROP COLUMN IF EXISTS application_fc_type,
  DROP COLUMN IF EXISTS affiliation_status;

-- ============================================================
-- 5. 復元後の自己検証（1つでも一致しなければ例外で全体を取り消す）
-- ============================================================
DO $$
DECLARE
  v_problems text[] := ARRAY[]::text[];
  v_before   record;
  v_cols     text;
  v_n        integer;
BEGIN
  SELECT * INTO v_before FROM pg_temp.p1_10_3_3_rollback_before;

  IF EXISTS (SELECT 1 FROM information_schema.columns
              WHERE table_schema = 'public' AND table_name = 'salesperson_profiles'
                AND column_name IN ('affiliation_status', 'application_fc_type')) THEN
    v_problems := array_append(v_problems, 'added columns remain');
  END IF;

  IF NOT (SELECT a.attnotnull FROM pg_catalog.pg_attribute a
           WHERE a.attrelid = 'public.salesperson_profiles'::regclass AND a.attname = 'company_name') THEN
    v_problems := array_append(v_problems, 'company_name is nullable');
  END IF;

  IF EXISTS (SELECT 1 FROM pg_catalog.pg_constraint c
              WHERE c.conrelid = 'public.salesperson_profiles'::regclass
                AND c.conname IN ('salesperson_profiles_affiliation_status_check',
                                  'salesperson_profiles_application_fc_type_check',
                                  'salesperson_profiles_company_name_by_affiliation_check',
                                  'salesperson_profiles_unaffiliated_consistency_check')) THEN
    v_problems := array_append(v_problems, 'added constraints remain');
  END IF;

  -- 既存トリガーは 5 件（適用前確認 P-03 と同じ）・記録トリガーなし
  SELECT count(*)::int INTO v_n FROM pg_catalog.pg_trigger t
   WHERE t.tgrelid = 'public.salesperson_profiles'::regclass AND NOT t.tgisinternal;
  IF v_n <> 5 THEN
    v_problems := array_append(v_problems, 'trigger count ' || v_n || ' (expected 5)');
  END IF;
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_trigger t
              WHERE t.tgrelid = 'public.salesperson_profiles'::regclass
                AND t.tgname IN ('record_affiliation_log_on_insert', 'record_affiliation_log_on_update')) THEN
    v_problems := array_append(v_problems, 'log triggers remain');
  END IF;

  IF to_regclass('public.salesperson_affiliation_log') IS NOT NULL
  OR to_regprocedure('public.record_salesperson_affiliation_change()') IS NOT NULL
  OR to_regprocedure('public.prevent_salesperson_affiliation_log_change()') IS NOT NULL THEN
    v_problems := array_append(v_problems, 'log table or functions remain');
  END IF;

  -- 3関数が 20261209000000 の定義と同じであること（適用前確認 P-04 と同じ値・同じ正規化）
  SELECT count(*)::int INTO v_n
    FROM pg_catalog.pg_proc p
   WHERE p.pronamespace = 'public'::regnamespace
     AND NOT p.prosecdef
     AND p.proconfig = ARRAY['search_path=""']
     AND md5(replace(p.prosrc, E'\r\n', E'\n')) = CASE p.proname
           WHEN 'confirm_company_email'                   THEN '92ca45c03ebe2c50928ec9f20fbe66b8'
           WHEN 'prevent_salesperson_company_change'      THEN '3795cbd3a71042a7702193711d629e09'
           WHEN 'invalidate_tokens_on_affiliation_change' THEN '30806786e67dcbb8c1da55adbec571b1'
         END;
  IF v_n <> 3 THEN
    v_problems := array_append(v_problems, 'restored functions match ' || v_n || '/3');
  END IF;

  -- 公開ビュー: 列・列順・型が変わらず、所属状態の条件がないこと
  SELECT string_agg(a.attname || ':' || format_type(a.atttypid, a.atttypmod), ',' ORDER BY a.attnum), count(*)
    INTO v_cols, v_n
    FROM pg_catalog.pg_attribute a
   WHERE a.attrelid = 'public.safe_salesperson_profiles'::regclass AND a.attnum > 0 AND NOT a.attisdropped;
  IF v_cols IS DISTINCT FROM v_before.view_cols OR v_n <> 14 THEN
    v_problems := array_append(v_problems, 'view columns changed');
  END IF;
  IF pg_get_viewdef('public.safe_salesperson_profiles'::regclass, true) LIKE '%affiliation_status%' THEN
    v_problems := array_append(v_problems, 'view still filters affiliation_status');
  END IF;
  IF (SELECT c.reloptions FROM pg_catalog.pg_class c
       WHERE c.oid = 'public.safe_salesperson_profiles'::regclass) IS NOT NULL THEN
    v_problems := array_append(v_problems, 'view has reloptions');
  END IF;

  IF (SELECT count(*) FROM public.salesperson_profiles) <> v_before.profile_count THEN
    v_problems := array_append(v_problems, 'profile count changed');
  END IF;

  IF cardinality(v_problems) > 0 THEN
    RAISE EXCEPTION 'ROLLBACK VERIFICATION FAILED (nothing applied): %', array_to_string(v_problems, '; ');
  END IF;
  RAISE NOTICE 'ROLLBACK VERIFIED: columns, constraints, triggers (5), log objects, 3 functions and view restored';
END;
$$;

COMMIT;

-- ============================================================
-- ロールバック後の確認（読み取り専用）
-- ============================================================
-- 適用前確認 docs/p1-10-3-3/step5-2-3-precheck.sql を実行し、P-01〜P-05 が適用前の結果
-- （P-01 すべて false・P-02 CHECK 2 / FK 3 / PK 1・P-03 既存トリガー 5 件・P-04 matches_repo すべて true・
--   P-05 14 列・reloptions NULL）と同じになることを確認する。

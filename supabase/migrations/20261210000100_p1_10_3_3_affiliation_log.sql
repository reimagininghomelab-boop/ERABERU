-- P1-10-3-3 STEP5-2-3 ② 所属変更記録 salesperson_affiliation_log
--
-- 【ドラフト】dev 未適用。適用はユーザーが dev の SQL Editor で行う。
-- 前提: 20261210000000_p1_10_3_3_affiliation_status_fc_type.sql（①）と同じトランザクションで、①の後に適用する。
--       ①のヘッダーの「適用方法」を参照（BEGIN; ① ② COMMIT; を1回で実行する）。
-- 設計の正本: docs/p1-10-3-3/step5-2-2-final-design.md §3-5（変更者判定は step5-2-3-migration-review.md §2 で改訂）
--
-- 目的:
--   所属情報の喪失防止。営業の所属情報（ブランド・法人・FC区分・所属状態・会社メールのドメイン・
--   企業認証の状態）が変わるたびに、変更後の値と変更前の値を追記専用で残す。
--   P1-11（退職・転職・所属履歴）・P1-12（口コミの所属データ）の前提となる記録を、
--   無所属への変更が可能になる P1-10 の時点から残すために先行して作成する。
--   監査基盤ではない。画面・API・RPC は作らない（参照は SQL Editor のみ）。
--
-- 保存しないもの:
--   会社メールアドレスの全文（ドメインのみ）・認証トークン・トークンハッシュ・リクエストヘッダー・JWT 全体
--
-- 記録の契機:
--   - baseline: 本 migration の適用時点の全営業（記録開始時点の状態。所属開始日ではない）
--   - insert:   salesperson_profiles の INSERT
--   - update:   追跡10列のいずれかが実際に変わった UPDATE（status・is_visible だけの変更は記録しない）
--     追跡列: affiliation_status, brand_id, application_brand_name, company_id, application_company_name,
--             application_fc_type, application_email, company_name, company_email_verified_at, is_verified
--
-- 原子性:
--   AFTER 行トリガーで、プロフィールの変更と同じトランザクションで記録する。
--   記録に失敗した場合はプロフィールの変更も取り消される（例外を握りつぶさない）。
--   ただし JWT クレームの JSON 解析だけは、解析不能でも変更自体を止めないよう
--   解析失敗を「変更者不明（unknown）」として扱う（記録は必ず残る）。
--
-- 変更者の判定（step5-2-3-migration-review.md §2）:
--   SECURITY DEFINER 関数内では current_user が関数所有者（postgres）になるため使わない。
--   PostgREST は authenticator で接続し、JWT の role に SET LOCAL ROLE で切り替えるため、
--   PostgREST 経由では session_user = 'authenticator' になる。
--   - session_user                         … 接続ロール（クライアントは変更できない）
--   - current_setting('role', true)         … SET ROLE で切り替えたリクエストロール（PostgREST が設定）
--   - request.jwt.claims の role / sub      … PostgREST が署名を検証した JWT のクレーム
--   リクエストロールと JWT クレームは、DB に直接接続できる者（SQL Editor の運営）なら任意に設定できる。
--   そのため session_user = 'authenticator'（PostgREST 経由）の場合だけ信頼し、
--   それ以外の接続では変更者の証明に使わない（参考値として db_request_role のみ記録する）。
--   確実に特定できない場合は 'unknown' とする。service_role 経由は利用者を特定できないため actor_user_id = NULL。
--
-- 権限:
--   テーブル・シーケンス・関数の権限を PUBLIC / anon / authenticated / service_role からすべて剥奪する。
--   RLS を有効にしてポリシーは作らない。所有者 postgres のみが参照できる。
--   記録関数は SECURITY DEFINER（所有者 postgres）で、トリガーからのみ実行される。
--   トリガー関数はトリガーの起動時に EXECUTE 権限を確認されない（既存の sync_salesperson_name_fields も
--   authenticated から EXECUTE を剥奪した状態でダッシュボードの更新時に動作している）。dev 検証で再確認する。
--
-- 削除・保存期間:
--   営業プロフィールが存在する間は保持する。営業プロフィールの削除で連鎖削除する（ON DELETE CASCADE）。
--   anonymous_reviews も営業プロフィールの削除で連鎖削除されるため、記録だけが残ることはない。
--   UPDATE・TRUNCATE はトリガーで拒否する（追記専用）。
--
-- ロック:
--   記録の INSERT は新しい行の追加と、外部キー確認のための営業の行の FOR KEY SHARE のみ。
--   営業の行は同じトランザクションの UPDATE / INSERT で既にロック済みのため、新しい待ちは生じない。
--   brands・companies は名称の参照のみ（行ロックなし）。デッドロックの新しい経路はない。

SET LOCAL lock_timeout = '5s';

-- ============================================================
-- 1. テーブル
-- ============================================================
CREATE TABLE public.salesperson_affiliation_log (
  id                         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  salesperson_id             uuid        NOT NULL
                               REFERENCES public.salesperson_profiles(id) ON DELETE CASCADE,
  event_type                 text        NOT NULL,
  recorded_at                timestamptz NOT NULL DEFAULT now(),

  -- 記録時点の値（変更後）
  affiliation_status         text        NOT NULL,
  brand_id                   uuid,
  brand_name_snapshot        text,
  application_brand_name     text,
  company_id                 uuid,
  company_name_snapshot      text,
  application_company_name   text,
  company_name               text,
  application_fc_type        text,
  company_email_domain       text,
  company_email_verified_at  timestamptz,
  is_verified                boolean,
  status                     text,

  -- update のみ: 変わった列と変更前の値（会社メールはドメインのみ）
  changed_columns            text[],
  previous_values            jsonb,

  -- 変更者・変更経路
  actor_source               text        NOT NULL,
  actor_user_id              uuid,
  db_session_user            text        NOT NULL,
  db_request_role            text,
  request_path               text,

  CONSTRAINT salesperson_affiliation_log_event_type_check
    CHECK (event_type IN ('baseline', 'insert', 'update')),
  CONSTRAINT salesperson_affiliation_log_affiliation_status_check
    CHECK (affiliation_status IN ('affiliated', 'unaffiliated')),
  CONSTRAINT salesperson_affiliation_log_fc_type_check
    CHECK (application_fc_type IS NULL OR application_fc_type IN ('non_fc', 'fc')),
  CONSTRAINT salesperson_affiliation_log_actor_source_check
    CHECK (actor_source IN ('api_authenticated', 'api_service_role', 'db_operator', 'migration', 'unknown')),
  -- 利用者IDは PostgREST 経由の authenticated（署名済み JWT）の場合だけ
  CONSTRAINT salesperson_affiliation_log_actor_user_id_check
    CHECK (actor_user_id IS NULL OR actor_source = 'api_authenticated'),
  -- update は変わった列を必ず持ち、baseline / insert は持たない
  CONSTRAINT salesperson_affiliation_log_changed_columns_check
    CHECK (
      (event_type = 'update' AND changed_columns IS NOT NULL AND cardinality(changed_columns) > 0
                             AND previous_values IS NOT NULL)
      OR (event_type <> 'update' AND changed_columns IS NULL AND previous_values IS NULL)
    ),
  -- 会社メールの全文を保存しない
  CONSTRAINT salesperson_affiliation_log_email_domain_check
    CHECK (company_email_domain IS NULL OR strpos(company_email_domain, '@') = 0),
  CONSTRAINT salesperson_affiliation_log_previous_values_check
    CHECK (previous_values IS NULL OR NOT (previous_values ? 'application_email')),
  -- パスは英数字・_・/ のみ（クエリ文字列・トークンを含めない）
  CONSTRAINT salesperson_affiliation_log_request_path_check
    CHECK (request_path IS NULL OR request_path ~ '^/[A-Za-z0-9_/]{0,127}$')
);

CREATE INDEX salesperson_affiliation_log_salesperson_idx
  ON public.salesperson_affiliation_log (salesperson_id, id);

COMMENT ON TABLE public.salesperson_affiliation_log IS
  '営業の所属変更記録（追記専用）。所属情報の喪失防止が目的。会社メールはドメインのみ。'
  ' 参照は SQL Editor（postgres）のみ。営業プロフィールの削除で連鎖削除される';
COMMENT ON COLUMN public.salesperson_affiliation_log.actor_source IS
  'api_authenticated / api_service_role は PostgREST 経由（session_user = authenticator）の場合のみ。'
  ' db_operator は SQL Editor などの直接接続。判定できない場合は unknown';
COMMENT ON COLUMN public.salesperson_affiliation_log.request_path IS
  'PostgREST の request.path（参考値）。変更者の証明には使わない';

-- ============================================================
-- 2. 権限（作成直後に剥奪する。Supabase の既定権限で付与された分を含む）
-- ============================================================
ALTER TABLE public.salesperson_affiliation_log OWNER TO postgres;
REVOKE ALL ON TABLE public.salesperson_affiliation_log FROM PUBLIC, anon, authenticated, service_role;

DO $$
BEGIN
  EXECUTE format(
    'REVOKE ALL ON SEQUENCE %s FROM PUBLIC, anon, authenticated, service_role',
    pg_catalog.pg_get_serial_sequence('public.salesperson_affiliation_log', 'id')
  );
END;
$$;

ALTER TABLE public.salesperson_affiliation_log ENABLE ROW LEVEL SECURITY;
-- ポリシーは作らない（anon / authenticated / service_role は権限もポリシーもない）

-- ============================================================
-- 3. 追記専用の保護（UPDATE・TRUNCATE の拒否）
-- ============================================================
CREATE FUNCTION public.prevent_salesperson_affiliation_log_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  RAISE EXCEPTION 'salesperson_affiliation_log is append-only'
    USING ERRCODE = '42501';
END;
$$;

ALTER FUNCTION public.prevent_salesperson_affiliation_log_change() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.prevent_salesperson_affiliation_log_change()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER block_affiliation_log_update
  BEFORE UPDATE ON public.salesperson_affiliation_log
  FOR EACH ROW
  EXECUTE FUNCTION public.prevent_salesperson_affiliation_log_change();

CREATE TRIGGER block_affiliation_log_truncate
  BEFORE TRUNCATE ON public.salesperson_affiliation_log
  FOR EACH STATEMENT
  EXECUTE FUNCTION public.prevent_salesperson_affiliation_log_change();

-- ============================================================
-- 4. 記録関数
-- ============================================================
-- SECURITY DEFINER: 呼び出し元（service_role・authenticated）に記録テーブルの権限を与えずに書き込むため。
-- search_path は pg_catalog → pg_temp の順に固定し（PostgreSQL 公式の推奨形）、
-- テーブルはすべて public. 付きで参照する。動的 SQL は使わない。入力は NEW / OLD と DB の設定値のみ。
CREATE FUNCTION public.record_salesperson_affiliation_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_changed        text[];
  v_previous       jsonb;
  v_session_user   text := session_user;
  v_request_role   text;
  v_claims_text    text;
  v_claims         jsonb;
  v_claim_role     text;
  v_claim_sub      text;
  v_actor_source   text;
  v_actor_user_id  uuid;
  v_request_path   text;
  v_brand_name     text;
  v_company_name   text;
BEGIN
  -- ---------- 変わった列と変更前の値（UPDATE のみ） ----------
  IF TG_OP = 'UPDATE' THEN
    v_changed  := ARRAY[]::text[];
    v_previous := '{}'::jsonb;

    IF NEW.affiliation_status IS DISTINCT FROM OLD.affiliation_status THEN
      v_changed  := array_append(v_changed, 'affiliation_status');
      v_previous := v_previous || jsonb_build_object('affiliation_status', OLD.affiliation_status);
    END IF;
    IF NEW.brand_id IS DISTINCT FROM OLD.brand_id THEN
      v_changed  := array_append(v_changed, 'brand_id');
      v_previous := v_previous || jsonb_build_object('brand_id', OLD.brand_id);
    END IF;
    IF NEW.application_brand_name IS DISTINCT FROM OLD.application_brand_name THEN
      v_changed  := array_append(v_changed, 'application_brand_name');
      v_previous := v_previous || jsonb_build_object('application_brand_name', OLD.application_brand_name);
    END IF;
    IF NEW.company_id IS DISTINCT FROM OLD.company_id THEN
      v_changed  := array_append(v_changed, 'company_id');
      v_previous := v_previous || jsonb_build_object('company_id', OLD.company_id);
    END IF;
    IF NEW.application_company_name IS DISTINCT FROM OLD.application_company_name THEN
      v_changed  := array_append(v_changed, 'application_company_name');
      v_previous := v_previous || jsonb_build_object('application_company_name', OLD.application_company_name);
    END IF;
    IF NEW.application_fc_type IS DISTINCT FROM OLD.application_fc_type THEN
      v_changed  := array_append(v_changed, 'application_fc_type');
      v_previous := v_previous || jsonb_build_object('application_fc_type', OLD.application_fc_type);
    END IF;
    IF NEW.application_email IS DISTINCT FROM OLD.application_email THEN
      -- 全文は保存しない。変更前のドメインのみ
      v_changed  := array_append(v_changed, 'application_email');
      v_previous := v_previous || jsonb_build_object(
        'application_email_domain',
        nullif(split_part(lower(trim(OLD.application_email)), '@', 2), '')
      );
    END IF;
    IF NEW.company_name IS DISTINCT FROM OLD.company_name THEN
      v_changed  := array_append(v_changed, 'company_name');
      v_previous := v_previous || jsonb_build_object('company_name', OLD.company_name);
    END IF;
    IF NEW.company_email_verified_at IS DISTINCT FROM OLD.company_email_verified_at THEN
      v_changed  := array_append(v_changed, 'company_email_verified_at');
      v_previous := v_previous || jsonb_build_object('company_email_verified_at', OLD.company_email_verified_at);
    END IF;
    IF NEW.is_verified IS DISTINCT FROM OLD.is_verified THEN
      v_changed  := array_append(v_changed, 'is_verified');
      v_previous := v_previous || jsonb_build_object('is_verified', OLD.is_verified);
    END IF;

    -- トリガーの WHEN 句で絞り込み済みだが、念のため変化がなければ記録しない
    IF cardinality(v_changed) = 0 THEN
      RETURN NULL;
    END IF;
  END IF;

  -- ---------- 変更者・変更経路 ----------
  v_request_role := nullif(current_setting('role', true), '');
  IF v_request_role = 'none' THEN
    v_request_role := NULL;
  END IF;

  IF v_session_user = 'authenticator' THEN
    -- PostgREST 経由。PostgREST が署名を検証した JWT のクレームと、
    -- それに基づいて SET LOCAL ROLE したリクエストロールが一致する場合だけ信頼する
    v_claims_text := nullif(current_setting('request.jwt.claims', true), '');
    IF v_claims_text IS NOT NULL THEN
      BEGIN
        v_claims := v_claims_text::jsonb;
      EXCEPTION WHEN others THEN
        v_claims := NULL;  -- 解析不能 → 変更者不明として扱う（記録自体は残す）
      END;
    END IF;

    IF jsonb_typeof(v_claims) = 'object' THEN
      v_claim_role := v_claims ->> 'role';
      v_claim_sub  := v_claims ->> 'sub';
    END IF;

    IF v_request_role = 'service_role' AND v_claim_role = 'service_role' THEN
      v_actor_source := 'api_service_role';   -- 利用者は特定できない（actor_user_id = NULL）
    ELSIF v_request_role = 'authenticated' AND v_claim_role = 'authenticated'
          AND v_claim_sub ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' THEN
      v_actor_source  := 'api_authenticated';
      v_actor_user_id := v_claim_sub::uuid;   -- auth.uid() と同じ値（JWT の sub）
    ELSE
      v_actor_source := 'unknown';
    END IF;

    -- 参考値。英数字・_・/ 以外を含む場合は保存しない
    v_request_path := nullif(current_setting('request.path', true), '');
    IF v_request_path IS NOT NULL AND v_request_path !~ '^/[A-Za-z0-9_/]{0,127}$' THEN
      v_request_path := NULL;
    END IF;
  ELSIF v_session_user IN ('postgres', 'supabase_admin') THEN
    -- SQL Editor などの直接接続。ロールの切り替えや JWT クレームは接続者が任意に設定できるため、
    -- 変更者の証明に使わない（db_request_role は参考値として記録する）
    v_actor_source := 'db_operator';
  ELSE
    v_actor_source := 'unknown';
  END IF;

  -- ---------- 名称のスナップショット ----------
  IF NEW.brand_id IS NOT NULL THEN
    SELECT b.name INTO v_brand_name FROM public.brands b WHERE b.id = NEW.brand_id;
  END IF;
  IF NEW.company_id IS NOT NULL THEN
    SELECT c.name INTO v_company_name FROM public.companies c WHERE c.id = NEW.company_id;
  END IF;

  INSERT INTO public.salesperson_affiliation_log (
    salesperson_id, event_type,
    affiliation_status, brand_id, brand_name_snapshot, application_brand_name,
    company_id, company_name_snapshot, application_company_name, company_name,
    application_fc_type, company_email_domain, company_email_verified_at, is_verified, status,
    changed_columns, previous_values,
    actor_source, actor_user_id, db_session_user, db_request_role, request_path
  ) VALUES (
    NEW.id, lower(TG_OP),
    NEW.affiliation_status, NEW.brand_id, v_brand_name, NEW.application_brand_name,
    NEW.company_id, v_company_name, NEW.application_company_name, NEW.company_name,
    NEW.application_fc_type,
    nullif(split_part(lower(trim(NEW.application_email)), '@', 2), ''),
    NEW.company_email_verified_at, NEW.is_verified, NEW.status,
    v_changed, v_previous,
    v_actor_source, v_actor_user_id, v_session_user, v_request_role, v_request_path
  );

  RETURN NULL;  -- AFTER トリガーのため戻り値は使われない
END;
$$;

ALTER FUNCTION public.record_salesperson_affiliation_change() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.record_salesperson_affiliation_change()
  FROM PUBLIC, anon, authenticated, service_role;

-- ============================================================
-- 5. トリガー（salesperson_profiles）
-- ============================================================
CREATE TRIGGER record_affiliation_log_on_insert
  AFTER INSERT ON public.salesperson_profiles
  FOR EACH ROW
  EXECUTE FUNCTION public.record_salesperson_affiliation_change();

CREATE TRIGGER record_affiliation_log_on_update
  AFTER UPDATE ON public.salesperson_profiles
  FOR EACH ROW
  WHEN (
       OLD.affiliation_status        IS DISTINCT FROM NEW.affiliation_status
    OR OLD.brand_id                  IS DISTINCT FROM NEW.brand_id
    OR OLD.application_brand_name    IS DISTINCT FROM NEW.application_brand_name
    OR OLD.company_id                IS DISTINCT FROM NEW.company_id
    OR OLD.application_company_name  IS DISTINCT FROM NEW.application_company_name
    OR OLD.application_fc_type       IS DISTINCT FROM NEW.application_fc_type
    OR OLD.application_email         IS DISTINCT FROM NEW.application_email
    OR OLD.company_name              IS DISTINCT FROM NEW.company_name
    OR OLD.company_email_verified_at IS DISTINCT FROM NEW.company_email_verified_at
    OR OLD.is_verified               IS DISTINCT FROM NEW.is_verified
  )
  EXECUTE FUNCTION public.record_salesperson_affiliation_change();

-- ============================================================
-- 6. 既存営業の baseline（記録開始時点の状態。所属開始日・過去の所属は推測で補完しない）
-- ============================================================
INSERT INTO public.salesperson_affiliation_log (
  salesperson_id, event_type,
  affiliation_status, brand_id, brand_name_snapshot, application_brand_name,
  company_id, company_name_snapshot, application_company_name, company_name,
  application_fc_type, company_email_domain, company_email_verified_at, is_verified, status,
  changed_columns, previous_values,
  actor_source, actor_user_id, db_session_user, db_request_role, request_path
)
SELECT sp.id, 'baseline',
       sp.affiliation_status, sp.brand_id, b.name, sp.application_brand_name,
       sp.company_id, c.name, sp.application_company_name, sp.company_name,
       sp.application_fc_type,
       nullif(split_part(lower(trim(sp.application_email)), '@', 2), ''),
       sp.company_email_verified_at, sp.is_verified, sp.status,
       NULL, NULL,
       'migration', NULL, session_user, NULL, NULL
  FROM public.salesperson_profiles sp
  LEFT JOIN public.brands    b ON b.id = sp.brand_id
  LEFT JOIN public.companies c ON c.id = sp.company_id
 ORDER BY sp.created_at, sp.id;

-- ============================================================
-- 7. 適用時の自己検証（失敗した場合は例外で全体を取り消す）
-- ============================================================
DO $$
DECLARE
  v_profiles  integer;
  v_baseline  integer;
BEGIN
  SELECT count(*) INTO v_profiles FROM public.salesperson_profiles;
  SELECT count(*) INTO v_baseline FROM public.salesperson_affiliation_log WHERE event_type = 'baseline';
  IF v_profiles <> v_baseline THEN
    RAISE EXCEPTION 'baseline count mismatch: profiles=% baseline=%', v_profiles, v_baseline;
  END IF;

  IF has_table_privilege('anon',          'public.salesperson_affiliation_log', 'SELECT,INSERT,UPDATE,DELETE')
  OR has_table_privilege('authenticated', 'public.salesperson_affiliation_log', 'SELECT,INSERT,UPDATE,DELETE')
  OR has_table_privilege('service_role',  'public.salesperson_affiliation_log', 'SELECT,INSERT,UPDATE,DELETE') THEN
    RAISE EXCEPTION 'salesperson_affiliation_log is accessible by API roles';
  END IF;

  IF has_function_privilege('anon',          'public.record_salesperson_affiliation_change()', 'EXECUTE')
  OR has_function_privilege('authenticated', 'public.record_salesperson_affiliation_change()', 'EXECUTE')
  OR has_function_privilege('service_role',  'public.record_salesperson_affiliation_change()', 'EXECUTE') THEN
    RAISE EXCEPTION 'record_salesperson_affiliation_change is executable by API roles';
  END IF;
END;
$$;

-- ============================================================
-- 適用後の確認: docs/p1-10-3-3/step5-2-3-postcheck.sql
-- ============================================================
--
-- ロールバック（必要な場合のみ。①より先に戻す。記録はすべて失われる）:
--   BEGIN;
--   DROP TRIGGER IF EXISTS record_affiliation_log_on_update ON public.salesperson_profiles;
--   DROP TRIGGER IF EXISTS record_affiliation_log_on_insert ON public.salesperson_profiles;
--   DROP FUNCTION IF EXISTS public.record_salesperson_affiliation_change();
--   DROP TABLE IF EXISTS public.salesperson_affiliation_log;   -- 保護トリガーも同時に削除される
--   DROP FUNCTION IF EXISTS public.prevent_salesperson_affiliation_log_change();
--   COMMIT;

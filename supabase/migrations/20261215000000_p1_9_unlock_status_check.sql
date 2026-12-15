-- P1-9 有料開示・実名取得の営業状態チェック
--
-- 目的:
--   suspended / rejected / pending / admin_hidden / unaffiliated の営業について、
--   開示済み施主によるプロフィール・口コミ・実名の取得を DB レベルで遮断する。
--   閲覧を許可する条件: status = 'active' AND affiliation_status = 'affiliated'
--   is_visible = false は購入済み情報の閲覧では許容する（新規開示は safe_salesperson_profiles で防止済み）。
--
-- 変更内容:
--   1. ヘルパー関数 is_salesperson_viewable_by_buyer（SECURITY DEFINER・authenticated 専用）
--   2. get_unlocked_salesperson_profile: status + affiliation_status 条件追加
--   3. get_my_unlocked_salesperson_profiles: 同上
--   4. get_salesperson_name_for_reviewer: 同条件追加 + セキュリティ強化
--      - search_path を空文字列に変更
--      - テーブル参照のスキーマ明示
--      - auth.uid() の NULL 確認追加
--      - PUBLIC / anon から EXECUTE 権限を剥奪
--   5. anonymous_reviews RLS ポリシー: ヘルパー関数で営業状態を検証
--   6. contract_reviews RLS ポリシー: 購入済み施主向けポリシーにヘルパー関数を追加
--
-- 設計判断:
--   - anonymous_reviews RLS から salesperson_profiles を直接参照すると、
--     salesperson_profiles の RLS（user_id = auth.uid() / admin 限定）により
--     施主が営業の行を読めず、閲覧条件を満たす購入済み施主でも口コミが見えなくなる。
--     SECURITY DEFINER ヘルパー関数で RLS を迂回し、boolean のみ返す。
--   - RPC（get_unlocked_*, get_salesperson_name_*）は SECURITY DEFINER のため
--     salesperson_profiles の RLS を元々迂回しており、WHERE 条件の追加だけで対応可能。
--
-- 既存機能への影響:
--   - active + affiliated 営業: 条件追加なし → 動作不変
--   - 管理者（admin ポリシー）: 別ポリシーで動作 → 影響なし
--   - 営業本人（salesperson ポリシー）: 別ポリシーで動作 → 影響なし
--   - 口コミ投稿者（policy 4/7: user_id = auth.uid()）: 別ポリシーで動作 → 影響なし
--   - 購入履歴・口コミ・相談履歴: 削除しない。unlocked_profiles レコードは維持
--   - 営業が active + affiliated に復帰した場合: 購入済み施主の閲覧権限が自動復帰
--
-- 触れないもの:
--   - unlocked_profiles テーブル・RLS・GRANT
--   - anonymous_reviews の他のポリシー（admin / salesperson / user 系 6 件）
--   - contract_reviews の "users can view own reviews" ポリシー（投稿者の閲覧権限は状態不問で維持）
--   - contract_reviews の admin ポリシー（管理画面用）
--   - safe_salesperson_profiles VIEW
--   - create-checkout-session / stripe-webhook-eraberu Edge Function（コード修正は別ファイル）
--   - UNLOCK_PAUSED / OFFERS_PAUSED / AI_INTRO_PAUSED
--
-- 適用方法:
--   dev SQL Editor で1回で実行する。エラー時は全体がロールバックされる。
--   get_salesperson_name_for_reviewer の CREATE OR REPLACE は、既存の関数定義を
--   本ファイルの定義で置き換える。既存定義を事前に確認済みであること。

-- ============================================================
-- 1. ヘルパー関数: 営業が購入済み施主に閲覧可能な状態かを判定
-- ============================================================
-- anonymous_reviews RLS ポリシーの USING 句から呼び出す。
-- SECURITY DEFINER で salesperson_profiles の RLS を迂回する。
CREATE OR REPLACE FUNCTION public.is_salesperson_viewable_by_buyer(p_salesperson_id uuid)
RETURNS boolean
LANGUAGE sql
SECURITY DEFINER
STABLE
SET search_path TO ''
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.salesperson_profiles sp
    WHERE sp.id = p_salesperson_id
      AND sp.status = 'active'
      AND sp.affiliation_status = 'affiliated'
  )
$$;

REVOKE ALL ON FUNCTION public.is_salesperson_viewable_by_buyer(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.is_salesperson_viewable_by_buyer(uuid) FROM anon;
GRANT EXECUTE ON FUNCTION public.is_salesperson_viewable_by_buyer(uuid) TO authenticated;

-- ============================================================
-- 2. get_unlocked_salesperson_profile: 営業状態チェック追加
-- ============================================================
-- 既存定義（20261126010000）に AND sp.status = 'active' AND sp.affiliation_status = 'affiliated' を追加。
-- RETURNS TABLE・列順・GRANT は維持（CREATE OR REPLACE は GRANT を保持する）。
CREATE OR REPLACE FUNCTION public.get_unlocked_salesperson_profile(p_agent_id uuid)
RETURNS TABLE (
  id                uuid,
  real_name         text,
  family_name       text,
  given_name        text,
  bio               text,
  contract_count    integer,
  profile_image_url text
)
LANGUAGE sql
SECURITY DEFINER
SET search_path TO ''
AS $$
  SELECT
    sp.id,
    sp.real_name,
    sp.family_name,
    sp.given_name,
    sp.bio,
    sp.contract_count,
    sp.profile_image_url
  FROM  public.salesperson_profiles sp
  JOIN  public.unlocked_profiles    up ON up.agent_id  = sp.id
  WHERE sp.id       = p_agent_id
    AND up.buyer_id = auth.uid()
    AND auth.uid() IS NOT NULL
    AND sp.status = 'active'
    AND sp.affiliation_status = 'affiliated'
$$;

-- ============================================================
-- 3. get_my_unlocked_salesperson_profiles: 営業状態チェック追加
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_my_unlocked_salesperson_profiles()
RETURNS TABLE (
  id                uuid,
  real_name         text,
  family_name       text,
  given_name        text,
  bio               text,
  contract_count    integer,
  specialty_tags    text[],
  profile_image_url text
)
LANGUAGE sql
SECURITY DEFINER
SET search_path TO ''
AS $$
  SELECT
    sp.id,
    sp.real_name,
    sp.family_name,
    sp.given_name,
    sp.bio,
    sp.contract_count,
    sp.specialty_tags,
    sp.profile_image_url
  FROM  public.salesperson_profiles sp
  JOIN  public.unlocked_profiles    up ON up.agent_id  = sp.id
  WHERE up.buyer_id = auth.uid()
    AND auth.uid() IS NOT NULL
    AND sp.status = 'active'
    AND sp.affiliation_status = 'affiliated'
$$;

-- ============================================================
-- 4. get_salesperson_name_for_reviewer: 営業状態チェック + セキュリティ強化
-- ============================================================
-- 既存定義の確認結果（dev SQL Editor 2026-12-15）:
--   SECURITY DEFINER / anon 実行可 / authenticated 実行可
--   offers.buyer_id または anonymous_reviews.user_id による本人照合あり
--
-- 変更点:
--   (a) sp.status = 'active' AND sp.affiliation_status = 'affiliated' 条件追加
--   (b) SET search_path TO ''（スキーマ検索パス攻撃の防止）
--   (c) テーブル参照を public. で明示
--   (d) auth.uid() IS NOT NULL 追加（anon 呼び出しの安全弁）
--   (e) anon / PUBLIC から EXECUTE を剥奪（認証済みユーザーのみに限定）
CREATE OR REPLACE FUNCTION public.get_salesperson_name_for_reviewer(p_salesperson_id uuid)
RETURNS text
LANGUAGE sql
SECURITY DEFINER
SET search_path TO ''
AS $$
  SELECT sp.real_name
  FROM public.salesperson_profiles sp
  WHERE sp.id = p_salesperson_id
    AND sp.status = 'active'
    AND sp.affiliation_status = 'affiliated'
    AND auth.uid() IS NOT NULL
    AND (
      EXISTS (
        SELECT 1 FROM public.offers o
        WHERE o.buyer_id = auth.uid()
          AND o.salesperson_id = p_salesperson_id
      )
      OR EXISTS (
        SELECT 1 FROM public.anonymous_reviews ar
        WHERE ar.user_id = auth.uid()
          AND ar.salesperson_id = p_salesperson_id
      )
    )
$$;

REVOKE ALL ON FUNCTION public.get_salesperson_name_for_reviewer(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_salesperson_name_for_reviewer(uuid) FROM anon;
GRANT EXECUTE ON FUNCTION public.get_salesperson_name_for_reviewer(uuid)
  TO authenticated, postgres, service_role;

-- ============================================================
-- 5. anonymous_reviews RLS: 購入済み施主向けポリシーに営業状態チェック追加
-- ============================================================
-- DROP + CREATE を1トランザクションで実行する（SQL Editor はファイル全体が1トランザクション）。
-- ヘルパー関数 is_salesperson_viewable_by_buyer を使い、salesperson_profiles の RLS を迂回。
-- 他のポリシー（admin / salesperson / user 系 6 件）は変更しない。
DROP POLICY IF EXISTS "unlocked buyers can select visible anonymous_reviews"
  ON public.anonymous_reviews;

CREATE POLICY "unlocked buyers can select visible anonymous_reviews"
  ON public.anonymous_reviews
  FOR SELECT TO authenticated
  USING (
    status = 'visible'
    AND EXISTS (
      SELECT 1 FROM public.unlocked_profiles up
      WHERE up.buyer_id = auth.uid()
        AND up.agent_id = anonymous_reviews.salesperson_id
    )
    AND public.is_salesperson_viewable_by_buyer(anonymous_reviews.salesperson_id)
  );

-- ============================================================
-- 6. contract_reviews RLS: 購入済み施主向けポリシーに営業状態チェック追加
-- ============================================================
-- 20261009074331 コメントにより確認済みの事実:
--   contract_reviews には authenticated 専用ポリシーが複数あり、
--   そのうち 1 件が unlocked_profiles を参照する SELECT ポリシーが存在する。
--   anonymous_reviews の前身パターンとして実証済み（20261125040000 コメント26行目）。
--   UI ガード（safe_salesperson_profiles チェック）で正規フローは保護されるが、
--   Supabase REST API や psql 直接アクセスでは迂回できるため DB レベルで対応する。
--
-- 設計判断:
--   - DO ブロックで unlocked_profiles を参照する SELECT ポリシーを動的に特定・削除
--     （ポリシー名が migration で確認できないため名前に依存しない方式）
--   - polcmd = 'r'（SELECT）のみを対象にする（ALL ポリシーを含めると UPDATE 等の権限を誤って失う危険がある）
--   - 新ポリシーに is_approved = true を含める（anonymous_reviews の status = 'visible' 相当）
--   - 1件以上ヒットした場合はエラーで停止し運営者が手動確認する
--   - "users can view own reviews" ポリシー: 変更しない
--     （仕様: 施主自身の口コミは営業状態に関わらず閲覧維持）
--   - admin ポリシー: 変更しない（管理画面の閲覧は継続）
--   - AI ルート: service_role で RLS バイパス → 影響なし

-- polcmd = 'r'（SELECT）のみを対象にする。
-- '*'（ALL）ポリシーを対象に含めると、SELECT 以外の操作権限（UPDATE 等）まで失われる危険がある。
-- contract_reviews の既存ポリシーはすべて命令別に定義されていることが
-- 20261005133800 および 20261006155613 の調査結果から確認済み。
DO $$
DECLARE
  v_policyname text;
BEGIN
  SELECT polname INTO STRICT v_policyname
  FROM pg_policy
  WHERE polrelid = 'public.contract_reviews'::regclass
    AND polcmd = 'r'
    AND pg_get_expr(polqual, polrelid) LIKE '%unlocked_profiles%';

  EXECUTE format('DROP POLICY %I ON public.contract_reviews', v_policyname);
EXCEPTION
  WHEN no_data_found THEN
    -- 該当ポリシーなし: 何もしない（後続の CREATE が追加する）
    NULL;
  WHEN too_many_rows THEN
    RAISE EXCEPTION
      'contract_reviews に unlocked_profiles を参照する SELECT ポリシーが複数存在する。pg_policies を確認してください。';
END $$;

CREATE POLICY "unlocked buyers can select approved contract_reviews"
  ON public.contract_reviews
  FOR SELECT TO authenticated
  USING (
    is_approved = true
    AND EXISTS (
      SELECT 1 FROM public.unlocked_profiles up
      WHERE up.buyer_id = auth.uid()
        AND up.agent_id = contract_reviews.salesperson_id
    )
    AND public.is_salesperson_viewable_by_buyer(contract_reviews.salesperson_id)
  );

-- プロフィール画像の閲覧制御の是正（2026-12-21）
--
-- 背景（2026-12-21 本番の読み取り専用確認）:
--   - profile-images バケットは private（public=false）だが、storage.objects に
--     PERMISSIVE の SELECT ポリシー "Public read profile images"
--     （TO public / USING bucket_id = 'profile-images'）が残っていた。
--     このため匿名ユーザーを含む全員が、バケット内のオブジェクトの一覧取得と署名付き URL の発行をできる状態で、
--     20261126000000 の購入者限定制御が実質的に無効になっていた。
--     本番のオブジェクト数は 0 件のため、実際の漏えいはない。
--   - storage_buyer_can_read_profile_image（20261126000000）は購入記録だけを判定し、
--     営業の状態（P1-9: active かつ affiliated）を判定していなかった。
--
-- 変更内容:
--   1. "Public read profile images" を削除する
--   2. storage_buyer_can_read_profile_image に sp.status = 'active' AND
--      sp.affiliation_status = 'affiliated' を追加する（CREATE OR REPLACE。ACL・所有者は引き継ぐ）
--
-- 維持するもの:
--   - 営業本人の画像管理・閲覧（profile_images_own_all と、既存の
--     "Salesperson upload/update/delete own image" ポリシーは変更しない）
--   - is_visible = false の営業も、購入済み施主は閲覧できる（P1-9 と同じ仕様）
--   - バケットの設定・既存のオブジェクト・その他のポリシー
--
-- 適用: SQL Editor で BEGIN; 〜 COMMIT; で囲んで1回実行する。
--   末尾の自己検証に失敗した場合は、例外によって全体が取り消される。
--
-- ロールバック（必要な場合のみ・承認を得てから実行）:
--   CREATE POLICY "Public read profile images" ON storage.objects
--     FOR SELECT TO public USING (bucket_id = 'profile-images');
--   storage_buyer_can_read_profile_image は 20261126000000 の定義で CREATE OR REPLACE する

-- ============================================================
-- 0. 前提確認: バケットが存在し、private であること
-- ============================================================
DO $$
DECLARE
  v_public boolean;
BEGIN
  SELECT b."public" INTO v_public FROM storage.buckets b WHERE b.name = 'profile-images';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'migration 中断: profile-images バケットが存在しない';
  END IF;
  IF v_public IS TRUE THEN
    RAISE EXCEPTION 'migration 中断: profile-images バケットが public（本 migration の前提と異なる）';
  END IF;
  IF to_regprocedure('public.storage_buyer_can_read_profile_image(text)') IS NULL THEN
    RAISE EXCEPTION 'migration 中断: storage_buyer_can_read_profile_image(text) が存在しない';
  END IF;
END;
$$;

-- ============================================================
-- 1. 全員に読み取りを許可しているポリシーを削除
-- ============================================================
DROP POLICY IF EXISTS "Public read profile images" ON storage.objects;

-- ============================================================
-- 2. 購入者の画像閲覧判定に営業状態の判定を追加
-- ============================================================
CREATE OR REPLACE FUNCTION public.storage_buyer_can_read_profile_image(object_name text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $$
  SELECT
    auth.uid() IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM  public.unlocked_profiles    up
      JOIN  public.salesperson_profiles sp ON sp.id = up.agent_id
      WHERE up.buyer_id = auth.uid()
        AND sp.user_id::text = (storage.foldername(object_name))[1]
        AND sp.status = 'active'
        AND sp.affiliation_status = 'affiliated'
    )
$$;

-- ============================================================
-- 3. 自己検証（失敗時は例外 → 全体ロールバック）
-- ============================================================
DO $$
DECLARE
  v_n integer;
  v_def text;
BEGIN
  -- 3-1. 削除対象のポリシーが残っていない
  SELECT count(*) INTO v_n FROM pg_policies
  WHERE schemaname = 'storage' AND tablename = 'objects'
    AND policyname = 'Public read profile images';
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'self-check: "Public read profile images" が残っている';
  END IF;

  -- 3-2. profile-images を読み取れる（SELECT / ALL）ポリシーは予定の2件だけ
  SELECT count(*) INTO v_n FROM pg_policies
  WHERE schemaname = 'storage' AND tablename = 'objects'
    AND cmd IN ('SELECT', 'ALL')
    AND coalesce(qual, '') LIKE '%profile-images%'
    AND policyname NOT IN ('profile_images_own_all', 'profile_images_buyer_unlocked_select');
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'self-check: profile-images を読み取れる想定外のポリシーが % 件ある', v_n;
  END IF;

  -- 3-3. 読み取り可能な2件が存在し、匿名ユーザー（public / anon）を対象にしていない
  SELECT count(*) INTO v_n FROM pg_policies
  WHERE schemaname = 'storage' AND tablename = 'objects'
    AND policyname IN ('profile_images_own_all', 'profile_images_buyer_unlocked_select')
    AND roles = ARRAY['authenticated']::name[];
  IF v_n <> 2 THEN
    RAISE EXCEPTION 'self-check: profile_images_own_all / profile_images_buyer_unlocked_select が authenticated 限定で2件そろっていない（% 件）', v_n;
  END IF;

  -- 3-4. 関数に営業状態の判定が入っている
  v_def := pg_get_functiondef('public.storage_buyer_can_read_profile_image(text)'::regprocedure);
  IF v_def NOT LIKE '%sp.status = ''active''%'
     OR v_def NOT LIKE '%sp.affiliation_status = ''affiliated''%' THEN
    RAISE EXCEPTION 'self-check: storage_buyer_can_read_profile_image に営業状態の判定がない';
  END IF;

  -- 3-5. 関数の実行権限（anon 不可・authenticated 可）
  IF has_function_privilege('anon', 'public.storage_buyer_can_read_profile_image(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'self-check: anon が storage_buyer_can_read_profile_image を実行できる';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.storage_buyer_can_read_profile_image(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'self-check: authenticated が storage_buyer_can_read_profile_image を実行できない';
  END IF;

  RAISE NOTICE 'profile image access self-check: ALL PASSED';
END;
$$;

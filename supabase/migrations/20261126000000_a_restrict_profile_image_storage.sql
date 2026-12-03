-- プロフィール画像の有料開示制御 (1/2): Storage アクセス制御
--
-- 目的: profile-images バケット（Dashboard で private 作成済み）に対し、
--       開示済み施主と営業本人のみ画像にアクセスできるよう RLS で制御する
--
-- 適用前の確認事項:
--   バケット存在・private 設定は ① の DO ブロックで自動確認（不一致なら中断）
--   dev:  Dashboard で profile-images を private/512KB/image/jpeg で作成済み
--   本番: Dashboard で同設定を確認してから適用
--
-- ロールバック:
--   DROP POLICY IF EXISTS "profile_images_own_all" ON storage.objects;
--   DROP POLICY IF EXISTS "profile_images_buyer_unlocked_select" ON storage.objects;
--   DROP FUNCTION IF EXISTS public.storage_is_own_salesperson_image(text);
--   DROP FUNCTION IF EXISTS public.storage_buyer_can_read_profile_image(text);
--   -- バケットを public に戻す場合は Dashboard で設定変更
--   -- profile_image_url の復元: 本番 URL で手動実行が必要（後述）


-- ────────────────────────────────────────
-- ① バケット存在・private 設定の確認
--    不一致の場合は migration を中断する
--    バケットの公開設定は Dashboard で管理するため、このファイルでは変更しない
-- ────────────────────────────────────────
DO $$
DECLARE
  _public boolean;
BEGIN
  SELECT b."public" INTO _public
  FROM storage.buckets b
  WHERE b.name = 'profile-images';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'migration 中断: profile-images バケットが存在しません。Dashboard で private バケットを作成してから適用してください。';
  END IF;

  IF _public IS TRUE THEN
    RAISE EXCEPTION 'migration 中断: profile-images バケットが public です。Dashboard で private に変更してから適用してください。';
  END IF;
END;
$$;


-- ────────────────────────────────────────
-- ② 既存ポリシーを削除（べき等性のため記載）
--    dev では SQL 7 で 0 件確認済み
--    本番適用前に pg_policies で既存ポリシーを確認し、
--    必要に応じてポリシー名を追加すること
-- ────────────────────────────────────────
DROP POLICY IF EXISTS "profile_images_own_all"               ON storage.objects;
DROP POLICY IF EXISTS "profile_images_buyer_unlocked_select" ON storage.objects;


-- ────────────────────────────────────────
-- ③ SECURITY DEFINER 関数の準備
--    salesperson_profiles の既存 RLS（authenticated は本人のみ参照可）が
--    Storage RLS の USING 句から呼ぶ EXISTS/JOIN を阻むため、
--    SECURITY DEFINER 関数経由で参照する
-- ────────────────────────────────────────

-- [a] 営業本人の画像パス判定
--     ・パスが {auth.uid()}/avatar.jpg と完全一致することを確認
--       （サブディレクトリや別ファイル名は拒否）
--     ・salesperson_profiles に該当 user_id の行が存在することを確認
--       （施主が自身の user_id でパスを構成しても、行なしで拒否）
--     ・SECURITY DEFINER で RLS を迂回して salesperson_profiles を参照
--     ・注意: salesperson_profiles の INSERT RLS（本人 INSERT 可）により、
--       自己 INSERT でこのチェックを通過できる可能性がある。
--       登録申請者（INSERT RLS を通過したユーザー）のアップロードは
--       登録フローの信頼境界として許容している
DROP FUNCTION IF EXISTS public.storage_is_own_salesperson_image(text);

CREATE FUNCTION public.storage_is_own_salesperson_image(object_name text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $$
  SELECT
    auth.uid() IS NOT NULL
    AND object_name = auth.uid()::text || '/avatar.jpg'
    AND EXISTS (
      SELECT 1
      FROM public.salesperson_profiles sp
      WHERE sp.user_id = auth.uid()
    )
$$;

REVOKE ALL ON FUNCTION public.storage_is_own_salesperson_image(text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.storage_is_own_salesperson_image(text) FROM anon;
GRANT EXECUTE ON FUNCTION public.storage_is_own_salesperson_image(text) TO authenticated;


-- [b] 開示済み施主の画像閲覧判定
--     ・auth.uid() と unlocked_profiles.buyer_id の一致を確認
--     ・unlock 済み salesperson の user_id と画像パスのディレクトリを照合
--     ・SECURITY DEFINER で salesperson_profiles の RLS を迂回
--     ・storage.foldername の存在は SQL 11 で確認済み
DROP FUNCTION IF EXISTS public.storage_buyer_can_read_profile_image(text);

CREATE FUNCTION public.storage_buyer_can_read_profile_image(object_name text)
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
      FROM  public.unlocked_profiles  up
      JOIN  public.salesperson_profiles sp ON sp.id = up.agent_id
      WHERE up.buyer_id = auth.uid()
        AND sp.user_id::text = (storage.foldername(object_name))[1]
    )
$$;

REVOKE ALL ON FUNCTION public.storage_buyer_can_read_profile_image(text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.storage_buyer_can_read_profile_image(text) FROM anon;
GRANT EXECUTE ON FUNCTION public.storage_buyer_can_read_profile_image(text) TO authenticated;


-- ────────────────────────────────────────
-- ④ 営業本人が自身の画像を管理できるポリシー
--    storage_is_own_salesperson_image で salesperson_profiles の行存在と
--    正確なパス（{user_id}/avatar.jpg）を確認
-- ────────────────────────────────────────
CREATE POLICY "profile_images_own_all"
  ON storage.objects
  FOR ALL
  TO authenticated
  USING (
    bucket_id = 'profile-images'
    AND public.storage_is_own_salesperson_image(name)
  )
  WITH CHECK (
    bucket_id = 'profile-images'
    AND public.storage_is_own_salesperson_image(name)
  );


-- ────────────────────────────────────────
-- ⑤ 開示済み施主が対象営業の画像を閲覧できるポリシー
--    storage_buyer_can_read_profile_image で unlocked_profiles と
--    salesperson_profiles を照合（SECURITY DEFINER 経由）
-- ────────────────────────────────────────
CREATE POLICY "profile_images_buyer_unlocked_select"
  ON storage.objects
  FOR SELECT
  TO authenticated
  USING (
    bucket_id = 'profile-images'
    AND public.storage_buyer_can_read_profile_image(name)
  );


-- ────────────────────────────────────────
-- ⑥ profile_image_url をフルURLからストレージパスへ移行
--    変換: .../profile-images/USER_UUID/avatar.jpg → USER_UUID/avatar.jpg
--    split_part でプロジェクトID に依存しない汎用変換
--    dev では SQL 10 で 0 件確認済み（移行対象なし）
--    本番適用前に該当 SQL を実行してフォーマットを確認すること
-- ────────────────────────────────────────
UPDATE public.salesperson_profiles
SET    profile_image_url = split_part(profile_image_url, 'profile-images/', 2)
WHERE  profile_image_url LIKE '%supabase.co/storage/v1/object/public/profile-images/%';

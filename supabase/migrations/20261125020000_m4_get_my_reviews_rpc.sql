-- M4: get_my_reviews RPC の作成
--
-- 目的:
--   anonymous_reviews.user_id カラムの SELECT 権限が authenticated から剥奪されているため、
--   クライアントから直接 .eq('user_id', uid) でフィルターすると
--   "permission denied for table anonymous_reviews" (42501) が発生する。
--   SECURITY DEFINER RPC 内で user_id = auth.uid() を照合し、
--   自分の口コミのみを安全に返す。
--
-- 利用箇所:
--   /mypage (相談・口コミ管理): 全営業分 (p_salesperson_id = NULL)
--   /salesperson/[id] (詳細ページ): 特定営業分 (p_salesperson_id 指定)
--
-- 設計:
--   - user_id を戻り値に含めない (カラム権限問題の回避・個人情報保護)
--   - superseded は除外 (既存仕様どおり)
--   - 未認証の場合は空を返す (エラーにしない)
--   - GRANT: authenticated のみ

CREATE OR REPLACE FUNCTION public.get_my_reviews(
  p_salesperson_id uuid DEFAULT NULL
)
RETURNS TABLE(
  id             uuid,
  salesperson_id uuid,
  phase          text,
  rating         integer,
  content        text,
  status         text,
  created_at     timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RETURN;
  END IF;

  RETURN QUERY
    SELECT
      ar.id,
      ar.salesperson_id,
      ar.phase,
      ar.rating,
      ar.content,
      ar.status,
      ar.created_at
    FROM public.anonymous_reviews ar
    WHERE ar.user_id = auth.uid()
      AND ar.status IS DISTINCT FROM 'superseded'
      AND (p_salesperson_id IS NULL OR ar.salesperson_id = p_salesperson_id)
    ORDER BY ar.created_at DESC;
END;
$$;

REVOKE ALL ON FUNCTION public.get_my_reviews(uuid) FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION public.get_my_reviews(uuid) FROM anon;
REVOKE EXECUTE ON FUNCTION public.get_my_reviews(uuid) FROM service_role;
GRANT EXECUTE ON FUNCTION public.get_my_reviews(uuid) TO authenticated;

-- ============================================================
-- 適用後の確認クエリ（dev SQL Editor で手動実行）
-- ============================================================
--
-- (1) 権限確認
--   SELECT
--     has_function_privilege('anon', oid, 'EXECUTE') AS anon_execute,
--     has_function_privilege('authenticated', oid, 'EXECUTE') AS auth_execute,
--     has_function_privilege('service_role', oid, 'EXECUTE') AS sr_execute
--   FROM pg_proc
--   WHERE proname = 'get_my_reviews'
--     AND pronamespace = (SELECT oid FROM pg_namespace WHERE nspname = 'public');
--
-- 期待値: anon=false, auth=true, sr=false
--
-- (2) 動作確認（テストユーザーでログイン後）
--   SELECT * FROM public.get_my_reviews(NULL);
--   -- 自分の口コミが返ること、user_id が含まれないこと

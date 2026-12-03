-- M4: 旧 submit_authenticated_review（4引数）の実行権限を全ロールから剥奪
--
-- 目的:
--   旧4引数版は以下の認可チェックを欠いている:
--     - auth.uid() IS NULL / メール認証 / 投稿資格 / 自己評価防止 / 同意確認
--   ステップ2（API デプロイ）で新10引数版に切り替え済みの前提で、
--   旧版を全ロールから封鎖する。
--
-- 適用順序:
--   ステップ1（20261125000000）: 新 RPC 作成 → 適用済み
--   ステップ2（Vercel deploy）: API が新 RPC を呼ぶよう変更 → デプロイ済み
--   ステップ3（本 migration）: 旧4引数版の EXECUTE 剥奪
--
-- Q1 確認済み: 旧4引数版に service_role の個別 GRANT あり。
--   REVOKE FROM PUBLIC だけでは service_role の権限が消えないため、
--   明示的に service_role からも REVOKE する。
--
-- ロールバック時の注意:
--   旧4引数版は認可チェックが不十分なため、ロールバック時も
--   anon / authenticated / service_role の EXECUTE を復活させない。
--   旧版を再利用する必要がある場合は、新 RPC と合わせて再評価する。
--
-- 触れないもの:
--   旧4引数版の関数定義（DROP しない）
--   新10引数版の権限・定義
--   check_authenticated_review_permission の権限・定義

REVOKE ALL ON FUNCTION public.submit_authenticated_review(uuid, text, integer, text)
  FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION public.submit_authenticated_review(uuid, text, integer, text)
  FROM anon, authenticated, service_role;

-- 適用後の確認クエリ（dev SQL Editor で手動実行）:
--
--   SELECT
--     p.oid::regprocedure AS signature,
--     has_function_privilege('anon', p.oid, 'EXECUTE') AS anon_can_execute,
--     has_function_privilege('authenticated', p.oid, 'EXECUTE') AS auth_can_execute,
--     has_function_privilege('service_role', p.oid, 'EXECUTE') AS sr_can_execute
--   FROM pg_proc p
--   JOIN pg_namespace n ON n.oid = p.pronamespace
--   WHERE n.nspname = 'public'
--     AND p.proname = 'submit_authenticated_review'
--   ORDER BY p.oid;
--
-- 期待値:
--   旧4引数版: anon=false, auth=false, sr=false
--   新10引数版: anon=false, auth=true, sr=false（ステップ1から変化なし）

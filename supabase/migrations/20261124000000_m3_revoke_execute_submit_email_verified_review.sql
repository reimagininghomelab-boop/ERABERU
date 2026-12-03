-- M3: submit_email_verified_review を service_role 専用にする（p_user_id / p_email_hash 偽装の封鎖）
--
-- 背景:
--   submit_email_verified_review は SECURITY DEFINER（所有者 postgres）で、3 種類のオーバーロードすべてに
--   PUBLIC / anon / authenticated の EXECUTE がある。6 引数版は p_user_id と p_email_hash を呼び出し側が渡し、
--   関数内では検証しない。qr_token は /review/<token> という URL に現れる準公開値のため、
--   公開 anon key と qr_token だけで任意の user_id に紐づく口コミの捏造や、
--   他人の email_hash を指定した superseded 上書きが可能だった。
--
-- 信頼境界:
--   正規経路 /api/review/submit-email-verified がサーバー側で
--   auth.getUser(access_token) と email_confirmed_at を確認し、EMAIL_HASH_PEPPER でハッシュを生成した上で、
--   service_role クライアントから 6 引数版を呼ぶ（本 migration より先にデプロイすること）。
--
-- このマイグレーションで行うこと:
--   3 種類のオーバーロードの EXECUTE を PUBLIC / anon / authenticated から剥奪するのみ。
--   関数本体・シグネチャ・所有者・search_path は変更しない。
--   service_role の EXECUTE は変更しない（剥奪も追加付与もしない。適用前から付与済み）。
--   未使用の 4 引数版・5 引数版の DROP は M5 で行う。
--
-- 適用前の dev 調査結果（ERABERU-dev・2026-11-24 確認済み）:
--   対象 : public.submit_email_verified_review(uuid, integer, text, text)
--          public.submit_email_verified_review(uuid, integer, text, text, text)
--          public.submit_email_verified_review(uuid, integer, text, text, text, uuid)
--   3 種類とも SECURITY DEFINER / 所有者 postgres
--   EXECUTE : PUBLIC / anon / authenticated / service_role
--   auth.uid() / auth.role() への依存 : 無し（service_role 実行でも挙動不変）
--   他の DB 関数からの呼び出し : 無し
--   anonymous_reviews のユーザー定義トリガー : 無し
--   6 引数版の戻り値 : reviewId を含む / 明示的なエラー戻り値は invalid_token のみ
--
-- 現行コードの呼び出し元:
--   src/app/api/review/submit-email-verified/route.ts（6 引数版・service_role）のみ
--   4 引数版・5 引数版の呼び出し元 : 無し
--
-- 適用順序:
--   1. 上記ルートの service_role 化を先にデプロイし、本番で投稿成功を確認する
--   2. その後に本 migration を適用する（service_role は本 REVOKE の影響を受けないため無停止）
--
-- 適用前の確認クエリ（手動・読み取り専用。proacl をロールバック用に保存する）:
--   SELECT p.oid::regprocedure AS signature, p.prosecdef, pg_get_userbyid(p.proowner) AS owner, p.proacl
--   FROM pg_proc p
--   JOIN pg_namespace n ON n.oid = p.pronamespace
--   WHERE n.nspname = 'public' AND p.proname = 'submit_email_verified_review'
--   ORDER BY 1;

REVOKE EXECUTE
  ON FUNCTION public.submit_email_verified_review(uuid, integer, text, text)
  FROM PUBLIC, anon, authenticated;

REVOKE EXECUTE
  ON FUNCTION public.submit_email_verified_review(uuid, integer, text, text, text)
  FROM PUBLIC, anon, authenticated;

REVOKE EXECUTE
  ON FUNCTION public.submit_email_verified_review(uuid, integer, text, text, text, uuid)
  FROM PUBLIC, anon, authenticated;

-- 適用後の確認クエリ（手動・読み取り専用）:
--   SELECT p.oid::regprocedure AS signature, r.rolname,
--          has_function_privilege(r.rolname, p.oid, 'EXECUTE') AS can_execute
--   FROM pg_proc p
--   JOIN pg_namespace n ON n.oid = p.pronamespace
--   CROSS JOIN (VALUES ('anon'), ('authenticated'), ('service_role')) AS r(rolname)
--   WHERE n.nspname = 'public' AND p.proname = 'submit_email_verified_review'
--   ORDER BY 1, 2;
--   → anon / authenticated : 3 種類とも false
--   → service_role        : 3 種類とも true（適用前と同一）
--   → proacl に先頭が「=X/」の要素（PUBLIC）が残っていないこと
--
-- 適用後テスト:
--   - QR 経由のメール認証投稿（/review/<token> → /api/review/submit-email-verified）→ 成功し、
--     anonymous_reviews に 1 行、review_consents に review_id が一致する 1 行
--   - anon key / 一般ユーザー JWT で /rest/v1/rpc/submit_email_verified_review を直接呼ぶ → 42501
--
-- ロールバック（必要な場合のみ手動実行。適用前に保存した proacl と一致することを確認する）:
--   GRANT EXECUTE ON FUNCTION public.submit_email_verified_review(uuid, integer, text, text)             TO PUBLIC, anon, authenticated;
--   GRANT EXECUTE ON FUNCTION public.submit_email_verified_review(uuid, integer, text, text, text)       TO PUBLIC, anon, authenticated;
--   GRANT EXECUTE ON FUNCTION public.submit_email_verified_review(uuid, integer, text, text, text, uuid) TO PUBLIC, anon, authenticated;

-- 口コミ管理・モデレーション migration（20261225000000）の取り消し手順（dev 専用・必要時のみ）
--
-- 使う場面: dev の検証で重大な問題が見つかり、適用前の状態に戻す必要がある場合。
-- 注意:
--   - 履歴（review_moderation_logs）は削除される。必要なら先に SELECT で退避する。
--   - 適用後に投稿された口コミは status = 'hidden'（未確認）のまま残る。旧仕様の画面では「非表示」として扱われる。
--     戻した後の扱い（visible に戻すか）は別途判断する。
--   - 剥奪した書き込み権限は自動では戻さない。precheck.sql P-06 の結果（適用前の権限）を見て、
--     必要な分だけ末尾の GRANT を有効にする（不要な権限は戻さない）。
--   - 画面のコードは新しい RPC を使うため、取り消した場合は画面側も変更前に戻す必要がある。
-- 本番では使わない（本番は事前に別途手順を作成する）。

BEGIN;

DROP FUNCTION IF EXISTS public.admin_get_review_states();
DROP FUNCTION IF EXISTS public.get_salesperson_review_summary(uuid);
DROP FUNCTION IF EXISTS public.is_salesperson_review_restricted(uuid);
DROP FUNCTION IF EXISTS public.get_my_salesperson_reviews();
DROP FUNCTION IF EXISTS public.admin_moderate_review(uuid, text, text);
DROP FUNCTION IF EXISTS public.salesperson_set_review_display(uuid, text);

DROP TRIGGER IF EXISTS record_review_state_change ON public.anonymous_reviews;
DROP FUNCTION IF EXISTS public.record_review_state_change();
DROP TABLE IF EXISTS public.review_moderation_logs;
DROP FUNCTION IF EXISTS public.prevent_review_moderation_log_change();

DROP TRIGGER IF EXISTS sync_anonymous_review_status ON public.anonymous_reviews;
DROP FUNCTION IF EXISTS public.sync_anonymous_review_status();

ALTER TABLE public.anonymous_reviews
  DROP CONSTRAINT IF EXISTS anonymous_reviews_status_derived_check,
  DROP CONSTRAINT IF EXISTS anonymous_reviews_display_state_check,
  DROP CONSTRAINT IF EXISTS anonymous_reviews_moderation_state_check,
  DROP CONSTRAINT IF EXISTS anonymous_reviews_review_state_check;
DROP INDEX IF EXISTS public.anonymous_reviews_unconfirmed_active_idx;
ALTER TABLE public.anonymous_reviews
  DROP COLUMN IF EXISTS display_state,
  DROP COLUMN IF EXISTS moderation_state,
  DROP COLUMN IF EXISTS review_state;

-- precheck.sql P-06 で適用前にあった権限だけを戻す（例: 管理画面の旧操作が使っていた status 列の UPDATE）
-- GRANT UPDATE (status) ON public.anonymous_reviews TO authenticated;   -- dev の P-06 で適用前に存在を確認済み
-- 旧アプリ（旧集計関数を呼ぶ画面）に戻す場合のみ:
-- GRANT EXECUTE ON FUNCTION public.get_salesperson_review_stats(uuid) TO anon, authenticated;

COMMIT;

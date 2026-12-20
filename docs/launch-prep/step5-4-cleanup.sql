-- =============================================================
-- STEP5-4: dev テストデータクリーンアップ
-- 実行環境: dev（iesvkpkvuylkgqxdikbi）SQL Editor のみ
-- 実行タイミング: dev SQL 統合検証（S-01〜S-18）完了後
-- =============================================================
-- 注意:
--   - 本番 DB では実行しない。本番には開発用テストデータは存在しない前提。
--   - 削除前に「確認クエリ」を必ず実行し、削除対象を目視確認すること。
--   - company_email_verifications は有効期限切れで自然消滅するため削除不要。
-- =============================================================


-- ============================================================
-- 1. テスト営業プロフィールの確認
-- ============================================================
-- 目的: 開発・検証で作成した架空営業プロフィールを洗い出す。
-- 判断基準:
--   - application_email が実在しない（例: test@... / dummy@... / example.com など）
--   - real_name / given_name が明らかにテスト用（例: テスト 太郎）
--   - 本物の営業が存在するなら残す。

SELECT
  id,
  status,
  affiliation_status,
  is_visible,
  company_name,
  department,
  real_name,
  given_name,
  family_name,
  application_email,
  created_at
FROM public.salesperson_profiles
ORDER BY created_at DESC;


-- ============================================================
-- 2. テスト口コミの確認
-- ============================================================
-- 目的: dev 検証で投稿したテスト口コミを洗い出す。

-- 2a. 全口コミ一覧（削除候補の目視確認用）
SELECT
  ar.id,
  ar.salesperson_id,
  ar.rating,
  ar.source,
  ar.phase,
  ar.status,
  left(ar.content, 40)                              AS content_prefix,
  ar.snapshot_company_name,
  ar.snapshot_brand_name,
  ar.review_brand_name,
  ar.created_at
FROM public.anonymous_reviews ar
ORDER BY ar.created_at DESC;

-- 2b. E2Eテスト口コミ（content に識別文字列を含むもの）
SELECT
  ar.id,
  ar.salesperson_id,
  ar.rating,
  ar.source,
  left(ar.content, 60)                              AS content_prefix,
  ar.created_at
FROM public.anonymous_reviews ar
WHERE ar.content LIKE '%E2Eテスト%'
   OR ar.content LIKE '%テスト%'
ORDER BY ar.created_at DESC;

-- 2c. 同意記録（E2Eテスト口コミに対応するもの）
SELECT
  rc.id,
  rc.review_id,
  rc.terms_version,
  rc.created_at
FROM public.review_consents rc
WHERE rc.review_id IN (
  SELECT id FROM public.anonymous_reviews
  WHERE content LIKE '%E2Eテスト%'
     OR content LIKE '%テスト%'
)
ORDER BY rc.created_at DESC;


-- ============================================================
-- 3. 所属変更記録の確認（削除対象の営業に紐づくもの）
-- ============================================================
-- 目的: salesperson_profiles を削除すると ON DELETE CASCADE で自動削除される。
--       削除対象の営業 id を確認するための参照。再利用予定の営業のログは維持。

SELECT
  sal.id                                            AS log_id,
  sal.salesperson_id,
  sal.event_type,
  sal.affiliation_status,
  sal.recorded_at
FROM public.salesperson_affiliation_log sal
ORDER BY sal.recorded_at DESC
LIMIT 50;


-- ============================================================
-- 4. テスト決済記録の確認
-- ============================================================
-- 目的: Stripe テストモードで作成した開示記録を洗い出す。
-- Stripe live mode 切替前に要確認。

SELECT
  id,
  buyer_id,
  agent_id,
  stripe_session_id,
  created_at
FROM public.unlocked_profiles
ORDER BY created_at DESC;


-- ============================================================
-- 5. Auth ユーザーの確認
-- ============================================================
-- 目的: dev で作成したテスト用 Auth ユーザーを洗い出す。
--       本番に存在しない。再利用予定のアカウントは維持。
-- 注意: auth.users は Supabase の組み込みスキーマ。
--       Supabase Dashboard の Authentication > Users で削除する（SQL からの削除は推奨しない）。

SELECT
  u.id,
  u.email,
  u.created_at,
  u.last_sign_in_at
FROM auth.users u
ORDER BY u.created_at DESC;


-- ============================================================
-- 6. 削除実行（確認後にコメントアウトを外して実行）
-- ============================================================
-- !! 削除前に上記確認クエリで削除対象を目視確認すること !!
-- !! 削除対象の id を WHERE 句で明示的に指定すること !!
-- !! 一括削除（WHERE 1=1 等）は使用しない !!

-- -- テスト営業プロフィールの削除（id を明示）
-- DELETE FROM public.salesperson_profiles
-- WHERE id IN (
--   '<テスト営業の id をここに列挙>',
--   '<...>'
-- );

-- -- テスト口コミの削除（id を明示）
-- DELETE FROM public.anonymous_reviews
-- WHERE id IN (
--   '<テスト口コミの id をここに列挙>',
--   '<...>'
-- );

-- -- テスト決済記録の削除（id を明示）
-- DELETE FROM public.unlocked_profiles
-- WHERE id IN (
--   '<テスト決済の id をここに列挙>',
--   '<...>'
-- );


-- ============================================================
-- 7. クリーンアップ後の最終確認
-- ============================================================

SELECT 'salesperson_profiles'       AS table_name, COUNT(*) AS remaining FROM public.salesperson_profiles
UNION ALL
SELECT 'anonymous_reviews',                         COUNT(*)              FROM public.anonymous_reviews
UNION ALL
SELECT 'review_consents',                           COUNT(*)              FROM public.review_consents
UNION ALL
SELECT 'unlocked_profiles',                         COUNT(*)              FROM public.unlocked_profiles
UNION ALL
SELECT 'salesperson_affiliation_log',               COUNT(*)              FROM public.salesperson_affiliation_log;

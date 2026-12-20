-- E2E 口コミ保存確認SQL（読み取り専用）
-- 対象: comment LIKE '%公開前最終E2Eテスト%'
-- 実行場所: dev SQL Editor（iesvkpkvuylkgqxdikbi）
-- 秘匿情報（email_hash・user_id・ip_address実値・user_agent）は出力しない

-- ① 口コミ本体・スナップショット・ブランド情報
SELECT
  ar.id,
  ar.salesperson_id,
  ar.rating,
  ar.source_type,
  left(ar.content, 30)                              AS comment_prefix,
  -- P1-12 スナップショット（IPI含む列はIS NOT NULLのみ）
  (ar.snapshot_company_id IS NOT NULL)              AS has_snapshot_company,
  ar.snapshot_company_name,
  (ar.snapshot_brand_id IS NOT NULL)                AS has_snapshot_brand,
  ar.snapshot_brand_name,
  ar.snapshot_affiliation_status,
  -- 施主選択ブランド
  ar.review_brand_status,
  ar.review_brand_name,
  ar.created_at
FROM public.anonymous_reviews ar
WHERE ar.content LIKE '%公開前最終E2Eテスト%'
ORDER BY ar.created_at DESC;

-- ② 同意記録（個人情報列は存在確認のみ）
SELECT
  rc.review_id,
  rc.terms_version,
  rc.privacy_policy_version,
  rc.consent_text_version,
  (rc.ip_address  IS NOT NULL)                      AS has_ip,
  (rc.user_agent  IS NOT NULL)                      AS has_ua,
  (rc.email_hash  IS NOT NULL)                      AS has_email_hash,
  (rc.user_id     IS NOT NULL)                      AS has_user_id,
  rc.created_at
FROM public.review_consents rc
WHERE rc.review_id IN (
  SELECT id FROM public.anonymous_reviews
  WHERE content LIKE '%公開前最終E2Eテスト%'
);

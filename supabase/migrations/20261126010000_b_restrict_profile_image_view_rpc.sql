-- プロフィール画像の有料開示制御 (2/2): VIEW / RPC アクセス制御
--
-- 目的: safe_salesperson_profiles から profile_image_url を隠蔽し、
--       開示済み施主向け RPC でのみストレージパスを返す
--
-- 適用前の確認事項:
--   VIEW の依存なしは SQL 5 で確認済み
--   RPC の依存なしは SQL 6 で確認済み
--   RETURNS TABLE・SELECT 式は SQL 1 の原文と照合済み
--
-- ロールバック:
--   -- VIEW: profile_image_url を NULL::text から sp.profile_image_url に戻す
--   -- VIEW REVOKE: GRANT INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER
--                   ON public.safe_salesperson_profiles TO anon, authenticated;
--   -- RPC: profile_image_url 列を除いた SQL 1 の定義で DROP + CREATE + GRANT


-- ────────────────────────────────────────
-- ① safe_salesperson_profiles VIEW の profile_image_url を NULL 固定
-- ────────────────────────────────────────
-- CREATE OR REPLACE VIEW はオーナー・GRANT を維持するため再付与不要
-- 列順・型は SQL 2 の結果と完全一致
--   14列、profile_image_url は text 型で末尾（SQL 2 で確認済み）
CREATE OR REPLACE VIEW public.safe_salesperson_profiles AS
SELECT
  sp.id,
  COALESCE(c.name, sp.company_name)                             AS company_name,
  sp.status,
  (sp.is_verified AND sp.company_email_verified_at IS NOT NULL) AS is_verified,
  sp.department,
  sp.core_city,
  sp.available_prefectures,
  sp.specialty_styles,
  sp.qualifications,
  sp.sales_styles,
  sp.area_prefecture,
  sp.ai_summary,
  CASE
    WHEN sp.name_initials ~ '^[A-Za-z]\.[A-Za-z]\.$' THEN sp.name_initials
    ELSE NULL::text
  END                                                           AS name_initials,
  NULL::text                                                    AS profile_image_url
FROM  public.salesperson_profiles sp
LEFT JOIN public.companies c ON sp.company_id = c.id
WHERE sp.status    = 'active'
  AND sp.is_visible = true;


-- ────────────────────────────────────────
-- ② VIEW の不要な権限を剥奪
-- ────────────────────────────────────────
-- SQL 3 で anon / authenticated に書き込み系権限が付与されていることを確認済み
-- SELECT は維持する
REVOKE INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER
  ON public.safe_salesperson_profiles
  FROM anon, authenticated;


-- ────────────────────────────────────────
-- ③ get_unlocked_salesperson_profile の再作成（profile_image_url 追加）
-- ────────────────────────────────────────
-- SQL 1 確認済み: LANGUAGE sql, SECURITY DEFINER, SET search_path TO ''
-- SQL 1 確認済み: 列順は id/real_name/family_name/given_name/bio/contract_count(integer)
-- SQL 4 確認済み: EXECUTE は postgres / authenticated / service_role
-- SQL 6 確認済み: 依存なし → DROP IF EXISTS は安全
DROP FUNCTION IF EXISTS public.get_unlocked_salesperson_profile(uuid);

CREATE FUNCTION public.get_unlocked_salesperson_profile(p_agent_id uuid)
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
$$;

-- CREATE FUNCTION 時に PUBLIC / anon へ自動付与される可能性があるため先に剥奪
REVOKE ALL ON FUNCTION public.get_unlocked_salesperson_profile(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_unlocked_salesperson_profile(uuid) FROM anon;
-- SQL 4 で確認したロールにのみ付与
GRANT EXECUTE ON FUNCTION public.get_unlocked_salesperson_profile(uuid)
  TO authenticated, postgres, service_role;


-- ────────────────────────────────────────
-- ④ get_my_unlocked_salesperson_profiles の再作成（profile_image_url 追加）
-- ────────────────────────────────────────
-- SQL 1 確認済み: LANGUAGE sql, SECURITY DEFINER, SET search_path TO ''
-- SQL 1 確認済み: 列順は id/real_name/family_name/given_name/bio/contract_count(integer)/specialty_tags(text[])
-- SQL 1 確認済み: specialty_tags の SELECT 式は sp.specialty_tags
-- SQL 4 確認済み: EXECUTE は postgres / authenticated / service_role
-- SQL 6 確認済み: 依存なし → DROP IF EXISTS は安全
DROP FUNCTION IF EXISTS public.get_my_unlocked_salesperson_profiles();

CREATE FUNCTION public.get_my_unlocked_salesperson_profiles()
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
$$;

-- CREATE FUNCTION 時に PUBLIC / anon へ自動付与される可能性があるため先に剥奪
REVOKE ALL ON FUNCTION public.get_my_unlocked_salesperson_profiles() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_my_unlocked_salesperson_profiles() FROM anon;
-- SQL 4 で確認したロールにのみ付与
GRANT EXECUTE ON FUNCTION public.get_my_unlocked_salesperson_profiles()
  TO authenticated, postgres, service_role;

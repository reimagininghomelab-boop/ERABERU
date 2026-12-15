-- P1-10-3-3 STEP5-2-2 dev DB 事前確認（一括実行版）
--
-- 実行先: dev Supabase（project ref: iesvkpkvuylkgqxdikbi）の SQL Editor
--         ダッシュボードの URL に iesvkpkvuylkgqxdikbi が含まれることを確認してから実行する
-- 性質  : 読み取り専用（SELECT のみ）。データ・スキーマは変更しない
-- 出力  : 1行 = 1確認項目。check_id で識別する。result 列に JSON 配列で結果が入る
--         SQL Editor が複数文の最後の結果しか表示しない場合でも欠落しないよう、1つの SELECT にまとめている
-- 秘密情報: 氏名・メールアドレス・トークンのハッシュ・OTP は出力しない
--           （Q11 だけはテストデータの特定のためにメールアドレスで絞り込むが、出力には含めない）
-- 本番対策: Q00・Q07・Q12 は P1-10 のテーブル（brands・company_brands）を参照するため、
--           P1-10 未反映の本番で誤って実行するとエラーで止まる
--
-- 各項目の目的・確認する点: docs/p1-10-3-3/step5-2-2-db-check-and-approvals.md §7

SELECT check_id, title, result
FROM (

  -- Q00 接続先の確認（dev は companies 71件・brands 20件・company_brands 76件の見込み）
  SELECT 'Q00' AS check_id, '接続先の確認（件数）' AS title,
         jsonb_build_array(jsonb_build_object(
           'companies',      (SELECT count(*) FROM public.companies),
           'brands',         (SELECT count(*) FROM public.brands),
           'company_brands', (SELECT count(*) FROM public.company_brands),
           'salesperson_profiles', (SELECT count(*) FROM public.salesperson_profiles)
         )) AS result

  UNION ALL
  -- Q01 所属関連列の型・NULL 可否・既定値
  SELECT 'Q01', '所属関連列の定義',
         coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.column_name), '[]'::jsonb)
  FROM (
    SELECT column_name::text AS column_name, data_type::text AS data_type,
           is_nullable::text AS is_nullable, column_default::text AS column_default
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'salesperson_profiles'
      AND column_name IN (
        'status', 'is_visible', 'is_verified',
        'company_id', 'company_name', 'application_company_name',
        'application_email', 'company_email_verified_at',
        'brand_id', 'application_brand_name',
        'qr_token', 'user_id', 'created_at', 'updated_at'
      )
  ) t

  UNION ALL
  -- Q02 追加予定の列と重複・類似する既存列
  SELECT 'Q02', '重複・類似する既存列',
         coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.table_name, t.column_name), '[]'::jsonb)
  FROM (
    SELECT table_name::text AS table_name, column_name::text AS column_name, data_type::text AS data_type
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND (
           column_name ILIKE '%affiliat%'
        OR column_name ILIKE '%fc%'
        OR column_name ILIKE '%franchise%'
        OR column_name ILIKE '%relationship%'
        OR column_name ILIKE '%business_model%'
      )
  ) t

  UNION ALL
  -- Q03 salesperson_profiles の制約
  SELECT 'Q03', 'salesperson_profiles の制約',
         coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.contype, t.conname), '[]'::jsonb)
  FROM (
    SELECT conname::text AS conname, contype::text AS contype, pg_get_constraintdef(oid) AS definition
    FROM pg_constraint
    WHERE conrelid = 'public.salesperson_profiles'::regclass
  ) t

  UNION ALL
  -- Q04 salesperson_profiles のトリガーと有効状態
  SELECT 'Q04', 'salesperson_profiles のトリガー',
         coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.tgname), '[]'::jsonb)
  FROM (
    SELECT tr.tgname::text AS tgname,
           CASE tr.tgenabled WHEN 'O' THEN 'enabled' WHEN 'D' THEN 'disabled' ELSE tr.tgenabled::text END AS state,
           p.proname::text AS function_name,
           pg_get_triggerdef(tr.oid) AS definition
    FROM pg_trigger tr
    JOIN pg_proc p ON p.oid = tr.tgfoid
    WHERE tr.tgrelid = 'public.salesperson_profiles'::regclass
      AND NOT tr.tgisinternal
  ) t

  UNION ALL
  -- Q05 既存営業の所属情報の欠損（status 別）
  SELECT 'Q05', '所属情報の欠損（status別）',
         coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.status), '[]'::jsonb)
  FROM (
    SELECT status,
           count(*) AS total,
           count(*) FILTER (WHERE company_id IS NULL AND application_company_name IS NULL) AS no_company_ref,
           count(*) FILTER (WHERE company_id IS NULL AND application_company_name IS NULL AND coalesce(company_name, '') = '') AS no_company_at_all,
           count(*) FILTER (WHERE company_id IS NOT NULL AND application_company_name IS NOT NULL) AS both_company,
           count(*) FILTER (WHERE coalesce(application_email, '') = '') AS no_company_email,
           count(*) FILTER (WHERE brand_id IS NULL AND application_brand_name IS NULL) AS no_brand,
           count(*) FILTER (WHERE brand_id IS NOT NULL AND application_brand_name IS NOT NULL) AS both_brand
    FROM public.salesperson_profiles
    GROUP BY status
  ) t

  UNION ALL
  -- Q06 status・公開設定・認証状態の組み合わせ
  SELECT 'Q06', 'status・公開設定・認証状態の組み合わせ',
         coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.status, t.is_visible, t.is_verified, t.company_email_verified), '[]'::jsonb)
  FROM (
    SELECT status, is_visible, is_verified,
           (company_email_verified_at IS NOT NULL) AS company_email_verified,
           count(*) AS count
    FROM public.salesperson_profiles
    GROUP BY 1, 2, 3, 4
  ) t

  UNION ALL
  -- Q07a company_brands の関係種別の件数
  SELECT 'Q07a', 'company_brands の関係種別',
         coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.relationship_type), '[]'::jsonb)
  FROM (
    SELECT relationship_type, count(*) AS count
    FROM public.company_brands
    GROUP BY relationship_type
  ) t

  UNION ALL
  -- Q07b FC区分が1つに決まらない法人×ブランドの組み合わせ（FC側と非FC側の両方の関係を持つ）
  SELECT 'Q07b', 'FC区分が決まらない組み合わせ',
         coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.brand_key, t.company_key), '[]'::jsonb)
  FROM (
    SELECT b.brand_key, c.company_key,
           array_agg(cb.relationship_type ORDER BY cb.relationship_type) AS relationship_types
    FROM public.company_brands cb
    JOIN public.brands b    ON b.id = cb.brand_id
    JOIN public.companies c ON c.id = cb.company_id
    GROUP BY b.brand_key, c.company_key
    HAVING bool_or(cb.relationship_type IN ('franchise', 'sales_company'))
       AND bool_or(cb.relationship_type IN ('operator', 'direct', 'group'))
  ) t

  UNION ALL
  -- Q08 管理者承認・相談受付に関わる RLS ポリシー
  SELECT 'Q08', 'RLS ポリシー（salesperson_profiles・offers）',
         coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.tablename, t.policyname), '[]'::jsonb)
  FROM (
    SELECT tablename::text AS tablename, policyname::text AS policyname, cmd,
           roles::text[] AS roles, qual, with_check
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('salesperson_profiles', 'offers')
  ) t

  UNION ALL
  -- Q09 口コミのある営業の件数（status 別）
  SELECT 'Q09', '口コミのある営業（status別）',
         coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.status), '[]'::jsonb)
  FROM (
    SELECT sp.status,
           count(DISTINCT sp.id) AS salespersons_with_reviews,
           count(r.id) AS reviews
    FROM public.salesperson_profiles sp
    JOIN public.anonymous_reviews r ON r.salesperson_id = sp.id
    GROUP BY sp.status
  ) t

  UNION ALL
  -- Q10 会社メール確認トークンの残存状況（件数のみ）
  SELECT 'Q10', '確認トークンの残存（status別）',
         coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.status), '[]'::jsonb)
  FROM (
    SELECT sp.status,
           count(*) AS total_tokens,
           count(*) FILTER (WHERE v.used_at IS NULL AND v.invalidated_at IS NULL AND v.expires_at > now()) AS live_tokens
    FROM public.company_email_verifications v
    JOIN public.salesperson_profiles sp ON sp.id = v.salesperson_id
    GROUP BY sp.status
  ) t

  UNION ALL
  -- Q11 STEP5-2 のテストデータの特定（出力にメールアドレスを含めない）
  SELECT 'Q11', 'STEP5-2 テストデータ',
         coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.created_at), '[]'::jsonb)
  FROM (
    SELECT sp.id, sp.user_id, sp.created_at, sp.status, sp.is_visible, sp.is_verified,
           (sp.company_email_verified_at IS NOT NULL) AS company_email_verified,
           (sp.brand_id IS NOT NULL)                  AS has_brand_id,
           (sp.application_brand_name IS NOT NULL)    AS has_app_brand_name,
           (sp.company_id IS NOT NULL)                AS has_company_id,
           (sp.application_company_name IS NOT NULL)  AS has_app_company_name,
           (SELECT count(*) FROM public.company_email_verifications v WHERE v.salesperson_id = sp.id) AS tokens,
           (SELECT count(*) FROM public.anonymous_reviews r          WHERE r.salesperson_id = sp.id) AS reviews,
           (SELECT count(*) FROM public.unlocked_profiles u          WHERE u.agent_id = sp.id)       AS unlocks,
           (SELECT count(*) FROM public.offers o                     WHERE o.salesperson_id = sp.id) AS offers
    FROM public.salesperson_profiles sp
    WHERE lower(trim(sp.application_email)) = 'ie.hitooshi+sales02@gmail.com'
  ) t

  UNION ALL
  -- Q12 ブランド別の関係種別の内訳と、FC区分の自動判定の可否（ブランド単位）
  SELECT 'Q12', 'ブランド別の関係種別とFC区分の判定',
         coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.brand_key), '[]'::jsonb)
  FROM (
    SELECT b.brand_key, b.business_model,
           count(cb.id) AS relations,
           count(cb.id) FILTER (WHERE cb.relationship_type = 'operator')                   AS operator_rel,
           count(cb.id) FILTER (WHERE cb.relationship_type IN ('direct', 'group'))         AS direct_group_rel,
           count(cb.id) FILTER (WHERE cb.relationship_type IN ('franchise', 'sales_company')) AS fc_rel,
           CASE
             WHEN count(cb.id) = 0 THEN 'no_relation'
             WHEN count(cb.id) FILTER (WHERE cb.relationship_type IN ('franchise', 'sales_company')) = 0 THEN 'non_fc_only'
             WHEN count(cb.id) FILTER (WHERE cb.relationship_type IN ('operator', 'direct', 'group')) = 0 THEN 'fc_only'
             ELSE 'mixed'
           END AS fc_mode_by_brand
    FROM public.brands b
    LEFT JOIN public.company_brands cb ON cb.brand_id = b.id
    GROUP BY b.id, b.brand_key, b.business_model
  ) t

  UNION ALL
  -- Q13 salesperson_profiles を参照する外部キーと削除時の動作（所属記録の保存期間の判断用）
  SELECT 'Q13', 'salesperson_profiles を参照する外部キー',
         coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.referencing_table, t.conname), '[]'::jsonb)
  FROM (
    SELECT conrelid::regclass::text AS referencing_table, conname::text AS conname,
           pg_get_constraintdef(oid) AS definition
    FROM pg_constraint
    WHERE confrelid = 'public.salesperson_profiles'::regclass
      AND contype = 'f'
  ) t

  UNION ALL
  -- Q14 public スキーマの既定権限（新しいテーブルに自動で付与される権限。所属記録テーブルの権限設計用）
  SELECT 'Q14', 'public スキーマの既定権限',
         coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.owner_role, t.object_type), '[]'::jsonb)
  FROM (
    SELECT d.defaclrole::regrole::text AS owner_role,
           d.defaclobjtype::text       AS object_type,
           d.defaclacl::text           AS default_acl
    FROM pg_default_acl d
    WHERE d.defaclnamespace = 'public'::regnamespace
  ) t

) all_checks
ORDER BY check_id;

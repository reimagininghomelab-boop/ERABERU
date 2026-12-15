-- ============================================================
-- P1-10-3-2 STEP5 最終検証SQL（dev専用）
-- 対象環境: ERABERU-dev（iesvkpkvuylkgqxdikbi）のみ
-- 実行場所: dev SQL Editor（Phase 1 DDL + GRANT修正 + Phase 2データ適用後）
-- 読み取り専用。DBへの変更なし。
-- ============================================================
--
-- 確認項目:
--   01: DB識別（手動でproject_refを確認）
--   02: テーブル件数（companies 71 / brands 20 / company_brands 76 / company_licenses 65）
--   03: company_key内訳（R=20 / S=50 / NULL=1）
--   04: 列数確認（companies 15 / salesperson_profiles 39 / safe_salesperson_profiles 14）
--   05: company_brandsユニークペア数（70）
--   06: ドメイン統計（ユニーク22 / 割り当て49 / 保有47 / なし23）
--   07: ドメイン誤割り当てチェック（5件）
--   08: 除外ドメイン（unsuitable remove）の誤登録なし
--   09: 認証候補対応ブランド（18/20）
--   10: ドメイン割り当て完全一致確認（70住宅会社）
--   11: company_key / brand_key / 法人番号重複なし
--   12: FK整合性（company_brands / company_licenses）
--   13: S021 / S046未登録
--   14: S015-B013のsales_company + group各1件
--   15: 既存20住宅会社のUUID + company_key + name
--   16: 検証用会社のUUID + domains
--   17: 営業プロフィールスナップショット（7件）
--   18: 匿名口コミスナップショット（7件）
--   19: 4テーブルRLS有効確認
--   20: anon/authenticatedテーブルレベル書き込み権限なし
--   21: anon/authenticated両方の公開カラムSELECT・管理者専用カラムSELECT不可
--   22: safe_salesperson_profiles VIEW列定義（14列）
--   23: P1-5 QR受付条件（RLSポリシー + get_salesperson_by_qr_token status条件）
--   24: RPC実効実行権限（confirm_company_email / issue_company_email_verification）
--   25: カラム単位の書き込み権限残存確認
--
-- 期待値サマリー:
--   07: 全falseが合格（誤割り当てなし）
--   08: removed_domains_assigned = 0が合格
--   13: s021_count = 0 / s046_count = 0が合格
--   14: 2件が存在すること（sales_company + group）
--   20: anon/authenticatedのinsert/update/delete/truncate/trigger/references = falseが合格
--   21: 公開カラムはtrue、管理者専用カラムはfalseが合格
-- ============================================================

WITH

/* ── 01: DB識別 ─────────────────────────────────────────────
   db_name だけでは dev/prod を区別できない。
   実行前に Supabase Dashboard の URL で project_ref を確認すること。
   期待値: db_name = 'postgres'（環境固有の識別子はDashboardで確認）      */
c01 AS (
  SELECT jsonb_build_object(
    'db_name', current_database(),
    'note', 'dev確認: Supabase Dashboard URL の project_ref = iesvkpkvuylkgqxdikbi であることを手動確認'
  ) AS v
),

/* ── 02: テーブル件数 ──────────────────────────────────────
   期待値: companies=71, brands=20, company_brands=76,
           company_licenses=65, anonymous_reviews=7, contract_reviews=0 */
c02 AS (
  SELECT jsonb_build_object(
    'companies',           (SELECT COUNT(*) FROM public.companies),
    'brands',              (SELECT COUNT(*) FROM public.brands),
    'company_brands',      (SELECT COUNT(*) FROM public.company_brands),
    'company_licenses',    (SELECT COUNT(*) FROM public.company_licenses),
    'anonymous_reviews',   (SELECT COUNT(*) FROM public.anonymous_reviews),
    'contract_reviews',    (SELECT COUNT(*) FROM public.contract_reviews)
  ) AS v
),

/* ── 03: company_key内訳 ────────────────────────────────────
   期待値: r_key_count=20, s_key_count=50, null_key_count=1（検証用会社）  */
c03 AS (
  SELECT jsonb_build_object(
    'r_key_count',       (SELECT COUNT(*) FROM public.companies WHERE company_key LIKE 'R%'),
    's_key_count',       (SELECT COUNT(*) FROM public.companies WHERE company_key LIKE 'S%'),
    'null_key_count',    (SELECT COUNT(*) FROM public.companies WHERE company_key IS NULL),
    'housing_total',     (SELECT COUNT(*) FROM public.companies WHERE company_key IS NOT NULL),
    'test_company_name', (SELECT name FROM public.companies WHERE company_key IS NULL LIMIT 1)
  ) AS v
),

/* ── 04: 列数確認 ───────────────────────────────────────────
   期待値: companies=15, salesperson_profiles=39, safe_salesperson_profiles=14 */
c04 AS (
  SELECT jsonb_build_object(
    'companies_col_count', (
      SELECT COUNT(*) FROM information_schema.columns
      WHERE table_schema = 'public' AND table_name = 'companies'
    ),
    'salesperson_profiles_col_count', (
      SELECT COUNT(*) FROM information_schema.columns
      WHERE table_schema = 'public' AND table_name = 'salesperson_profiles'
    ),
    'safe_salesperson_profiles_col_count', (
      SELECT COUNT(*) FROM pg_attribute
      WHERE attrelid = 'public.safe_salesperson_profiles'::regclass
        AND attnum > 0 AND NOT attisdropped
    )
  ) AS v
),

/* ── 05: company_brandsユニークペア ─────────────────────────
   期待値: total_rows=76, unique_company_brand_pairs=70
   （R006-B006、R007-B007、R010-B010、R017-B017、R019-B019は
     operator+directの2行。S015-B013はsales_company+groupの2行。
     これら6ペアが total=76 と unique=70 の差分6件に対応。）              */
c05 AS (
  SELECT jsonb_build_object(
    'total_rows',               (SELECT COUNT(*) FROM public.company_brands),
    'unique_company_brand_pairs', (SELECT COUNT(DISTINCT (company_id, brand_id)) FROM public.company_brands)
  ) AS v
),

/* ── 06: ドメイン統計（70住宅会社対象）─────────────────────
   期待値: unique_domains=22, total_assignments=49,
           companies_with_domain=47, companies_without_domain=23           */
c06 AS (
  WITH housing AS (
    SELECT id, domains FROM public.companies WHERE company_key IS NOT NULL
  )
  SELECT jsonb_build_object(
    'unique_domains', (
      SELECT COUNT(DISTINCT d) FROM housing, LATERAL unnest(domains) d
    ),
    'total_assignments', (
      SELECT SUM(COALESCE(array_length(domains, 1), 0)) FROM housing
    ),
    'companies_with_domain', (
      SELECT COUNT(*) FROM housing WHERE array_length(domains, 1) > 0
    ),
    'companies_without_domain', (
      SELECT COUNT(*) FROM housing WHERE COALESCE(array_length(domains, 1), 0) = 0
    )
  ) AS v
),

/* ── 07: ドメイン誤割り当てチェック（5件）────────────────────
   全項目 false が合格（誤割り当てなし）
   all_misassignment_absent = true が合格                                  */
c07 AS (
  SELECT jsonb_build_object(
    'r006_has_toyotahome_tokyo',
      EXISTS(SELECT 1 FROM public.companies WHERE company_key='R006' AND 'toyotahome-tokyo.com'=ANY(domains)),
    'r007_has_hyogo_panahome',
      EXISTS(SELECT 1 FROM public.companies WHERE company_key='R007' AND 'hyogo.panahome.co.jp'=ANY(domains)),
    'r013_has_sumitomo_rd',
      EXISTS(SELECT 1 FROM public.companies WHERE company_key='R013' AND 'sumitomo-rd.co.jp'=ANY(domains)),
    'r020_has_sekisui_com',
      EXISTS(SELECT 1 FROM public.companies WHERE company_key='R020' AND 'sekisui.com'=ANY(domains)),
    'r020_has_816c_jp',
      EXISTS(SELECT 1 FROM public.companies WHERE company_key='R020' AND '816c.jp'=ANY(domains)),
    'all_misassignment_absent', NOT (
      EXISTS(SELECT 1 FROM public.companies WHERE company_key='R006' AND 'toyotahome-tokyo.com'=ANY(domains)) OR
      EXISTS(SELECT 1 FROM public.companies WHERE company_key='R007' AND 'hyogo.panahome.co.jp'=ANY(domains)) OR
      EXISTS(SELECT 1 FROM public.companies WHERE company_key='R013' AND 'sumitomo-rd.co.jp'=ANY(domains)) OR
      EXISTS(SELECT 1 FROM public.companies WHERE company_key='R020' AND 'sekisui.com'=ANY(domains)) OR
      EXISTS(SELECT 1 FROM public.companies WHERE company_key='R020' AND '816c.jp'=ANY(domains))
    )
  ) AS v
),

/* ── 08: 除外ドメイン（unsuitable remove）の誤登録チェック ──
   step4-domains-exclusion.json の recommended_action=remove かつ
   unsuitable なドメインがどの法人にも登録されていないことを確認する。
   期待値: removed_domains_assigned = 0
   対象: lifull-hm.co.jp, cleverlyhome.com, panasonic.com,
         universalhome.co.jp, sekisuiheim.com                             */
c08 AS (
  SELECT jsonb_build_object(
    'removed_domains_assigned', (
      SELECT COUNT(*)
      FROM public.companies c, LATERAL unnest(c.domains) AS d(domain)
      WHERE d.domain = ANY(ARRAY[
        'lifull-hm.co.jp', 'cleverlyhome.com', 'panasonic.com',
        'universalhome.co.jp', 'sekisuiheim.com'
      ])
    ),
    'detail', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'company_key', c.company_key, 'name', c.name, 'domain', d.domain
      ))
      FROM public.companies c, LATERAL unnest(c.domains) AS d(domain)
      WHERE d.domain = ANY(ARRAY[
        'lifull-hm.co.jp', 'cleverlyhome.com', 'panasonic.com',
        'universalhome.co.jp', 'sekisuiheim.com'
      ])
    ), '[]'::jsonb)
  ) AS v
),

/* ── 09: 認証候補対応ブランド（18/20）───────────────────────
   期待値: brands_with_auth_domain=18, brands_total=20
   認証ドメインなし: B001（アイフルホーム）, B004（クレバリーホーム）      */
c09 AS (
  SELECT jsonb_build_object(
    'brands_with_auth_domain', (
      SELECT COUNT(DISTINCT b.id)
      FROM public.brands b
      WHERE EXISTS (
        SELECT 1 FROM public.company_brands cb
        JOIN public.companies c ON cb.company_id = c.id
        WHERE cb.brand_id = b.id AND array_length(c.domains, 1) > 0
      )
    ),
    'brands_total', (SELECT COUNT(*) FROM public.brands),
    'brands_no_auth_domain', (
      SELECT jsonb_agg(
        jsonb_build_object('brand_key', b.brand_key, 'name', b.name)
        ORDER BY b.brand_key
      )
      FROM public.brands b
      WHERE NOT EXISTS (
        SELECT 1 FROM public.company_brands cb
        JOIN public.companies c ON cb.company_id = c.id
        WHERE cb.brand_id = b.id AND array_length(c.domains, 1) > 0
      )
    )
  ) AS v
),

/* ── 10: ドメイン割り当て完全一致確認（70住宅会社）────────────
   step4-domains-assignment.json の確定済みデータを期待値として使用。
   期待値: missing_entries=0, extra_entries=0, duplicate_entries=0
   法人間の共用ドメイン（sekisui.com 等）は許容する。
   検証用会社（company_key IS NULL）は集計対象外。                         */
c10 AS (
  WITH expected(company_key, domain) AS (
    VALUES
      ('R002','ai-koumuten.co.jp'),('R003','aqura.co.jp'),
      ('R005','tamahome.jp'),
      ('R006','toyotahome.co.jp'),
      ('R007','panasonic-homes.com'),('R007','gg.panasonic-homes.com'),
      ('R008','home.misawa.co.jp'),
      ('R009','yamadahomes.jp'),('R010','univa-e.jp'),
      ('R011','ichijo.co.jp'),('R012','mitsuihome.co.jp'),
      ('R014','sfc.co.jp'),('R015','daiwahouse.jp'),
      ('R016','nihonhouse-hd.co.jp'),('R017','om.asahi-kasei.co.jp'),
      ('R018','hinokiya.jp'),('R019','sekisuihouse.co.jp'),
      ('S001','sekisui.com'),('S002','sekisui.com'),
      ('S003','sekisui.com'),('S005','sekisui.com'),
      ('S006','sekisui.com'),('S007','sekisui.com'),
      ('S010','sekisui.com'),('S012','816c.jp'),
      ('S013','sekisui.com'),('S014','sekisui.com'),
      ('S015','sumitomo-rd.co.jp'),
      ('S016','toyotahome.co.jp'),('S016','toyotahome-tokyo.com'),
      ('S017','toyotahome.co.jp'),('S018','toyotahome.co.jp'),
      ('S022','gg.panasonic-homes.com'),('S023','gg.panasonic-homes.com'),
      ('S024','hyogo.panahome.co.jp'),
      ('S028','home.misawa.co.jp'),('S029','home.misawa.co.jp'),
      ('S030','home.misawa.co.jp'),('S031','home.misawa.co.jp'),
      ('S032','home.misawa.co.jp'),('S033','home.misawa.co.jp'),
      ('S034','home.misawa.co.jp'),('S035','home.misawa.co.jp'),
      ('S039','sekisuihouse.co.jp'),('S040','sekisuihouse.co.jp'),
      ('S041','sekisuihouse.co.jp'),('S042','sekisuihouse.co.jp'),
      ('S043','sekisuihouse.co.jp'),('S044','sekisuihouse.co.jp')
  ),
  actual AS (
    SELECT c.company_key, d.domain
    FROM public.companies c, LATERAL unnest(c.domains) AS d(domain)
    WHERE c.company_key IS NOT NULL
  ),
  missing AS (
    SELECT e.company_key, e.domain FROM expected e
    WHERE NOT EXISTS (SELECT 1 FROM actual a WHERE a.company_key = e.company_key AND a.domain = e.domain)
  ),
  extra AS (
    SELECT a.company_key, a.domain FROM actual a
    WHERE NOT EXISTS (SELECT 1 FROM expected e WHERE e.company_key = a.company_key AND e.domain = a.domain)
  ),
  dupes AS (
    SELECT company_key, domain FROM actual
    GROUP BY company_key, domain HAVING COUNT(*) > 1
  )
  SELECT jsonb_build_object(
    'missing_entries',   (SELECT COUNT(*) FROM missing),
    'extra_entries',     (SELECT COUNT(*) FROM extra),
    'duplicate_entries', (SELECT COUNT(*) FROM dupes),
    'missing_detail',    COALESCE((SELECT jsonb_agg(jsonb_build_object('company_key', company_key, 'domain', domain) ORDER BY company_key, domain) FROM missing), '[]'::jsonb),
    'extra_detail',      COALESCE((SELECT jsonb_agg(jsonb_build_object('company_key', company_key, 'domain', domain) ORDER BY company_key, domain) FROM extra),   '[]'::jsonb)
  ) AS v
),

/* ── 11: company_key / brand_key / 法人番号重複チェック ──────
   期待値: 全件 0（重複なし）                                              */
c11 AS (
  SELECT jsonb_build_object(
    'company_key_duplicates', (
      SELECT COUNT(*) FROM (
        SELECT company_key FROM public.companies
        WHERE company_key IS NOT NULL
        GROUP BY company_key HAVING COUNT(*) > 1
      ) t
    ),
    'brand_key_duplicates', (
      SELECT COUNT(*) FROM (
        SELECT brand_key FROM public.brands
        GROUP BY brand_key HAVING COUNT(*) > 1
      ) t
    ),
    'corporate_number_duplicates', (
      SELECT COUNT(*) FROM (
        SELECT corporate_number FROM public.companies
        WHERE corporate_number IS NOT NULL
        GROUP BY corporate_number HAVING COUNT(*) > 1
      ) t
    )
  ) AS v
),

/* ── 12: FK整合性 ───────────────────────────────────────────
   期待値: 全件 0（孤立行なし）                                            */
c12 AS (
  SELECT jsonb_build_object(
    'cb_missing_company', (
      SELECT COUNT(*) FROM public.company_brands cb
      WHERE NOT EXISTS (SELECT 1 FROM public.companies c WHERE c.id = cb.company_id)
    ),
    'cb_missing_brand', (
      SELECT COUNT(*) FROM public.company_brands cb
      WHERE NOT EXISTS (SELECT 1 FROM public.brands b WHERE b.id = cb.brand_id)
    ),
    'cl_missing_company', (
      SELECT COUNT(*) FROM public.company_licenses cl
      WHERE NOT EXISTS (SELECT 1 FROM public.companies c WHERE c.id = cl.company_id)
    )
  ) AS v
),

/* ── 13: S021 / S046 未登録 ──────────────────────────────────
   期待値: s021_count=0, s046_count=0                                     */
c13 AS (
  SELECT jsonb_build_object(
    's021_count', (SELECT COUNT(*) FROM public.companies WHERE company_key = 'S021'),
    's046_count', (SELECT COUNT(*) FROM public.companies WHERE company_key = 'S046')
  ) AS v
),

/* ── 14: S015-B013のsales_company + group各1件 ──────────────
   期待値: 2行（relationship_type = sales_company / group それぞれ1件）
   注: S015が2つの異なるrelationship_typeを持つ設計であるため、
       UNIQUE制約（company_id, brand_id, relationship_type）に違反しない。 */
c14 AS (
  SELECT jsonb_agg(
    jsonb_build_object(
      'company_key', c.company_key,
      'brand_key',   b.brand_key,
      'relationship_type', cb.relationship_type
    ) ORDER BY cb.relationship_type
  ) AS v
  FROM public.company_brands cb
  JOIN public.companies c ON cb.company_id = c.id
  JOIN public.brands b    ON cb.brand_id   = b.id
  WHERE c.company_key = 'S015' AND b.brand_key = 'B013'
),

/* ── 15: 既存20住宅会社のUUID + company_key + name ──────────
   STEP2スナップショットとのUUID一致を目視確認する。
   Phase 2 UPDATEで既存行のid(UUID)が変わっていないことを確認。            */
c15 AS (
  SELECT jsonb_agg(
    jsonb_build_object('id', id, 'company_key', company_key, 'name', name)
    ORDER BY company_key
  ) AS v
  FROM public.companies
  WHERE company_key LIKE 'R%'
),

/* ── 16: 検証用会社のUUID + domains + company_key ───────────
   company_key IS NULL。Phase 2 UPDATEの対象外のため変化なし。            */
c16 AS (
  SELECT jsonb_build_object(
    'id',          id,
    'name',        name,
    'domains',     domains,
    'company_key', company_key
  ) AS v
  FROM public.companies
  WHERE company_key IS NULL
  LIMIT 1
),

/* ── 17: 営業プロフィールスナップショット（7件）───────────────
   既存7件が維持されていること。brand_id / application_brand_name は
   NULL（今回未設定）であることを確認。                                    */
c17 AS (
  SELECT jsonb_agg(
    jsonb_build_object(
      'id',                      id,
      'user_id',                 user_id,
      'company_id',              company_id,
      'is_verified',             is_verified,
      'company_email_verified_at', company_email_verified_at,
      'status',                  status,
      'is_visible',              is_visible,
      'qr_token_hash',           md5(qr_token::text),
      'brand_id',                brand_id,
      'application_brand_name',  application_brand_name
    ) ORDER BY id
  ) AS v
  FROM public.salesperson_profiles
),

/* ── 18: 匿名口コミスナップショット ─────────────────────────
   期待値: anonymous_review_count=7, contract_review_count=0              */
c18 AS (
  SELECT jsonb_build_object(
    'anonymous_review_count', (SELECT COUNT(*) FROM public.anonymous_reviews),
    'contract_review_count',  (SELECT COUNT(*) FROM public.contract_reviews),
    'anonymous_review_ids',   (SELECT jsonb_agg(id ORDER BY id) FROM public.anonymous_reviews),
    'contract_review_ids',    (SELECT jsonb_agg(id ORDER BY id) FROM public.contract_reviews)
  ) AS v
),

/* ── 19: 4テーブルRLS有効確認 ───────────────────────────────
   期待値: 全テーブルでrls_enabled = true                                 */
c19 AS (
  SELECT jsonb_agg(
    jsonb_build_object('table', relname, 'rls_enabled', relrowsecurity)
    ORDER BY relname
  ) AS v
  FROM pg_class
  WHERE oid = ANY(ARRAY[
    'public.brands'::regclass,
    'public.company_brands'::regclass,
    'public.company_licenses'::regclass,
    'public.companies'::regclass
  ])
),

/* ── 20: anon/authenticatedテーブルレベル書き込み権限 ─────────
   期待値:
   - anon/authenticated: insert/update/delete/truncate/trigger/references = false
   - anon/authenticated: select = false（カラムレベルのみ）
   - service_role: 主要権限 = true                                        */
c20 AS (
  SELECT jsonb_agg(
    jsonb_build_object(
      'role',       r,
      'table',      t,
      'insert',     has_table_privilege(r, 'public.' || t, 'INSERT'),
      'update',     has_table_privilege(r, 'public.' || t, 'UPDATE'),
      'delete',     has_table_privilege(r, 'public.' || t, 'DELETE'),
      'truncate',   has_table_privilege(r, 'public.' || t, 'TRUNCATE'),
      'trigger',    has_table_privilege(r, 'public.' || t, 'TRIGGER'),
      'references', has_table_privilege(r, 'public.' || t, 'REFERENCES'),
      'select',     has_table_privilege(r, 'public.' || t, 'SELECT')
    ) ORDER BY r, t
  ) AS v
  FROM (VALUES
    ('anon',          'companies'),
    ('anon',          'brands'),
    ('anon',          'company_brands'),
    ('anon',          'company_licenses'),
    ('authenticated', 'companies'),
    ('authenticated', 'brands'),
    ('authenticated', 'company_brands'),
    ('authenticated', 'company_licenses'),
    ('service_role',  'companies'),
    ('service_role',  'brands'),
    ('service_role',  'company_brands'),
    ('service_role',  'company_licenses')
  ) AS roles(r, t)
),

/* ── 21: anon/authenticated両方のカラムSELECT実効権限 ─────────
   anon/authenticated の両ロールで同一カラムセットを確認する。
   公開カラム: true が期待値
   管理者専用カラム（admin_note, verification_source_url, notes, source_url等）: false が期待値 */
c21 AS (
  SELECT jsonb_agg(
    jsonb_build_object(
      'role',   r,
      'table',  t,
      'col',    col,
      'select', has_column_privilege(r, 'public.' || t, col, 'SELECT')
    ) ORDER BY t, col, r
  ) AS v
  FROM
    (VALUES ('anon'), ('authenticated')) AS roles(r)
    CROSS JOIN (VALUES
      -- companies 公開列
      ('companies', 'id'),
      ('companies', 'name'),
      ('companies', 'domains'),
      ('companies', 'company_key'),
      ('companies', 'verification_status'),
      -- companies 管理者専用列（false が期待値）
      ('companies', 'admin_note'),
      ('companies', 'verification_source_url'),
      -- brands 公開列
      ('brands', 'id'),
      ('brands', 'brand_key'),
      ('brands', 'name'),
      -- brands 管理者専用列（false が期待値）
      ('brands', 'notes'),
      -- company_brands 公開列
      ('company_brands', 'id'),
      ('company_brands', 'company_id'),
      ('company_brands', 'relationship_type'),
      -- company_brands 管理者専用列（false が期待値）
      ('company_brands', 'source_url'),
      ('company_brands', 'notes'),
      -- company_licenses 公開列
      ('company_licenses', 'id'),
      ('company_licenses', 'license_type'),
      ('company_licenses', 'company_id'),
      -- company_licenses 管理者専用列（false が期待値）
      ('company_licenses', 'admin_note'),
      ('company_licenses', 'verification_source_url')
    ) AS cols(t, col)
),

/* ── 22: safe_salesperson_profiles VIEW列定義（14列） ─────────
   Phase 1適用後と変わらず14列であることを確認する。                       */
c22 AS (
  SELECT jsonb_agg(attname ORDER BY attnum) AS v
  FROM pg_attribute
  WHERE attrelid = 'public.safe_salesperson_profiles'::regclass
    AND attnum > 0 AND NOT attisdropped
),

/* ── 23: P1-5 QR受付条件 ────────────────────────────────────
   (a) anonymous_reviews RLSポリシー確認
   (b) get_salesperson_by_qr_token の status 条件確認
   期待値: status_condition に 'pending', 'active', 'admin_hidden' が含まれること
           suspended / rejected が含まれないこと                           */
c23 AS (
  SELECT jsonb_build_object(
    'anonymous_reviews_policies', (
      SELECT jsonb_agg(
        jsonb_build_object(
          'policyname', polname,
          'cmd',        polcmd,
          'qual',       pg_get_expr(polqual, polrelid)
        ) ORDER BY polname
      )
      FROM pg_policy
      WHERE polrelid = 'public.anonymous_reviews'::regclass
    ),
    'qr_function_status_condition', (
      SELECT (regexp_match(
        pg_get_functiondef('public.get_salesperson_by_qr_token(text)'::regprocedure),
        'status\s+IN\s*\([^)]+\)'
      ))[1]
    )
  ) AS v
),

/* ── 24: RPC実効実行権限（confirm_company_email / issue_company_email_verification）
   migration 20261105000000 で service_role 専用に設定済み。
   期待値: anon=false, authenticated=false, service_role=true（両RPC）      */
c24 AS (
  SELECT jsonb_build_object(
    'confirm_company_email', jsonb_build_object(
      'anon',          has_function_privilege('anon',          'public.confirm_company_email(text)',                    'EXECUTE'),
      'authenticated', has_function_privilege('authenticated', 'public.confirm_company_email(text)',                    'EXECUTE'),
      'service_role',  has_function_privilege('service_role',  'public.confirm_company_email(text)',                    'EXECUTE')
    ),
    'issue_company_email_verification', jsonb_build_object(
      'anon',          has_function_privilege('anon',          'public.issue_company_email_verification(uuid, text)',   'EXECUTE'),
      'authenticated', has_function_privilege('authenticated', 'public.issue_company_email_verification(uuid, text)',   'EXECUTE'),
      'service_role',  has_function_privilege('service_role',  'public.issue_company_email_verification(uuid, text)',   'EXECUTE')
    )
  ) AS v
),

/* ── 25: カラム単位の書き込み権限残存確認 ────────────────────
   (a) information_schema.column_privileges: 直接付与された権限カタログ
   (b) has_column_privilege: anon/authenticated の実効INSERT/UPDATE/REFERENCES権限
   期待値: (a) write_col_privileges_count=0, (b) 全行 false                */
c25 AS (
  WITH catalog_check AS (
    SELECT COUNT(*)::int AS write_col_privileges_count,
      CASE WHEN COUNT(*) > 0
        THEN jsonb_agg(jsonb_build_object(
          'table',     table_name,
          'grantee',   grantee,
          'col',       column_name,
          'privilege', privilege_type
        ))
        ELSE '[]'::jsonb
      END AS detail
    FROM information_schema.column_privileges
    WHERE table_schema = 'public'
      AND table_name IN ('companies', 'brands', 'company_brands', 'company_licenses')
      AND grantee IN ('anon', 'authenticated', 'PUBLIC')
      AND privilege_type IN ('INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'TRIGGER', 'REFERENCES')
  ),
  effective_check AS (
    SELECT jsonb_agg(
      jsonb_build_object(
        'role', r, 'table', t, 'col', col, 'privilege', priv,
        'has_priv', has_column_privilege(r, 'public.' || t, col, priv)
      ) ORDER BY t, col, r, priv
    ) FILTER (WHERE has_column_privilege(r, 'public.' || t, col, priv)) AS write_effective_detail
    FROM
      (VALUES ('anon'), ('authenticated')) AS roles(r)
      CROSS JOIN (VALUES
        ('companies',       'id'),        ('companies',       'name'),
        ('brands',          'id'),        ('brands',          'name'),
        ('company_brands',  'id'),        ('company_licenses','id')
      ) AS cols(t, col)
      CROSS JOIN (VALUES ('INSERT'), ('UPDATE'), ('REFERENCES')) AS privs(priv)
  )
  SELECT jsonb_build_object(
    'write_col_privileges_count', c.write_col_privileges_count,
    'catalog_detail',             c.detail,
    'effective_write_found',      COALESCE(e.write_effective_detail, '[]'::jsonb)
  ) AS v
  FROM catalog_check c, effective_check e
)

SELECT section, result
FROM (
  SELECT '01_db_identity'            AS section, (SELECT v FROM c01) AS result
  UNION ALL
  SELECT '02_table_counts',                       (SELECT v FROM c02)
  UNION ALL
  SELECT '03_company_key_breakdown',              (SELECT v FROM c03)
  UNION ALL
  SELECT '04_column_counts',                      (SELECT v FROM c04)
  UNION ALL
  SELECT '05_company_brand_pairs',                (SELECT v FROM c05)
  UNION ALL
  SELECT '06_domain_stats',                       (SELECT v FROM c06)
  UNION ALL
  SELECT '07_domain_misassignment',               (SELECT v FROM c07)
  UNION ALL
  SELECT '08_removed_domains_check',              (SELECT v FROM c08)
  UNION ALL
  SELECT '09_auth_brand_coverage',                (SELECT v FROM c09)
  UNION ALL
  SELECT '10_r_key_domains_detail',               (SELECT v FROM c10)
  UNION ALL
  SELECT '11_key_uniqueness',                     (SELECT v FROM c11)
  UNION ALL
  SELECT '12_fk_integrity',                       (SELECT v FROM c12)
  UNION ALL
  SELECT '13_s021_s046_absent',                   (SELECT v FROM c13)
  UNION ALL
  SELECT '14_s015_b013_relations',                (SELECT v FROM c14)
  UNION ALL
  SELECT '15_r_key_uuids',                        (SELECT v FROM c15)
  UNION ALL
  SELECT '16_test_company',                       (SELECT v FROM c16)
  UNION ALL
  SELECT '17_salesperson_snapshot',               (SELECT v FROM c17)
  UNION ALL
  SELECT '18_review_snapshot',                    (SELECT v FROM c18)
  UNION ALL
  SELECT '19_rls_enabled',                        (SELECT v FROM c19)
  UNION ALL
  SELECT '20_table_level_grants',                 (SELECT v FROM c20)
  UNION ALL
  SELECT '21_column_privileges',                  (SELECT v FROM c21)
  UNION ALL
  SELECT '22_safe_view_columns',                  (SELECT v FROM c22)
  UNION ALL
  SELECT '23_qr_acceptance_policy',               (SELECT v FROM c23)
  UNION ALL
  SELECT '24_rpc_privileges',                     (SELECT v FROM c24)
  UNION ALL
  SELECT '25_col_write_privileges_absent',         (SELECT v FROM c25)
) t
ORDER BY section;

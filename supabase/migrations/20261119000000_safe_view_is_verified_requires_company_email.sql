-- safe_salesperson_profiles の is_verified を「会社メール確認済み かつ ドメイン一致」に限定する
--
-- 目的:
--   公開画面（検索・詳細・マップ）の「会社ドメイン一致」表示を、会社メールの所有確認
--   （salesperson_profiles.company_email_verified_at）が済んだ営業に限定する。
--   20261105000000 より前の行には、ログイン用メールのドメイン一致で付いた is_verified = true が
--   残っており（同 migration で一括補完しない方針）、所有未確認でも表示される経路があった。
--   公開画面の表示用の判定であり、salesperson_profiles.is_verified 自体は変更しない。
--
-- 依存関係:
--   - 20261028001940_safe_view_remove_kanji_initials_fallback.sql
--       現行の VIEW 定義。本 migration は is_verified の式以外をこの定義のまま再作成する。
--   - 20261105000000_company_email_verification.sql
--       salesperson_profiles.company_email_verified_at を追加する。
--       この migration が未適用の環境では列が存在せずエラーになる（トランザクション内で失敗し、VIEW は変わらない）。
--       本番では 20261105000000 の適用を確認してから適用すること。
--
-- 適用前の dev 調査結果（ERABERU-dev・2026-11-19・読み取り専用）:
--   VIEW 定義     : 20261028001940 と一致
--   所有者        : postgres
--   reloptions    : NULL（security_invoker なし）
--   列            : 14 列。is_verified は 4 番目・boolean
--   company_email_verified_at : timestamptz・NULL 許可
--   依存するビュー・関数 : 確認範囲で 0 件
--   公開中（active かつ is_visible）: 4 件。現行 VIEW の is_verified = true は 4 件
--   本 migration による表示変化の予測 : 0 件
--
-- 変更点:
--   is_verified の式のみ（sp.is_verified → sp.is_verified AND sp.company_email_verified_at IS NOT NULL）。
--   列名・列順・型（boolean）、FROM / JOIN / WHERE、他の列の式は 20261028001940 のまま。
--   reloptions は NULL のため WITH 句は付けない。
--   CREATE OR REPLACE VIEW のため、所有者と既存の権限は維持される（DROP しない）。
--   VIEW は所有者（postgres）の権限で実行されるため、anon / authenticated への GRANT 追加は不要。
--   company_email_verified_at の値は公開しない（真偽値の判定にのみ使う）。
--   is_verified が NULL かつ確認済みの行は NULL を返す（画面では false と同じ扱い）。
--
-- 触れないもの:
--   salesperson_profiles / companies のデータ・定義・権限・RLS、GRANT / REVOKE、
--   関数・トリガー、公開条件（WHERE）、他の VIEW

CREATE OR REPLACE VIEW public.safe_salesperson_profiles AS
SELECT
  sp.id,
  COALESCE(c.name, sp.company_name) AS company_name,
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
  END AS name_initials,
  sp.profile_image_url
FROM public.salesperson_profiles sp
LEFT JOIN public.companies c ON sp.company_id = c.id
WHERE sp.status = 'active'
  AND sp.is_visible = true;

-- 適用後の確認クエリ（手動・読み取り専用。適用前の結果と比較する）:
--   SELECT c.relowner::regrole AS owner, c.relacl, c.reloptions, c.relkind
--   FROM pg_class c WHERE c.oid = 'public.safe_salesperson_profiles'::regclass;
--   → 所有者 postgres、relacl・reloptions（NULL）が適用前と同一であること
--
--   SELECT a.attnum, a.attname, format_type(a.atttypid, a.atttypmod) AS type
--   FROM pg_attribute a
--   WHERE a.attrelid = 'public.safe_salesperson_profiles'::regclass
--     AND a.attnum > 0 AND NOT a.attisdropped
--   ORDER BY a.attnum;
--   → 14 列。列番号・列名・型が適用前と同一（is_verified は 4 番目・boolean）であること
--
--   SELECT is_verified, count(*) AS n FROM public.safe_salesperson_profiles GROUP BY 1 ORDER BY 1;
--   → 合計件数が適用前と同じであること（dev の想定: true が 4 件）
--
--   SELECT count(*) AS mismatched
--   FROM public.safe_salesperson_profiles v
--   JOIN public.salesperson_profiles sp ON sp.id = v.id
--   WHERE v.is_verified IS DISTINCT FROM (sp.is_verified AND sp.company_email_verified_at IS NOT NULL);
--   → 0 件であること
--
--   SELECT has_column_privilege('anon', 'public.salesperson_profiles', 'company_email_verified_at', 'SELECT') AS anon_can_read;
--   → false のままであること
--
-- ロールバック（必要な場合のみ手動実行）: 20261028001940 の定義に戻す
--   CREATE OR REPLACE VIEW public.safe_salesperson_profiles AS
--   SELECT
--     sp.id,
--     COALESCE(c.name, sp.company_name) AS company_name,
--     sp.status,
--     sp.is_verified,
--     sp.department,
--     sp.core_city,
--     sp.available_prefectures,
--     sp.specialty_styles,
--     sp.qualifications,
--     sp.sales_styles,
--     sp.area_prefecture,
--     sp.ai_summary,
--     CASE
--       WHEN sp.name_initials ~ '^[A-Za-z]\.[A-Za-z]\.$' THEN sp.name_initials
--       ELSE NULL::text
--     END AS name_initials,
--     sp.profile_image_url
--   FROM public.salesperson_profiles sp
--   LEFT JOIN public.companies c ON sp.company_id = c.id
--   WHERE sp.status = 'active'
--     AND sp.is_visible = true;

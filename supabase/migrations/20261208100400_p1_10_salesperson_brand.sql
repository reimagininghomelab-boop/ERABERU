-- P1-10 salesperson_profiles にブランド関連列を追加
--
-- 追加列:
--   brand_id — 登録時に選択したブランド（brands テーブル FK）
--   application_brand_name — 未登録ブランドの入力名（brand_id が NULL の場合）
--
-- salesperson_key は P1-10-3-1 の目的に不要のため追加しない。
--
-- 触れないもの:
--   既存列・RLS・GRANT・トリガー（block_status_self_approve, block_company_self_change）・
--   safe_salesperson_profiles VIEW

ALTER TABLE public.salesperson_profiles
  ADD COLUMN brand_id uuid REFERENCES public.brands(id),
  ADD COLUMN application_brand_name text;

-- 適用後確認クエリ:
--   SELECT column_name, data_type, is_nullable
--   FROM information_schema.columns
--   WHERE table_schema = 'public' AND table_name = 'salesperson_profiles'
--     AND column_name IN ('brand_id', 'application_brand_name');
--   → 2行。brand_id: uuid/YES, application_brand_name: text/YES
--
--   SELECT a.attnum, a.attname FROM pg_attribute a
--   WHERE a.attrelid = 'public.safe_salesperson_profiles'::regclass
--     AND a.attnum > 0 AND NOT a.attisdropped
--   ORDER BY a.attnum;
--   → 14列（変更なし）
--
-- ロールバック:
--   ALTER TABLE public.salesperson_profiles
--     DROP COLUMN IF EXISTS brand_id,
--     DROP COLUMN IF EXISTS application_brand_name;

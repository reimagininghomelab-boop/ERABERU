-- block_status_self_approve トリガー関数の記録と改善
--
-- 変更点:
--   1. SECURITY DEFINER → SECURITY INVOKER（他トリガーと統一）
--   2. 信頼ロールのホワイトリスト方式（明示的許可）
--   3. SET search_path TO ''
--
-- 影響:
--   confirm_company_email RPC: service_role → ホワイトリスト通過 ✓
--   register-profile API: service_role → ホワイトリスト通過 ✓
--   admin ページ: authenticated + 管理者UUID → 管理者チェック通過 ✓
--   ダッシュボード: status/is_verified 不変 → トリガー不発火 ✓
--
-- ロールバック:
--   既存の関数定義がリポジトリにないため、ロールバックは手動で
--   SECURITY DEFINER 版に戻す必要がある。
--   本 migration 適用前に SQL-2 で取得した定義を保管しておくこと

CREATE OR REPLACE FUNCTION public.prevent_salesperson_status_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path TO ''
AS $$
BEGIN
  -- 信頼できる DB ロール（ホワイトリスト）
  IF current_user IN ('postgres', 'service_role', 'supabase_admin') THEN
    RETURN NEW;
  END IF;

  -- 管理者は authenticated で admin ページから status を更新する
  IF current_user = 'authenticated'
     AND auth.uid() IN (
       'edef7d9e-b268-4c7f-9500-73210d5547c2'::uuid,
       '344ef3cb-e4a2-4187-946c-129d75247d49'::uuid
     )
  THEN
    RETURN NEW;
  END IF;

  -- status / is_verified の変更を拒否
  IF NEW.status      IS DISTINCT FROM OLD.status
  OR NEW.is_verified IS DISTINCT FROM OLD.is_verified THEN
    RAISE EXCEPTION '管理者のみ status / is_verified を変更できます'
      USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END;
$$;

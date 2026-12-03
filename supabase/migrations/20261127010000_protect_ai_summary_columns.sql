-- AI紹介文カラムの直接更新を防止する
-- 正規経路: api/ai/* の3ルートが service_role で更新する
--
-- 適用前の確認:
--   AI 3ルートのコード変更（service_role 化）が先にデプロイ済みであること
--   逆にするとトリガーが正規の UPDATE をブロックする
--
-- ロールバック:
--   DROP TRIGGER IF EXISTS block_ai_summary_self_change ON salesperson_profiles;
--   DROP FUNCTION IF EXISTS public.prevent_ai_summary_self_change();

CREATE OR REPLACE FUNCTION public.prevent_ai_summary_self_change()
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

  IF NEW.ai_summary                    IS DISTINCT FROM OLD.ai_summary
  OR NEW.ai_last_auto_generated_at     IS DISTINCT FROM OLD.ai_last_auto_generated_at
  OR NEW.ai_review_count_at_generation IS DISTINCT FROM OLD.ai_review_count_at_generation
  THEN
    RAISE EXCEPTION 'AI紹介文は直接変更できません'
      USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.prevent_ai_summary_self_change() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.prevent_ai_summary_self_change() FROM anon;
REVOKE ALL ON FUNCTION public.prevent_ai_summary_self_change() FROM authenticated;

CREATE TRIGGER block_ai_summary_self_change
  BEFORE UPDATE ON public.salesperson_profiles
  FOR EACH ROW
  EXECUTE FUNCTION public.prevent_ai_summary_self_change();

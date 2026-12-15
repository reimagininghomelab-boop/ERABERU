-- P1-10-3-3 STEP5-2-5-3A: 無所属時の department = NULL を DB で保証
--
-- 目的: authenticated による直接 UPDATE（ブラウザ Supabase クライアント）で
--       無所属営業に department を設定できる状態を DB レベルで禁止する。
--       API（company-settings）は無所属時に null 強制済みだが、
--       register-profile および将来の更新経路を含む全経路に対してサーフガードを追加する。
--
-- 前提確認（dev SQL Editor で実施済み, 2026-12-12）:
--   - affiliation_status = 'unaffiliated' かつ department IS NOT NULL の行: 0件
--   - 既存 CHECK 制約に department を扱うものはなし
--   - 既存トリガー関数に department への言及はなし
--
-- 既存制約との関係:
--   - salesperson_profiles_unaffiliated_consistency_check（無所属→status≠active, is_verified=false, 所属列 NULL）
--     の対象に department は含まれていない。本制約はそれを補完する独立した制約。
--
-- 適用後の影響:
--   - 無所属かつ department 非 NULL の INSERT/UPDATE → 23514 で拒否
--   - 既存データへの影響: なし（unaffiliated_with_department = 0件）
--   - register-profile API は無所属時の department nullification が未対応のため、
--     非 NULL の department を送信すると 23514 になる（汎用エラーメッセージで 400 を返す）。
--     別途 isUnaffiliated 時に department = null を追加する最小修正が必要（STEP5-2-5-3A Step 4 以降）

ALTER TABLE public.salesperson_profiles
  ADD CONSTRAINT salesperson_profiles_department_by_affiliation_check
    CHECK (affiliation_status IS DISTINCT FROM 'unaffiliated' OR department IS NULL);

-- salesperson_profiles の authenticated の未使用な権限を剥奪する
--
-- 目的:
--   public.salesperson_profiles について、authenticated に付与されているが
--   呼び出し元が存在しない DELETE / TRUNCATE / TRIGGER / REFERENCES を剥奪する。
--   TRUNCATE は RLS と行単位トリガーの対象外であり、DELETE は REST から実行可能な経路のため、
--   RLS ポリシーの内容に依存せず GRANT 側でも封鎖する（多層防御）。
--
-- 適用前の本番調査結果（確認済み）:
--   RLS            : enabled
--   authenticated  : SELECT / UPDATE / DELETE / REFERENCES / TRIGGER / TRUNCATE
--                    （INSERT は 20261021064226 で剥奪済み）
--   ポリシー       : authenticated の本人 SELECT / UPDATE ポリシーあり
--   トリガー       : 会社情報・status・フリガナ・イニシャルの保護トリガーあり
--
-- 現行コードの利用経路（全件調査済み）:
--   DELETE / upsert / TRUNCATE : 0 件
--   SELECT : 営業判定（Header・TOP・ログイン・検索・マップ・詳細）、登録画面の復元、
--            ダッシュボード（本人行の全列）、管理画面（管理者 RLS で全行）、AI ルート
--   UPDATE : ダッシュボード（公開切替・QR 再発行・顔写真・プロフィール保存）、
--            管理画面（status・QR 再発行）、AI ルート（ai_summary 等）
--   INSERT / pending 再送信の UPDATE : register-profile API（service_role）
--
-- 触れないもの:
--   authenticated の SELECT / UPDATE、anon / service_role / postgres の権限、
--   列単位 GRANT、RLS ポリシー、トリガー、テーブル定義、他のテーブル

REVOKE DELETE, TRUNCATE, TRIGGER, REFERENCES
ON TABLE public.salesperson_profiles
FROM authenticated;

-- 適用後の確認クエリ（手動）:
--   SELECT p AS privilege, has_table_privilege('authenticated', 'public.salesperson_profiles', p) AS granted
--   FROM unnest(ARRAY['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER']) p;
--   → SELECT / UPDATE のみ true
--   （PUBLIC や他ロール経由の付与があると true が残るため、その場合は別途調査する）
--
-- 適用後テスト:
--   - 営業ダッシュボード: プロフィール保存・公開切替・QR 再発行・顔写真更新が成功する
--   - 管理画面: 承認・非公開・再公開・QR 再発行・AI 紹介文の生成が成功する
--   - 営業の新規登録（register-profile API・service_role）が成功する
--   - 一般ユーザー JWT で salesperson_profiles に DELETE → 権限エラー
--
-- ロールバック（必要な場合のみ手動実行）:
--   GRANT DELETE, TRUNCATE, TRIGGER, REFERENCES
--     ON TABLE public.salesperson_profiles TO authenticated;

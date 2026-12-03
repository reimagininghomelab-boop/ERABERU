-- 本番仮データ削除SQL
-- 作成日: 2026-11-30
-- 最終更新: 2026-12-03 Rev2（RAISE EXCEPTION構文修正・unlocked_profiles/profiles カラム名修正・
--   バックアップ差分確認SQL追加・Vercel書き込み防止手順修正）
-- 目的: 実営業テスト開始前に、本番の仮営業プロフィールと関連データを削除する
--
-- 実行場所: Supabase SQL Editor（本番）
-- 実行者: 管理者
--
-- ═══════════════════════════════════════════════════════════
-- FK・CASCADE・トリガー確認結果（backup_schema.sql より確定）
-- ═══════════════════════════════════════════════════════════
--
-- ■ salesperson_profiles.id を参照する FK（CASCADE で自動削除されるもの）
--   anonymous_reviews.salesperson_id → salesperson_profiles.id  ON DELETE CASCADE
--   favorites.salesperson_id         → salesperson_profiles.id  ON DELETE CASCADE
--   messages.agent_id                → salesperson_profiles.id  ON DELETE CASCADE
--   unlocked_profiles.agent_id       → salesperson_profiles.id  ON DELETE CASCADE
--
-- ■ salesperson_profiles.id を参照する FK（NO ACTION: 先に削除が必要）
--   offers.salesperson_id → salesperson_profiles.id  NO ACTION（デフォルト）
--
-- ■ FK なし（salesperson_profiles と直接の参照関係なし）
--   contract_reviews  — salesperson_id 列はあるが FK 制約なし（スキーマバックアップで確認済み）
--   review_consents   — review_id → anonymous_reviews.id ON DELETE SET NULL
--   pending_reviews   — FK なし（独立テーブル）
--
-- ■ auth.users を参照する FK（Auth 削除時の影響）
--   profiles.id                       → auth.users.id  ON DELETE CASCADE
--   anonymous_reviews.user_id         → auth.users.id  ON DELETE SET NULL
--   favorites.user_id                 → auth.users.id  ON DELETE CASCADE
--   offers.buyer_id                   → auth.users.id  NO ACTION
--   salesperson_profiles.user_id      → auth.users.id  NO ACTION
--   ※ salesperson_profiles と offers は セクション2 で先に削除されるため、
--     Auth 削除時に NO ACTION 違反は発生しない
--
-- ■ profiles.id を参照する FK（profiles CASCADE 削除時の影響）
--   messages.buyer_id         → profiles.id  ON DELETE CASCADE
--   unlocked_profiles.buyer_id → profiles.id  ON DELETE CASCADE
--   ※ いずれもセクション2で salesperson_profiles CASCADE により先に削除済み
--
-- ■ トリガー（DELETE では発火しないもの）
--   block_company_self_change     — BEFORE UPDATE（DELETE 無関係）
--   block_status_self_approve     — BEFORE UPDATE（DELETE 無関係）
--   on_contract_review_posted     — AFTER INSERT（DELETE 無関係）
--   send-review-webhook           — AFTER INSERT on pending_reviews（DELETE 無関係）
--   sync_salesperson_name_fields  — BEFORE INSERT OR UPDATE（DELETE 無関係）
--
-- ═══════════════════════════════════════════════════════════
--
-- 削除対象:
--   (A) salesperson_profiles 12件 + 関連テーブル（SQL で実行: セクション2）
--       CASCADE: anonymous_reviews(187) / unlocked_profiles(6) / messages(0) / favorites(3)
--       明示削除: review_consents(2) / offers(2) / contract_reviews(24) / pending_reviews(3)
--   (B) Storage ファイル 1件（Storage API で削除: セクション4-B ★Auth削除より先）
--       → 875f5a7b-d226-47c2-8ecd-6f3b6cceed86/avatar.jpg のみ
--       → storage.objects の SQL 直接 DELETE は不可。Storage API または Dashboard から削除すること。
--   (C) Auth ユーザー 8件（Dashboard から手動削除: セクション4-C）
--       → profiles テーブルは auth.users(id) ON DELETE CASCADE で自動削除される（FK確認済み）
--       → 管理者2件は絶対に維持する
--
-- 管理者（維持対象）:
--   344ef3cb-e4a2-4187-946c-129d75247d49
--   edef7d9e-b268-4c7f-9500-73210d5547c2
--
-- 実行順序: セクション0(書き込み防止) → セクション1(確認) → セクション2(SQL実行)
--           → セクション3(SQL後確認) → セクション4-B(Storage削除) → セクション4-C(Auth削除)
--           → セクション5(最終確認) → セクション0復旧
--
-- 注意:
--   - このファイルは migration フォルダに入れない（通常の migration 適用で実行されないようにする）
--   - 実行前に「削除直前確認SQL」を実行し、結果を保存すること
--   - c_payment_check_completed を true に変更しないと削除は実行されない
--   - Storage 削除は Auth 削除の前に行うこと（逆順にすると画像実体が孤立する）
--   - Auth 削除は salesperson_profiles 削除の後に行うこと（順序厳守）
--   - 削除対象UUIDは固定。管理者以外を一律削除する処理は禁止


-- ============================================================
-- 0. 新規書き込み防止（セクション2実行前に実施）
--
--    publicテーブル削除から Storage・Auth 削除完了までの間に
--    新規登録や口コミ投稿が発生しないようにする。
--
--    ★ 重要: Standard Protection は本番カスタムドメインを保護しない ★
--    Vercel公式仕様（2026年12月確認）: Standard Protection のデフォルトスコープは
--    Preview URLのみを保護し、本番ドメイン（カスタムドメイン・.vercel.app）は
--    パブリックのままとなる。Standard Protection だけでは本番への書き込みを防げない。
--
--    ── 方法A: Password Protection（Pro/Enterprise プランのみ）──
--    Vercel Dashboard > Project Settings > Deployment Protection
--    > Password Protection セクション > 「Require Password」を有効化
--    > 保護スコープ: 「All Deployments」を選択（← ここが重要）
--    > 任意のパスワードを設定 > Save
--
--    注意:
--    - Standard Protection や Preview のみのスコープでは本番を保護できない
--    - Pro プランでは $20/月の追加料金が発生する
--    - 作業完了後は必ず Password Protection を無効化すること
--
--    確認: https://PRODUCTION_URL にアクセスし、パスワード入力が要求されることを確認する
--
--    ── 方法B: Remove from Production（全プラン共通・無料）──
--    Pro プラン未契約または追加費用を避けたい場合:
--    1. Vercel Dashboard > Project > Deployments
--    2. 現在の Production デプロイメントの「…」メニュー > 「Remove from Production」
--    3. 本番 URL（カスタムドメイン・.vercel.app）が 404 になることを確認してから作業開始
--    4. 全作業完了後、同じデプロイメントを「Promote to Production」で復旧する
--
--    ── Supabase への直接書き込みについて ──
--    アプリケーション経由でない直接書き込み（Supabase Dashboard の SQL Editor 等）は
--    上記の Vercel 停止では防げない。ただし、既存の RLS ポリシーにより:
--    - anon ロール: 口コミ INSERT のみ可能（pending_reviews は RLS で INSERT 許可）
--    - authenticated ロール: 自分のデータのみ操作可能
--    メンテナンス中は他の管理者アカウントへの共有を行わず、
--    SQL Editor での操作を本手順書の範囲に限定すること。
--
--    ★ テーブルロック（セクション2内）は DO ブロック実行中の同時書き込みのみ防止する。
--      Storage・Auth の手動削除中は上記の方法でサイト自体を停止すること。
-- ============================================================


-- ============================================================
-- 1. 削除直前確認SQL（読み取り専用）
--    結果をCSV等で保存してから削除実行SQLに進むこと
-- ============================================================

-- (1-A) 削除対象の営業プロフィール一覧
SELECT
  sp.id,
  sp.user_id,
  sp.status,
  sp.is_verified,
  sp.company_name,
  sp.family_name,
  sp.given_name,
  sp.created_at
FROM salesperson_profiles sp
WHERE sp.id IN (
  '12ceb1a7-9821-4e48-96fe-73f4f29e294d',
  '2b910350-0cad-4d24-a658-3c67c392f63c',
  '3c6d1156-d2ab-49ae-8eb0-64c40f528f56',
  '3d2fed7b-7fc1-4435-b906-4f0e9679aa94',
  '5c360b6d-5a87-4698-ab7b-c0cb8d514fc1',
  '63fdb691-b220-484d-823b-2e217d46afbf',
  '66b05aca-04e2-44cb-b676-ec90ece1ff40',
  '6b50043d-ccfc-4e5b-abb5-f8db8fc43391',
  '72efde97-e0ff-49de-a6d1-331f63a1cf09',
  'cbd1bc90-5500-4e48-ab04-b8801f01f60a',
  'd1aab17a-807a-4914-895f-53931723ba9a',
  'd781bcee-592e-4874-88d6-2ae6e249d79b'
)
ORDER BY sp.created_at;

-- (1-B) 関連テーブルの件数（バックアップ時点の想定件数を併記）
SELECT 'salesperson_profiles' AS tbl,
  count(*) AS total,
  count(*) FILTER (WHERE id IN (
    '12ceb1a7-9821-4e48-96fe-73f4f29e294d','2b910350-0cad-4d24-a658-3c67c392f63c',
    '3c6d1156-d2ab-49ae-8eb0-64c40f528f56','3d2fed7b-7fc1-4435-b906-4f0e9679aa94',
    '5c360b6d-5a87-4698-ab7b-c0cb8d514fc1','63fdb691-b220-484d-823b-2e217d46afbf',
    '66b05aca-04e2-44cb-b676-ec90ece1ff40','6b50043d-ccfc-4e5b-abb5-f8db8fc43391',
    '72efde97-e0ff-49de-a6d1-331f63a1cf09','cbd1bc90-5500-4e48-ab04-b8801f01f60a',
    'd1aab17a-807a-4914-895f-53931723ba9a','d781bcee-592e-4874-88d6-2ae6e249d79b'
  )) AS target,
  12 AS backup_expected
FROM salesperson_profiles

UNION ALL
SELECT 'anonymous_reviews', count(*),
  count(*) FILTER (WHERE salesperson_id IN (
    '12ceb1a7-9821-4e48-96fe-73f4f29e294d','2b910350-0cad-4d24-a658-3c67c392f63c',
    '3c6d1156-d2ab-49ae-8eb0-64c40f528f56','3d2fed7b-7fc1-4435-b906-4f0e9679aa94',
    '5c360b6d-5a87-4698-ab7b-c0cb8d514fc1','63fdb691-b220-484d-823b-2e217d46afbf',
    '66b05aca-04e2-44cb-b676-ec90ece1ff40','6b50043d-ccfc-4e5b-abb5-f8db8fc43391',
    '72efde97-e0ff-49de-a6d1-331f63a1cf09','cbd1bc90-5500-4e48-ab04-b8801f01f60a',
    'd1aab17a-807a-4914-895f-53931723ba9a','d781bcee-592e-4874-88d6-2ae6e249d79b'
  )), 187
FROM anonymous_reviews

UNION ALL
SELECT 'contract_reviews', count(*),
  count(*) FILTER (WHERE salesperson_id IN (
    '12ceb1a7-9821-4e48-96fe-73f4f29e294d','2b910350-0cad-4d24-a658-3c67c392f63c',
    '3c6d1156-d2ab-49ae-8eb0-64c40f528f56','3d2fed7b-7fc1-4435-b906-4f0e9679aa94',
    '5c360b6d-5a87-4698-ab7b-c0cb8d514fc1','63fdb691-b220-484d-823b-2e217d46afbf',
    '66b05aca-04e2-44cb-b676-ec90ece1ff40','6b50043d-ccfc-4e5b-abb5-f8db8fc43391',
    '72efde97-e0ff-49de-a6d1-331f63a1cf09','cbd1bc90-5500-4e48-ab04-b8801f01f60a',
    'd1aab17a-807a-4914-895f-53931723ba9a','d781bcee-592e-4874-88d6-2ae6e249d79b'
  )), 24
FROM contract_reviews

UNION ALL
SELECT 'review_consents', count(*),
  count(*) FILTER (WHERE review_id IN (
    SELECT id FROM anonymous_reviews WHERE salesperson_id IN (
      '12ceb1a7-9821-4e48-96fe-73f4f29e294d','2b910350-0cad-4d24-a658-3c67c392f63c',
      '3c6d1156-d2ab-49ae-8eb0-64c40f528f56','3d2fed7b-7fc1-4435-b906-4f0e9679aa94',
      '5c360b6d-5a87-4698-ab7b-c0cb8d514fc1','63fdb691-b220-484d-823b-2e217d46afbf',
      '66b05aca-04e2-44cb-b676-ec90ece1ff40','6b50043d-ccfc-4e5b-abb5-f8db8fc43391',
      '72efde97-e0ff-49de-a6d1-331f63a1cf09','cbd1bc90-5500-4e48-ab04-b8801f01f60a',
      'd1aab17a-807a-4914-895f-53931723ba9a','d781bcee-592e-4874-88d6-2ae6e249d79b'
    )
  )), 2
FROM review_consents

UNION ALL
SELECT 'unlocked_profiles', count(*),
  count(*) FILTER (WHERE agent_id IN (
    '12ceb1a7-9821-4e48-96fe-73f4f29e294d','2b910350-0cad-4d24-a658-3c67c392f63c',
    '3c6d1156-d2ab-49ae-8eb0-64c40f528f56','3d2fed7b-7fc1-4435-b906-4f0e9679aa94',
    '5c360b6d-5a87-4698-ab7b-c0cb8d514fc1','63fdb691-b220-484d-823b-2e217d46afbf',
    '66b05aca-04e2-44cb-b676-ec90ece1ff40','6b50043d-ccfc-4e5b-abb5-f8db8fc43391',
    '72efde97-e0ff-49de-a6d1-331f63a1cf09','cbd1bc90-5500-4e48-ab04-b8801f01f60a',
    'd1aab17a-807a-4914-895f-53931723ba9a','d781bcee-592e-4874-88d6-2ae6e249d79b'
  )), 6
FROM unlocked_profiles

UNION ALL
SELECT 'offers', count(*),
  count(*) FILTER (WHERE salesperson_id IN (
    '12ceb1a7-9821-4e48-96fe-73f4f29e294d','2b910350-0cad-4d24-a658-3c67c392f63c',
    '3c6d1156-d2ab-49ae-8eb0-64c40f528f56','3d2fed7b-7fc1-4435-b906-4f0e9679aa94',
    '5c360b6d-5a87-4698-ab7b-c0cb8d514fc1','63fdb691-b220-484d-823b-2e217d46afbf',
    '66b05aca-04e2-44cb-b676-ec90ece1ff40','6b50043d-ccfc-4e5b-abb5-f8db8fc43391',
    '72efde97-e0ff-49de-a6d1-331f63a1cf09','cbd1bc90-5500-4e48-ab04-b8801f01f60a',
    'd1aab17a-807a-4914-895f-53931723ba9a','d781bcee-592e-4874-88d6-2ae6e249d79b'
  )), 2
FROM offers

UNION ALL
SELECT 'favorites', count(*),
  count(*) FILTER (WHERE salesperson_id IN (
    '12ceb1a7-9821-4e48-96fe-73f4f29e294d','2b910350-0cad-4d24-a658-3c67c392f63c',
    '3c6d1156-d2ab-49ae-8eb0-64c40f528f56','3d2fed7b-7fc1-4435-b906-4f0e9679aa94',
    '5c360b6d-5a87-4698-ab7b-c0cb8d514fc1','63fdb691-b220-484d-823b-2e217d46afbf',
    '66b05aca-04e2-44cb-b676-ec90ece1ff40','6b50043d-ccfc-4e5b-abb5-f8db8fc43391',
    '72efde97-e0ff-49de-a6d1-331f63a1cf09','cbd1bc90-5500-4e48-ab04-b8801f01f60a',
    'd1aab17a-807a-4914-895f-53931723ba9a','d781bcee-592e-4874-88d6-2ae6e249d79b'
  )), 3
FROM favorites

UNION ALL
SELECT 'messages', count(*),
  count(*) FILTER (WHERE agent_id IN (
    '12ceb1a7-9821-4e48-96fe-73f4f29e294d','2b910350-0cad-4d24-a658-3c67c392f63c',
    '3c6d1156-d2ab-49ae-8eb0-64c40f528f56','3d2fed7b-7fc1-4435-b906-4f0e9679aa94',
    '5c360b6d-5a87-4698-ab7b-c0cb8d514fc1','63fdb691-b220-484d-823b-2e217d46afbf',
    '66b05aca-04e2-44cb-b676-ec90ece1ff40','6b50043d-ccfc-4e5b-abb5-f8db8fc43391',
    '72efde97-e0ff-49de-a6d1-331f63a1cf09','cbd1bc90-5500-4e48-ab04-b8801f01f60a',
    'd1aab17a-807a-4914-895f-53931723ba9a','d781bcee-592e-4874-88d6-2ae6e249d79b'
  )), 0
FROM messages

UNION ALL
SELECT 'pending_reviews', count(*),
  count(*) FILTER (WHERE id IN (
    '375b9adc-a16c-4768-afe6-68709f0ad8b3',
    '393183ff-73ff-4c61-8412-2d43b4536a63',
    '0811be6d-e864-4b53-8e1e-5d5eff9035fa'
  )), 3
FROM pending_reviews;
-- 期待値: target = backup_expected であること
-- total > target の場合はバックアップ以降の新規追加。調査が必要
-- target < backup_expected の場合はバックアップ以降の削除。調査が必要

-- (1-B-supplement) email_request_logs: 削除対象外・0件確認
--   このテーブルは salesperson_profiles とFK非依存。削除しない。
--   0件であることを確認し、増加していた場合は調査すること。
SELECT count(*) AS email_request_logs_count
FROM email_request_logs;
-- 期待値: 0

-- (1-C) unlocked_profiles の詳細（実決済確認用）
--   buyer_id・stripe_payment_id・unlocked_at を確認し、実決済がないことを判断する
--   全6件の buyer_id が管理者 344ef3cb であることを確認する
--   ★ unlocked_profiles に created_at は存在しない。タイムスタンプ列は unlocked_at
SELECT
  up.*
FROM unlocked_profiles up
WHERE up.agent_id IN (
  '12ceb1a7-9821-4e48-96fe-73f4f29e294d','2b910350-0cad-4d24-a658-3c67c392f63c',
  '3c6d1156-d2ab-49ae-8eb0-64c40f528f56','3d2fed7b-7fc1-4435-b906-4f0e9679aa94',
  '5c360b6d-5a87-4698-ab7b-c0cb8d514fc1','63fdb691-b220-484d-823b-2e217d46afbf',
  '66b05aca-04e2-44cb-b676-ec90ece1ff40','6b50043d-ccfc-4e5b-abb5-f8db8fc43391',
  '72efde97-e0ff-49de-a6d1-331f63a1cf09','cbd1bc90-5500-4e48-ab04-b8801f01f60a',
  'd1aab17a-807a-4914-895f-53931723ba9a','d781bcee-592e-4874-88d6-2ae6e249d79b'
)
ORDER BY up.unlocked_at;

-- (1-D) 削除対象に紐付かないデータの確認（維持対象が影響を受けないこと）
--   anonymous_reviews で対象外の salesperson_id を持つ行
SELECT count(*) AS non_target_reviews
FROM anonymous_reviews
WHERE salesperson_id NOT IN (
  '12ceb1a7-9821-4e48-96fe-73f4f29e294d','2b910350-0cad-4d24-a658-3c67c392f63c',
  '3c6d1156-d2ab-49ae-8eb0-64c40f528f56','3d2fed7b-7fc1-4435-b906-4f0e9679aa94',
  '5c360b6d-5a87-4698-ab7b-c0cb8d514fc1','63fdb691-b220-484d-823b-2e217d46afbf',
  '66b05aca-04e2-44cb-b676-ec90ece1ff40','6b50043d-ccfc-4e5b-abb5-f8db8fc43391',
  '72efde97-e0ff-49de-a6d1-331f63a1cf09','cbd1bc90-5500-4e48-ab04-b8801f01f60a',
  'd1aab17a-807a-4914-895f-53931723ba9a','d781bcee-592e-4874-88d6-2ae6e249d79b'
);

-- (1-E) Auth ユーザー一覧と削除対象の確認
--   管理者UUID: edef7d9e-b268-4c7f-9500-73210d5547c2, 344ef3cb-e4a2-4187-946c-129d75247d49
--   削除対象: 上記以外の8件
SELECT
  u.id,
  u.email,
  u.raw_app_meta_data->>'account_type' AS account_type,
  u.created_at,
  u.last_sign_in_at,
  CASE
    WHEN u.id IN (
      'edef7d9e-b268-4c7f-9500-73210d5547c2',
      '344ef3cb-e4a2-4187-946c-129d75247d49'
    ) THEN '★維持（管理者）'
    WHEN u.id IN (
      '875f5a7b-d226-47c2-8ecd-6f3b6cceed86',
      '59a5170f-2aff-4d97-a717-cf70455a996d',
      'cf503cd0-e07f-461f-b644-6732e8d91de1',
      '4bc86ba1-287a-4656-b144-3253e6a77fad',
      'd7de36cc-dbbf-4ebf-8b6d-0a5ecf1b5224',
      'a06a5067-5f11-412f-8303-5fc9d3200ce8',
      '7c93a41a-e1aa-4612-9493-f96f6ba82b54',
      'c6b3f5b4-139b-4a56-b8b8-d52e085ddd62'
    ) THEN '削除対象'
    ELSE '★不明（要確認）'
  END AS action
FROM auth.users u
ORDER BY
  CASE
    WHEN u.id IN ('edef7d9e-b268-4c7f-9500-73210d5547c2','344ef3cb-e4a2-4187-946c-129d75247d49') THEN 0
    ELSE 1
  END,
  u.created_at;

-- (1-F) profiles テーブルの FK CASCADE 確認
--   profiles.id が auth.users(id) を ON DELETE CASCADE で参照しているか確認する。
--   CASCADE であれば Auth ユーザー削除時に profiles 行も自動削除される。
--   CASCADE でない場合は Auth 削除を中止し、手順を再検討すること。
--   ★ バックアップでは profiles_id_fkey: ON DELETE CASCADE を確認済み
SELECT
  tc.constraint_name,
  kcu.column_name,
  ccu.table_schema AS foreign_schema,
  ccu.table_name AS foreign_table,
  ccu.column_name AS foreign_column,
  rc.delete_rule
FROM information_schema.table_constraints tc
JOIN information_schema.key_column_usage kcu
  ON tc.constraint_name = kcu.constraint_name
  AND tc.table_schema = kcu.table_schema
JOIN information_schema.constraint_column_usage ccu
  ON ccu.constraint_name = tc.constraint_name
  AND ccu.table_schema = tc.table_schema
JOIN information_schema.referential_constraints rc
  ON rc.constraint_name = tc.constraint_name
  AND rc.constraint_schema = tc.table_schema
WHERE tc.table_schema = 'public'
  AND tc.table_name = 'profiles'
  AND tc.constraint_type = 'FOREIGN KEY';
-- 期待値: profiles_id_fkey, delete_rule = CASCADE
-- ★ CASCADE でない場合: Auth 手動削除を中止し、手順を再検討すること。
--   代替 DELETE を即実行してはならない。

-- (1-G) salesperson_profiles.user_id → auth.users の FK 確認
--   バックアップで確認済み: salesperson_profiles_user_id_fkey は NO ACTION（デフォルト）
--   セクション2で salesperson_profiles を先に削除するため Auth 削除時に FK 違反は発生しない
SELECT
  tc.constraint_name,
  kcu.column_name,
  ccu.table_schema AS foreign_schema,
  ccu.table_name AS foreign_table,
  ccu.column_name AS foreign_column,
  rc.delete_rule
FROM information_schema.table_constraints tc
JOIN information_schema.key_column_usage kcu
  ON tc.constraint_name = kcu.constraint_name
  AND tc.table_schema = kcu.table_schema
JOIN information_schema.constraint_column_usage ccu
  ON ccu.constraint_name = tc.constraint_name
JOIN information_schema.referential_constraints rc
  ON rc.constraint_name = tc.constraint_name
WHERE tc.table_schema = 'public'
  AND tc.table_name = 'salesperson_profiles'
  AND tc.constraint_type = 'FOREIGN KEY'
  AND kcu.column_name = 'user_id';

-- (1-H) Auth 削除対象ユーザーの profiles 行の確認
--   ★ profiles に created_at は存在しない。タイムスタンプ列は updated_at
SELECT
  p.id,
  p.real_name,
  p.status,
  p.updated_at
FROM profiles p
WHERE p.id IN (
  '875f5a7b-d226-47c2-8ecd-6f3b6cceed86',
  '59a5170f-2aff-4d97-a717-cf70455a996d',
  'cf503cd0-e07f-461f-b644-6732e8d91de1',
  '4bc86ba1-287a-4656-b144-3253e6a77fad',
  'd7de36cc-dbbf-4ebf-8b6d-0a5ecf1b5224',
  'a06a5067-5f11-412f-8303-5fc9d3200ce8',
  '7c93a41a-e1aa-4612-9493-f96f6ba82b54',
  'c6b3f5b4-139b-4a56-b8b8-d52e085ddd62'
)
ORDER BY p.id;

-- (1-I) Storage 所有ファイルの確認
--   profile-images バケット内の全ファイル。バックアップ時点では1件のみ。
--   新規ファイルが存在する場合は削除を中止すること。
SELECT
  id,
  name,
  bucket_id,
  owner,
  created_at
FROM storage.objects
WHERE bucket_id = 'profile-images'
ORDER BY name;
-- 期待値: 1件のみ（875f5a7b-d226-47c2-8ecd-6f3b6cceed86/avatar.jpg）
-- 2件以上ある場合は削除を中止し、新規ファイルを調査すること

-- (1-J) unlocked_profiles の ID 完全一致確認
--   確定済みの6件ID と実際のレコードが完全一致することを確認する。
--   想定外の行（新規追加・別エントリ）が1件でもあれば削除を中止すること。
SELECT
  up.id,
  up.buyer_id,
  up.agent_id,
  up.unlocked_at,
  CASE
    WHEN up.id IN (
      '0f9fb4d2-97ee-495b-b0b0-0a46495fa720',
      '101b8338-a276-4072-8578-188bc623ec14',
      '20b9985e-a310-461a-b8d9-74f7e13a0b39',
      'b0f4219f-90aa-4784-a230-cbbf1ae7f21c',
      'b3e5e682-17fe-4a50-ad81-5a31f26b8100',
      'b51598ce-0a85-44df-ae7d-9f67507d50b0'
    ) THEN '削除対象（確認済み）'
    ELSE '★想定外（削除中止）'
  END AS action
FROM unlocked_profiles up
ORDER BY up.unlocked_at;
-- 期待値: 6行すべて「削除対象（確認済み）」
-- 想定外の行が1件でもあれば削除を中止し、調査すること

-- (1-K) pending_reviews の ID 完全一致確認
--   バックアップで確定済みの3件IDと実際のレコードを照合する
SELECT
  pr.id,
  pr.created_at,
  CASE
    WHEN pr.id IN (
      '375b9adc-a16c-4768-afe6-68709f0ad8b3',
      '393183ff-73ff-4c61-8412-2d43b4536a63',
      '0811be6d-e864-4b53-8e1e-5d5eff9035fa'
    ) THEN '削除対象（確認済み）'
    ELSE '★想定外（削除中止）'
  END AS action
FROM pending_reviews pr
ORDER BY pr.created_at;
-- 期待値: 3行すべて「削除対象（確認済み）」
-- 想定外の行が1件でもあれば削除を中止すること

-- (1-L) 管理者関連データの確認
--   管理者2件が salesperson_profiles の削除対象に含まれていないことを確認
--   （salesperson_profiles.user_id に管理者UUIDが存在しないこと）
SELECT
  sp.id AS salesperson_id,
  sp.user_id,
  sp.family_name,
  sp.given_name,
  '★管理者の営業プロフィールあり（要確認）' AS warning
FROM salesperson_profiles sp
WHERE sp.user_id IN (
  'edef7d9e-b268-4c7f-9500-73210d5547c2',
  '344ef3cb-e4a2-4187-946c-129d75247d49'
);
-- 期待値: 0行（管理者は営業プロフィールを持たない）
-- 1行以上ある場合は、管理者の営業プロフィールが削除対象に含まれる可能性がある。
-- 無条件に削除せず報告すること。

-- (1-M) 保持対象テーブルの件数スナップショット
--   セクション2実行後にこの値が変わっていないことを確認する
SELECT 'auth.users' AS tbl, count(*) AS current_count FROM auth.users
UNION ALL SELECT 'auth.identities', count(*) FROM auth.identities
UNION ALL SELECT 'profiles', count(*) FROM profiles
UNION ALL SELECT 'companies', count(*) FROM companies
UNION ALL SELECT 'municipalities_master', count(*) FROM municipalities_master
UNION ALL SELECT 'storage.buckets', count(*) FROM storage.buckets
UNION ALL SELECT 'storage.objects', count(*) FROM storage.objects;
-- 期待値（バックアップ時点）:
--   auth.users = 10, auth.identities = 10, profiles = 10
--   companies = 20, municipalities_master = 3
--   storage.buckets = 1, storage.objects = 1

-- (1-N) バックアップ差分確認SQL
--   バックアップ（2026-12-02）時点と現在のデータ内容を比較する。
--   個人情報の実データは出力しない。テーブル名・判定・件数のみ出力する。
--
--   判定基準:
--   - 「一致（ID完全一致）」: 全行のIDがバックアップと一致する（追加・削除・なし）
--   - 「一致（件数・紐付き）」: 件数一致かつ全行が削除対象 salesperson_id に紐付く
--   - 「不一致」: バックアップ以降に追加・削除・または想定外の紐付きあり
--
--   注意: このSQLは主キー（ID）の一致/不一致を検出する。
--         行内容の変更（is_approved の変更等）は検出できない。
--         内容変更の疑いがある場合は個別に確認すること。

-- (1-N-1) IDが確定済みのテーブル（バックアップ全行のIDを埋め込み比較）
WITH expected AS (
  SELECT 'salesperson_profiles' AS tbl,
    ARRAY[
      '12ceb1a7-9821-4e48-96fe-73f4f29e294d','2b910350-0cad-4d24-a658-3c67c392f63c',
      '3c6d1156-d2ab-49ae-8eb0-64c40f528f56','3d2fed7b-7fc1-4435-b906-4f0e9679aa94',
      '5c360b6d-5a87-4698-ab7b-c0cb8d514fc1','63fdb691-b220-484d-823b-2e217d46afbf',
      '66b05aca-04e2-44cb-b676-ec90ece1ff40','6b50043d-ccfc-4e5b-abb5-f8db8fc43391',
      '72efde97-e0ff-49de-a6d1-331f63a1cf09','cbd1bc90-5500-4e48-ab04-b8801f01f60a',
      'd1aab17a-807a-4914-895f-53931723ba9a','d781bcee-592e-4874-88d6-2ae6e249d79b'
    ]::uuid[] AS expected_ids

  UNION ALL SELECT 'unlocked_profiles', ARRAY[
    '0f9fb4d2-97ee-495b-b0b0-0a46495fa720','101b8338-a276-4072-8578-188bc623ec14',
    '20b9985e-a310-461a-b8d9-74f7e13a0b39','b0f4219f-90aa-4784-a230-cbbf1ae7f21c',
    'b3e5e682-17fe-4a50-ad81-5a31f26b8100','b51598ce-0a85-44df-ae7d-9f67507d50b0'
  ]::uuid[]

  UNION ALL SELECT 'pending_reviews', ARRAY[
    '375b9adc-a16c-4768-afe6-68709f0ad8b3',
    '393183ff-73ff-4c61-8412-2d43b4536a63',
    '0811be6d-e864-4b53-8e1e-5d5eff9035fa'
  ]::uuid[]

  UNION ALL SELECT 'offers', ARRAY[
    '4895570e-827e-4004-a937-d7c80b10da0b',
    '74335462-f5ad-439a-84c7-48087b913507'
  ]::uuid[]

  UNION ALL SELECT 'review_consents', ARRAY[
    '8e06c311-90a1-48b6-bca7-6aebbe8dddc5',
    '130dcf03-8e0e-4284-8c84-7d5bb533ce48'
  ]::uuid[]
),
actual AS (
  SELECT 'salesperson_profiles' AS tbl,
    array_agg(id ORDER BY id) AS actual_ids,
    count(*) AS actual_count
  FROM salesperson_profiles

  UNION ALL SELECT 'unlocked_profiles',
    array_agg(id ORDER BY id), count(*)
  FROM unlocked_profiles

  UNION ALL SELECT 'pending_reviews',
    array_agg(id ORDER BY id), count(*)
  FROM pending_reviews

  UNION ALL SELECT 'offers',
    array_agg(id ORDER BY id), count(*)
  FROM offers

  UNION ALL SELECT 'review_consents',
    array_agg(id ORDER BY id), count(*)
  FROM review_consents
)
SELECT
  e.tbl AS テーブル,
  CASE
    WHEN (SELECT array_agg(x ORDER BY x) FROM unnest(e.expected_ids) x)
         IS NOT DISTINCT FROM a.actual_ids
    THEN '一致（ID完全一致）'
    ELSE '★不一致（要調査）'
  END AS 判定,
  array_length(e.expected_ids, 1) AS バックアップ件数,
  a.actual_count AS 現在件数
FROM expected e
JOIN actual a ON e.tbl = a.tbl
ORDER BY e.tbl;

-- (1-N-2) 全IDが埋め込めないテーブル（件数 + FK紐付きで確認）
SELECT
  tbl AS テーブル,
  CASE
    WHEN count_match AND ref_match THEN '一致（件数・紐付き）'
    WHEN NOT count_match THEN '★不一致（件数）'
    ELSE '★不一致（想定外の紐付き）'
  END AS 判定,
  backup_count AS バックアップ件数,
  actual_count AS 現在件数
FROM (
  SELECT
    'anonymous_reviews' AS tbl,
    187 AS backup_count,
    (SELECT count(*) FROM anonymous_reviews)::int AS actual_count,
    (SELECT count(*) FROM anonymous_reviews)::int = 187 AS count_match,
    (SELECT count(*) FROM anonymous_reviews
     WHERE salesperson_id NOT IN (
       '12ceb1a7-9821-4e48-96fe-73f4f29e294d','2b910350-0cad-4d24-a658-3c67c392f63c',
       '3c6d1156-d2ab-49ae-8eb0-64c40f528f56','3d2fed7b-7fc1-4435-b906-4f0e9679aa94',
       '5c360b6d-5a87-4698-ab7b-c0cb8d514fc1','63fdb691-b220-484d-823b-2e217d46afbf',
       '66b05aca-04e2-44cb-b676-ec90ece1ff40','6b50043d-ccfc-4e5b-abb5-f8db8fc43391',
       '72efde97-e0ff-49de-a6d1-331f63a1cf09','cbd1bc90-5500-4e48-ab04-b8801f01f60a',
       'd1aab17a-807a-4914-895f-53931723ba9a','d781bcee-592e-4874-88d6-2ae6e249d79b'
     ))::int = 0 AS ref_match

  UNION ALL
  SELECT
    'contract_reviews', 24,
    (SELECT count(*) FROM contract_reviews)::int,
    (SELECT count(*) FROM contract_reviews)::int = 24,
    (SELECT count(*) FROM contract_reviews
     WHERE salesperson_id NOT IN (
       '12ceb1a7-9821-4e48-96fe-73f4f29e294d','2b910350-0cad-4d24-a658-3c67c392f63c',
       '3c6d1156-d2ab-49ae-8eb0-64c40f528f56','3d2fed7b-7fc1-4435-b906-4f0e9679aa94',
       '5c360b6d-5a87-4698-ab7b-c0cb8d514fc1','63fdb691-b220-484d-823b-2e217d46afbf',
       '66b05aca-04e2-44cb-b676-ec90ece1ff40','6b50043d-ccfc-4e5b-abb5-f8db8fc43391',
       '72efde97-e0ff-49de-a6d1-331f63a1cf09','cbd1bc90-5500-4e48-ab04-b8801f01f60a',
       'd1aab17a-807a-4914-895f-53931723ba9a','d781bcee-592e-4874-88d6-2ae6e249d79b'
     ))::int = 0

  UNION ALL
  SELECT
    'favorites', 3,
    (SELECT count(*) FROM favorites)::int,
    (SELECT count(*) FROM favorites)::int = 3,
    (SELECT count(*) FROM favorites
     WHERE salesperson_id NOT IN (
       '12ceb1a7-9821-4e48-96fe-73f4f29e294d','2b910350-0cad-4d24-a658-3c67c392f63c',
       '3c6d1156-d2ab-49ae-8eb0-64c40f528f56','3d2fed7b-7fc1-4435-b906-4f0e9679aa94',
       '5c360b6d-5a87-4698-ab7b-c0cb8d514fc1','63fdb691-b220-484d-823b-2e217d46afbf',
       '66b05aca-04e2-44cb-b676-ec90ece1ff40','6b50043d-ccfc-4e5b-abb5-f8db8fc43391',
       '72efde97-e0ff-49de-a6d1-331f63a1cf09','cbd1bc90-5500-4e48-ab04-b8801f01f60a',
       'd1aab17a-807a-4914-895f-53931723ba9a','d781bcee-592e-4874-88d6-2ae6e249d79b'
     ))::int = 0

  UNION ALL
  SELECT
    'messages', 0,
    (SELECT count(*) FROM messages)::int,
    (SELECT count(*) FROM messages)::int = 0,
    true
) t
ORDER BY tbl;
-- 期待値: 全行「一致」
-- 不一致の場合は調査し、削除を中止すること


-- ============================================================
-- 2. 削除実行SQL
--    DO ブロック内でテーブルロック→件数照合→削除→削除後検証を原子的に実行する。
--    件数が想定と異なる場合は RAISE EXCEPTION でトランザクション全体がロールバックされる。
--
--    実行前の必須条件:
--      (a) 削除直前確認SQL（セクション1）の結果を保存済みであること
--      (b) unlocked_profiles に実決済がないことを確認済みであること
--      (c) c_payment_check_completed を true に変更すること
--      (d) Auth・Storage の削除はこのSQLの後にセクション4で行うこと
--      (e) セクション0の新規書き込み防止が完了していること
-- ============================================================

DO $$
DECLARE
  -- ═══════════════════════════════════════════════════════
  -- 実決済確認ゲート
  -- unlocked_profiles の内容を確認し、実決済がないことを
  -- 確認した後に true に変更する。
  -- false のままでは削除は実行されない。
  -- ═══════════════════════════════════════════════════════
  c_payment_check_completed CONSTANT boolean := false;

  c_target_ids CONSTANT uuid[] := ARRAY[
    '12ceb1a7-9821-4e48-96fe-73f4f29e294d'::uuid,
    '2b910350-0cad-4d24-a658-3c67c392f63c'::uuid,
    '3c6d1156-d2ab-49ae-8eb0-64c40f528f56'::uuid,
    '3d2fed7b-7fc1-4435-b906-4f0e9679aa94'::uuid,
    '5c360b6d-5a87-4698-ab7b-c0cb8d514fc1'::uuid,
    '63fdb691-b220-484d-823b-2e217d46afbf'::uuid,
    '66b05aca-04e2-44cb-b676-ec90ece1ff40'::uuid,
    '6b50043d-ccfc-4e5b-abb5-f8db8fc43391'::uuid,
    '72efde97-e0ff-49de-a6d1-331f63a1cf09'::uuid,
    'cbd1bc90-5500-4e48-ab04-b8801f01f60a'::uuid,
    'd1aab17a-807a-4914-895f-53931723ba9a'::uuid,
    'd781bcee-592e-4874-88d6-2ae6e249d79b'::uuid
  ];

  -- 管理者UUID（絶対に削除しない）
  c_admin_ids CONSTANT uuid[] := ARRAY[
    '344ef3cb-e4a2-4187-946c-129d75247d49'::uuid,
    'edef7d9e-b268-4c7f-9500-73210d5547c2'::uuid
  ];

  -- 想定件数（削除直前確認SQLの結果と一致させる）
  c_expected_sp        CONSTANT integer := 12;
  c_expected_ar        CONSTANT integer := 187;
  c_expected_cr        CONSTANT integer := 24;
  c_expected_rc        CONSTANT integer := 2;
  c_expected_up        CONSTANT integer := 6;
  c_expected_offers    CONSTANT integer := 2;
  c_expected_favorites CONSTANT integer := 3;
  c_expected_msg       CONSTANT integer := 0;
  c_expected_pr        CONSTANT integer := 3;

  -- unlocked_profiles の確定済みID（6件）
  c_target_up_ids CONSTANT uuid[] := ARRAY[
    '0f9fb4d2-97ee-495b-b0b0-0a46495fa720'::uuid,
    '101b8338-a276-4072-8578-188bc623ec14'::uuid,
    '20b9985e-a310-461a-b8d9-74f7e13a0b39'::uuid,
    'b0f4219f-90aa-4784-a230-cbbf1ae7f21c'::uuid,
    'b3e5e682-17fe-4a50-ad81-5a31f26b8100'::uuid,
    'b51598ce-0a85-44df-ae7d-9f67507d50b0'::uuid
  ];

  -- pending_reviews の確定済みID（3件・バックアップより）
  c_target_pr_ids CONSTANT uuid[] := ARRAY[
    '375b9adc-a16c-4768-afe6-68709f0ad8b3'::uuid,
    '393183ff-73ff-4c61-8412-2d43b4536a63'::uuid,
    '0811be6d-e864-4b53-8e1e-5d5eff9035fa'::uuid
  ];

  v_count          integer;
  v_deleted        integer;
  v_actual_up_ids  uuid[];
  v_actual_pr_ids  uuid[];

  -- 削除後の実測値
  v_post_sp        integer;
  v_post_ar        integer;
  v_post_cr        integer;
  v_post_rc        integer;
  v_post_up        integer;
  v_post_offers    integer;
  v_post_favorites integer;
  v_post_msg       integer;
  v_post_pr        integer;

  -- 保持対象の件数（削除前後で変化しないこと）
  v_pre_auth_users     integer;
  v_pre_profiles       integer;
  v_pre_companies      integer;
  v_pre_municipalities integer;
  v_post_auth_users    integer;
  v_post_profiles      integer;
  v_post_companies     integer;
  v_post_municipalities integer;
BEGIN
  -- ── ゲートチェック ──
  IF NOT c_payment_check_completed THEN
    RAISE EXCEPTION
      'BLOCKED: unlocked_profiles の実決済確認が完了していません。';
  END IF;

  -- ── 管理者保護チェック ──
  IF c_admin_ids && c_target_ids THEN
    RAISE EXCEPTION 'BLOCKED: 管理者UUIDが削除対象に含まれています';
  END IF;

  -- ═══════════════════════════════════════════════════════
  -- テーブルロック取得（SHARE ROW EXCLUSIVE MODE NOWAIT）
  -- 同時書き込みを防止する。ロック取得失敗時は即座に中止。
  -- アルファベット順でデッドロックを回避する。
  -- ═══════════════════════════════════════════════════════
  LOCK TABLE public.anonymous_reviews    IN SHARE ROW EXCLUSIVE MODE NOWAIT;
  LOCK TABLE public.contract_reviews     IN SHARE ROW EXCLUSIVE MODE NOWAIT;
  LOCK TABLE public.favorites            IN SHARE ROW EXCLUSIVE MODE NOWAIT;
  LOCK TABLE public.messages             IN SHARE ROW EXCLUSIVE MODE NOWAIT;
  LOCK TABLE public.offers               IN SHARE ROW EXCLUSIVE MODE NOWAIT;
  LOCK TABLE public.pending_reviews      IN SHARE ROW EXCLUSIVE MODE NOWAIT;
  LOCK TABLE public.review_consents      IN SHARE ROW EXCLUSIVE MODE NOWAIT;
  LOCK TABLE public.salesperson_profiles IN SHARE ROW EXCLUSIVE MODE NOWAIT;
  LOCK TABLE public.unlocked_profiles    IN SHARE ROW EXCLUSIVE MODE NOWAIT;

  -- ── 保持対象の件数を記録 ──
  SELECT count(*) INTO v_pre_auth_users FROM auth.users;
  SELECT count(*) INTO v_pre_profiles FROM public.profiles;
  SELECT count(*) INTO v_pre_companies FROM public.companies;
  SELECT count(*) INTO v_pre_municipalities FROM public.municipalities_master;

  -- ── 管理者の営業プロフィール不在確認 ──
  SELECT count(*) INTO v_count
  FROM public.salesperson_profiles
  WHERE user_id = ANY(c_admin_ids);
  IF v_count != 0 THEN
    RAISE EXCEPTION '管理者の salesperson_profiles が % 件存在します。報告してください。', v_count;
  END IF;

  -- ── 対象プロフィールの存在確認 ──
  SELECT count(*) INTO v_count
  FROM public.salesperson_profiles
  WHERE id = ANY(c_target_ids);

  IF v_count != c_expected_sp THEN
    RAISE EXCEPTION 'salesperson_profiles: expected %, got %', c_expected_sp, v_count;
  END IF;

  -- ── 関連データの件数照合 ──
  SELECT count(*) INTO v_count
  FROM public.anonymous_reviews
  WHERE salesperson_id = ANY(c_target_ids);
  IF v_count != c_expected_ar THEN
    RAISE EXCEPTION 'anonymous_reviews: expected %, got %', c_expected_ar, v_count;
  END IF;

  SELECT count(*) INTO v_count
  FROM public.contract_reviews
  WHERE salesperson_id = ANY(c_target_ids);
  IF v_count != c_expected_cr THEN
    RAISE EXCEPTION 'contract_reviews: expected %, got %', c_expected_cr, v_count;
  END IF;

  SELECT count(*) INTO v_count
  FROM public.review_consents
  WHERE review_id IN (
    SELECT id FROM public.anonymous_reviews WHERE salesperson_id = ANY(c_target_ids)
  );
  IF v_count != c_expected_rc THEN
    RAISE EXCEPTION 'review_consents: expected %, got %', c_expected_rc, v_count;
  END IF;

  SELECT count(*) INTO v_count
  FROM public.unlocked_profiles
  WHERE agent_id = ANY(c_target_ids);
  IF v_count != c_expected_up THEN
    RAISE EXCEPTION 'unlocked_profiles: expected %, got %', c_expected_up, v_count;
  END IF;

  -- unlocked_profiles UUID 完全一致確認
  SELECT array_agg(id ORDER BY id) INTO v_actual_up_ids
  FROM public.unlocked_profiles
  WHERE agent_id = ANY(c_target_ids);
  IF v_actual_up_ids IS DISTINCT FROM (
    SELECT array_agg(x ORDER BY x) FROM unnest(c_target_up_ids) x
  ) THEN
    RAISE EXCEPTION 'unlocked_profiles UUID mismatch: 確定済みIDと一致しません。1-Jの結果を確認してください。';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.offers
  WHERE salesperson_id = ANY(c_target_ids);
  IF v_count != c_expected_offers THEN
    RAISE EXCEPTION 'offers: expected %, got %', c_expected_offers, v_count;
  END IF;

  SELECT count(*) INTO v_count
  FROM public.favorites
  WHERE salesperson_id = ANY(c_target_ids);
  IF v_count != c_expected_favorites THEN
    RAISE EXCEPTION 'favorites: expected %, got %', c_expected_favorites, v_count;
  END IF;

  SELECT count(*) INTO v_count
  FROM public.messages
  WHERE agent_id = ANY(c_target_ids);
  IF v_count != c_expected_msg THEN
    RAISE EXCEPTION 'messages: expected %, got %', c_expected_msg, v_count;
  END IF;

  -- pending_reviews: ID完全一致確認（件数のみの全件DELETEは禁止）
  SELECT count(*) INTO v_count
  FROM public.pending_reviews
  WHERE id = ANY(c_target_pr_ids);
  IF v_count != c_expected_pr THEN
    RAISE EXCEPTION 'pending_reviews: expected % target rows, got %', c_expected_pr, v_count;
  END IF;

  -- pending_reviews に想定外の行がないか確認
  SELECT array_agg(id ORDER BY id) INTO v_actual_pr_ids
  FROM public.pending_reviews;
  IF v_actual_pr_ids IS DISTINCT FROM (
    SELECT array_agg(x ORDER BY x) FROM unnest(c_target_pr_ids) x
  ) THEN
    RAISE EXCEPTION 'pending_reviews UUID mismatch: 想定外の行が存在します。1-Kの結果を確認してください。';
  END IF;

  -- ── 対象外データの安全確認 ──
  SELECT count(*) INTO v_count
  FROM public.salesperson_profiles
  WHERE id != ALL(c_target_ids);
  IF v_count != 0 THEN
    RAISE EXCEPTION 'salesperson_profiles: % non-target rows exist. Verify these are not affected.', v_count;
  END IF;

  -- ═══════════════════════════════════════════════════════
  -- 削除実行（安全な順序）
  -- ═══════════════════════════════════════════════════════

  -- (1) review_consents: anonymous_reviews の CASCADE (SET NULL) の前に明示削除
  DELETE FROM public.review_consents
  WHERE review_id IN (
    SELECT id FROM public.anonymous_reviews WHERE salesperson_id = ANY(c_target_ids)
  );
  GET DIAGNOSTICS v_deleted = ROW_COUNT;
  IF v_deleted != c_expected_rc THEN
    RAISE EXCEPTION 'review_consents DELETE: expected %, got %', c_expected_rc, v_deleted;
  END IF;

  -- (2) offers: salesperson_profiles.id への FK が NO ACTION のため先に削除
  DELETE FROM public.offers
  WHERE salesperson_id = ANY(c_target_ids);
  GET DIAGNOSTICS v_deleted = ROW_COUNT;
  IF v_deleted != c_expected_offers THEN
    RAISE EXCEPTION 'offers DELETE: expected %, got %', c_expected_offers, v_deleted;
  END IF;

  -- (3) contract_reviews: FK制約なし（スキーマバックアップで確認済み）だが明示的に削除
  DELETE FROM public.contract_reviews
  WHERE salesperson_id = ANY(c_target_ids);
  GET DIAGNOSTICS v_deleted = ROW_COUNT;
  IF v_deleted != c_expected_cr THEN
    RAISE EXCEPTION 'contract_reviews DELETE: expected %, got %', c_expected_cr, v_deleted;
  END IF;

  -- (4) salesperson_profiles: CASCADE で以下が自動削除される
  --     - anonymous_reviews (187件) — salesperson_id FK ON DELETE CASCADE
  --     - unlocked_profiles (6件)  — agent_id FK ON DELETE CASCADE
  --     - messages (0件)           — agent_id FK ON DELETE CASCADE
  --     - favorites (3件)          — salesperson_id FK ON DELETE CASCADE
  DELETE FROM public.salesperson_profiles
  WHERE id = ANY(c_target_ids);
  GET DIAGNOSTICS v_deleted = ROW_COUNT;
  IF v_deleted != c_expected_sp THEN
    RAISE EXCEPTION 'salesperson_profiles DELETE: expected %, got %', c_expected_sp, v_deleted;
  END IF;

  -- (5) pending_reviews: ID指定で削除（FK非依存・全件DELETEは使用しない）
  DELETE FROM public.pending_reviews
  WHERE id = ANY(c_target_pr_ids);
  GET DIAGNOSTICS v_deleted = ROW_COUNT;
  IF v_deleted != c_expected_pr THEN
    RAISE EXCEPTION 'pending_reviews DELETE: expected %, got %', c_expected_pr, v_deleted;
  END IF;

  -- ═══════════════════════════════════════════════════════
  -- 削除後検証（全9テーブルが0件であること）
  -- ═══════════════════════════════════════════════════════
  SELECT count(*) INTO v_post_sp FROM public.salesperson_profiles;
  SELECT count(*) INTO v_post_ar FROM public.anonymous_reviews;
  SELECT count(*) INTO v_post_cr FROM public.contract_reviews;
  SELECT count(*) INTO v_post_rc FROM public.review_consents;
  SELECT count(*) INTO v_post_up FROM public.unlocked_profiles;
  SELECT count(*) INTO v_post_offers FROM public.offers;
  SELECT count(*) INTO v_post_favorites FROM public.favorites;
  SELECT count(*) INTO v_post_msg FROM public.messages;
  SELECT count(*) INTO v_post_pr FROM public.pending_reviews;

  IF v_post_sp != 0 OR v_post_ar != 0 OR v_post_cr != 0
     OR v_post_rc != 0 OR v_post_up != 0 OR v_post_offers != 0
     OR v_post_favorites != 0 OR v_post_msg != 0 OR v_post_pr != 0 THEN
    RAISE EXCEPTION '削除後に残存データあり: sp=%, ar=%, cr=%, rc=%, up=%, offers=%, fav=%, msg=%, pr=%',
      v_post_sp, v_post_ar, v_post_cr, v_post_rc, v_post_up,
      v_post_offers, v_post_favorites, v_post_msg, v_post_pr;
  END IF;

  -- ═══════════════════════════════════════════════════════
  -- 保持対象の不変確認
  -- ═══════════════════════════════════════════════════════
  SELECT count(*) INTO v_post_auth_users FROM auth.users;
  SELECT count(*) INTO v_post_profiles FROM public.profiles;
  SELECT count(*) INTO v_post_companies FROM public.companies;
  SELECT count(*) INTO v_post_municipalities FROM public.municipalities_master;

  IF v_post_auth_users != v_pre_auth_users THEN
    RAISE EXCEPTION 'auth.users count changed: before=%, after=%', v_pre_auth_users, v_post_auth_users;
  END IF;
  IF v_post_profiles != v_pre_profiles THEN
    RAISE EXCEPTION 'profiles count changed: before=%, after=%', v_pre_profiles, v_post_profiles;
  END IF;
  IF v_post_companies != v_pre_companies THEN
    RAISE EXCEPTION 'companies count changed: before=%, after=%', v_pre_companies, v_post_companies;
  END IF;
  IF v_post_municipalities != v_pre_municipalities THEN
    RAISE EXCEPTION 'municipalities_master count changed: before=%, after=%', v_pre_municipalities, v_post_municipalities;
  END IF;

  RAISE NOTICE '仮データ削除完了';
  RAISE NOTICE '  削除: sp=%, ar(CASCADE)=%, cr=%, rc=%, up(CASCADE)=%, offers=%, fav(CASCADE)=%, msg(CASCADE)=%, pr=%',
    c_expected_sp, c_expected_ar, c_expected_cr, c_expected_rc, c_expected_up,
    c_expected_offers, c_expected_favorites, c_expected_msg, c_expected_pr;
  RAISE NOTICE '  削除後残存: sp=%, ar=%, cr=%, rc=%, up=%, offers=%, fav=%, msg=%, pr=%',
    v_post_sp, v_post_ar, v_post_cr, v_post_rc, v_post_up,
    v_post_offers, v_post_favorites, v_post_msg, v_post_pr;
  RAISE NOTICE '  保持確認: auth.users=%, profiles=%, companies=%, municipalities=%',
    v_post_auth_users, v_post_profiles, v_post_companies, v_post_municipalities;
END;
$$;


-- ============================================================
-- 3. SQL削除後の確認SQL（読み取り専用）
--    セクション2の実行直後に確認する。Auth削除はまだ行わない。
-- ============================================================

-- (3-A) 削除対象9テーブルが全て0件であること
SELECT 'salesperson_profiles' AS tbl, count(*) AS remaining, 0 AS expected
FROM salesperson_profiles
UNION ALL SELECT 'anonymous_reviews', count(*), 0 FROM anonymous_reviews
UNION ALL SELECT 'contract_reviews', count(*), 0 FROM contract_reviews
UNION ALL SELECT 'review_consents', count(*), 0 FROM review_consents
UNION ALL SELECT 'unlocked_profiles', count(*), 0 FROM unlocked_profiles
UNION ALL SELECT 'offers', count(*), 0 FROM offers
UNION ALL SELECT 'favorites', count(*), 0 FROM favorites
UNION ALL SELECT 'messages', count(*), 0 FROM messages
UNION ALL SELECT 'pending_reviews', count(*), 0 FROM pending_reviews;
-- 期待値: 全テーブル remaining = 0

-- (3-B) Auth・profiles はこの時点ではまだ存在する（セクション4で削除）
SELECT 'auth.users' AS tbl, count(*) AS current_count, '→セクション4で8件削除予定' AS note
FROM auth.users
UNION ALL
SELECT 'profiles', count(*), '→Auth CASCADE で削除予定'
FROM profiles;

-- (3-C) 保持対象テーブルが影響を受けていないこと
SELECT 'companies' AS tbl, count(*) AS current_count, 20 AS expected FROM companies
UNION ALL SELECT 'municipalities_master', count(*), 3 FROM municipalities_master
UNION ALL SELECT 'email_request_logs', count(*), 0 FROM email_request_logs;


-- ============================================================
-- 4. Storage・Auth ユーザーの手動削除
--    セクション2・3を完了した後に実行する。
--
--    ★ 実行順序厳守: (4-B) Storage削除 → (4-C) Auth削除
--    Storage を先に削除しないと画像実体がストレージ上に孤立したまま残る。
--    逆順（Auth先）にした場合: storage.objects.owner が NULL になるが物理ファイルは残存する。
--
--    ★ storage.objects への直接 SQL DELETE は不可
--    storage.objects から行を削除しても、Storage 上の物理ファイルは削除されない。
--    必ず Storage API（Dashboard または Supabase Storage API エンドポイント）から削除すること。
-- ============================================================
--
-- ── 手順 ──
--
-- (4-A) セクション1-F の結果を確認する
--   profiles.id → auth.users(id) の delete_rule が CASCADE であることを確認する。
--   ★ CASCADE でない場合: Auth 手動削除を中止し、手順を再検討すること。
--     代替 DELETE を即実行してはならない。
--
-- (4-B) ★先に実行★ Storage ファイルを Storage API（Dashboard）から削除する
--   Dashboard > Storage > profile-images バケットから削除する。
--
--   削除対象（1件のみ）:
--     875f5a7b-d226-47c2-8ecd-6f3b6cceed86/avatar.jpg
--
--   手順:
--     1. Dashboard > Storage > profile-images を開く
--     2. フォルダ 875f5a7b-d226-47c2-8ecd-6f3b6cceed86 を開く
--     3. avatar.jpg を選択して Delete
--     4. フォルダ自体も削除する（空フォルダが残る場合）
--
--   注意:
--     - セクション1-I で確認した結果が1件（avatar.jpg）のみであることを再確認する
--     - 画像以外の新規ファイルが存在する場合は削除せず中止する
--     - 管理者のフォルダ（edef7d9e... / 344ef3cb...）は存在しないはずだが、
--       存在しても削除しないこと
--
--   Storage ファイル削除後、セクション5-D で残存ファイルが0件であることを確認してから次へ進む。
--
-- (4-C) ★後に実行★ Dashboard から Auth ユーザーを1件ずつ削除する
--   Dashboard > Authentication > Users
--
--   削除対象（8件）:
--     875f5a7b-d226-47c2-8ecd-6f3b6cceed86
--     59a5170f-2aff-4d97-a717-cf70455a996d
--     cf503cd0-e07f-461f-b644-6732e8d91de1
--     4bc86ba1-287a-4656-b144-3253e6a77fad
--     d7de36cc-dbbf-4ebf-8b6d-0a5ecf1b5224
--     a06a5067-5f11-412f-8303-5fc9d3200ce8
--     7c93a41a-e1aa-4612-9493-f96f6ba82b54
--     c6b3f5b4-139b-4a56-b8b8-d52e085ddd62
--
--   維持する管理者（2件）:
--     344ef3cb-e4a2-4187-946c-129d75247d49
--     edef7d9e-b268-4c7f-9500-73210d5547c2
--
--   注意: 1件削除するたびに UUID を照合し、管理者を絶対に削除しないこと
--
--   Auth 削除による CASCADE 影響（FK確認済み）:
--     profiles  — ON DELETE CASCADE で自動削除される（8件）
--     anonymous_reviews.user_id — ON DELETE SET NULL だが、行は既に削除済み
--     favorites.user_id — ON DELETE CASCADE だが、行は既に削除済み
--     offers.buyer_id — NO ACTION だが、行は既に削除済み
--     salesperson_profiles.user_id — NO ACTION だが、行は既に削除済み


-- ============================================================
-- 5. 最終確認SQL（Auth・Storage 削除後に実行）
-- ============================================================

-- (5-A) Auth ユーザー: 管理者2件のみ残っていること（UUID完全一致確認）
SELECT
  u.id,
  u.email,
  u.created_at,
  CASE
    WHEN u.id = '344ef3cb-e4a2-4187-946c-129d75247d49'::uuid THEN '★管理者1（正常）'
    WHEN u.id = 'edef7d9e-b268-4c7f-9500-73210d5547c2'::uuid THEN '★管理者2（正常）'
    ELSE '★想定外（要調査）'
  END AS status
FROM auth.users u
ORDER BY u.created_at;
-- 期待値: 2行のみ（管理者1と管理者2）
-- 想定外の行があれば要調査

-- (5-B) profiles: 管理者2件のみ残っていること（UUID完全一致確認）
SELECT
  p.id,
  p.status,
  CASE
    WHEN p.id = '344ef3cb-e4a2-4187-946c-129d75247d49'::uuid THEN '★管理者1（正常）'
    WHEN p.id = 'edef7d9e-b268-4c7f-9500-73210d5547c2'::uuid THEN '★管理者2（正常）'
    ELSE '★想定外（要調査）'
  END AS status
FROM profiles p
ORDER BY p.id;
-- 期待値: 2行のみ

-- (5-C) 全テーブル最終件数サマリ
SELECT 'auth.users' AS tbl, count(*) AS remaining, 2 AS expected FROM auth.users
UNION ALL SELECT 'auth.identities', count(*), 2 FROM auth.identities
UNION ALL SELECT 'profiles', count(*), 2 FROM profiles
UNION ALL SELECT 'salesperson_profiles', count(*), 0 FROM salesperson_profiles
UNION ALL SELECT 'anonymous_reviews', count(*), 0 FROM anonymous_reviews
UNION ALL SELECT 'contract_reviews', count(*), 0 FROM contract_reviews
UNION ALL SELECT 'review_consents', count(*), 0 FROM review_consents
UNION ALL SELECT 'unlocked_profiles', count(*), 0 FROM unlocked_profiles
UNION ALL SELECT 'offers', count(*), 0 FROM offers
UNION ALL SELECT 'favorites', count(*), 0 FROM favorites
UNION ALL SELECT 'messages', count(*), 0 FROM messages
UNION ALL SELECT 'pending_reviews', count(*), 0 FROM pending_reviews
UNION ALL SELECT 'companies', count(*), 20 FROM companies
UNION ALL SELECT 'municipalities_master', count(*), 3 FROM municipalities_master
UNION ALL SELECT 'email_request_logs', count(*), 0 FROM email_request_logs
UNION ALL SELECT 'storage.buckets', count(*), 1 FROM storage.buckets
UNION ALL SELECT 'storage.objects', count(*), 0 FROM storage.objects;
-- 期待値: remaining = expected であること

-- (5-D) Storage 残存確認
--   profile-images バケット内にファイルが残っていないこと
SELECT count(*) AS remaining_files
FROM storage.objects
WHERE bucket_id = 'profile-images';
-- 期待値: 0

-- (5-E) 管理者ログイン確認
--   管理者2アカウントで実際にログインできることを確認する（SQL外・手動）

-- (5-F) セクション0の復旧
--   Vercel Deployment Protection を解除する、または
--   Production デプロイメントを復旧する

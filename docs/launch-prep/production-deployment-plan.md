# 本番反映計画

**作成日**: 2026-12-15
**最終改訂**: 2026-12-21（コミット準備完了）
**目標**: 12/24 有料化（最低目標: 安全な一般公開）

---

## 1. 本番反映の前提条件

- [x] dev統合検証SQL（dev-integration-verification.sql）の全項目PASS（2026-12-17）
- [x] テストデータクリーンアップ完了（2026-12-17）
- [x] P1-10-3-3 STEP6 最終報告完了（2026-12-17）
- [ ] 本番反映に必要な管理対象ファイルのコミット（§2。AGENTS.md は対象外）
- [x] 最終ビルド（§3 Phase 0）（2026-12-18 PASS・32ページ）
- [x] 法的ページ：確定済み事業者情報反映・規約バージョン同期（2026-12-18 完了：事業者名 小田雄太・制定日/適用開始日 2026年12月24日・terms_1.0 / privacy_1.0）
- [x] 法的ページ最終確定：所在地記載（2026-12-18 完了：〒170-0013 東京都豊島区東池袋2丁目62番8号 BIGオフィスプラザ池袋1206）

### ユーザー確認済み事項（2026-12-18）

| 区分 | 内容 |
|---|---|
| Vercel | Node.js 24.x・Production ブランチ main・現行本番 dff3e2d |
| Vercel 環境変数 | NEXT_PUBLIC_SUPABASE_URL / NEXT_PUBLIC_SUPABASE_ANON_KEY / SUPABASE_SERVICE_ROLE_KEY / OPENAI_API_KEY を Production 限定に変更（値は不変）。その他の変数のスコープは未確認 |
| Vercel Preview | Branch Tracking OFF・旧 Preview（0ce6254）削除・Production デプロイ3件維持・再デプロイ未実施 |
| Supabase | Pro 移行済み・物理バックアップ7件（最新 2026-12-18 00:47 JST）・Storage objects は対象外・**PITR 未確認**・復元操作未実施 |
| 本番 Edge Function | create-checkout-session のデプロイ済みコードで `UNLOCK_PAUSED = true`・Checkout Session 作成前に 503。HTTP 応答は本番スモークテストで確認 |

### 確認済み追加事項（2026-12-18）

- Vercel Pro 移行: **完了**（商用利用可能）
- Vercelプロジェクト名称変更: **公開後移管**
- Stripe 本番環境有効化: **中断中**（顧客サポート電話番号の登録画面で中断。事業専用電話番号取得後に再開）
- 最終ビルド: **PASS（2026-12-18 32ページ）**。`npm run build` = `next build`（同等）

### 未確認事項

- Stripe test/live 環境・price ID（`price_1TJaCs2NjGKceYcpO5dp3nS2` が test/live かは Stripe Dashboard で確認要）
- PITR の有無

## 2. コミット対象ファイル

P1-9/10/12 のコード・migration は af38a64、依存関係更新は fea58b9 でコミット済み。残る未コミット差分は以下（AGENTS.md は対象外）。

| 区分 | ファイル |
|---|---|
| 変更 | `TODO.md` |
| 変更 | `docs/launch-prep/production-deployment-plan.md`（本ファイル） |
| 変更 | `docs/launch-prep/dev-integration-verification.sql` |
| 変更 | `docs/salesperson-verification-and-publishing.md` |
| 変更 | `docs/security-model.md` |
| 変更 | `src/app/api/review/submit-authenticated/route.ts`（規約バージョン terms_1.0 / privacy_1.0 に更新） |
| 変更 | `src/app/api/review/submit-email-verified/route.ts`（ビルド時の遅延クライアント化） |
| 変更 | `src/app/api/salesperson/signup/route.ts`（規約同意必須・user_metadata 記録） |
| 変更 | `src/app/auth/login/page.tsx`（施主の規約同意） |
| 変更 | `src/app/salesperson/register/page.tsx`（営業の規約同意） |
| 変更 | `src/app/commercial-transactions/page.tsx`（事業者情報・所在地反映） |
| 変更 | `src/app/privacy/page.tsx`（事業者情報反映） |
| 変更 | `src/app/terms/page.tsx`（制定日・適用開始日・事業者情報反映） |
| 変更 | `src/app/page.tsx`（TOP説明文2件修正: 「得意分野で探す」「経験者の評価で」） |
| 変更 | `src/app/search/page.tsx`（AI_CHAT_PAUSED停止中はAIボタンと?ai=1自動オープンを非表示） |
| 変更 | `supabase/migrations/20261216000000_p1_12_review_brand_snapshot.sql`（BUG-01修正: c_terms/c_privacy を terms_1.0/privacy_1.0 に変更） |
| 新規 | `supabase/migrations/20261208200050_fix_prod_company_name_variants.sql`（#6b: 本番名称差異12社の補完） |
| 新規 | `supabase/migrations/20261218000000_fix_review_consent_version_constants.sql`（#16: BUG-01修正・dev適用用） |
| 新規 | `docs/launch-prep/dev-integration-verification-summary.sql` |
| 新規 | `docs/launch-prep/e2e-review-verify.sql` |
| 新規 | `docs/launch-prep/step5-4-cleanup.sql` |
| 新規 | `docs/launch-prep/pre-launch-additional-checks.sql` |

### migration ファイル（本番 SQL Editor で適用・タイムスタンプ順）

| # | ファイル | 内容 | 依存 | 破壊的操作 |
|---|---|---|---|---|
| 1 | `20261208100000_p1_10_companies_extend.sql` | companies 列追加・カラム権限 | なし | companies の anon/authenticated 権限を列単位に再付与 |
| 2 | `20261208100100_p1_10_brands_table.sql` | brands テーブル作成 | なし | なし |
| 3 | `20261208100200_p1_10_company_brands_table.sql` | company_brands テーブル作成 | #1, #2 | なし |
| 4 | `20261208100300_p1_10_company_licenses_table.sql` | company_licenses テーブル作成 | #1 | なし |
| 5 | `20261208100400_p1_10_salesperson_brand.sql` | salesperson_profiles brand列追加 | #2 | なし |
| 6 | `20261208200000_p1_10_insert_companies.sql` | 既存20社 UPDATE（`WHERE name =`）+ 新規 **50** 社 INSERT（合計70社） | #1 | **domains 上書き**（アイフルホーム・クレバリーホーム・住友不動産・セキスイハイムは `'{}'`） |
| 6b | `20261208200050_fix_prod_company_name_variants.sql` | 本番名称差異12社の company_key 補完（#6 と #8 の間） | #1 | dev では no-op（AND company_key IS NULL ガード） |
| 7 | `20261208200100_p1_10_insert_brands.sql` | ブランドマスタ（20件） | #2 | なし |
| 8 | `20261208200200_p1_10_insert_company_brands.sql` | 会社-ブランド関係（76件・company_key/brand_key で解決） | #3, #6, #7 | なし |
| 9 | `20261208200300_p1_10_insert_company_licenses.sql` | 建設業許可（65件・company_key で解決） | #4, #6 | なし |
| 10 | `20261209000000_p1_10_3_3_auth_brand_check.sql` | 企業認証のブランド検証（関数3件置換・トリガー追加） | #3, #5 | なし |
| 11 | `20261210000000_p1_10_3_3_affiliation_status_fc_type.sql` | 所属状態・FC区分・CHECK・VIEW更新 | #10 | company_name の NOT NULL 解除 |
| 12 | `20261210000100_p1_10_3_3_affiliation_log.sql` | 所属変更記録・baseline INSERT | #11 | なし |
| 13 | `20261212000000_p1_10_3_3_department_affiliation_check.sql` | 無所属 department 制約 | #11 | なし |
| 14 | `20261215000000_p1_9_unlock_status_check.sql` | 有料開示の営業状態チェック | #11 | **DROP POLICY 2件**（anonymous_reviews / contract_reviews の購入者向け SELECT） |
| 15 | `20261216000000_p1_12_review_brand_snapshot.sql` | 口コミブランドスナップショット | #2 | **DROP FUNCTION 3件**（get_salesperson_by_qr_token / submit_email_verified_review 6引数 / submit_authenticated_review 10引数） |
| 16 | `20261218000000_fix_review_consent_version_constants.sql` | BUG-01修正: submit_authenticated_review バージョン定数更新（terms_1.0 / privacy_1.0） | #15 | CREATE OR REPLACE のみ（DROP なし）|

- #6 のファイル冒頭コメントは「新規52社」だが、実際の INSERT は 50 件（dev 実績も 70 社）
- #6b は本番専用の補完 migration。**dev no-op 検証 PASS（2026-12-18）**: companies_total=71 変化なし・company_key=70 変化なし・unique_keys=70 変化なし・updated_at 変化なし。ファイル冒頭の確認クエリで本番適用後に 12 件の company_key 設定を確認すること
- DELETE・TRUNCATE・DROP TABLE・DROP COLUMN は含まない
- 既存営業は affiliation_status = 'affiliated'（DEFAULT）。status・is_visible・is_verified は変更しない。既存口コミの新8列は NULL

### 本番に適用しないもの

- dev専用seedデータ（テスト営業・テスト口コミ）
- テスト用のstatus変更

### 旧コード（dff3e2d）と新 DB の互換性

DB を先に適用し、その後コードをデプロイする。旧コードは新 DB で動作する。

- companies: 旧コードの参照列（id, name, domains）は列単位 GRANT の範囲内
- P1-12 の RPC: 追加引数はすべて `DEFAULT NULL`。旧コードの名前付き引数呼び出し（6引数・10引数）は新シグネチャで解決される
- P1-9 の RPC: シグネチャ不変
- safe_salesperson_profiles: 列不変・WHERE 条件の追加のみ
- 逆（新コード × 旧 DB）は動作しない。必ず DB を先に適用する
- **例外: terms バージョン不一致**（#15 適用後〜#16 適用まで）: 旧コード（dff3e2d）の submit-authenticated/route.ts は `terms_2026-06-11` を送るが、#15 適用後の RPC は `terms_1.0` を期待するため、ログイン済み施主の口コミ投稿が失敗する。本番は公開営業 0 名・口コミ 0 件・offers なしで投稿資格を持つ人がおらず、実害なし。#15→#16→コードデプロイを同一セッションで完了させることで解消される

### 本番反映方針

- **基本方針**: DB 先行・コード後行。旧コードは新 DB と互換のため、migration 適用後も旧コードが稼働を継続できる
- **実行順序の最終確定**: §3 Phase 1（本番事前確認）後に Vercel/Supabase 設定を確認してから確定する
- **公開営業 0 名は阻害条件ではない**: 本番に公開中の営業がいない状態でも本番反映を進める
- **営業登録と口コミ収集は並行**: 本番反映後、営業登録・QR 口コミ収集を本番デプロイと並行して進める

## 3. 本番反映手順

### Phase 0: 最終ビルド（ローカル）

**2026-12-18 PASS（32ページ全生成・エラーなし・TypeScript PASS）**

1. `npm run dev` を停止する（`.next` を共有するため）
2. ローカルの env ファイルが `.env.development.local` のみであることを確認（`.env.production.local`・`.env.local`・`.env` が存在しないこと）
3. `NEXT_TELEMETRY_DISABLED=1 npx next build` を実行する（ユーザー承認後・1回限り）
   - クライアントコンポーネントのみ・generateStaticParams/revalidate なしのため、ビルド中に DB・Stripe へ接続しない
   - next/font/google がフォントを取得する（読み取りのみ）
4. 成功・32ページ生成を確認する。ローカル成果物は配布しない（Vercel が独自にビルドする）

### Phase 1: 本番事前確認（読み取り専用）

実施時間帯: 深夜。日次バックアップ（00:47 JST 頃）の直後に開始すると、バックアップ復元時の消失範囲が最小になる。

本番 SQL Editor で以下を全体選択して1回で実行する。出力は件数・名称・定義のみ（氏名・メール・トークン・ハッシュは出力しない）。

```sql
WITH r(name) AS (VALUES
  ('アイフルホーム'), ('アイ工務店'), ('アキュラホーム'), ('クレバリーホーム'), ('タマホーム'),
  ('トヨタホーム'), ('パナソニック ホームズ'), ('ミサワホーム'), ('ヤマダホームズ'), ('ユニバーサルホーム'),
  ('一条工務店'), ('三井ホーム'), ('住友不動産'), ('住友林業'), ('大和ハウス工業'),
  ('日本ハウスホールディングス'), ('ヘーベルハウス'), ('桧家住宅'), ('積水ハウス'), ('セキスイハイム')
)
SELECT * FROM (

-- PC-01 部分適用がないこと（期待値: すべて false）
SELECT 'PC-01' AS check_id, '部分適用なし' AS title, jsonb_build_object(
  'brands', to_regclass('public.brands') IS NOT NULL,
  'company_brands', to_regclass('public.company_brands') IS NOT NULL,
  'company_licenses', to_regclass('public.company_licenses') IS NOT NULL,
  'salesperson_affiliation_log', to_regclass('public.salesperson_affiliation_log') IS NOT NULL,
  'companies.company_key', EXISTS (SELECT 1 FROM information_schema.columns
      WHERE table_schema = 'public' AND table_name = 'companies' AND column_name = 'company_key'),
  'salesperson_profiles.brand_id', EXISTS (SELECT 1 FROM information_schema.columns
      WHERE table_schema = 'public' AND table_name = 'salesperson_profiles' AND column_name = 'brand_id'),
  'salesperson_profiles.affiliation_status', EXISTS (SELECT 1 FROM information_schema.columns
      WHERE table_schema = 'public' AND table_name = 'salesperson_profiles' AND column_name = 'affiliation_status'),
  'anonymous_reviews.snapshot_company_id', EXISTS (SELECT 1 FROM information_schema.columns
      WHERE table_schema = 'public' AND table_name = 'anonymous_reviews' AND column_name = 'snapshot_company_id'),
  'fn.is_salesperson_viewable_by_buyer', to_regprocedure('public.is_salesperson_viewable_by_buyer(uuid)') IS NOT NULL,
  'fn.get_review_target_brand', to_regprocedure('public.get_review_target_brand(uuid)') IS NOT NULL,
  'trg.invalidate_tokens_on_affiliation_change', EXISTS (SELECT 1 FROM pg_trigger
      WHERE tgname = 'invalidate_tokens_on_affiliation_change' AND NOT tgisinternal)
) AS result

UNION ALL
-- PC-02 R-key 20社の名前一致（期待値: matched_names 20 / matched_rows 20）
SELECT 'PC-02', 'R-key 20社の名前一致',
  (SELECT jsonb_build_object('matched_names', count(DISTINCT c.name), 'matched_rows', count(*))
     FROM public.companies c WHERE c.name IN (SELECT name FROM r))

UNION ALL
-- PC-03 companies 総数と20社以外の名前（期待値: total 20 / others []）
SELECT 'PC-03', 'companies 総数・20社以外',
  (SELECT jsonb_build_object('total', count(*),
          'others', COALESCE(jsonb_agg(c.name ORDER BY c.name) FILTER (WHERE c.name NOT IN (SELECT name FROM r)), '[]'::jsonb))
     FROM public.companies c)

UNION ALL
-- PC-04 domains が空になる4社に紐づく営業（期待値: 件数を共有して判断）
SELECT 'PC-04', 'domains 空化4社の営業',
  (SELECT jsonb_build_object('total', count(*),
          'pending', count(*) FILTER (WHERE sp.status = 'pending'),
          'is_verified', count(*) FILTER (WHERE sp.is_verified),
          'company_email_unverified', count(*) FILTER (WHERE sp.company_email_verified_at IS NULL))
     FROM public.salesperson_profiles sp
     JOIN public.companies c ON c.id = sp.company_id
    WHERE c.name IN ('アイフルホーム', 'クレバリーホーム', '住友不動産', 'セキスイハイム'))

UNION ALL
-- PC-05 基準値（適用後に比較する）
SELECT 'PC-05', '基準値', jsonb_build_object(
  'salesperson_total', (SELECT count(*) FROM public.salesperson_profiles),
  'by_status', (SELECT jsonb_object_agg(status, n)
                  FROM (SELECT status, count(*) AS n FROM public.salesperson_profiles GROUP BY status) s),
  'safe_view', (SELECT count(*) FROM public.safe_salesperson_profiles),
  'anonymous_reviews', (SELECT count(*) FROM public.anonymous_reviews))

UNION ALL
-- PC-06 SELECT ポリシー（期待値: anonymous_reviews に "unlocked buyers can select visible anonymous_reviews" があり、
--        "authenticated can select visible anonymous_reviews" がない。contract_reviews の refs_unlocked=true は1件以下）
SELECT 'PC-06', 'SELECT ポリシー',
  (SELECT jsonb_agg(jsonb_build_object('table', tablename, 'policy', policyname, 'cmd', cmd,
          'roles', roles, 'refs_unlocked', qual LIKE '%unlocked_profiles%') ORDER BY tablename, policyname)
     FROM pg_policies
    WHERE schemaname = 'public' AND tablename IN ('anonymous_reviews', 'contract_reviews')
      AND cmd IN ('SELECT', 'ALL'))

UNION ALL
-- PC-07 置き換え対象 RPC のシグネチャ（期待値: submit_authenticated_review は10引数版1件のみ、
--        submit_email_verified_review に6引数版あり、get_salesperson_by_qr_token(text) 1件）
SELECT 'PC-07', 'RPC シグネチャ',
  (SELECT jsonb_agg(p.oid::regprocedure::text ORDER BY p.oid::regprocedure::text)
     FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname IN ('submit_email_verified_review', 'submit_authenticated_review', 'get_salesperson_by_qr_token',
                        'get_salesperson_name_for_reviewer', 'get_unlocked_salesperson_profile',
                        'get_my_unlocked_salesperson_profiles', 'confirm_company_email',
                        'prevent_salesperson_company_change'))

UNION ALL
-- PC-08 公開ビュー（期待値: columns 14 / has_affiliation false / has_is_visible true）
SELECT 'PC-08', '公開ビュー', jsonb_build_object(
  'columns', (SELECT count(*) FROM information_schema.columns
               WHERE table_schema = 'public' AND table_name = 'safe_salesperson_profiles'),
  'has_affiliation', pg_get_viewdef('public.safe_salesperson_profiles'::regclass) LIKE '%affiliation_status%',
  'has_is_visible', pg_get_viewdef('public.safe_salesperson_profiles'::regclass) LIKE '%is_visible%')

UNION ALL
-- PC-09 未使用・未失効の会社メール確認トークン（#10・#11 の所属変更時失効の対象把握。件数のみ）
SELECT 'PC-09', '未使用・未失効トークン',
  (SELECT jsonb_build_object('live', count(*))
     FROM public.company_email_verifications
    WHERE used_at IS NULL AND invalidated_at IS NULL AND expires_at > now())

) checks
ORDER BY check_id;
```

| ID | 検知するリスク | 期待値と異なる場合 |
|---|---|---|
| PC-01 | 部分適用済み（CREATE がエラーになる） | 中断・結果を共有 |
| PC-02/03 | 名前不一致で #6 の UPDATE が 0 件になり、#8・#9 が黙って欠落する／新規50社と同名の既存行による重複 | **実測結果: matched=8/20（12社不一致）→ migration #6b を追加することで解消（下記 §11 参照）** |
| PC-04 | domains 空化による以後の会社メール自動認証の停止（既存 is_verified は維持） | 件数を共有して判断 |
| PC-05 | — | 基準値として記録 |
| PC-06 | ポリシー名の相違で DROP IF EXISTS が空振りし、旧ポリシーが残って P1-9 の遮断が効かない | 中断・結果を共有 |
| PC-07 | シグネチャ相違で DROP IF EXISTS が空振りし、オーバーロードが残る | **PASS（実測結果反映済み・下記）** |
| PC-08 | VIEW 定義の相違（CREATE OR REPLACE VIEW がエラー） | 中断・結果を共有 |
| PC-09 | — | 件数のみ記録 |

### PC-07 詳細（2026-12-18 ADD-03〜06 確認済み）

| 関数 | 残存バージョン | 権限 | migration #15 の影響 | 判定 |
|---|---|---|---|---|
| submit_authenticated_review | 10引数版（#15 でDROP対象） + **旧4引数版** | 10引数: authenticated のみ可。4引数: 全ロール不可 | #15 は10引数を DROP + 13引数 CREATE。4引数は残存するが全ロール実行不可のため機能影響なし | PASS |
| submit_email_verified_review | **4・5・6引数版**（#15 は6引数のみ DROP） | 全バージョン service_role のみ | 4引数・5引数は残存。service_role のみ実行可。コードは新9引数を呼ぶため影響なし | PASS（注意） |
| get_salesperson_by_qr_token | 1件（text引数） | anon・authenticated・service_role 可 | #15 は text引数を DROP + 新版 CREATE。対象シグネチャ一致のため確実に DROP される | PASS |

submit_email_verified_review の旧4・5引数版が残存するが、いずれも service_role のみ実行可能であり外部から呼び出せないため、セキュリティおよび機能上の問題なし。

### Phase 1b: 適用直前の定義退避（読み取り専用・ロールバック材料）

以下の結果をローカルに保存する（個人情報は含まない）。

```sql
-- 置き換え対象の関数定義
SELECT p.oid::regprocedure AS signature, pg_get_functiondef(p.oid) AS definition, p.proacl
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
 WHERE n.nspname = 'public'
   AND p.proname IN ('confirm_company_email', 'prevent_salesperson_company_change',
                     'get_unlocked_salesperson_profile', 'get_my_unlocked_salesperson_profiles',
                     'get_salesperson_name_for_reviewer', 'get_salesperson_by_qr_token',
                     'submit_email_verified_review', 'submit_authenticated_review')
 ORDER BY 1;

-- 購入者向けポリシー
SELECT tablename, policyname, cmd, roles, qual, with_check
  FROM pg_policies
 WHERE schemaname = 'public' AND tablename IN ('anonymous_reviews', 'contract_reviews')
 ORDER BY tablename, policyname;

-- 公開ビュー定義
SELECT pg_get_viewdef('public.safe_salesperson_profiles'::regclass, true);

-- companies（#6 で domains を上書きするため）
SELECT id, name, domains FROM public.companies ORDER BY name;
```

### Phase 2〜6: migration 適用（タイムスタンプ順＝dev 検証済みの順序）

各ファイルを **1つずつ** SQL Editor で実行する（#11+#12 のみ一括）。各ファイル冒頭・末尾の確認クエリと、以下の完了条件を確認してから次へ進む。

**共通の中断条件**: ERROR 発生（当該ファイルは自動でロールバックされる）・確認結果が期待値と異なる・予定時間超過。中断時は次の Phase に進まない。旧コードは新 DB と互換のため稼働を継続できる。

| Phase | 実行 | 完了条件 |
|---|---|---|
| 2 DDL | #1 → #2 → #3 → #4 → #5 | companies 14列（#1 の確認クエリ）・anon/authenticated の列権限に admin_note / verification_source_url が含まれない・新3テーブルの RLS 有効 |
| 3 データ | #6 → **#6b** → #7 → #8 → #9 | company_key 付与 = **70**（#6 で 8社・#6b で 12社）・brands = 20・company_brands = **76**・company_licenses = **65**（1件でも不足すれば中断） |
| 4 認証・所属 | #10 → `BEGIN;` #11 全文 #12 全文 `COMMIT;` → #13 | #11/#12 の自己検証（DO ブロック）通過・affiliation_log の baseline 件数 = PC-05 の salesperson_total・safe_salesperson_profiles 件数 = PC-05 の safe_view |
| 5 P1-9 | #14 | anonymous_reviews の購入者向け SELECT ポリシーが新定義の1件のみ・contract_reviews の購入者向け SELECT ポリシーが新定義の1件のみ |
| 6 P1-12 | #15 → #16 | 末尾の自己検証 ASSERT 全通過（#15）・#16 は REVOKE/GRANT 確認 |

Phase 3 完了確認:

```sql
SELECT
  (SELECT count(*) FROM public.companies WHERE company_key IS NOT NULL) AS companies_with_key,  -- 70
  (SELECT count(*) FROM public.brands)            AS brands,            -- 20
  (SELECT count(*) FROM public.company_brands)    AS company_brands,    -- 76
  (SELECT count(*) FROM public.company_licenses)  AS company_licenses;  -- 65
```

**注意**:
- #11 は safe_salesperson_profiles の WHERE 句に `affiliation_status = 'affiliated'` を追加する。既存営業は全員 affiliated（DEFAULT）のため、公開中の営業は消えない
- #15 は RPC の DROP+CREATE があり、一瞬だけ関数が存在しない時間がある（深夜帯推奨）

### Phase 7: コードデプロイ（Vercel）

1. ユーザーが `migration/pc-backup` を push する
2. `main` へ fast-forward merge して push する（origin/main = dff3e2d は HEAD の祖先。`migration/pc-backup` への push だけでは本番に反映されない）
3. Vercel の Production デプロイ成功を確認する
4. **停止フラグ4件（UNLOCK_PAUSED / OFFERS_PAUSED / AI_INTRO_PAUSED / AI_CHAT_PAUSED）は true のまま**（解除は別工程）

### Phase 8: 本番スモークテスト

- safe_salesperson_profiles の件数が PC-05 と同じこと
- 管理画面で営業一覧が表示されること
- 営業ダッシュボードが動作すること
- 営業登録・施主登録（規約同意の記録）が動作すること
- QR口コミ投稿が動作すること（テスト営業で。テスト後に口コミを削除）
- Stripe Checkout（Edge Function）が停止フラグにより 503 を返すこと
- 停止フラグ対象の API が 503 を返すこと
- ログイン済み施主の口コミ投稿が正常に完了すること（BUG-01 dev PASS 済み・本番確認・テスト後に口コミを削除）

## 4. サービス停止・口コミ受付不能の最小化

- **DDL migration**: ALTER TABLE はテーブルロック。本番も小規模のため短時間（#11/#12 は lock_timeout 5s）
- **RPC DROP+CREATE**: 関数が一瞬存在しない。口コミ投稿は失敗する可能性がある。**深夜帯推奨**
- **Vercel デプロイ**: ゼロダウンタイム（Vercel のアトミックデプロイ）
- **推奨**: migration を全て適用 → 即座に Vercel デプロイ。同一セッションで完了させる

## 5. ロールバック手順

**基本方針**: 旧コードは新 DB と互換のため、問題が起きたら **まず Vercel を戻し、DB は前進修正（forward-fix）** する。DB の復元は最後の手段。

| 状況 | 対応 |
|---|---|
| migration の途中で失敗 | 失敗したファイルは自動でロールバックされる。適用済みの Phase は残す（旧コードと互換）。原因を特定・修正してから再開する。戻す必要がある場合のみ、Phase 1b の退避定義と各ファイルのロールバック欄で逆順に戻す |
| DB 反映後に Vercel デプロイが失敗 | 旧デプロイ（dff3e2d）が稼働を続ける。DB は戻さない。ビルドを修正して再デプロイする |
| スモークテストで重大障害 | ① Vercel Dashboard → Deployments → Instant Rollback で dff3e2d に戻す。**ただし #15+#16 適用後は旧コードの submit_authenticated_review が terms_1.0 を期待する DB に terms_2026-06-11 を送信するため、ログイン済み施主の口コミ投稿が失敗する**。口コミ投稿を復旧させるには DB 側も前進修正（CREATE OR REPLACE function with terms_2026-06-11）が必要 ② DB 起因の場合は、該当 Phase を退避定義で戻すか forward-fix する |
| 物理バックアップから DB を復元 | **必ず先に Vercel を dff3e2d に戻す**（新コードは旧 DB で動作しない: 9引数 RPC・brands・affiliation_status が必要） |

**ロールバック SQL の有無**:
- ファイル内にロールバック SQL あり: #1〜#5・#11・#12
- なし: #6〜#10・#13・#14・#6b。#15 は方針の記述のみ → Phase 1b の退避結果で補う
- #16 (BUG-01 fix): Vercel rollback と組み合わせた場合のみ必要（上記「スモークテストで重大障害」参照）

**バックアップ復元の制約**:
- PITR は未確認のため、使えない前提とする
- 物理バックアップから復元すると、バックアップ時刻以降の書き込み（新規登録・口コミ・決済記録・auth）はすべて失われる
- Storage のファイル本体はバックアップ対象外。復元後に storage.objects のメタデータと実ファイルが食い違う可能性がある（未確認）

---

## 6. 決済検証準備

### テストモード確認項目

| 項目 | 確認方法 |
|---|---|
| Checkout Session 作成 | UNLOCK_PAUSED=false に変更後、テストカード 4242... で決済 |
| Webhook 署名検証 | Stripe Dashboard → Webhooks で送信ログ確認 |
| 決済完了後の開示 | unlocked_profiles にレコード挿入 → 詳細ページ再読み込みで実名表示 |
| 重複決済防止 | 同一 buyer_id + agent_id で2回目の Checkout → 動作確認 |
| Webhook 再送の冪等性 | Stripe Dashboard → Webhooks → 再送で unlocked_profiles が重複しないこと |
| 決済後ポーリング | payment=success パラメータ → 自動開示の確認 |
| 非公開営業への決済防止 | safe_salesperson_profiles に返らない営業 → Edge Function が 403 |
| 手動返金 | Stripe Dashboard で返金 → unlocked_profiles はそのまま（仕様確認要） |

### 有料化前の追加作業（2026-12-18 更新）

| 項目 | 状態 | 条件 |
|---|---|---|
| ~~Vercel Pro 移行~~ | **完了** | 済 |
| Edge Function create-checkout-session 本番再デプロイ | 未完 | UNLOCK_PAUSED 解除前に必須（P1-9 公開状態チェック含む版を反映） |
| Stripe test/live 環境・price ID 確認 | **未確認** | price_1TJaCs2NjGKceYcpO5dp3nS2 の test/live 判定は Stripe Dashboard で確認要 |
| Stripe 本番環境有効化 | **中断中** | 電話番号取得後に再開 |
| 決済E2E（テストカード） | 未実施 | Stripe test mode + UNLOCK_PAUSED=false が前提 |
| 電話番号取得・開示体制整備 | 未完 | **有料化の必須条件** |
| Vercelプロジェクト名称変更 | **公開後移管** | — |

**Price ID について**: `price_1TJaCs2NjGKceYcpO5dp3nS2` は `create-checkout-session/index.ts` にハードコード。ユーザーが Stripe Dashboard で test/live いずれかを確認し、live 移行時には Edge Function を修正・再デプロイすること。

### 停止フラグ解除条件

| フラグ | 解除条件 | 箇所 |
|---|---|---|
| UNLOCK_PAUSED | P1-9本番反映 + Edge Function 再デプロイ + 決済E2E PASS | `src/app/salesperson/[id]/page.tsx` L22 + Edge Function L10 |
| OFFERS_PAUSED | Stripe決済E2E + 相談機能確認（公開後でも可） | `src/app/salesperson/[id]/page.tsx` L19 + `src/app/api/offers/create/route.ts` L9 |
| AI_INTRO_PAUSED | 本番データ確認 + AI生成テスト（graceful degradation済み） | `src/app/admin/page.tsx` L11 + 3つのAPI route + `src/app/salesperson/dashboard/page.tsx` L15 |
| AI_CHAT_PAUSED | 相談機能を公開する判断後（有料化の前提ではない） | `src/app/api/ai/chat/route.ts` L5 + `src/app/api/ai/match-agents/route.ts` L5 |

### 解除の優先度

1. **UNLOCK_PAUSED** — 有料化の前提。P1-9本番反映・Edge Function 再デプロイ後に解除可能
2. **AI_INTRO_PAUSED** — 有料化に必須ではない。口コミデータがあれば解除
3. **OFFERS_PAUSED** — 相談機能。有料化に必須ではない。公開後に解除可能
4. **AI_CHAT_PAUSED** — 相談機能公開の判断後

---

## 7. テストデータクリーンアップ

### dev のテストデータ

- 2026-12-17 STEP5-4 完了（E2Eテスト口コミ・同意記録 残存0件）
- 規約同意機能の検証用 dev テストアカウント3件は維持する

### 本番のテストデータ

- 本番にはOTP検証時に作成した営業プロフィール・テスト口コミが存在する
- 本番反映時に影響を受けないことを確認する（ALTER TABLE ADD COLUMN は既存行に NULL を設定するのみ）
- 本番テスト後の口コミは手動削除する

## 8. 独立コードレビュー推奨箇所

| ファイル | 理由 |
|---|---|
| `src/app/api/salesperson/register-profile/route.ts` | service_role 使用。ブランドバリデーション・所属ロジックの追加 |
| `src/app/api/salesperson/company-settings/route.ts` | 新規API。service_role 使用 |
| `supabase/migrations/20261215000000_p1_9_unlock_status_check.sql` | セキュリティ修正。RLS・RPC の営業状態チェック |
| `supabase/migrations/20261216000000_p1_12_review_brand_snapshot.sql` | RPC の DROP+CREATE。権限設定 |
| `supabase/migrations/20261210000000_p1_10_3_3_affiliation_status_fc_type.sql` | CHECK制約・VIEW更新・トリガー |

---

## 9. GMO バーチャルオフィス・所在地確定スケジュール（2026-12-18 追記・2026-12-21 完了）

| 項目 | 状況 |
|---|---|
| 契約手続き | **完了** |
| 所在地利用開始 | **2026年12月18日 反映済み**（〒170-0013 東京都豊島区東池袋2丁目62番8号 BIGオフィスプラザ池袋1206） |
| 法的ページへの所在地反映 | **完了**（2026-12-18: terms / privacy / commercial-transactions 3ページ更新済み） |
| 最終ビルド | **2026-12-18 PASS（32ページ）・2026-12-21 再ビルド PASS 予定（コミット後）** |

## 10. 本番反映前 重大バグ（2026-12-18 発見・修正済み）

### BUG-01: 施主ログイン済み口コミ投稿が全件失敗する → 修正済み

- **影響**: P1-12 migration (#15) 適用 + 新コードデプロイ後、施主口コミ投稿が必ず invalid_consent_version エラーで失敗する
- **原因**: p1-12 migration の submit_authenticated_review RPC が terms_2026-06-11 を期待するが route.ts は terms_1.0 を送信
- **QR口コミ**: submit_email_verified_review は RPC にバージョンチェックなし → 影響なし
- **修正（2026-12-18 完了）**:
  1. migration #15 ファイルの c_terms / c_privacy を terms_1.0 / privacy_1.0 に直接修正（本番未適用のため安全）
  2. fix migration を新規作成（dev の適用済み #15 を上書き修正）
- submit-authenticated/route.ts を §2 コミット対象一覧に追加済み
- **dev検証結果（2026-12-20 PASS）**:
  - 正常投稿: phase=after_start / source=authenticated_user / status=visible / terms_version=terms_1.0 / privacy_policy_version=privacy_1.0 / consent_text_version=review_consent_2026-06-11 / user_id_matches=true / has_ip=true / has_ua=true
  - RPC側不正バージョン拒否: authenticated模擬DOブロック（set_config + SECURITY DEFINER呼び出し）→ invalid_consent_version のみ PASS・他エラー混入なし
  - API側: route.ts 定数（TERMS_VERSION=terms_1.0）コード確認済み・RPC実測と区別記録
  - クリーンアップ: 検証用口コミ2件・同意記録 0件（ID完全一致削除確認）
- **production デプロイ時の注意**: #15 適用後〜#16 適用まで、ログイン済み施主の口コミ投稿が失敗する可能性がある。#15→#16→コードデプロイを同一セッションで完了させること（既存計画と同様）

## 11. PC-01〜PC-09 確認状況（2026-12-18 実測完了）

確認 SQL は §3 Phase 1 に記載済み。追加確認 SQL は docs/launch-prep/pre-launch-additional-checks.sql。

| ID | 内容 | 実測結果 | 判定 |
|---|---|---|---|
| PC-01 | 部分適用なし | 全11項目 false | **PASS**（未適用） |
| PC-02 | R-key 20社の名前一致 | matched_rows=8, matched_names=8 | **対応必須** → migration #6b で解消 |
| PC-03 | companies 総数・20社以外 | total=20, 名称不一致12社（下記） | **対応必須** → migration #6b で解消 |
| PC-04 | domains 空化4社の営業 | 全項目 0件（住友不動産・セキスイハイムは名称不一致のため再確認要） | **ADD-01 で再確認** |
| PC-05 | 基準値 | salesperson=1（pending=1）, safe_view=0, anonymous_reviews=0 | **記録済み** |
| PC-06 | SELECT ポリシー | 期待する購入者向け SELECT ポリシー存在・旧広範囲公開ポリシーなし | **PASS** |
| PC-07 | RPC シグネチャ | 旧 RPC が複数残存 | **ADD-03〜06 で詳細確認後に判断** |
| PC-08 | 公開ビュー | columns=14, has_is_visible=true, has_affiliation=false | **PASS** |
| PC-09 | 未使用・未失効トークン | live=0 | **記録済み** |

### ADD-01〜08 追加確認結果（2026-12-18）

| ID | 内容 | 実測結果 | 判定 |
|---|---|---|---|
| ADD-01 | PC-04 再確認（本番法人名） | ドメイン空化対象4社の営業 0名 | PASS |
| ADD-02 | 既存営業と会社マスタ関連付け | 既存営業1名・会社マスタ紐付け 0名（company_id IS NULL） | 記録済み（#6b の影響対象なし） |
| ADD-03 | submit_authenticated_review 権限 | 10引数版: authenticated のみ可。旧4引数版: 全ロール不可 | PASS |
| ADD-04 | submit_email_verified_review 権限 | 4/5/6引数版すべて service_role のみ | PASS（注意: 旧4/5引数版は #15 で DROP されず残存するが実害なし） |
| ADD-05 | get_salesperson_by_qr_token 権限 | 1件。anon・authenticated・service_role 可 | PASS |
| ADD-06 | 全対象 RPC シグネチャ | 確認完了 | PASS |
| ADD-07 | 規約同意バージョン別件数 | terms_2026-06-11: 1件 | 記録済み（本番反映後は terms_1.0 が追加される） |
| ADD-08 | 口コミ・同意記録の欠落 | 匿名口コミ 0件・欠落 0件 | PASS |

PC-03 名称不一致12社（本番名称 → migration #6 期待名称 → migration #6b で付与する company_key）:

| 本番名称 | company_key |
|---|---|
| タマホーム株式会社 | R005 |
| トヨタホーム株式会社 | R006 |
| パナソニック ホームズ株式会社 | R007 |
| ミサワホーム株式会社 | R008 |
| ヤマダホームズ株式会社 | R009 |
| 三井ホーム株式会社 | R012 |
| 住友不動産株式会社 | R013 |
| 住友林業株式会社 | R014 |
| 大和ハウス工業株式会社 | R015 |
| 旭化成ホームズ株式会社（ヘーベルハウス） | R017 |
| 積水ハウス株式会社 | R019 |
| 積水化学工業株式会社（セキスイハイム） | R020 |

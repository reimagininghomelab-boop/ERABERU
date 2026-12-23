# 本番反映計画

**作成日**: 2026-12-15
**最終改訂**: 2026-12-21（本番 DB migration 18本完了・Phase 7 実行準備）
**目標**: 12/24 有料化（最低目標: 安全な一般公開）

---

## 1. 本番反映の前提条件

- [x] dev統合検証SQL（dev-integration-verification.sql）の全項目PASS（2026-12-17）
- [x] テストデータクリーンアップ完了（2026-12-17）
- [x] P1-10-3-3 STEP6 最終報告完了（2026-12-17）
- [x] 本番反映に必要な管理対象ファイルのコミット（§2。AGENTS.md は対象外）（2026-12-21 コミット df3fa96 完了・push 済み）
- [x] 本番反映直前バックアップ取得確認（2026-12-21 04:16:00 JST PHYSICAL バックアップ完了確認済み・PITR 無効）
- [x] 本番直前確認 SQL（§3 Phase 1）実行・全項目 PASS（2026-12-21 PC-01〜09 PASS・backup_delta 0件・Phase 1b 退避完了）
- [x] 本番 DB migration 全17ファイル（Phase 2〜6）適用・検証完了（2026-12-21・§3 本番適用記録）
- [x] Phase 7 コードデプロイ（2026-12-21 完了: commit 19b27d7 を migration/pc-backup・main に push（main は fast-forward）、Vercel Production・Branch main・Commit 19b27d7・Ready（24秒）、ie-hitooshi.jp の表示を確認）
- [x] Phase 8 本番スモークテスト（2026-12-23 技術的な必須検証が完了: A-2〜A-14 PASS・BUG-03 完了・本番テストデータの削除完了。法的ページの日付は 2026-12-23 に決定。営業向けの一般公開が可能な状態。実際の公開日は別途記録する）
- [x] BUG-03 修正の本番反映（2026-12-22 完了: f58ebc9・Vercel Ready・本番での再テスト P-1〜P-4 PASS。§10 BUG-03）
- [x] **公開前必須**: プロフィール画像の閲覧制御の是正（migration `20261221000000`）の本番適用（§12-2）。dev 検証 4工程 PASS・本番適用・確認 PASS（2026-12-21）
- [x] 本番 DB migration 合計18本（当初17本＋追加1本）適用・検証完了。現時点で把握している一般公開前必須の DB 修正はすべて完了（2026-12-21）
- [x] 最終ビルド（§3 Phase 0）（2026-12-18 PASS・32ページ）。2026-12-21 に最新状態で再実施し PASS（Next.js 16.5.2・TypeScript PASS・32ページ・エラーなし。df3fa96 以降の差分は docs・migration・TODO だけで、アプリコードは df3fa96 と同一）
- [x] 法的ページ：確定済み事業者情報反映・規約バージョン同期（2026-12-18 完了：事業者名 小田雄太・制定日/適用開始日 2026年12月24日・terms_1.0 / privacy_1.0）
- [x] 法的ページ最終確定：所在地記載（2026-12-18 完了：〒170-0013 東京都豊島区東池袋2丁目62番8号 BIGオフィスプラザ池袋1206）

### ユーザー確認済み事項（2026-12-18 / 2026-12-21 追記）

| 区分 | 内容 |
|---|---|
| Vercel | Node.js 24.x・Production ブランチ main・現行本番 dff3e2d・GitHub 連携済み |
| Vercel 自動デプロイ | main push → Production 自動デプロイ有効。Auto-assign Custom Production Domains: Enabled。本番ドメイン: ie-hitooshi.jp |
| Vercel Preview | Branch Tracking OFF・Preview 環境の環境変数なし・Deploy Hooks なし |
| Vercel 環境変数 | NEXT_PUBLIC_SUPABASE_URL / NEXT_PUBLIC_SUPABASE_ANON_KEY / SUPABASE_SERVICE_ROLE_KEY / OPENAI_API_KEY / RESEND_API_KEY / EMAIL_HASH_PEPPER / COMPANY_EMAIL_FROM / NEXT_PUBLIC_SITE_URL を Production スコープに確認済み（2026-12-21） |
| Supabase | Pro 移行済み・定期バックアップ有効・PITR: **無効**・物理バックアップ最新: 2026-12-20 04:16 JST・Storage objects はバックアップ対象外 |
| Supabase 連携 | GitHub Integration: **未接続**・Vercel Integration: **未接続**（main push による migration 自動適用・Edge Function 自動デプロイはなし） |
| 本番 Edge Function | create-checkout-session のデプロイ済みコードで `UNLOCK_PAUSED = true`。HTTP 応答は本番スモークテストで確認 |
| 自動デプロイ設定 | .github/workflows なし・supabase/config.toml に CI フックなし → **main push で自動実行される処理は Vercel Production デプロイのみ** |

### 確認済み追加事項（2026-12-18 / 2026-12-21）

- Vercel Pro 移行: **完了**（商用利用可能）
- Vercelプロジェクト名称変更: **公開後移管**
- Stripe 本番環境有効化: **中断中**（顧客サポート電話番号の登録画面で中断。事業専用電話番号取得後に再開）
- 最終ビルド: **PASS（2026-12-21 32ページ）**。`npm run build` = `next build`（同等）
- コミット完了: **df3fa96**（branch: migration/pc-backup・push 済み）

### 未確認事項

- Stripe test/live 環境・price ID（`price_1TJaCs2NjGKceYcpO5dp3nS2` が test/live かは Stripe Dashboard で確認要）
- 次回バックアップ（2026-12-21 04:16 JST 頃）取得完了の確認（本番反映直前に要確認）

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
- **実行順序**: Vercel/Supabase 設定確認済み（2026-12-21）。§3 の手順で確定
- **公開営業 0 名は阻害条件ではない**: 本番に公開中の営業がいない状態でも本番反映を進める
- **営業登録と口コミ収集は並行**: 本番反映後、営業登録・QR 口コミ収集を本番デプロイと並行して進める

## 3. 本番反映手順

### Phase 0: 最終ビルド（ローカル）

**2026-12-18 PASS（32ページ全生成・エラーなし・TypeScript PASS）／2026-12-21 再実施 PASS（同条件・32ページ）**

1. `npm run dev` を停止する（`.next` を共有するため）
2. ローカルの env ファイルが `.env.development.local` のみであることを確認（`.env.production.local`・`.env.local`・`.env` が存在しないこと）
3. `NEXT_TELEMETRY_DISABLED=1 npx next build` を実行する（ユーザー承認後・1回限り）
   - クライアントコンポーネントのみ・generateStaticParams/revalidate なしのため、ビルド中に DB・Stripe へ接続しない
   - next/font/google がフォントを取得する（読み取りのみ）
4. 成功・32ページ生成を確認する。ローカル成果物は配布しない（Vercel が独自にビルドする）

### Phase 1: 本番事前確認（読み取り専用）

実施時間帯: 深夜。日次バックアップ（04:16 JST 頃）の直後に開始すると、バックアップ復元時の消失範囲が最小になる。開始前に Supabase Dashboard → Backups で当日バックアップの完了を確認すること（PITR 無効のため物理バックアップが唯一の復元ポイント）。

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

### Phase 1 補足: バックアップ後のデータ変動確認（2026-12-21 追加・列存在確認済み）

最新バックアップ（2026-12-21 04:16 JST / UTC 2026-12-20 19:16:00）以降の変化を確認する。PC-05 の基準値（salesperson=1・anonymous_reviews=0・unlocked_profiles=0）と照合し、想定外の変動があれば内容を確認してから migration を開始すること。

**制約**: `salesperson_profiles.updated_at` は本番 DB に存在しない（P1-10 適用前）ため、既存行の更新・削除は検出できない。新規行（INSERT）のみ `created_at` で確認する。`unlocked_profiles.created_at` の存在が未確認のため、こちらも COUNT(*) との差分で確認する。

```sql
-- バックアップ後（UTC 2026-12-20 19:16:00 以降）の新規データ確認
-- salesperson_profiles.created_at: 存在確認済み
-- anonymous_reviews.created_at: 存在確認済み
-- unlocked_profiles: created_at 未確認のため COUNT(*) のみ（2026-12-18 PC-05 baseline=0）
-- 既存行の更新・削除は検出不可（制約明記）
SELECT
  'backup_delta' AS check_id,
  jsonb_build_object(
    'backup_utc', '2026-12-20T19:16:00Z',
    'new_salesperson_profiles_since_backup', (
      SELECT count(*) FROM public.salesperson_profiles
      WHERE created_at > '2026-12-20T19:16:00Z'
    ),
    'new_anonymous_reviews_since_backup', (
      SELECT count(*) FROM public.anonymous_reviews
      WHERE created_at > '2026-12-20T19:16:00Z'
    ),
    'unlocked_profiles_total', (
      SELECT count(*) FROM public.unlocked_profiles
    ),
    'note', '既存行の更新・削除は検出不可。PC-05 baseline: salesperson=1, anonymous_reviews=0, unlocked_profiles=0'
  ) AS result;
```

期待値: 新規登録0・新規口コミ0・unlocked_profiles_total=0。値があれば内容を確認してから続行する（本番営業テスト等の事前認識があれば許容）。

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

-- ビューの権限・オプション（復旧時の参照用）
-- relacl: NULL = デフォルト権限のまま変更なし。値があれば "role=privilege/grantor" 形式
-- reloptions: security_invoker 等のビューオプション（NULL = 設定なし）
SELECT c.relname AS view_name,
       r.rolname AS owner,
       pg_catalog.array_to_string(c.relacl, E'\n') AS acl,
       c.reloptions
  FROM pg_class c
  JOIN pg_roles r ON r.oid = c.relowner
 WHERE c.relkind = 'v'
   AND c.relnamespace = 'public'::regnamespace
 ORDER BY c.relname;

-- companies（#6 で domains を上書きするため）
SELECT id, name, domains FROM public.companies ORDER BY name;
```

**Phase 1b 補足**: 関数の SECURITY DEFINER / INVOKER は `pg_get_functiondef()` の出力に含まれる。ビューの security_invoker 等のオプションは `pg_get_viewdef()` には含まれないため、`reloptions` で取得する（上記クエリに追加済み）。

### Phase 2〜6: migration 適用（タイムスタンプ順＝dev 検証済みの順序）

各ファイルを **1つずつ** SQL Editor で実行する（#11+#12 のみ一括）。各ファイル冒頭・末尾の確認クエリと、以下の完了条件を確認してから次へ進む。

**実行方針（2026-12-21 確定）**: 全ファイルを明示的な `BEGIN;` 〜 `COMMIT;` で囲んで実行する（ファイル内に BEGIN/COMMIT はなく、非トランザクション文もないことを確認済み）。#11+#12 は1つの `BEGIN;` 〜 `COMMIT;` で囲む。

**共通の中断条件**: ERROR 発生（当該ファイルは自動でロールバックされる）・確認結果が期待値と異なる・予定時間超過。中断時は次の Phase に進まない。旧コードは新 DB と互換のため稼働を継続できる。

| Phase | 実行 | 完了条件 |
|---|---|---|
| 2 DDL | #1 → #2 → #3 → #4 → #5 | companies **15列**（既存の id / name / domains / created_at ＋ 追加11列。当初の14列は本番の既存列 created_at を数えていなかった。2026-12-21 訂正）・anon/authenticated の列権限に admin_note / verification_source_url が含まれない・新3テーブルの RLS 有効 |
| 3 データ | #6 → **#6b** → #7 → #8 → #9 | company_key 付与 = **70**（#6 で 8社・#6b で 12社）・brands = 20・company_brands = **76**・company_licenses = **65**（1件でも不足すれば中断） |
| 4 認証・所属 | #10 → `BEGIN;` #11 全文 #12 全文 `COMMIT;` → #13 | #11/#12 の自己検証（DO ブロック）通過・affiliation_log の baseline 件数 = PC-05 の salesperson_total・safe_salesperson_profiles 件数 = PC-05 の safe_view |
| 5 P1-9 | #14 | anonymous_reviews の購入者向け SELECT ポリシーが新定義の1件のみ・contract_reviews の購入者向け SELECT ポリシーが新定義の1件のみ |
| 6 P1-12 | #15 → #16 | 末尾の自己検証 ASSERT 全通過（#15）・#16 は REVOKE/GRANT 確認 |

**本番適用記録（2026-12-21）**

| # | 結果 | 実測 |
|---|---|---|
| 1 | **PASS** | BEGIN〜COMMIT で正常終了。column_count=15（既存の created_at を含む）・追加11列あり・anon/authenticated の SELECT 可能列は12（admin_note / verification_source_url なし）・テーブル全体の権限0・companies=20・verification_status={"unverified":20} |
| 2 | **PASS** | BEGIN〜COMMIT で正常終了。brands 11列・RLS 有効・ポリシー2件・anon/authenticated の SELECT 可能列10（notes なし）・テーブル全体の権限0・service_role 7種・0行 |
| 3 | **PASS** | BEGIN〜COMMIT で正常終了。company_brands 9列・RLS 有効・ポリシー2件・制約5件（CHECK / FK 2件 / PK / UNIQUE）・インデックス4件・anon/authenticated の SELECT 可能列6（秘匿3列なし）・テーブル全体の権限0・service_role 7種・0行 |
| 4 | **PASS** | BEGIN〜COMMIT で正常終了。company_licenses 13列・RLS 有効・ポリシー2件・制約4件（CHECK 2件 / FK / PK）・インデックス2件・anon/authenticated の SELECT 可能列11（秘匿2列なし）・テーブル全体の権限0・service_role 7種・0行 |
| 5 | **PASS** | BEGIN〜COMMIT で正常終了。salesperson_profiles に brand_id（uuid / NULL 可・FK brands(id)）・application_brand_name（text / NULL 可）・追加列の anon/PUBLIC 権限0・safe view 14列・salesperson=1・brand_id 非NULL 0・safe view 0行 |
| Phase 2 | **完了** | #1〜#5 全 PASS（2026-12-21） |
| 6 | **PASS** | BEGIN〜COMMIT で正常終了。companies=70・key=58（R 8社: R001/R002/R003/R004/R010/R011/R016/R018、S 50社）・既存20行維持・key NULL 12社（予定の12社と一致）・名称重複0・status={verified 7, unverified 62, needs_review 1}・key ありで domains 空=21・salesperson=1（company_id あり0）・既存20社の id/name が Phase 1b の退避データと全件一致 |
| 6b | **PASS** | BEGIN〜COMMIT で正常終了。companies=70・key=70（R 20社 / S 50社 / NULL 0）・R001〜R020 欠落なし・法人番号の重複0・status={verified 18, needs_review 2, unverified 50}・key ありで domains 空=23・salesperson=1（company_id あり0）・補完した12社のキー/法人番号/status/domains が全件期待値どおり・既存20社の id/name が Phase 1b と全件一致 |
| 7 | **PASS** | BEGIN〜COMMIT で正常終了。brands=20（キーの重複なし・B001〜B020 欠落なし）・business_model={direct 8, franchise 3, group_sales 5, mixed 4}・company_brands=0 |
| 8 | **PASS** | BEGIN〜COMMIT で正常終了。company_brands=76（組み合わせの重複なし）・関係のある会社70/ブランド20・関係のない会社0/ブランド0・relationship={operator 20, sales_company 36, group 8, franchise 7, direct 5}・会社の種類別={R 25, S 51}・companies=70・brands=20 |
| 9 | **PASS** | BEGIN〜COMMIT で正常終了。company_licenses=65（重複0）・対象19社・許可のない R-key 会社=["R001"]（想定どおり）・S-key 会社分0・#6b で補った12社分44件・license_type={architect_office 26, construction 21, real_estate 18}・status={verified 49, needs_review 16} |
| 10 | **PASS** | BEGIN〜COMMIT で正常終了。対象関数は3件のみ（別シグネチャなし・全件 SECURITY INVOKER・search_path 空）・confirm_company_email を実行できるのは service_role のみ・company_brands による検証あり・**prevent_salesperson_company_change が brand_id / application_brand_name を保護（#5 以降の一時的なブランド書き換えリスクを解消）**・トリガー2件（block_company_self_change BEFORE / invalidate_tokens_on_affiliation_change AFTER）有効・authenticated の salesperson_profiles 権限は SELECT/UPDATE のみ・company_email_verifications のクライアント権限0・salesperson=1（pending、is_verified 0、ブランド設定0）・未使用トークン0 |
| 11+12 | **PASS** | BEGIN＋#11全文＋#12全文＋COMMIT の1トランザクションで正常終了。affiliation_status（NOT NULL DEFAULT 'affiliated'）・application_fc_type 追加、company_name の NOT NULL 解除、CHECK 4件・既存営業1名（affiliated / pending / fc NULL / company_name あり / is_verified 0 / ブランド設定0）・再定義3関数（SECURITY INVOKER・search_path 空・confirm を実行できるのは service_role のみ・所属状態を自動認証の条件に追加・prevent が4項目を保護・invalidate が新しい列も対象）・salesperson_profiles のトリガー4件有効・公開ビュー14列（affiliation 条件あり・reloptions null・0行・Phase 1b との差分は affiliation 条件の追加のみ）・salesperson_affiliation_log 24列（RLS 有効・ポリシー0・API ロールからのテーブル/シーケンス権限なし・保護トリガー2件）・record 関数（SECURITY DEFINER・owner postgres・API ロールの実行不可）・baseline 1件・未使用トークン0 |
| 13 | **PASS** | BEGIN〜COMMIT で正常終了。salesperson_profiles_department_by_affiliation_check（検証済み・定義は期待値どおり）・無所属で部門ありの行0・所属関連の CHECK 5件・salesperson=1（pending / affiliated / is_verified 0）・baseline 1・所属変更記録の総数1・safe view 0行・authenticated の salesperson_profiles 権限は SELECT/UPDATE のみ |
| Phase 4 | **完了** | #10〜#13 全 PASS。#11/#12 の自己検証を通過・baseline 件数 1 = PC-05 の salesperson_total・safe view 0行 = PC-05 の safe_view（2026-12-21） |
| Phase 3 | **完了** | #6〜#9 全 PASS。companies=70（key あり70）・brands=20・company_brands=76・company_licenses=65・salesperson=1（company_id あり0）・safe view 0行（2026-12-21） |
| 14 | **PASS** | BEGIN〜COMMIT で正常終了。事前確認: ヘルパー関数なし・offers に buyer_id / salesperson_id あり・件数 unlocked 0 / anonymous_reviews 0 / contract_reviews 0 / offers 0 / salesperson 1。適用後: 対象関数4件のみ（別シグネチャなし・全件 SECURITY DEFINER・SQL・search_path 空・active かつ affiliated の条件あり・戻り値は旧定義と同一・auth.uid() 判定は RPC 3件のみ・ヘルパーは STABLE）・4関数とも anon 実行不可・PUBLIC 付与なし・authenticated / service_role 実行可（**get_salesperson_name_for_reviewer の anon / PUBLIC 実行権限を剥奪**）・購入者向け SELECT ポリシー2件（authenticated 対象・状態判定/購入記録/visible または approved の条件あり）・anonymous_reviews 7件 / contract_reviews 5件で予定の構成と一致・3テーブルの RLS 有効・データ件数は事前確認と一致・safe view 0行 |
| Phase 5 | **完了** | #14 PASS。非 active・無所属の営業について、購入済み施主の実名・プロフィール・口コミ取得を DB で遮断（2026-12-21） |
| Phase 6 事前確認 | **停止 → #15 修正** | check_asserts=on・postgres / public の関数用デフォルト権限に **anon=X を含む**（`{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}`）・新規列0・get_review_target_brand なし・対象オーバーロードは予定の6件・anonymous_reviews に対する anon / authenticated のテーブル単位の権限（SELECT / INSERT / UPDATE / DELETE）はすべて false・件数 anonymous_reviews 0 / review_consents 1 / salesperson 1。停止条件に該当したため #15 は**未実行**。§10 BUG-02 の修正（#15 に REVOKE を1文追加）を承認済み。DB は事前確認の時点から変更なし |
| 15 | **PASS** | 修正後の #15（603行・BUG-02 修正を含む）を BEGIN〜COMMIT で実行し、正常終了（ASSERT による自己検証を通過） |
| 16 | **PASS** | BEGIN〜COMMIT で正常終了。#15 と #16 の適用後に、まとめて次を確認: anonymous_reviews の追加8列は型・NULL 可・デフォルトなしが期待値どおり、CHECK 3件は検証済み・追加列の anon 権限はすべて false。authenticated の SELECT は review_brand_name / review_brand_status のみ、INSERT / UPDATE はすべて false・関数は予定の7シグネチャで、全件 SECURITY DEFINER。実行権限は確定済みの期待値どおり（get_review_target_brand は anon false / authenticated true / service_role true / PUBLIC なし）。旧10引数版・旧6引数版は存在しない・13引数版の定数は terms_1.0 / privacy_1.0 / review_consent_2026-06-11 で、旧定数は含まれない・件数は anonymous_reviews 0 / 追加列が NULL でない行 0 / review_consents 1（事前確認と同じ）/ salesperson 1 / safe view 0行・RLS 有効・ポリシー7件 |
| Phase 6 | **完了** | #15・#16 PASS。BUG-01・BUG-02 の修正を本番 DB に適用（2026-12-21） |
| **本番 DB migration** | **全17ファイル 適用・検証完了** | #1〜#16 と #6b（Phase 2〜6）。全件 BEGIN〜COMMIT で実行し、全件 PASS（2026-12-21）。migration 統合の追加検証は不要（ユーザー判断）。次工程の Phase 7（main への統合・Vercel デプロイ）は別途承認を得る |
| 18（追加） | **PASS** | `20261221000000_restrict_profile_image_access.sql`（§12-2）。BEGIN〜COMMIT で正常終了（前提確認・自己検証を通過）。適用後の構造確認: `Public read profile images` 削除済み・ポリシーは5件（営業本人向け4件・購入者向け1件を維持）・読み取りを許可するポリシーは予定の2件・関数に active かつ affiliated の判定あり・関数 ACL は postgres / authenticated / service_role を維持（anon false / authenticated true / service_role true）・バケットは private のまま・購入記録0件・画像オブジェクト0件 |
| **本番 DB migration（最終）** | **合計18本 適用・検証完了** | 当初予定の17本（#1〜#16・#6b）と、追加の1本（#18 プロフィール画像の閲覧制御）。全件 PASS（2026-12-21）。**現時点で把握している、一般公開前に必須の DB 修正はすべて完了** |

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

**実施結果（2026-12-21 完了）**: commit 19b27d7（5ファイル。AGENTS.md は対象外）を作成した。ローカルの main を origin/main（dff3e2d）から作り、`git merge --ff-only` で統合（マージコミットなし）。ユーザーが migration/pc-backup と main を push し、どちらも成功。Vercel は Environment Production・Branch main・Commit 19b27d7・Ready（24秒）。ie-hitooshi.jp の表示も確認した。Edge Function のデプロイ・Stripe の設定変更はしていない。停止フラグ4件は true のまま。これで BUG-01 の一時的な不整合（旧コードが旧規約定数を送る問題）も解消した

**前提**: migration/pc-backup push 済み（df3fa96）。origin/main は dff3e2d で df3fa96 の祖先。

**追加の前提（2026-12-21）**: BUG-02 で修正した #15、追加 migration #18、その検証 SQL、本番反映の記録（本ファイル・TODO.md）が未コミット。main へ統合する前に、ユーザーの承認を得てコミットし、migration/pc-backup に push しておく（リポジトリの migration を本番に適用した内容と一致させるため）。2026-12-21 の確認時点: origin/main = dff3e2d、origin/migration/pc-backup = HEAD = df3fa96、origin/main は HEAD の祖先で fast-forward できる。

1. `main` へ fast-forward merge して push する:
   ```bash
   git checkout main
   git merge --ff-only migration/pc-backup
   git push origin main
   ```
   - `migration/pc-backup` への push だけでは本番に反映されない
   - main push → Vercel が自動で Production デプロイを開始する
2. Vercel Dashboard で Production デプロイ成功（✓ Ready）を確認する
3. 本番ドメイン（ie-hitooshi.jp）が新コードで応答することを確認する
4. **停止フラグ4件（UNLOCK_PAUSED / OFFERS_PAUSED / AI_INTRO_PAUSED / AI_CHAT_PAUSED）は true のまま**（解除は別工程）

**Edge Function について**: Supabase GitHub Integration は未接続のため、main push で Edge Function の自動デプロイは発生しない。create-checkout-session は現行の UNLOCK_PAUSED=true 版が維持される。

### Phase 8: 本番スモークテスト

**詳細手順（2026-12-21 確定）**: [phase8-smoke-test.md](./phase8-smoke-test.md)。一般公開前の必須確認（A-1〜A-14）と、有料開示の再開前の確認（B-1〜B-5）を分けている。ログイン済み施主の口コミの E2E は、公開前には行わない（理由は手順書を参照）。以下は当初の確認項目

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
- PITR: **無効**（2026-12-21 確認済み）。物理バックアップからの復元のみ可能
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
- **本番 DB の修正完了（2026-12-21）**: #15・#16 を適用し、13引数版 RPC の定数が terms_1.0 / privacy_1.0 / review_consent_2026-06-11 であることを確認した（P6-04 PASS）
- **旧コードと DB の一時的な不整合（Phase 7 のデプロイ完了まで残る）**: 本番で稼働中の旧コード（dff3e2d）は `terms_2026-06-11` / `privacy_2026-06-11` を送るため、ログイン済み施主の口コミ投稿は `invalid_consent_version` で失敗する。QR 口コミは成功するが、同意記録には旧コードの定数（2026-06-11 版）が入る（現行の本番と同じ動作）。本番には投稿資格を持つ施主がいない（offers 0・口コミ 0）ため実害はない。Phase 7 のデプロイで解消する

### BUG-02: 本番の関数用デフォルト権限により #15 の自己検証が失敗する → 修正済み・本番 DB 適用完了（2026-12-21）

- **本番 DB の修正完了（2026-12-21）**: 修正後の #15 を適用し、ASSERT を通過した。get_review_target_brand は anon false / authenticated true / service_role true / PUBLIC 付与なし（P6-03 PASS）。修正した #15 ファイルは未コミット（Phase 7 の前にコミットが必要）

- **発見**: 2026-12-21 Phase 6 の事前確認（本番 SQL Editor・読み取りのみ）
- **本番と dev のデフォルト権限の差異**:
  - 本番: postgres が public スキーマに作成する関数には、デフォルト権限として `{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}` が付く（実測）
  - dev: #15 の自己検証（get_review_target_brand は anon 実行不可）が通過し、P1-12 検証でも anon=false だった。このため anon を含まないと推定する。dev の `pg_default_acl` そのものは未確認
- **影響**: #15 で新規作成する `get_review_target_brand(uuid)` は PUBLIC からだけ権限を剥奪していた。本番ではデフォルト権限によって anon の EXECUTE が残り、#15 末尾の ASSERT が失敗して全体がロールバックされる（適用できない）。修正しないまま ASSERT を外した場合は、未ログインのユーザーが営業のブランド情報（application_brand_name を含む）を取得できる状態になる
- **#15 で作成する他の関数の確認結果**（本番のデフォルト権限を前提に、#15 内の REVOKE / GRANT 適用後の ACL を確認）:
  - `get_salesperson_by_qr_token(text)`: PUBLIC / anon / authenticated / service_role。Phase 1b の退避データにある現行 ACL と同一で、QR 口コミの既存動作どおり → 変更不要
  - `submit_email_verified_review` 9引数版: postgres / service_role。現行の6引数版と同一 → 変更不要
  - `submit_authenticated_review` 13引数版: postgres / authenticated。現行の10引数版と同一 → 変更不要
  - #16 は CREATE OR REPLACE のため ACL を引き継ぎ、同じ REVOKE / GRANT を再実行するだけ → 影響なし・変更不要
- **本番未適用の migration を直接修正した理由**:
  1. #15 は本番に未適用（事前確認の時点で停止）のため、修正しても本番の適用履歴と食い違わない
  2. ASSERT は #15 の末尾にある。#15 の後に適用する別ファイルでは、ASSERT の失敗を防げない。ASSERT を維持したまま適用するには、#15 の中で剥奪する必要がある
  3. dev では #15 を適用済みで、get_review_target_brand の anon 実行権限は false。修正後のファイルを適用した場合と同じ状態のため、dev への再適用・再検証は不要
  4. BUG-01 と同じ扱い（本番未適用の #15 を直接修正）
- **修正内容**（`supabase/migrations/20261216000000_p1_12_review_brand_snapshot.sql`、2行追加のみ）:
  ```diff
   REVOKE ALL ON FUNCTION public.get_review_target_brand(uuid) FROM PUBLIC;
  +-- 関数用デフォルト権限（postgres / public スキーマ）が anon に EXECUTE を付与する環境があるため、明示的に剥奪する
  +REVOKE ALL ON FUNCTION public.get_review_target_brand(uuid) FROM anon;
   GRANT EXECUTE ON FUNCTION public.get_review_target_brand(uuid) TO authenticated;
  ```
  - 変更しないもの: ASSERT・#16・DB 全体のデフォルト権限・その他の関数・アプリコード・既存の同意履歴
  - アプリへの影響: get_review_target_brand を呼ぶのは、新コードのログイン後の口コミ投稿画面（authenticated）だけ。QR ページ（anon）と旧コード（dff3e2d）は呼ばない → 影響なし
- **修正後の期待値**: get_review_target_brand は anon false / authenticated true / service_role true / PUBLIC 付与なし（service_role は RLS を迂回できるため権限の拡大にはあたらない。#14 のヘルパー関数と同じ扱い）
- **未コミット**: Phase 7（main への統合）の前にコミットが必要（df3fa96 には修正前の #15 が含まれる）
- **公開後の改善候補**: 今後の migration で関数を新規作成する場合は、PUBLIC に加えて anon からも明示的に剥奪する。本番のデフォルト権限そのものは変更しない（今回の方針）

### BUG-03: QR 口コミの投稿者の誤紐づけ → 修正済み・本番反映済み（f58ebc9）・完了（2026-12-22）

- **発見**: 2026-12-22 Phase 8 の A-14（本番 SQL Editor・読み取りのみ）。A-8b（登録済み施主 buyer01 のアドレス・Magic Link 方式）の口コミの投稿者が、対象営業本人の sales01 になっていた
- **原因**: QR 画面の Magic Link 経路が、ブラウザに残っている既存のセッションを、認証したメールとの照合なしに投稿者として採用していた。auth-js 2.100.1 は、戻り URL の code を交換できないとき（code verifier がない・リンクが使用済み）、既存のセッションを残す。加えて、QR 経路（API・RPC）に自己口コミの防止がなかった
- **影響範囲**: QR 口コミの Magic Link 経路（登録済みのアドレス）だけ。OTP 経路と、ログイン済みの口コミの経路（submit-authenticated）は影響なし。IP による紐づけは無効化されたまま（本番で確認済み）
- **修正**（DB の変更・権限の追加なし）:
  - `src/lib/reviewEmailAuth.ts`（新規）: アクセストークンの amr から、メール認証の時刻を取り出す処理と、画面用の送信記録
  - `src/app/review/[token]/page.tsx`: Magic Link の戻り時に、送信記録・メールの一致・送信後のメール認証を確認する。送信前と投稿後のログアウトは、そのブラウザだけ（scope: local）。認証済みのメールアドレスを表示する。初期化は QR トークンごとに1回だけ実行する（開発モードで effect が2回実行され、正常な認証がエラー画面で上書きされた問題の修正を含む）
  - `src/app/api/review/submit-email-verified/route.ts`: 検証済みトークンの amr（24時間以内のメール認証）を確認する。expected_email と照合する（409）。自己口コミを拒否する（403。対象営業のユーザー ID・ログイン用メール・会社メール。既存の service_role による参照を、この目的に限って使う。2026-12-22 承認）
- **dev 検証**: V-1〜V-8 すべて PASS（2026-12-22）。詳細は [phase8-smoke-test.md](./phase8-smoke-test.md) の BUG-03 の節
- **本番反映**: migration は不要。commit → push（ユーザー）→ Vercel デプロイ → 本番での再テスト P-1〜P-4（テスト用の営業 sales01 の QR だけを使う）。ロールバックは Vercel の Instant Rollback（DB の作業は不要）
- **本番反映の結果（2026-12-22）**: commit f58ebc9 を push（ユーザー）、Vercel Production / main / Ready（ビルド12秒）。本番での再テスト P-1（buyer01 の Magic Link で投稿）・P-2（別のブラウザでは拒否・営業のログインを維持）・P-3（本人の投稿を拒否）は PASS。P-4（本番 DB の確認）が PASS したら完了とする
- **完了（2026-12-22）**: P-4（本番 DB の確認）PASS。P-1 の口コミ 1956feba-d30c-4afb-bcbe-49c1ecaa7ea8 が buyer01 に紐づき、同意記録 1件・メールハッシュが整合。P-2・P-3 による追加の投稿なし。テスト営業は pending のまま公開ビューに含まれない
- **本番のテストデータ**: 2026-12-23 削除完了（旧 A-8b の口コミを含む。C-2 全項目 PASS）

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

## 12. 公開前セキュリティ追加対応（2026-12-21）

本番 DB migration（全17ファイル）の完了後に、残っていた2件の懸念を本番の読み取り専用 SQL で確認した。

### 12-1. buyer_style_averages → 公開の妨げにならない（公開後に改善）

- 本番の実測: 通常のビュー（relkind=v・reloptions null）・参照元は contract_reviews だけ・is_updatable / is_insertable_into ともに NO・ルール0件・トリガー0件・承認済みで review_styles が NULL でない口コミを営業ごとに集計・0行
- 判定: anon / authenticated の `arwdDxtm` のうち、書き込み系（INSERT / UPDATE / DELETE / TRUNCATE）はビューが更新不可のため実際には使えない。TRIGGER / REFERENCES / MAINTAIN は DDL が必要で、PostgREST からは実行できない。読み取りは参照元の RLS を迂回するが、0行で、contract_reviews への新規投稿経路もない
- 対応: 現行コードでは使っていないため、権限の剥奪を公開後の改善事項として TODO.md に記録した

### 12-2. Storage のプロフィール画像 → 公開前の修正が必須

- 本番の実測: profile-images バケットは public=false・公開バケット0件・storage.objects の RLS 有効・オブジェクト0件・`storage_buyer_can_read_profile_image` に営業状態の判定なし（ACL は postgres / authenticated / service_role）
- 本番のポリシー（6件）: `Public read profile images`（SELECT・public・条件は bucket_id = 'profile-images' のみ）、`Salesperson delete own image`、`Salesperson update own image`、`Salesperson upload own image`、`profile_images_buyer_unlocked_select`、`profile_images_own_all`
- **問題**: `Public read profile images` が PERMISSIVE で存在するため、匿名ユーザーを含む全員が、バケット内のオブジェクトの一覧取得と署名付き URL の発行をできる。20261126000000 の購入者限定の制御が実質的に無効になっていた。本番のオブジェクトは0件のため、実際の漏えいはない。ただし、営業が画像をアップロードした時点で公開されてしまうため、一般公開前の修正が必須
- **画像取得の経路**（旧コード dff3e2d・新コード df3fa96 で共通）: ブラウザでの `createSignedUrl` / `createSignedUrls`（有効期限300秒）だけ。`getPublicUrl` やオブジェクトの一覧取得は使っていない。safe view の profile_image_url は NULL 固定。購入者は RPC（P1-9 で状態判定済み）で画像パスを受け取る。営業本人は `{user_id}/avatar.jpg` へ upsert で保存する
- **修正**: 追加 migration `supabase/migrations/20261221000000_restrict_profile_image_access.sql`（未コミット・dev 検証完了・本番未適用）
  1. `DROP POLICY IF EXISTS "Public read profile images" ON storage.objects`
  2. `storage_buyer_can_read_profile_image` に `sp.status = 'active' AND sp.affiliation_status = 'affiliated'` を追加（CREATE OR REPLACE。ACL・所有者は引き継ぐ）
  3. 前提確認（バケットが存在して private であること・関数があること）と、自己検証（ポリシーが削除されていること・profile-images を読み取れるポリシーが予定の2件だけで、authenticated 限定であること・関数の判定条件・anon 実行不可）。失敗時は例外で全体を取り消す
  - 変更しないもの: 営業本人向けのポリシー（`profile_images_own_all`・`Salesperson upload/update/delete own image`）・バケット設定・既存のオブジェクト・その他のポリシー
  - is_visible = false の営業も、購入済み施主は閲覧できる（P1-9 と同じ仕様）
  - 旧コード・新コードとも影響を受けない（署名付き URL は、購入済み施主・営業本人の権限で引き続き発行できる）。このため Phase 7 の前後どちらでも適用できる
- **既存の署名付き URL**: 有効期限は全経路で300秒。本番のオブジェクトは0件で、これまでに発行された有効な署名付き URL はない → 現時点で対応は不要。営業の状態が変わった後も、発行済みの URL は最長5分間有効のまま残る（取り消しはできない）。この点は許容する
- **dev 検証**: `docs/launch-prep/profile-image-access-verification.sql`
  - [A] 構造確認（適用前・適用後）
  - [B] 動的検証 S-01〜S-11（匿名ユーザー・未購入者・購入済み施主・is_visible=false・非 active・無所属・営業本人（active / 非 active）・他の営業の画像・バケット全体）。テストデータは最後の例外で全体を取り消す。合格条件は FAIL=0
- **dev 検証結果（2026-12-21・4工程すべて PASS）**:
  1. 適用前の構造確認: bucket_public=false・fn_status_check=false・fn_exec は anon false / authenticated true / service_role false・読み取りポリシーは予定の2件だけ・購入記録0件・画像オブジェクト1件。dev にはもともと `Public read profile images` がない
  2. BEGIN〜COMMIT で適用し、正常終了（自己検証を通過）
  3. 適用後の構造確認: fn_status_check=true。そのほかの権限・ポリシー・件数は適用前と一致
  4. 動的検証: `PROFILE IMAGE TEST RESULTS [TOTAL=11 PASS=11 FAIL=0 SKIP=0]`（最後の P0001 は、結果の表示とテストデータの取り消しのための意図的な例外）
  - 注: dev には対象のポリシーがないため、`DROP POLICY` が実際に効くのは本番だけ。本番では、適用後の確認でポリシーが消えたことを確かめる
- **本番適用手順**（ユーザーの承認の後）:
  1. 事前確認: 本番の状態は 2026-12-21 の読み取り専用確認で取得済みのため、再実行しない（ユーザー判断）。比較の基準として使う事前の値: bucket public=false・公開バケット0件・ポリシー6件（`Public read profile images` を含む）・関数に状態判定なし・関数 ACL は postgres / authenticated / service_role・画像オブジェクト0件・購入記録0件（P5-05）
  2. `BEGIN;` ＋ migration 全文 ＋ `COMMIT;`
  3. 適用後の確認: `docs/launch-prep/profile-image-access-verification.sql` の [A] を実行する（期待値は下記）
  4. 本番では動的検証 [B] を実行しない（テストデータの書き込みを避けるため。dev の結果で代える）
- **本番の適用後の期待値**:
  - bucket_public=false
  - policies は5件: `Salesperson delete own image` / `Salesperson update own image` / `Salesperson upload own image`（cmd・roles は適用前のまま・reads_profile_images=false）、`profile_images_buyer_unlocked_select`（SELECT・{authenticated}・reads=true）、`profile_images_own_all`（ALL・{authenticated}・reads=true）。`Public read profile images` はない
  - fn_status_check=true
  - fn_exec: anon=false / authenticated=true / service_role=true（本番の既存 ACL による。dev では false で、環境による差）
  - fn_acl: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`（適用前と同じ。並び順の違いは問題ない）
  - profile_image_objects=0・unlocked_profiles=0
- **停止条件**: migration の実行時にエラーが出る（前提確認・自己検証の例外、またはポリシー削除の権限エラー → ROLLBACK し、再実行しない）・適用後の確認が期待値と違う（ポリシー数が5件でない・Salesperson の3件のいずれかが消えたか変わった・ACL が変わった・件数が変わった・バケットが public）。いずれも報告し、復元・修正は承認を得てから行う
- **有料開示の再開条件に追加**: TODO.md の「UNLOCK_PAUSED → false」の条件に、この migration の本番適用を追加した
- **本番適用完了（2026-12-21・PASS）**: BEGIN〜COMMIT で正常終了。適用後の構造確認はすべて期待値どおりだった（§3 本番適用記録の #18 を参照）。これにより、本番 DB で匿名ユーザー・未購入者はプロフィール画像を一覧取得・取得できず、購入済み施主は active かつ affiliated の営業の画像だけを取得できる

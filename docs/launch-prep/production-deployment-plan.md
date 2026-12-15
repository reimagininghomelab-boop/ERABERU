# 本番反映計画

**作成日**: 2026-12-15
**目標**: 12/20までに公開可能な状態

---

## 1. 本番反映の前提条件

- [ ] dev統合検証SQL（dev-integration-verification.sql）の全項目PASS
- [ ] テストデータクリーンアップ完了
- [ ] P1-10-3-3 STEP6 最終報告完了
- [ ] 全未コミットファイルのコミット

## 2. コミット対象ファイル

### コードファイル（P1-10 + P1-9 + P1-12 一括コミット）

| ファイル | 変更内容 |
|---|---|
| `src/app/salesperson/register/page.tsx` | ブランド選択UI・FC区分・法人絞り込み・メール分離入力 |
| `src/app/salesperson/dashboard/page.tsx` | 会社情報設定タブ |
| `src/app/salesperson/[id]/page.tsx` | 口コミブランドラベル表示 |
| `src/app/salesperson/company-email/verify/page.tsx` | 会社メール確認ページ改修 |
| `src/app/admin/page.tsx` | 管理画面改修 |
| `src/app/review/[token]/page.tsx` | QR口コミ ブランド選択UI |
| `src/app/review/write/[salesperson_id]/page.tsx` | 認証済み口コミ ブランド選択UI |
| `src/app/api/salesperson/register-profile/route.ts` | ブランドバリデーション・所属ロジック |
| `src/app/api/salesperson/signup/route.ts` | signup改修 |
| `src/app/api/salesperson/company-email/send/route.ts` | 会社メール送信改修 |
| `src/app/api/review/submit-authenticated/route.ts` | ブランドパラメータ中継 |
| `src/app/api/review/submit-email-verified/route.ts` | ブランドパラメータ中継 |
| `src/app/api/salesperson/company-settings/route.ts` | 新規: 会社情報設定API |
| `src/lib/affiliationLogic.ts` | 新規: 所属ロジック（純粋関数） |
| `src/lib/affiliationLogic.server.ts` | 新規: 所属ロジック（サーバー側） |
| `src/lib/companyEmailVerification.ts` | 会社メール確認ロジック改修 |
| `supabase/functions/create-checkout-session/index.ts` | コメント更新（UNLOCK_PAUSED=true維持） |

### migration ファイル（本番 SQL Editor で適用）

| # | ファイル | 内容 | 依存 |
|---|---|---|---|
| 1 | `20261208100000_p1_10_companies_extend.sql` | companies 列追加・カラム権限 | なし |
| 2 | `20261208100100_p1_10_brands_table.sql` | brands テーブル作成 | なし |
| 3 | `20261208100200_p1_10_company_brands_table.sql` | company_brands テーブル作成 | #1, #2 |
| 4 | `20261208100300_p1_10_company_licenses_table.sql` | company_licenses テーブル作成 | #1 |
| 5 | `20261208100400_p1_10_salesperson_brand.sql` | salesperson_profiles brand列追加 | #2 |
| 6 | `20261208200000_p1_10_insert_companies.sql` | 会社マスタデータ（70社） | #1 |
| 7 | `20261208200100_p1_10_insert_brands.sql` | ブランドマスタ（20件） | #2 |
| 8 | `20261208200200_p1_10_insert_company_brands.sql` | 会社-ブランド関係（76件） | #3, #6, #7 |
| 9 | `20261208200300_p1_10_insert_company_licenses.sql` | 建設業許可（65件） | #4, #6 |
| 10 | `20261209000000_p1_10_3_3_auth_brand_check.sql` | 企業認証のブランド検証 | #5 |
| 11 | `20261210000000_p1_10_3_3_affiliation_status_fc_type.sql` | 所属状態・FC区分・VIEW更新 | #10 |
| 12 | `20261210000100_p1_10_3_3_affiliation_log.sql` | 所属変更記録 | #11 |
| 13 | `20261212000000_p1_10_3_3_department_affiliation_check.sql` | 無所属department制約 | #11 |
| 14 | `20261215000000_p1_9_unlock_status_check.sql` | 有料開示の営業状態チェック | #11 |
| 15 | `20261216000000_p1_12_review_brand_snapshot.sql` | 口コミブランドスナップショット | #2 |

### 本番に適用しないもの

- dev専用seedデータ（テスト営業・テスト口コミ）：本番には投入しない
- テスト用のstatus変更：dev限定

## 3. 本番反映手順

### Phase 1: バックアップ

1. Supabase Dashboard → Database → Backups で最新のバックアップ時刻を確認
2. 手動バックアップ（Point-in-Time Recovery が有効な場合は不要）

### Phase 2: DDL migration（#1〜#5, #10〜#13）

SQL Editor で以下を**1つずつ**実行する。各ファイルの冒頭コメントに適用後の確認クエリがある。

**実行順序**:
1. `20261208100000` — companies 拡張
2. `20261208100100` — brands テーブル
3. `20261208100200` — company_brands テーブル
4. `20261208100300` — company_licenses テーブル
5. `20261208100400` — salesperson_brand（salesperson_profiles に brand_id 追加）
6. `20261209000000` — confirm_company_email のブランド検証
7. `20261210000000` + `20261210000100` — **1回で実行**（BEGIN; ① ② COMMIT; でまとめる）
8. `20261212000000` — department 制約

**注意**: #7 は safe_salesperson_profiles の WHERE 句に `affiliation_status = 'affiliated'` を追加する。既存のactive営業は全員 affiliated（DEFAULT）のため、公開中の営業が消えることはない。

### Phase 3: マスタデータ投入（#6〜#9）

SQL Editor で以下を実行:
1. `20261208200000` — 会社データ（既存20社の更新 + 新規52社）
2. `20261208200100` — ブランドデータ（20件 INSERT）
3. `20261208200200` — 会社-ブランド関係（76件 INSERT）
4. `20261208200300` — 建設業許可（65件 INSERT）

**既存データへの影響**: 既存の companies 行は UPDATE（company_key, legal_name 等の追加列を設定）。id, name, domains は変更しない。

### Phase 4: P1-9 セキュリティ修正（#14）

SQL Editor で実行:
- `20261215000000` — RPC + RLS にステータスチェック追加

**影響**: active + affiliated 以外の営業の開示情報が購入済み施主にも返らなくなる。現時点で該当する営業がいなければ影響なし。

### Phase 5: P1-12 口コミブランド（#15）

SQL Editor で実行:
- `20261216000000` — anonymous_reviews に8列追加 + RPC再作成

**影響**: 既存口コミの新列は全てNULL。RPCのDROP+CREATEがあるため、一瞬だけ関数が存在しない時間がある。口コミ投稿中のリクエストは失敗する可能性がある（深夜帯推奨）。

### Phase 6: コードデプロイ（Vercel）

1. ユーザーが git push で Vercel 自動デプロイ
2. デプロイ後、コードが新しいRPC引数（P1-12の9引数・13引数版）を使うようになる
3. **停止フラグ3件はtrueのまま**（コード内定数。解除は別工程）

### Phase 7: 本番検証

- safe_salesperson_profiles の表示件数が変わっていないこと
- 管理画面で営業一覧が表示されること
- 営業ダッシュボードが動作すること
- QR口コミ投稿が動作すること（テスト営業で。本番テスト後に口コミ削除）
- Stripe Checkout が停止フラグにより 503 を返すこと

## 4. サービス停止・口コミ受付不能の最小化

- **DDL migration**: ALTER TABLE はテーブルロック。dev 7件・本番も同等の小規模のため短時間
- **RPC DROP+CREATE**: 関数が一瞬存在しない。口コミ投稿は失敗する可能性。**深夜帯推奨**
- **Vercel デプロイ**: ゼロダウンタイム（Vercel のアトミックデプロイ）
- **推奨**: migration を全て適用 → 即座に Vercel デプロイ。同一セッションで完了させる

## 5. ロールバック手順

- DDL migration 各ファイルにロールバック手順がコメントで記載されている
- Vercel: 前バージョンへのインスタントロールバック（Dashboard → Deployments）
- 最悪ケース: Supabase の Point-in-Time Recovery で migration 適用前に戻す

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

### 停止フラグ解除条件

| フラグ | 解除条件 | 箇所 |
|---|---|---|
| UNLOCK_PAUSED | P1-9本番反映 + 決済E2E PASS | `src/app/salesperson/[id]/page.tsx` L22 + Edge Function L10 |
| OFFERS_PAUSED | Stripe決済E2E + 相談機能確認（公開後でも可） | `src/app/salesperson/[id]/page.tsx` L19 + `src/app/api/offers/create/route.ts` L9 |
| AI_INTRO_PAUSED | 本番データ確認 + AI生成テスト（graceful degradation済み） | `src/app/admin/page.tsx` L11 + 3つのAPI route + `src/app/salesperson/dashboard/page.tsx` L15 |

### 解除の優先度

1. **UNLOCK_PAUSED** — 有料化の前提。P1-9本番反映直後に解除可能
2. **AI_INTRO_PAUSED** — 有料化に必須ではない。口コミデータがあれば解除
3. **OFFERS_PAUSED** — 相談機能。有料化に必須ではない。公開後に解除可能

---

## 7. テストデータクリーンアップ

### dev のテストデータ

P1-10〜P1-12の検証で作成したテストデータは、**統合検証完了まで維持**する。
統合検証完了後、以下を整理:

- テスト営業プロフィール: 検証用に作成したもの → 削除対象を一覧化してユーザー承認後に削除
- テスト口コミ: 検証用に投稿したもの → 同上
- テスト auth ユーザー: 検証用に作成したもの → 同上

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

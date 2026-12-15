# 公開準備フェーズ1 レポート

作成日: 2026-12-15

---

## 1. 統合検証結果

### コード側検証（実施済み）

| 検証項目 | 結果 | 備考 |
|---------|------|------|
| RPC引数整合性（submit系2本） | OK | 名前付きパラメータ + DEFAULT。ブランドなし呼び出しも互換 |
| get_salesperson_by_qr_token 戻り値 | OK | P1-12で brand_id, brand_name 追加。QR画面で正しく使用 |
| get_review_target_brand RPC | OK | 認証済み口コミ画面で正しく呼び出し |
| brands/company_brands SELECT | OK | カラムレベルGRANT。管理列(notes等)は除外 |
| companies カラムレベルGRANT | OK | P1-10でテーブルレベル→カラムレベルに縮小。admin_note等除外 |
| company_licenses カラムレベルGRANT | OK | 管理列除外 |
| 停止フラグ一貫性（3フラグ×8箇所） | OK | 全箇所 true |
| Edge Function互換性 | OK | コメント変更のみ。VIEW変更はDB側で自動反映 |
| admin画面 affiliation_status | OK | SELECT列に追加済み |
| service_role使用箇所の認証チェック | OK | company-settings, register-profile, submit-email-verified すべてユーザー認証+認可チェックあり |

### dev SQL検証（ユーザー実施待ち）

`docs/launch-prep/dev-integration-verification.sql` に18クエリ（S-01〜S-18）を作成済み。
主な検証対象:
- VIEW定義（affiliation_status条件含む）
- カラム漏洩チェック（全新規テーブル）
- RPC EXECUTE権限
- RLS ポリシー
- CHECK制約
- 既存データとの整合性

---

## 2. 重大な残存問題

**重大な問題は発見されなかった。**

注意事項（非ブロッカー）:
- P1-12 migration 中にRPC DROP→CREATE の空白時間あり（数秒）。メンテナンス時間帯推奨
- P1-6 未検証項目（OTP期限切れ・既存ユーザーMagic Link）は P1-14 として公開後対応に分類済み

---

## 3. 修正したファイル（本フェーズで新規作成）

| ファイル | 内容 |
|---------|------|
| `docs/launch-prep/dev-integration-verification.sql` | dev SQL検証18クエリ |
| `docs/launch-prep/production-deployment-plan.md` | 本番反映計画 |
| `docs/launch-prep/pre-launch-report.md` | 本レポート |

※ 既存コードへの変更なし。未コミット変更は維持。

---

## 4. 公開後への移管事項

| ID | 内容 | 優先度 |
|----|------|--------|
| P1-14-1 | QR口コミ OTP統一（新規/既存で同じ認証方式） | C |
| P1-14-2 | セッション有効性チェック（投稿前にJWT期限確認） | C |
| P1-14-3 | 再認証時の入力内容保持 | C |
| P1-14-4 | 認証有効期限の案内表示改善 | C |
| P1-6残り | OTP期限切れUX・superseded duplicate挙動 | C |
| email_hash RLS | anonymous_reviews SELECT権限をview/RPC経由に限定 | B（公開後） |

---

## 5. 本番反映手順

詳細: `docs/launch-prep/production-deployment-plan.md`

### 概要（7フェーズ、推定30-45分）

1. **バックアップ** — Supabase Dashboard からスナップショット
2. **P1-10 DDL** — 4テーブル作成 + カラム追加（migrations 5本）
3. **P1-10 データ投入 + 制約/トリガー** — INSERT 4本 + RPC/トリガー4本
4. **P1-9 適用** — is_salesperson_viewable_by_buyer + RPC/RLS更新
5. **P1-12 適用** — anonymous_reviews 8列 + RPC DROP/CREATE
6. **Vercel デプロイ** — git push → 自動ビルド・デプロイ
7. **本番確認** — VIEW/RPC/RLS/停止フラグの動作確認

### migration一覧（15本、適用順）

```
# Phase 2: P1-10 DDL
20261208100000_p1_10_companies_extend.sql
20261208100100_p1_10_brands_table.sql
20261208100200_p1_10_company_brands_table.sql
20261208100300_p1_10_company_licenses_table.sql
20261208100400_p1_10_salesperson_brand.sql

# Phase 3: P1-10 データ + 制約
20261208200000_p1_10_insert_companies.sql
20261208200100_p1_10_insert_brands.sql
20261208200200_p1_10_insert_company_brands.sql
20261208200300_p1_10_insert_company_licenses.sql
20261209000000_p1_10_3_3_auth_brand_check.sql
20261210000000_p1_10_3_3_affiliation_status_fc_type.sql
20261210000100_p1_10_3_3_affiliation_log.sql
20261212000000_p1_10_3_3_department_affiliation_check.sql

# Phase 4: P1-9
20261215000000_p1_9_unlock_status_check.sql

# Phase 5: P1-12
20261216000000_p1_12_review_brand_snapshot.sql
```

### サービス影響

- Phase 2-5（DB migration）: フロントエンドへの影響なし（新テーブル/カラム追加が主）
- Phase 5（P1-12 RPC DROP/CREATE）: 口コミ投稿が数秒失敗する可能性あり
- Phase 6（Vercel deploy）: 数十秒のビルド中は旧コードが稼働。旧コード→新DB は互換（DEFAULT値）
- 停止フラグにより決済・AI紹介文は影響なし

---

## 6. ユーザーによる必要最小限の操作

### 本番反映前

1. **dev SQL検証を実行** — `docs/launch-prep/dev-integration-verification.sql` の S-01〜S-18 を dev SQL Editor で実行し、期待値と照合
2. **結果を共有** — FAIL があれば報告（修正対応）

### 本番反映時

3. **Supabase本番スナップショット取得** — Dashboard → Database → Backups
4. **migration 15本を本番 SQL Editor で順番に実行** — 各ファイルの自己検証 DO ブロックが PASS を確認
5. **git push** — 未コミット変更を commit → push（Vercel 自動デプロイ）
6. **本番動作確認** — 一覧ページ表示・QRページ表示・管理画面の営業一覧

### 停止フラグ解除（段階的）

7. **UNLOCK_PAUSED = false** — Stripe テスト決済で確認後
8. **OFFERS_PAUSED = false** — 決済フロー安定確認後
9. **AI_INTRO_PAUSED = false** — OpenAI API キー・レート確認後

---

## 7. 独立コードレビュー推奨箇所

| ファイル | 理由 |
|---------|------|
| `src/app/api/salesperson/company-settings/route.ts` | 新規489行。service_role使用。楽観ロック・所属変更ロジック |
| `supabase/migrations/20261210000000_p1_10_3_3_affiliation_status_fc_type.sql` | safe_salesperson_profiles VIEW再定義・トリガー更新 |
| `supabase/migrations/20261215000000_p1_9_unlock_status_check.sql` | SECURITY DEFINER RPC更新・RLSポリシー更新 |
| `supabase/migrations/20261216000000_p1_12_review_brand_snapshot.sql` | RPC DROP/CREATE 3本・CHECK制約 |
| `src/app/api/salesperson/register-profile/route.ts` | service_role使用。P1-10ブランド検証追加 |

---

## テストデータクリーンアップ対象

本番反映前に dev で確認、本番では不要:

| 対象 | 内容 | 優先度 |
|------|------|--------|
| テスト営業プロフィール | 開発用に作成した架空営業 | 本番反映後に確認 |
| テスト口コミ | anonymous_reviews のテストデータ | 本番反映後に確認 |
| テスト決済記録 | unlocked_profiles のテスト行 | Stripe live切替前に確認 |
| company_email_verifications | 開発用トークン | 有効期限切れで自然消滅 |

※ 本番DBにはテストデータは存在しない前提（過去の開発はdev環境で実施）。
※ 本番にテスト営業が残っている場合は、管理画面から status を確認して対応。

---

## 決済準備チェックリスト

| # | 項目 | 状態 |
|---|------|------|
| 1 | UNLOCK_PAUSED = true（全箇所） | ✅ 確認済み |
| 2 | Stripe price ID（`price_1TJaCs2NjGKceYcpO5dp3nS2`） | 要確認（テスト/本番） |
| 3 | Edge Function `create-checkout-session` | デプロイ済み（コメント変更のみ） |
| 4 | Webhook `stripe-webhook-eraberu` | 既存稼働中 |
| 5 | safe_salesperson_profiles で salesperson_id 存在チェック | ✅ コード確認済み |
| 6 | テスト決済（4242カード） | UNLOCK_PAUSED 解除後に実施 |
| 7 | Stripe live mode 切替 | 決済テスト成功後 |
| 8 | UNLOCK_PAUSED = false 反映 | テスト決済成功後に commit → push |

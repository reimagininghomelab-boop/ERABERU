# P1-12 口コミデータ基盤強化 — 実装報告

## 実装内容

口コミ投稿時に営業の所属スナップショットを自動記録し、施主が家づくり当時の住宅ブランドを選択・確認できるようにした。

### 確定 DB カラム構成

`anonymous_reviews` に 8 列追加（2グループ）:

| 列名 | 型 | グループ | 用途 |
|---|---|---|---|
| `snapshot_company_id` | uuid | スナップショット | 投稿時の法人ID |
| `snapshot_company_name` | text | スナップショット | 投稿時の法人名 |
| `snapshot_brand_id` | uuid | スナップショット | 投稿時のブランドID |
| `snapshot_brand_name` | text | スナップショット | 投稿時のブランド名 |
| `snapshot_affiliation_status` | text | スナップショット | 投稿時の所属状況 |
| `review_brand_id` | uuid | 施主確認 | 施主選択ブランドID（brandsテーブル） |
| `review_brand_name` | text | 施主確認 | 表示用ブランド名（確定時点の名前） |
| `review_brand_status` | text | 施主確認 | `confirmed` / `other` / `unknown` / NULL(レガシー) |

CHECK 制約:
- `snapshot_affiliation_status`: NULL or `affiliated` / `unaffiliated`
- `review_brand_status`: NULL or `confirmed` / `other` / `unknown`
- 整合性: `confirmed`→brand_name必須、`other`→brand_id=NULL+brand_name必須、`unknown`→制約なし

カラムレベル権限:
- `review_brand_name`, `review_brand_status` → authenticated に SELECT 許可
- スナップショット列 → 追加権限なし（内部参照用）

### 変更ファイル

**Migration SQL:**
- `supabase/migrations/20261216000000_p1_12_review_brand_snapshot.sql` — 新規作成

**RPC 変更（migration 内）:**
- `get_salesperson_by_qr_token` — DROP + CREATE: brand_id, brand_name を戻り値に追加
- `get_review_target_brand` — 新規作成: 認証済み口コミ画面用ブランド取得
- `submit_email_verified_review` — DROP 6引数 + CREATE 9引数: ブランド3パラメータ追加、スナップショット自動記録
- `submit_authenticated_review` — DROP 10引数 + CREATE 13引数: ブランド3パラメータ追加、スナップショット自動記録

**フロントエンド:**
- `src/app/review/[token]/page.tsx` — ブランド選択UI追加（QR口コミ）
- `src/app/review/write/[salesperson_id]/page.tsx` — ブランド選択UI追加（認証済み口コミ）
- `src/app/salesperson/[id]/page.tsx` — 口コミ表示にブランドラベル追加

**API:**
- `src/app/api/review/submit-email-verified/route.ts` — ブランドパラメータ中継
- `src/app/api/review/submit-authenticated/route.ts` — ブランドパラメータ中継

### 自動検証結果

- **tsc --noEmit**: エラーなし（PASS）
- **ESLint**: 新規エラーなし（既存の `no-explicit-any` / `exhaustive-deps` のみ）
- **migration 自己検証**: DO ブロック内で 8列・3制約・4関数・6権限チェックを実行（ASSERT）

### 重大な残存問題

なし。

## dev 適用用 SQL

`supabase/migrations/20261216000000_p1_12_review_brand_snapshot.sql` の全内容を dev SQL Editor で実行する。

末尾の DO ブロック（自己検証）が `P1-12 migration self-verification: ALL PASSED` を返せば成功。

適用後、`docs/p1-12/verification.sql` の V-01〜V-08 を dev SQL Editor で実行して追加検証する。

## 必要最小限のユーザー操作

1. dev SQL Editor で migration SQL を実行
2. dev SQL Editor で verification.sql を実行（V-01〜V-08）
3. `npm run dev` でブラウザ確認:
   - QR口コミ投稿画面（`/review/[token]`）でブランド選択UIが表示されること
   - 認証済み口コミ投稿画面（`/review/write/[salesperson_id]`）でブランド選択UIが表示されること
   - 口コミ詳細表示（`/salesperson/[id]`）でブランドラベルが表示されること
4. コミット（ユーザー判断）

## 公開後への移管事項

- **P1-11 本格的な所属履歴管理**: 退職・転職時の所属履歴テーブル、口コミの所属情報の自動紐付け
- **既存口コミのブランド補完**: 既存口コミは全8列NULL。運用で必要に応じて個別対応
- **スナップショット列の活用**: 管理画面での参照、所属変更追跡への活用
- **brand_id の FK 制約**: 現時点では FK なし（brands テーブルからの削除を考慮）。公開後に要検討

## 本番 migration の適用順序

1. P1-10 関連 migration（brands テーブル・companies 拡張等）が先に適用されていること
2. P1-9 migration（`20261215000000_p1_9_unlock_status_check.sql`）
3. **P1-12 migration**（`20261216000000_p1_12_review_brand_snapshot.sql`）
4. Vercel deploy（コード変更の反映）

P1-12 migration は brands テーブルの存在を前提とする（LEFT JOIN）。P1-10 より先に適用するとエラーになる。

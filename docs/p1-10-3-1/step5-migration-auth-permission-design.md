# STEP5：migration・認証・権限設計

P1-10-3-1 の migration 戦略・認証への影響・権限変更設計・P1-10-3-3 認証ロジック設計。
作成日: 2026-12-08（修正版）。実装なし。

---

## 1. migration 適用戦略

### 適用順序

```
Phase 1: DDL（テーブル構造）
  20261208100000_p1_10_companies_extend.sql    — companies に承認済み10列 + company_key
  20261208100100_p1_10_brands_table.sql        — brands テーブル作成
  20261208100200_p1_10_company_brands_table.sql — company_brands テーブル作成
  20261208100300_p1_10_company_licenses_table.sql — company_licenses テーブル作成
  20261208100400_p1_10_salesperson_brand.sql    — salesperson_profiles に brand_id/application_brand_name

Phase 2: データ反映（STEP4成果物）
  20261208200000_p1_10_insert_companies.sql    — 既存20社更新 + 新規52社INSERT
  20261208200100_p1_10_insert_brands.sql       — brands 20件 INSERT
  20261208200200_p1_10_insert_company_brands.sql — company_brands 78件 INSERT
  20261208200300_p1_10_insert_company_licenses.sql — company_licenses 65件 INSERT
```

### 適用環境

| 環境 | 適用方法 | 注意 |
|---|---|---|
| dev | ユーザーが dev SQL Editor で手動適用 | Phase 1 → Phase 2 の順で各ファイルを順番に実行 |
| 本番 | ユーザーが本番 SQL Editor で手動適用 | dev での検証後。同順 |

**Supabase CLI による適用は禁止**（CLAUDE.md: CLI による DB 操作は行わない）。

---

## 2. DDL の安全性確認

### `companies` 列追加 + カラムレベル GRANT

- `ALTER TABLE ... ADD COLUMN` は既存行・既存処理に影響しない
- `company_key` は `UNIQUE`（NOT NULL なし）: 既存行は NULL のまま。Phase 2 でデータ投入
- **カラムレベル GRANT の移行**: 既存のテーブルレベル SELECT を REVOKE し、公開12列にカラムレベル GRANT を再付与
  - 既存 API の `select('id, name, domains')` は公開列のみ → 互換性維持
  - `select('*')` を使っている箇所がないことを確認済み（register/page.tsx, register-profile/route.ts）
  - `verification_source_url`, `admin_note` は anon/authenticated から読めなくなる

### 新規テーブル作成

- 新規テーブルはダウンタイムなしで追加可能
- FK は既存テーブルへの参照のみ（`companies.id`, `brands.id`）
- RLS を有効化してからデータ投入する
- テーブルレベル SELECT は付与しない（カラムレベルで制御）

### `salesperson_profiles` 列追加

- `brand_id` FK → `brands.id`: brands テーブルが先に存在する必要あり（100100 の後に 100400 を適用）
- `application_brand_name` text: 制約なし
- 既存トリガー・RLS・VIEW への影響なし

---

## 3. 認証への影響（既存 RPC の変更なし）

### `confirm_company_email` RPC

変更なし。`companies.domains text[]` の照合ロジックはそのまま。
カラムレベル GRANT は `domains` を公開列に含めているため、RPC の内部クエリに影響しない（SECURITY INVOKER + service_role EXECUTE）。

### 営業登録画面（`/salesperson/register`）

`companies` テーブルへの SELECT クエリが既存（`id, name, domains`）のまま。
これらは全てカラムレベル GRANT の公開列に含まれるため、既存動作に変更なし。
**本タスクではフロントエンド改修は行わない。**

---

## 4. P1-10-3-3 認証ロジック設計

P1-10-3-3（フロントエンド・API 実装）で実装する認証ロジックの設計を以下に明示する。
本タスク（P1-10-3-1）では DB 構造・データの準備のみ行い、認証ロジックの実装は行わない。

### 4.1 ブランドの登録受付可否

| 判定 | 条件 | 備考 |
|---|---|---|
| 受付可 | `brands` テーブルに存在する | 20ブランド（B001〜B020） |
| 未登録ブランド申請 | `brands` テーブルに存在しない | `application_brand_name` に保存。管理者確認待ち（`status = 'pending'`） |

**将来的な拡張**: `brands` テーブルに `is_accepting_registration boolean DEFAULT true` 列を追加し、受付停止中のブランドを制御可能にする（本タスクでは追加しない）。

### 4.2 法人とブランドの関係

`company_brands` テーブルで管理。

| `relationship_type` | 意味 | 例 |
|---|---|---|
| `operator` | ブランド運営元（本部） | 株式会社一条工務店 × 一条工務店 |
| `direct` | 運営元が直接販売 | タマホーム株式会社 × タマホーム |
| `sales_company` | 地域販売会社 | 北海道セキスイハイム × セキスイハイム |
| `group` | グループ会社 | 積水ハウスリフォーム × 積水ハウス |
| `franchise` | FC加盟店 | 株式会社アローズ × ユニバーサルホーム |

**登録フローでの利用**:
1. 施主がブランドを選択
2. 選択したブランドに紐づく会社一覧を `company_brands` から取得
3. 施主が具体的な会社（法人・販売会社）を選択
4. 選択できる会社は `company_brands.company_id` × `company_brands.brand_id` の組み合わせで制限

### 4.3 自動認証対象可否

**自動認証の条件**:
- 選択した会社が `companies.domains` に1つ以上のドメインを持っている
- 営業マンが入力した会社メールのドメイン部分が `companies.domains` のいずれかと完全一致する

**自動認証不可のケース**:
- 選択した会社に `domains` が設定されていない（S-key会社の多くが該当）
- 入力されたメールのドメインが `domains` のいずれとも一致しない
- → 管理者確認待ち（`status = 'pending'`、`is_verified = false`）

### 4.4 選択法人のドメイン完全一致

`confirm_company_email` RPC は以下のロジックで照合する（変更なし）:

```sql
SELECT to_jsonb(c.domains) INTO v_domains
FROM public.companies c WHERE c.id = v_company_id;
-- ...
v_domains ? split_part(v_email, '@', 2)
```

- `?` 演算子による完全一致: `abc.co.jp` と `sub.abc.co.jp` は別ドメイン
- ワイルドカード・後方一致は行わない
- サブドメインは独立したドメインとして `domains` 配列に個別登録

**認証候補ドメイン**:
- 調査原本 `company_domains` シートで `suitability = 'suitable'` かつ `recommended_action IN ('keep', 'add')` の51エントリ
- ユニークドメイン数: 約22（複数会社が同一ドメインを共有するケースあり）

### 4.5 メール受信確認と所属認証の分離

| 概念 | カラム | 意味 |
|---|---|---|
| メール受信確認 | `company_email_verified_at` | OTP でメールを受信できることを確認した日時 |
| 所属認証 | `is_verified` | 管理者またはシステムが所属を認証した状態 |

**フロー**:
1. 営業マンが会社メールを入力
2. `confirm_company_email` RPC でドメイン照合 → 一致すれば OTP 送信
3. OTP 検証成功 → `company_email_verified_at` を設定（メール受信確認完了）
4. ドメインが `companies.domains` と一致していれば `is_verified = true`（所属認証完了）
5. `safe_salesperson_profiles` VIEW では `is_verified AND company_email_verified_at IS NOT NULL` の両方が true の場合のみ `is_verified = true` として表示

**分離の意義**:
- メール受信確認: メールアドレスの実在性と受信可能性の証明
- 所属認証: そのメールドメインが会社のドメインとして登録されていることの確認
- 未登録ドメインの場合: メール受信確認は可能だが、所属認証は管理者の手動対応が必要

### 4.6 未登録申請の管理者確認

以下のケースでは `status = 'pending'` のまま管理者確認待ちとなる:

| ケース | 保存先 | 管理者の対応 |
|---|---|---|
| 未登録ブランド | `application_brand_name` | ブランドの実在確認 → `brands` に追加 → `brand_id` を設定 |
| 未登録会社 | `application_company_name` | 会社の実在確認 → `companies` に追加 → `company_id` を設定 |
| ドメイン不一致 | `application_email` | ドメインの正当性確認 → `companies.domains` に追加 → 再認証 |
| ドメイン未設定会社 | `company_id` は設定済み | 会社のドメイン調査 → `companies.domains` に追加 → 再認証 |

---

## 5. 権限変更設計

### 方針

1. 新規テーブルへのテーブルレベル SELECT は付与しない
2. 管理者専用列（`admin_note`, `verification_source_url`, `notes` 等）は一般ユーザーから取得不可
3. 既存 API との互換性を維持する

### カラムレベル GRANT 一覧

#### `companies`（既存テーブル — 権限変更あり）

```sql
REVOKE SELECT ON public.companies FROM anon, authenticated;
GRANT SELECT (
  id, name, domains, company_key, legal_name, corporate_number,
  postal_code, headquarters_address, website_url,
  verification_status, verified_at, updated_at
) ON public.companies TO anon, authenticated;
```

管理者専用: `verification_source_url`, `admin_note`

#### `brands`（新規テーブル）

```sql
GRANT SELECT (
  id, brand_key, name, brand_website_url, operator_legal_name,
  business_model, direct_sales, franchise_sales, group_company_sales,
  created_at
) ON public.brands TO anon, authenticated;
```

管理者専用: `notes`

#### `company_brands`（新規テーブル）

```sql
GRANT SELECT (
  id, company_id, brand_id, relationship_type, sales_area, created_at
) ON public.company_brands TO anon, authenticated;
```

管理者専用: `source_url`, `checked_at`, `notes`

#### `company_licenses`（新規テーブル）

```sql
GRANT SELECT (
  id, company_id, license_type, license_number, issuing_authority,
  office_name, license_classification, expires_on,
  verification_status, verified_at, created_at
) ON public.company_licenses TO anon, authenticated;
```

管理者専用: `verification_source_url`, `admin_note`

---

## 6. 既存 migration への影響チェック

| migration | 影響 |
|---|---|
| `20261021064226` (INSERT禁止・会社情報保護トリガー) | `companies` への列追加は影響しない |
| `20261105000000` (会社メール確認) | `companies.domains` の型・ロジック変更なし → 影響なし |
| `20261119000000` (safe_view更新) | VIEW は `companies.name` のみ参照 → 影響なし |
| その他 | `salesperson_profiles` への brand_id/application_brand_name 追加はトリガー対象外 → 影響なし |

---

## 7. ロールバック手順

各 migration ファイルにロールバック SQL を記載（コメント形式）。

**DDL ロールバック（逆順で適用）**:
1. `salesperson_profiles` 追加列: `DROP COLUMN brand_id, application_brand_name`
2. 新規テーブル: `DROP TABLE company_licenses, company_brands, brands`（FK 依存順）
3. `companies` カラムレベル GRANT → テーブルレベル GRANT に復元: `GRANT SELECT ON public.companies TO anon, authenticated;`
4. `companies` 追加列: `DROP COLUMN company_key, legal_name, ...`

**データ ロールバック**:
- Phase 2 の INSERT をロールバックする場合は、FK の逆順（company_brands/company_licenses → brands → companies の UPDATE/DELETE）で実行

# STEP2：DB物理設計（B案）

P1-10-3-1 の確定設計。P1-10-2 で承認済みの B案に基づく。
作成日: 2026-12-08（修正版）。

---

## 設計方針（確定）

- `company_domains` テーブルは作らない（B案）
- 既存の `companies.domains text[]` による照合ロジック（`confirm_company_email`）は変更しない
- `companies` テーブルに承認済み10項目を追加する
- 新規テーブル `brands`・`company_brands`・`company_licenses` を追加する
- 新規テーブルへの一律 SELECT 付与は行わない。公開列と管理者専用列をカラムレベルで区別する
- `salesperson_profiles` にはブランド関連列を追加し、既存カラムの再利用を優先する

---

## 1. `companies` テーブル拡張（承認済み10項目 + 正規化キー1項目）

既存列（`id`, `name`, `domains`）はそのまま。

### 承認済み追加項目（10列）

| 追加列 | 型 | NULL | DEFAULT | 備考 |
|---|---|---|---|---|
| `legal_name` | `text` | NULL許可 | — | 正式法人名称（例: 株式会社一条工務店） |
| `corporate_number` | `text` UNIQUE | NULL許可 | — | 法人番号（13桁）。同名別法人との区別に使用 |
| `postal_code` | `text` | NULL許可 | — | 本社郵便番号 |
| `headquarters_address` | `text` | NULL許可 | — | 本社所在地 |
| `website_url` | `text` | NULL許可 | — | 公式サイトURL |
| `verification_status` | `text` CHECK | NOT NULL | `'unverified'` | `'verified'` / `'needs_review'` / `'unverified'` |
| `verified_at` | `date` | NULL許可 | — | 法人情報の確認日 |
| `verification_source_url` | `text` | NULL許可 | — | 確認元URL **（管理者専用）** |
| `admin_note` | `text` | NULL許可 | — | 管理者メモ **（管理者専用）** |
| `updated_at` | `timestamptz` | NOT NULL | `now()` | 更新日時 |

### 追加項目（1列）: `company_key`

| 追加列 | 型 | NULL | 備考 |
|---|---|---|---|
| `company_key` | `text` UNIQUE | NULL許可 | 正規化識別キー（R001〜R020, S001〜S052） |

**必要性の根拠:**

- 調査原本JSON（7シート・516行）は `research_id` / `company_key` を唯一の横断参照キーとして使用している
- UUIDは各テーブルのPKだがデータ投入時に動的生成されるため、投入前のシート間マッピングに使えない
- `company_key` があれば、会社名の揺れ（商号変更・表記違い）に依存せず再現可能なデータ投入が可能
- S-key会社（販売会社52社）は `companies` シートに存在せず `company_brands` シートの `company_key` でのみ識別される

**カラムレベル権限:**

| 区分 | 対象列 |
|---|---|
| 公開（anon/authenticated SELECT可） | `id`, `name`, `domains`, `company_key`, `legal_name`, `corporate_number`, `postal_code`, `headquarters_address`, `website_url`, `verification_status`, `verified_at`, `updated_at` |
| 管理者専用（service_role のみ） | `verification_source_url`, `admin_note` |

**既存API互換性:**
- `register/page.tsx`: `supabase.from('companies').select('id, name, domains')` → 公開列のみのため互換性維持
- `register-profile/route.ts`: service_role で実行するため制約なし
- `confirm_company_email` RPC: SECURITY INVOKER + service_role EXECUTE のため制約なし

**実装方法:**
- 既存のテーブルレベル SELECT を REVOKE
- 公開列にのみカラムレベル GRANT SELECT を付与

---

## 2. `brands` テーブル（新規作成）

調査原本の `brands` シート（20行）に基づく。

| 列 | 型 | NULL | 備考 |
|---|---|---|---|
| `id` | `uuid` PK | NOT NULL | `DEFAULT gen_random_uuid()` |
| `brand_key` | `text` UNIQUE | NOT NULL | ブランド識別キー（B001〜B020） |
| `name` | `text` | NOT NULL | ブランド名（例: アイフルホーム） |
| `brand_website_url` | `text` | NULL許可 | ブランド公式サイトURL |
| `operator_legal_name` | `text` | NULL許可 | 運営法人名称（参考情報） |
| `business_model` | `text` CHECK | NULL許可 | `'direct'` / `'franchise'` / `'mixed'` / `'group_sales'` |
| `direct_sales` | `text` CHECK | NULL許可 | 直販の有無: `'yes'` / `'no'` / `'unknown'` |
| `franchise_sales` | `text` CHECK | NULL許可 | FC販売の有無: `'yes'` / `'no'` / `'unknown'` |
| `group_company_sales` | `text` CHECK | NULL許可 | グループ会社販売の有無: `'yes'` / `'no'` / `'unknown'` |
| `notes` | `text` | NULL許可 | 管理者メモ **（管理者専用）** |
| `created_at` | `timestamptz` | NOT NULL | `DEFAULT now()` |

**カラムレベル権限:**

| 区分 | 対象列 |
|---|---|
| 公開 | `id`, `brand_key`, `name`, `brand_website_url`, `operator_legal_name`, `business_model`, `direct_sales`, `franchise_sales`, `group_company_sales`, `created_at` |
| 管理者専用 | `notes` |

---

## 3. `company_brands` テーブル（新規作成）

会社とブランドの多対多関係。同一会社・同一ブランドでも `relationship_type` が異なれば別レコード。
調査原本の `company_brands` シート（78行）に基づく。

| 列 | 型 | NULL | 備考 |
|---|---|---|---|
| `id` | `uuid` PK | NOT NULL | `DEFAULT gen_random_uuid()` |
| `company_id` | `uuid` FK → `companies.id` | NOT NULL | |
| `brand_id` | `uuid` FK → `brands.id` | NOT NULL | |
| `relationship_type` | `text` CHECK | NOT NULL | `'operator'` / `'sales_company'` / `'group'` / `'direct'` / `'franchise'` |
| `sales_area` | `text` | NULL許可 | 担当エリア（例: 北海道） |
| `source_url` | `text` | NULL許可 | 確認元URL **（管理者専用）** |
| `checked_at` | `date` | NULL許可 | 確認日 **（管理者専用）** |
| `notes` | `text` | NULL許可 | 管理者メモ **（管理者専用）** |
| `created_at` | `timestamptz` | NOT NULL | `DEFAULT now()` |

**UNIQUE制約:** `(company_id, brand_id, relationship_type)`

**カラムレベル権限:**

| 区分 | 対象列 |
|---|---|
| 公開 | `id`, `company_id`, `brand_id`, `relationship_type`, `sales_area`, `created_at` |
| 管理者専用 | `source_url`, `checked_at`, `notes` |

---

## 4. `company_licenses` テーブル（新規作成）

調査原本の `company_licenses` シート（65行）に基づく。

| 列 | 型 | NULL | 備考 |
|---|---|---|---|
| `id` | `uuid` PK | NOT NULL | `DEFAULT gen_random_uuid()` |
| `company_id` | `uuid` FK → `companies.id` | NOT NULL | |
| `license_type` | `text` CHECK | NOT NULL | `'construction'` / `'real_estate'` / `'architect_office'` / `'other'` |
| `license_number` | `text` | NULL許可 | 許可番号（例: 国土交通大臣許可(特-4)第18113号） |
| `issuing_authority` | `text` | NULL許可 | 許可権者（例: 国土交通大臣） |
| `office_name` | `text` | NULL許可 | 営業所名 |
| `license_classification` | `text` | NULL許可 | 許可分類（特定/一般等） |
| `expires_on` | `date` | NULL許可 | 有効期限 |
| `verification_status` | `text` CHECK | NOT NULL DEFAULT `'unverified'` | `'verified'` / `'needs_review'` / `'unverified'` |
| `verified_at` | `date` | NULL許可 | 確認日 |
| `verification_source_url` | `text` | NULL許可 | 確認元URL **（管理者専用）** |
| `admin_note` | `text` | NULL許可 | 管理者メモ **（管理者専用）** |
| `created_at` | `timestamptz` | NOT NULL | `DEFAULT now()` |

**カラムレベル権限:**

| 区分 | 対象列 |
|---|---|
| 公開 | `id`, `company_id`, `license_type`, `license_number`, `issuing_authority`, `office_name`, `license_classification`, `expires_on`, `verification_status`, `verified_at`, `created_at` |
| 管理者専用 | `verification_source_url`, `admin_note` |

---

## 5. `salesperson_profiles` 拡張 — 状態マッピング

### 既存カラムの再利用と追加カラム

| 管理対象の情報 | 管理カラム | 新規/既存 | 備考 |
|---|---|---|---|
| 選択ブランド（登録済み） | `brand_id` FK → `brands.id` | **新規** | 登録画面で選択したブランドを参照 |
| 選択ブランド（未登録） | `application_brand_name` | **新規** | 未登録ブランド名。`brand_id` が NULL の場合に使用 |
| 所属法人・販売会社（登録済み） | `company_id` FK → `companies.id` | 既存 | 選択した具体的な法人を参照 |
| 所属法人・販売会社（未登録） | `company_name`, `application_company_name` | 既存 | 未登録時の会社名を保存 |
| FC・地域販売会社の選択状態 | `company_id` → `company_brands.relationship_type` で導出 | 既存 | company_id が指す会社のブランドとの関係種別で判定 |
| 未登録ドメイン | `application_email` | 既存 | ドメイン部分（`@` 以降）から導出 |
| 会社メール受信確認状態 | `company_email_verified_at` | 既存 | NULL = 未確認、非NULL = 確認済み日時 |
| 所属認証状態 | `is_verified` | 既存 | true = 所属認証済み |
| 管理者確認待ち状態 | `status` | 既存 | `'pending'` = 管理者確認待ち |

### 追加列（2列）

| 追加列 | 型 | NULL | 備考 |
|---|---|---|---|
| `brand_id` | `uuid` FK → `brands.id` | NULL許可 | 登録済みブランドの選択。未登録ブランドの場合は NULL |
| `application_brand_name` | `text` | NULL許可 | 未登録ブランド名。`brand_id` が NULL の場合に使用 |

**影響範囲の確認:**
- `safe_salesperson_profiles` VIEW: `SELECT *` を使っていないため影響なし
- 既存トリガー（`block_status_self_approve`, `block_company_self_change`）: brand_id/application_brand_name は監視対象外のため影響なし
- 既存 RLS ポリシー: 列追加は既存ポリシーに影響しない

**`salesperson_key` について:**
P1-10-3-1 の目的（法人マスター設計・データ投入）に `salesperson_key` は不要。将来必要になった場合に別タスクで追加する。

---

## 6. 権限設計

### 方針

1. 新規テーブルへの一律 SELECT 付与は行わない
2. 管理者専用列（`admin_note`, `verification_source_url`, `notes` 等）は一般ユーザーから取得不可
3. 既存 API との互換性を維持する

### 実装方法: カラムレベル GRANT

PostgreSQL のカラムレベル権限を使用し、テーブルレベル SELECT は付与しない。

**companies（既存テーブル）:**
```sql
REVOKE SELECT ON public.companies FROM anon, authenticated;
GRANT SELECT (
  id, name, domains, company_key, legal_name, corporate_number,
  postal_code, headquarters_address, website_url,
  verification_status, verified_at, updated_at
) ON public.companies TO anon, authenticated;
```

**brands / company_brands / company_licenses（新規テーブル）:**
- テーブルレベル SELECT は付与しない
- 公開列にのみカラムレベル GRANT SELECT を付与
- INSERT / UPDATE / DELETE は service_role のみ
- RLS を有効化し、SELECT ポリシーを設定

### 権限一覧

| テーブル | anon/authenticated | service_role |
|---|---|---|
| `companies` | SELECT（公開12列のみ） | ALL |
| `brands` | SELECT（公開10列のみ） | ALL |
| `company_brands` | SELECT（公開6列のみ） | ALL |
| `company_licenses` | SELECT（公開11列のみ） | ALL |

---

## 7. 既存 `confirm_company_email` RPC への影響

`companies.domains text[]` の仕様・照合ロジックは変更しない。
新規列の追加はこの関数に影響しない。

---

## 8. 既存 `safe_salesperson_profiles` VIEW への影響

`salesperson_profiles` への列追加（`brand_id`, `application_brand_name`）は VIEW の定義に影響しない（`SELECT *` を使っていないため）。

---

## 9. migration ファイル構成

### Phase 1: DDL（テーブル構造）

| ファイル名 | 内容 |
|---|---|
| `20261208100000_p1_10_companies_extend.sql` | `companies` に承認済み10列 + company_key 追加、カラムレベル GRANT |
| `20261208100100_p1_10_brands_table.sql` | `brands` テーブル作成・RLS・カラムレベル GRANT |
| `20261208100200_p1_10_company_brands_table.sql` | `company_brands` テーブル作成・RLS・カラムレベル GRANT |
| `20261208100300_p1_10_company_licenses_table.sql` | `company_licenses` テーブル作成・RLS・カラムレベル GRANT |
| `20261208100400_p1_10_salesperson_brand.sql` | `salesperson_profiles` に `brand_id` / `application_brand_name` 追加 |

### Phase 2: データ投入（STEP4成果物から生成）

| ファイル名 | 内容 |
|---|---|
| `20261208200000_p1_10_insert_companies.sql` | `companies` データ反映（既存20社の列更新 + 新規52社INSERT） |
| `20261208200100_p1_10_insert_brands.sql` | `brands` 20件 INSERT |
| `20261208200200_p1_10_insert_company_brands.sql` | `company_brands` 78件 INSERT |
| `20261208200300_p1_10_insert_company_licenses.sql` | `company_licenses` 65件 INSERT |

**適用順:** DDL（100000番台）→ データ（200000番台）の順に適用する。

---

## 10. データ件数見込み

| テーブル | 既存行 | 更新 | 新規INSERT | 適用後合計 |
|---|---|---|---|---|
| `companies` | 20 | 20（列値更新） | 50（S-key販売会社） | 70（住宅会社）＋検証用1 |
| `brands` | 0 | — | 20 | 20 |
| `company_brands` | 0 | — | 76 | 76 |
| `company_licenses` | 0 | — | 65 | 65 |

**確定値補足（2026-12-08 dev検証確定）:**
- 住宅会社は70件（R-key 20件 + S-key 50件）。S021・S046は未登録のため52ではなく50。
- company_brands は76件（法人ブランドユニークペア70、複数relationship_typeで6ペア2行）。
- 本番環境では検証用会社（company_key IS NULL）は存在しない。dev固有のseedのため。
- dev合計72（旧記載）は誤り。住宅会社70 + 検証用1 = 71が正しい。

**S-key会社の補足:**
- S-key会社（S001〜S050）は `company_brands` シートに出現する販売会社・FC・グループ会社
- `companies` シートには存在しないため、`legal_name` 以外の法人情報（`corporate_number`, `postal_code` 等）は NULL
- `verification_status` は `'unverified'` となる

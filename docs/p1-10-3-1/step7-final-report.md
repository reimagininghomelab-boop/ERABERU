# STEP7：最終レポート（P1-10-3-1）

作成日: 2026-12-08（修正版 v3）

---

## 完了状況

| STEP | 内容 | 状況 |
|---|---|---|
| STEP1 | 既存DB構造・依存関係の確認 | 完了 |
| STEP2 | DB物理設計（B案） | 完了（承認済み10項目に基づく） |
| STEP3 | エンティティID正規化対応表生成 | 完了（70社 + 20ブランド） |
| STEP4 | DB反映用データ生成 | 完了（7ファイル出力） |
| STEP5 | migration・認証・権限設計 | 完了（P1-10-3-3認証ロジック設計含む） |
| STEP6 | migration SQL・検証 SQL 作成 | 完了（DDL 5件 + INSERT 4件 + 検証 2件） |
| STEP7 | 最終レポート | 本ドキュメント |

---

## 最終集計

### 法人

| 項目 | 件数 | 備考 |
|---|---|---|
| 既存法人維持件数 | 20件 | R001-R020 / companies UPDATE |
| 新規法人追加件数 | 50件 | S001-S052 うちS021/S046除外後 |
| **合計法人数** | **70件** | |

### ブランド・関係

| 項目 | 件数 | 備考 |
|---|---|---|
| ブランド件数 | 20件 | B001-B020 |
| 法人ブランドのユニークペア数 | 70件 | (company_key, brand_key)のユニーク数 |
| **法人ブランド関係レコード件数** | **76件** | 同一ペアで異なるrelationship_typeを含む |

### 許可免許・ドメイン

| 項目 | 件数 | 備考 |
|---|---|---|
| 許可免許件数 | 65件 | company_licenses INSERT |
| 認証候補ユニークドメイン件数 | **22件** | suitability=suitable & keep/add |
| 法人別ドメイン割り当て総エントリ数 | **49件** | 47社分（複数ドメイン割り当て含む） |
| ドメイン保有既存法人（R-key） | **16社** | 17件（R007が2ドメイン） |
| ドメイン保有新規法人（S-key） | **31社** | 32件（S016が2ドメイン） |
| ドメインなし法人数 | **23社** | 70 - 47 = 23 |
| ブランド別認証対応数 | **18/20** | 認証ドメインなし: B001(アイフルホーム), B004(クレバリーホーム) |

### 除外・保留

| company_key | 法人名 | 理由 | 処理 |
|---|---|---|---|
| S021 | トヨタホーム販売会社グループ（共同採用） | 独立法人ではない（共同採用の便宜上の呼称） | companies/company_brands/domainsから除外。調査原本には記録あり |
| S046 | 運営法人名未特定（ワークホームズ系店舗グループ） | 法人特定不可 | companies/company_brands/domainsから除外（保留）。調査原本には記録あり |

**ブランド名表記揺れ修正**:

| 調査原本の表記 | 正規化後 | 対象 |
|---|---|---|
| 住友不動産（注文住宅） | 住友不動産の注文住宅（B013） | S015 / group エントリ |

変換スクリプト（step3-4-generate-data.js の `BRAND_NAME_NORMALIZE`）で処理。調査原本JSONは変更していない。

### 整合性

| チェック項目 | 結果 |
|---|---|
| company_key 重複 | なし（OK） |
| corporate_number 重複 | なし（OK） |
| company_brands FK（company_key） | 未解決なし（OK） |
| company_brands FK（brand_key） | 未解決なし（OK） |
| company_brands エラー | 0件（S015表記揺れ修正済み） |
| company_licenses エラー | 0件 |

---

## P1-10-3-2 段階での認証動作への影響

P1-10-3-2 では **既存 `confirm_company_email` RPC は変更しない**。
Phase 2（データ投入）後の認証動作は以下のとおり。

### 自動認証可能な会社

`companies.domains` に1つ以上のドメインが設定された47社が対象。
新規追加のS-key会社のうちドメイン設定あり（31社）は、Phase 2 適用後から自動認証が可能になる。

### 既存データへの影響

R-key会社20社はPhase 2 でdomainsが上書きされる（`UPDATE ... SET domains = ARRAY[...]`）。
- R002〜R020の18社: 既存と同等か追加ドメインが設定される
- R001（アイフルホーム）: 空配列 `{}` に更新 — lifull-hm.co.jp は承認済み仕様で除外
- R004（クレバリーホーム）: 空配列 `{}` に更新 — cleverlyhome.com は unsuitable のため除外

**既存営業への影響**: companiesのdomainsが変わっても、既存営業の `company_email_verified_at` や `is_verified` は変更されない（UPDATE対象外）。認証済み状態はそのまま維持される。

**ドメインなし会社の登録中営業**: Phase 2 以前から `company_email_verified_at = NULL` かつ `status = 'pending'` のまま管理者確認待ちになっている可能性がある（既存動作どおり）。

### 法人マスター登録と自動認証の区別

- S-key会社50社の companies テーブルへの登録は、**法人情報の管理**が目的
- ドメインが設定されていない法人（21社）は、会社メール受信確認後に管理者確認へ進む既存フローで処理される
- 自動認証（confirm_company_email でドメイン一致）とは別の経路であり、登録＝自動認証許可ではない

---

## 生成ファイル一覧

### migration SQL（`supabase/migrations/`）

#### Phase 1: DDL（新規・変更あり）

| ファイル | 内容 | 変更種別 |
|---|---|---|
| `20261208100000_p1_10_companies_extend.sql` | companies 11列追加 + カラムレベル GRANT | 修正版 |
| `20261208100100_p1_10_brands_table.sql` | brands テーブル作成 | 修正版 |
| `20261208100200_p1_10_company_brands_table.sql` | company_brands テーブル作成 | 修正版 |
| `20261208100300_p1_10_company_licenses_table.sql` | company_licenses テーブル作成 | 修正版 |
| `20261208100400_p1_10_salesperson_brand.sql` | salesperson_profiles に brand_id/application_brand_name | 新規（旧 salesperson_key.sql を置換） |

#### Phase 2: データ（新規・再生成）

| ファイル | 内容 | 件数 |
|---|---|---|
| `20261208200000_p1_10_insert_companies.sql` | companies: 20 UPDATE + 50 INSERT | 70社 |
| `20261208200100_p1_10_insert_brands.sql` | brands INSERT | 20件 |
| `20261208200200_p1_10_insert_company_brands.sql` | company_brands INSERT | 76件 |
| `20261208200300_p1_10_insert_company_licenses.sql` | company_licenses INSERT | 65件 |

**削除したファイル**: `20261208100400_p1_10_salesperson_key.sql`（salesperson_key は今回の目的に不要のため削除）

### 設計ドキュメント（`docs/p1-10-3-1/`）

| ファイル | 内容 | 変更 |
|---|---|---|
| `step1-existing-db-structure.md` | STEP1確認結果 | 変更なし |
| `step2-physical-design.md` | B案の物理設計 | 修正版 |
| `step3-4-generate-data.js` | データ生成スクリプト | 修正版（除外・正規化ロジック追加） |
| `step3-id-normalization.json` | 正規化対応表 | 再生成 |
| `step4-companies-data.json` | companies反映データ | 再生成 |
| `step4-brands-data.json` | brands反映データ | 再生成 |
| `step4-company-brands-data.json` | company_brands反映データ | 再生成 |
| `step4-company-licenses-data.json` | company_licenses反映データ | 再生成 |
| `step4-domains-assignment.json` | ドメイン割り当て（47社49エントリ） | 再生成 |
| `step4-domains-exclusion.json` | ドメイン除外リスト（33件） | 再生成 |
| `step5-migration-auth-permission-design.md` | 適用戦略・認証・権限設計 | 修正版 |
| `step6-generate-insert-sql.js` | INSERT SQL生成スクリプト | 新規 |
| `step6-verify-before-migration.sql` | 適用前検証SQL | 修正版 |
| `step6-verify-after-migration.sql` | 適用後検証SQL（件数更新） | 修正版 |
| `step7-final-report.md` | 本ファイル | 修正版 v2 |

### 既存未コミット変更の維持確認

以下3ファイルは今回の作業で変更していない:
- `src/app/api/salesperson/signup/route.ts`
- `src/app/salesperson/register/page.tsx`
- `TODO.md`

---

## 適用手順

### 適用前

1. `step6-verify-before-migration.sql` を dev SQL Editor で実行し、現状を記録する
   - 特に `SELECT name, domains FROM public.companies WHERE name IN ('アイフルホーム', 'クレバリーホーム');` で既存ドメイン値を確認する

### Phase 1: DDL

2. 以下を **順番に** dev SQL Editor で実行する（brands → company_brands の順でFKを満たす）:
   ```
   20261208100000_p1_10_companies_extend.sql
   20261208100100_p1_10_brands_table.sql
   20261208100200_p1_10_company_brands_table.sql
   20261208100300_p1_10_company_licenses_table.sql
   20261208100400_p1_10_salesperson_brand.sql
   ```
3. `step6-verify-after-migration.sql` の Phase 1 部分を実行し、結果を確認する

### Phase 2: データ

4. 以下を **順番に** dev SQL Editor で実行する（brands → company_brands の順でFKを満たす）:
   ```
   20261208200000_p1_10_insert_companies.sql
   20261208200100_p1_10_insert_brands.sql
   20261208200200_p1_10_insert_company_brands.sql
   20261208200300_p1_10_insert_company_licenses.sql
   ```
5. `step6-verify-after-migration.sql` の Phase 2 部分を実行し、結果を確認する

### 本番適用

6. dev での検証完了後、ユーザーが本番 SQL Editor で同順で適用する

---

## 設計の確定事項（P1-10-2 承認済み）

- `company_domains` テーブルは作らない（B案）
- `companies.domains text[]` による照合ロジック（`confirm_company_email`）は変更しない
- 認証用ドメイン割り当て: `suitability = 'suitable'` かつ `recommended_action IN ('keep', 'add')` の22ユニークドメイン
- ルートドメインとサブドメインは別ドメインとして管理（ワイルドカード・後方一致なし）
- 新規テーブル: `brands`・`company_brands`・`company_licenses`
- 追加列: `companies` に11列（承認済み10 + company_key）、`salesperson_profiles` に2列（brand_id, application_brand_name）
- カラムレベル GRANT で公開/管理者専用を分離

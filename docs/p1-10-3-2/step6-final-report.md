# P1-10-3-2 最終報告書

完了日: 2026-12-08
対象環境: ERABERU-dev（iesvkpkvuylkgqxdikbi）

---

## 1. 作業経緯

### dev環境の事前状態

- companies: 3列（id/name/domains）・検証用会社1社のみ
- branches/company_brands/company_licenses: 未存在
- 既存20住宅会社なし（本番にのみ存在）

### STEP1: 事前調査（step1-dev-preflight.sql）

- dev固有の差異を確認（4列差・21社相当のseed不要）
- 既存営業7件・口コミ7件・検証用会社の確認

### STEP2: dev専用seed投入

- 既存20住宅会社相当（R-key 20件）をdev専用seedで投入
- domainsは空配列、会社名は本番と同一
- 検証用会社・既存営業・口コミは維持

### STEP3: Phase 1 DDL適用（単一トランザクション）

- migration 100000〜100400 を単一BEGINで適用
- companiesへのGRANT残存を確認 → STEP3-1で差分修正
- migration本体（20261208100000）のREVOKE ALLも修正

### STEP4: Phase 2 データ投入（単一トランザクション + COMMIT前検証）

- migration 200000〜200300 をBEGIN/COMMIT + DOブロック13項目検証付きで適用
- DOブロック全項目PASS後COMMIT
- 実行結果: "Success. No rows returned"

### STEP5: 最終検証（全25セクション）

- 修正2回（qr_token_hash列名・pg_policyカラム名等）を経て全25セクション正常実行
- 全セクション期待値一致

---

## 2. 最終検証結果

### DB構造

| テーブル | 列数 |
|---|---|
| companies | 15列（dev固有: created_at） |
| salesperson_profiles | 39列（brand_id/application_brand_name追加後） |
| safe_salesperson_profiles | 14列維持 |
| brands | 11列 |
| company_brands | 9列 |
| company_licenses | 13列 |

### 登録件数

| テーブル | 件数 | 内訳 |
|---|---|---|
| companies | 71 | R-key 20 / S-key 50 / 検証用1 |
| brands | 20 | — |
| company_brands | 76 | ユニークペア70 |
| company_licenses | 65 | — |

### 認証ドメイン

- ユニークドメイン: 22件
- 法人別割り当て: 49件（missing=0 / extra=0 / duplicate=0）
- ドメイン保有法人: 47件 / なし: 23件
- 認証候補対応ブランド: 18/20（B001・B004は未対応）
- 誤割り当て5件: 全件不在
- 除外ドメイン誤登録: 0件

### 整合性

- company_key/brand_key/法人番号重複: 0件
- FK不整合: 0件
- S021/S046: 未登録
- S015-B013: group/sales_company各1件

### 既存データ維持

- 既存20住宅会社UUID: 全件一致
- 営業プロフィール7件: user_id/company_id/is_verified/status/is_visible/QRトークンハッシュ全件一致
- brand_id/application_brand_name: 既存営業全件NULL
- 匿名口コミ7件: ID全件一致
- 契約口コミ: 0件維持

### セキュリティ

- 4テーブルRLS: 有効
- anon/authenticated 不要テーブルレベル権限: なし
- 公開カラムSELECT実効権限: 正常（anon/authenticated両方）
- 管理者専用カラム（admin_note/verification_source_url等）: 不可
- カラム単位書き込み権限残存: 0件（catalog/effective両方）
- confirm_company_email/issue_company_email_verification: anon=false/authenticated=false/service_role=true
- P1-5 QR受付status条件: status IN ('pending', 'active', 'admin_hidden') 維持

---

## 3. 成果物

| ファイル | 内容 |
|---|---|
| `docs/p1-10-3-2/step1-dev-preflight.sql` | 事前環境確認SQL |
| `docs/p1-10-3-2/step2-dev-seed.sql` | R-key 20社seed投入SQL（dev専用） |
| `docs/p1-10-3-2/step3-dev-phase1-apply.sql` | Phase 1 DDL適用SQL |
| `docs/p1-10-3-2/step3-1-dev-grant-fix.sql` | GRANT差分修正SQL |
| `docs/p1-10-3-2/step3-1-dev-grant-verify.sql` | GRANT修正後確認SQL |
| `docs/p1-10-3-2/step4-dev-phase2-apply.sql` | Phase 2 データ投入SQL（COMMIT前検証付き） |
| `docs/p1-10-3-2/step5-dev-final-verify.sql` | 最終検証SQL（25セクション） |
| `supabase/migrations/20261208100000_p1_10_companies_extend.sql` | REVOKE ALL修正済み |

---

## 4. 残存事項

- **本番DBは未反映**（P1-10-4で実施）
- 本番既存domainsの上書き・削除結果は本番反映前に確認する
- devのseedは本番適用対象外
- dev SQL Editor手動適用のためschema_migrationsは未作成。CLI管理へ移行時は整合が必要
- 法人・ブランド・許可免許の全フィールド完全一致検証・アプリ経由動作検証は今回未実施（本番反映前・統合E2Eへ引き継ぎ）

---

## 5. 次工程への申し送り

**P1-10-3-3: 営業登録・認証実装**

実装対象（確定済み仕様より）:
- ブランド選択
- FC加盟店・地域販売会社チェック
- 販売会社選択・未登録会社の直接入力
- 会社メールのドメイン分離入力
- 選択ブランド・法人関係の照合
- 承認済みドメイン完全一致認証
- 未登録ドメインの管理者確認フロー
- メール受信確認と所属認証の分離

注意点:
- 既存営業のbrand_id=NULL。後続実装でNULL許容を維持すること
- 既存営業登録画面（src/app/salesperson/register/page.tsx）の先行改修は維持
- 新認証仕様はまだ未実装

**P1-10-3-4**: 会社管理画面（P1-10-3-3完了後）
**P1-10-4**: 統合E2E・本番DBへのmigration適用

# P1-10-3-3 STEP3-3 実装報告書

作成日: 2026-12-09

---

## 1. 作業開始時のgit状態

ブランチ: `main`（origin/main と同期済み）

未コミットの変更（先行改修、全て維持）:
- `TODO.md` — P1-10 進捗更新
- `src/app/api/salesperson/signup/route.ts` — signupのドメイン分離対応
- `src/app/salesperson/register/page.tsx` — 登録画面のドメイン分離対応
- `docs/p1-10-3-1/`, `docs/p1-10-3-2/`, `docs/p1-10-3-3/` — 設計・検証ドキュメント
- `docs/research/` — 調査資料
- `supabase/migrations/20261208*`, `20261209*` — P1-10 migration SQL

---

## 2. 変更ファイル一覧

| ファイル | 変更種別 | 差分 |
|---|---|---|
| `src/app/api/salesperson/register-profile/route.ts` | 修正 | +142 / -39 |
| `docs/p1-10-3-3/step3-3-report.md` | 新規 | 本レポート |

---

## 3. 実装内容及び指示項目への対応状況

### 3.1 ブランド・法人情報の保存対応（§3）

| # | 指示項目 | 対応 |
|---|---|---|
| 1 | brand_id・application_brand_nameの受け取り・正規化 | ✓ body destructuringに追加。UUID_PATTERNによるバリデーション。trim・empty→null正規化 |
| 2 | 新規INSERT時のブランド情報必須化 | ✓ brand_idもapplication_brand_nameも未指定→400 |
| 3 | ブランドIDと未登録ブランド名の排他性 | ✓ 両方がnon-null→400 |
| 4 | 法人IDと未登録法人名の排他性 | ✓ 入力バリデーション追加（`!isOtherCompany && companyId && applicationCompanyName → 400`）+ isOtherCompanyロジックで保存値の排他設定 |
| 5 | ブランド・法人の実在確認 | ✓ brands/companiesテーブルでSELECT。存在しないID→400 |
| 6 | company_brandsによる関係照合 | ✓ 登録済みブランド+登録済み法人の場合のみcompany_brands照合 |
| 7 | 不正な組み合わせの拒否 | ✓ company_brandsに関係なし→400。未登録申請への自動変換なし |
| 8 | 明示的な未登録申請の許容 | ✓ application_brand_name+登録済みcompany_id許容。未登録法人も許容 |
| 9 | 既存ブランド未設定営業との互換性維持 | ✓ brandFieldsProvided=falseの場合、profileDataにブランド列を含めない |
| 10 | ブランド情報の両方NULL戻し拒否 | ✓ existingHasBrand && brandFieldsProvided && !brandId && !applicationBrandName → 400 |
| 11 | existing取得列へのブランド関連項目追加 | ✓ `brand_id, application_brand_name, application_company_name`追加 |
| 12 | 古いINSERT権限TODOコメント削除 | ✓ 削除済み（INSERT権限は20261021064226で剥奪済み、is_verifiedはトリガーで保護済み） |

### 3.2 新規登録・既存営業の区別（§4）

| 指示項目 | 対応 |
|---|---|
| 新規INSERTではブランド情報必須 | ✓ brandId・applicationBrandNameの両方がnull→400 |
| 既存brand_id=NULL営業へのブランド一律強制なし | ✓ brandFieldsProvided=falseならブランド列をprofileDataに含めず、既存値維持 |
| 既存pending営業の登録再開を妨げない | ✓ ブランド未設定のままでもUPDATE可能 |
| ブランド設定済み営業のブランド消去禁止 | ✓ 上記3.1 #10 |
| リクエスト項目の省略と明示的NULL・空文字の区別 | ✓ `'brand_id' in body`で省略を検知。省略時は既存値維持 |
| 既存営業の一律再認証禁止 | ✓ affiliationChanged判定で実質変更のみリセット |
| 既存認可条件の維持 | ✓ `.eq('status', 'pending')`条件、service_role限定、user.idのみ使用 |

### 3.3 所属情報変更時の認証状態リセット（§5）

| 指示項目 | 対応 |
|---|---|
| 認証対象5項目の特定 | ✓ application_email, company_id, brand_id, application_company_name, application_brand_name |
| 正規化後の比較 | ✓ email: trim+toLowerCase、text: trim、UUID: as-is。empty→null統一 |
| 実質変更時のみリセット | ✓ affiliationChanged判定 |
| 正規化後同一ならリセットしない | ✓ |
| 一般項目のみの変更でもリセットしない | ✓ 5項目以外の変更ではaffiliationChanged=false |
| 同一UPDATEで実施 | ✓ updatePayloadにcompany_email_verified_at=null, is_verified=false含む |
| DBトリガーによるトークン失効の維持 | ✓ invalidate_tokens_on_affiliation_changeトリガーが同一トランザクション内で処理 |
| API側の重複トークン失効の整理 | ✓ 削除。DBトリガーが原子的に処理するため不要（STEP3-1報告§5で確認済み） |

### 3.4 同時実行時の整合性（§6）

| 競合シナリオ | 対応方法 |
|---|---|
| プロフィール取得後にメール認証が確定 | `.eq('status', 'pending')`: 認証でactive化→0行→409 |
| 並行プロフィール保存 | 全UPDATE: affiliationChangedに関わらずWHERE句に取得時の所属5項目値を追加。先行更新で値が変わった場合→0行→409 |
| 所属変更と会社メール認証の並行実行 | ロック順序（営業行→トークン行）が一致。confirm側はFOR UPDATEで営業行ロック→直列化 |
| 所属変更とトークン発行の並行実行 | DBトリガー（invalidate_tokens_on_affiliation_change）が5項目いずれの変更でもトークンを失効。confirm側のv_current_email比較はemail変更後のトークン流用の補助チェック（emailのみ変更・他所属項目未変更の場合に有効） |
| 所属変更後pendingのままメール認証が完了する場合 | company_email_verified_atが設定された後に所属変更→API側でnullにリセット+トリガーがトークン失効。confirm_company_emailは現在のDB上の所属情報で自動認証を再判定するため不整合なし |

**条件付きUPDATEの詳細:**

全UPDATE（affiliationChangedの有無に関わらず）に取得時の5項目値をWHERE句として追加:
- NULL値: `.is('column', null)` → `column IS NULL`
- 非NULL値: `.eq('column', value)` → `column = value`
- 0行時: 409レスポンス（全ケース統一メッセージ）

---

## 4. 新規登録・既存営業の処理分岐

```
新規（existing = null）:
  ブランド情報必須チェック → profileDataにbrand_id/application_brand_name設定
  → INSERT (status='pending', is_verified=false)

既存（existing.id あり）:
  ブランド消去チェック → 5項目変更検知 → 条件付きUPDATE
  → .eq('status', 'pending') + 所属変更時は旧値WHERE追加
```

| 条件 | 処理 |
|---|---|
| 新規 + ブランドあり | INSERT成功 → pending |
| 新規 + ブランドなし | 400（ブランド必須） |
| 既存レガシー（brand=null） + ブランド未送信 | UPDATE成功（ブランド列変更なし） |
| 既存レガシー + ブランド送信 | UPDATE成功（ブランド列設定） |
| 既存ブランド設定済み + ブランド変更 | UPDATE成功（所属変更→認証リセット） |
| 既存ブランド設定済み + ブランド消去 | 400（消去禁止） |
| 既存active/suspended/rejected | 409（pending以外は更新不可） |

---

## 5. ブランド・法人組み合わせ別の処理結果

| ブランド | 法人 | company_brands | 結果 |
|---|---|---|---|
| 登録済みID | 登録済みID | 関係あり | ✓ 保存成功 |
| 登録済みID | 登録済みID | 関係なし | 400: 組み合わせ未登録 |
| 登録済みID | 未登録（__other__） | — | ✓ 保存成功（company_brands照合スキップ） |
| 未登録ブランド名 | 登録済みID | — | ✓ 保存成功（未登録ブランド+登録済み法人許容） |
| 未登録ブランド名 | 未登録法人名 | — | ✓ 保存成功 |
| 登録済みID + 未登録名 | — | — | 400: 排他性違反 |
| 存在しないID | — | — | 400: ブランド未発見 |
| — | 存在しないID | — | 400: 会社未発見（既存ロジック） |
| 登録済みID | 有効な未登録法人名（同時指定） | — | 400: 法人IDと未登録法人名は同時指定不可 |
| なし（INSERT） | — | — | 400: ブランド必須 |
| なし（UPDATE既存レガシー） | — | — | ✓ 保存成功（既存値維持） |

---

## 6. 認証対象5項目の変更判定及びリセット処理

| 項目 | 正規化方法 | 比較方式 |
|---|---|---|
| application_email | trim + toLowerCase + empty→null | 文字列比較 |
| company_id | null統一 | UUID文字列比較 |
| brand_id | null統一 | UUID文字列比較 |
| application_company_name | trim + empty→null | 文字列比較 |
| application_brand_name | trim + empty→null | 文字列比較 |

**ブランド未送信時の判定:**
- `brandFieldsProvided = false` の場合、newBrandId/newAppBrandName は既存値を使用
- 結果: ブランド列は「変更なし」と判定 → リセットしない

**リセット内容（affiliationChanged = true）:**
- `company_email_verified_at = null`
- `is_verified = false`
- DBトリガーが同一トランザクション内で未使用トークンを失効

---

## 7. 同時実行時の整合性確保方法

### 条件付きUPDATE（楽観的並行制御）

全UPDATE（affiliationChangedの有無に関わらず）にWHERE句として取得時の5項目値を追加。これにより、affiliationChanged=falseと判定したリクエストが並行してaffiliationChanged=trueで変更された所属情報を上書きすることを防ぐ:

```sql
UPDATE salesperson_profiles SET ...
WHERE id = $id
  AND user_id = $uid
  AND status = 'pending'
  AND application_email IS [NOT DISTINCT FROM] $old_email
  AND company_id IS [NOT DISTINCT FROM] $old_company_id
  AND brand_id IS [NOT DISTINCT FROM] $old_brand_id
  AND application_company_name IS [NOT DISTINCT FROM] $old_app_company_name
  AND application_brand_name IS [NOT DISTINCT FROM] $old_app_brand_name
```

Supabase PostgREST経由のため、NULL値は `.is('column', null)`、非NULL値は `.eq('column', value)` で指定。

### 更新0件時の処理

- 全ケース（affiliationChangedの有無に関わらず）: 「所属情報または状態が変更された可能性があります。ページを再読み込みして再度お試しください」409
- 0件の原因: status=pendingでなくなった（active化・suspend等）か、所属5項目が並行更新で変わったか。両方を包括するメッセージに統一

### ロック順序の一貫性

```
API: salesperson_profiles UPDATE → AFTER UPDATE トリガー → company_email_verifications UPDATE
confirm: salesperson_profiles FOR UPDATE → company_email_verifications UPDATE
```

両経路とも「営業の行 → トークン行」の順序で一貫。デッドロックなし。

---

## 8. トークン自動失効トリガーとの連携

| 項目 | 説明 |
|---|---|
| トリガー名 | `invalidate_tokens_on_affiliation_change` |
| 発火条件 | salesperson_profiles のUPDATEで5項目のいずれかが IS DISTINCT FROM で変更 |
| 動作 | 同一トランザクション内で company_email_verifications の未使用トークンを失効 |
| API側の対応 | 旧・冗長なトークン失効コードを削除。トリガーが原子的に処理するため不要 |

**削除したAPI側コード（旧L240-250）:**
```typescript
// 以下を削除:
await admin.from('company_email_verifications')
  .update({ invalidated_at: new Date().toISOString() })
  .eq('salesperson_id', existing.id)
  .is('used_at', null).is('invalidated_at', null)
```

**削除理由:**
- DBトリガーが同一トランザクション内で処理するため、API側のトークン失効は冗長
- API側は別トランザクション（UPDATE後の別クエリ）で実行されるため、原子性が弱い
- トリガーの方がロック順序の一貫性を保証する
- STEP3-2で16件全テストPASS済み（F3-1: 所属変更でトークン自動失効確認）

---

## 9. 実施したテスト及び結果

### 実行したテスト

| テスト | 結果 |
|---|---|
| TypeScript型チェック (`tsc --noEmit`) | ✓ エラーなし |
| ESLint (`eslint route.ts`) | ✓ エラーなし |

### コード上の確認（実行なし・コードレビュー）

| 確認項目 | 結果 | 備考 |
|---|---|---|
| 新規登録・正当なブランド法人関係 | ✓ | brandId+companyId→company_brands照合→INSERT |
| 新規登録・ブランド未指定 | ✓ | 400レスポンス確認 |
| ブランドIDと未登録ブランド名の同時指定 | ✓ | 排他性チェックで400 |
| 法人IDと未登録法人名の排他性 | ✓ | 入力バリデーション追加（companyId && applicationCompanyName → 400）+ isOtherCompanyロジック |
| 存在しないブランドID・法人ID | ✓ | brands/companies SELECT→maybeSingle→400 |
| 不正なブランド法人関係 | ✓ | company_brands照合→400 |
| 未登録ブランド＋登録済み法人 | ✓ | company_brands照合スキップ→保存成功 |
| 未登録法人申請 | ✓ | isOtherCompany→companyId=null→保存成功 |
| 既存レガシー営業の登録再開 | ✓ | brandFieldsProvided=false→ブランド列変更なし |
| ブランド設定済み営業のブランド消去拒否 | ✓ | existingHasBrand && 両方null→400 |
| 認証対象5項目の変更検知 | ✓ | 各項目の正規化と比較ロジック確認 |
| 正規化後同一の場合 | ✓ | trim/toLowerCase後に比較→affiliationChanged=false |
| 一般プロフィール項目のみの変更 | ✓ | 5項目以外→affiliationChanged=false→リセットなし |
| 認証状態リセットとトークン自動失効 | ✓ | updatePayload含むcompany_email_verified_at=null→トリガー発火 |
| 条件付きUPDATE・NULL扱い | ✓ | `.is()`/`.eq()`の使い分け確認 |
| 競合時0件のレスポンス | ✓ | 全UPDATE条件付きWHERE→0行→409（affiliationChanged問わず統一メッセージ）|

### 未実行の確認項目（STEP5のE2E検証で実施）

- 実DB接続での新規INSERT/UPDATE動作
- dev環境での全シナリオ通し検証
- 登録画面（STEP4）からのE2Eフロー
- 並行リクエストの実動作テスト
- Supabaseクエリビルダーの`.is()`/`.eq()`によるWHERE句の実SQL出力確認

---

## 10. 未検証事項・残存リスク

| 項目 | リスク | 対応方針 |
|---|---|---|
| Supabase PostgREST `.is()` + `.eq()` 混在WHERE句 | 条件の生成が期待通りか実DBで未検証 | STEP5 E2E検証で確認 |
| `let updateQuery` 再代入のTypeScript型互換性 | tscは通過したが、Supabase型定義のバージョンに依存 | ランタイムで問題があればSTEP5で検出 |
| 既存テスト基盤 | プロジェクトにAPIテストスイートが存在しない | STEP5のE2Eで代替 |
| STEP4登録画面未実装 | 現行画面からはbrand_id/application_brand_nameが送信されない | 新規登録は400（ブランド必須）。既存レガシー更新は影響なし |

---

## 11. DB変更の有無

なし。本STEP3-3ではAPIコードのみを変更。DB構造・RPC・トリガーの変更は行っていない。

---

## 12. 最終git状態

ブランチ: `main`

変更ファイル（modified）:
- `TODO.md` — 先行改修（維持）
- `src/app/api/salesperson/register-profile/route.ts` — **STEP3-3の変更**（+142/-39）
- `src/app/api/salesperson/signup/route.ts` — 先行改修（維持）
- `src/app/salesperson/register/page.tsx` — 先行改修（維持）

未追跡ファイル（先行成果物、全て維持）:
- `docs/p1-10-3-1/`, `docs/p1-10-3-2/`, `docs/p1-10-3-3/`
- `docs/research/`
- `supabase/migrations/20261208*`, `20261209*`

git commit・git push は実施していない。

---

## 13. STEP4への申し送り事項

### 営業登録画面の実装に必要な対応

1. **ブランド選択UI**: brandsテーブルからブランド一覧を取得し、選択UIを追加
2. **法人選択の連動**: ブランド選択後、company_brandsから紐づく法人一覧を取得し表示
3. **未登録ブランド申請**: 「その他・未登録ブランド」選択時のブランド名入力欄
4. **リクエストボディ**: `brand_id`（UUID or null）と `application_brand_name`（文字列 or null）の送信
5. **排他性のUI制御**: 登録済みブランドID選択時はapplication_brand_name入力欄を非表示/無効化

### STEP4で使用する正常なリクエスト形式

| ケース | company_id | application_company_name | brand_id | application_brand_name |
|---|---|---|---|---|
| 登録済みブランド + 登録済み法人 | UUID | 省略可（送信してはいけない・もしくは空文字列は不可、**同時指定は400**） | UUID | 省略可（または`null`） |
| 登録済みブランド + 未登録法人 | `"__other__"` | 法人名（必須） | UUID | 省略可（または`null`） |
| 未登録ブランド + 登録済み法人 | UUID | 省略可 | 省略可（または`null`） | ブランド名（必須） |
| 未登録ブランド + 未登録法人 | `"__other__"` | 法人名（必須） | 省略可（または`null`） | ブランド名（必須） |

**排他性ルール（入力検証）:**
- `company_id=UUID` かつ `application_company_name` が非空文字列 → 400（同時指定不可）
- `brand_id=UUID` かつ `application_brand_name` が非空文字列 → 400（同時指定不可）
- `company_id="__other__"` かつ `application_company_name` が空 → 400（法人名必須）

**省略と明示的nullの違い:**
- `brand_id` / `application_brand_name` をボディに含めない（省略）→ 既存値を維持
- `brand_id: null` / `application_brand_name: null` を明示的に送信 → フィールドを更新（ただし既設定済みの場合はブランド消去禁止チェックが走る）

### APIの前提条件

- 新規登録: `brand_id` または `application_brand_name` のどちらか一方が必須
- 登録済みブランド + 登録済み法人: company_brandsに関係が必要
- 未登録ブランド + 登録済み法人: 許容（自動所属認証は不可、管理者確認待ち）
- フィールド省略（bodyにキーなし）と明示的null/空文字は異なる動作

### 認証フロー

- 登録済みブランド + 登録済み法人 + ドメイン一致: 自動所属認証（confirm_company_emailで処理）
- 未登録ブランド: ドメイン一致でもis_verified=false（管理者確認待ち）
- 所属5項目変更時: company_email_verified_at=null, is_verified=false, トークン自動失効

### 停止設定の維持

```
AI_INTRO_PAUSED=true
UNLOCK_PAUSED=true
OFFERS_PAUSED=true
```

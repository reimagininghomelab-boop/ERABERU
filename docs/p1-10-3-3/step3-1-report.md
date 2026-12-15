# P1-10-3-3 STEP3-1 最終報告書

作成日: 2026-12-08（修正版 v2）

---

## 0. STEP3-2 実施結果（2026-12-09）

実施日: 2026-12-09  
対象環境: ERABERU-dev（iesvkpkvuylkgqxdikbi）  
適用 migration: `supabase/migrations/20261209000000_p1_10_3_3_auth_brand_check.sql`  
適用結果: 成功

### セクション A〜E 確認結果

| 確認項目 | 結果 |
|---|---|
| BEFORE UPDATE トリガー（block_company_self_change）有効 | ✓ |
| AFTER UPDATE トリガー（invalidate_tokens_on_affiliation_change）有効 | ✓ |
| salesperson_profiles 権限: authenticated（SELECT=true, INSERT=false, UPDATE=true, DELETE=false） | ✓ |
| salesperson_profiles 権限: anon（SELECT/INSERT/UPDATE/DELETE すべて false） | ✓ |
| confirm_company_email / issue_company_email_verification 実行権限: anon=false, authenticated=false, service_role=true | ✓ |
| 既存 RPC シグネチャ維持 | ✓ |
| 既存営業 7 件のブランド未設定状態維持（brand_id=NULL） | ✓ |

> anon の SELECT が false だった点について: `has_table_privilege('anon', ..., 'SELECT')` はテーブルレベル権限を返す。anon は列レベル GRANT（safe_salesperson_profiles VIEW 経由）でアクセスするため、テーブル直接 SELECT=false は正常な状態。

### セクション F 確認結果

**16件 PASS / 0件 FAIL / 0件 SKIP**

| テストID | シナリオ | 結果 |
|---|---|---|
| F1-1 | レガシー + ドメイン一致 → published | PASS |
| F1-2 | 登録済みブランド + ドメイン一致 → published | PASS |
| F1-3 | 未登録ブランド → verified_pending | PASS |
| F1-4 | ドメイン不一致 → verified_pending | PASS |
| F1-5 | company_brands 関係なし → verified_pending | PASS |
| F1-6 | 未登録法人（company_id=NULL） → verified_pending | PASS |
| F1-7 | 使用済みトークン再利用 → invalid | PASS |
| F2-1 | authenticated: brand_id 変更 → ブロック | PASS |
| F2-2 | authenticated: application_brand_name 変更 → ブロック | PASS |
| F2-3 | authenticated: is_verified 変更 → ブロック | PASS |
| F2-4 | authenticated: status 変更 → ブロック | PASS |
| F2-5 | authenticated: company_email_verified_at 変更 → ブロック | PASS |
| F2-6 | authenticated: display_name 変更 → 許可（1件更新） | PASS |
| F3-1 | 所属情報変更でトークン自動失効 | PASS |
| F3-2 | 所属情報未変更ではトークン維持 | PASS |
| F3-3 | 失効済みトークンで confirm → invalid | PASS |

---

## 1. 作業概要

confirm_company_email RPC、prevent_salesperson_company_change トリガー関数の修正、および所属情報変更時のトークン自動失効トリガーの追加 migration SQL を作成した。DB への適用は行っていない。

v2 修正: INSERT 経路保護の確認、is_verified 保護の重複排除、トークン失効の原子性確保を反映。

---

## 2. 成果物

| ファイル | 内容 |
|---|---|
| `supabase/migrations/20261209000000_p1_10_3_3_auth_brand_check.sql` | confirm_company_email・トリガー関数の修正 + トークン自動失効トリガー追加 |
| `docs/p1-10-3-3/step3-1-verify.sql` | dev 検証 SQL（7セクション・7確認テスト・6トリガーテスト・3トークン失効テスト） |
| `docs/p1-10-3-3/step3-1-report.md` | 本レポート |

---

## 3. confirm_company_email の変更内容

### 追加した変数

| 変数名 | 型 | 用途 |
|---|---|---|
| `v_brand_id` | uuid | 営業の brand_id（ステップ(2)で取得） |
| `v_app_brand_name` | text | 営業の application_brand_name（ステップ(2)で取得） |
| `v_can_auto_verify` | boolean | 自動所属認証の判定結果（旧 `v_domain_match` を置換） |

### 自動所属認証の判定ロジック（v_can_auto_verify）

以下のすべてを満たす場合に `true`:

1. `company_id IS NOT NULL`（登録済み法人が選択されている）
2. メールにドメイン部分が含まれている
3. `companies.domains` にメールドメインが完全一致する
4. 以下のいずれか:
   - **レガシー**: `brand_id = NULL AND application_brand_name = NULL` → 旧動作維持
   - **新規**: `brand_id IS NOT NULL` かつ `company_brands` に `(company_id, brand_id)` の関係が存在

### 未登録ブランドの扱い

`application_brand_name` が設定されている場合（`brand_id = NULL` かつ `application_brand_name IS NOT NULL`）:
- ドメイン一致であっても `v_can_auto_verify = false`
- `is_verified = false`、`status` は変更しない（`pending` のまま）
- `company_email_verified_at = now()` は設定する（メール受信確認は完了）
- 戻り値: `verified_pending`

### is_verified と status の整合性

| v_can_auto_verify | 元の status | 結果の is_verified | 結果の status | 戻り値 |
|---|---|---|---|---|
| true | pending | true | active | published |
| true | active | true | active | verified |
| true | admin_hidden | true | admin_hidden | verified |
| false | pending | false | pending | verified_pending |
| false | active | false | active | verified |

`is_verified = true` かつ `status ≠ active` は、admin_hidden / suspended 等のケースで発生する。これらの状態は confirm_company_email では変更しない（既存動作維持）。

### 変更していない部分

- トークン管理（発行・使用済み・失効・有効期限）
- 排他ロック順序（営業の行 → トークン行）
- メール変更検知（`v_current_email IS DISTINCT FROM v_email`）
- ドメイン照合方式（jsonb `?` 演算子による完全一致）
- 残余トークンの一括失効
- 関数シグネチャ・戻り値互換性
- GRANT/REVOKE（service_role 限定実行を維持）
- issue_company_email_verification（変更なし）

---

## 4. prevent_salesperson_company_change の変更内容

### 追加した保護対象列

| 列名 | 追加理由 |
|---|---|
| `brand_id` | 認証対象情報（5項目の一つ） |
| `application_brand_name` | 認証対象情報（5項目の一つ） |

### is_verified を追加しない理由

`is_verified` は既存の `block_status_self_approve` トリガー（`prevent_salesperson_status_change` 関数）で保護済み。このトリガーは管理者 UUID を許可リストで通す設計のため、`prevent_salesperson_company_change` に追加すると管理者の手動認証（`is_verified = true` への変更）がブロックされる。

### 保護対象列の全一覧（変更後）

```
company_id, company_name, application_company_name,
application_email, company_email_verified_at,
brand_id, application_brand_name, user_id
```

### 対象外ロール

`current_user NOT IN ('authenticated', 'anon')` の条件は変更なし。service_role と postgres は引き続き変更可能。

---

## 5. invalidate_tokens_on_affiliation_change（新規追加）

### 目的

所属情報（認証対象5項目）の変更と未使用トークンの失効を、同一トランザクション内で保証する。

### 設計

| 項目 | 値 |
|---|---|
| トリガー種別 | AFTER UPDATE（行単位） |
| トリガー名 | `invalidate_tokens_on_affiliation_change` |
| 対象テーブル | `salesperson_profiles` |
| ロール制限 | なし（全ロール対象） |
| 検知対象列 | `application_email`, `company_id`, `brand_id`, `application_company_name`, `application_brand_name` |

### 動作

認証対象5項目のいずれかが `IS DISTINCT FROM` で実質変更された場合、`company_email_verifications` の `used_at IS NULL AND invalidated_at IS NULL` のトークンに `invalidated_at = now()` を設定する。

所属情報が変更されていない UPDATE（display_name, bio 等の変更）ではトークンは失効しない。

### ロック順序の整合性

```
salesperson_profiles UPDATE（行ロック取得）
  → AFTER UPDATE トリガー発火
    → company_email_verifications UPDATE（トークン行ロック取得）
```

既存の「営業の行 → トークン行」の順序と一致。confirm_company_email / issue_company_email_verification との間でデッドロックは発生しない。

### 競合シナリオの安全性

**シナリオ A: register-profile API が先に実行**
1. API: UPDATE salesperson_profiles → トリガー発火 → トークン失効（同一トランザクション）
2. confirm: salesperson 行ロック取得 → トークン使用試行 → `invalidated_at IS NOT NULL` → `invalid`

**シナリオ B: confirm_company_email が先に実行**
1. confirm: salesperson 行ロック取得 → トークン使用 → company_email_verified_at 設定 → コミット
2. API: UPDATE salesperson_profiles（company_email_verified_at = NULL, is_verified = false）→ トリガー発火 → 残余トークン失効
3. 結果: confirm の認証結果は API の更新で上書きされる

いずれのシナリオでも、旧トークンの認証結果が新しい所属情報に流用されることはない。

---

## 6. INSERT 経路の保護状況

### 現状（既に保護済み）

| 保護 | 適用 migration | 状態 |
|---|---|---|
| `REVOKE INSERT FROM authenticated` | `20261021064226` | 適用済み |
| `REVOKE DELETE, TRUNCATE, TRIGGER, REFERENCES FROM authenticated` | `20261105120000` | 適用済み |
| RLS `salesperson insert own`（`user_id = auth.uid()`） | 初期設定 | 有効 |

authenticated に残る権限は SELECT / UPDATE のみ。INSERT は GRANT レベルで剥奪済みであり、RLS 以前にブロックされる。

anon については、RLS ポリシー `salesperson insert own`（`user_id = auth.uid()`）で `auth.uid()` が NULL となるため INSERT は失敗する。検証 SQL の B-3 で実効権限を確認する。

### 本 migration での変更

なし。INSERT 権限は既に剥奪済みのため、追加の REVOKE は不要。

### register-profile/route.ts の TODO コメントについて

[register-profile/route.ts:173](src/app/api/salesperson/register-profile/route.ts#L173) の TODO コメント:

```typescript
// TODO: authenticated から salesperson_profiles の INSERT と status/is_verified の UPDATE 権限を剥奪すること
```

INSERT 権限は `20261021064226` で剥奪済み、is_verified / status は `block_status_self_approve` トリガーで保護済み。このコメントは古い状態を反映しており、STEP3-3 でコメント削除を推奨する。

---

## 7. 検証 SQL の構成

| セクション | 内容 | 実行方式 |
|---|---|---|
| A | 関数定義の確認（4クエリ: confirm, prevent, invalidate, トリガー一覧） | 個別実行可 |
| B | GRANT/REVOKE の維持確認（3クエリ: confirm, issue, INSERT権限） | 個別実行可 |
| C | 戻り値互換性の確認（1クエリ） | 個別実行可 |
| D | 既存営業への影響確認（1クエリ） | 個別実行可 |
| E | company_brands データ存在確認（2クエリ） | 個別実行可 |
| F | 機能テスト（DOブロック内サブトランザクション） | 一括実行 |
| G | safe_salesperson_profiles VIEW 確認（1クエリ） | 個別実行可 |

### F セクション confirm_company_email テスト一覧

| テストID | シナリオ | 期待結果 |
|---|---|---|
| F1-1 | レガシー（brand=NULL）+ ドメイン一致 | published, is_verified=true, status=active |
| F1-2 | 登録済みブランド + ドメイン一致 + company_brands あり | published, is_verified=true, status=active |
| F1-3 | 未登録ブランド + ドメイン一致 | verified_pending, is_verified=false, status=pending |
| F1-4 | 登録済みブランド + ドメイン不一致 | verified_pending, is_verified=false, status=pending |
| F1-5 | 登録済みブランド + ドメイン一致 + company_brands 関係なし | verified_pending, is_verified=false, status=pending |
| F1-6 | 未登録法人（company_id=NULL） | verified_pending, is_verified=false, status=pending |
| F1-7 | 使用済みトークンの再利用（F1-1 のトークン） | invalid |

### F セクション BEFORE UPDATE トリガーテスト一覧

| テストID | 操作 | 期待結果 |
|---|---|---|
| F2-1 | authenticated が brand_id 変更 | ブロック（block_company_self_change, 42501） |
| F2-2 | authenticated が application_brand_name 変更 | ブロック（block_company_self_change, 42501） |
| F2-3 | authenticated が is_verified 変更 | ブロック（block_status_self_approve, 42501） |
| F2-4 | authenticated が status 変更 | ブロック（block_status_self_approve, 42501） |
| F2-5 | authenticated が company_email_verified_at 変更 | ブロック（block_company_self_change, 42501） |
| F2-6 | authenticated が display_name 変更 | 許可（1件更新） |

### F セクション AFTER UPDATE トリガーテスト一覧

| テストID | シナリオ | 期待結果 |
|---|---|---|
| F3-1 | 所属情報変更（brand_id 変更） | 未使用トークンが自動失効 |
| F3-2 | 所属情報未変更（bio のみ変更） | トークンが維持される |
| F3-3 | F3-1 で失効したトークンで confirm | invalid |

### F セクション構成

- F-0: 結果テーブル（\_test\_results）作成（DO ブロック外 → サブトランザクションのロールバック後も維持）
- F-1: 統合 DO ブロック（auth.users INSERT → テストデータ作成 → 全テスト → 意図的ロールバック）
  - auth.users / salesperson_profiles / company_email_verifications をサブトランザクション内で作成
  - テスト結果をローカル変数 `v_results`（jsonb）に蓄積
  - テスト完了後に `RAISE EXCEPTION 'test_complete_sentinel'` で意図的にサブトランザクションをロールバック
  - EXCEPTION ハンドラ: sentinel か否かで区別し、`v_results` から \_test\_results に INSERT（この INSERT はサブトランザクション外の操作）
- F-2: 結果一覧 SELECT（PASS / FAIL / SKIP）
- F-3: 結果テーブル削除（コメントアウト済み・省略可能）

**ロールバック方式の根拠（PostgreSQL仕様）**: PL/pgSQL の EXCEPTION 句は implicit savepoint を作成する。例外捕捉時、savepoint 以降の全 DB 変更はロールバックされるが、ローカル変数は保持される（`set_config` を含むセッション変数設定も SET と同様に savepoint のロールバックで取り消されるため不適）。

**表示上の制約**: Supabase SQL Editor は最後のステートメントの結果のみを表示する。F-3（DROP TABLE）をコメントアウトのまま実行すれば F-2 の SELECT 結果が表示される。

### 競合安全性の検証範囲

F3-1〜F3-3 は単一セッションでのトリガー動作を検証する。§5 に記載した競合シナリオの安全性は、ロック順序とトランザクション境界の設計に基づく論証であり、並行トランザクションの再現テストは本 SQL の範囲外。

---

## 8. 既存データへの影響

- 本 migration は `CREATE OR REPLACE FUNCTION` と `CREATE TRIGGER` のみで、テーブルデータの変更は行わない
- 既存営業7件（全て brand_id = NULL）の is_verified / status / company_email_verified_at は変更されない
- 既存営業のレガシーパス（brand 情報なし）は旧動作を維持する
- 新規 AFTER UPDATE トリガーは、既存営業のプロフィール編集（display_name, bio 等）に影響しない（所属5項目が変わらなければトークンは失効しない）

---

## 9. STEP2 計画との差分

| 項目 | STEP2 計画 | STEP3-1 実装 | 理由 |
|---|---|---|---|
| is_verified の意味 | ドメイン一致 | 所属認証済み（全条件充足） | ユーザー指示（§2-1 修正） |
| 未登録ブランド + ドメイン一致 | is_verified=true | is_verified=false | ユーザー指示（§2-1 修正） |
| トリガーへの is_verified 追加 | 計画なし | 追加しない | block_status_self_approve で既に保護済み |
| トークン失効の原子性 | API 順序変更 | AFTER UPDATE トリガー | DB レベルでの原子性保証 |

---

## 10. 次工程

### STEP3-2: dev への migration 適用

ユーザーが dev SQL Editor で以下を実行:
1. `supabase/migrations/20261209000000_p1_10_3_3_auth_brand_check.sql`
2. `docs/p1-10-3-3/step3-1-verify.sql`（セクション A〜G を順に実行）
3. 全テスト PASS を確認

### STEP3-3: バックエンド API 変更への申し送り

- `src/app/api/salesperson/register-profile/route.ts` の修正:
  - brand_id / application_brand_name の受け取り・バリデーション
  - 所属変更検知の 5 項目拡張（application_email, company_id, brand_id, application_company_name, application_brand_name）
  - ブランド情報クリア（brand_id = NULL かつ application_brand_name = NULL への変更）の API レベル禁止
  - 既存の明示的トークン失効（L240-250）は DB トリガーと冗長になるが、防御的に維持してもよい
  - L173 の TODO コメント削除（INSERT 権限は剥奪済み、is_verified は トリガーで保護済み）
  - existing プロフィール SELECT に `brand_id` を追加（所属変更検知の拡張に必要）

---

## 11. 残存する制限・問題点

### anon の INSERT テーブルレベル権限

anon の salesperson_profiles INSERT 権限が GRANT レベルで残っている可能性がある（Supabase デフォルト設定に依存）。RLS ポリシー（`user_id = auth.uid()` → anon は NULL）で事実上ブロックされるため実害はないが、検証 SQL の B-3 で確認する。false の場合は対応不要。true の場合は REVOKE を別途検討する。

### authenticated の UPDATE カラム権限

authenticated にテーブルレベルの UPDATE 権限が残っており、is_verified / status のカラムも UPDATE 可能。block_status_self_approve + block_company_self_change の2つのトリガーで防御しているが、将来的にはカラムレベル GRANT で制限するのが望ましい（本 migration の範囲外）。

---

## 12. 操作制約の遵守

| 制約 | 遵守 |
|---|---|
| 本番 DB 操作禁止 | ○ |
| dev DB への SQL 実行禁止 | ○ |
| git commit 禁止 | ○ |
| git push 禁止 | ○ |
| 既存未コミット変更の破棄禁止 | ○ |
| Supabase CLI による DB 操作禁止 | ○ |

# P1-10-3-3 STEP5-2-5-3A 会社情報設定タブ 設計記録

- 作成: 2026-12-12
- 状態: **Step 1〜6 完了・未コミット（2026-12-14）**。TEST-A検証①②PASS。UI-01/02/03/05/06修正済み。次工程: コミット → STEP5-2-5 残り → STEP5-2-6
- 経緯: STEP5-2-5-3 の画面検証中、企業認証後に active になった営業は登録画面からダッシュボードへリダイレクトされ、
  所属変更の検証（T-44〜T-49）が進められないことが判明した。ダッシュボードに会社情報設定タブを新設する

---

## 1. 確定仕様（2026-12-12 ユーザー決定）

| 項目 | 決定 |
|---|---|
| 画面 | ダッシュボードに `company` タブ「会社情報設定」を新設。新規登録時の会社情報入力画面（`/salesperson/register`）は維持 |
| 扱う項目 | 所属状況・ブランド・法人・FC区分・所属詳細（department）・会社メール・企業認証状態 |
| プロフィール設定タブ | 会社名（読み取り専用）・所属部署を削除。「会社の変更は運営へお問い合わせください」は会社情報設定への案内に変更 |
| 無所属バナー・会社メール未登録バナー | リンク先を `company` タブにする |
| 利用可能 status | active / pending / admin_hidden。suspended / rejected は閲覧のみ（API でも更新拒否） |
| API | 会社情報設定専用 API を新設。氏名・フリガナ等の対象外項目を上書きしない |
| 無所属化 | active からも可能。status を pending にし、所属情報の NULL 化・企業認証解除を同一 UPDATE で行う。department も NULL 化 |
| 無所属時の画面 | 所属詳細を含む所属関連入力をすべて非表示 |
| is_visible | 変更しない（本人の公開意思と企業認証による公開可否を混同しない） |
| 未登録ブランド＋登録済み法人 | 入力を許容。企業認証条件との整合は STEP5-2-6 で必須確認 |
| 共通化 | `src/lib/affiliationLogic.ts` を新設。フォーム全体の共通化は必須としない |
| 口コミの表示会社名 | 所属変更後に既存口コミの表示会社名が新会社名になる問題は P1-11 の対応事項。**一般公開前の必須確認事項** |
| 維持するもの | 既存口コミ・QRトークン・プロフィールID |

### status 遷移

認証リセット対象7項目（`application_email` / `company_id` / `application_company_name` / `brand_id` /
`application_brand_name` / `affiliation_status` / `application_fc_type`）のいずれかに実値変更がある保存:

| 保存前 | 保存後 |
|---|---|
| active | pending（無所属化に限らない） |
| pending | pending |
| admin_hidden | admin_hidden（再認証の前後を含めて維持） |
| suspended / rejected | 更新拒否 |

所属詳細（department）のみの変更・実値変更なしの保存では status を維持する。

### メール送信制御

| 保存の結果 | 確認メールの送信 |
|---|---|
| 認証済みで、認証リセット不要 | 送信 API を呼ばない |
| 所属変更により再認証が必要 | 送信する |
| 無所属 | 送信しない |
| 未確認で実値変更なし | 自動再送しない（再送は利用者の操作で行う） |

- プロフィール保存の成功とメール送信の成功を区別して表示する。送信失敗後も保存済みの状態から再送できる
- 再送の可否は「メール確認日時（company_email_verified_at）」と「企業認証状態（is_verified）」を区別して判定する（§2-5）

---

## 2. 設計補強事項（2026-12-12 承認条件。Step 3 で反映する）

### 2-1. FOR UPDATE だけで 409 が保証されるとは判断しない

`confirm_company_email` は営業の行を `FOR UPDATE` でロックするが、READ COMMITTED では、待たされた側の UPDATE は
ロック解放後に**新しい行で WHERE を再評価して続行する**。競合相手が変更した列が楽観ロックの WHERE に含まれていなければ、
0件（409）にはならず、古い判断に基づく更新がそのまま成立する。

→ 会社情報設定 API の判断（status 遷移・認証リセット要否・再送要否）が依存する列は、すべて照合条件に含める。

### 2-2. company_email_verified_at・is_verified の競合制御

`confirm_company_email` は7項目を変えずに `company_email_verified_at`・`is_verified`・`status`（pending→active）を更新する。
照合条件に `status` しか含めない場合、`verified_pending`（status 不変）の確認と同時に保存すると、
API は「未確認」として判断したまま更新が成立する。

→ 照合条件に `company_email_verified_at`・`is_verified` を含める（NULL は `.is(col, null)`、値ありは `.eq(col, 値)`）。

### 2-3. 画面読み込み時点の古い状態からの保存の防止

API 内の「取得 → 更新」間の照合だけでは、画面を開いた後に別タブ・管理者・確認処理が行った変更を、
古い画面の値で上書きすることを防げない（API は保存時点の DB を基準にするため）。

→ 画面は読み込み時点の値（7項目・department・status・company_email_verified_at・is_verified）を `expected` として送り、
API は「取得した現在値 ≠ expected」なら 409 とする。そのうえで同じ値を UPDATE の照合条件にも使う。
DB 変更は不要（`salesperson_profiles` の更新日時列は migrations 上に存在しない。ベーステーブル定義は未確認、§4 の SQL で確認）。

### 2-4. department の直接 UPDATE と無所属時の整合性

`prevent_salesperson_company_change` の対象に department は含まれない。プロフィール設定タブの入力欄を削除しても、
authenticated による直接 UPDATE（ブラウザの Supabase クライアント）で department を設定できる。
無所属の営業に department が残る状態を DB で禁止する制約もない。

- API での対応（DB 変更なし）: 無所属化時に department を NULL にする。プロフィール設定タブの直接 UPDATE から department を外す
- **DB での強制には migration が必要**（例: CHECK `affiliation_status = 'affiliated' OR department IS NULL`、
  またはトリガーに department を追加）。今回は実装せず、要否をユーザー判断とする（§3 残存事項 1）
- 影響範囲: 無所属は公開ビューの対象外のため、施主への表示には出ない。データ整合性の問題に留まる
- authenticated の department 列の UPDATE 権限は未確認（§4 の SQL で確認）

### 2-5. メール受信確認済みと企業認証済みの区別

| 状態 | 条件 | 表示 |
|---|---|---|
| 会社メール未確認 | `company_email_verified_at IS NULL` | 未確認・再送可 |
| メール確認済み・企業認証未完了 | `company_email_verified_at IS NOT NULL AND is_verified IS NOT TRUE` | 運営確認待ち・再送しない |
| 企業認証済み | `company_email_verified_at IS NOT NULL AND is_verified = true` | 認証済み・再送しない |

公開ビューの `is_verified` も `sp.is_verified AND sp.company_email_verified_at IS NOT NULL` で定義されている。

### 2-6. メール確認済み・企業認証未完了での不要な再送防止

送信 API（DB 関数 `issue_company_email_verification`）は確認済みの場合 409 `already_verified` を返す。
画面は `company_email_verified_at IS NOT NULL` の間は再送ボタンを出さず、送信 API を呼ばない。
再送ボタンの表示条件は「所属あり・会社メール登録済み・`company_email_verified_at IS NULL`・status が active / pending / admin_hidden」とする。

---

## 3. 残存事項（ユーザー判断・後続工程）

| # | 事項 | 区分 |
|---|---|---|
| 1 | ~~無所属時の department NULL を DB で強制するか（migration が必要）~~ → **採用・migration 作成済み（未適用）** | 2026-12-12 決定 |
| 2 | 未登録ブランド＋登録済み法人の企業認証条件との整合 | STEP5-2-6 必須確認 |
| 3 | 既存口コミの表示会社名（所属変更後に新会社名で表示される） | P1-11・一般公開前の必須確認 |
| 4 | 登録画面のクライアント側 FC 判定が API と異なる（関係なし→本人選択、未知の種別→無視。API はそれぞれ 400 / 500） | Step 4〜5 で共通関数への置き換えを検討 |
| 5 | ~~register-profile API が無所属時に department を null 強制していない~~ → **修正済み（2026-12-12）** | 解消 |

---

## 4. 確認用 SQL（dev の SQL Editor で実行。読み取り専用）

無所属時の department = NULL を DB で保証する（CHECK 制約の追加）かを判断するための確認。結果を受けて、制約追加の要否と既存データへの影響を別途判断する。

```sql
-- Q1. 更新日時・バージョン管理に使える列の有無
SELECT column_name, data_type, column_default, is_nullable
  FROM information_schema.columns
 WHERE table_schema = 'public' AND table_name = 'salesperson_profiles'
   AND (column_name ILIKE '%updated%' OR column_name ILIKE '%modified%'
        OR column_name ILIKE '%version%' OR column_name ILIKE '%\_at' ESCAPE '\')
 ORDER BY ordinal_position;

-- Q2. authenticated / anon の department 列の権限
SELECT r.role,
       has_column_privilege(r.role, 'public.salesperson_profiles', 'department', 'UPDATE') AS can_update,
       has_column_privilege(r.role, 'public.salesperson_profiles', 'department', 'INSERT') AS can_insert
  FROM (VALUES ('authenticated'), ('anon')) AS r(role);

-- Q3. salesperson_profiles の RLS ポリシー（本人による直接 UPDATE の範囲）
SELECT policyname, cmd, roles, qual, with_check
  FROM pg_policies
 WHERE schemaname = 'public' AND tablename = 'salesperson_profiles'
 ORDER BY cmd, policyname;

-- Q4. 無所属で department が残っている営業の件数
SELECT count(*) FILTER (WHERE department IS NOT NULL) AS unaffiliated_with_department,
       count(*)                                        AS unaffiliated_total
  FROM public.salesperson_profiles
 WHERE affiliation_status = 'unaffiliated';

-- Q5. CHECK 制約の一覧と定義（department を含む制約があるか）
SELECT conname, pg_get_constraintdef(oid) AS definition
  FROM pg_constraint
 WHERE conrelid = 'public.salesperson_profiles'::regclass AND contype = 'c'
 ORDER BY conname;

-- Q6. トリガーの一覧と、各トリガー関数が department を扱っているか
SELECT t.tgname,
       p.proname                                         AS function_name,
       pg_get_triggerdef(t.oid)                          AS trigger_definition,
       pg_get_functiondef(p.oid) ILIKE '%department%'    AS function_mentions_department
  FROM pg_trigger t
  JOIN pg_proc p ON p.oid = t.tgfoid
 WHERE t.tgrelid = 'public.salesperson_profiles'::regclass
   AND NOT t.tgisinternal
 ORDER BY t.tgname;
```

確認の観点:
- Q1: 更新日時・バージョン列があれば、画面の比較基準を11項目からその列1つに置き換えられる（列の追加は DB 変更）
- Q2・Q3: authenticated が department を直接 UPDATE できる場合、API だけでは無所属時の NULL を保証できない
- Q4: 0 件でなければ、CHECK 制約の追加前に既存データの扱い（NULL 化の要否）を決める必要がある
- Q5・Q6: migrations 上は department を扱う CHECK 制約・トリガーはない（`prevent_salesperson_company_change`・
  `invalidate_tokens_on_affiliation_change`・`record_salesperson_affiliation_change` の追跡列にも含まれない）。実 DB で同じか確認する

---

## 5. 実装状況

### Step 1〜2（2026-12-12 実装・未コミット）

- 新規 `src/lib/affiliationLogic.ts`（純粋関数。DB・環境変数・秘密情報なし。画面からも import 可）
  - 名称の正規化: `normalizeText` / `normalizeOptionalText` / `normalizeEmail`
  - FC区分判定: `FC_RELATIONSHIP_MAP` / `classifyFcDetermination` / `determineFcFromRelationshipTypes`
  - FC区分の検証と解決（D2・D3）: `resolveFcType`
  - 変更検知: `detectBrandCompanyChanged`（4項目）/ `detectAffiliationChanged`（7項目）/ `TRACKED_AFFILIATION_COLUMNS`
- 新規 `src/lib/affiliationLogic.server.ts`（API ルート専用。DB クライアントは引数で受け取る）
  - ブランド・法人の組み合わせ検証を含む FC区分判定: `resolveFcDetermination` / `FC_DETERMINATION_ERRORS`
  - CHECK 制約違反のメッセージ変換: `classifyConstraintError`
- 修正 `src/app/api/salesperson/register-profile/route.ts`: 上記を import する形に置き換え。認証・権限・楽観ロック（pending 限定）・
  INSERT 時の status・レスポンスは変更なし

### Step 3（2026-12-12 実装・未コミット）

新規 `src/app/api/salesperson/company-settings/route.ts`（`POST`）。

**リクエスト**

```jsonc
{
  "expected": {            // 必須。画面読み込み時点（または前回保存の応答 profile）の値をそのまま送る
    "status": "active", "affiliation_status": "affiliated",
    "brand_id": null, "application_brand_name": null, "company_id": null, "application_company_name": null,
    "application_email": null, "application_fc_type": null, "department": null,
    "company_email_verified_at": null, "is_verified": null
  },
  "department": "住宅営業部",   // 任意。省略 = 変更しない
  "affiliation": {              // 任意。省略 = 7項目を扱わない（所属詳細のみの保存）
    "affiliation_status": "affiliated",     // 必須
    "company_id": "<uuid> | __other__", "application_company_name": "...",
    "company_email": "...", "brand_id": "<uuid>", "application_brand_name": "...",
    "application_fc_type": "non_fc | fc"    // 省略 = 既存値維持／自動判定（register-profile と同じ D2・D3）
  }
}
```

- 上記以外のキー（氏名・フリガナ・status・is_verified 等）は 400。`department` も `affiliation` もない場合は 400
- **`affiliation` は所属情報を利用者が変更したときだけ送る**。法人IDと未登録法人名が併存するレガシー営業は、所属情報を送ると
  未登録法人名が NULL になり認証リセット対象となるため、所属詳細だけの保存では送らない
- ブランドのキー省略は既存値の維持、設定済みブランドの消去は 400（register-profile の UPDATE と同じ）

**レスポンス（200）**

```jsonc
{
  "ok": true,
  "updated": true,                 // false = 実値変更なし（UPDATE していない）
  "affiliationChanged": true,      // 7項目に実値変更があり、企業認証をリセットした
  "status": "pending",             // 保存後の status
  "needsEmailVerification": true,  // 画面が company-email/send を呼ぶべき場合だけ true
  "verificationState": "email_unverified", // unaffiliated / email_unverified / email_verified_pending_review / company_verified
  "profile": { /* expected と同じ11項目。次回保存の expected に使う */ }
}
```

**エラー**: 401 未ログイン／403 メール未確認・営業以外・suspended / rejected / 未知の status／404 プロフィールなし（作成しない）／
400 入力不正・CHECK 制約違反／409 expected 不一致・UPDATE 0件（他の操作との競合）／500 サーバーエラー

**処理**

1. `auth.getUser()`・`email_confirmed_at`・`app_metadata.account_type = 'salesperson'` を確認
2. service_role で `user_id = 本人` の行を取得。認可は DB の status（active / pending / admin_hidden）だけで判定し、expected は使わない
3. 取得値と expected（11項目）が一致しなければ 409
4. 入力の検証・FC区分の判定と解決（affiliationLogic を使用。register-profile と同じ規則）
5. 7項目に実値変更がある場合だけ所属情報（＋company_name）を書き込み、`company_email_verified_at = NULL`・`is_verified = false`、
   active なら `status = 'pending'` を同じ UPDATE に含める。無所属化は所属情報・認証・department を NULL にする。
   実値変更がない場合は所属情報を書き込まない（会社名の表記・企業認証状態・status を維持）。is_visible は扱わない
6. 楽観ロック: `id`・`user_id`・`status`（eq）、7項目・`department`・`company_email_verified_at`（NULL は `is null`、値は `eq`）、
   `is_verified`（`is`）を取得時の値で照合。0件なら 409
7. 確認トークンの失効と所属変更の記録は既存の DB トリガーに任せる（API で追加処理しない）

### Step 3補足 department DB整合性制約（2026-12-12 migration 作成・未適用）

- migration ファイル: `supabase/migrations/20261212000000_p1_10_3_3_department_affiliation_check.sql`
- 制約名: `salesperson_profiles_department_by_affiliation_check`
- 制約条件: `affiliation_status IS DISTINCT FROM 'unaffiliated' OR department IS NULL`
- dev 確認結果（2026-12-12）:
  - Q1: updated_at / バージョン管理列なし
  - Q2: authenticated の department UPDATE 権限あり、INSERT 権限なし / anon はいずれもなし
  - Q3: RLS は本人の UPDATE を許可
  - Q4: 無所属営業 0件、無所属かつ department 非 NULL 0件
  - Q5: 既存 CHECK 制約に department を扱うものなし
  - Q6: 既存トリガー関数に department への言及なし
- 既存データへの影響: なし（Q4=0件）

**register-profile API の修正（§3 残存事項 5 → 2026-12-12 解消）**:
- `register-profile/route.ts` の `isUnaffiliated` ブロックに `profileData.department = null` を追加
- `affiliationLogic.server.ts` の `CONSTRAINT_ERROR_MESSAGES` に `salesperson_profiles_department_by_affiliation_check` を追加（'無所属の場合、所属詳細は入力できません'）
- tsc・ESLint エラー 0（2026-12-12 確認）

**各更新経路の整合性**:

| 経路 | department 無所属時の扱い | 制約適用後 |
|---|---|---|
| company-settings API | 無所属時に null 強制、非 NULL は 400 | 整合 |
| register-profile API | null 強制を追加（2026-12-12 修正済み） | 整合 |
| ダッシュボード直接 UPDATE | department をそのまま送信 | Q4=0件のため現状影響なし |
| 管理画面 | department の UPDATE なし | 整合 |

### Step 4（2026-12-13 実装・未コミット）

`src/app/salesperson/dashboard/page.tsx` に company タブを追加。

**変更内容**:
- `Tab` 型に `'company'` を追加
- `SavedAffiliationInfo` 型（7フィールド: affiliationStatus/brandId/appBrandName/companyId/appCompanyName/applicationEmail/fcType）を追加
- company タブ用 state を追加（companyExpected・savedAffiliationInfo・compAffiliationStatus・compBrandId・compAppBrandName・compCompanyId・compAppCompanyName・compFcType・compFcTypeExplicitlySelected・compDepartment・compEmailAccount・compEmailDomain・brands・companyList・domainOptions・companySaving・companySaveMsg・compEmailSending・compEmailSendMsg）
- URL パラメータ `?tab=company` 対応を追加
- `useEffect` 内: brands テーブル一覧取得・company_brands 経由の法人一覧取得・companies.domains 取得・company タブ state の初期化（companyExpected 11項目・savedAffiliationInfo）を追加
- `form` の初期化から `company_name` と `department` を削除
- `handleSaveSettings` から `department` を UPDATE ペイロード除外
- 旧 `companyEmailSending`/`companyEmailMessage`/`handleResendCompanyEmail` state・関数を削除
- 追加ハンドラ: `handleCompAffiliationChange`（所属状況変更→下流リセット）・`handleCompBrandChange`（ブランド変更→法人リセット→companies 再取得）・`handleCompCompanyChange`（法人変更→domains 取得・1件なら自動選択）・`handleResendCompanyEmailInTab`（再送）・`handleSaveCompany`（楽観ロック・実値比較・確認ダイアログ・API 呼び出し・expected 更新）
- バナー更新: 無所属バナー・会社メール未登録バナーのリンク先を `company` タブへの `setTab` 呼び出しに変更
- 旧会社メールカード（ヘッダー下の単独カード）を削除
- プロフィール設定タブから会社名（読み取り専用）・所属詳細（department）入力欄を削除
- タブリストに「会社情報設定」を追加（プロフィール設定と施主プレビューの間）
- company タブ JSX を追加（所属状況ラジオ・ブランド select・法人 select・FC区分ラジオ・所属詳細 input・会社メール split input 4パターン・企業認証状態・保存ボタン）
- `tsc --noEmit` エラー 0（2026-12-13 確認）

**未確認事項（静的確認のみ）**:
- 保存・メール再送・各ハンドラの実行時動作はブラウザ確認前（STEP5-2-5-3A Step 6 で実施）
- suspended/rejected 時の閲覧のみ表示は静的確認のみ

### Step 5 完了（2026-12-14 実装・未コミット）

**対象ファイル**: `src/app/salesperson/register/page.tsx`

**変更内容**:

1. **無所属時の所属詳細欄非表示**: 部署名入力を `{!isUnaffiliated && (...)}` で包んだ
2. **ドメイン入力モードの適切な復元**: `isRestoredDomainInCustom` フラグを追加。
   - `checkSession` でドメイン入力をカスタムモードへ復元した場合に `true` にセット
   - JSX: `selectedCompanyDomains.length === 1 && (!useCustomDomain || isRestoredDomainInCustom)` → 1件自動選択表示（復元時もドメインを表示）
   - 「変更」ボタン押下・`handleAffiliationChange`・`handleBrandChange`・`handleCompanyChange` でフラグをクリア
   - ESLint `react-hooks/set-state-in-effect` 規則を回避するために boolean フラグ方式を採用
3. **認証済み営業の不要なメール送信防止**: `restoredCompanyEmail` state を追加。
   - `checkSession` で復元した会社メールを保持
   - 保存時: `emailChanged = computedCompanyEmail !== (restoredCompanyEmail ?? '')` と `affiliationChanged` のいずれかが true の場合のみ `company-email/send` を呼び出す
   - 保存成功後: `setRestoredCompanyEmail(computedCompanyEmail || null)` で更新
4. **会社メール入力幅・PC/SP対応**: `flex flex-col sm:flex-row` レスポンシブレイアウト・アカウント入力幅 `sm:w-44`（前回の実装で適用済み）
5. **FC区分判定の共通化**: 差異を確認し変更なし（`pending_selection` モード・`isBrandOther` 即時 `user_required` は意図的差異）

**静的検証**:
- tsc: 0 errors
- ESLint: 0 warnings/errors

**未確認事項**: 実行時動作はブラウザ確認前（Step 6 で実施）

### Step 6 以降（未着手）

1. ブラウザ検証（所属切り替え・ブランド/法人選択・会社メール分割入力・保存・再送・企業認証状態表示・T-36〜T-71 の再利用＋追加項目・DC-01〜DC-10）

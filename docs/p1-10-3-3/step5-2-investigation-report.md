# P1-10-3-3 STEP5-2 指摘事項調査報告書

**作成日**: 2026-12-09
**対象**: STEP5-2 ブラウザ検証中のユーザー指摘5件
**制約**: 調査・設計案の提示のみ。コード変更・DB変更なし

---

## A：未登録ブランドのFCチェック

### 現状

[page.tsx:851](../../src/app/salesperson/register/page.tsx#L851) の条件:

```tsx
{!isBrandOther && isBrandSelected && (
  /* FCチェックトグル */
)}
```

未登録ブランド（`isBrandOther = true`）選択時はFCチェックが**非表示**になる。

### 原因

STEP4の設計時点で「未登録ブランドはFC判定不要」と判断していた。company_brandsにレコードがないため、FC/非FCの自動推定ができないことが理由。

### 変更案の影響分析

#### フロントエンド（page.tsx）

| 変更点 | 内容 |
|--------|------|
| FCチェック表示条件 | `!isBrandOther && isBrandSelected` → `isBrandSelected`（未登録ブランドでも表示） |
| `companiesForBrand` 導出値 | 未登録ブランド時の絞り込み不要（全社表示のまま）→ FCチェックON時はFC関係の会社のみ表示するか、全社表示のままか要判断 |
| `isFcMode` 自動推定 | company_brandsに関係がないため自動推定不可 → `false` のまま → 手動切替のみ |

**問題**: 未登録ブランドでFC=ONの場合、company_brandsに関係がないため会社の絞り込みが不可能。全社表示のままとするか、「その他・未登録法人」のみとするか要判断。

#### バックエンドAPI（register-profile route.ts）

変更不要。FC区分は現在DBに保存されていない（画面上の絞り込み用の一時的な状態）。

#### DB

**現状**: salesperson_profilesにFC区分を保存するカラムは存在しない。

**FC区分をDBに保持する場合の選択肢**:

| 案 | 方法 | メリット | デメリット |
|----|------|----------|------------|
| 1 | カラム追加なし | 変更最小 | FC区分がDB上で不明。管理者が所属形態を判別できない |
| 2 | `relationship_type` カラム追加 | FC/非FC/unknownを明示的に記録可能 | migration追加。認証対象5項目への追加要否の判断が必要 |
| 3 | company_brandsの照合結果で推定 | カラム追加不要 | 未登録ブランド×登録済み法人の場合は推定不可 |

#### 認証（confirm_company_email RPC）

変更不要。FC区分はRPCの自動認証判定に使用されていない（ブランド×法人の存在確認のみ）。

### 推奨方針

1. **FCチェック表示**: 未登録ブランドでも表示する（ユーザー指摘どおり）
2. **法人絞り込み**: 未登録ブランド + FC=ONの場合は**全社表示**のまま（company_brandsに関係がないため絞り込み不可）
3. **DB保存**: 今回は見送り（カラム追加の判断はP1-10-3-4以降）
4. **API**: 変更不要

### ユーザー承認が必要な判断

- 未登録ブランド + FC=ONの場合の法人一覧の表示方法（全社表示 or 「その他・未登録法人」のみ）
- FC区分のDB保存の要否とタイミング

---

## B：住宅ブランドと所属法人の違いが分かりにくい

### 現状

[page.tsx:811](../../src/app/salesperson/register/page.tsx#L811):
```
住宅ブランド *
```

[page.tsx:868](../../src/app/salesperson/register/page.tsx#L868):
```
所属法人 *
```

補足説明はなし。

### 変更案

ラベルと補足の変更のみ。入力分岐・バリデーション・API・DBに変更なし。

| 項目 | 現状 | 変更後 |
|------|------|--------|
| ブランドラベル | `住宅ブランド` | `勤務先の住宅ブランド` |
| ブランド補足 | なし | `お客様に住宅を販売する際に使用しているブランド名` |
| 法人ラベル | `所属法人` | `勤務先の正式な会社名（法人名）` |
| 法人補足 | なし | `雇用契約書や給与明細などに記載されている会社名` |

### 修正対象ファイル

- `src/app/salesperson/register/page.tsx`（ラベル2箇所 + 補足テキスト2箇所の追加）

### DB変更

不要。

### 影響範囲

なし（表示文言のみ）。

---

## C：会社メールアドレス入力欄が小さい

### 現状

[page.tsx:905-911](../../src/app/salesperson/register/page.tsx#L905-L911):
```tsx
<input
  ...
  className="w-28 flex-shrink-0 border ..."
/>
```

アカウント名入力は `w-28`（7rem = 112px）固定幅。ドメイン部分は `flex-1 min-w-0` で残りスペースを使用。

### 問題点

1. **PCでの幅不均等**: アカウント名が112px固定、ドメインが残り全幅。長いアカウント名（例: `reimagining.home.lab`）が見切れる
2. **スマートフォンでの操作性**: 横並びのまま、どちらも狭くなる

### 変更案

| 環境 | 現状 | 変更後 |
|------|------|--------|
| PC（sm以上） | アカウント `w-28`、ドメイン `flex-1` | 両方 `flex-1`（均等幅） |
| スマートフォン | 横並び `flex` | 縦並び `flex flex-col sm:flex-row` |
| `@` 記号 | 横並び中央 | PC: 横並び中央（現状維持）、スマホ: 左寄せ表示 |

### 修正対象ファイル

- `src/app/salesperson/register/page.tsx`（メール入力欄のCSS変更。全4パターンの入力UI）

### 影響箇所

ドメイン選択UI（1件自動選択、1件カスタム、複数件プルダウン、自由入力）の4パターンすべてで幅変更が必要。

### DB変更

不要。

---

## D：無所属営業の登録対応

### 現状の制約

#### 1. salesperson_profilesの必須制約

[register-profile route.ts:142-143](../../src/app/api/salesperson/register-profile/route.ts#L142-L143):
```typescript
if (!isOtherCompany && !companyId) {
  return NextResponse.json({ error: '会社を選択してください' }, { status: 400 })
}
```

**APIレベルで法人選択が必須**。`company_id` も `application_company_name`（`__other__` 経由）も未指定の場合は 400。

#### 2. 会社メールアドレスの必須チェック

[register-profile route.ts:105-107](../../src/app/api/salesperson/register-profile/route.ts#L105-L107):
```typescript
if (!EMAIL_PATTERN.test(companyEmail) || companyEmail.length > 254) {
  return NextResponse.json({ error: '会社メールアドレスを入力してください' }, { status: 400 })
}
```

**会社メールもAPIレベルで必須**。

#### 3. DB制約（NOT NULL）

salesperson_profilesテーブルで `company_name` が NOT NULL かどうかは migration から明示的に確認できないが、現行APIが `companyName` を常に設定しているため、DBの NOT NULL 制約の有無を dev SQL Editor で確認する必要がある。

#### 4. confirm_company_email（所属認証RPC）

[migration 20261209000000:133-134](../../supabase/migrations/20261209000000_p1_10_3_3_auth_brand_check.sql#L133-L134):
```sql
v_can_auto_verify :=
  v_company_id IS NOT NULL
```

`company_id IS NOT NULL` が自動認証の前提条件。無所属（company_id = NULL）の場合は自動認証されない。

#### 5. safe_salesperson_profiles VIEW

```sql
WHERE sp.status = 'active' AND sp.is_visible = true
```

無所属営業は「施主向け一般公開不可」の仕様案のため、`status = 'active'` にしないか、`is_visible = false` にすることで VIEW から除外される。

#### 6. QR口コミ受付

```sql
AND sp.status IN ('pending', 'active', 'admin_hidden')
```

口コミ受付は `status` のみで判定。無所属でも `pending` / `active` / `admin_hidden` なら口コミは受付可能。

### データ構造の比較

#### 案1: 既存カラムの活用（is_affiliated フラグ追加なし）

| 項目 | 無所属時の値 |
|------|-------------|
| `brand_id` | NULL |
| `application_brand_name` | NULL（特定センチネル値は使わない） |
| `company_id` | NULL |
| `application_company_name` | NULL |
| `application_email` | NULL or 個人メール（要検討） |
| `company_email_verified_at` | NULL |
| `is_verified` | false |
| `status` | 'pending'（公開不可のため active にしない） |
| `is_visible` | false |

**問題点**:
- **既存のNULL値との区別が不可能**。レガシー営業（P1-10以前の brand_id = NULL）や、入力途中の pending 営業と区別できない
- 管理画面で「無所属」と「未入力」を識別できない
- `status = 'pending'` では口コミ収集可能だが、管理者が pending 一覧から見つけて誤って承認操作する可能性がある

#### 案2: affiliation_status カラム追加

```sql
ALTER TABLE salesperson_profiles
  ADD COLUMN affiliation_status text NOT NULL DEFAULT 'affiliated'
  CHECK (affiliation_status IN ('affiliated', 'unaffiliated'));
```

| 項目 | affiliated（所属あり） | unaffiliated（無所属） |
|------|----------------------|----------------------|
| `affiliation_status` | 'affiliated' | 'unaffiliated' |
| `brand_id` | UUID or NULL | NULL |
| `application_brand_name` | text or NULL | NULL |
| `company_id` | UUID or NULL | NULL |
| `application_company_name` | text or NULL | NULL |
| `application_email` | 必須 | NULL許容 |
| `company_email_verified_at` | 設定可能 | NULL（対象外） |
| `is_verified` | 判定結果 | false固定 |
| 自動認証（confirm RPC） | 通常判定 | スキップ（company_id = NULL で非該当） |
| safe_salesperson_profiles | status=active + is_visible=true | 除外（status ≠ active or is_visible = false） |
| QR口コミ受付 | status条件のみ | status条件のみ（受付可能） |
| 管理画面 | 現行表示 | 「無所属」ラベル追加 |

**メリット**:
- レガシーNULLとの明確な区別（`DEFAULT 'affiliated'` で既存データは全て所属あり）
- CHECK制約でDBレベルの整合性保証
- 管理画面での識別が容易

**デメリット**:
- migration追加が必要
- 認証対象5項目に追加するかの判断が必要（追加するとリセットトリガーの対象になる）
- 転職→再所属の状態遷移ロジックが必要

#### 案3: ブランド選択肢にセンチネル値（`__unaffiliated__`）

フロントエンドのブランド選択で「現在無所属（元住宅営業）」を選べるようにし、APIでは `brand_id = NULL, application_brand_name = NULL` として保存。区別は別カラム。

→ 実質的に案2と同等。フロントのUI区分は案2でも同様に実装可能。

### 推奨: 案2（affiliation_status カラム追加）

理由:
- 既存NULL値との安全な区別
- DB制約による整合性保証
- 将来の状態遷移（転職・退職・再所属）に対応可能

### 影響範囲の詳細

| # | 対象 | 変更内容 | 優先度 |
|---|------|----------|--------|
| 1 | migration（DDL） | `affiliation_status` カラム追加 + CHECK制約 + DEFAULT 'affiliated' | 必須 |
| 2 | register-profile route.ts | 無所属時の法人・メール必須チェックをスキップ。`affiliation_status` の保存 | 必須 |
| 3 | page.tsx（登録画面） | ブランド選択の3区分UI。無所属時の法人・メール入力欄非表示 | 必須 |
| 4 | confirm_company_email RPC | 変更不要（company_id = NULLで自動認証スキップ済み） | 不要 |
| 5 | invalidate_tokens_on_affiliation_change | affiliation_status変更時のトークン失効追加要否の判断 | 要検討 |
| 6 | prevent_salesperson_company_change | affiliation_status変更のブロック要否の判断 | 要検討 |
| 7 | safe_salesperson_profiles VIEW | 変更不要（status/is_visibleで除外される） | 不要 |
| 8 | QR口コミ受付 | 変更不要（status条件のみ） | 不要 |
| 9 | 管理画面（admin/page.tsx） | 無所属営業の識別ラベル表示 | 推奨 |
| 10 | ダッシュボード | 無所属状態の表示・転職/再所属導線 | 後続 |
| 11 | 所属5項目の変更検知（route.ts） | affiliation_status変更を検知対象に含めるか判断 | 要検討 |
| 12 | signup route.ts | 変更不要 | 不要 |

### 転職・退職・再所属の状態遷移

```
所属あり(affiliated) → 退職 → 無所属(unaffiliated)
  - affiliation_status = 'unaffiliated'
  - brand_id/company_id/application_email → NULL
  - company_email_verified_at → NULL
  - is_verified → false
  - status → 'pending'（activeから戻す or 維持）
  - is_visible → false
  - QR口コミ: 受付可能（status = 'pending'）
  - 過去の口コミ: 保持（anonymous_reviewsのsalesperson_idは維持）

無所属(unaffiliated) → 転職 → 所属あり(affiliated)
  - affiliation_status = 'affiliated'
  - brand_id/company_id/application_email → 新しい値
  - 会社メール認証を再実施
  - 認証完了後にstatus → 'active'（自動or管理者承認）

```

### 認証迂回・不正公開の防止

| リスク | 対策 |
|--------|------|
| 無所属営業が公開VIEWに出る | status ≠ 'active' or is_visible = false で除外 |
| 無所属からの直接active化 | 管理者承認でもcompany_id=NULLならis_verified=false → safe_viewのis_verified条件は現在なし（VIEWで is_verified を表示するが WHERE には未使用）→ status/is_visibleで防御 |
| 無所属のまま会社メール認証 | application_email=NULLなら送信API拒否。company_id=NULLならRPCで自動認証スキップ |
| 無所属マーク後にactiveのまま | affiliation_status変更時にstatus/is_visibleを強制リセットするトリガーorAPI制約 |

### ユーザー承認が必要な判断

1. **無所属をP1-10-3-3のスコープに含めるか、後続工程とするか**
2. affiliation_status カラムの追加方針
3. 無所属営業の `status` の扱い（pending固定 / 新statusの追加 / active + is_visible=false）
4. 退職時の既存口コミの扱い（表示継続 / 非表示化）
5. 無所属からの再所属時のstatus遷移ルール

---

## E：認証メール未着

### ユーザー報告

入力した会社メールアドレス: `ie.hitooshi+sales02@gmail.com`
現象: OTP認証メールが届かない

### 調査結果

#### 認証処理の種別の特定

営業登録画面には**2種類の認証メール**がある:

| 認証 | 送信タイミング | 送信方法 | 宛先 |
|------|---------------|----------|------|
| **Supabase Auth OTP** | Step1「確認メールを送る」押下時 | Supabase Auth `resend({ type: 'signup' })` | ログイン用メール |
| **会社メール確認** | Step2「登録する」押下後に自動送信 | `POST /api/salesperson/company-email/send` → Resend API or mock outbox | 会社メール（`application_email`） |

**ユーザーが言及した `ie.hitooshi+sales02@gmail.com` は**:
- Step1でログイン用メールとして入力した場合 → **Supabase Auth OTP** が送られる
- Step2で会社メールとして入力した場合 → **会社メール確認** が送られる

#### ケース1: Supabase Auth OTP が届かない場合

**送信処理**:
[signup route.ts:160-167](../../src/app/api/salesperson/signup/route.ts#L160-L167):
```typescript
const { error: resendError } = await anon.auth.resend({
  type: 'signup',
  email: emailStr,
  options: {
    emailRedirectTo: `${process.env.NEXT_PUBLIC_SITE_URL}/salesperson/register`,
  },
})
```

**考えられる原因**:

1. **Supabase Auth のメール送信制限**: dev環境のSupabase Authはビルトインのメール送信（Supabase自体のSMTP）を使用しているため、送信レート制限（1分間に3通等）に達した可能性
2. **Gmailプラスアドレス**: `ie.hitooshi+sales02@gmail.com` はGmailのプラスアドレス。Supabase Authは正規化せずそのまま送信する。Gmail側では `ie.hitooshi@gmail.com` の受信箱に届くが、**迷惑メールフォルダ**に振り分けられる可能性が高い
3. **既存ユーザー**: 同じメールアドレスで既にアカウントが存在する場合、`createUser` は失敗し、`resend` による再送を試みる。ただし、確認済みユーザーには再送しない設計のため、既に確認済みの場合は**OTPが送られない**（signup route.ts:130-131の `!lookupData.is_confirmed` 条件）
4. **dev環境のOTP確認方法**: dev Supabase Auth ログで確認可能。Dashboard > Authentication > Users でユーザーの確認状態を確認

#### ケース2: 会社メール確認が届かない場合

**送信処理**:
[companyEmailVerification.ts:44-53](../../src/lib/companyEmailVerification.ts#L44-L53):
```typescript
const outbox = mockOutboxPath()
if (outbox) {
  try {
    await appendFile(outbox, JSON.stringify({ to, subject, url, sentAt: ... }) + '\n')
    return true
  } catch { ... }
}
```

**dev環境での動作**:
- `NODE_ENV = 'development'` かつ `COMPANY_EMAIL_MOCK_OUTBOX` が設定されている
- **mock outbox パス**: `C:/Users/yuta/AppData/Local/Temp/eraberu-mock-outbox.jsonl`
- 実際のメール送信（Resend API）は**実行されない**。mock outbox にJSONLとして出力されるのみ
- つまりdev環境では会社メール確認メールは**実際には届かない（正常動作）**

#### 結論

| 認証 | dev環境での動作 | 正常/不具合 |
|------|----------------|-------------|
| Supabase Auth OTP | Supabase Authが実際にメール送信を試みる | 要確認（下記参照） |
| 会社メール確認 | mock outbox に書き込み。実メール送信なし | **正常動作** |

**Supabase Auth OTPの確認手順**:

1. dev Supabase Dashboard > Authentication > Users で `ie.hitooshi+sales02@gmail.com` のユーザー状態を確認
2. 確認済み（`email_confirmed_at` あり）の場合: OTPは再送されない（正常動作）。ログイン画面からログインしてStep2へ進む
3. 未確認の場合: Dashboard > Authentication > Logs でOTPメールの送信ログを確認
4. 送信ログがない場合: レート制限、またはSupabase Auth設定の問題
5. 送信ログがある場合: Gmailの迷惑メールフォルダを確認

**dev環境でのOTP取得方法（メールが届かない場合の代替）**:
- Supabase Dashboard > Authentication > Users > 該当ユーザー > OTPを直接確認（APIログから）
- または Dashboard > SQL Editor で: `SELECT id, confirmation_token FROM auth.users WHERE email = 'ie.hitooshi+sales02@gmail.com';`（ただしOTP方式ではトークンの形式が異なるため、Auth Logsが確実）

---

## 総合推奨

### 修正対象ファイル一覧

| ファイル | 指摘 | 変更内容 |
|----------|------|----------|
| `src/app/salesperson/register/page.tsx` | A, B, C | FCチェック条件変更、ラベル・補足追加、メール入力幅CSS |
| `src/app/api/salesperson/register-profile/route.ts` | D | 無所属時の必須チェック分岐（Dを実施する場合） |
| migration（新規） | D | affiliation_status カラム追加（Dを実施する場合） |
| `src/app/admin/page.tsx` | D | 無所属営業ラベル（Dを実施する場合） |

### DB変更の必要性

| 指摘 | DB変更 |
|------|--------|
| A | 不要（FC区分のDB保存は後続判断） |
| B | 不要 |
| C | 不要 |
| D | **必要**（affiliation_status カラム追加を推奨） |
| E | 不要 |

### 推奨する実装順序

| 順序 | 指摘 | 理由 |
|------|------|------|
| 1 | B（ラベル変更） | 表示のみ。影響最小。即実装可能 |
| 2 | C（メール入力幅） | CSSのみ。影響最小。即実装可能 |
| 3 | A（FC表示条件） | フロントエンドのみ。FC=ONの法人表示方針を承認後に実装 |
| 4 | E（認証メール） | 調査完了。ユーザーに確認手順を案内 |
| 5 | D（無所属営業） | DB変更あり。仕様確定後に別工程として実施を推奨 |

### 追加テストケース案

| ID | 内容 | 該当指摘 |
|----|------|----------|
| T-16 | 未登録ブランド + FC=ON → 法人一覧表示 | A |
| T-17 | 未登録ブランド + FC=OFF → 法人一覧表示 | A |
| T-18 | ブランドラベル・法人ラベルの表示確認 | B |
| T-19 | 長いアカウント名のメール入力（PC/スマホ） | C |
| T-20 | 無所属選択 → 法人・メール入力欄非表示 | D |
| T-21 | 無所属 → 登録成功 → QR口コミ受付確認 | D |
| T-22 | 無所属 → 再所属 → 会社メール認証 | D |

### ユーザー承認が必要な仕様判断（まとめ）

1. **A**: 未登録ブランド + FC=ONの法人一覧表示方法
2. **A**: FC区分のDB保存の要否とタイミング
3. **D**: 無所属営業をP1-10-3-3のスコープに含めるか
4. **D**: affiliation_status カラム追加の方針
5. **D**: 無所属営業の status の扱い
6. **D**: 退職時の既存口コミの扱い
7. **D**: 再所属時の status 遷移ルール
8. **E**: dev環境でのOTP取得方法の確認（Dashboard確認で解決可能か）

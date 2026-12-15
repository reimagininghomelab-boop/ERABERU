# P1-10-3-3 STEP4 実装報告書

**対象ファイル**: `src/app/salesperson/register/page.tsx`  
**実施日**: 2026-12-09  
**ベース**: STEP3-3完了後の register-profile route.ts（ブランド対応済み API）

---

## 1. 実施内容

### 1-1. 追加した型・定数

| 追加 | 内容 |
|------|------|
| `type Brand` | `{ id: string; name: string }` |
| `type CompanyBrand` | `{ company_id: string; brand_id: string; relationship_type: string }` |
| `OTHER_BRAND_ID = '__other_brand__'` | 未登録ブランドのセンチネル値 |
| `CUSTOM_DOMAIN_SENTINEL = '__custom__'` | ドメインプルダウンの「その他」センチネル |
| `FC_RELATIONSHIP_TYPES` | `['franchise', 'sales_company']` |
| `NON_FC_RELATIONSHIP_TYPES` | `['operator', 'direct', 'group']` |

### 1-2. 追加した State

| State | 型 | 用途 |
|-------|----|------|
| `brands` | `Brand[]` | brands テーブルのデータ |
| `companyBrands` | `CompanyBrand[]` | company_brands テーブルのデータ |
| `brandsLoadError` | `boolean` | ブランド取得失敗フラグ |
| `selectedBrandId` | `string` | 選択ブランド（''=未選択, OTHER_BRAND_ID, UUID） |
| `applicationBrandName` | `string` | 未登録ブランド名入力 |
| `isLegacySalesperson` | `boolean` | brand未設定の既存pending営業（ブランド任意扱い） |
| `isFcModeManual` | `boolean \| null` | FC区分の手動設定（null=未操作=自動推定） |
| `companyEmailAccount` | `string` | メールのアカウント名部分 |
| `companyEmailDomain` | `string` | 承認済みドメイン選択値 |
| `companyEmailCustomDomain` | `string` | 手動入力ドメイン |
| `useCustomDomain` | `boolean` | 手動ドメイン入力モード |

**削除した State**: `companyEmail`（アカウント＋ドメイン分離に変更）

### 1-3. 追加した導出値

| 導出値 | ロジック |
|--------|---------|
| `isBrandOther` | `selectedBrandId === OTHER_BRAND_ID` |
| `isBrandSelected` | `selectedBrandId !== ''` |
| `isFcMode` | `isFcModeManual !== null` なら手動値。null なら company_brands から自動推定（FC専属かどうか） |
| `companiesForBrand` | ブランド未選択/未登録ブランド→全社。登録ブランド→FC区分で絞り込み |
| `selectedCompanyDomains` | 選択法人の `domains[]`（その他法人は `[]`） |
| `resolvedEmailDomain` | `useCustomDomain` なら `companyEmailCustomDomain`、そうでなければ `companyEmailDomain` |
| `computedCompanyEmail` | `account@resolvedDomain`（どちらか空なら `''`） |

### 1-4. データ取得の追加

`useEffect` で既存の companies 取得に加え、以下を追加：

```typescript
supabase.from('brands').select('id, name').order('name')
supabase.from('company_brands').select('company_id, brand_id, relationship_type')
```

### 1-5. `checkSession` の更新

- **ブランド復元**: `profile.brand_id` → `setSelectedBrandId(UUID)`。`profile.application_brand_name` → `setSelectedBrandId(OTHER_BRAND_ID)` + `setApplicationBrandName(名前)`。両方 null → `setIsLegacySalesperson(true)`
- **法人復元**: 既存ロジック維持（`company_id` or `application_company_name`）
- **メール復元**: `profile.application_email` を `@` で分割し、アカウント名を `setCompanyEmailAccount`、ドメインを `setCompanyEmailCustomDomain` に設定（`useCustomDomain=true`）
- **localStorage 旧データ削除**: `pending_company_id` / `pending_company_name` の removeItem を維持
- **削除**: 旧 `userMetadata` パラメータ（localStorage フォールバック廃止）

### 1-6. `isFcMode` の設計（useEffect 廃止）

FC区分の自動推定を **useEffect + setState（ESLint エラー）** ではなく、**導出値**として実装：

```typescript
const isFcMode = (() => {
  if (isFcModeManual !== null) return isFcModeManual   // ユーザー操作優先
  // company_brands から推定: FC専属（franchise/sales_company のみ）なら true
  const rels = companyBrands.filter(cb => cb.brand_id === selectedBrandId && cb.company_id === selectedCompanyId)
  return rels.some(r => FC_RELATIONSHIP_TYPES.includes(r.relationship_type)) &&
    !rels.some(r => NON_FC_RELATIONSHIP_TYPES.includes(r.relationship_type))
})()
```

- company_brands がまだ空（ロード中）の場合は `false`（通常）→ ロード後に正しい値に切り替わる
- ユーザーがFC切り替え操作をするとその値が `isFcModeManual` に保存され、以降は手動値が優先

### 1-7. 変更ハンドラーのリセット連鎖

| ハンドラー | リセット対象 |
|------------|------------|
| `handleBrandChange` | `applicationBrandName`・`isFcModeManual(null)`・`selectedCompanyId`・`companyNameInput`・ドメイン3種 |
| `handleFcModeChange` | `selectedCompanyId`・`companyNameInput`・ドメイン3種 |
| `handleCompanyChange` | `companyNameInput`・ドメイン3種。新規法人の domains 件数で`companyEmailDomain`初期値を自動設定 |
| `handleDomainSelect` | `companyEmailDomain`・`companyEmailCustomDomain`・`useCustomDomain` |

### 1-8. `handleProfileSubmit` の更新

**バリデーション順序**（新規 → 既存）:
1. ブランド: 非レガシーは必須。未登録ブランドはブランド名入力必須
2. 法人: 必須。その他法人は法人名入力必須
3. メール: アカウント名必須・ドメイン必須・形式チェック（EMAIL_PATTERN + 254文字以内）
4. 氏名・フリガナ（既存と同じ）

**リクエストボディのブランド項目**:
```typescript
// ブランドを選択した場合のみキーを含める
if (isBrandSelected) {
  brandPayload.brand_id = isBrandOther ? null : selectedBrandId
  brandPayload.application_brand_name = isBrandOther ? applicationBrandName.trim() : null
}
// レガシー（ブランド未選択）: キーを省略 → API 側で既存値（null）を維持
```

**publishOutlook の計算**:
- `isBrandOther` → `'review'`（未登録ブランド = 管理者確認必須）
- `isOtherCompany` → `'other'`
- 選択法人ドメイン一致 → `'auto'`
- ドメイン不一致 → `'review'`

### 1-9. Step2 の UI 入力順序

1. ✓ メールアドレス確認済みバナー
2. **住宅ブランド** 選択（brands プルダウン + その他入力）
3. **FC加盟店・地域販売会社チェック**（登録ブランド選択時のみ表示）
4. **所属法人** 選択（ブランド＋FC区分で絞り込み済み）+ その他法人名入力
5. **会社メールアドレス**（アカウント名 + ドメイン分離入力）
6. 認証案内（未登録ブランド/未登録法人/ドメイン不一致の場合のみ表示）
7. 基本情報（氏名・フリガナ・所属詳細）
8. 活動エリア
9. 保有資格
10. 会話スタイル
11. 得意分野
12. 自己紹介

### 1-10. ドメイン選択 UI

| 条件 | 表示 |
|------|------|
| ドメイン 0件 or その他法人 | 自由テキスト入力 |
| ドメイン 1件 (`!useCustomDomain`) | 承認済みドメインをテキスト表示 ＋「変更」ボタン |
| ドメイン 1件 (`useCustomDomain`) | テキスト入力 ＋「元に戻す」ボタン |
| ドメイン 複数件 | プルダウン（承認済み一覧 ＋「その他のドメイン」）|
| ドメイン 複数件 ＋ `useCustomDomain` | 上記プルダウン ＋ テキスト入力欄 |

---

## 2. レガシー互換性

- `isLegacySalesperson=true`（brand 未設定の既存 pending 営業）: ブランド選択が「任意」表示になり、未選択でも送信可能
- API リクエストでブランドキーを省略 → route.ts 側で `brandFieldsProvided=false` と判定し、既存の null 値を維持
- 法人・メールの復元ロジックは従来と同じ DB ベース（localStorage フォールバックを削除）

---

## 3. 設計上のポイント

### useEffect 内 setState を回避した設計

ESLint `react-hooks/set-state-in-effect` エラーを避けるため：

- **FC区分の自動推定**: useEffect + `setIsFcMode` → `isFcMode` を導出値として計算（`isFcModeManual` が null の間は company_brands から推定）
- **ドメイン照合**: useEffect + `setCompanyEmailDomain` → 復元時は常に `useCustomDomain=true` で保存。ユーザーが「元に戻す」を押すと承認済みモードに切り替わる

### 復元後のリセット干渉防止

checkSession 内では `handleBrandChange` などのリセットハンドラーを呼ばず、直接 setState を使って復元する。ユーザー操作時のみリセット連鎖が発生する。

---

## 4. TypeScript・ESLint チェック結果

- `npx tsc --noEmit`: エラーなし
- `npx eslint src/app/salesperson/register/page.tsx --max-warnings=0`: エラーなし・警告なし

---

## 5. 次工程

| 工程 | 内容 |
|------|------|
| **STEP5** | dev 機能検証（5-1〜5-4）|
| **STEP5-1** | 検証準備（環境確認・シナリオ整理・テスト計画書作成）|
| **STEP5-2** | ブラウザ機能検証（UI/フォーム/API連携）|
| **STEP5-3** | API・認証・競合検証（Supabase直接・trigger/RPC確認）|
| **STEP5-4** | テストデータクリーンアップ |
| **STEP6** | 最終報告・記録更新 |
| **P1-10-3-4** | 会社管理画面実装 |
| **P1-10-4** | dev 統合 E2E（本番 migration 適用・本番デプロイを**含めない**）|
| **P1-10-5** | 本番反映準備・反映（migration 適用・デプロイ）|
| **P1-10-6** | 本番検証・記録更新 |

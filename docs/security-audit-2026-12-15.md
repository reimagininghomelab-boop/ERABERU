# セキュリティ統合検証レポート（2026-12-15）

## 目的
2026-12-24 安全な一般公開・有料化に向けた既存実装のセキュリティ確認。

---

## 1. 確認済み項目（問題なし）

### 1-1. safe_salesperson_profiles VIEW
- **WHERE条件**: `status = 'active' AND is_visible = true AND affiliation_status = 'affiliated'` ✅
- **profile_image_url**: `NULL::text`（実カラム値を公開しない） ✅
- **列数**: 14列（forbidden columns 含まず） ✅
- **根拠**: migration `20261210000000` lines 333-356

### 1-2. P1-9 有料開示セキュリティ
- **is_salesperson_viewable_by_buyer**: `status='active' AND affiliation_status='affiliated'`、SECURITY DEFINER、`search_path=''`、authenticated のみ EXECUTE ✅
- **get_unlocked_salesperson_profile / get_my_unlocked_salesperson_profiles**: 同条件追加済み ✅
- **get_salesperson_name_for_reviewer**: 同条件 + anon/PUBLIC EXECUTE 剥奪 + search_path='' ✅
- **anonymous_reviews RLS "unlocked buyers"**: `status='visible' + unlocked_profiles + is_salesperson_viewable_by_buyer` ✅
- **contract_reviews RLS**: `is_approved=true + unlocked_profiles + is_salesperson_viewable_by_buyer` ✅
- **dev検証**: 14/14 PASS（docs/p1-9/verification.sql）

### 1-3. anonymous_reviews 列権限
- **テーブルレベル SELECT**: authenticated から剥奪済み ✅
- **user_id / email_hash / qr_token / ip_address**: authenticated から SELECT 剥奪済み ✅
- **snapshot_company_id / snapshot_company_name / snapshot_brand_id / snapshot_brand_name / snapshot_affiliation_status**: authenticated への GRANT なし → REST API で読取不可 ✅
- **review_brand_name / review_brand_status**: authenticated に SELECT GRANT（P1-12） ✅
- **営業詳細ページ**: review_brand_name, review_brand_status のみ取得（snapshot列を含まない） ✅
- **根拠**: migration `20261216000000` line 78、salesperson/[id]/page.tsx line 131

### 1-4. P1-12 口コミデータ基盤
- **submit_email_verified_review（9引数）**: SECURITY DEFINER、`search_path=''`、service_role のみ EXECUTE ✅
- **submit_authenticated_review（13引数）**: SECURITY DEFINER、`search_path=''`、authenticated のみ EXECUTE ✅
- **旧RPCシグネチャ**: 3件すべて DROP 済み（get_salesperson_by_qr_token(text)、submit_email_verified_review 6引数、submit_authenticated_review 10引数） ✅
- **ブランド検証**: confirmed/other/unknown のみ受付、brand_id 存在確認あり ✅
- **スナップショット**: RPC 内で salesperson_profiles + companies + brands から自動取得 ✅
- **CHECK制約**: 3件（status_check / brand_consistency_check / review_brand_consistency_check） ✅
- **get_review_target_brand**: authenticated のみ EXECUTE（PUBLIC 剥奪） ✅
- **dev検証**: TOTAL=14 PASS=13（T-08 は別CHECK制約で拒否=正常動作）

### 1-5. P1-10 無所属営業保護
- **CHECK制約**: `unaffiliated_consistency_check`（unaffiliated → `status IS DISTINCT FROM 'active'`） ✅
- **prevent_salesperson_company_change トリガー**: authenticated/anon は所属情報9列の変更不可 ✅
- **invalidate_tokens_on_affiliation_change**: 所属変更時にトークン失効 ✅
- **dev検証**: STEP5-2-3 67/67 PASS

### 1-6. API ルート認証
以下の全ルートで `auth.getUser()` による認証確認済み:
- `/api/salesperson/signup` ✅（レート制限 RPC あり）
- `/api/salesperson/register-profile` ✅（Cookie SSR + account_type='salesperson' 確認）
- `/api/salesperson/company-email/send` ✅（本人プロフィールの会社メールのみ送信）
- `/api/salesperson/company-settings` ✅（Cookie SSR + account_type + 楽観ロック）
- `/api/review/submit-email-verified` ✅（access_token + email_confirmed_at）
- `/api/review/submit-authenticated` ✅（Bearer token + email_confirmed_at）
- `/api/review/link-to-user` ✅
- `/api/ai/auto-regenerate` ✅（AI_INTRO_PAUSED = true + auth.getUser()）
- `/api/ai/generate-own-intro` ✅（AI_INTRO_PAUSED = true + auth.getUser()）
- `/api/ai/sales-intro` ✅（AI_INTRO_PAUSED = true + auth.getUser()）

トークンベース認証（設計上正当）:
- `/api/salesperson/company-email/verify` ✅（トークンハッシュ → confirm_company_email RPC）

### 1-7. 停止フラグ
- **UNLOCK_PAUSED = true**: create-checkout-session Edge Function（503）+ salesperson/[id]/page.tsx ✅
- **OFFERS_PAUSED = true**: offers/create/route.ts + salesperson/[id]/page.tsx ✅
- **AI_INTRO_PAUSED = true**: auto-regenerate + generate-own-intro + sales-intro ✅

### 1-8. Edge Function (create-checkout-session)
- Bearer token → auth.getUser() ✅
- UNLOCK_PAUSED = true（503） ✅
- anon key で safe_salesperson_profiles を参照（VIEW が境界） ✅

### 1-9. brands テーブル
- RLS 有効、SELECT: anon + authenticated に列限定 GRANT ✅
- 公開参照データとして適切 ✅

### 1-10. service_role の使用範囲
既存ルートの service_role 使用は以下に限定。全て API ルート内で呼び出し元認証を実施後に使用:
- register-profile（INSERT/UPDATE → 本人認証+account_type確認後）
- company-email/send（issue_company_email_verification RPC → 本人認証後）
- company-email/verify（confirm_company_email RPC → トークン認証）
- company-settings（UPDATE → 本人認証+account_type確認+楽観ロック後）
- submit-email-verified（submit_email_verified_review RPC → access_token認証後）

---

## 2. 発見事項

### A：一般公開前に修正必須（完了済み）

#### A-1. `/api/ai/chat/route.ts` — 認証なし・停止フラグなし → **2026-12-15 修正済み**
- **問題**: 未認証ユーザーが直接呼び出し可能。レート制限なし。
- **影響**: OpenAI API トークンの不正消費。公開後にエンドポイント URL が発見されれば濫用リスク。
- **修正**: `AI_CHAT_PAUSED = true` を追加。停止フラグが最初に評価され、OpenAI APIに到達しない。
- **ファイル**: [src/app/api/ai/chat/route.ts](src/app/api/ai/chat/route.ts)

#### A-2. `/api/ai/match-agents/route.ts` — 認証なし・停止フラグなし → **2026-12-15 修正済み**
- **問題**: 同上。加えて body.agents に営業データ（company_name, area_prefecture, bio 等）を受け取るが、これらは safe_salesperson_profiles 由来の公開データであり情報漏洩ではない。
- **影響**: OpenAI API トークンの不正消費。
- **修正**: `AI_CHAT_PAUSED = true` を追加。同上。
- **ファイル**: [src/app/api/ai/match-agents/route.ts](src/app/api/ai/match-agents/route.ts)

#### A-3. 本番反映前 dev 統合検証
- **状態**: P1-9・P1-10・P1-12 は個別に dev 検証済みだが、3件の migration を統合適用した状態での検証は未実施。
- **修正案**: 追加検証 SQL（後述 §3）を dev で実行し、cross-cutting の権限・制約を確認する。
- **備考**: 未検証であり問題の存在が確認されたわけではない。

### B：有料化前に修正必須

該当なし。UNLOCK_PAUSED / OFFERS_PAUSED が true のため、有料化関連のフローは全て停止中。

### C：公開後対応可能

#### C-1. `get_salesperson_by_qr_token` の search_path
- **現状**: `SET search_path TO 'public'` + 非修飾テーブル名
- **推奨**: `SET search_path = ''` + 完全修飾名（他の SECURITY DEFINER RPC と統一）
- **リスク**: Supabase 環境では public スキーマは管理者のみ操作可能。実質的リスクなし。
- **修正時期**: 次回 RPC 改修時（P1-11 等）

#### C-2. P1-2 口コミモデレーション3軸分離
- 未実装だが、現行の `status = 'visible'` / admin 手動管理で一般公開は可能。
- 不正口コミリスクは QR + メール認証（IP・email_hash 記録）で緩和済み。

#### C-3. P1-6 口コミ認証省略項目
- 本番 OTP テンプレートの確認は本番統合 E2E に含める。

---

## 3. 追加検証 SQL

ファイル: [docs/cross-cutting-verification.sql](docs/cross-cutting-verification.sql)

P1-9・P1-10・P1-12 の個別検証を補完する cross-cutting 検証（権限・列 GRANT・VIEW 定義・旧 RPC 残留確認）。
dev SQL Editor で実行。読み取り専用。

**実行結果（2026-12-15）**: TOTAL=14 PASS=14 FAIL=0 ✅
- V-01〜V-14 すべて PASS
- V-14 の初回 FAIL は検証 SQL の制約名誤記による。DB 制約の欠落ではなし

---

## 4. 修正済み内容（2026-12-15）

### A-1 / A-2（コード変更のみ・DB 変更なし）

`/api/ai/chat/route.ts` と `/api/ai/match-agents/route.ts` に `AI_CHAT_PAUSED = true` を追加。
停止フラグが `export async function POST` 内の最初の判定として機能し、OpenAI API 呼び出しに到達しない。

**解除条件（将来）**:
- 適切な認証・利用資格確認（`auth.getUser()` またはそれと同等）
- レート制限
- 利用量・コスト制限
- 入力値検証
- 不正利用対策
- 公開前の実動作検証

---

## 5. TODO 更新

別途 TODO.md を更新。変更点:
- P1-2・P1-6・P1-13 のセキュリティ関連部分の扱いを注記
- A-1/A-2（AI ルート認証）を A に追加
- A-3（dev 統合検証）を A に追加
- 停止フラグ解除を独立した判断項目に整理
- 相談機能・AI 紹介文は有料化必須条件にしない旨を記載

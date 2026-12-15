# P1-10-3-3 STEP5 dev機能検証 テスト計画書

**作成日**: 2026-12-09  
**対象工程**: STEP5-2（ブラウザ検証）・STEP5-3（API/DB検証）  
**環境**: dev（Supabase `iesvkpkvuylkgqxdikbi`）・`npm run dev`  
**制約**: 既存営業7件は原則変更不可。テストメールは架空アドレスのみ。

---

## テストデータ（代表ケース）

### ブランド代表

| ブランドキー | ブランド名 | business_model | 備考 |
|---|---|---|---|
| B002 | アイ工務店 | direct | 非FC専用。R002との relationship_type=operator |
| B010 | ユニバーサルホーム | franchise | 直営(R010=direct)+FC(S045/S047=franchise)混在 |
| B001 | アイフルホーム | franchise | FC専用。S048/S049=franchise |
| B020 | セキスイハイム | group_sales | sales_company。S001〜S015=sales_company |

### 会社代表

| 会社キー | 会社名 | ドメイン | B010との関係 |
|---|---|---|---|
| R010 | ユニバーサルホーム株式会社 | univa-e.jp | direct（非FC） |
| S045 | 株式会社アローズ | （空） | franchise（FC） |
| R002 | アイ工務店株式会社 | ai-koumuten.co.jp | operator（非FC） |
| S001 | 北海道セキスイハイム株式会社 | sekisui.com | sales_company（FC） |
| S048 | 伊藤建設株式会社 | （空） | B001 franchise（FC） |

### メール・テスト用架空アドレス

- 架空メール: `test-step5-{n}@example.com`（投稿後に削除）
- dev mock outbox パス: `.env.development.local` の `COMPANY_EMAIL_MOCK_OUTBOX` 参照

---

## STEP5-2 ブラウザ機能検証

### T-01 ブランド一覧取得・表示

| 項目 | 内容 |
|------|------|
| **目的** | brands テーブルの全20件がブランドプルダウンに表示される |
| **前提** | dev環境（npm run dev）で `/salesperson/register` を開く |
| **操作** | ブランドプルダウンを開く |
| **期待結果** | アイフルホーム・アイ工務店・タマホーム等20件が表示される。「その他・未登録ブランド」が末尾に存在する |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

### T-02 未登録ブランド選択 → FC区分表示（2026-12-09 仕様変更）

> STEP5-2 指摘A により期待結果を変更した（[step5-2-spec-decisions.md](./step5-2-spec-decisions.md) §3-A）。旧期待結果「FCチェック非表示」は廃止。

| 項目 | 内容 |
|------|------|
| **目的** | `selectedBrandId === OTHER_BRAND_ID` のとき FC区分の入力欄が表示され、全法人から選択・直接入力できることを確認 |
| **操作** | ブランド「その他・未登録ブランド」を選択 |
| **期待結果** | ① ブランド名の入力欄が表示される ② FC区分の2択ラジオボタンが**表示される**（未選択状態） ③ 法人の絞り込み入力とプルダウンで全法人から選択でき、「その他・未登録法人」で直接入力できる |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

### T-03 非FC専用ブランド選択 → 非FC自動判定・optgroup表示（STEP5-2-5-2 更新）

> 旧期待結果（FCチェックトグル・法人フィルタリング）は廃止。法人はoptgroupで分類表示する新仕様に変更。

| 項目 | 内容 |
|------|------|
| **目的** | B002（アイ工務店）選択時に法人が `<optgroup label="本部・直営・グループ会社">` にR002のみ表示され、FC区分が「自動判定」として表示される |
| **テストデータ** | ブランド: B002（アイ工務店） |
| **操作** | 所属状況「在職中」を選択 → ブランド「アイ工務店」を選択 |
| **期待結果** | ① 法人プルダウンに `<optgroup label="本部・直営・グループ会社">` が表示され、R002（アイ工務店株式会社）が含まれる ② FC加盟店optgroupは表示されない ③ R002を選択すると「運営形態: 本部・直営・グループ会社（自動判定）」が表示される ④ FC区分ラジオボタンは表示されない（server_determined） ⑤ FCチェックトグルは存在しない |
| **確認SQL** | `SELECT name, company_key FROM companies WHERE company_key = 'R002';` |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

### T-04 FC+非FC混在ブランド（B010）→ optgroup分類・自動判定確認（STEP5-2-5-2 更新）

> 旧期待結果（FCチェックON/OFFによる法人フィルタリング）は廃止。法人をoptgroupで全表示し、選択後に自動判定する新仕様に変更。

| 項目 | 内容 |
|------|------|
| **目的** | B010（ユニバーサルホーム）選択時に法人が非FC/FC両optgroupに分かれて表示され、選択した法人によってFC区分が自動判定される |
| **テストデータ** | ブランド: B010（ユニバーサルホーム）、会社: R010（非FC）・S045（FC） |
| **操作** | ① ブランド「ユニバーサルホーム」を選択 ② 法人プルダウンを確認 ③ R010を選択 ④ 再度プルダウンを開いてS045を選択 |
| **期待結果** | ① optgroup「本部・直営・グループ会社」にR010（ユニバーサルホーム株式会社） ② optgroup「FC加盟店・地域販売会社」にS045（株式会社アローズ）・S047（有限会社神門組）が表示される ③ R010選択→「本部・直営・グループ会社（自動判定）」、FC区分ラジオなし ④ S045選択→「FC加盟店・地域販売会社（自動判定）」、FC区分ラジオなし ⑤ FCチェックトグルは存在しない |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

### T-05 承認ドメインあり会社 → publishOutlook=auto 表示

| 項目 | 内容 |
|------|------|
| **目的** | 会社のドメインと入力メールドメインが一致するとき「通常審査なし」相当の案内が表示される |
| **テストデータ** | ブランド: B002（アイ工務店）、会社: R002（アイ工務店株式会社）、メール: `test@ai-koumuten.co.jp` |
| **操作** | ① ブランド・会社を選択 ② メールアカウント `test` 入力 ③ ドメインプルダウンで `ai-koumuten.co.jp` 選択 |
| **期待結果** | 公開見通しに「自動公開」または審査なし相当の表示が出る |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要（保存しない） |

### T-06 ドメインなし会社 → publishOutlook=review 表示

| 項目 | 内容 |
|------|------|
| **目的** | ドメインが空の会社（S045等）選択時に「要審査」案内が表示される |
| **テストデータ** | ブランド: B010（ユニバーサルホーム）、会社: S045（株式会社アローズ）＊FC optgroupから選択、メール: `test@example.com` |
| **操作** | 上記設定でカスタムドメインに `example.com` 入力 |
| **期待結果** | 公開見通しに「審査あり」相当の表示が出る |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要（保存しない） |

### T-07 メールドメイン分離入力 → computedCompanyEmail 組み立て

| 項目 | 内容 |
|------|------|
| **目的** | account入力とdomain選択/入力から `account@domain` が正しく組み立てられる |
| **操作** | ① ドメインプルダウンあり: account=`tanaka`, domain=`tamahome.jp` ② カスタムドメイン: account=`sato`, domain=`example.co.jp` |
| **期待結果** | ① `tanaka@tamahome.jp` が表示される ② `sato@example.co.jp` が表示される |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

### T-08 新規営業登録（架空アカウント）→ プロフィール保存成功

| 項目 | 内容 |
|------|------|
| **目的** | 新規 signup → OTP認証 → register-profile API 呼び出しが成功する |
| **テストデータ** | 架空メール `test-step5-1@example.com`、ブランド B002、会社R002、フォーム全入力 |
| **操作** | ① `/salesperson/register` でフォーム入力・保存 ② dev OTP確認（Supabase auth メール確認） |
| **期待結果** | 保存成功メッセージ。salesperson_profiles にレコード挿入確認SQL |
| **確認SQL** | `SELECT id, name, brand_id, company_id, application_email, status FROM salesperson_profiles WHERE application_email LIKE '%test-step5-1%';` |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | |
| **クリーンアップ** | STEP5-4 でレコード削除・auth ユーザー削除 |

### T-09 未登録ブランド×カスタム会社 → 保存成功

| 項目 | 内容 |
|------|------|
| **目的** | `brand_id=null + application_brand_name` + `application_company_name` でAPIが受け付けることを確認 |
| **テストデータ** | 架空メール `test-step5-2@example.com`、ブランド「未登録ブランド」、ブランド名「テストブランドXYZ」、会社「その他」、会社名「テスト工務店ABC」 |
| **操作** | フォーム入力・保存 |
| **期待結果** | 保存成功。salesperson_profiles に `brand_id=null, application_brand_name='テストブランドXYZ'` で挿入 |
| **確認SQL** | `SELECT id, brand_id, application_brand_name, application_company_name FROM salesperson_profiles WHERE application_email LIKE '%test-step5-2%';` |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | |
| **クリーンアップ** | STEP5-4 でレコード削除・auth ユーザー削除 |

### T-10 レガシー営業互換（brand_id=null既存営業）

| 項目 | 内容 |
|------|------|
| **目的** | P1-10-3-3 以前に登録済みの営業（brand_id=null・application_brand_name=null）が登録画面を開いてもエラーにならない |
| **テストデータ** | 既存営業のアカウントでログイン（brand_id=null であることを確認SQL で事前確認） |
| **前提確認SQL** | `SELECT id, name, brand_id, application_brand_name FROM salesperson_profiles WHERE brand_id IS NULL AND application_brand_name IS NULL LIMIT 1;` |
| **操作** | 既存営業でログイン → `/salesperson/register` を開く |
| **期待結果** | ① エラーなく画面表示 ② ブランド欄に「任意」相当の表示（選択済みなし状態）③ 保存してもブランドキーが送られずAPIがnullを維持 |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | |
| **クリーンアップ** | 保存しない（既存データを変更しない）|

### T-11 会社メール確認メール送信 → mock outbox 確認

| 項目 | 内容 |
|------|------|
| **目的** | 「会社メールアドレス確認」ボタンが mock outbox にメールを出力する |
| **テストデータ** | T-08/09 で作成したテストアカウント。会社メール `test-step5-1@ai-koumuten.co.jp` |
| **操作** | 登録画面で「確認メール送信」ボタン押下 |
| **期待結果** | ① 画面に「確認メールを送信しました」表示 ② `COMPANY_EMAIL_MOCK_OUTBOX` に JSON エントリ出力（`to` フィールドに入力アドレス） |
| **実施者** | ユーザー（ブラウザ）＋ファイル確認 |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要（mockファイルへの追記） |

---

## STEP5-3 API・DB 直接検証（dev SQL Editor）

### T-12 confirm_company_email RPC 動作確認

| 項目 | 内容 |
|------|------|
| **目的** | `confirm_company_email` RPC が brand_check を含めて正常動作する |
| **テストデータ** | T-08 で作成したテストアカウントのUUID |
| **実施SQL** | Supabase dev SQL Editor で実行（読み取り専用確認） |
| **確認内容** | `SELECT status FROM company_email_verifications WHERE salesperson_id = '<T-08のUUID>' ORDER BY created_at DESC LIMIT 1;` → トークン存在確認 |
| **実施者** | ユーザー（dev SQL Editor） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

### T-13 prevent_salesperson_company_change トリガー確認

| 項目 | 内容 |
|------|------|
| **目的** | 既に `company_id` が設定済みの営業プロフィールに対して `company_id` を変更しようとすると BEFORE UPDATE トリガーがエラーを返す |
| **テストデータ** | T-08 で作成したテストアカウント（company_id設定済み） |
| **実施SQL** | （ユーザーが dev SQL Editor で実行）`UPDATE salesperson_profiles SET company_id = NULL WHERE id = '<T-08のUUID>' AND company_id IS NOT NULL;` → エラー確認 |
| **期待結果** | "会社は一度設定すると変更できません"等のエラーが返る（またはrowsAffected=0） |
| **実施者** | ユーザー（dev SQL Editor） |
| **PASS/FAIL** | |
| **クリーンアップ** | UPDATE失敗のため不要 |

### T-14 invalidate_tokens_on_affiliation_change トリガー確認

| 項目 | 内容 |
|------|------|
| **目的** | affiliation変更（brand_id/company_id/application_company_name 等）時に company_email_verifications トークンが無効化される |
| **テストデータ** | T-08 で作成したテストアカウント（T-11 でトークン作成済み前提） |
| **実施SQL** | （ユーザーが dev SQL Editor で実行）`UPDATE salesperson_profiles SET application_brand_name = '変更テスト' WHERE id = '<T-08のUUID>';` |
| **確認SQL** | `SELECT status FROM company_email_verifications WHERE salesperson_id = '<T-08のUUID>' ORDER BY created_at DESC LIMIT 1;` |
| **期待結果** | status が `invalidated` に変化している |
| **実施者** | ユーザー（dev SQL Editor） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要（テストアカウントはSTEP5-4で削除） |

### T-15 ブランド不一致チェック（confirm_company_email brand_check）

| 項目 | 内容 |
|------|------|
| **目的** | `migration 20261209000000` で追加した brand_check が、ブランドと無関係の会社メール確認を拒否する |
| **実施SQL** | Supabase dev SQL Editor で実行。T-09（未登録ブランド）のアカウントに対してRPCを呼ぶ |
| **確認内容** | 未登録ブランド（brand_id=null）の場合はブランドチェックがスキップ（エラーなし）されることを確認 |
| **実施者** | ユーザー（dev SQL Editor） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

---

## STEP5-2 追加テストケース（2026-12-09 指摘対応）

指摘A〜Eの対応（[step5-2-spec-decisions.md](./step5-2-spec-decisions.md)）の実装後に実施する。T-16〜T-35 はすべてユーザーによるブラウザ操作、または dev SQL Editor での確認。

| ID | 指摘 | 内容 | 期待結果 |
|---|---|---|---|
| T-16 | A | 未登録ブランドを選択し、FC区分を未選択のまま送信 | 「FC区分を選択してください」で送信できない |
| T-17 | A | 未登録ブランド＋FC区分＋法人の絞り込み入力で登録済み法人を選択して登録 | 保存成功。`application_brand_name`・`application_fc_type`・`company_id` が保存され、`brands`・`company_brands` に行が追加されない |
| T-18 | A | 未登録ブランド＋一覧にない法人を直接入力して登録 | 保存成功。`application_company_name` が保存される |
| T-19 | A | 登録済みブランド＋登録済み法人で、`company_brands` と矛盾する FC区分を API に直接送信 | 400 |
| T-20 | A | pending 営業が FC区分だけを変更 | 会社メール確認状態がリセットされ、未使用トークンが失効する |
| T-21 | B | 項目名と補足説明の表示 | 「勤務先の住宅ブランド」「勤務先の正式な会社名（法人名）」と各補足説明が表示される |
| T-22 | C | 長いアカウント名・長いドメインをドメイン入力4パターンで入力（PC幅・スマホ幅） | 見切れずに入力・確認できる。スマホ幅では縦並び（実装方針による） |
| T-23 | D | 所属状況「無所属」で新規登録 | ブランド・FC区分・法人・会社メールの欄が非表示。保存成功（`affiliation_status = 'unaffiliated'`・`status = 'pending'`・`is_verified = false`・所属列・`company_name`・会社メール・確認日時はすべて NULL・`is_visible` は登録時の既定値のまま変更されない（2026-12-09 R4 で訂正））。確認メールは送信されず、無所属用の完了案内が表示される |
| T-24 | D | 無所属のリクエストに所属項目を含めて API に直接送信 | 400 |
| T-25 | D | 会社メール確認済みの pending 営業が、所属ありから無所属に変更 | 所属列・`company_email_verified_at` が NULL になり、未使用トークンが失効する |
| T-26 | D | 無所属の pending 営業が所属ありに変更し、会社メールを確認 | 新規登録と同じ判定（ドメイン一致・ブランド関係ありなら自動公開、それ以外は管理者承認待ち） |
| T-27 | D | 画面で所属状況を切り替える | ブランド・FC区分・法人・会社メールの入力値がリセットされる |
| T-28 | D | 管理画面で無所属営業を表示 | 無所属として分類され、承認ボタンが表示されない |
| T-29 | D | dev SQL Editor で、無所属のテスト行を `active` / `is_verified = true` / `is_verified = NULL` / 確認日時あり / `company_name` あり にそれぞれ更新（`BEGIN; ... ROLLBACK;` で実行）。あわせて `is_visible = true` の無所属行が公開ビューに出ないことを確認 | 更新はすべて CHECK 制約違反で拒否される（NULL による迂回もできない）。`is_visible = true` の無所属行は `safe_salesperson_profiles` に0件（2026-12-09 R4 で訂正。`is_visible` は制約の対象外） |
| T-30 | D | 営業本人のブラウザの Supabase クライアントから `affiliation_status`・`application_fc_type` を直接 UPDATE | 42501 で拒否される |
| T-31 | D | 無所属の pending 営業に QR 口コミを投稿 | 受け付けられる。口コミ画面に以前の会社名が表示されない |
| T-32 | D | 無所属営業が公開ビュー・検索・相談受付の対象になるか | いずれにも含まれない |
| T-33 | D | 既存レガシー営業（ブランド未設定）の登録再開 | 所属状況は「所属あり」で表示。ブランド・FC区分を選択しなくても従来どおり保存できる |
| T-34 | E | dev で確認メールを送信 | 完了画面に「開発環境のため実際のメールは送信されていない」旨が表示される。応答・画面にトークン・確認リンクが含まれない |
| T-35 | E | `ie.hitooshi+sales02@gmail.com` の mock outbox の確認リンクで認証を完了（有効期限 2026-12-10 13:48 JST まで。2026-12-09 承認済み。**2026-12-09 15:53 JST PASS**。認証前後の状態が期待結果と一致。`company_email_verified = true`・`is_verified = false`・`status = pending`・トークン `used = true`。使用済みトークンの再利用拒否は後続検証へ。詳細: [step5-2-2-final-design.md](./step5-2-2-final-design.md) §10） | gmail.com は登録済み法人のドメインと一致しないため `verified_pending`（pending のまま、`company_email_verified_at` が設定される） |

---

## STEP5-4 クリーンアップ

テスト終了後に dev DB から削除するもの：

```sql
-- テストアカウント削除（dev SQL Editor で実行）
-- ※ auth.users の削除は Dashboard > Authentication > Users から行う
DELETE FROM salesperson_profiles
WHERE application_email LIKE '%test-step5-%@example.com'
   OR application_email LIKE '%test-step5-%@ai-koumuten.co.jp';
```

- auth.users からも同アドレスのユーザーを削除（Supabase Dashboard）
- mock outbox ファイルは残してよい。ただし確認リンク（トークンを含む）が記録されているため共有しない（2026-12-09 訂正。旧記載「機密情報なし」は誤り）

### 追加対象（2026-12-09 STEP5-2 で作成）

会社メール `ie.hitooshi+sales02@gmail.com` で作成した営業プロフィール1件と、その会社メール確認トークン・Auth ユーザー。特定方法・削除前の確認条件・削除手順は [step5-2-spec-decisions.md](./step5-2-spec-decisions.md) §8 に従う。**2026-12-09 訂正**: この営業には口コミが1件あり、営業プロフィールの削除で連鎖削除される。削除対象とする条件は [step5-2-2-final-design.md](./step5-2-2-final-design.md) §11 を正とし、口コミの作成経緯を確認できない場合は削除対象から除外する。メールアドレスの部分一致による一括削除は行わず、ID で特定して削除する。既存の営業7件・既存の口コミは対象に含めない。

---

## STEP5-2-5-3 追加テストケース（2026-12-11 STEP5-2-5-2 画面改修対応）

対象実装: `src/app/salesperson/register/page.tsx`（全面改修）・`register-profile/route.ts`（D3解消）・`admin/page.tsx`・`dashboard/page.tsx`・`review/[token]/page.tsx`・`company-email/verify/page.tsx`

### テストデータ準備（2026-12-11 完了）

| アカウント | Email | Auth UUID | Profile UUID | 状態 |
|---|---|---|---|---|
| TEST-A | test-step5-a@example.com | 644e8cab-359f-4e3f-95d4-ba8a60d24314 | 未作成 | account_type=salesperson・メール確認済み |
| TEST-B | test-step5-b@example.com | 29c1850b-cc55-496f-b03f-b8e8a35e1c42 | 未作成 | account_type=salesperson・メール確認済み |
| TEST-C | test-step5-c@example.com | 42d5d7ca-487d-4ffc-b522-1b724f4d424a | 0f7ac1d3-8633-402f-9ea8-5d5673a11a37 | affiliated/pending・アイ工務店・brand_id=NULL・application_fc_type=NULL |

**TEST-C 所属変更ログ確認（PASS）**: `salesperson_affiliation_log` id=43、event_type=insert、affiliation_status=affiliated、brand_id=NULL、application_fc_type=NULL、actor_source=db_operator、db_session_user=postgres。7件→8件の増加は TEST-C INSERT 由来。

> **注意**: `salesperson_affiliation_log` の正しいカラム名は `event_type`（reasonではない）・`recorded_at`（created_atではない）・`actor_source`/`db_session_user`（actor_roleではない）。

---

### 画面・入力操作

#### T-36 所属状況ラジオ表示・切替

| 項目 | 内容 |
|------|------|
| **目的** | 所属状況ラジオ（在職中／無所属）が表示され、切り替えると下流セクションが消える |
| **操作** | ① 登録画面を開く → 「在職中」が選択済みであることを確認 ② 「無所属」を選択 |
| **期待結果** | ① 画面上部に所属状況ラジオが表示される ② 「無所属」選択後: ブランド・法人・FC区分・会社メールのセクションが非表示になる ③ 「無所属のため公開されません」の案内文が表示される ④ 再び「在職中」を選択するとセクションが再表示される |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | PASS |
| **クリーンアップ** | 不要 |

#### T-37 所属状況切替による下流リセット

| 項目 | 内容 |
|------|------|
| **目的** | 在職中→無所属→在職中の順に切り替えると、ブランド・法人・FC区分・メールの入力値がリセットされる |
| **操作** | ① ブランド・法人・FC区分・会社メールを入力 ② 「無所属」に切替 ③ 再び「在職中」に切替 |
| **期待結果** | 在職中に戻した後、ブランド・法人・FC区分・メールのすべてが初期状態（未選択・空）に戻っている |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | PASS |
| **クリーンアップ** | 不要 |

#### T-38 法人 optgroup 分類・重複排除確認

| 項目 | 内容 |
|------|------|
| **目的** | ブランド選択後に法人 optgroup が正しく3分類（非FC・FC・混在）され、1法人が重複表示されない |
| **テストデータ** | B010（ユニバーサルホーム）: R010=非FC, S045/S047=FC |
| **操作** | ブランド「ユニバーサルホーム」を選択して法人プルダウンを開く |
| **期待結果** | ① optgroup「本部・直営・グループ会社」に R010 のみ ② optgroup「FC加盟店・地域販売会社」に S045・S047 ③ 同一法人が複数のoptgroupに重複して表示されない ④ 末尾に「その他・未登録法人」が存在する |
| **備考** | B013（B020相当の混在ブランドが存在する場合）では optgroup「どちらにも当てはまる法人」の確認も行う。dev DBの実データを確認SQL で事前確認すること |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | PASS |
| **クリーンアップ** | 不要 |

#### T-39 FC区分 自動判定 vs 必須ラジオ

| 項目 | 内容 |
|------|------|
| **目的** | 自動判定できる場合はFC区分ラジオが非表示（表示のみ）、user_required の場合はラジオが表示される |
| **操作** | ① B002+R002 を選択 → FC区分表示確認 ② B010+S045 を選択 → FC区分表示確認 ③ 「その他・未登録ブランド」を選択 → FC区分表示確認 ④ B010+「その他・未登録法人」を選択 → FC区分表示確認 |
| **期待結果** | ①② 「自動判定」ラベル付きで運営形態が表示される、FC区分ラジオボタンは表示されない ③④ FC区分の2択ラジオボタンが表示される（未選択状態） |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | PASS（4パターンすべて） |
| **クリーンアップ** | 不要 |

#### T-40 FC区分未選択エラー

| 項目 | 内容 |
|------|------|
| **目的** | FC区分ラジオが表示されている状態（user_required）で未選択のまま送信すると「FC区分を選択してください」エラーが出る |
| **操作** | 未登録ブランドを選択 → ブランド名入力 → 法人選択 → FC区分未選択のまま「登録する」を押す |
| **期待結果** | 「勤務先の運営形態（FC区分）を選択してください」エラーが表示される。保存は行われない |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | PASS（T-53実施前のSQLでプロフィール未作成を確認済み。DB未保存を正式確認） |
| **クリーンアップ** | 不要 |

#### T-41 PC/スマートフォン表示・会社メール入力幅

| 項目 | 内容 |
|------|------|
| **目的** | 会社メール入力欄（アカウント＋ドメイン）がPC幅・スマホ幅で見切れない |
| **操作** | ① ブラウザをPC幅（1280px相当）で確認 ② DevToolsのデバイスモードでスマホ幅（375px相当）で確認 ③ 長いアカウント名・長いドメインを入力して確認 |
| **期待結果** | ① PC: アカウント入力とドメイン入力が横並び ② スマホ: アカウント行・ドメイン行が縦積みになり見切れない ③ 長い入力値で truncate またはスクロールが機能する |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | 未完了（PC改善必要・スマートフォン後日確認） |
| **クリーンアップ** | 不要 |

> **2026-12-11 PC改善事項（ソース修正保留）**:
> 1. 無所属選択時に所属詳細欄（PC幅で表示されるセクション）が非表示になっていない。T-36 での切替動作（ブランド等）はPASSだが、別の所属詳細欄が残存している。
> 2. 会社メールの @より前の入力欄が狭い。60:40 程度の可変幅に改善を検討する。
> 3. スマートフォン表示（通常ブラウザ）は後日確認。
>
> **追加確認事項（STEP5-2-6移管候補）**: 未登録ブランド＋登録済み法人の組み合わせにおける企業認証・管理者確認の整合性。

---

### 既存プロフィール・状態管理

#### T-42 pending 復元: affiliation_status・application_fc_type

| 項目 | 内容 |
|------|------|
| **目的** | 既存 pending プロフィールの `affiliation_status` と `application_fc_type` が登録画面に正しく復元される |
| **前提** | T-08 で作成したテストアカウント（所属あり・FC区分あり）でログイン |
| **確認SQL** | `SELECT affiliation_status, application_fc_type FROM salesperson_profiles WHERE id = '<T-08のUUID>';` |
| **操作** | テストアカウントでログイン → `/salesperson/register` を開く |
| **期待結果** | ① 所属状況ラジオが「在職中」で表示される ② FC区分が保存時の値（non_fc または fc）で選択済みになっている ③ ブランド・法人・メールが保存値で復元されている |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | PASS（TEST-A: 所属状況・ブランド・法人・FC区分・会社メール・氏名 すべて正常復元） |
| **クリーンアップ** | 不要 |

#### T-43 FC区分 NULL のまま所属以外を保存

| 項目 | 内容 |
|------|------|
| **目的** | `application_fc_type=NULL` の既存営業が所属情報を変更せずに bio のみ保存したとき、fc_type キーがリクエストに含まれない（NULL で上書きされない）|
| **前提** | `application_fc_type IS NULL` の pending 営業アカウントでログイン |
| **前提確認SQL** | `SELECT id, application_fc_type FROM salesperson_profiles WHERE user_id = '<user_id>' AND status = 'pending' AND application_fc_type IS NULL LIMIT 1;` |
| **操作** | ① 登録画面を開く ② bio のみ変更して保存 ③ DevTools の Network タブで `register-profile` リクエストの payload を確認 |
| **期待結果** | リクエスト payload に `application_fc_type` キーが含まれない。保存後も `application_fc_type IS NULL` が維持される |
| **確認SQL** | `SELECT application_fc_type FROM salesperson_profiles WHERE id = '<UUID>';` → NULL |
| **実施者** | ユーザー（ブラウザ + DevTools） |
| **PASS/FAIL** | PASS（画面・DB: TEST-C でフリガナ・所属詳細のみ保存。DB確認: application_fc_type=NULL 維持。**fc_type キー省略のDevTools確認は未実施**） |
| **クリーンアップ** | 不要（bio の変更は許容） |

#### T-44 ブランド・法人変更後に元の値へ戻す → affiliationChanged=false

| 項目 | 内容 |
|------|------|
| **目的** | ブランドを変更後に元の値に戻した場合、`affiliationChanged = false` と判定され、fc_type がリクエストに含まれない（server_determined ケース）|
| **前提** | 既存 pending 営業（B002+R002 保存済み）でログイン |
| **操作** | ① 登録画面を開く ② ブランドをB010に変更 ③ ブランドをB002に戻す ④ 法人をR002に選択 ⑤ 保存する → DevTools でリクエスト確認 |
| **期待結果** | リクエスト payload に `application_fc_type` キーが含まれない（B002+R002 は server_determined のため user_required にならない） |
| **実施者** | ユーザー（ブラウザ + DevTools） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

#### T-45 FC区分単独変更 → fcTypeExplicitlySelected=true で送信

| 項目 | 内容 |
|------|------|
| **目的** | 所属情報を変更せず FC区分ラジオを手動選択した場合のみ `application_fc_type` がリクエストに含まれる |
| **前提** | 未登録ブランド（user_required）の既存 pending 営業でログイン |
| **操作** | ① 登録画面を開く ② ブランド・法人・メールは変更せず FC区分ラジオを逆側に選択 ③ 保存 → DevTools でリクエスト確認 |
| **期待結果** | リクエストに `application_fc_type` が含まれる。保存後、DB の `application_fc_type` が更新される |
| **実施者** | ユーザー（ブラウザ + DevTools） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

#### T-46 FC区分変更後に元の値へ戻す → fcTypeExplicitlySelected=false にはならない

| 項目 | 内容 |
|------|------|
| **目的** | FC区分を変更して元に戻した場合は `fcTypeExplicitlySelected=true` が維持され、fc_type がリクエストに含まれる（false にリセットするのはブランド・法人・所属状況変更時のみ）|
| **前提** | 未登録ブランドの既存 pending 営業でログイン |
| **操作** | ① 登録画面を開く（FC区分: non_fc として保存済み） ② FC区分を fc に変更 ③ FC区分を non_fc に戻す ④ 保存 → DevTools でリクエスト確認 |
| **期待結果** | リクエストに `application_fc_type: 'non_fc'` が含まれる |
| **実施者** | ユーザー（ブラウザ + DevTools） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

#### T-47 未登録法人名のみ変更 → affiliationChanged=true

| 項目 | 内容 |
|------|------|
| **目的** | `application_company_name` の変更が `affiliationChanged=true` として検知される |
| **前提** | 「その他・未登録法人」で会社名「テスト工務店ABC」と保存済みの営業でログイン |
| **操作** | ① 登録画面を開く ② 未登録法人名を「テスト工務店ABC改」に変更 ③ 保存 → DevTools でリクエスト確認 |
| **期待結果** | リクエストに `application_fc_type` が含まれる（affiliationChanged=true のため）。保存後、`company_email_verified_at` と `is_verified` がリセットされている |
| **確認SQL** | `SELECT company_email_verified_at, is_verified FROM salesperson_profiles WHERE id = '<UUID>';` |
| **実施者** | ユーザー（ブラウザ + DevTools） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

#### T-48 未登録ブランド名のみ変更 → affiliationChanged=true

| 項目 | 内容 |
|------|------|
| **目的** | `application_brand_name` の変更が `affiliationChanged=true` として検知される |
| **前提** | 未登録ブランド「テストブランドXYZ」と保存済みの営業でログイン |
| **操作** | ① 登録画面を開く ② ブランド名を「テストブランドXYZ改」に変更 ③ 保存 → DevTools でリクエスト確認 |
| **期待結果** | リクエストに `application_fc_type` が含まれる。保存後 `is_verified` がリセットされている |
| **実施者** | ユーザー（ブラウザ + DevTools） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

#### T-49 API 正規化との実値比較（前後スペース）

| 項目 | 内容 |
|------|------|
| **目的** | 会社名に前後スペースを入力しても、API の `.trim()` と一致するため affiliationChanged=false になる |
| **前提** | 「テスト工務店ABC」と保存済みの営業でログイン |
| **操作** | ① 登録画面を開く ② 未登録法人名に「　テスト工務店ABC　」（前後スペース）と入力 ③ 保存 |
| **期待結果** | 保存成功。DB の `application_company_name` は「テスト工務店ABC」（trim済み）のまま変化なし。`is_verified` リセットされない |
| **確認SQL** | `SELECT application_company_name, company_email_verified_at FROM salesperson_profiles WHERE id = '<UUID>';` |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

#### T-50 保存成功後の比較基準更新

| 項目 | 内容 |
|------|------|
| **目的** | 保存成功後に savedAffiliationInfo が更新され、同一ページで即座に再保存しても二重変更とみなされない |
| **操作** | ① 登録画面を開く ② ブランドを変更して保存（1回目: affiliationChanged=true） ③ 1回目の完了後、再度「登録する」を押す（2回目: 変更なし） ④ DevTools で2回目のリクエスト確認 |
| **期待結果** | 2回目のリクエストに `application_fc_type` キーが含まれない（1回目で比較基準が更新されたため） |
| **備考** | 完了画面（done=true）からは保存ボタンが表示されないため、実際には step=2 の再保存シナリオはほぼ発生しない。DevTools でのリクエスト確認が主 |
| **実施者** | ユーザー（DevTools） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

#### T-51 保存失敗時の比較基準維持

| 項目 | 内容 |
|------|------|
| **目的** | 保存失敗（例: 409 楽観ロック衝突）時は savedAffiliationInfo が更新されない |
| **操作** | DevTools で register-profile リクエストをブロック → 保存実行 → ネットワークエラーを確認 → 再度保存実行 |
| **期待結果** | 2回目のリクエストに affiliationChanged=true 相当の値（fc_type キー）が含まれる |
| **備考** | 再現が難しい場合はコードレビューで代替可。DevTools の「Slow 3G」設定でタイムアウト後に確認 |
| **実施者** | ユーザー（DevTools） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

#### T-52 保存成功後にメール送信失敗した場合の再保存

| 項目 | 内容 |
|------|------|
| **目的** | プロフィール保存成功・会社メール送信失敗の状態でも、savedAffiliationInfo が更新されているため次回再送時に affiliationChanged=false となり認証リセットが発生しない |
| **操作** | DevTools で company-email/send を 502 に mock → 保存実行 → ダッシュボードへ → 「確認メールを再送する」押下 |
| **期待結果** | 再送時の register-profile リクエストに fc_type キーが含まれない（所属変更なし）。メール送信リクエストは独立して発行される |
| **実施者** | ユーザー（DevTools） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

---

### 企業認証

#### T-53 新規所属あり登録 → mock 送信確認

| 項目 | 内容 |
|------|------|
| **目的** | 新規所属あり登録の完了画面に mock 送信案内が表示され、mock outbox に出力される |
| **前提** | dev環境（COMPANY_EMAIL_MOCK_OUTBOX 設定済み） |
| **操作** | 新規所属あり営業で登録完了 |
| **期待結果** | ① 完了画面に「開発環境のためファイルに出力されました」旨が表示される ② mock outbox ファイルに `to: <入力アドレス>` のエントリが追記される ③ 完了画面にトークン・確認リンクが含まれない |
| **実施者** | ユーザー（ブラウザ + ファイル確認） |
| **PASS/FAIL** | PASS |
| **クリーンアップ** | テストアカウント: STEP5-4 で削除 |

> **2026-12-11 T-53 確認詳細**: TEST-A (644e8cab) プロフィール id=7f64ce98、status=pending、application_fc_type=non_fc、application_email=test-step5-a@ai-koumuten.co.jp。mock outbox に `to: test-step5-a@ai-koumuten.co.jp`・url_exists=true のエントリ（6件目、sentAt=2026-12-11T06:45:58.571Z）が追記された。確認トークン・URLはクライアント応答・DOMに露出しない（route.ts が `{ok:true,delivery:'mock'}` のみ返す。register/page.tsx は `delivery` 値のみ参照してトークン非表示を確認済み）。サーバーログはタスク起動時のみ取得のため **未確認**。

#### T-54 無所属登録 → 確認メール送信なし・完了案内表示

| 項目 | 内容 |
|------|------|
| **目的** | 無所属で登録すると会社メール確認ステップが発生せず、無所属専用の完了案内が表示される |
| **操作** | ① 所属状況「無所属」を選択 ② 氏名等プロフィールのみ入力して「登録する」 |
| **期待結果** | ① 完了画面に「無所属として登録されました」案内が表示される ② 「確認メールを送りました」等の案内が表示されない ③ mock outbox ファイルにエントリが追記されない（DevTools の Network タブで company-email/send が呼ばれていないことも確認） ④ DB: `affiliation_status='unaffiliated'`, `status='pending'`, `application_email=NULL` |
| **確認SQL** | `SELECT affiliation_status, status, application_email FROM salesperson_profiles WHERE user_id = '<user_id>';` |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | |
| **クリーンアップ** | テストアカウント: STEP5-4 で削除 |

#### T-55 認証済み営業の所属情報以外の変更 → 不要な再送なし

| 項目 | 内容 |
|------|------|
| **目的** | `is_verified=true` の営業が bio のみ変更して保存しても、会社メール確認メールが実際には再送されない |
| **前提** | `company_email_verified_at IS NOT NULL` の pending 営業でログイン |
| **前提確認SQL** | `SELECT id, company_email_verified_at, is_verified FROM salesperson_profiles WHERE user_id = '<user_id>' AND status = 'pending' AND company_email_verified_at IS NOT NULL LIMIT 1;` |
| **操作** | ① 登録画面を開く ② bio のみ変更して保存 |
| **期待結果** | ① 保存成功後、会社メール送信 API が呼ばれる（DevTools で確認） ② しかし API は `already_verified`（409）を返す ③ 完了画面に「会社メールアドレスは確認済みです」が表示される（再送は行われていない） ④ mock outbox ファイルに新エントリが追記されない |
| **備考** | クライアント側に「認証済みなら送信スキップ」最適化は未実装のため、API 呼び出しは発生する。実際のメール送信は RPC の already_verified チェックで防がれる（既知の仕様）|
| **実施者** | ユーザー（ブラウザ + DevTools） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

#### T-56 所属実値変更 → 認証リセット

| 項目 | 内容 |
|------|------|
| **目的** | 所属情報を変更して保存すると `company_email_verified_at=NULL` / `is_verified=false` にリセットされる |
| **前提** | `company_email_verified_at IS NOT NULL` の pending 営業でログイン |
| **操作** | ① 法人を別のものに変更して保存（または会社メールアドレスを変更して保存） |
| **期待結果** | 保存後 DB で `company_email_verified_at IS NULL` / `is_verified=false` を確認 |
| **確認SQL** | `SELECT company_email_verified_at, is_verified FROM salesperson_profiles WHERE id = '<UUID>';` |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要（テストアカウントはSTEP5-4で削除） |

#### T-57 所属変更後に元へ戻す → 不要な認証リセット防止

| 項目 | 内容 |
|------|------|
| **目的** | 所属を変更後に元の値へ戻した場合、`affiliationChanged=false` と判定され、認証状態がリセットされない |
| **前提** | `company_email_verified_at IS NOT NULL` の pending 営業でログイン |
| **操作** | ① 登録画面を開く ② 法人を別のものに変更 ③ 元の法人に戻す ④ 保存 |
| **期待結果** | 保存後 DB で `company_email_verified_at` が NULL になっていない（維持されている） |
| **確認SQL** | `SELECT company_email_verified_at, is_verified FROM salesperson_profiles WHERE id = '<UUID>';` |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

---

### D3 暫定措置解消確認

#### T-58 新規登録: user_required + FC区分省略 → 400

| 項目 | 内容 |
|------|------|
| **目的** | 新規登録時に `user_required` 状態でFC区分キーを省略したリクエストを送ると400エラーになる |
| **操作** | DevTools の Network タブで `register-profile` リクエストを捕捉し、`application_fc_type` キーを削除して再送信（リクエスト編集）|
| **期待結果** | 400 `勤務先の運営形態（FC区分）を選択してください` が返る |
| **実施者** | ユーザー（DevTools でリクエスト編集） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

#### T-59 所属変更更新: user_required + FC区分省略 → 400

| 項目 | 内容 |
|------|------|
| **目的** | 所属変更を含む更新時に `user_required` 状態でFC区分キーを省略すると400エラーになる |
| **操作** | DevTools で register-profile の更新リクエスト（所属変更あり）から `application_fc_type` を削除して再送信 |
| **期待結果** | 400 `所属情報を変更した場合は勤務先の運営形態（FC区分）を選択してください` が返る |
| **実施者** | ユーザー（DevTools でリクエスト編集） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

#### T-60 FC区分の明示的 null 送信 → 拒否

| 項目 | 内容 |
|------|------|
| **目的** | `application_fc_type: null` を明示的に送信した場合、route.ts のバリデーションで拒否される |
| **操作** | DevTools で `{"application_fc_type": null}` を含むリクエストを送信 |
| **期待結果** | 400 または、API が null を受け取った場合の動作確認（`user_required` ケースで `applicationFcType` が null のまま送信 → 400 またはバリデーション拒否）|
| **実施者** | ユーザー（DevTools） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

#### T-61 D3拒否時のプロフィール・認証状態維持

| 項目 | 内容 |
|------|------|
| **目的** | D3 で 400 を返した時点では INSERT/UPDATE が実行されていないため、既存プロフィールと認証状態が変化しない |
| **前提** | `company_email_verified_at IS NOT NULL` の pending 営業のアカウント |
| **操作** | T-59 と同じ操作（400 が返ることを確認） |
| **期待結果** | 400 が返った後、DB で `company_email_verified_at` と `is_verified` が変化していない |
| **確認SQL** | `SELECT company_email_verified_at, is_verified, status FROM salesperson_profiles WHERE id = '<UUID>';` |
| **実施者** | ユーザー（DevTools + SQL Editor） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

#### T-62 既存レガシー営業（brand_id=null）の変更なし保存

| 項目 | 内容 |
|------|------|
| **目的** | `brand_id=NULL, application_brand_name=NULL`（no_brand）の既存営業が所属情報を変更せずに保存すると D3 400 が発生しない |
| **前提確認SQL** | `SELECT id, brand_id, application_brand_name FROM salesperson_profiles WHERE brand_id IS NULL AND application_brand_name IS NULL AND status = 'pending' LIMIT 1;` |
| **操作** | 上記営業でログイン → 登録画面を開く → bio のみ変更して保存 |
| **期待結果** | 保存成功（400 にならない） |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

> **2026-12-11 T-43/T-62共通メモ（TEST-C）**: department='レガシー検証用'・フリガナを保存。DB: brand_id=NULL・application_fc_type=NULL・company_id/application_email変更なし。**SQLで確認できた内容**: fc_type=NULL維持、400エラーなし保存成功。**未確認**: fc_type キーがリクエストに含まれないこと（DevTools不使用のため）・企業認証済み状態でのNULL維持。

> **T-42プロフィール復元 追加観察（STEP5-2-6移管候補）**: 会社メール復元時にドメイン欄が「元に戻す」と表示される。ドメイン入力モードの復元仕様として後で確認する。

---

### 関連画面

#### T-64 管理画面: unaffiliatedPending カテゴリ表示

| 項目 | 内容 |
|------|------|
| **目的** | `status='pending' AND affiliation_status='unaffiliated'` の営業が管理画面で「無所属（承認不可）」グループに表示される |
| **前提** | T-54 で作成した無所属テストアカウントが pending 状態であること |
| **操作** | 管理者アカウントで `/admin` を開く |
| **期待結果** | ① 「無所属（承認不可）」グループに対象営業が表示される ② 「承認」ボタンが表示されない ③ 無所属理由の説明文が表示される |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

#### T-65 管理画面: 無所属営業の承認・再公開ボタン非表示

| 項目 | 内容 |
|------|------|
| **目的** | `affiliation_status='unaffiliated'` の営業のカードに承認・再公開ボタンが表示されない |
| **操作** | 管理画面で無所属営業のカードを確認 |
| **期待結果** | 承認・再公開ボタンがない。他のアクション（非公開設定など）は影響なし |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

#### T-66 管理画面: suspended/rejected/admin_hidden の既存管理状態維持

| 項目 | 内容 |
|------|------|
| **目的** | `affiliation_status='unaffiliated'` であっても `status='suspended'/'rejected'/'admin_hidden'` の営業は既存カテゴリ（other/adminHidden）に分類される |
| **前提確認SQL** | `SELECT id, status, affiliation_status FROM salesperson_profiles WHERE affiliation_status = 'unaffiliated' AND status NOT IN ('pending', 'active') LIMIT 3;` |
| **操作** | 上記条件のデータが存在する場合、管理画面で確認 |
| **期待結果** | `suspended/rejected` → `other` カテゴリ。`admin_hidden` → `adminHidden` カテゴリ。いずれも「無所属（承認不可）」グループには表示されない |
| **備考** | dev DB に該当データがない場合は SQL でのロジック確認のみでよい |
| **実施者** | ユーザー（ブラウザ または SQL確認） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

#### T-67 ダッシュボード: 無所属案内バナー表示

| 項目 | 内容 |
|------|------|
| **目的** | 無所属 pending 営業のダッシュボードに無所属案内バナーが表示され、会社メールバナーが表示されない |
| **前提** | T-54 で作成した無所属テストアカウントでログイン |
| **操作** | `/salesperson/dashboard` を開く |
| **期待結果** | ① 「現在、プロフィールは公開されません」バナーが表示される ② 「QRコードからの口コミ受付は可能」の説明文がある ③ 「会社メールアドレスの確認をお願いします」等の会社メールバナーが表示されない ④ 「登録画面から所属情報を更新してください」リンクが表示される |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

#### T-68 ダッシュボード: 利用停止・登録拒否の無所属に誤案内なし

| 項目 | 内容 |
|------|------|
| **目的** | 無所属だが suspended/rejected の営業のダッシュボードに「QRコード口コミ可能」の案内が表示されない |
| **備考** | suspended/rejected 状態でのダッシュボードアクセスが実装上可能かを確認する。現行コードでは status チェックを行いダッシュボードへのリダイレクトが発生する場合あり。実際のダッシュボード UI で確認できない場合はコードレビューで代替 |
| **実施者** | ユーザー（コードレビュー） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

#### T-70 QR口コミ画面: company_name=NULL の空`<p>`なし

| 項目 | 内容 |
|------|------|
| **目的** | 無所属（company_name=NULL）の営業のQRトークンページで空の`<p>`タグが表示されない |
| **前提** | 無所属のテストアカウントのQRトークンを取得 |
| **前提確認SQL** | `SELECT qr_token FROM salesperson_profiles WHERE affiliation_status = 'unaffiliated' LIMIT 1;` |
| **操作** | `/review/<token>` を開いて表示確認。DevTools の Elements で空の `<p>` がないことを確認 |
| **期待結果** | 会社名・部署名が表示される箇所に空の `<p>` タグが存在しない |
| **実施者** | ユーザー（ブラウザ + DevTools Elements） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

#### T-71 会社メール確認完了画面の文言

| 項目 | 内容 |
|------|------|
| **目的** | `/salesperson/company-email/verify?token=...` の `verified_pending` 結果に汎用メッセージが表示される |
| **前提** | T-08 または T-35 のトークンを使用（未使用のものを新規作成） |
| **操作** | 確認リンクを開いて `verified_pending` ページを確認 |
| **期待結果** | 「会社メールアドレスを確認しました。運営の確認後に公開されます。」という汎用文言が表示される。ドメイン不一致に特化した文言は表示されない |
| **実施者** | ユーザー（ブラウザ） |
| **PASS/FAIL** | |
| **クリーンアップ** | 不要 |

---

## 未登録ブランド時の FC区分表示確認（§5 discrepancy check）

> **2026-12-11 更新（STEP5-2-5-2 完了）**: 旧 FCチェックトグル実装は廃止済み。  
> STEP5-2-5-2 で FC区分ラジオボタン（user_required 時に表示）を実装済み。  
> 未登録ブランド選択時 → `fcDetermination.mode === 'user_required'` → FC区分ラジオが表示される（選択必須）。  
> 仕様（指摘A）との差異: **解消済み**。

---

## 参照資料

- 仕様: `docs/p1-10-3-3/step3-3-report.md`（API仕様）/ `step4-report.md`（UI仕様）/ `step5-2-spec-decisions.md`（STEP5-2 指摘対応の追加仕様。上記2件と異なる部分はこちらを正とする）
- migration: `supabase/migrations/20261209000000_p1_10_3_3_auth_brand_check.sql`（トリガー・RPC）
- data: `supabase/migrations/20261208200*/` （会社・ブランド・company_brands）








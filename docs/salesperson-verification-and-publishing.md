# 営業の会社メール確認・承認・公開仕様

営業プロフィールの「会社メールアドレスの確認」「運営承認」「検索への公開」についての確定仕様をまとめる。
口コミ（QR 経由の投稿受付）の条件は本書の対象外とする。

- 最終確認日：2026-11-19（ユーザーが確定方針を再確認）
- 正本の優先順位は [CLAUDE.md](../CLAUDE.md) の「設計情報の参照」に従う
- 権限・公開面の全体像は [security-model.md](./security-model.md) を参照する

> 本書には Supabase の API キー・接続情報などのシークレットは記載しない。

---

## 1. 確定方針

| # | 方針 |
|---|---|
| 1 | 新規登録した営業は `status = 'pending'` で作成する |
| 2 | 会社メールが確認済みで、そのドメインが所属会社の登録ドメインと一致した場合は自動承認（`pending` → `active`）する |
| 3 | ドメインが一致しない場合（「その他の会社」を含む）は `pending` のまま、運営（管理者）の承認を待つ |
| 4 | 管理者が承認すれば公開できる。承認しても `is_verified` は `true` にしない |
| 5 | 会社メールの確認状態は `company_email_verified_at` で判定する（`is_verified` だけで判定しない） |
| 6 | 検索への公開条件は `status = 'active' AND is_visible = true AND affiliation_status = 'affiliated'`（P1-10 で追加） |

---

## 2. ログイン用メールと会社メール

| | ログイン用メール | 会社メール |
|---|---|---|
| 保存先 | Supabase Auth（`auth.users.email`） | `salesperson_profiles.application_email` |
| 用途 | ログイン・パスワード再設定 | 所属会社のドメイン照合 |
| 推奨 | 転職後も使える個人のメールアドレス | 所属会社の会社メールアドレス |
| 確認の方法 | Supabase Auth の設定による（現在の設定は本書では未確認） | 本書 3 章の独立した確認手順 |

- 2 つは独立しており、ログイン用メールのドメインは公開判定に使わない
- 会社メールは個人情報として扱い、公開ビュー・公開面に出さない（[security-model.md](./security-model.md) の追加禁止列）

---

## 3. 会社メールの確認手順

1. 営業が登録画面で会社メールを入力して保存する（`POST /api/salesperson/register-profile`）
2. 続けて確認メールを送る（`POST /api/salesperson/company-email/send`）。ダッシュボードの「確認メールを再送する」からも送れる
   - 宛先はリクエストから受け取らず、本人のプロフィールに保存済みの会社メールだけに送る
   - ログイン中の本人（`auth.getUser()`）のプロフィールに対してのみ送る
3. 営業がメールのリンクを開き、確認ページ（`/salesperson/company-email/verify`）で「会社メールアドレスを確認する」ボタンを押す
   - リンクを開いただけでは確認しない（メールのリンク検査ツールなどによる誤確認を防ぐ）
   - 確認ページはログイン不要。トークンで本人性を判断する
4. サーバーが `confirm_company_email` を実行し、確認日時の記録と公開判定を 1 トランザクションで行う

### トークンと送信の制限

| 項目 | 内容 |
|---|---|
| トークン | 32 バイトの乱数。DB には SHA-256 のハッシュだけを保存する |
| リンク | トークンは URL の `#` 以降に置く（サーバーのアクセスログ・リファラーに残さない）。確認ページは読み取り後にアドレス欄から消す |
| 有効期限 | 24 時間 |
| 有効なトークン | 常に 1 つ。再送すると未使用の古いトークンは失効する |
| 再送間隔 | 60 秒以上 |
| 送信回数 | 24 時間に 5 回まで |
| 送信失敗時 | そのトークンを失効させる |
| 無効なリンク | 期限切れ・使用済み・失効・不正を区別せず、同じメッセージを返す |
| 確認済みの場合 | 送信を受け付けない（`already_verified`） |

### 確認結果

| 結果 | 条件 | 状態の変化 |
|---|---|---|
| `published` | ドメイン一致、かつ確認前が `pending` | `status` を `active` にする |
| `verified_pending` | ドメイン不一致（会社未選択を含む）、かつ確認前が `pending` | `pending` のまま |
| `verified` | 確認前が `pending` 以外（`active`・`admin_hidden`・`suspended`・`rejected`） | `status` は変更しない |
| `invalid` | トークンが無効、または送信後に会社メールが変更されていた | 何も変更しない |

いずれの確認成功時も `company_email_verified_at` に確認日時を、`is_verified` にドメイン一致の結果を記録する。

ドメイン一致の判定：確認済みの会社メールの `@` 以降が、選択した会社（`companies.domains`）の登録ドメインに含まれること。

---

## 4. 状態を表す列の役割

| 列 | 意味 | 変更する処理 |
|---|---|---|
| `company_email_verified_at` | 会社メールの所有を確認した日時。NULL は未確認 | 確認処理（`confirm_company_email`）が設定する。会社メール・所属会社の変更時に NULL に戻る。本人による直接変更はトリガーで禁止 |
| `is_verified` | 確認済みの会社メールのドメインが、所属会社の登録ドメインと一致したか | 確認処理が設定する。会社メール・所属会社の変更時に `false` に戻る。管理者の承認では変わらない。本人による直接変更はトリガーで禁止 |
| `status` | 運営上の状態（`pending` / `active` / `admin_hidden` / `suspended` / `rejected`） | 新規登録（`pending`）、確認処理の自動承認（`pending` → `active`）、管理者の操作（承認・非公開・再公開）。本人による変更はトリガーで禁止 |
| `is_visible` | 本人が公開を希望しているか（既定値 `true`） | 本人がダッシュボードの「一時停止／公開再開」で切り替える |

管理画面の状態遷移（これ以外の遷移は画面から行わない）：

| 操作 | 遷移 |
|---|---|
| 承認 | `pending` → `active` |
| 非公開 | `active` → `admin_hidden` |
| 再公開 | `admin_hidden` → `active` |

---

## 5. 公開条件

- 検索・一覧に表示されるのは `safe_salesperson_profiles` に含まれる営業だけで、条件は以下の **3つすべてを満たすこと**：
  1. `status = 'active'`
  2. `is_visible = true`
  3. `affiliation_status = 'affiliated'`（P1-10 `20261210000000` で追加。無所属・所属変更中は非表示）
- `is_verified` と `company_email_verified_at` は公開条件に含まない（ドメイン不一致でも、管理者が承認すれば公開される）
- `active` でも本人が非公開（`is_visible = false`）にしていれば表示されない
- `active` でも `affiliation_status = 'unaffiliated'` の場合は表示されない（無所属営業は `active` 昇格不可のため通常は発生しないが、ビューの多層防御として維持）
- `pending` / `admin_hidden` / `suspended` / `rejected` は表示されない

---

## 6. 会社メール・所属会社の変更

- 会社メールと所属会社を変更できるのは、`pending` の間に登録画面から再送信した場合だけ（`register-profile` が `status = 'pending'` を条件に更新する）
- `pending` 以外の営業はこの画面から変更できない。ダッシュボードでは会社情報を変更できない（トリガーで禁止）
- 運営による会社情報の変更は SQL Editor または service_role で行う
- 再送信で会社メールまたは所属会社が変わった場合：
  - `company_email_verified_at` を NULL、`is_verified` を `false` に戻す
  - 変更前の会社メールに送った未使用のトークンを失効させる
  - 確認時にも保存済みの会社メールとトークンの宛先を照合し、一致しなければ確認しない
- 会社メールも所属会社も変わらない再送信では、確認状態を維持する

---

## 7. 権限と安全性

| 対象 | 制御 |
|---|---|
| `company_email_verifications`（トークン） | RLS 有効・ポリシーなし。anon / authenticated は権限なし。service_role は SELECT / INSERT / UPDATE のみ |
| `issue_company_email_verification` / `confirm_company_email` | SECURITY INVOKER。EXECUTE は service_role のみ |
| 送信 API | ログイン必須。本人のプロフィールのみ対象 |
| 確認 API | ログイン不要。トークンのハッシュ照合で判断し、ボタン操作（POST）でのみ実行 |
| 同時実行 | 送信受付・確認とも営業の行を排他ロックしてから処理する（ロック順序：営業の行 → トークン行） |
| `status` / `is_verified` の本人変更 | トリガー `block_status_self_approve` で拒否（管理者 UUID は除く） |
| 会社情報・`company_email_verified_at` の本人変更 | トリガー `block_company_self_change` で拒否 |
| 新規登録・再送信の書き込み | `register-profile` が service_role で行う。`status` / `is_verified` / `user_id` はリクエストから受け取らない |
| 管理者の承認操作 | 管理画面から authenticated として `status` を更新する。行の範囲は管理者 RLS、変更可否はトリガーの管理者 UUID 判定による |
| ローカルの模擬送信 | `next dev` かつ `COMPANY_EMAIL_MOCK_OUTBOX` 指定時のみ。本番ビルドでは使われない |

---

## 8. 画面表示の確定事項

### 表示の言葉
- `is_verified = true` の表示文言は「会社ドメイン一致」とする
- 「本人確認済み」「在籍確認済み」「運営確認済み」など、本人性・在籍・運営保証を意味する表現は使わない

### 登録完了画面（`pending` の場合）
- 次に行うこととして会社メールの確認を案内する（送信済み・送信失敗・確認済みで文言を分ける）
- 公開の見込みを、ドメイン一致（自動公開）・不一致（運営確認後に公開）・その他の会社・判定不能で分けて案内する
- 公開状態は会社メールの確認時に確定することを示す

### ダッシュボード
- `pending` かつ会社メール未確認：会社メールの確認が必要であることと再送方法を表示する
- `pending` かつ会社メール確認済み：ドメイン一致を確認できなかったため、運営の確認後に公開することを表示する
- `active` かつ本人非公開：「本人設定で非公開」と表示する
- 施主プレビューは公開中（`active` かつ `is_visible = true`）の場合のみ利用できる

### 確認ページ
- `published`：確認し、ドメインが一致したため公開されたことを表示する
- `verified_pending`：確認したが、ドメインが一致しないため運営の確認後に公開されることを表示する
- `verified`：確認したことだけを表示する

### 管理画面（担当者管理）
- `pending` を「承認待ち（会社メール確認済み）」と「会社メール未確認」に分けて表示する（判定は `company_email_verified_at`）
- 「担当者管理」タブの件数バッジは、承認待ち（会社メール確認済み）の件数のみとする
- 確認状態を取得中・取得失敗のときは、未確認のグループにまとめ、その旨を表示する
- 各カードに会社メールと確認状態（確認済み・未確認・未登録）を表示する
- 承認ボタンは、会社メールの確認状態にかかわらず `pending` の営業に表示する（承認を制限しない）

---

## 9. 既知の課題・要確認事項

確定仕様とは別に、実装・表示に残っている課題。対応方針は未確定で、変更する場合はユーザーの承認を得る。

| # | 課題 | 箇所 | 現状 |
|---|---|---|---|
| 1 | 古いコメントが残っている | `src/app/api/salesperson/register-profile/route.ts`（会社メールの検証箇所）、`src/app/salesperson/register/page.tsx` | 「会社メールは本人の申告値（所有確認なし）、公開判定には使わない」趣旨のコメント。現在は確認後に公開判定へ使っている。動作には影響しない |
| 2 | 検索・詳細画面に旧仕様の説明がある | `src/app/search/page.tsx`、`src/app/salesperson/[id]/page.tsx` の「会社ドメイン一致」ツールチップ | 「登録メールのドメインが…一致」と説明している。現在の意味は「確認済みの会社メールのドメインが一致」 |
| 3 | `company_email_verified_at` が NULL でも `is_verified` だけで「会社ドメイン一致」を表示する | 検索・詳細画面のバッジ | migration `20261105000000` より前の行は、ログイン用メールのドメイン一致で付いた `is_verified = true` が残っている（同 migration で一括補完しない方針）。所有未確認の営業にも表示される |
| 4 | 管理者承認後の説明が画面によって異なる | ダッシュボード（「運営が所属を確認してから公開」）と詳細画面（`is_verified = false` の場合「会社指定ドメインによる所属確認が完了していません」） | 管理者が承認したドメイン不一致の営業に、詳細画面で所属確認未完了の注意が表示される |
| 5 | 会社メール未確認の営業も管理者が承認できる | 管理画面の承認ボタン | 承認を制限しない既存方針を維持する。仕様変更の検討対象ではない。運用上、承認時に会社メールの確認状態を確認すること |

---

## 10. 根拠資料

- `supabase/migrations/20261105000000_company_email_verification.sql`（会社メール確認の DB 実装と設計コメント）
- `supabase/migrations/20261021064226_protect_salesperson_profiles_insert_and_company.sql`（直接 INSERT の禁止、会社情報の本人変更防止）
- [security-model.md](./security-model.md)（公開ビューの境界）
- 実装：`src/app/api/salesperson/register-profile/route.ts`、`src/app/api/salesperson/company-email/`、`src/lib/companyEmailVerification.ts`、`src/app/salesperson/company-email/verify/`、`src/app/salesperson/register/page.tsx`、`src/app/salesperson/dashboard/page.tsx`、`src/app/admin/page.tsx`

## 11. 変更履歴

| 日付 | 内容 |
|---|---|
| 2026-10-30 | 営業登録の仕様を確定（一般メールでの登録可など）。この時点では「ドメインの整合が確認できない営業は検索に表示しない」としていた |
| 2026-11（migration `20261105000000`） | 会社メールの独立した確認を導入。新規登録は `pending`、確認済み＋ドメイン一致で自動公開 |
| 2026-11-19 | 確定方針を再確認。ドメイン不一致の営業は管理者の承認で公開できる（2026-10-30 の「検索に表示しない」を置き換え）。本書を作成 |
| 2026-12-10（migration `20261210000000`） | P1-10: `affiliation_status` 列追加。公開条件に `affiliation_status = 'affiliated'` を追加（`safe_salesperson_profiles` WHERE 句）。無所属営業（`unaffiliated`）は `active` 昇格不可。有料開示 RPC にも同条件を適用（P1-9 `20261215000000`）。本書 1章・5章を更新 |

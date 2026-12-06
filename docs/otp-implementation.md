# 登録メールOTP化 実装記録

- 実装完了：2026-12-07
- 対象 commit：526c69e（変更前：65cde3d）
- 本番反映：Vercel 自動デプロイ確認済み

---

## 変更内容

### 変更ファイル

| ファイル | 変更内容 |
|---|---|
| `src/app/auth/login/page.tsx` | 施主 signup 後を OTP ステップへ切替。認証後のリダイレクト処理・リロード復元を追加 |
| `src/app/salesperson/register/page.tsx` | 営業登録のメール確認待ち画面を OTP 入力フォームへ刷新。再送・リロード復元を追加 |
| `src/app/review/[token]/page.tsx` | 匿名口コミの email-sent 画面に OTP 入力フォームを追加（Magic Link との併用） |
| `docs/email-templates/confirm-signup-otp.html` | Supabase Confirm signup テンプレート用 HTML（本番 Dashboard に適用済み） |

### Supabase 設定変更

- Confirm signup テンプレートを OTP 専用 HTML へ変更済み
- DB migration・RLS・認可・SMTP・Resend 設定の変更なし
- Magic Link テンプレート（Recovery）・会社メール認証は変更なし

### OTP 設定値（本番確認済み）

| 項目 | 値 |
|---|---|
| 桁数 | 8桁 |
| 有効期限 | 3600秒 |
| 最小再送間隔 | 60秒 |
| 送信上限 | 30件/時間（Supabase 本番共有） |

---

## 実装の要点

### sessionStorage によるリロード復元

OTP 認証待ち中にリロードされた場合、メールアドレスを sessionStorage から復元して OTP 入力画面を再表示する。

| キー | 用途 | 削除タイミング |
|---|---|---|
| `buyer_otp_email` | 施主の OTP 認証待ちメールアドレス | `getUser()` でログイン確認後 |
| `salesperson_otp_email` | 営業の OTP 認証待ちメールアドレス | `onAuthStateChange` で SIGNED_IN 後 |

### 営業登録の再送処理

`salesperson/register/page.tsx` の再送は `/api/salesperson/signup` を再呼び出しする。リロード後はパスワードが state に残らないため、同一メールアドレスで再入力が必要（現状の制約）。

### 匿名口コミの認証方式

`review/[token]/page.tsx` の `sendOtp` は `auth.signInWithOtp()` を使用。メールには OTP コードと認証リンクの両方が含まれる可能性があるが、使用されるテンプレートは Supabase の内部判定による（Magic Link テンプレートと Confirm signup テンプレートを区別して管理している）。

---

## 本番 E2E 検証結果（2026-12-07）

### PASS（本番実操作確認済み）

- 営業新規登録 → 8桁 OTP 受信・表示確認
- OTP コピー＆ペースト
- OTP 認証 → プロフィール入力・保存 → ダッシュボード表示
- 会社メール認証
- リロード後の認証待ち状態復元
- 既存未認証営業へのOTP再送・旧OTP無効化・新OTPによる認証
- 施主新規登録 → OTP 認証 → 画面遷移
- 匿名口コミ（新規メール）→ OTP 認証 → 投稿完了
- 既存パスワードログイン
- パスワード再設定
- AI 紹介文生成停止・有料プロフィール開示停止・相談リクエスト停止 の各停止設定維持確認

### 未検証・省略（PASS としない）

| 項目 | 状況 |
|---|---|
| 匿名口コミ：既存認証済みメールでの Magic Link 認証・投稿 | 操作報告あるも DB 上で確認できず。未確定 |
| 匿名口コミ：既存未認証メールでの認証・投稿 | 未実施 |
| 重複口コミの上書き処理（superseded）実動作 | 未実施 |
| OTP 期限切れの本番実動作 | 未実施（dev 代替検証済み） |
| OTP 先頭0の本番実メール検証 | 未実施（コードレベル検証済み） |
| 再送間隔・二重送信防止の厳密な実測 | 未実施（UI/コードレベル検証済み） |
| 施主の既存未認証アカウント再開 | 未実施 |
| 認可の本番否定系再検証 | 未実施（既存検証結果を継続利用） |

---

## 旧認証リンク（Confirm signup Magic Link）の互換性確認結果

営業登録での旧 Confirm signup 認証リンクによる認証自体は成功した。Auth 上の `email_confirmed_at`・`last_sign_in_at` の設定および salesperson 属性の維持を確認済み。

ただし、営業プロフィール入力画面へ遷移せずアカウント作成画面へ戻る事象が発生した。原因は未特定。旧方式は廃止予定のため追加調査・修正は打ち切り。施主の旧方式検証も実施しない。

今後は原則として前進修正を優先する。

---

## QR 口コミ受付の status 条件（仕様不一致）

| | 状況 |
|---|---|
| 確定仕様（2026-10-30） | pending / active+is_visible=false も原則 QR 口コミ可 |
| 本番 DB 実装 | `get_salesperson_by_qr_token`・`submit_email_verified_review`（全引数版）に `status = 'active'` 条件あり |
| `is_visible` による制限 | なし |

今回の OTP 改修では変更しない。`TODO.md` の P1-5 として管理する。

本番 E2E では `status = 'active'`・`is_visible = false` の検証用プロフィールを使用して QR 口コミ投稿が成立することを確認済み。

---

## 次工程

**STEP9-1-OTP-6**：齋藤の企業メールでの登録再開検証（OTP の企業メール到達性確認）

企業メール未着の原因は未確定。OTP 化による到達性改善も未確定。Gmail での E2E 成功を企業メールでの成功とは扱わない。

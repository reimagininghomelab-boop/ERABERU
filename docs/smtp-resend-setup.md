# Resend SMTP 設定手順

Supabase の標準 SMTP を Resend に切り替える手順です。  
メール確認（Confirm email）は ON のまま維持します。

---

## 前提

- 独自ドメインを所有していること（例: `setup-lab.jp`）
- DNS レコードを編集できること
- [Resend](https://resend.com) アカウントを作成済みであること

---

## 1. Resend でドメインを追加・認証する

1. Resend ダッシュボード → **Domains** → **Add Domain**
2. ドメイン（例: `setup-lab.jp`）を入力
3. 表示される以下の DNS レコードをドメインの DNS に追加する

### SPF
```
TXT  @  "v=spf1 include:amazonses.com ~all"
```
※ Resend は Amazon SES 経由のため `amazonses.com` を include する

### DKIM
```
CNAME  resend._domainkey  [Resend が表示する値]
```

### DMARC（推奨）
```
TXT  _dmarc  "v=DMARC1; p=none; rua=mailto:dmarc@setup-lab.jp"
```
※ 初期は `p=none`（モニタリングのみ）。安定後に `p=quarantine` → `p=reject` へ段階的に移行する

### MX（送信専用ドメインの場合は不要）
メール受信も行う場合のみ設定する

4. Resend ダッシュボードで **Verify** をクリックして認証完了を確認する

---

## 2. Resend で API キーを作成する

1. Resend ダッシュボード → **API Keys** → **Create API Key**
2. 権限: `Sending access`（Full access は不要）
3. 生成されたキー（`re_xxxx...`）を安全な場所に保存する  
   ⚠️ このキーはコードに直書きしない

---

## 3. Supabase の SMTP 設定を変更する

Supabase ダッシュボード → **Project Settings → Auth → SMTP Settings**

| 項目 | 値 |
|---|---|
| Enable Custom SMTP | ON |
| Sender name | ERABERU（任意） |
| Sender email | `noreply@setup-lab.jp` |
| Host | `smtp.resend.com` |
| Port | `465` |
| Username | `resend` |
| Password | Resend の API キー（`re_xxxx...`） |

保存後、**Send Test Email** でテスト送信が通ることを確認する。

---

## 4. Supabase のメール確認設定を確認する

**Authentication → Providers → Email**

| 項目 | 値 |
|---|---|
| Enable Email provider | ON |
| Confirm email | **ON（変更しない）** |
| Secure email change | ON 推奨 |

---

## 5. 動作確認

### テスト手順
1. `/salesperson/register` にアクセス
2. 会社選択・メールアドレス・パスワードを入力して送信
3. 指定メールアドレスに確認メールが届くことを確認
4. リンクをクリックしてStep2（プロフィール入力）に進めることを確認

### メールヘッダーで認証確認
受信メールをGmailで開き「メッセージのソースを表示」→ 以下を確認:
```
Authentication-Results:
  spf=pass
  dkim=pass
  dmarc=pass
```

---

## 6. ローカル / 本番環境の分離

| 環境 | メール送信 |
|---|---|
| ローカル開発 | Supabase の Inbucket（`http://localhost:54324`）またはResendのテストモード |
| 本番（Vercel） | Resend SMTP（本手順の設定） |

ローカルで Supabase CLI を使う場合は `config.toml` でメール設定を分離できる。

---

## 7. 将来の Resend SDK 直接利用

通知メール（口コミ通知、施主へのオファー通知など）を送る場合は Resend SDK を使う。

```ts
// 将来実装時の例
import { Resend } from 'resend'
const resend = new Resend(process.env.RESEND_API_KEY)
await resend.emails.send({ from, to, subject, html })
```

その際は `.env.local` に以下を追加する（`.env.example` に記載済み）:
```
RESEND_API_KEY=re_xxxxxxxxxxxxxxxxxxxx
```

Vercel にも同様に環境変数を追加すること。

---

## エラーハンドリング指針

| エラー | 原因 | 対処 |
|---|---|---|
| `535 Authentication failed` | API キーが間違っている | Resend でキーを再生成 |
| `550 Domain not verified` | ドメイン認証が未完了 | Resend でドメイン認証を完了 |
| メールが届かない | SPF/DKIM 未設定 | DNS レコードを確認 |
| 迷惑メール判定 | DMARC 未設定 | DMARC レコードを追加 |

Supabase Auth のメール送信エラーは **Supabase ダッシュボード → Logs → Auth** で確認できる。

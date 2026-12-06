# 営業マンの通知表サイト〜ERABERU〜 - CLAUDE.md

## プロジェクト概要

- **サービス**: 住宅営業マンのマッチングサービス。¥1,000で詳細プロフィールを開示する
- **URL**: https://eigyo-no-tsuchihyo.vercel.app
- **スタック**: Next.js 16 + Supabase + Tailwind CSS v4 + TypeScript
- **デプロイ**: Vercel（git pushで自動デプロイ）
- **Supabase（本番）**: プロジェクト `sales-review`（ID: `jydawtmlshofviszztbu`）
- **Supabase（dev）**: ERABERU-dev（ID: `iesvkpkvuylkgqxdikbi`）

### プロダクトファミリー（SETUP Lab）
| 略称 | サービス名 | 内容 |
|---|---|---|
| ERABERU | 営業マンの通知表サイト | 営業マンを選ぶ（★現在開発中） |
| MANABERU | 営業の大学 | 営業マンが学ぶ |
| MITUKERU | 土地の直売所 | 土地を見つける |
| HANASERU | 理想のお宅見学 | 施主同士が話せる |
| EGAKERU | 住宅要望整理 | 理想の家を描く |

---

## 開発ルール

### 画面（ページ）
- 画面ロジックを持つページは `'use client'` のクライアントコンポーネントで実装する
- `layout.tsx` と静的ページ（利用規約・プライバシーポリシー・特定商取引法表記）は `'use client'` なしで存在する。これらは Supabase にアクセスしない
- ブラウザ側の Supabase クライアントは `src/lib/supabase.ts` の `createBrowserClient`（anon キー）を使う。ブラウザからの読み書きは RLS・列権限・トリガーで制御される

### API ルート（`src/app/api/**/route.ts`）
- 呼び出し元の認証は、`@supabase/ssr` の `createServerClient`（Cookie）またはアクセストークン付きクライアントの `auth.getUser()` で行う
- 一部のルート（営業登録・会社メール確認・口コミ投稿）は `SUPABASE_SERVICE_ROLE_KEY` で service_role クライアントを使う
  - service_role は RLS を迂回する。既存の用途に限り、呼び出し元の認証と対象データへの認可チェックを行った上で使う
  - 新しい処理で service_role を使う場合は、必要な理由・認可チェック・代替手段（RLS や SECURITY DEFINER RPC）を示し、承認を得てから実装する
  - キーはサーバー側だけで扱い、`NEXT_PUBLIC_` を付けない・クライアントや応答に含めない

### 環境変数
- 公開: `NEXT_PUBLIC_SUPABASE_URL` / `NEXT_PUBLIC_SUPABASE_ANON_KEY` / `NEXT_PUBLIC_SITE_URL`
- サーバー専用: `SUPABASE_SERVICE_ROLE_KEY` / `OPENAI_API_KEY` / `EMAIL_HASH_PEPPER` / `RESEND_API_KEY` / `COMPANY_EMAIL_FROM` / `COMPANY_EMAIL_MOCK_OUTBOX`（ローカル用）
- 環境変数を変更したら必ずVercelでRedeploy（NEXT_PUBLIC_*はビルド時に焼き込まれる）

---

## 環境の安全管理

| 環境 | Supabase ID | ローカルの設定ファイル |
|---|---|---|
| 本番 | `jydawtmlshofviszztbu` | `.env.production.local` |
| dev | `iesvkpkvuylkgqxdikbi` | `.env.development.local` |

- ローカル検証は `npm run dev`（`.env.development.local` を読む）で行い、本番環境に接続しない
- `next build` / `next start`（`npm run build` / `npm run start`）は `.env.production.local` を読み込む可能性があるため実行しない
- Supabase CLI は現在本番にリンクされている。CLI による DB 操作は行わない
- Supabase MCP（claude.ai コネクタ）は Claude Code の権限設定で禁止している
- 本番 DB の操作・deploy・git push は、ユーザーの明示的な承認なしに行わない
- git push は権限設定で禁止している。push が必要になった場合はユーザーに依頼する
- dev の DB を確認する SQL は、ユーザーが dev の SQL Editor で実行する前提で、読み取り専用の内容を提示する
- 権限設定の文字列パターンは完全なセキュリティ境界ではない。設定で止められない書き方でも、上記の操作は行わない

---

## 確定済み仕様の扱い

- 実装前に、作業に関係する確定済み仕様を確認する
- 確定事項を未決定事項として扱わない。新しい根拠（コード・DB の事実、法令、新しい要件）がない限り、再検討を提案しない
- 既存仕様と依頼が一致していれば、そのまま作業を進める
- 仕様変更が必要な場合は、理由と影響範囲（画面・API・DB・RLS）を示し、変更前にユーザーの承認を得る。承認前の提案を実装に使わない
- セキュリティ・法令・個人情報保護・データ整合性に問題があれば、確定済み仕様でも指摘する。問題が影響する部分は、修正方針が確定するまで作業を止める
- 仕様書と実装が異なる場合は、差異を報告する
- 確認できない事項は推測で補わず「未確認」と明示し、確認方法（読み取り専用 SQL など）を添える
- 過去の決定事項を不必要に長く繰り返さない。今回の作業に関係する内容だけを出典付きで示す
- 確定済み仕様と改善提案は分けて書く

## 設計情報の参照

優先順（上ほど優先）:
1. ユーザーの最新の明示的な決定
2. `docs/` の仕様書（`docs/security-model.md` など）
3. `supabase/migrations/` 各ファイル冒頭の設計コメント
4. 本ファイル・`TODO.md`

- memory は補助記録として扱う。古い内容が含まれることがあるため、上記の資料やコードと照合してから使う
- 現行コードは、実装の事実を確認する資料として使う（仕様の根拠にはしない）
- 記録が矛盾するときは、日付と根拠を確認する
- 既に解決済みの矛盾を未決定として扱わない
- 解決できない矛盾は推測で補わず、両方の出典を示して報告する

---

## Supabase テーブル構成（主要なもの）

| 名前 | 種別 | 用途 |
|------|------|------|
| `salesperson_profiles` | TABLE | 営業マンの本体データ（実名・bio等を含む） |
| `safe_salesperson_profiles` | VIEW | 公開用（安全列のみ・`status = 'active' AND is_visible = true` の行のみ） |
| `unlocked_profiles` | TABLE | 決済済み開示レコード（buyer_id, agent_id） |
| `profiles` | TABLE | ユーザープロフィール |
| `anonymous_reviews` | TABLE | QR 経由の口コミ（現行の口コミ投稿先） |
| `contract_reviews` | TABLE | 成約後レビュー（レガシー） |
| `company_email_verifications` | TABLE | 会社メール確認トークン（service_role のみ。migration `20261105000000`） |

### 権限・公開面
- 権限と公開面の境界は [docs/security-model.md](./docs/security-model.md) を正とする
- `safe_salesperson_profiles` は RLS ではなく、ビュー定義の列と WHERE 句が境界になる
- 実名・開示後情報は SECURITY DEFINER RPC 経由でのみ提供する（ベーステーブル直参照・VIEW への列追加はしない）
- 個別ポリシーの現状は、推測せず dev の読み取り専用 SQL で確認する

---

## 決済フロー（Stripe）

1. フロントエンド → Edge Function `create-checkout-session` を呼び出し
2. Stripe Checkout（テストカード: `4242 4242 4242 4242`）
3. Webhook `stripe-webhook-eraberu` → `unlocked_profiles` にレコード挿入
4. 詳細ページ再読み込みで実名等が表示される

---

## 認証メール（OTP）

- 営業・施主の signup 認証は **8桁OTP方式**（2026-12-07〜）。Supabase Auth の Confirm signup テンプレートが OTP 専用 HTML に設定済み
- OTP 有効期限 3600秒・再送間隔 60秒
- OTPメールテンプレートは `docs/email-templates/confirm-signup-otp.html`
- Magic Link テンプレート（Recovery・会社メール認証）は変更していない
- 施主 signup は `auth.signUp()` のみ（`emailRedirectTo` 指定なし）。`/auth/callback` ルートは存在しない
- OTP 認証待ち状態のリロード復元に `sessionStorage` を使用：`buyer_otp_email`（施主）・`salesperson_otp_email`（営業）

---

## トラブルシューティング

- **カードが表示されない**: `safe_salesperson_profiles` はベーステーブルの RLS を迂回するビューのため、RLS ではなくビューの WHERE 句（`status` / `is_visible`）と対象行のデータを確認する
- **ビルドエラー**: ブラウザ用の `supabase.ts` は `createBrowserClient` のみ使用、画面ロジックのあるページは `'use client'` を忘れずに
- **Vercelで動かない**: 環境変数を確認してRedeploy
- **OTPメールが届かない**: Supabase Dashboard → Auth → Email Templates → Confirm signup が OTP 専用テンプレートか確認する

---

## 実装TODO

→ [TODO.md](./TODO.md) を参照

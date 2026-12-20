# ERABERU セキュリティモデル

住宅営業マッチングにおいて「開示前後の情報差」が商品価値の中核であるため、
営業の個人情報・開示後情報の露出面は厳密に制御する。本書はその境界を定義する。

> 本書には Supabase の project ID・APIキー・接続情報などのシークレットは意図的に記載しない。

## salesperson_profiles と公開面の関係

| オブジェクト | 種別 | 誰が読むか | 保護機構 |
|---|---|---|---|
| `salesperson_profiles` | TABLE | 本人 / admin / （anonは安全列のみ） | RLS ＋ カラム権限 |
| `safe_salesperson_profiles` | VIEW | anon / authenticated（公開一覧） | **ビュー定義の列制限＋WHERE**（RLSではない） |
| 開示後プロフィール | RPC | 決済済みバイヤー・レビュー投稿者 | SECURITY DEFINER RPC |

## safe_salesperson_profiles のセキュリティ境界（重要）

- `safe_salesperson_profiles` は **公開営業一覧で原則使用する安全ビュー**であり、
  **postgres 所有の非 security_invoker VIEW**。
  クエリはビュー所有者（postgres）権限で実行され、**ベーステーブルの RLS・カラム権限を迂回する**。
- したがってセキュリティ境界は RLS ではなく、次の2点である：
  1. **ビュー定義に含める列**（安全列のみ）
  2. **WHERE 句** `status = 'active' AND is_visible = true AND affiliation_status = 'affiliated'`
     （P1-10 `20261210000000` で `affiliation_status` 条件を追加。多層防御）
- 公開してよい安全列：
  `id, company_name（COALESCE(companies.name, sp.company_name)）, status, is_verified, department,
   core_city, area_prefecture, available_prefectures, specialty_styles, sales_styles,
   qualifications, ai_summary, name_initials(マスク済)`
  - `company_name` は P1-10 で `LEFT JOIN companies` に変更。ブランド/FC会社名を返す。
- `profile_image_url` は **有料開示列**のため VIEW では `NULL::text` で固定。
  ストレージパスは `get_unlocked_salesperson_profile` / `get_my_unlocked_salesperson_profiles`
  の SECURITY DEFINER RPC 経由でのみ返す。フロントエンドは RPC 取得後に
  Supabase Storage の署名付きURL（300秒）に変換して表示する。

### 追加禁止列（絶対に VIEW / 公開面へ出さない）
`real_name`, `family_name`, `given_name`, `application_email`,
`application_company_name`, `qr_token`, `user_id`,
`bio`, `contract_count`, `experience_years`

- 前7列は個人情報・なりすまし材料（特に `qr_token` は口コミ投稿の詐称に直結）。
- `bio` / `contract_count` / `experience_years` は**開示後にのみ提供する商品価値情報**。
- `SELECT *` 化、および上記列の追加は**個人情報・商品価値の漏洩に直結するため厳禁**。

## 実名・開示後情報の提供経路

実名等は VIEW でもベーステーブル直参照でもなく、**SECURITY DEFINER RPC 経由に限定**する：
- `get_unlocked_salesperson_profile(p_agent_id)` … 決済済みバイヤー向け（単一）
- `get_my_unlocked_salesperson_profiles()` … 決済済みバイヤー向け（一覧）
- `get_salesperson_name_for_reviewer(p_salesperson_id)` … オファー/口コミ実績のある投稿者向け

P1-9 (`20261215000000`) で上記3 RPC にいずれも `status = 'active' AND affiliation_status = 'affiliated'`
の条件を追加。suspended / rejected / unaffiliated の営業への開示後アクセスを DB レベルで遮断する。
（`is_visible = false` は購入済み情報の閲覧では許容。新規開示は safe_salesperson_profiles で防止済み）

### is_salesperson_viewable_by_buyer（P1-9 追加ヘルパー）

- **目的**: 上記 `active + affiliated` 条件のロジックを一元化し、RLS ポリシーでも再利用可能にする。
- **権限**: `SECURITY DEFINER`・`authenticated` 専用（anon / PUBLIC は EXECUTE 剥奪）。
- **利用箇所**: `anonymous_reviews` / `contract_reviews` の RLS ポリシー（P1-9 更新）で使用。
- 署名: `is_salesperson_viewable_by_buyer(p_salesperson_id uuid) RETURNS boolean`

## ベーステーブル直参照の制約（2026-07-05 P0 修正後）

- `salesperson_profiles` への anon 直読みは**安全列のカラム権限のみ**（秘匿列は権限なし）。
- authenticated の行可視性は **本人（user_id = auth.uid()）と admin のみ**。
  公開中の他営業行は直参照できない（公開閲覧は `safe_salesperson_profiles` 経由）。
- **営業本人による自プロフィール参照は、現状は本人行のみ許可する RLS（user_id = auth.uid()）で行う。
  将来的に専用 RPC 化を検討する。**
- 公開読取ポリシー（`anon can read safe columns` / `anon can lookup salesperson by qr_token`）は
  `TO anon` に限定済み。`TO public`（authenticated を含む）へ戻してはならない。

参照: 関連する P0/P1 対応の経緯は開発メモを参照。

## P1-3: IP名寄せ（link_anonymous_reviews_by_ip）の止血

IP による名寄せ（`link_anonymous_reviews_by_ip`）は、自己申告IPを信じるため
他人の匿名レビューを乗っ取れる経路があった（深刻度: 高）。2026-07 に本体を無効化
（常に0を返す）して止血。恒久対処として、投稿フロー再設計（匿名投稿のメール認証
必須化＋アカウントの検証済みメールをサーバー側でハッシュ照合する名寄せ、または
DROP）を次回検討する。それまでの扱い: 止血済み（名寄せ機能は停止中）。

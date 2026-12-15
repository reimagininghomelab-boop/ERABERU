# STEP1：既存DB構造確認結果

P1-10-3-1 の作業前確認。migration ファイル・コード・仕様書から読み取り専用で確認した結果。
確認日: 2026-12-08。DB への SQL 実行なし。

---

## 1. `companies` テーブル

### 確認済み列

| 列名 | 型 | 備考 |
|---|---|---|
| `id` | `uuid` | PK |
| `name` | `text` | 会社名。`safe_salesperson_profiles` の `COALESCE(c.name, sp.company_name)` で使用 |
| `domains` | `text[]` | 認証用ドメイン一覧。`confirm_company_email` が `to_jsonb()` 後 `?` 演算子で照合 |

### 参照箇所

- `src/app/api/salesperson/register-profile/route.ts`: `select('id, name, domains')`
- `src/app/salesperson/register/page.tsx`: `select('id, name, domains')` → `type Company = { id: string; name: string; domains: string[] }`
- `supabase/migrations/20261105000000_company_email_verification.sql`: `confirm_company_email` 内で `SELECT to_jsonb(c.domains)` → `v_domains ? split_part(v_email, '@', 2)`

### 未確認事項

- 上記3列以外に列がある可能性あり（migration では定義がなく、初期スキーマは管理外）
- RLS・GRANT 状態は SQL 未実行のため未確認
- **確認 SQL（dev SQL Editor で読み取り専用実行）:**
  ```sql
  SELECT column_name, data_type, udt_name, is_nullable
  FROM information_schema.columns
  WHERE table_schema = 'public' AND table_name = 'companies'
  ORDER BY ordinal_position;
  ```

---

## 2. `salesperson_profiles` テーブル

### 確認済み列

| 列名 | 型 | 備考 |
|---|---|---|
| `id` | `uuid` | PK |
| `user_id` | `uuid` | FK → `auth.users` |
| `company_id` | `uuid` | FK → `companies.id`。NULL 許可（その他の会社） |
| `company_name` | `text` | 登録時の会社名スナップショット |
| `application_company_name` | `text` | 「その他の会社」選択時の申告社名 |
| `application_email` | `text` | 申告会社メールアドレス |
| `company_email_verified_at` | `timestamptz` | 追加: migration 20261105000000。NULL = 未確認 |
| `is_verified` | `boolean` | ドメイン一致フラグ |
| `status` | `text` | `pending` / `active` / `admin_hidden` / `suspended` / `rejected` |
| `is_visible` | `boolean` | 本人の公開希望。既定値 true |
| `family_name` | `text` | |
| `given_name` | `text` | |
| `family_name_kana` | `text` | migration 20261028040826 で正規化トリガーあり |
| `given_name_kana` | `text` | |
| `real_name` | `text` | DBトリガーが姓名から生成 |
| `name_initials` | `text` | DBトリガーがフリガナから生成。A.B. 形式以外は公開 VIEW で NULL |
| `department` | `text` | |
| `core_city` | `text` | |
| `available_prefectures` | `text[]` or similar | |
| `area_prefecture` | - | `safe_salesperson_profiles` に列あり |
| `qualifications` | `text[]` or similar | |
| `sales_styles` | `jsonb` | スライダー形式の値 |
| `bio` | `text` | |
| `specialties` | `text[]` or similar | ALLOWED_SPECIALTIES 最大5つ |
| `specialty_styles` | - | `safe_salesperson_profiles` に列あり（`specialties` と別物の可能性あり） |
| `ai_summary` | `text` | |
| `profile_image_url` | `text` | |
| `qr_token` | `uuid` | |

### 権限（migration から確認済み）

| ロール | 権限 |
|---|---|
| `authenticated` | SELECT, UPDATE（INSERT・DELETE は剥奪済み） |
| `service_role` | 全権限（INSERT は register-profile API のみ） |
| `anon` | migration に GRANT 記述なし（anon は SELECT 可能な可能性あり。要確認） |

### RLS

- 有効。ポリシーの内容は migration から一部確認可能
- `block_status_self_approve` トリガー: `status` / `is_verified` の本人変更を管理者 UUID 以外で拒否
- `block_company_self_change` トリガー: 会社情報・`company_email_verified_at` の本人変更を拒否

---

## 3. `company_email_verifications` テーブル

migration `20261105000000` で作成。

| 列名 | 型 | 備考 |
|---|---|---|
| `id` | `uuid` | PK |
| `salesperson_id` | `uuid` | FK → `salesperson_profiles(id)` ON DELETE CASCADE |
| `email` | `text` | 送信先メール（確認時に照合） |
| `token_hash` | `text` | SHA-256 ハッシュ UNIQUE |
| `expires_at` | `timestamptz` | |
| `created_at` | `timestamptz` | DEFAULT now() |
| `used_at` | `timestamptz` | |
| `invalidated_at` | `timestamptz` | |

### 権限

- RLS 有効・ポリシーなし
- `anon` / `authenticated`: 権限なし
- `service_role`: SELECT, INSERT, UPDATE のみ

---

## 4. `safe_salesperson_profiles` VIEW

`safe_salesperson_profiles` は `status = 'active' AND is_visible = true` のみ公開。
14列（`id`, `company_name`, `status`, `is_verified`, `department`, `core_city`, `available_prefectures`, `specialty_styles`, `qualifications`, `sales_styles`, `area_prefecture`, `ai_summary`, `name_initials`, `profile_image_url`）。

`company_email_verified_at` は列に含まない（真偽値判定にのみ使用）。

---

## 5. SECURITY DEFINER RPC（確認済み）

| 関数 | 目的 | EXECUTE 権限 |
|---|---|---|
| `confirm_company_email(text)` | 会社メール確認 + 公開判定 | service_role のみ |
| `issue_company_email_verification(uuid, text)` | 確認トークン発行 | service_role のみ |
| `get_salesperson_by_qr_token(text)` | QR照合 | anon |
| `submit_email_verified_review(uuid, int, text, text, text, uuid)` | QR口コミ投稿 | 要確認 |
| `check_signup_rate_limit(text, text)` | レート制限チェック | service_role のみ |
| `lookup_signup_user_for_resend(text)` | 再送判定 | service_role のみ |

---

## 6. P1-10-3-1 に関係する既存制約

1. `companies.domains` は `text[]` 型。`confirm_company_email` が `to_jsonb()` で変換して使用。
   - 新テーブル `company_domains` を追加する場合、このRPCの照合ロジックを変更する必要がある
   - **B案では `company_domains` テーブルを作らず、`companies` にドメイン関連列を追加する方針**（P1-10-2 確定）

2. `prevent_salesperson_company_change` トリガーは `current_user` で判定。`company_id` の変更は authenticated では不可。

3. `safe_salesperson_profiles` VIEW の `company_name` は `COALESCE(c.name, sp.company_name)` のため、
   `companies.name` を変更すると即時反映される（スナップショットのフォールバックあり）。

---

## 7. 未確認事項（SQL実行なしでは確認不能）

以下は dev SQL Editor で確認すること。P1-10-3-1 の migration 作成前に必要。

```sql
-- (1) companies の全列確認
SELECT column_name, data_type, udt_name, character_maximum_length, is_nullable, column_default
FROM information_schema.columns
WHERE table_schema = 'public' AND table_name = 'companies'
ORDER BY ordinal_position;

-- (2) companies の RLS・権限確認
SELECT grantee, privilege_type FROM information_schema.role_table_grants
WHERE table_schema = 'public' AND table_name = 'companies';

SELECT relrowsecurity FROM pg_class WHERE oid = 'public.companies'::regclass;

-- (3) salesperson_profiles の全列確認（specialty_styles・area_prefecture 等）
SELECT column_name, data_type, udt_name, is_nullable, column_default
FROM information_schema.columns
WHERE table_schema = 'public' AND table_name = 'salesperson_profiles'
ORDER BY ordinal_position;

-- (4) confirm_company_email の domains 照合が text[] で動作しているか確認
SELECT pg_get_functiondef('public.confirm_company_email(text)'::regprocedure);
```

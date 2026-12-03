# P0 セキュリティ修正 実装計画（調査・計画のみ / 未適用）

本書は **計画のみ**。本書作成時点で、コード変更・SQL実行・migration作成・commit・push・本番DB変更は
一切行っていない。記載の SQL は「適用予定の内容」を示す説明であり、migration ファイルではない。

- 前提調査: Phase 0 本番DB調査（2026-09-29 完了）
- 対象: ERABERU 本番（Supabase `sales-review`）
- 分類: **P0**＝管理画面制作より先に必須 / **P1**＝管理画面改修と同時でよい / **P2**＝公開前まででよい

---

## 1. 呼び出し元マップ（コードベース全体検索の結果）

RPC / テーブル書き込みの実呼び出し元は以下がすべて。

| DB オブジェクト | 呼び出し元 | クライアント種別 | 備考 |
|---|---|---|---|
| `submit_anonymous_review` | [route.ts:30](src/app/api/review/submit/route.ts#L30) | anon key | **このルートを呼ぶ画面コードが存在しない（デッドルート）** |
| `submit_email_verified_review`（6引数版） | [route.ts:79](src/app/api/review/submit-email-verified/route.ts#L79) | anon key（Authorization ヘッダ無し）→ 関数内 `auth.uid()` は **NULL**。`p_user_id` を明示的に渡している | 本番の実投稿経路 |
| `submit_email_verified_review`（他 2 overload） | 呼び出し元なし | — | 未使用 |
| `submit_authenticated_review` | [route.ts:57](src/app/api/review/submit-authenticated/route.ts#L57) | anon key ＋ ユーザー JWT を `Authorization` に付与 → `auth.uid()` は **有効** | 本番の実投稿経路 |
| `link_anonymous_reviews_by_ip` | [route.ts:34](src/app/api/review/link-to-user/route.ts#L34) ← [login/page.tsx:66](src/app/auth/login/page.tsx#L66) | ユーザー JWT | 本番関数は常に 0 を返す（無効化済み） |
| `get_salesperson_by_qr_token` | [[token]/page.tsx:50,85](src/app/review/[token]/page.tsx#L50) | anon | 設計上 anon 公開 |
| `get_salesperson_name_for_reviewer` | [write/page.tsx:90](src/app/review/write/[salesperson_id]/page.tsx#L90) | authenticated | |
| `get_unlocked_salesperson_profile` / `get_my_unlocked_salesperson_profiles` / `get_my_submitted_phases` | 詳細ページ・検索・マップ | authenticated | |
| `contract_reviews` **UPDATE** | [admin/page.tsx:121,147](src/app/admin/page.tsx#L121) のみ | 管理者ブラウザ（authenticated） | **INSERT / DELETE の呼び出し元はコード上に存在しない** |
| `contract_reviews` SELECT | 管理画面・AI ルート・[[id]/page.tsx:59,68](src/app/salesperson/[id]/page.tsx#L59) | | |
| `anonymous_reviews` UPDATE | [admin/page.tsx:200,213](src/app/admin/page.tsx#L200)、[dashboard/page.tsx:174](src/app/salesperson/dashboard/page.tsx#L174)（ボタンは現在無効化中） | authenticated | |
| `salesperson_profiles.qr_token` UPDATE | [admin/page.tsx:230](src/app/admin/page.tsx#L230)、[dashboard/page.tsx:160](src/app/salesperson/dashboard/page.tsx#L160)（`crypto.randomUUID()` をクライアント生成） | authenticated | |
| `salesperson_profiles` その他 UPDATE | dashboard: `is_visible`(148) / `profile_image_url`(235) / `handleSaveSettings`(244 の 14 列) ／ admin: `status`(154,240) | authenticated | `handleSaveSettings` は `qr_token` / `status` / `is_verified` を送っていない |

重要な含意：

- **`qr_token` は URL パス（`/review/<token>`）に現れる準公開値**。印刷 QR を見た第三者は必ず token を知る。
  したがって「token を知っていること」を認可根拠にはできない。
- `contract_reviews` は**実質レガシー**（24 件、新規投稿は `anonymous_reviews` 系へ移行済み）。
  書き込みは管理者の承認操作のみ。ここを締めても施主向け機能は壊れない。

---

## 2. 優先順位サマリ

| ID | 内容 | 深刻度 | 攻撃コスト | フロント変更 | 分類 |
|---|---|---|---|---|---|
| **M1** | `submit_anonymous_review` の anon 実行封鎖＋デッドルート削除 | 致命 | anon key のみ（公開値） | ルート1本削除 | P0 |
| **M2** | `contract_reviews` の投稿者 UPDATE 封鎖（自己承認・管理列改竄） | 致命 | ログインのみ | なし | P0 |
| **M3** | `submit_email_verified_review` を service_role 専用化（`p_user_id` 偽装封鎖） | 高 | anon key＋token | 1ファイル | P0 |
| **M4** | `submit_authenticated_review` の anon 封鎖＋`auth.uid()` ガード | 中〜高 | anon key | なし | P0 |
| **M5** | 未使用 overload の DROP | 中（攻撃面縮小） | — | なし | P0（M3 安定後） |
| **M6** | `qr_token` UNIQUE INDEX | 中 | 営業アカウント＋他人の token | なし | P0 |
| P1-1〜9 | 管理 RPC 化 / 管理者判定統一 / `qr_token` 列権限＋回転 RPC / pepper の DB 移管 / 不要 anon GRANT 剥奪 / IP名寄せ DROP など | — | — | 有 | P1 |
| P2-1〜6 | CHECK 制約 / レート制限 / 監査ログ / レガシー整理 / 不変条件テスト | — | — | 有 | P2 |

**P0 の適用順序: M1 → M2 → M3 → M4 → M6 →（数日本番監視）→ M5**
M1・M2 は他と独立かつ既存機能への影響が実質ゼロなので最初に単独適用する。

---

## 3. P0 詳細

### M1. `submit_anonymous_review` の anon 実行封鎖 ＋ デッドルート削除

**問題点**
- `submit_anonymous_review` は SECURITY DEFINER かつ anon に EXECUTE がある。
- 重複判定は IP のみで、その IP は呼び出し側が引数 `p_ip` で自己申告する。
- 唯一の呼び出し元 `/api/review/submit` は**どの画面からも呼ばれていない**（完全なデッドコード）。
- この経路はメール認証も同意記録（`review_consents`）も通らない。

**想定される攻撃・誤操作**
- 攻撃者はブラウザから見える anon key と、QR/URL から得た `qr_token` だけで Supabase REST を直接叩き、
  **任意の営業に対して無制限に偽口コミを投稿**できる。`p_ip` を毎回変えれば重複判定も無効化される。
- 現在 `anonymous_reviews` は 187 件すべて `visible`＝投稿は即公開。評価平均・AI 紹介文まで汚染される。
- 同意記録のない投稿が生まれ、法務上の説明可能性も崩れる。

**修正方法**
- 関数の EXECUTE を anon / authenticated / public から剥奪（関数本体は当面残す）。
- デッドルート `src/app/api/review/submit/` を削除。

**DB migration で変更する内容（予定・未作成）**
```sql
REVOKE EXECUTE ON FUNCTION public.submit_anonymous_review(<実シグネチャ>)
  FROM anon, authenticated, PUBLIC;
-- 実シグネチャは適用前に pg_proc で確認して確定する
```

**フロント/API 側で必要な変更**
- `src/app/api/review/submit/route.ts` を削除（順序依存なし）。

**既存機能への影響** なし（呼び出し元ゼロ）。
**後方互換性** 破壊なし。外部の運用スクリプト等から直接叩いていないことのみ事前確認。
**適用前確認**
1. `pg_proc` で正確なシグネチャ・SECURITY DEFINER・owner を確認。
2. `information_schema.routine_privileges` で現在の grantee を記録（ロールバック用）。
3. Vercel ログで `/api/review/submit` へのアクセスが 0 件であることを確認。
4. `anonymous_reviews` の件数を記録（187）。

**適用後テスト**
- anon key で該当 RPC を直接呼ぶ → `permission denied for function`。
- `/review/<token>` のメール認証投稿フロー（現行経路）が通ることを 1 件実施。
- `anonymous_reviews` 件数がテスト投稿分のみ増加。

**ロールバック** `GRANT EXECUTE ON FUNCTION ... TO anon;` ＋ 削除したルートを git revert。

---

### M2. `contract_reviews` の投稿者 UPDATE 封鎖

**問題点**
- authenticated に `contract_reviews` の**全列 UPDATE** 権限がある。
- RLS ポリシー `users can update own reviews`（`user_id = auth.uid()`）で投稿者が自分の行を更新できる。
- 更新可能列に `is_approved` / `first_approved_at` / `salesperson_id` / `user_id` が含まれる。
- UPDATE を制限する trigger は存在しない。

**想定される攻撃・誤操作**
1. **自己承認**: 投稿者が自分の口コミを `is_approved = true` に書き換え、モデレーションを完全にバイパス。
   詳細ページは `is_approved = true` で他人のレビューを表示するため即時公開される。
2. **付け替え**: `salesperson_id` を書き換え、任意の営業に自分の口コミ（低評価含む）を移植。
3. **なりすまし／追跡不能化**: `user_id` を他人の UUID に書き換える。
4. **承認履歴の改竄**: `first_approved_at` を消して AI 紹介文の自動再生成を何度も発火させる。
5. 誤操作としても、承認後の `content` すり替えが無審査で通る。

**修正方法（フロント変更ゼロの最小案を採用）**
- RLS ポリシー `users can update own reviews` を DROP。
- 管理者 UPDATE ポリシーの存在を確認（無ければ本 migration 内で作成）。
- あわせて authenticated の列権限を `is_approved, first_approved_at` のみに絞る
  （管理者も authenticated なので、この 2 列は残す必要がある）。
- 呼び出し元が存在しない INSERT / DELETE 権限も剥奪。
- ※ `is_approved` 列権限すら持たせない恒久形（管理 RPC 化）は **P1-1**。P0 では RLS で止血する。

**DB migration で変更する内容（予定・未作成）**
```sql
DROP POLICY IF EXISTS "users can update own reviews" ON public.contract_reviews;

-- 管理者 UPDATE ポリシーが無い場合のみ作成（既存の管理者判定方式に合わせる）
-- CREATE POLICY "admin can moderate contract_reviews" ON public.contract_reviews
--   FOR UPDATE TO authenticated USING (<既存の管理者判定式>) WITH CHECK (<同式>);

REVOKE UPDATE, INSERT, DELETE ON public.contract_reviews FROM authenticated;
GRANT UPDATE (is_approved, first_approved_at) ON public.contract_reviews TO authenticated;
```

**フロント/API 側で必要な変更** なし。
管理画面 [admin/page.tsx:121,147](src/app/admin/page.tsx#L121) は `is_approved` / `first_approved_at`
のみを更新しているため、そのまま動作する。

**既存機能への影響**
- 施主側: `contract_reviews` への書き込み UI が存在しないため影響なし（SELECT は不変）。
- 管理側: 承認/非承認ボタンは動作継続。**要検証ポイントはここだけ。**

**後方互換性** 保たれる。将来 `contract_reviews` に新規投稿機能を作る場合は RPC 経由前提になる。

**適用前確認**
1. `pg_policies` で `contract_reviews` の全ポリシー定義文を取得・保存（ロールバック用）。
2. **管理者 UPDATE ポリシーの有無と判定式**を確認。無い場合は作成を同 migration に含める。
3. `information_schema.column_privileges` で現行の列権限を記録。
4. 24 件の `id, is_approved, first_approved_at` を CSV でエクスポート。

**適用後テスト**
- 一般ユーザー JWT で自分の行を `is_approved = true` に UPDATE → 0 行更新 or 権限エラー。
- 同ユーザーで `salesperson_id` / `user_id` / `content` UPDATE → 拒否。
- 管理者で承認 → 成功、`first_approved_at` 付与、AI 自動再生成が発火。
- 管理者で非承認 → 成功。
- 営業詳細ページの承認済みレビュー表示が変わらない。

**ロールバック**
```sql
GRANT UPDATE ON public.contract_reviews TO authenticated;
-- 保存した定義文で "users can update own reviews" を再作成
```

---

### M3. `submit_email_verified_review` を service_role 専用化（`p_user_id` 偽装の封鎖）

**問題点**
- 3 つの overload すべてが anon から EXECUTE 可能。
- 6 引数版は呼び出し側から `p_user_id` を渡せ、関数内でそれが本人かを検証していない。
- `p_email_hash` も呼び出し側が渡す値で、サーバー pepper と整合しているかを関数内で検証できない。
- 本番の実呼び出しは **anon key クライアント**からで `auth.uid()` は NULL。
  → **`auth.uid()` を使う形に単純変更すると本番フローが壊れる**（最重要の注意点）。

**想定される攻撃・誤操作**
- anon key ＋ `qr_token` だけで、**任意の `user_id` に紐づく口コミを捏造**できる。
  被害ユーザーのマイページ／詳細ページ上で「本人が投稿した」ように見え、
  `get_my_submitted_phases` の判定や投稿権限判定にも影響する。
- `p_email_hash` を他人の値に合わせられれば、重複上書き（`superseded`）ロジックを悪用して
  **他人の既存口コミを実質的に消去・差し替え**できる。
- メール認証を経ずに投稿でき、`review_consents` も残らない。

**修正方法（既存フローを壊さない形）**
- API ルートは**すでにサーバー側で** `supabase.auth.getUser(access_token)` によりトークンを検証し、
  `EMAIL_HASH_PEPPER` でハッシュを生成している。**信頼境界は API ルートに置くのが正しい。**
- よって RPC を **service_role 専用**にする：
  1. `REVOKE EXECUTE ... FROM anon, authenticated, PUBLIC` / `GRANT ... TO service_role`。
  2. ルート側の RPC 呼び出しを anon クライアント → **既存の `getServiceClient()`** に切り替える
     （同ルートは `review_consents` insert で既に service role を使用しており、
     `SUPABASE_SERVICE_ROLE_KEY` は設定済み。新規環境変数は不要）。
     `getServiceClient()` の null チェックを RPC 呼び出し前に移動する。
  3. 念のため関数先頭に防御的ガードを追加（`p_user_id` が `auth.users` に存在すること等）。
- ※ pepper を DB 側に移して `email_hash` を DB 内で算出する恒久形は **P1-4**（P0 ではやらない）。

**DB migration で変更する内容（予定・未作成）**
```sql
REVOKE EXECUTE ON FUNCTION public.submit_email_verified_review(<6引数シグネチャ>)
  FROM anon, authenticated, PUBLIC;
GRANT  EXECUTE ON FUNCTION public.submit_email_verified_review(<6引数シグネチャ>)
  TO service_role;
-- 未使用の他 2 overload も同様に REVOKE（DROP は M5）
```

**フロント/API 側で必要な変更**
- [submit-email-verified/route.ts:79](src/app/api/review/submit-email-verified/route.ts#L79)
  の `supabase.rpc(...)` を service client の `rpc(...)` に変更（1 箇所）。
- **適用順序の注意**: DB の REVOKE を先に入れると、デプロイ完了までの数分間 QR 投稿が 500 になる。
  → **フロントを先に Vercel デプロイし、動作確認後に REVOKE を適用する。**
  service_role は REVOKE の影響を受けないため、この順序なら無停止で移行できる。

**既存機能への影響** QR 経由メール認証投稿の唯一の経路。ここだけが検証対象。
**後方互換性** 引数シグネチャは変えないためルート側の引数は無変更。
Edge Function 等から anon で呼んでいる箇所がないことを事前確認。

**適用前確認**
1. Vercel Production に `SUPABASE_SERVICE_ROLE_KEY` が設定済みであることを確認。
2. 3 overload の正確なシグネチャと現在の権限を記録。
3. `anonymous_reviews` の件数・`status` 分布を記録（187 / 全件 visible）。

**適用後テスト**
- 実メールで `/review/<token>` → OTP → 投稿 → 成功。`anonymous_reviews` に 1 件、
  `review_consents` に対応行、`user_id` と `email_hash` が正しい。
- 同一メール×同一営業×同一フェーズで再投稿 → 旧行が `superseded`、新行が `visible`。
- anon key で RPC 直叩き → `permission denied`。
- authenticated JWT で RPC 直叩き → `permission denied`。

**ロールバック**
- DB: `GRANT EXECUTE ... TO anon;`（即時復旧）。
- フロント: 1 コミット revert。DB を戻せばフロントを戻さなくても動作する。

---

### M4. `submit_authenticated_review` の anon 封鎖 ＋ `auth.uid()` ガード

**問題点**
- SECURITY DEFINER で anon / authenticated 双方に EXECUTE。
- 関数内で `auth.uid() IS NOT NULL` を確認せず、`auth.uid()` をそのまま `user_id` に INSERT。

**想定される攻撃・誤操作**
- anon 実行時 `user_id` が NULL のまま口コミが INSERT される（NOT NULL 制約が無い場合）。
  誰にも紐づかない口コミが公開面に出る、あるいは `user_id` 前提の後続処理が壊れる。
- API ルートを経由しないため `review_consents` が記録されず、同意なし投稿が発生。
- ルート側の同意チェック（`consentAccepted`）もバイパスされる。

**修正方法**
- `REVOKE EXECUTE FROM anon, PUBLIC`（authenticated は維持＝現行フローは JWT 付きで呼んでいる）。
- 関数先頭に `IF auth.uid() IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;` を追加。
- 関数本体の他ロジック（phase/rating 検証、重複判定、例外メッセージ）は変更しない。

**DB migration で変更する内容（予定・未作成）**
```sql
CREATE OR REPLACE FUNCTION public.submit_authenticated_review(<既存シグネチャ>) ...
-- 既存本体そのまま ＋ 先頭ガードのみ追加

REVOKE EXECUTE ON FUNCTION public.submit_authenticated_review(<既存シグネチャ>) FROM anon, PUBLIC;
GRANT  EXECUTE ON FUNCTION public.submit_authenticated_review(<既存シグネチャ>) TO authenticated;
```

**フロント/API 側で必要な変更** なし
（[submit-authenticated/route.ts:46-50](src/app/api/review/submit-authenticated/route.ts#L46) が
`Authorization: Bearer <user JWT>` を付与しているため `auth.uid()` は有効）。

**既存機能への影響** `/review/write/[salesperson_id]` の投稿のみ。エラー文言マッピングは不変。
**後方互換性** 保たれる（引数・戻り値・例外メッセージを変えない）。

**適用前確認**
1. 現在の関数定義を全文取得・保存（`CREATE OR REPLACE` のロールバック用）。
2. `user_id IS NULL` の既存行が無いか確認（あれば別途調査）。
3. 例外メッセージ（`invalid_phase` / `invalid_rating` / `salesperson_not_found` / `duplicate_review`）を
   ルート側マッピングと突き合わせ、変更しないことを確認。

**適用後テスト**
- ログイン施主で契約後レビュー投稿 → 成功、`user_id` が本人、`review_consents` 1 行。
- 同フェーズ二重投稿 → 409 `duplicate_review`（文言不変）。
- anon key で RPC 直叩き → `permission denied`。
- `Authorization` なしの呼び出し → `not_authenticated`。

**ロールバック** 保存した旧定義で `CREATE OR REPLACE` ＋ `GRANT EXECUTE TO anon`。

---

### M5. 未使用 overload の DROP（M3 本番安定後）

**問題点** `submit_email_verified_review` に 3 overload。使用は 6 引数版のみ。
未使用 overload は将来の GRANT ミスや誤呼び出しで再び攻撃面になる。

**想定される誤操作** 権限付与や修正を別 overload に入れてしまい、封鎖できたと誤認する。

**修正方法** M3 適用から数日以上、本番で新方式の投稿成功を確認した後に未使用 2 本を DROP。

**DB migration で変更する内容（予定・未作成）**
```sql
DROP FUNCTION IF EXISTS public.submit_email_verified_review(<未使用シグネチャA>);
DROP FUNCTION IF EXISTS public.submit_email_verified_review(<未使用シグネチャB>);
```

**フロント/API 側で必要な変更** なし
**既存機能への影響** なし（呼び出し元なし）。ただし **overload が消えると引数省略時の解決先が変わる**ため、
6 引数版は必ず全引数明示で呼び続ける（現行コードは全引数明示済み）。
**後方互換性** 引数を一部省略して呼ぶ外部利用があれば壊れる → 事前確認事項。
**適用前確認** 2 本の定義全文を保存。M3 以降の投稿成功ログを確認。
**適用後テスト** QR 投稿 1 件成功。`pg_proc` に 6 引数版のみ残存。
**ロールバック** 保存した定義文で `CREATE FUNCTION` を再実行（権限は付与しない）。

---

### M6. `qr_token` の UNIQUE INDEX

**問題点**
- `salesperson_profiles.qr_token` に UNIQUE 制約も UNIQUE INDEX も無い。
- 値はクライアント側 `crypto.randomUUID()` で生成され、営業本人・管理者が直接 UPDATE できる。
- `anonymous_reviews.qr_token` には通常 INDEX のみ。

**想定される攻撃・誤操作**
- 営業アカウント保有者が、他人の `qr_token`（URL・印刷 QR から入手可能）を**自分の行にコピー**できる。
  → `get_salesperson_by_qr_token` が複数行を返し、
  他営業の QR から入った投稿が自分に付く／別人に付く（口コミの窃取・誤配属）。
- 再発行時の偶発衝突や、空文字・短い固定値設定による運用事故。

**修正方法（P0 は最小）**
- 既存重複を確認（9 件なので即確認可）。
- `NOT NULL` の行に対する部分 UNIQUE INDEX を作成。
- ※ 列の UPDATE 権限剥奪＋サーバー生成の回転 RPC（`gen_random_uuid()`）は **P1-3**。
  UNIQUE だけ先に入れれば「他人の token へ衝突させる」経路は塞がる。

**DB migration で変更する内容（予定・未作成）**
```sql
-- 事前:
-- SELECT qr_token, count(*) FROM salesperson_profiles
--  WHERE qr_token IS NOT NULL GROUP BY 1 HAVING count(*) > 1;

CREATE UNIQUE INDEX CONCURRENTLY IF NOT EXISTS salesperson_profiles_qr_token_key
  ON public.salesperson_profiles (qr_token) WHERE qr_token IS NOT NULL;
```

**フロント/API 側で必要な変更**
- なし。ただし再発行時に UNIQUE 違反（`23505`）が返り得るため、
  [admin/page.tsx:230](src/app/admin/page.tsx#L230) /
  [dashboard/page.tsx:160](src/app/salesperson/dashboard/page.tsx#L160)
  のエラー表示（現状ほぼ silent）の改善は P1 に含める。

**既存機能への影響** 既存重複が無ければゼロ。`/review/<token>` の解決が一意になる（改善）。
**後方互換性** 保たれる。
**適用前確認** 重複 0 件・NULL 件数を確認。`CONCURRENTLY` はトランザクション外で実行する必要あり。
**適用後テスト**
- `pg_indexes` に UNIQUE INDEX が存在。
- 管理画面・ダッシュボードから QR 再発行 → 成功し新 token で `/review/<token>` が開く。
- 他営業の token を自分の行に UPDATE → UNIQUE 違反で失敗。

**ロールバック** `DROP INDEX CONCURRENTLY salesperson_profiles_qr_token_key;`

---

## 4. P1（管理画面改修と同時でよい）

| ID | 内容 | 理由・メモ |
|---|---|---|
| P1-1 | **管理操作の RPC 化**（管理 RPC は現在 0 本）。`admin_set_contract_review_approval` / `admin_set_anonymous_review_status` / `admin_set_salesperson_status` / `admin_rotate_qr_token` を SECURITY DEFINER で作成し、管理画面のテーブル直 UPDATE を全廃。完了後 M2 の `GRANT UPDATE (is_approved, first_approved_at)` も剥奪できる | 管理画面改修と不可分。P0 では RLS で止血済み |
| P1-2 | **管理者判定の一元化**。現状 `anonymous_reviews`/`contract_reviews`/`offers` はメール判定、`salesperson_profiles` は UUID 判定、`qr_token` 関連にもメール判定が混在。`is_admin()` 関数＋`admin_users` テーブルに統一 | 判定不一致・判定漏れが最大のリスク源 |
| P1-3 | `qr_token` の列 UPDATE 権限剥奪 ＋ `rotate_my_qr_token()` / 管理者用回転 RPC（DB 側 `gen_random_uuid()`）。列権限を絞る際は dashboard が更新する 16 列（`handleSaveSettings` 14 列＋`is_visible`＋`profile_image_url`）を網羅確認 | M6 の恒久形 |
| P1-4 | `email_hash` 生成の DB 側移管（pepper を DB に置き関数内で算出）。実現すれば `p_email_hash` 引数を廃止でき、他人ハッシュ指定による `superseded` 悪用が構造的に不可能になる | M3 の恒久形。pepper 移行設計が必要 |
| P1-5 | **不要な anon GRANT の棚卸しと剥奪**（複数テーブルに残存）。公開読取は `safe_salesperson_profiles` 経由に一本化 | 公開面の実害は未検出だが攻撃面として残る |
| P1-6 | `link_anonymous_reviews_by_ip` の **DROP**（本番は常に 0 を返す無効化済み）＋ `/api/review/link-to-user` と [login/page.tsx:66](src/app/auth/login/page.tsx#L66) の呼び出し削除 | 止血済みのため P0 ではない |
| P1-7 | 口コミ投稿権限判定の厳格化: [write/page.tsx:69](src/app/review/write/[salesperson_id]/page.tsx#L69) は `offers` を `salesperson_id` のみで count し `buyer_id` で絞っていない。`offers` の SELECT ポリシーが自分の行に限定されているかを**必ず確認**。限定されていなければ本項目は **P0 相当に繰り上げ** | 要確認事項。権限判定はサーバー側 RPC へ寄せるのが望ましい |
| P1-8 | 営業ダッシュボードの口コミ hide/show（現在ボタン無効化中）の恒久設計。`anonymous_reviews.status` の意味分離（管理モデレーション／営業表示希望／上書き）は既存の「口コミモデレーション恒久設計」に従う | 3 軸分離の設計が前提 |
| P1-9 | フロント `ADMIN_EMAILS` の重複解消（[admin/page.tsx:8](src/app/admin/page.tsx#L8), [auto-regenerate/route.ts:6](src/app/api/ai/auto-regenerate/route.ts#L6), [sales-intro/route.ts:6](src/app/api/ai/sales-intro/route.ts#L6), [Header.tsx:8](src/components/Header.tsx#L8)）→ 単一モジュール化し、権限判定は DB 側を正とする | フロント判定は UI 表示用に限定 |

## 5. P2（公開前まででよい）

| ID | 内容 |
|---|---|
| P2-1 | `anonymous_reviews.status` / `offers.status` の CHECK 制約追加（現在は制約なし。値の集合を確定してから） |
| P2-2 | 投稿レート制限（自己申告 IP ではなくサーバー側の実 IP＋メール単位）と連投検知 |
| P2-3 | 管理操作の監査ログテーブル（誰が何をいつ承認／非公開にしたか） |
| P2-4 | `contract_reviews` のレガシー整理（`anonymous_reviews` への統合、または読み取り専用凍結の明文化） |
| P2-5 | `salesperson_profiles` 本人参照の専用 RPC 化（security-model.md 記載の将来課題） |
| P2-6 | 不変条件のテスト自動化（anon / authenticated から禁止操作が拒否されることを CI で検証） |

---

## 6. 適用前に確定が必要な未確定事項

1. `contract_reviews` に**管理者 UPDATE ポリシーが存在するか**、その判定式（M2 の成否を左右する最重要項目）。
2. `submit_*` 各関数の**正確な引数シグネチャ**（REVOKE / DROP はシグネチャ指定が必須）。
3. `submit_email_verified_review` 未使用 2 overload の定義全文（M5 のロールバック用）。
4. `offers` の SELECT ポリシー範囲（P1-7 を P0 に繰り上げるかの判定）。
5. `anonymous_reviews.user_id` に NULL 行が存在するか（M4 の影響評価）。
6. Vercel Production に `SUPABASE_SERVICE_ROLE_KEY` が設定済みであること（M3 の前提）。

---

## 7. 適用フロー（推奨）

```
[事前] 上記6項目を SELECT のみで確認
       → 現行の権限・ポリシー・関数定義をすべてダンプ保存
  ↓
M1  DB REVOKE（＋デッドルート削除）        … 単独適用・影響ゼロ
  ↓
M2  DB のみ（RLS＋列権限）                 … 管理画面の承認/非承認のみ検証
  ↓
M3  ① フロント先行デプロイ（service client 化）→ 動作確認 → ② DB REVOKE
  ↓
M4  DB のみ（関数ガード＋REVOKE）          … /review/write 投稿のみ検証
  ↓
M6  UNIQUE INDEX（CONCURRENTLY・単独実行）
  ↓
[数日本番監視] → M5  未使用 overload DROP
```

各段階は独立にロールバック可能。**1 migration = 1 関心事**とし、まとめて適用しない。

# P1-10-3-3 STEP5-2-2 dev DB 確認結果の反映・最終設計

**作成日**: 2026-12-09
**更新日**: 2026-12-09（T-35 PASS・DB確認Q00〜Q22完了・設計修正3件反映）
**前提資料**: [step5-2-spec-decisions.md](./step5-2-spec-decisions.md)・[step5-2-2-db-check-and-approvals.md](./step5-2-2-db-check-and-approvals.md)
**性質**: 最終設計・読み取り専用調査・記録の更新のみ。アプリケーションコード・migration・DB は変更していない。T-35 は 2026-12-09 15:53 JST に PASS 完了。

本書は STEP5-2 の追加仕様の最終設計の正本とする。[step5-2-spec-decisions.md](./step5-2-spec-decisions.md) §4-3（`is_visible = false` を含む整合性制約案）・§8（クリーンアップ計画）と異なる部分は本書を正とする。

---

## 0. DB確認結果の照合について

**2026-12-09 更新**: Q00〜Q22 がユーザーにより実行完了。照合はユーザー側（ChatGPT）で実施済み。Claude Code 側では SQL 生データを直接確認できていないため、その旨を記録する。以下の表はユーザー報告値であり、設計上は確定値として扱う。

| 項目 | 確認値 | 対応する確認 |
|---|---|---|
| brands / companies / company_brands | 20 / 71 / 76 | Q00 |
| salesperson_profiles | 7件（active 5・pending 2） | Q00・Q05 |
| 法人情報の完全欠損 | 0件 | Q05 |
| ブランド情報の欠損 | 6件 | Q05 |
| active で法人ID・未登録法人名が併存 | 2件 | Q05 |
| `company_name` | NOT NULL | Q01・Q22 |
| `is_verified` | NULL 許容・DEFAULT false | Q22 |
| `is_visible` | NOT NULL・DEFAULT true。既存の全営業が true | Q01・Q06・Q22 |
| `status` | NOT NULL・DEFAULT pending | Q22 |
| 既存制約 | 6件（CHECK 2・外部キー 3・PRIMARY KEY 1）。2026-12-09 訂正: 旧記載「CHECK 制約 6件」は誤り | Q02・Q03 |
| 既存トリガー | 5件（すべて有効） | Q04 |
| 口コミのある営業 | 3名・7件。うち pending の営業の口コミ 1件 | Q09 |
| FC区分が1つに決まらない組み合わせ | B013×S015 | Q07b |
| `offers` anon・authenticated の直接 INSERT/UPDATE/DELETE | 不可 | Q15〜Q17 |
| `offers` 列単位の INSERT・UPDATE 権限 | なし | Q16 |
| offers 参照 RPC の書き込み処理 | 3件確認・いずれも書き込みなし | Q19 |
| `salesperson_profiles` authenticated UPDATE 権限 | あり | Q21 |
| テスト営業（sales02）の口コミ | 1件（詳細は §11） | Q11・Q20 |
| `anonymous_reviews` ON DELETE CASCADE | 確認 | Q13 |

---

## 1. R1〜R9 の最終整理

| # | 事項 | 決定 |
|---|---|---|
| R1 | 所属変更の記録 | **承認**。`salesperson_affiliation_log` を P1-10 で先行作成する（§3-5） |
| R2 | FC区分の判定 | **承認**。ブランド×法人の組み合わせで自動判定。入力順は 所属状況 → 住宅ブランド → 所属法人 → FC区分 → 会社メール（§5-2） |
| R3 | FC区分の値 | **承認**。`non_fc` / `fc`。無所属は NULL。既存・レガシー営業には根拠なく値を設定しない。変更検知・認証リセット・トークン失効・並行更新防止の対象に含める |
| R4 | 本人の公開意思 | **案(c)を採用**。`is_visible` は本人の公開意思として扱い、無所属でも再所属でも強制変更しない |
| R5 | QR口コミ画面 | 承認済みを維持（無所属は会社名の行を非表示） |
| R6 | dev の mock 送信案内 | 承認済みを維持（サーバー側で判定） |
| R7 | 後続タスク番号 | 承認済みを維持（P1-11〜P1-13・P3-1） |
| R8 | T-35 | **PASS（2026-12-09 15:53 JST）**。対象営業ID: `6beff707-9298-46bb-8021-5a0df52885bd`。認証後: `company_email_verified = true`・`status = pending`・`is_verified = false`・トークン `used = true`・`invalidated = false`（§10） |
| R9 | 所属状態の区分 | **`affiliated` / `unaffiliated` の2区分**。法人情報の完全欠損 0件のため未確定区分は追加しない。既存7名は登録情報上の `affiliated` として移行する（在籍確認済みを意味しない） |
| 追加 | 会社メール確認ページの案内文 | STEP5-2-5 の修正対象に追加（ドメイン不一致以外の管理者確認理由にも対応できる表現にする） |

---

## 2. 前回報告 §8 の最終判断12件との照合

| # | 判断 | 状態 | 決定内容・根拠 |
|---|---|---|---|
| 1 | R9：未確定区分 | **確定** | 追加しない（Q05 `no_company_at_all` = 0） |
| 2 | 無所属時の `company_name` | **確定** | NOT NULL 制約を外し、所属状態に応じた CHECK 制約で管理する。無所属は NULL、所属ありは NOT NULL（§3-2） |
| 3 | R4：`is_visible` | **確定** | 案(c)。強制しない |
| 4 | R2：組み合わせ単位の判定・法人一覧のグループ表示 | **確定** | 承認。グループは `relationship_type` の5種類をそのまま使う（§5-3） |
| 5 | R2：本人が選ぶ場合のラジオの説明文 | **文言案を提示（最終承認待ち）** | §5-4 |
| 6 | R3：値の対応 | **確定（本書で明示）** | `non_fc` = `operator`・`direct`・`group`、`fc` = `franchise`・`sales_company`。B013×S015 は必須選択（§5-1） |
| 7 | R1：保存期間（L-1） | **方針確定・最終承認待ち** | Q13 で口コミが営業プロフィールの削除時に連鎖削除されるため、記録も外部キー `ON DELETE CASCADE` とし、営業プロフィールと同じ期間保持する（§3-5-6） |
| 8 | R1：会社メールのドメイン（L-2） | **確定** | 保存する（ユーザー指示） |
| 9 | R1：記録開始時点（L-3） | **確定** | 既存営業は baseline を記録開始時点の状態として記録。所属開始日・過去の所属を推測で補完しない |
| 10 | CHECK 制約・列の名前 | **未照合** | 名前の案は §3 に示した。Q02・Q03 の結果で衝突がないことを確認する |
| 11 | 相談受付の DB 側の条件 | **調査済み・実効権限は未確認** | §6。migration で authenticated の INSERT・UPDATE は剥奪済み。dev の実効権限を Q15〜Q19 で確認する |
| 12 | `verified_pending` の案内文 | **確定** | STEP5-2-5 の修正対象に追加 |

---

## 3. migration の設計

### 3-0. ファイル構成（STEP5-2-3 で作成する）

| ファイル（案） | 内容 |
|---|---|
| `20261210000000_p1_10_3_3_affiliation_status_fc_type.sql`（2026-12-09 ドラフト作成済み） | 列の追加・`company_name` の NOT NULL 解除・CHECK 制約・既存トリガー関数2件と `confirm_company_email` の更新・公開ビューの WHERE |
| `20261210000100_p1_10_3_3_affiliation_log.sql`（2026-12-09 ドラフト作成済み） | 所属変更記録テーブル・記録トリガー・既存営業の baseline・権限 |

各ファイルの冒頭に設計コメント・適用前確認・ロールバック・適用後の検証 SQL を記載する（既存の migration と同じ形式）。dev への適用はユーザーが SQL Editor で行う。

### 3-1. 列の追加

```sql
ALTER TABLE public.salesperson_profiles
  ADD COLUMN affiliation_status text NOT NULL DEFAULT 'affiliated',
  ADD COLUMN application_fc_type text;
```

- 既存7名は DEFAULT により `affiliated` になる。個別の値の推定・書き換えはしない
- `application_fc_type` は既存行すべて NULL（申告なし）。`company_brands` から推定して補完しない
- `NOT NULL DEFAULT` の定数列の追加は、PostgreSQL 11 以降では既存行の書き換えを伴わない

### 3-2. `company_name` の NOT NULL 解除

```sql
ALTER TABLE public.salesperson_profiles
  ALTER COLUMN company_name DROP NOT NULL;
```

所属ありの行で NULL にならないことは §3-3 の CHECK 制約で保証する（現行の NOT NULL と同じ効果を所属ありに限定して維持する）。

### 3-3. CHECK 制約

CHECK 制約は式が NULL になると**成立とみなされる**（PostgreSQL の仕様）。そのため、すべての条件を NULL でも真偽が確定する形（`IS NULL`・`IS FALSE`・`IS DISTINCT FROM`）で書き、NULL による迂回を防ぐ。

```sql
-- (1) 所属状態の値
ALTER TABLE public.salesperson_profiles
  ADD CONSTRAINT salesperson_profiles_affiliation_status_check
  CHECK (affiliation_status IN ('affiliated', 'unaffiliated'));

-- (2) FC区分の値（NULL は「申告なし」として許容する）
ALTER TABLE public.salesperson_profiles
  ADD CONSTRAINT salesperson_profiles_application_fc_type_check
  CHECK (application_fc_type IS NULL OR application_fc_type IN ('non_fc', 'fc'));

-- (3) 会社名：所属ありは必須、無所属は NULL
ALTER TABLE public.salesperson_profiles
  ADD CONSTRAINT salesperson_profiles_company_name_by_affiliation_check
  CHECK (
       (affiliation_status = 'affiliated'   AND company_name IS NOT NULL)
    OR (affiliation_status = 'unaffiliated' AND company_name IS NULL)
  );

-- (4) 無所属の整合性
ALTER TABLE public.salesperson_profiles
  ADD CONSTRAINT salesperson_profiles_unaffiliated_consistency_check
  CHECK (
    affiliation_status = 'affiliated'
    OR (
          status IS DISTINCT FROM 'active'
      AND is_verified IS FALSE
      AND company_id IS NULL
      AND application_company_name IS NULL
      AND brand_id IS NULL
      AND application_brand_name IS NULL
      AND application_fc_type IS NULL
      AND application_email IS NULL
      AND company_email_verified_at IS NULL
    )
  );
```

| NULL による迂回の検討 | 結果 |
|---|---|
| `affiliation_status` が NULL | NOT NULL 制約で不可 |
| `is_verified` が NULL | `IS FALSE` は NULL を偽とするため、無所属では違反になる（`= false` と書くと NULL が通ってしまう） |
| `status` が NULL | `IS DISTINCT FROM 'active'` は真になる（NULL は active ではないため公開されない。`status` 自体の NULL 可否は既存の制約による。Q22 で確認） |
| 空文字 | 無所属の所属列・会社メールは `IS NULL` を要求するため、空文字は違反になる。API で空文字を NULL にそろえる |
| `company_name` | (3) は両方の分岐が NULL にならない式のため、NULL による成立はない |

- `is_visible` は制約に含めない（R4 案(c)）
- 所属あり（`affiliated`）の行には、(3) の会社名以外の新しい制約を課さない。ブランド欠損6件・法人ID と未登録法人名の併存2件（いずれも既存の active 営業）をレガシーとしてそのまま維持するため
- 既存7名はすべて `affiliated`・`company_name` あり（NOT NULL 制約があったため）なので、制約の追加時に違反は起きない

### 3-4. 既存の関数・トリガー・ビューの変更

| 対象 | 変更 |
|---|---|
| `prevent_salesperson_company_change`（トリガー `block_company_self_change`） | 保護する列に `affiliation_status`・`application_fc_type` を追加。営業本人・ブラウザから操作する管理者（authenticated）は所属状態・FC区分を直接変更できない |
| `invalidate_tokens_on_affiliation_change` | 判定する列に `affiliation_status`・`application_fc_type` を追加（7列）。無所属への変更・FC区分の変更で未使用トークンを同じトランザクションで失効させる |
| `confirm_company_email` | `affiliation_status` を取得し、自動判定 `v_can_auto_verify` に `affiliation_status = 'affiliated'` を追加（防御的。無所属は会社メールが NULL のため、現行でも `invalid` になる） |
| `issue_company_email_verification` | 変更しない（無所属は会社メールが NULL のため `no_email`） |
| `prevent_salesperson_status_change`（`block_status_self_approve`） | 変更しない。管理者の承認による無所属の active 化は CHECK (4) で拒否される |
| `safe_salesperson_profiles` | WHERE 句に `AND sp.affiliation_status = 'affiliated'` を追加。列・列順・型は変えない（`CREATE OR REPLACE VIEW`） |
| QR口コミ RPC（`get_salesperson_by_qr_token`・`submit_email_verified_review`） | 変更しない |

### 3-5. 所属変更記録 `salesperson_affiliation_log`

#### 3-5-1. テーブル

| 列 | 型 | 内容 |
|---|---|---|
| `id` | `bigint GENERATED ALWAYS AS IDENTITY` | 記録順 |
| `salesperson_id` | `uuid NOT NULL REFERENCES public.salesperson_profiles(id) ON DELETE CASCADE` | 営業ID |
| `event_type` | `text NOT NULL`（`baseline`・`insert`・`update`） | 記録の種類 |
| `recorded_at` | `timestamptz NOT NULL DEFAULT now()` | 記録日時（変更と同じトランザクションの時刻） |
| `affiliation_status` | `text NOT NULL` | 所属状態 |
| `brand_id`・`brand_name_snapshot` | `uuid`・`text` | ブランドID と、記録時点の `brands.name` |
| `application_brand_name` | `text` | 未登録ブランド名 |
| `company_id`・`company_name_snapshot` | `uuid`・`text` | 法人ID と、記録時点の `companies.name` |
| `application_company_name`・`company_name` | `text` | 未登録法人名・プロフィール上の会社名 |
| `application_fc_type` | `text` | FC区分 |
| `company_email_domain` | `text` | 会社メールの `@` 以降（小文字）。全文は保存しない |
| `company_email_verified_at`・`is_verified` | `timestamptz`・`boolean` | 企業認証状態 |
| `status` | `text` | 記録時点の運営管理状態（参考） |
| `changed_columns` | `text[]` | 変更された列（`update` のみ） |
| `previous_values` | `jsonb` | 変更された列の変更前の値（`update` のみ。会社メールはドメインのみ） |
| `actor_source` | `text NOT NULL` | 変更者の区分（§3-5-4） |
| `actor_user_id` | `uuid` | JWT で確認できた利用者ID（確認できない場合は NULL） |
| `db_role` | `text NOT NULL` | `current_user` |
| `request_path` | `text` | 参考情報。変更者の証明には使わない |

インデックス: `(salesperson_id, id)`。

#### 3-5-2. 記録の契機

| 契機 | `event_type` |
|---|---|
| migration 適用時の既存営業（dev 7名。本番は P1-10-5 の適用時点の全営業） | `baseline`（`actor_source = 'migration'`） |
| `salesperson_profiles` の INSERT | `insert` |
| UPDATE で次のいずれかが変わったとき: `affiliation_status`・`brand_id`・`application_brand_name`・`company_id`・`application_company_name`・`application_fc_type`・`application_email`・`company_name`・`company_email_verified_at`・`is_verified` | `update` |
| `status`・`is_visible` などそれ以外だけの変更 | 記録しない |

**認証状態だけが変わった場合も記録する**（`company_email_verified_at`・`is_verified`）。理由: P1-12 で「法人判定の根拠と確認状態」を扱うため、いつ所属が確認されたかが必要になる。会社メール確認（`confirm_company_email`）と、管理者による `is_verified` の変更がこれに当たる。件数は営業1名につき数件の見込みで、記録量は問題にならない。

baseline は「記録を開始した時点の状態」であり、所属開始日を意味しない。baseline より前の所属・入社日は記録しない。

#### 3-5-3. 原子性

- `salesperson_profiles` の AFTER INSERT・AFTER UPDATE の行トリガーで記録する。プロフィールの変更と同じトランザクションで実行され、記録に失敗した場合はプロフィールの変更もロールバックされる
- トリガー関数の中で例外を握りつぶさない
- `invalidate_tokens_on_affiliation_change` と同じ AFTER UPDATE で動くが、互いに依存しないため実行順序は問わない
- 記録されない操作は、テーブル所有者がトリガーを無効にした場合と `session_replication_role = replica` での操作に限られる。運営手順で禁止する

#### 3-5-4. 変更者・変更経路

> **2026-12-09 再訂正（本節は無効）**: 下記の「`session_user` に置き換える」設計は誤り。PostgREST は `authenticator` で接続して `SET LOCAL ROLE` でロールを切り替えるため、PostgREST 経由では `session_user` が `authenticator` になる。変更者判定の正本は [step5-2-3-migration-review.md](./step5-2-3-migration-review.md) §2（接続ロール・リクエストロール・JWT クレーム・利用者IDを区別し、PostgREST 経由の場合だけ信頼する）。列も `db_role` から `db_session_user`・`db_request_role` に変更した。以下は経緯として残す。

**2026-12-09 修正（無効）**: `SECURITY DEFINER` 関数内では `current_user` が関数所有者（postgres）に切り替わるため、呼び出し元ロールの識別に `current_user` は使えない。`session_user` を使う。

| PostgreSQL 関数 | SECURITY DEFINER での値 | SECURITY INVOKER での値 |
|---|---|---|
| `current_user` | 関数所有者（postgres）← **使用不可** | 呼び出し元ロール |
| `session_user` | 呼び出し元ロール ← **使用する** | 呼び出し元ロール |
| `auth.uid()` | PostgREST が設定した JWT の `sub`（トランザクション開始時に `request.jwt.claims` に書き込まれ、SECURITY DEFINER 内でも有効）← **使用可** | 同左 |

テーブル列 `db_role` には `session_user` を記録する（`current_user` は格納しない）。

| `actor_source` | 条件 | `actor_user_id` |
|---|---|---|
| `jwt_user` | `session_user = 'authenticated'` かつ `auth.uid() IS NOT NULL` | `auth.uid()` |
| `service_role` | `session_user = 'service_role'`（登録API・会社メール確認 RPC。DB 上では操作した利用者を特定できない） | NULL |
| `db_operator` | `session_user = 'postgres'` または上記以外の DB ロール（SQL Editor による運営の手作業） | NULL |
| `migration` | baseline 記録時（INSERT 文で `actor_source` を明示的に `'migration'` に設定） | NULL |
| `unknown` | 上記のいずれにも当てはまらない（将来の予期しないロール） | NULL |

- `session_user` はセッション接続時に決まり、クライアントが任意に変えられない（`SET SESSION AUTHORIZATION` は superuser 専用）
- `auth.uid()` は PostgREST がトランザクション開始時に `current_setting('request.jwt.claims', true)` に書き込む値。Supabase が署名を検証した JWT の `sub` であり、クライアントが改ざんできない。`auth.uid()` 自体は `SELECT current_setting('request.jwt.claims', true)::json->>'sub'` に相当するため、SECURITY DEFINER 内でも正しく動作する
- `request_path` は PostgREST の `request.path` の参考値として保存するだけで、変更者の証明として扱わない
- service_role 経由の変更（登録API）は、DB 上では操作者を確認できないため `actor_user_id = NULL` とし、推測で営業本人を設定しない

**STEP5-2-3 の検証追加**: 以下のケースで記録内容を確認するテストケースを追加する。

| テストケース | 操作方法 | 期待する `db_role` | 期待する `actor_source` |
|---|---|---|---|
| TC-Log-1 | 登録 API（service_role）経由で UPDATE | `service_role` | `service_role` |
| TC-Log-2 | dev SQL Editor（postgres）で UPDATE | `postgres` | `db_operator` |
| TC-Log-3 | ブラウザから authenticated で UPDATE（将来の authenticated UPDATE 経路がある場合） | `authenticated` | `jwt_user` |
| TC-Log-4 | migration の baseline INSERT | `postgres` | `migration` |

TC-Log-3 は現行の API が service_role のため再現しにくい場合は、`BEGIN; SET LOCAL role = authenticated; ... ROLLBACK;` による模擬で確認する。

#### 3-5-5. 権限・改ざんの防止

| 対象 | 設定 |
|---|---|
| テーブルの所有者 | postgres |
| テーブルの権限 | 作成直後に `REVOKE ALL ON TABLE public.salesperson_affiliation_log FROM PUBLIC, anon, authenticated, service_role`。Supabase は public の新規テーブルに既定で権限を付与するため（Q14）、明示的に剥奪する |
| ID のシーケンス | 同様に `REVOKE ALL ... FROM PUBLIC, anon, authenticated, service_role` |
| RLS | `ENABLE ROW LEVEL SECURITY`。ポリシーは作らない |
| 記録用トリガー関数 | `SECURITY DEFINER`・所有者 postgres・`SET search_path = ''`・すべてのオブジェクトをスキーマ付きで参照（`public.brands`・`public.companies`・`auth.uid()`）・動的 SQL なし・入力は `NEW`／`OLD` の値だけ。`REVOKE EXECUTE ... FROM PUBLIC, anon, authenticated, service_role` |
| 更新の禁止 | 記録テーブルに BEFORE UPDATE トリガーを置き、すべてのロールの UPDATE を拒否する（追記専用） |
| 削除 | 営業プロフィールの削除による連鎖削除のみ。直接の DELETE は権限がない（postgres を除く） |
| 参照 | postgres（SQL Editor）のみ。API・画面・RPC は作らない |

- トリガー関数は `RETURNS trigger` のため、RPC として直接呼び出すことはできない（PostgreSQL はトリガー関数の直接呼び出しを拒否する）。`EXECUTE` の剥奪は念のための措置
- **要検証（STEP5-2-3）**: `EXECUTE` を剥奪した状態で、service_role・authenticated による UPDATE のときに記録トリガーが正常に動くこと。トリガーの起動時には実行ロールの `EXECUTE` 権限は確認されない想定だが、dev の検証で確かめる
- postgres はテーブル所有者として記録を変更できる。運営の作業として扱い、手順外の変更をしない

#### 3-5-6. 削除時の扱い・保存期間

| 事象 | 扱い |
|---|---|
| アカウント削除（営業プロフィールの削除） | 記録も連鎖削除する。口コミ（`anonymous_reviews`）も Q13 で `ON DELETE CASCADE` のため、記録だけが残ることはない |
| 保存期間 | 営業プロフィールが存在する間は保持する。個別の期限は設けない |
| 将来の見直し | P1-11・P1-12 で「営業の削除後も口コミを残す」仕様にする場合は、口コミと記録の外部キーを合わせて見直す |
| プライバシーポリシー | 所属の記録（会社名・ドメイン）を保持することを記載する（TODO の法務タスク） |

---

## 4. 既存7名の移行方法

| 項目 | 方法 |
|---|---|
| `affiliation_status` | DEFAULT により `affiliated`。在籍確認済みの意味ではなく「登録情報上、所属ありとして登録されている」 |
| `application_fc_type` | NULL のまま |
| `is_visible` | 変更しない（全員 true のまま） |
| ブランド欠損6件 | そのまま（レガシー営業。登録再開時はブランド任意の既存の互換性を維持） |
| 法人ID・未登録法人名の併存2件（active） | そのまま（§4-1） |
| 所属変更記録 | migration の適用時に7件の baseline を記録（その時点の値をそのまま記録。補完しない） |
| 公開状態 | 変わらない。公開ビューの WHERE に `affiliation_status = 'affiliated'` を追加しても、全員 `affiliated` のため対象は変わらない |

### 4-1. 法人ID・未登録法人名の併存（active 2件）への対応

- 値を削除・補完しない。CHECK 制約の対象にもしない
- 公開ビューは `COALESCE(c.name, sp.company_name)` のため、表示は登録済み法人の名称になる（現行どおり）
- active の営業は登録画面から更新できない（ダッシュボードへ転送）ため、P1-10 の変更でこの2件の値が変わることはない
- 将来 pending に戻って登録画面から保存した場合は、現行 API の排他ルールにより未登録法人名が NULL になる。その変更は所属変更記録の `previous_values` に残る
- 併存の解消（どちらを正とするか）は P1-11 の所属情報の整理で扱う

---

## 5. FC区分の最終設計

### 5-1. 入力分岐の2区分と法人関係種別

`application_fc_type` は**入力分岐上の2区分**（本人の申告値、または組み合わせからの判定値）であり、法人とブランドの関係そのものではない。関係の詳細は `company_brands.relationship_type` の5種類で管理し、5種類は維持する。

| `relationship_type`（マスタ・5種類） | 意味 | `application_fc_type`（入力分岐・2区分） |
|---|---|---|
| `operator` | ブランド運営会社（本部） | `non_fc` |
| `direct` | 直営 | `non_fc` |
| `group` | グループ会社 | `non_fc` |
| `franchise` | FC加盟店 | `fc` |
| `sales_company` | 地域販売会社 | `fc` |

- 地域販売会社（`sales_company`）と FC加盟店（`franchise`）は異なる関係種別のまま管理する。入力分岐上は、どちらも「ブランド運営会社とは別に、そのブランドの住宅を販売する会社」として同じ `fc` に分類する（現行の登録画面の `FC_RELATIONSHIP_TYPES` と同じ対応）
- 法人別・関係種別別の分析（P3-1 など）には `relationship_type` を使い、`application_fc_type` を使わない
- `sales_company` の法人の中には資本上はグループ会社の法人もある（例: B007 の地域子会社）。入力分岐上の `fc` は資本関係を意味しない

### 5-2. 判定表

| 条件 | `application_fc_type` | 入力 |
|---|---|---|
| 無所属 | NULL | なし |
| 登録済みブランド＋登録済み法人で、関係種別がすべて `non_fc` 側 | `non_fc`（サーバーが判定） | なし（判定結果を表示） |
| 登録済みブランド＋登録済み法人で、関係種別がすべて `fc` 側 | `fc`（サーバーが判定） | なし（判定結果を表示） |
| 登録済みブランド＋登録済み法人で、両方の側の関係がある（**B013×S015**：`sales_company` と `group`） | 本人が選択（`non_fc`・`fc` のどちらも組み合わせと整合する） | 必須ラジオ |
| 登録済みブランド＋未登録法人（直接入力） | 本人が選択 | 必須ラジオ |
| 未登録ブランド（法人は登録済み・未登録を問わない） | 本人が選択 | 必須ラジオ |
| レガシー営業でブランドを選ばない場合 | 既存値（NULL）を維持 | なし |

サーバー側（register-profile API）も同じ判定を行い、自動判定の条件では関係種別から値を決める。クライアントから異なる値が送られた場合は 400 とする。B013×S015 のように両側の関係がある組み合わせでは、本人の選択値をそのまま保存する。

### 5-3. 法人一覧のグループ表示

| ブランドの種類 | 法人一覧 |
|---|---|
| 登録済みブランド | そのブランドと `company_brands` の関係がある法人を、関係種別のグループで表示する。グループ名は関係種別の名称（「ブランド運営会社（本部）」「直営」「グループ会社」「FC加盟店」「地域販売会社」）。1つの法人が複数の関係を持つ場合（例: B006×R006 の `operator`・`direct`、B013×S015 の `sales_company`・`group`）は、法人を1回だけ表示し、グループ名を関係種別の組み合わせにする（例: 「地域販売会社・グループ会社」）。末尾に「その他・未登録法人」 |
| 未登録ブランド | 全法人を名称順で表示（関係がないためグループ化しない）。末尾に「その他・未登録法人」 |
| 共通 | 判断1で承認した絞り込み入力を一覧の上に置く |

FC区分は法人の選択後に判定・入力するため、FC区分による一覧の切り替え（STEP4 の FC チェック方式）は廃止する。

### 5-4. 本人が選ぶ場合のラジオの文言（2026-12-09 承認）

> **修正理由**: 旧補足文「雇用契約書の会社名がブランドの運営会社と同じかどうかで選ぶ」はグループ会社の分類と矛盾するため削除。

| 項目 | 確定値 |
|---|---|
| 項目名 | 勤務先の運営形態（必須） |
| `non_fc` ラジオ | 本部・直営・グループ会社 |
| `fc` ラジオ | FC加盟店・地域販売会社 |
| 補足文 | 「ご自身の勤務先の運営形態に該当するものを選択してください。登録後、運営が確認します。」 |

---

## 6. 相談受付（offers）の迂回の調査

### 6-1. 確認した事実（リポジトリ）

| 項目 | 内容 |
|---|---|
| INSERT ポリシー | `buyers can create offers`（`buyer_id = auth.uid()`）のみ（Q08 で確認。ユーザー報告） |
| テーブル権限 | migration [20261015073913](../../supabase/migrations/20261015073913_revoke_offers_authenticated_insert_update.sql) で `REVOKE INSERT, UPDATE ON TABLE public.offers FROM authenticated` を実行。ポリシーだけでは API の「有料開示済み確認」「公開状態の確認」を直接 INSERT で迂回できるため、権限側で封鎖した |
| 相談受付 API | [offers/create/route.ts](../../src/app/api/offers/create/route.ts) は `OFFERS_PAUSED = true` で 503 を返す。再開時は authenticated の直接 INSERT のため権限エラーになる（migration の注記どおり。再開前に service_role か SECURITY DEFINER RPC への移行が必要） |
| 公開状態の確認 | API は `safe_salesperson_profiles` で営業の存在を確認している。§3-4 の WHERE の追加で、無所属は対象外になる |
| 制約 | `offers_buyer_salesperson_unique`（`buyer_id`・`salesperson_id` の一意制約） |
| 関連 | M4 の口コミ投稿 RPC は「`offers` に本人の行がある」ことを投稿資格に使う。`offers` の直接 INSERT ができると、口コミの投稿資格も偽造できる |

### 6-2. 判断

- **設計上、authenticated・anon から `offers` への直接 INSERT はできない**（権限の剥奪済み）。したがって、無所属・非公開・未承認の営業への相談の直接作成による迂回は、権限が migration どおりであれば成立しない
- **ただし dev・本番での実効権限は未確認**。migration ファイルの存在だけでは適用済みと確定できない（M4 の migration にも同じ注記がある）。Q15〜Q19 で確認する
  - テーブル単位の REVOKE では列単位の GRANT が残るため、Q16 で列単位の INSERT・UPDATE 権限も確認する
  - `offers` に書き込む SECURITY DEFINER 関数が anon・authenticated から実行できないかを Q19 で確認する

### 6-3. 対策案（Q15〜Q19 の結果による）

| 結果 | 対策 |
|---|---|
| authenticated・anon の INSERT・UPDATE が不可で、書き込み可能な関数もない | P1-10 での追加対策は不要。無所属は公開ビューの WHERE と CHECK (4) により、再開後の API でも相談の対象にならない |
| authenticated の INSERT が可能（テーブル単位・列単位のどちらか） | 最小限の対策として、P1-10 の migration に `REVOKE INSERT, UPDATE ON TABLE public.offers FROM authenticated`（＋列単位の剥奪）を含める。既存の migration と同じ内容の再適用で、相談機能の改修はしない。本番でも同じ確認を P1-10-5 で行う |
| 書き込み可能な SECURITY DEFINER 関数がある | 内容を報告し、対策を別途承認いただく（相談機能の改修に当たる可能性があるため） |

相談機能の再開時の課題（API の service_role／RPC への移行）は P1-10 の範囲外で、既存の注記どおり。

---

## 7. API の変更範囲

### 7-1. register-profile（[route.ts](../../src/app/api/salesperson/register-profile/route.ts)）

| 項目 | 変更 |
|---|---|
| 受け取る項目 | `affiliation_status`（`affiliated`／`unaffiliated`）・`application_fc_type`（`non_fc`／`fc`）を追加 |
| 省略時の扱い | `affiliation_status` 省略: 既存行は既存値を維持、新規登録は `affiliated`。`application_fc_type` 省略: 既存値を維持（ブランドの省略と同じ方式） |
| 無所属 | ブランド・法人・未登録名・会社メール・FC区分のいずれかが空でない値で含まれていれば 400。保存時は所属列・`company_name`・`application_email`・`company_email_verified_at` を NULL、`is_verified = false`。`is_visible` は変更しない |
| 所属あり | 現行の検証（ブランド・法人の存在、組み合わせ、排他、会社メール必須）を維持。FC区分は §5-2 の判定（自動判定の条件ではサーバーが決め、不一致の値は 400。それ以外は必須） |
| レガシー営業 | ブランドを選ばない場合はブランド・FC区分のキーを省略し、既存値を維持（現行どおり） |
| 変更検知 | 5項目から7項目（＋`affiliation_status`・`application_fc_type`）。変更時は `company_email_verified_at = NULL`・`is_verified = false` を同じ UPDATE で設定 |
| 並行更新の防止 | 条件付き UPDATE の WHERE に取得時の7項目（NULL は `.is()`、値は `.eq()`） |
| 更新の対象 | 従来どおり `status = 'pending'` の行のみ |
| エラーの対応付け | 現行は CHECK 違反（23514）をすべて「氏名・フリガナの入力内容を確認してください」として返す。新しい CHECK 制約の違反も 23514 になるため、制約名で区別し、所属の制約違反は所属の入力エラーとして返す |

### 7-2. 確認メールの送信

| 対象 | 変更 |
|---|---|
| [companyEmailVerification.ts](../../src/lib/companyEmailVerification.ts) | `sendCompanyEmailVerification` が送信方法（mock outbox／Resend）を返す |
| [company-email/send/route.ts](../../src/app/api/salesperson/company-email/send/route.ts) | mock outbox を使った場合だけ応答に `delivery: 'mock'` を含める。リクエスト本文は受け取らない（現行どおり） |

### 7-3. 変更しない API

`company-email/verify`・`signup`・`offers/create`・QR口コミ関連。

---

## 8. 画面の変更範囲

### 8-1. 営業登録画面（[register/page.tsx](../../src/app/salesperson/register/page.tsx)）

| 項目 | 変更 |
|---|---|
| 入力順 | 所属状況 → 勤務先の住宅ブランド → 勤務先の正式な会社名（法人名） → FC区分 → 会社メールアドレス |
| 所属状況 | 2択（「現在、住宅会社に所属している」「現在は無所属（退職・転職活動中など）」）。無所属ではブランド以下を非表示 |
| ブランド・法人 | 項目名・補足説明（指摘B） |
| 法人一覧 | 関係種別のグループ表示・絞り込み入力（§5-3） |
| FC区分 | 自動判定なら判定結果を表示、それ以外は必須ラジオ（§5-2・§5-4）。FC チェックによる法人一覧の切り替えは廃止 |
| 会社メール | アカウント名の入力幅の拡大・スマホでの縦並び（指摘C）。ドメイン入力の4パターンすべて |
| リセット | 所属状況の変更 → ブランド・法人・FC区分・会社メールをリセット。ブランドの変更 → 法人・FC区分・会社メールのドメイン。法人の変更 → FC区分・会社メールのドメイン |
| 復元（pending） | `affiliation_status`・`application_fc_type` を復元 |
| 送信 | 無所属では確認メールの送信 API を呼ばない。完了画面に無所属用の案内 |
| dev 案内 | 確認メール送信 API の応答が `delivery: 'mock'` のときだけ「開発環境のため、実際のメールは送信されていません」と表示 |

### 8-2. そのほかの画面

| 画面 | 変更 |
|---|---|
| 管理画面（[admin/page.tsx](../../src/app/admin/page.tsx)） | 取得列に `affiliation_status` を追加。無所属を別の分類で表示し、承認・再公開ボタンを表示しない。CHECK 違反で拒否された場合のエラー表示 |
| ダッシュボード（[dashboard/page.tsx](../../src/app/salesperson/dashboard/page.tsx)） | 無所属の案内（公開されないこと・QR口コミは受け付けること）。会社名が NULL の場合の表示 |
| QR口コミ画面（[review/[token]/page.tsx](../../src/app/review/[token]/page.tsx)） | 会社名が空の場合は会社名の行を表示しない（R5） |
| 会社メール確認ページ（[company-email/verify/page.tsx](../../src/app/salesperson/company-email/verify/page.tsx)） | `verified_pending` の案内文を「会社メールアドレスの確認が完了しました。登録内容を運営が確認します。確認が完了するまで、プロフィールは一般公開されません。」に変更（2026-12-09 承認。ドメイン不一致・未登録ブランド・未登録法人のいずれの理由にも対応できる表現） |

`company_name` が NULL になる影響: アプリ側に会社名を必ず文字列として扱う処理（文字列メソッドの呼び出し）はないことを確認した。公開画面（検索・地図・詳細）は公開ビュー経由のため無所属は表示されない。AI 紹介文の各ルートは会社名の NULL を考慮済み（`AI_INTRO_PAUSED` で停止中）。

---

## 9. 追加の読み取り専用確認 SQL（Q15〜Q22）

一括実行版: [step5-2-2-dev-check-2.sql](./step5-2-2-dev-check-2.sql)（1行1項目。氏名・メールアドレス・口コミ本文・ハッシュは出力しない）

| ID | 目的 | 確認する点 |
|---|---|---|
| Q15 | offers のテーブル権限 | authenticated に INSERT・UPDATE がないこと |
| Q16 | offers の列単位の権限 | authenticated・anon の INSERT・UPDATE が 0 行であること |
| Q17 | offers への実効権限 | `authenticated_insert`・`anon_insert` などがすべて false、RLS 有効 |
| Q18 | offers のトリガー・制約 | 公開状態を確認するトリガーの有無、一意制約 |
| Q19 | offers を参照する public 関数 | `inserts_offers` または `updates_offers` が true で、anon・authenticated が実行できる関数がないこと |
| Q20 | テスト営業の口コミの作成経緯 | プロフィールの作成日時、口コミの作成日時・フェーズ・投稿経路・投稿者の区分（§11） |
| Q21 | salesperson_profiles の権限 | テーブル単位・列単位の権限（新しい列を管理画面から参照できるか、anon に付与されないか） |
| Q22 | status・is_verified・company_name の NULL 可否 | CHECK 制約の NULL 迂回の検討の前提（§3-3） |

---

## 10. T-35 の事前確認 SQL

手順・実施条件・期待結果は [step5-2-2-db-check-and-approvals.md](./step5-2-2-db-check-and-approvals.md) §6 のとおり（変更なし）。Q10 の有効トークン1件は、対象営業のものかどうかが確定していないため、下の T35-B で確認するまで確認リンクを使わない。

```sql
-- T35-A 対象営業の状態（実行前・実行後の両方で使う）
SELECT sp.id,
       sp.status,
       sp.is_visible,
       sp.is_verified,
       (sp.company_email_verified_at IS NOT NULL) AS company_email_verified,
       sp.company_email_verified_at,
       (sp.brand_id IS NOT NULL)                  AS has_brand_id,
       (sp.application_brand_name IS NOT NULL)    AS has_app_brand_name,
       (sp.company_id IS NOT NULL)                AS has_company_id,
       (sp.application_company_name IS NOT NULL)  AS has_app_company_name,
       split_part(lower(trim(sp.application_email)), '@', 2) AS email_domain,
       EXISTS (
         SELECT 1 FROM public.companies c
          WHERE c.id = sp.company_id
            AND to_jsonb(c.domains) ? split_part(lower(trim(sp.application_email)), '@', 2)
       ) AS domain_matches_company
FROM public.salesperson_profiles sp
WHERE lower(trim(sp.application_email)) = 'ie.hitooshi+sales02@gmail.com';

-- T35-B 対象営業の確認トークンの状態（ハッシュ・メールアドレスは出力しない）
SELECT v.created_at,
       v.expires_at,
       (v.expires_at > now())          AS not_expired,
       (v.used_at IS NOT NULL)         AS used,
       v.used_at,
       (v.invalidated_at IS NOT NULL)  AS invalidated,
       (v.email = lower(trim(sp.application_email))) AS token_email_matches_profile
FROM public.company_email_verifications v
JOIN public.salesperson_profiles sp ON sp.id = v.salesperson_id
WHERE lower(trim(sp.application_email)) = 'ie.hitooshi+sales02@gmail.com'
ORDER BY v.created_at;
```

実施条件（再掲）: T35-A が1行・`status = 'pending'`・`company_email_verified = false`・`is_verified = false`・`domain_matches_company = false`。T35-B に 2026-12-09 13:48 JST 頃作成の未使用・未失効・期限内・メール一致の行が1行あり、ほかに未使用・未失効の行がない。1つでも違えば中止する。確認リンクの有効期限は 2026-12-10 13:48 JST。

**2026-12-09 PASS**: 事前条件をすべて満たし、T-35 を実施。認証前後の状態が期待結果と一致した。

| 状態 | 認証前 | 認証後（期待） | 認証後（実績） |
|---|---|---|---|
| `status` | pending | pending | pending ✓ |
| `is_visible` | true | true（変更なし） | true ✓ |
| `is_verified` | false | false | false ✓ |
| `company_email_verified` | false | true | true ✓ |
| `company_email_verified_at` | NULL | 設定される | 2026-12-09 06:53:55.74619 UTC ✓ |
| トークン `used` | false | true | true ✓ |
| トークン `invalidated` | false | false | false ✓ |
| ブラウザ表示 | — | `verified_pending` の案内 | 「会社メールアドレスの確認完了・運営確認待ち」表示 ✓ |

残: 使用済みトークンの再利用拒否の確認（後続検証へ）。

---

## 11. テストデータのクリーンアップ計画

### 11-1. Q20 確認結果（2026-12-09 ユーザー実行済み）

| 項目 | 値 |
|---|---|
| 対象営業ID | `6beff707-9298-46bb-8021-5a0df52885bd`（T-35 の対象と一致） |
| プロフィール作成日時 | 2026-12-07 13:16:41 JST |
| 口コミ作成日時 | 2026-12-07 13:23:10 JST（プロフィール作成の7分後） |
| `phase` | pre_contract |
| `rating` | 3 |
| `source` | qr_email_verified |
| 営業本人の投稿 | いいえ（`reviewer_is_salesperson_self = false`） |
| 同一投稿者による他営業への口コミ | 0件 |
| `offers` | 0件 |
| `unlocks` | 0件 |

### 11-2. 判断

テスト投稿の可能性は高い。ただし、**作成経緯（誰が・何の検証のために投稿したか）が確定するまでは削除対象としない**。QR口コミ（`qr_email_verified`）はログインなしで投稿できるため、reviewer の特定に制限がある。

削除判断は STEP5-4 まで保留とし、migration 工程の開始条件からは切り離す。

### 11-3. STEP5-4 での削除条件（変更なし）

次をすべて満たす場合だけ、STEP5-4 でこの営業（と、連鎖削除される口コミ・確認トークン・所属変更記録）を削除対象とする。

1. ユーザーが、この口コミを検証のために自分で投稿したことを確認できる
2. 開示（`unlocks`）・相談（`offers`）が 0件であること（Q20 で確認済み）
3. 追加の口コミが発生していないこと（STEP5-4 の時点で再確認）

**条件を確認できない場合は削除対象から除外する。** 今回は削除しない。

---

## 12. 未解決事項

**2026-12-09 更新**: Q00〜Q22 完了・T-35 PASS・FC文言承認・保存期間承認により、以下が解決した。

| # | 事項 | 状態 |
|---|---|---|
| 1 | DB確認結果との照合 | ✅ ユーザー側（ChatGPT）で照合完了。Claude Code 側では SQL 生データを直接確認できていない（§0 に記録済み） |
| 2 | 既存制約・制約名の衝突 | ✅ Q02・Q03 で既存6件（CHECK 2・外部キー 3・PRIMARY KEY 1）を確認済み。新しい制約名の重複は適用前確認 P-01 で確認する |
| 3 | 既存トリガー関数名 | ✅ Q04 で5件確認。対象関数（`prevent_salesperson_company_change`・`invalidate_tokens_on_affiliation_change`・`confirm_company_email`）は実在を確認 |
| 4 | 既定権限の範囲 | ✅ Q14・Q21 で確認。REVOKE は `PUBLIC, anon, authenticated, service_role` を対象とする方針を維持 |
| 5 | offers の実効権限 | ✅ Q15〜Q19 で確認。anon・authenticated の直接 INSERT/UPDATE 不可。追加 REVOKE 不要 |
| 6 | テスト口コミの作成経緯 | ⏸ STEP5-4 まで保留（§11） |
| 7 | 新しい列の権限 | ✅ Q21 で確認。authenticated に UPDATE 権限あり。管理画面からの参照は可。新列追加後の anon への非付与は migration の REVOKE で対応 |
| 8 | `status`・`is_verified` の NULL 可否 | ✅ Q22 で確認。`status` NOT NULL、`is_verified` NULL 許容・DEFAULT false。§3-3 の CHECK 設計に反映済み |
| 9 | FC区分ラジオの文言 | ✅ 2026-12-09 承認（§5-4） |
| 10 | 所属変更記録の保存期間 | ✅ 2026-12-09 承認（§3-5-6：営業プロフィールと同じ期間・ON DELETE CASCADE） |
| 11 | T-35 の実施 | ✅ 2026-12-09 15:53 JST PASS（§10） |
| 12 | SECURITY DEFINER 内の変更者判定 | ✅ 2026-12-09 再設計（[step5-2-3-migration-review.md](./step5-2-3-migration-review.md) §2）。`session_user` だけでは PostgREST 経由を識別できないため、接続ロール・リクエストロール・JWT クレームを区別する。SECURITY DEFINER 内の `current_setting('role')` の値は TC-Log-1 で要検証 |
| 13 | トリガー関数の `EXECUTE` 剥奪時の動作 | ⏸ STEP5-2-3 の dev 検証で確認 |
| 14 | TC-Log-1〜4 の記録内容の検証 | ⏸ STEP5-2-3 の dev 検証で確認（§3-5-4） |

---

## 13. STEP5-2-3 の実施計画

**2026-12-09 更新**: §12 の未解決事項はほぼ解消した。残る開始条件: ユーザーの最終承認。

| 順 | 作業 | 実施者 | 状態 |
|---|---|---|---|
| 0 | 前提確認の完了（§12 の全事項） | ユーザー | ✅ 完了（T-35 PASS・DB確認Q00〜Q22・承認済み） |
| 1 | migration 2ファイルのドラフト作成（§3）。各ファイルに設計コメント・適用前確認・ロールバック・適用後の検証 SQL（`BEGIN; ... ROLLBACK;` による NULL 迂回テストを含む）・TC-Log テストケース | Claude | ユーザーの最終承認後に開始 |
| 2 | ドラフトのレビュー（NULL による CHECK の迂回、`session_user` の動作、SECURITY DEFINER の安全性、ロック順序、既存7名への影響） | Claude → ユーザー | — |
| 3 | dev への適用（SQL Editor） | ユーザー | — |
| 4 | 適用後の検証 SQL（構造・制約・トリガー・ビュー・権限・baseline 7件・TC-Log-1〜4） | ユーザーが実行・Claude が判定 | — |
| 5 | 検証報告書の作成・TODO の更新 | Claude | — |

STEP5-2-3 では API・画面のコードは変更しない（STEP5-2-4・5-2-5）。

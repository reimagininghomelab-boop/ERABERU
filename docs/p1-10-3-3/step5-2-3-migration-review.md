# P1-10-3-3 STEP5-2-3 migration ドラフト・実装前レビュー

**作成日**: 2026-12-09
**状態**: DB 基盤実装・SQL 検証完了（2026-12-10）。dev migration ①② 適用済み・67/67 PASS。TC-Log-1/3/3b は STEP5-2-6 へ移管（実 API 経由の変更者判定は未検証）。アプリケーションコード・本番 DB は変更していない。commit していない。
**設計の正本**: [step5-2-2-final-design.md](./step5-2-2-final-design.md)（変更者判定 §3-5-4 は本書 §2 で置き換える）

| ファイル | 内容 |
|---|---|
| [20261210000000_p1_10_3_3_affiliation_status_fc_type.sql](../../supabase/migrations/20261210000000_p1_10_3_3_affiliation_status_fc_type.sql) | ① 所属状態・FC区分・`company_name` の NOT NULL 解除・CHECK 4本・既存関数3件・公開ビュー |
| [20261210000100_p1_10_3_3_affiliation_log.sql](../../supabase/migrations/20261210000100_p1_10_3_3_affiliation_log.sql) | ② 所属変更記録・記録トリガー・baseline・権限・追記専用の保護 |
| [step5-2-3-precheck.sql](./step5-2-3-precheck.sql) | 適用前確認（読み取り専用。P-01〜P-11） |
| [step5-2-3-postcheck.sql](./step5-2-3-postcheck.sql) | 適用後確認。Part A（読み取り専用。A-01〜A-10）・Part B（制約・トリガーのテスト T01〜T33。行の変更は必ず取り消される） |
| [step5-2-3-rollback.sql](./step5-2-3-rollback.sql) | ロールバック（実行禁止・必要時のみ。ロック・安全チェック・復元後の自己検証を1トランザクションで行う） |

migration 番号: 既存の最新は `20261209000000`。`20261210000000`・`20261210000100` は既存ファイルと重複せず、既存のすべての migration の後に並ぶ。

---

## 1. DB確認結果の訂正

前回の記録「既存制約6件（CHECK 制約）」は誤り。正しくは次のとおり（ユーザー確認値）。

| 種類 | 件数 |
|---|---|
| CHECK 制約 | 2 |
| 外部キー制約 | 3 |
| PRIMARY KEY | 1 |
| 合計 | 6 |

既存トリガー5件（すべて有効）・Q00〜Q22 の結果・T-35 の PASS は維持する。今回追加する CHECK 制約の名前（`salesperson_profiles_*_check` の4件）は、適用前確認 P-01 で既存の名前と重複しないことを確認する。

---

## 2. 変更者判定の再設計

### 2-1. 前回設計の誤り

前回の修正（「`current_user` を `session_user` に置き換える」）は誤りだった。PostgREST は DB に `authenticator` で接続し、JWT の role に `SET LOCAL ROLE` で切り替える。そのため PostgREST 経由の操作では、`session_user` は `authenticated` や `service_role` ではなく `authenticator` になる。

### 2-2. 公式ドキュメントで確認した事実（Context7）

| 事実 | 出典 |
|---|---|
| PostgREST は JWT の role claim のロールに `SET LOCAL ROLE` で切り替える（user impersonation） | PostgREST v14 docs「Authentication」 |
| PostgREST の接続ロールは `authenticator` | PostgREST docs「Impersonated Role Settings」・Supabase docs「Postgres roles」 |
| JWT クレームは `current_setting('request.jwt.claims', true)` で参照できる | PostgREST docs「Transactions」・Supabase docs |
| `session_user` は接続を開始したユーザー。superuser の `SET SESSION AUTHORIZATION` でのみ変わる | PostgreSQL docs「System Information Functions」 |
| `current_user` は権限判定に使うユーザー。`SET ROLE` で変わり、SECURITY DEFINER 関数の実行中も変わる | 同上 |
| `SET ROLE` 後は `session_user` が変わらず `current_user` だけが変わる | PostgreSQL docs「SET ROLE」 |
| SECURITY DEFINER 関数の中では `SET ROLE` を使えない | 同上 |
| SECURITY DEFINER 関数は search_path を固定し、`pg_temp` を最後に置く | PostgreSQL docs「Writing SECURITY DEFINER Functions Safely」 |
| Supabase の Data API（PostgREST）経由の操作でも、ログには `authenticator` が表示される | Supabase docs「View security」 |

**ドキュメントでは確認できなかったこと**: SECURITY DEFINER 関数の中で `current_setting('role', true)` が `SET LOCAL ROLE` の値（リクエストロール）を保つかどうか。PostgreSQL の実装では SECURITY DEFINER は `role` 設定を変更しない想定だが、公式ドキュメントに明記がないため **dev 検証で確認する**（§6 の TC-Log-1・TC-Log-3）。保たれない場合、PostgREST 経由の記録は `unknown` になる（誤った変更者を記録することはない）。

### 2-3. 5つの値の区別

記録関数（SECURITY DEFINER・所有者 postgres）の中での値:

| 値 | 意味 | PostgREST 経由での値 | SQL Editor での値 | 誰が設定できるか | 記録での使い方 |
|---|---|---|---|---|---|
| `current_user` | 実行権限 | `postgres`（関数所有者） | `postgres`（関数所有者） | — | **使わない** |
| `session_user` | 接続ロール | `authenticator` | `postgres` または `supabase_admin`（P-10 で確認） | 変更できない（superuser のみ） | 経路の判定に使う。`db_session_user` に記録 |
| `current_setting('role', true)` | リクエストロール（SET ROLE の値） | `authenticated` / `service_role` / `anon`（要 dev 検証） | `none`（模擬時は任意） | PostgREST、または DB に直接接続できる者 | PostgREST 経由のときだけ判定に使う。`db_request_role` に参考値として記録 |
| `request.jwt.claims` の `role` | JWT のロール | PostgREST が署名を検証した値 | 未設定（模擬時は任意） | PostgREST、または DB に直接接続できる者 | PostgREST 経由のときだけ、リクエストロールとの一致確認に使う。記録しない |
| `auth.uid()`（= クレームの `sub`） | 利用者ID | 署名済み JWT の `sub`（service_role キーにはない） | 未設定（模擬時は任意） | 同上 | PostgREST 経由かつ authenticated のときだけ `actor_user_id` に記録 |

### 2-4. 信頼境界

- **PostgREST 経由（`session_user = 'authenticator'`）**: リクエストロールと JWT クレームは PostgREST が署名を検証したうえで設定する。API の利用者は任意の SQL を実行できず、`set_config` を呼べるのは公開スキーマに `set_config` を使う関数がある場合だけである。適用前確認 P-09 で、そのような関数が anon・authenticated から実行できないことを確認する
- **直接接続（SQL Editor など）**: 接続者はリクエストロール・JWT クレームを自由に設定できる（`SET ROLE`・`set_config`）。そのため変更者の証明に使わず、`db_operator` とする
- **`request.path`**: PostgREST 経由でも参考値とし、判定には使わない。英数字・`_`・`/` 以外を含む場合は保存しない（クエリ文字列・トークンが入らない）

### 2-5. 判定表

| `actor_source` | 条件 | `actor_user_id` |
|---|---|---|
| `api_service_role` | `session_user = 'authenticator'` かつ リクエストロール = `service_role` かつ クレームの role = `service_role` | NULL（利用者を特定できない） |
| `api_authenticated` | `session_user = 'authenticator'` かつ リクエストロール = `authenticated` かつ クレームの role = `authenticated` かつ `sub` が UUID 形式 | `sub` |
| `db_operator` | `session_user` が `postgres` または `supabase_admin`（リクエストロール・クレームにかかわらず） | NULL |
| `migration` | baseline（migration の INSERT 文で設定。トリガーでは設定しない） | NULL |
| `unknown` | 上記以外（PostgREST 経由でロールとクレームが一致しない・クレームを解析できない・未知の接続ロール） | NULL |

- `actor_user_id` は `api_authenticated` 以外では必ず NULL（記録テーブルの CHECK 制約で保証）
- 現行アプリの経路: 登録 API・会社メール確認 RPC → `api_service_role`。管理画面の承認・非公開化 → `status` だけの変更で記録対象外。ダッシュボード → 追跡列を変更しない（`is_visible` は記録対象外）
- 大規模な監査基盤・新しい API は追加しない。記録列は `actor_source`・`actor_user_id`・`db_session_user`・`db_request_role`・`request_path` の5つだけ

### 2-6. 未確認事項と影響

| 未確認事項 | 確認方法 | 想定と異なった場合 |
|---|---|---|
| SECURITY DEFINER 内で `current_setting('role')` がリクエストロールを保つか | TC-Log-1・TC-Log-3（実際の PostgREST 経由） | PostgREST 経由の記録が `unknown` になる。所属情報の記録自体は残る。判定方法を見直す |
| サービスロールキーの JWT クレームの role が `service_role` か（新形式の secret キーの場合を含む） | TC-Log-1 | `unknown` になる。同上 |
| SQL Editor の `session_user` | P-10 | `postgres`・`supabase_admin` 以外なら `unknown` になる。判定に加えるかを相談する |

---

## 3. migration の内容（最終設計からの差分）

最終設計 §3 のとおり。設計からの追加・変更は次のとおり。

| 項目 | 内容 | 理由 |
|---|---|---|
| `confirm_company_email` | 無所属なら、トークンを使用済みにした後 `invalid` を返す | CHECK (4) の違反による例外（500）にせず、通常の無効トークンとして終わらせる |
| 公開ビュー | 置き換え前の列定義・オプションを一時テーブルに保存し、置き換え後に一致しなければ例外で中止 | 列・列順・型の維持を適用時に自己検証する。`WITH` 句のない `CREATE OR REPLACE VIEW` はビューのオプションを置き換えるため、オプションがあれば中止する |
| 適用時の自己検証 | ①: 公開ビューの列・既存営業の値。②: baseline 件数・API ロールの権限 | 想定外の状態なら全体を取り消す |
| `lock_timeout` | 5秒 | 長時間のロック待ちで、ほかの処理を止めないため |
| 記録関数の search_path | `pg_catalog, pg_temp` | PostgreSQL 公式の推奨形（`pg_temp` を最後に置く）。テーブルはすべて `public.` 付きで参照する |
| 記録テーブルの CHECK 制約 | 会社メールのドメインに `@` を含まない・変更前の値に `application_email` キーを持たない・パスの文字種・`actor_user_id` は `api_authenticated` のみ・`update` は変更列を必ず持つ | メール全文・トークンの混入と、変更者の誤記録を DB で防ぐ |
| 追記専用 | UPDATE（行単位）と TRUNCATE（文単位）をトリガーで拒否 | 所有者 postgres による誤操作も防ぐ。DELETE は営業プロフィールの削除による連鎖削除のために残す（API ロールには権限なし） |
| 記録トリガー | INSERT 用と、`WHEN` 句で追跡10列の変化に絞った UPDATE 用の2本 | 追跡列が変わらない UPDATE では関数を起動しない |

---

## 4. 重点レビュー（17項目）

| # | 観点 | 結論 | 根拠・確認 |
|---|---|---|---|
| 1 | NULL による CHECK の迂回 | 防止できる | すべて `IS NULL`・`IS FALSE`・`IS DISTINCT FROM`・NOT NULL で記述。`is_verified`（NULL 許容）は `IS FALSE` で NULL も違反。テスト T05・T12 |
| 2 | 無所属営業の active 化 | 防止できる | CHECK (4) の `status IS DISTINCT FROM 'active'`。全ロールに効く。公開ビューの WHERE でも除外。テスト T04・T16 |
| 3 | 無所属営業の認証状態の残存 | 防止できる | CHECK (4) で `is_verified`・`company_email_verified_at`・`application_email` を拘束。所属状態の変更で未使用トークンを同じトランザクションで失効。`confirm_company_email` は無所属なら `invalid`。`issue_company_email_verification` は無所属（`application_email` = NULL）に `no_email` を返し発行しない。テスト T03・T06・T07・T09・T31・T32。自由入力欄（bio・request_comment 等）への個人情報の混入は今回の防止範囲外 |
| 4 | authenticated による所属情報・認証情報の直接更新 | 防止できる | `block_company_self_change` に2列を追加（42501）。`is_verified`・`status` は既存の `block_status_self_approve`（管理者 UUID のみ）。管理者でも CHECK で拒否。テスト T14・T15 |
| 5 | `is_visible` の維持 | 維持される | CHECK・トリガー・関数のいずれも `is_visible` を変更・拘束しない。テスト T03 で無所属化の前後に変わらないことを確認 |
| 6 | 管理者操作による迂回 | 防止できる | 管理画面の承認（`pending → active`）・再公開（`admin_hidden → active`）・`is_verified` の変更はすべて CHECK (4) で拒否。管理者は所属状態を変更できない（42501）。SQL Editor の運営も CHECK に従う（制約の削除は運営手順の範囲外とする） |
| 7 | 所属変更と認証処理の競合 | 直列化される | `confirm_company_email` は営業の行を `FOR UPDATE` でロックしてから判定。登録 API の UPDATE も同じ行をロック。無所属化が先なら、トークンは失効済み・メールは NULL で `invalid`。確認が先なら、後の無所属化で確認状態が消える。登録 API の楽観的排他（7項目）は STEP5-2-4 |
| 8 | 記録とプロフィール変更の原子性 | 保証される | AFTER 行トリガーで同じトランザクションに記録。例外を握りつぶさない（JWT クレームの解析のみ例外を `unknown` に変換し、記録は残す）。記録に失敗すればプロフィールの変更も取り消される。テスト T03・T17 で記録の追加、T28（制約違反時に記録されない）・T29（更新と記録が一体で取り消される）・T33（記録の失敗でプロフィールの更新とトークンの失効も取り消される）で原子性を確認 |
| 9 | SECURITY DEFINER の search_path・権限 | 安全な形 | 所有者 postgres・`SET search_path = pg_catalog, pg_temp`・`public.` 付きの参照・動的 SQL なし・入力は NEW/OLD と DB の設定値のみ。EXECUTE を4ロールから剥奪。`RETURNS trigger` の関数は直接呼び出せない。確認 A-05・A-06 |
| 10 | EXECUTE 剥奪後の記録関数の動作 | 動作する想定・要検証 | 既存の `sync_salesperson_name_fields` は authenticated から EXECUTE を剥奪した状態でダッシュボードの更新時に動作している（同じ仕組み）。テスト T17（service_role）で確認。authenticated で記録まで至る経路は TC-Log-3 |
| 11 | 所属変更記録へのメール全文・トークンの混入 | 記録テーブルについては防止できる（今回の実装範囲） | 記録関数は会社メールをドメインのみ保存する（変更前の値も）。記録テーブルの CHECK で `@` を含む値と `application_email` キーを拒否。JWT 全体・ヘッダー・トークンは記録に保存しない。パスは文字種で制限。テスト T03。**範囲外**: 営業プロフィールの `application_email`・確認トークンテーブルの `email`（既存仕様でメール全文を保持）・アプリやサーバーのログは今回変更していない |
| 12 | 変更者判定の正確性 | §2 のとおり。一部要検証 | PostgREST 経由は接続ロール＋リクエストロール＋クレームの一致を確認。直接接続は `db_operator`。不明は `unknown`。テスト T03（db_operator）・T17（SQL Editor の模擬が API 扱いにならないこと）・TC-Log-1/3（実際の PostgREST） |
| 13 | 既存7名・既存口コミへの影響 | 影響なし | 列の追加は DEFAULT のみ。既存値の更新なし。口コミ・QR・トークンは変更しない。適用時の自己検証と確認 A-09・A-10（口コミ件数が P-06 と同じ） |
| 14 | 公開ビューの列・列順・型 | 維持される | WHERE 条件の追加のみ。適用時に置き換え前後の列定義を比較し、不一致なら中止。ビューのオプションがあれば中止。確認 P-05・A-07 |
| 15 | 新しい列の anon への公開 | 要確認（P-07・A-08） | テーブル単位の権限は新しい列にも及ぶ。anon に `salesperson_profiles` の SELECT があるか、ある場合は RLS ポリシーを P-07 で確認する。公開ビューの列は変えないため、ビュー経由では新しい列は見えない |
| 16 | ロック順序・競合 | 新しい経路なし | 適用時: ACCESS EXCLUSIVE は短時間・`lock_timeout` 5秒。実行時: 記録の INSERT は同じトランザクションでロック済みの営業の行への FOR KEY SHARE と新しい行の追加のみ。トークン失効の順序（営業の行 → トークン行）は変更なし。ブランド・法人は参照のみ。ロック経路の増加に伴うデッドロックは発生しにくいと考えられるが、他の未確認の経路がある場合は否定できない |
| 17 | ①と②の適用間隔による記録の欠落 | 1トランザクションで適用する | §5。①だけが適用された状態で営業の更新があると、その変更は記録されない。①と②を `BEGIN; ① ② COMMIT;` で1回に適用し、空白をなくす |

### 4-1. 現行コードとの互換性（STEP5-2-3〜5-2-4 の間）

STEP5-2-3 の適用後、STEP5-2-4 の API 改修までの間も、現行のアプリはそのまま動く見込み。

- 新規登録: 現行の API は `company_name` を必ず設定して INSERT する。`affiliation_status` は DEFAULT で `affiliated` になり、CHECK (3) を満たす
- pending の再送信: 現行の5項目の更新のまま。FC区分・所属状態は変更しない
- 会社メール確認: `affiliated` の営業は従来どおり判定される
- 管理画面・ダッシュボード・QR口コミ: 変更なし

STEP5-2-4 で対応が必要なもの: 23514（CHECK 違反）の制約名による区別。現行 API は 23514 をすべて氏名・フリガナの入力エラーとして返すため、所属の CHECK 違反が誤った案内になる（現行の画面からは発生しない）。

---

## 5. 適用の順序と手順（dev）

| 順 | 作業 | 実施者 |
|---|---|---|
| 1 | [step5-2-3-precheck.sql](./step5-2-3-precheck.sql) を実行し、結果を共有する | ユーザー |
| 2 | Claude が P-01〜P-11 を期待値と照合する（P-05 のビュー定義・P-07 の anon 権限・P-10 の接続情報を含む） | Claude |
| 3 | dev のアプリを操作しない状態にする（登録・会社メール確認・管理画面の操作をしない） | ユーザー |
| 4 | SQL Editor の1回の実行で `BEGIN;` ＋ ①の全文 ＋ ②の全文 ＋ `COMMIT;` を適用する | ユーザー |
| 5 | エラーが出た場合: 全体が取り消されている。エラー内容を共有する（再実行しない） | ユーザー |
| 6 | [step5-2-3-postcheck.sql](./step5-2-3-postcheck.sql) の Part A を実行し、結果を共有する | ユーザー |
| 7 | Part B を実行する（最後に「TEST RESULTS」のエラー（SQLSTATE T5END）が出るのが正常。行の変更は残らない。所属変更記録の id は欠番が生じる）。表示された結果を共有する。合格は FAIL=0 かつ BLOCKED=0。SKIP・INCONCLUSIVE は個別に判断する | ユーザー |
| 8 | TC-Log-1・TC-Log-3（§6）の実施可否を判断する（テストデータの一時的な変更を伴うため、実施前に承認を得る） | ユーザー |
| 9 | 検証報告書の作成・記録の更新 | Claude |

- **更新の停止**: dev は利用者がいないため、手順3の「操作しない」で足りる。dev サーバーの停止は不要（`lock_timeout` により、万一の競合でも適用が5秒で失敗して取り消されるだけ）
- **本番（P1-10-5）**: 同じく1トランザクションで適用する。Supabase CLI で適用する場合は migration ごとに別トランザクションになり、①と②の間に記録の空白ができるため、CLI ではなく本手順と同じ方法で適用するか、適用中は登録を止める。本番の適用手順は P1-10-5 で改めて承認を得る
- **ロールバック**: [step5-2-3-rollback.sql](./step5-2-3-rollback.sql) を使う（各 migration 末尾のコメントは概要）。②を先に戻す。安全チェック（無所属・会社名 NULL・FC区分の申告・baseline 以外の記録が 0 件）を満たす場合のみ可能。詳細は §10-4

---

## 6. 変更者判定の検証（TC-Log）

| # | 経路 | 方法 | 期待値 | 時期 |
|---|---|---|---|---|
| TC-Log-1 | **実際の PostgREST**・service_role | dev の登録画面で、テスト営業（pending）の所属項目（法人など）を変更して保存する（登録 API が service_role で UPDATE） | `event_type = update`・`db_session_user = authenticator`・`db_request_role = service_role`・`actor_source = api_service_role`・`actor_user_id` NULL・`request_path = /salesperson_profiles` | **STEP5-2-6 へ移管**。FC区分の保存 API・登録画面が未改修のため、改修後の実 API で確認する。T35 の既存検証状態を維持するため専用テスト営業を利用する |
| TC-Log-2 | SQL Editor（直接接続） | Part B の T03 | `actor_source = db_operator`・`db_session_user` = P-10 の値 | STEP5-2-3 |
| TC-Log-2b | SQL Editor で service_role を模擬 | Part B の T17 | `actor_source = db_operator`・`db_request_role = service_role`（模擬は API 扱いにならない） | STEP5-2-3 |
| TC-Log-3 | **実際の PostgREST**・authenticated | 現行アプリには、authenticated が追跡列を変更する経路がない（所属列は42501、`is_verified` は管理者のみで管理画面に操作がない）。開発者ツールから PostgREST に `is_verified` の更新を送る方法を候補とする（コード変更なし。トークンはチャットに出さない） | `db_session_user = authenticator`・`db_request_role = authenticated`・`actor_source = api_authenticated`・`actor_user_id` = 管理者のID | **STEP5-2-6 へ移管**。変更前後で値が変化する追跡列を選ぶこと（204 のみで判断しない）。専用テスト営業を利用し T35 状態を維持する |
| TC-Log-3b | 実際の PostgREST・authenticated（拒否） | **営業本人**のアカウントで、開発者ツールから `affiliation_status` の更新を送る | 42501・記録は追加されない | 任意。STEP5-2-6 と同時に実施できる |
| TC-Log-4 | migration | 確認 A-09 | baseline 7件・`actor_source = migration` | STEP5-2-3 |

TC-Log-1・TC-Log-3・TC-Log-3b は **STEP5-2-6（ブラウザ検証）へ移管**（2026-12-10 決定）。FC区分の保存 API・登録画面の改修後に実 API で確認する。いずれも本番反映（P1-10-5）より前に確認する。申し送り事項は §11-2 を参照。

---

## 6-5. テストケース一覧

### Part B 全テスト（T01〜T33。T20 は3ロール×参照・挿入の6件のため、結果は計38件）

判定: 合格は FAIL=0 かつ BLOCKED=0。SKIP・INCONCLUSIVE は PASS と同等に扱わず、理由を確認して個別に判断する。
拒否されるべきテストは、SQLSTATE に加えて制約名・列名・メッセージまで照合する（`GET STACKED DIAGNOSTICS`）。
前提を作る T03・T17 が失敗した場合は、その操作を取り消し、依存するテストを BLOCKED とする。

| テスト ID | 分類 | 目的 | PASS の条件 | 前提 |
|---|---|---|---|---|
| T01 | 異常系 | 所属ありで company_name = NULL | 23514・`salesperson_profiles_company_name_by_affiliation_check` | — |
| T02 | 異常系 | FC区分に不正値 | 23514・`salesperson_profiles_application_fc_type_check` | — |
| T03 | 正常系（前提） | 無所属化 | 1行更新・無所属の値・is_visible 不変・記録 +1（内容・`db_operator`）・事前に作ったテスト用トークンの失効・有効トークンなし | — |
| T04〜T07・T09〜T11 | 異常系 | 無所属で active 化・is_verified NULL / true・認証日時・会社メール・FC区分・ブランドを設定 | 23514・`salesperson_profiles_unaffiliated_consistency_check` | T03 |
| T08 | 異常系 | 無所属で会社名を設定 | 23514・`salesperson_profiles_company_name_by_affiliation_check` | T03 |
| T12 | 異常系 | 所属状態 NULL | 23502・列 `affiliation_status` | T03 |
| T13 | 異常系 | 所属状態に不正値 | 23514・`salesperson_profiles_affiliation_status_check` | T03 |
| T14・T15 | 異常系 | 本人（authenticated）による所属状態・FC区分の直接変更 | 42501・メッセージ「permission denied: company information can only be changed by the operator」（0行は INCONCLUSIVE） | T03 |
| T16 | 異常系 | 管理者による無所属営業の承認 | 23514・`salesperson_profiles_unaffiliated_consistency_check`（dev で管理者扱いされない 42501・0行は INCONCLUSIVE） | T03 |
| T17 | 正常系（前提） | service_role での再所属 | 1行更新・affiliated・記録 +1・`db_operator`／`db_request_role = service_role`／`actor_user_id` NULL | T03 |
| T18・T19 | 異常系 | 記録テーブルの UPDATE・TRUNCATE | 42501・メッセージ「salesperson_affiliation_log is append-only」 | — |
| T20（6件） | 異常系 | API ロールからの記録テーブルの参照・挿入 | 42501・メッセージ「permission denied for table salesperson_affiliation_log」 | — |
| T21 | 正常系 | 公開ビューに対象営業が出ない（pending） | 0件 | — |
| T22〜T24 | 正常系 | 所属あり＋FC区分 non_fc / fc / NULL | 1行更新・値の保存・記録 +1 | T17 |
| T25〜T27 | 正常系 | 無所属＋is_visible true / false・無所属＋pending | ブロック内で1行更新・状態の一致。T5RB1 で取り消した後、プロフィール全体・記録件数が元に戻る | T17 |
| T28 | 原子性 | CHECK 違反で更新が失敗 | 23514・`salesperson_profiles_application_fc_type_check`・プロフィール全体と記録件数が不変 | T17 |
| T29 | 原子性 | 更新と記録の一体性 | ブロック内: 1行更新・値・記録 +1（変更列・変更前の値）。取り消し後: プロフィール全体・記録件数が元に戻る | T17 |
| T30 | 原子性 | 更新とトークン失効の一体性 | トークン作成後を基準に、内側: 1行更新・トークン失効。内側の取り消し後: プロフィール・トークンが作成直後に戻る。外側の取り消し後: トークンが残らない | T17 |
| T31 | 防御 | 無所属営業に残ったトークンで `confirm_company_email` | `invalid`・トークンが使用済み（無所属の判定まで到達）・未失効・認証日時 NULL・is_verified false・status 不変・プロフィール不変。取り消し後に元に戻る。EXECUTE 権限不足のときだけ SKIP。無所属への認証拒否の経路確認であり、個別の拒否分岐を網羅するものではない | T17 |
| T32 | 実動作 | 無所属営業への `issue_company_email_verification` | 戻り値の型が既存定義 `TABLE(result text, verification_id uuid, email text)` と一致・`no_email`・id と email が NULL・前後でトークン件数と状態・プロフィールが不変。EXECUTE 権限不足のときだけ SKIP。no_email 以外の分岐（トークン発行成功等）は本テストでは確認しない | T17 |
| T33 | 原子性 | 記録の書き込み失敗 | 一時制約 `CHECK (false) NOT VALID` で記録を失敗させ、23514・制約名 `test_log_always_fail`・テーブル `salesperson_affiliation_log` であること。プロフィール・記録件数・テスト用トークンの状態が変更前と一致。一時制約・トークンが残らない | T17 |

### TC-Log（Part B 外・実際の PostgREST 経由）

| # | 経路 | 目的 | 期待値 | 時期 |
|---|---|---|---|---|
| TC-Log-1 | PostgREST・service_role | SECURITY DEFINER 内の current_setting('role') 確認 | api_service_role / authenticator | **STEP5-2-6 へ移管** |
| TC-Log-2 | SQL Editor | T03 と同義 | db_operator | ✓ STEP5-2-3（Part B T03） |
| TC-Log-2b | SQL Editor（service_role 模擬） | T17 と同義 | db_operator・db_request_role=service_role | ✓ STEP5-2-3（Part B T17） |
| TC-Log-3 | PostgREST・authenticated | authenticated の実経路での記録 | api_authenticated | **STEP5-2-6 へ移管** |
| TC-Log-3b | PostgREST・authenticated（拒否） | 本人変更のブロック確認 | 42501・記録なし | **STEP5-2-6 へ移管**（任意） |
| TC-Log-4 | migration | baseline の確認 | A-09 | ✓ STEP5-2-3（Part A A-09） |

---

## 8. 検証 SQL の方式（DO ブロックとサブトランザクション）

### 8-1. 前回の記述の訂正

前回の記述「PL/pgSQL の中で `EXECUTE 'SAVEPOINT …'` を使い、T25〜T33 を SAVEPOINT で取り消す」は誤り。

- PostgreSQL 17 の PL/pgSQL は `SAVEPOINT`・`ROLLBACK TO SAVEPOINT`・`RELEASE SAVEPOINT` をサポートしない。代わりに例外処理付きのブロックを使う（PostgreSQL 17 文書 41.8「Transaction Management」。Context7 で確認）
- 例外処理付きのブロックはサブトランザクションになり、例外を捕捉するとブロック内の DB の変更は取り消され、PL/pgSQL の変数は値を保つ（同 41.2・41.6.8）
- ローカル検証（§10-5）で、`EXECUTE 'SAVEPOINT sp1'` は SQLSTATE 0A000「EXECUTE of transaction commands is not implemented」で拒否された。旧版の T25〜T33 は、dev で実行していれば SAVEPOINT の時点で失敗し、SKIP・FAIL として誤って記録されていた

### 8-2. 採用した方式

- **全体の取り消し**: DO ブロックの最後に専用 SQLSTATE `T5END` の例外を発生させ、全体を取り消す（維持）。結果は `[TOTAL PASS FAIL SKIP INCONCLUSIVE BLOCKED]` の件数とともに表示する
- **一時的な状態の取り消し**: `BEGIN … EXCEPTION … END` のブロックで囲み、確認の最後に専用 SQLSTATE `T5RB1` の例外を発生させ、`WHEN SQLSTATE 'T5RB1'` だけを意図した取り消しとして捕捉する
- **予期しないエラー**: `T5RB1` 以外の例外は FAIL とし、SQLSTATE と制約名（またはメッセージ）を記録する。無条件に SKIP にしない。SKIP は、関数の EXECUTE 権限不足のメッセージと一致した場合（T31・T32）だけ
- **拒否されるはずの更新が成功した場合**: FAIL を記録したうえで `T5RB1` で取り消し、後続のテストに影響させない
- **拒否理由の照合**: `GET STACKED DIAGNOSTICS` で `RETURNED_SQLSTATE`・`CONSTRAINT_NAME`・`COLUMN_NAME`・`TABLE_NAME`・`MESSAGE_TEXT` を取得して照合する
- **前提の依存**: T03 → T04〜T17、T17 → T22〜T33。前提が失敗した場合は取り消し、依存するテストを BLOCKED とする
- 動的 SQL で SAVEPOINT を囲む回避策は使わない（T01〜T13 の `EXECUTE format('UPDATE …')` は更新文の組み立てのみ）

```sql
BEGIN
  -- 一時的な状態を作り、確認結果を変数に入れる
  RAISE EXCEPTION USING ERRCODE = 'T5RB1', MESSAGE = 'undo';
EXCEPTION
  WHEN SQLSTATE 'T5RB1' THEN NULL;                -- 意図した取り消し（DB の変更は消え、変数は残る）
  WHEN others THEN
    GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_cons = CONSTRAINT_NAME;
    -- 予期しないエラー → FAIL として記録
END;
```

### 8-3. BEGIN/ROLLBACK 方式との比較

| 観点 | DO ブロック＋サブトランザクション（採用） | 明示的 BEGIN/ROLLBACK 方式 |
|---|---|---|
| 実行方式 | SQL Editor で DO ブロック全体を1回実行 | `BEGIN;` と `ROLLBACK;` を含む複数の文を1回実行 |
| 結果の確認方法 | 最後の例外メッセージ（T5END） | SELECT の出力 |
| 途中で中断した場合 | DO ブロックが失敗し、全体が取り消される | `ROLLBACK` が実行されず、変更が残る可能性 |
| 部分的な取り消し | 例外処理付きのブロック（SAVEPOINT は PL/pgSQL で使えない） | SQL の SAVEPOINT が使えるが、変数を持てない |
| 変数のスコープ | DO ブロック内で共有 | 複数の文をまたいだ変数の共有は困難 |

### 8-4. シーケンス（前回の記述の訂正）

前回の記述「IDENTITY の採番は ROLLBACK で元に戻る」は誤り。`nextval` で得た値は、トランザクションが取り消されても再利用されない（PostgreSQL 17 文書 9.17「Sequence Manipulation Functions」の Caution・`CREATE SEQUENCE` の Notes）。

- Part B の後、プロフィール・トークン・所属変更記録の行は残らないが、所属変更記録の id（IDENTITY）は消費され、欠番になる
- ローカル検証では、Part B の前後で記録は 7 行のまま、シーケンスの値は 7 から 18 に進んだ
- 所属変更記録では欠番を許容する。シーケンスを戻す処理は追加しない（`setval` も取り消されず、同時実行と競合するため）

### 8-5. ロック

T33 は記録テーブルに一時的な CHECK 制約を追加するため、そのブロックの間だけ記録テーブルの ACCESS EXCLUSIVE ロックを取る（ブロックの取り消しで解放される）。Part B の実行中は dev のアプリを操作しない。

### 8-6. 表示されるエラーの区別

| 表示内容 | 意味 | 対応 |
|---|---|---|
| `ERROR: STEP5-2-3 TEST RESULTS [TOTAL=38 PASS=… FAIL=… SKIP=… INCONCLUSIVE=… BLOCKED=…] …`（SQLSTATE T5END） | 想定どおりの終了。行の変更は残らない | FAIL=0・BLOCKED=0 を確認し、結果を共有する |
| `ERROR: precondition failed: …` | 前提条件（対象営業が pending・affiliated・ブランドあり・SET ROLE 可能）を満たさない | 前提を確認してから再実行 |
| それ以外のエラー | 予期しない失敗。行の変更は残らない | エラー内容を共有する |
| `ROLLBACK ABORTED` / `ROLLBACK VERIFICATION FAILED` / `lock timeout` | ロールバック SQL 専用（§10-4） | 何も反映されていない。`ROLLBACK;` を1回実行し、内容を共有する |

---

## 7. 残存事項

| # | 事項 | 時期 |
|---|---|---|
| ~~1~~ | ~~適用前確認 P-01〜P-11 の実行と照合~~ | **★完了（§9）** |
| 2 | SECURITY DEFINER 内の `current_setting('role')` の値・サービスロールキーのクレーム | **TC-Log-1（STEP5-2-6 へ移管）** |
| 3 | authenticated の実際の経路での記録（TC-Log-3）の実施可否 | **TC-Log-3（STEP5-2-6 へ移管）** |
| ~~4~~ | ~~anon の `salesperson_profiles` 参照権限（P-07）。ある場合は新しい列の扱いを相談~~ | **★確認済（P-07）: anon テーブル単位 SELECT なし。新しい列は anon から不可視** |
| 5 | 使用済みトークンの再利用拒否（T-35 の残り） | STEP5-3 |
| 6 | 23514 の制約名による区別 | STEP5-2-4 |
| 7 | テスト口コミの削除判断 | STEP5-4 |
| 8 | 本書の検証 SQL の確認はローカルのスタブ環境（§10-5）で行った。dev の Part A・Part B の結果を正とする。dev の RLS・管理者の扱いにより T14〜T16 が INCONCLUSIVE になりうる（PASS と同等に扱わない） | 適用後 |
| 9 | ~~修正後の precheck（P-02 の型変換・P-04 の改行正規化）の dev SQL Editor での再実行は未実施（P-04 は Python 解析とローカル検証で確認済み）~~ 2026-12-10 dev SQL Editor で再実行済み・3関数とも `matches_repo = true` を実測確認 | 解消 |
| 10 | 所属変更記録の id の欠番（Part B の実行ごとに発生）。許容する | — |
| 11 | migration ① は営業プロフィールのロックの後に公開ビューを置き換えるため、公開ビューの読み取りと同時に実行するとデッドロック検出で中止されうる（中止時は全体が取り消される。dev はアプリを操作しないことで回避）。本番の適用手順で扱う | P1-10-5 |

---

## 9. 適用前確認結果（P-01〜P-11）

**実行日**: 2026-12-09（ユーザーが dev SQL Editor で実行。結果を共有・照合済み）

### 9-1. precheck.sql の修正（実行前に適用）

| 項目 | 修正前 | 修正後 | 理由 |
|---|---|---|---|
| P-02（names 集計） | `conname \|\| ':' \|\| contype` | `conname::text \|\| ':' \|\| contype::text` | `pg_constraint.contype` は `"char"` 型（text ではない）。連結時に明示キャストが必要 |
| P-04（ハッシュ比較） | `md5(p.prosrc)` | `md5(replace(p.prosrc, E'\r\n', E'\n'))` | dev DB に保存された関数定義が CRLF のため、リポジトリ（LF）の期待ハッシュと一致しない。正規化後に比較する |

**他ファイルへの影響確認**（同日実施）:
- `postcheck.sql`: `contype = 'f'`（比較のみ・連結なし）・`prosrc` ハッシュ比較なし → 修正不要
- `rollback.sql`: `contype` 連結なし。**訂正（2026-12-10）**: 当時のファイルには、事前確認用のコメント内クエリに表示用の `md5(p.prosrc)` があった（比較には使っていない）。§10-4 の作り直しで正規化後の md5 に変更し、復元後の自己検証でも正規化後の md5 で期待値と比較する
- migration ① ②: `format_type()`・`has_table_privilege()` 等を使用。`contype` 連結・`prosrc` ハッシュ比較なし → 修正不要

### 9-2. P-01〜P-11 確認結果

| ID | 確認項目 | 結果 | 期待値との整合 |
|---|---|---|---|
| P-01 | 作成予定オブジェクトが未作成 | すべて false | ✓ 適用可 |
| P-02 | salesperson_profiles の既存制約 | CHECK 2・FK 3・PK 1（合計6件） | ✓ 期待値と一致 |
| P-03 | salesperson_profiles の既存トリガー | 5件・すべて enabled = 'O' | ✓ 期待値と一致 |
| P-04 | 置き換える3関数の現行定義 | CRLF 正規化後のハッシュが LF 期待値と一致（2026-12-09: ChatGPT 側で Python 解析により確認。2026-12-10: 修正後の precheck を dev SQL Editor で再実行し3関数とも `matches_repo = true` を実測確認） | ✓ 整合（dev SQL Editor で実測） |
| P-05 | 公開ビューの現行定義 | 14列・owner postgres・reloptions NULL・依存ビュー 0 | ✓ 適用可 |
| P-06 | 既存の営業データ | 7名（active 5・pending 2）・口コミ 7件・company_name NULL 0・is_verified NULL 0 | ✓ 期待値と一致 |
| P-07 | salesperson_profiles の権限 | anon: テーブル単位 SELECT なし・UPDATE なし・列単位 18件。authenticated: SELECT・UPDATE あり・INSERT・DELETE なし | ✓ 確認。anon テーブル単位 SELECT なし → 新しい列は anon に不可視（§7 残存事項4 解消） |
| P-08 | public スキーマの既定権限 | Q14 と整合 | ✓ 確認 |
| P-09 | set_config 関数の API 実行可否 | 0件 | ✓ 信頼境界の前提を満たす |
| P-10 | SQL Editor の接続情報 | session_user = postgres・current_user = postgres・role = none・JWT なし・PostgreSQL 17.11 | ✓ 確認。変更者判定: SQL Editor からの適用 → `db_operator` |
| P-11 | 未使用・未失効トークン | 0件 | ✓ 適用時の失効対象なし |

### 9-3. P-04 改行コード対応表

| 関数名 | LF ハッシュ（期待値・変更なし） | CRLF ハッシュ（実際の DB） |
|---|---|---|
| `confirm_company_email` | `92ca45c03ebe2c50928ec9f20fbe66b8` | `4f34081ce6a245f97c4ea08e6e69f870` |
| `invalidate_tokens_on_affiliation_change` | `30806786e67dcbb8c1da55adbec571b1` | `3e57fdb41f60ccb09e6caa851a828dd4` |
| `prevent_salesperson_company_change` | `3795cbd3a71042a7702193711d629e09` | `ccba65f1d5c9b127aaec042e5c58d1bb` |

**備考**: 2026-12-09 時点では Python 解析のみ。2026-12-10 に修正後の precheck を dev SQL Editor で実行し、3関数とも `matches_repo = true` を実測確認した。

---

## 10. 最終SQLレビュー指摘への対応（2026-12-10）

### 10-1. 対応一覧

| 指摘 | 対応 | 該当箇所 |
|---|---|---|
| 1. PL/pgSQL 内の SAVEPOINT | すべて除去。`BEGIN … EXCEPTION … END`（サブトランザクション）に置き換え。テストの最後に専用 SQLSTATE `T5RB1` を発生させ、それだけを捕捉して取り消す。予期しないエラーは FAIL として記録（SKIP にはしない）。最後の結果表示は `T5END` で全体を取り消す。動的SQLでの回避はしていない | postcheck.sql Part B・§8-1〜8-2・§8-6 |
| 2. シーケンスの説明 | 訂正。`nextval` は取り消されない。行は残らないが番号は消費される。欠番は許容し、シーケンスはリセットしない | postcheck.sql 冒頭・§8-4・§7 残存事項10 |
| 3. テストの厳密化 | T29〜T33 を作り直した（§6-5）。拒否はエラーコードに加え、制約名・列名・メッセージまで照合する。前提テスト（T03・T17）が失敗したら依存テストは BLOCKED とし、PASS にしない。更新 0 行は PASS にしない | postcheck.sql Part B・§6-5 |
| 4. rollback.sql | 安全チェックの前に対象をロックし、同じトランザクションで保持（`lock_timeout` 5秒）。安全チェックの条件は変更なし。復元後の自己検証を追加（トリガー数 5 を含む） | rollback.sql・§10-4 |
| 5. レビュー文書 | SAVEPOINT と IDENTITY に関する誤った記述を削除・訂正。Part B の範囲を T01〜T33 に修正。SKIP・INCONCLUSIVE は PASS と同等に扱わない。メール・トークン流出防止の主張は、今回実装した範囲（記録表の権限）に限定した（§4 #11） | 本書 |
| 6. migration ①② | 変更なし。重大な問題は見つからなかった（§10-6） | — |

### 10-2. Part B の判定基準

- 合格条件: **FAIL = 0 かつ BLOCKED = 0**
- SKIP（権限による実行不可。メッセージを照合したものだけ）と INCONCLUSIVE（判定できない結果）は PASS と同等に扱わない。内容を個別に確認する
- 結果は `T5END` のエラーとして表示される。これは想定どおりの表示で、行の変更はすべて取り消されている（IDENTITY の番号は消費される場合がある）

### 10-3. T29〜T33 の修正内容

| ID | 修正後の確認内容 |
|---|---|
| T29 | 内側: プロフィールの値・記録の件数（+1）・追加された記録の内容。取り消し後: プロフィールの値と記録の件数が元に戻る |
| T30 | テスト用トークンを作成した後の状態を基準にする。内側の更新と失効を取り消した後、プロフィールとトークンが基準に戻ることを確認。最後にトークンの作成も取り消され、残らないことを確認 |
| T31 | 戻り値 `'invalid'`。トークンは使用済み（`used_at` あり・`invalidated_at` なし）。`company_email_verified_at` NULL・`is_verified` false・`status` 変更なし |
| T32 | 既存の定義と照合（`to_regprocedure` と戻り値の型・列名 `TABLE(result text, verification_id uuid, email text)`）。戻り値 `'no_email'`・`verification_id`/`email` NULL。トークンの件数と状態は変わらない |
| T33 | `CHECK (false) NOT VALID` を維持。事前に有効なトークンを用意する。`GET STACKED DIAGNOSTICS` で SQLSTATE 23514・制約名 `test_log_always_fail`・表名 `salesperson_affiliation_log` を確認。プロフィール・記録の件数・トークンは変わらない。最後に制約とトークンが残っていないことを確認 |

SKIP は、T31・T32 でメッセージが `permission denied for function …` と完全に一致した場合だけ。それ以外のエラーは FAIL。

### 10-4. rollback.sql の作り直し

**ロックの順序**: 公開ビュー → `salesperson_profiles` → `salesperson_affiliation_log`（いずれも ACCESS EXCLUSIVE。`SET LOCAL lock_timeout = '5s'`）

- ビューをロックすると、基になる表も同じモードでロックされる。ビューを読む処理（ビュー → 表）と同じ順序になる
- アプリの処理は「プロフィールの行 → トークン・記録」の順でロックする。rollback も「プロフィール → 記録」の順のため、逆順にはならない
- `company_email_verifications` はロックしない。rollback はこの表を変更せず、この表に書き込む処理はすべて先にプロフィールの行をロックするため、プロフィールのロック中は書き込めない
- ロックを取れない場合は 5秒で失敗し、全体が取り消される

**安全チェック**: 条件は変更なし（無所属営業が 0 件・会社名 NULL・FC区分の申告・baseline 以外の記録が 0 件の4条件）。ロックを保持したまま確認するため、確認から変更までの間に他の処理が割り込めない。安全チェックをコメントアウトして実行することは通常の復旧方法にしない。

**復元の内容**: 関数3件は `20261209000000` から、公開ビューは `20261126010000` から、そのまま写した（ローカル検証で、復元後のハッシュが §9-3 の LF ハッシュと一致することを確認）。

**復元後の自己検証**（同じトランザクションの中。1件でも異なれば全体を取り消す）:
- 追加した列・制約・記録表・記録トリガー・記録関数がない
- `company_name` が NOT NULL に戻っている
- `salesperson_profiles` のトリガー数が **5**（P-03 と同じ）
- 関数3件: SECURITY DEFINER でない・`search_path=""`・正規化後の md5 が期待値と一致
- 公開ビュー: 列が適用前と同じ14列・定義に `affiliation_status` を含まない・reloptions NULL
- 営業の件数が変わっていない

**実行後**: precheck.sql を再実行し、P-01〜P-05 が適用前の結果と一致することを確認する。

### 10-5. ローカル検証（dev・本番から切り離した環境）

**環境**: Docker の PostgreSQL 17.12（`127.0.0.1` のみで待ち受け）。dev・本番には接続していない。リポジトリの関数定義から、検証に必要な部分だけを再現した。検証後にコンテナは削除し、Docker Desktop は停止した。

| 確認内容 | 結果 |
|---|---|
| `EXECUTE 'SAVEPOINT …'` | 0A000（PL/pgSQL では使えないことを確認） |
| サブトランザクション内の変更の取り消し・変数の保持・独自 SQLSTATE の捕捉 | 想定どおり |
| `nextval` がロールバックで戻らないこと | 確認 |
| CHECK 制約の評価順（T13 が `affiliation_status_check` で拒否される） | 確認 |
| precheck.sql（LF・CRLF 両方の DB） | 想定どおり。P-04 は両方で一致 |
| migration ①② を1トランザクションで適用 | 成功 |
| postcheck.sql Part A | 10件とも想定どおり |
| postcheck.sql Part B（LF・CRLF 両方の DB） | 38/38 PASS。行は変わらず、IDENTITY の番号は消費された（7 → 18） |
| Part B に故意の不具合を入れた確認 | FAIL・BLOCKED が想定どおり記録された |
| rollback.sql（通常） | 自己検証を通過。実行後の precheck は適用前と一致 |
| rollback.sql（2回目の実行） | LOCK で失敗・何も変更されない |
| rollback.sql（別の接続がロックを保持） | 約5秒でタイムアウト・何も変更されない |
| rollback.sql（安全チェックに該当するデータあり） | 中止・何も変更されない |
| rollback.sql（CRLF で貼り付け） | 自己検証を通過 |

**限界**: ローカル環境は Supabase の dev と同一ではない（ロール・権限・拡張は最小限の再現）。**dev での結果を正とする**。T14〜T16 は dev の権限設定によって INCONCLUSIVE になる可能性がある（§7 残存事項8）。

**公式ドキュメントで確認した事項**（PostgreSQL 17）: PL/pgSQL ではトランザクション制御コマンド（SAVEPOINT 等）を使えない。EXCEPTION 句付きのブロックはサブトランザクションとして扱われ、DB の変更は取り消されるが変数は保持される。`nextval` はロールバックされない。ビューへの LOCK は基になる表にも及ぶ。

### 10-6. migration ①② の確認

変更していない。今回の検証で重大な問題は見つからなかった。注意点（ビューの置き換えとロックの関係）は §7 残存事項11 に記録した。
---

## 11. dev 適用・SQL 検証結果（2026-12-10）

**実行者**: ユーザー（dev SQL Editor）

| 工程 | 結果 | 詳細 |
|---|---|---|
| ①② 一括適用 | ✓ | SUCCESS. No rows returned |
| Part A（A-01〜A-10） | ✓ 10/10 PASS | A-09 baseline: 7件（actor_source=migration） |
| Part B（T01〜T33、38件） | ✓ 38/38 PASS | FAIL=0, SKIP=0, INCONCLUSIVE=0, BLOCKED=0 |

Part B 実行後の確認:

| 項目 | 値 | 期待値との整合 |
|---|---|---|
| profiles_total | 7 | ✓ |
| reviews_total | 7 | ✓ |
| log_total | 7 | ✓（baseline のみ。Part B の取り消し済み） |
| baseline_total | 7 | ✓ |
| unaffiliated_total | 0 | ✓ |
| fc_type_set | 0 | ✓ |
| test_tokens | 0 | ✓（Part B のトークンは取り消し済み） |
| test_constraints | 0 | ✓（T33 の一時制約は取り消し済み） |

T14〜T16 は INCONCLUSIVE・SKIP のどちらでもなく **PASS** だった。

**migration 適用履歴（§11-1 参照）**: `supabase_migrations.schema_migrations` は存在しない（dev の全 migration が手動適用のため。既知の状況）。

### 11-1. migration 適用履歴の調査結果

**確認済みの事実**（ローカル資料より）:

1. 本プロジェクトは dev・本番ともに **SQL Editor 手動適用** で migration を反映してきた。`supabase_migrations.schema_migrations` テーブルは一度も作成・使用していない。
   - 根拠: `docs/p1-10-3-2/step2-dev-preflight.sql` #15（"本プロジェクトは SQL Editor 手動適用のため、`supabase_migrations.schema_migrations` は存在しない可能性がある"）
   - 根拠: `docs/p1-10-3-2/step6-final-report.md` §4（"dev SQL Editor手動適用のためschema_migrationsは未作成。CLI管理へ移行時は整合が必要"）

2. Supabase CLI は現在本番にリンクされているが、CLAUDE.md に「CLI による DB 操作は行わない」と明記されており、migration の push・apply には使っていない。

3. dev・本番の適用状況は、migration ファイルが作成するオブジェクトを DB で直接確認（precheck.sql・postcheck.sql）して把握している。

4. 今回の2件（`20261210000000`・`20261210000100`）も未登録。これは P1-10-3-2 以前の全 migration と同じ状況。

**影響**:

| 状況 | 影響 |
|---|---|
| 今回の適用 | 影響なし。DB の実態は postcheck で確認済み |
| 本番適用（P1-10-5）| 本番も手動適用予定（§5 適用手順）のため同じ |
| 将来の CLI 移行 | 未登録 migration を push しようとすると再適用が試みられ、既存オブジェクトとの競合が生じる可能性がある。移行時に整合が必要（`docs/p1-10-3-2/step6-final-report.md` §4 と同じ注記） |

**今回の対応**: 2件だけを個別登録しない（他の migration との整合を取らずに登録すると、将来の CLI 移行で不整合が大きくなる）。CLI 管理への移行が必要になった時点で別タスクとして全件を整合させる。
### 11-2. TC-Log-1/3/3b の STEP5-2-6 移管と申し送り

**移管の理由**（2026-12-10 確定）:
- FC区分の保存 API（register-profile）・登録画面が STEP5-2-4/5 で改修予定。改修後の実 API で確認するほうが合理的
- T35 のテスト営業（6beff707）・認証状態・既存口コミを変更せずに済む
- DB 単体検証（Part A・B 含む計 67/67 PASS）は完了しており、変更者判定の DB 側ロジックは確認済み

**申し送り事項（STEP5-2-6 での検証時に遵守すること）**:

| 項目 | 注意点 |
|---|---|
| TC-Log-1 | 改修後の register-profile API を利用する |
| TC-Log-3 | 追跡列の値を実際に変化させること（変化がなければ記録されない）。HTTP 204 だけで成功と判断しない。対象行と記録内容を照合する |
| TC-Log-3 の対象列 | 現在 `false` の `is_verified` を `false` に更新しても記録なし。変更前後で値が変わる列を選ぶ |
| TC-Log-3b | 管理者ではなく **営業本人** のアカウントで検証する（所属変更の拒否確認のため） |
| テストデータ | 可能な限り専用テスト営業を利用する。T35 のテスト営業（6beff707）・認証状態・既存口コミは維持する |
| テストデータの変更 | 作成・変更・削除が必要な場合は事前に対象・影響・終了後の扱いを提示して承認を得る |
| JWT・トークン | アクセストークン・JWT・秘密鍵はチャットやログに出さない |
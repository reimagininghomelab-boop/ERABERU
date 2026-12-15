# P1-10-3-3 STEP5-2-2 残存承認事項の整理・dev DB 事前確認

**作成日**: 2026-12-09
**前提資料**: [step5-2-spec-decisions.md](./step5-2-spec-decisions.md)（§9 の R1〜R9）
**性質**: 仕様整理・確認手順の提示のみ。アプリケーションコード・DB は変更していない。T-35（承認済み）はユーザー操作で実施する手順を §6 に示した（本書作成時点では未実施）。

---

## 1. R1〜R9 の判断整理

| # | 事項 | ユーザー回答 | 状態 | 本書の該当箇所 |
|---|---|---|---|---|
| R1 | 所属変更の記録テーブル | 条件付き承認（情報喪失を防ぐ最小限の記録に限る） | 方式案を提示。DB確認（Q13・Q14）後に保存期間を確定 | §2 |
| R2 | FC区分の入力方式 | 全ブランドで必須ラジオにする案は修正。固定ブランドは自動判定、混在・未登録は必須ラジオ | **データ確認の結果、ブランド単位の自動判定は成立しない**。組み合わせ単位の判定を提案（要承認） | §3 |
| R3 | FC区分の値 | `non_fc` / `fc` を基本として承認 | 未確定状態・無所属時の NULL は DB確認後に確定 | §3-5 |
| R4 | 再所属時の `is_visible` | 保留 | 検討結果を提示。判断5の保証項目の一部見直しを提案（要承認） | §4 |
| R5 | QR口コミ画面の会社名 | 承認（無所属は会社名の行を非表示） | 実装方式は Q01（`company_name` の NULL 可否）で確定 | §5-1 |
| R6 | dev 用の案内 | 承認（サーバー側で判定） | 方式を確定 | §5-2 |
| R7 | 後続タスク番号 | 承認（P1-12 → P1-13 → P1-11 → P3-1） | 依存関係を確認 | §5-3 |
| R8 | T-35 | 承認（このテスト営業のみ） | 事前確認の一部を実施済み。手順を提示 | §6 |
| R9 | 所属状態の未確定区分 | Q5 の結果まで保留 | 保留 | §8 |

---

## 2. R1：所属変更記録の最小限の方式案

### 2-1. 方針

- 目的は「口コミの所属を後から根拠付きで判定できる情報」を失わないことに限る
- 記録は **状態のスナップショット方式**（1行 = その時点以降の所属状態）とする。変更前の状態は直前の行で分かる。記録漏れを検出できるよう、変更された列の変更前の値も持つ
- 記録開始時点（baseline）より前の所属・入社日・所属開始日は推測で補完しない。baseline は「記録を始めた時点の状態」であり、「所属を開始した日」を意味しない
- 履歴の閲覧画面・転職処理・口コミ投稿処理・法人向け分析は作らない。API・RPC も作らない

### 2-2. テーブル案 `public.salesperson_affiliation_log`

| 列 | 内容 | 要望項目との対応 |
|---|---|---|
| `id` | `bigint GENERATED ALWAYS AS IDENTITY`（記録順） | — |
| `salesperson_id` | 営業ID | 営業ID |
| `event_type` | `baseline`（記録開始時点の既存営業）/ `insert`（新規登録）/ `update`（変更） | 初期所属・記録開始時点・変更 |
| `recorded_at` | 記録日時（`now()`。変更と同じトランザクションの時刻） | 変更日時 |
| `affiliation_status` | 所属状態 | 所属状態 |
| `brand_id`・`brand_name_snapshot` | ブランドID と、その時点の `brands.name` | ブランドID・名称 |
| `application_brand_name` | 未登録ブランド名 | ブランド名称（未登録） |
| `company_id`・`company_name_snapshot` | 法人ID と、その時点の `companies.name` | 法人ID・名称 |
| `application_company_name`・`company_name` | 未登録法人名・営業プロフィール上の会社名 | 法人名称（未登録） |
| `application_fc_type` | FC区分 | FC区分 |
| `company_email_verified`・`company_email_verified_at`・`is_verified` | 会社メール確認の有無・確認日時・ドメイン一致の結果 | 企業認証状態 |
| `status` | その時点の運営管理状態（参考） | — |
| `email_domain` | 会社メールの `@` 以降（§2-6 の判断による） | 会社メールドメイン |
| `changed_columns` | 変更された列名の配列（`insert`・`baseline` は NULL） | 変更前後 |
| `previous_values` | 変更された列の変更前の値（jsonb。変更された列だけ） | 変更前後 |
| `db_role` | `current_user`（`service_role`・`authenticated`・`postgres` など） | 変更者 |
| `actor_user_id` | `auth.uid()`（ブラウザから操作した管理者など。service_role 経由では NULL） | 変更者 |
| `request_path` | PostgREST の `request.path`（例: `/salesperson_profiles`・`/rpc/confirm_company_email`。SQL Editor では NULL） | 変更経路 |

保存しないもの: 会社メールアドレスの全文、確認トークン、リクエストヘッダー全体（Cookie・IP を含むため）、氏名。

`request.path` は PostgREST がトランザクション内の設定値として渡す（PostgREST 公式ドキュメント Transaction-Scoped Settings で確認）。コミット後は空文字になるため `nullif(current_setting('request.path', true), '')` で取得する。

変更経路の判別:

| `db_role` | `request_path` | 経路 |
|---|---|---|
| `service_role` | `/salesperson_profiles` | 登録API（register-profile。操作者は営業本人） |
| `service_role` | `/rpc/confirm_company_email` | 会社メール確認 |
| `authenticated` | `/salesperson_profiles` | ブラウザから直接（所属列は既存トリガーで拒否されるため、通常は発生しない） |
| `postgres` | NULL | SQL Editor（運営の手作業） |
| — | — | migration 適用時の baseline |

### 2-3. 記録の契機

| 契機 | 記録 |
|---|---|
| migration 適用時 | 既存の全営業について `baseline` を1行ずつ（その時点の値のみ） |
| `salesperson_profiles` の INSERT | `insert` を1行 |
| UPDATE で、所属7項目（所属状態・ブランドID・未登録ブランド名・法人ID・未登録法人名・FC区分・会社メール）、`company_name`、`company_email_verified_at`、`is_verified` のいずれかが変わったとき | `update` を1行 |
| `status` だけの変更（管理者の承認・非公開） | 記録しない（所属の情報ではないため。運営操作の監査は P2-3 の範囲） |

### 2-4. 原子性と記録漏れの防止

- `salesperson_profiles` の **AFTER INSERT / AFTER UPDATE の行トリガー**で記録する。プロフィールの変更と同じトランザクションで実行される
- トリガー関数で例外を握りつぶさない。記録に失敗した場合はプロフィールの変更もロールバックされる（記録のない変更は残らない）
- 例外: テーブル所有者（postgres）がトリガーを無効にした場合や `session_replication_role = replica` での操作は記録されない。これは運営の明示的な操作に限られるため、手順書で禁止事項として扱う
- 記録漏れの検出: ある行の `previous_values` と、同じ営業の直前の行の値が一致しない場合は、その間に記録されない変更があったと判断できる

### 2-5. 改ざんの防止・RLS・権限

| 対策 | 内容 |
|---|---|
| 書き込み経路 | トリガー関数（SECURITY DEFINER・所有者 postgres・`SET search_path = ''`）からの INSERT のみ |
| 権限 | anon・authenticated・service_role から全権限（SELECT・INSERT・UPDATE・DELETE・TRUNCATE・REFERENCES・TRIGGER）と ID 採番用シーケンスの権限を剥奪する。Supabase は public スキーマの新規テーブルに既定で権限を付与するため、作成直後に明示的に REVOKE する（Q14 で既定権限を確認） |
| RLS | 有効化し、ポリシーを作らない（誤って権限が付与されても行が見えない・書けない） |
| 更新の禁止 | BEFORE UPDATE トリガーで、すべてのロールの UPDATE を拒否する（追記専用） |
| 参照 | postgres（SQL Editor）のみ。API・画面からは参照できない |
| 残る権限 | postgres はテーブル所有者として変更できる。運営の作業として扱い、手順外の変更をしない |

### 2-6. 判断が必要な点

| # | 点 | 選択肢 | 推奨 |
|---|---|---|---|
| L-1 | 保存期間（営業プロフィールが削除された場合） | (a) 外部キー `ON DELETE CASCADE` でプロフィールと同時に削除 (b) 外部キーなしで保持し、保存期間を P1-11・P1-12 とプライバシーポリシーで定める | Q13 の結果で決める。口コミがプロフィール削除時に一緒に削除される構造なら (a)、口コミが残る構造なら、口コミの所属判定の根拠を残すため (b) |
| L-2 | 会社メールのドメインを保存するか | (a) ドメインを保存 (b) 「所属法人の登録ドメインと一致したか」の真偽値だけを保存 (c) 保存しない | (a)。P1-12 で法人判定の根拠として使える。`companies.domains` が後で変わっても当時の根拠を確認できる。独自ドメインが個人を示す可能性は低いが、プライバシーポリシーに記載が必要 |
| L-3 | 本番の baseline の時点 | P1-10-5 の本番適用時が記録開始時点になる。それ以前の本番の所属は baseline の値で代用せず、「記録開始前」として扱う | 方針として記録（承認） |

### 2-7. P1-11・P1-12 との互換性

- P1-12: 口コミの `created_at` と記録の `recorded_at` を照合し、投稿時点の所属を根拠付きで判定できる。baseline より前の口コミは「記録開始時点の所属（推定）」として区別する
- P1-11: 所属期間の管理・転職処理を、この記録の上に追加できる（列の追加・ビューの作成で対応でき、既存の行を書き換える必要はない）
- R1 を先行することで、P1-12 は P1-11（所属履歴管理の本体）を待たずに実施できる。R7 の優先順位（P1-12 が先）はこの前提に立つ

---

## 3. R2：FC区分の自動判定の可否

### 3-1. 確認方法

dev に投入した `company_brands`（[20261208200200_p1_10_insert_company_brands.sql](../../supabase/migrations/20261208200200_p1_10_insert_company_brands.sql)・76件）を、ブランドごとに関係種別で集計した（ローカルの migration ファイルを読み取りのみ。DB の値は Q07b・Q12 で確認する）。

### 3-2. 結果

**全20ブランドに、本部法人（R系）との `operator` の関係がある。** そのため、FC専用ブランドとみなしていたブランドも、`company_brands` 上は非FC（本部）とFC（加盟店・販売会社）が混在している。

| ブランド単位の分類 | ブランド | 内訳 |
|---|---|---|
| 非FCのみ（10） | B002・B003・B005・B009・B011・B012・B014・B015・B016・B018 | `operator` 1件のみ |
| 非FCのみ（2） | B017・B019 | `operator`＋`direct`＋`group` |
| 混在（本部＋FC・販売会社のみ。4） | B001（`franchise`×2）・B004（`franchise`×3）・B008（`sales_company`×10）・B020（`sales_company`×14） | `operator` 1件＋FC側 |
| 混在（直営・グループもあり。4） | B006・B007・B010（`direct`＋FC側）・B013（`sales_company`＋`group`） | |
| FCのみ | なし | |

組み合わせ（ブランド×法人）単位では、FC区分が1つに決まらないのは **B013 × S015（`sales_company` と `group` の両方）の1組のみ**。それ以外の組み合わせは、関係種別から FC区分が一意に決まる。

### 3-3. 判定方式の比較

| 案 | 内容 | 評価 |
|---|---|---|
| ユーザー基本方針どおり（ブランド単位） | 非FC専用・FC専用ブランドは自動、混在は必須ラジオ | FC専用ブランドが存在しない（本部の `operator` があるため）。アイフルホーム・セキスイハイムなども毎回ラジオになる。非FCのみの12ブランドでも、一覧にない法人を選んだ場合は判定の根拠がない（例: B002 の調査メモ「FC展開・グループ販売は確認されなかった（なしと断定しない）」） |
| **組み合わせ単位（推奨）** | ブランドを選ぶ → そのブランドの法人一覧から選ぶ → 登録済み法人なら関係種別から自動判定。決まらない場合だけ必須ラジオ | 登録済み法人を選んだ営業は FC区分を入力しない。判定はマスタの関係に基づくため誤りが生じにくい |

### 3-4. 推奨する判定表（要承認）

| 条件 | FC区分 | 入力 |
|---|---|---|
| 登録済みブランド＋登録済み法人（関係種別が FC側のみ、または非FC側のみ） | 関係種別から自動判定 | 不要（判定結果を表示） |
| 登録済みブランド＋登録済み法人（B013×S015 のように両方の関係がある） | 本人が選択 | 必須ラジオ |
| 登録済みブランド＋一覧にない法人（直接入力） | 本人が選択 | 必須ラジオ（非FCのみのブランドでも、マスタの調査範囲外の可能性があるため自動にしない） |
| 未登録ブランド | 本人が選択 | 必須ラジオ |
| 無所属 | NULL | 不要（非表示） |
| レガシー営業でブランドを選ばない場合 | NULL（既存値を維持） | 不要 |

- サーバー側（register-profile API）でも同じ判定を行う。自動判定の条件に当てはまる場合は、サーバーが関係種別から値を決め、クライアントから送られた値が異なれば 400 とする（クライアントの値を信用しない）
- 法人一覧の絞り込み: 現行は「FCチェックを先に選び、その区分の法人だけを表示する」方式。組み合わせ単位にすると、FC区分を先に選ぶ必要がなくなる。代わりに、法人の一覧をプルダウンのグループ（「ブランド本部・直営・グループ会社」「FC加盟店・地域販売会社」）で分けて表示し、判断1で承認された絞り込み入力と組み合わせる
- 既存の STEP4 の絞り込み仕様（FCチェックで法人一覧を切り替える）を変更することになる。影響は登録画面（`isFcMode`・`companiesForBrand`・`handleFcModeChange` とリセットの連鎖）に限られ、API の組み合わせ検証は従来どおり

### 3-5. 地域販売会社の扱い

| 関係種別 | 現行の画面の区分 | 該当ブランド |
|---|---|---|
| `operator`・`direct`・`group` | 非FC（「直営・グループ会社」） | 全ブランドの本部、B006・B007・B010・B017・B019 の直営、B013・B017・B019 のグループ会社 |
| `franchise`・`sales_company` | FC（「FC加盟店・地域販売会社」） | B001・B004・B010 の加盟店、B006・B007・B008・B013・B020 の販売会社 |

- 地域販売会社（`sales_company`）には、資本上はブランド運営会社のグループ会社である法人も含まれる（例: B007 の調査メモ「地域子会社は別法人」）。一方、`group` は非FC側に分類される。営業本人が「グループ会社だから非FC」と判断すると、マスタの分類と食い違う
- 組み合わせ単位の自動判定では、登録済み法人を選んだ営業はこの判断をしないため、食い違いが起きない
- 本人が選ぶ場合（未登録ブランド・一覧にない法人・B013×S015）に備え、ラジオの説明文で区分を定義する必要がある（案: `non_fc`「ブランドを運営する会社、またはその直営部門・グループ会社」/ `fc`「ブランド運営会社とは別の会社として、そのブランドの住宅を販売する会社（FC加盟店・地域販売会社・ディーラー）」）。説明文の確定は承認事項とする
- 法人向け分析（P3-1）で「FC加盟法人」と「地域販売会社」を区別する場合は、`application_fc_type`（本人の申告。2区分）ではなく `company_brands.relationship_type`（マスタ。5区分）を使う

### 3-6. R3：値の対応（DB確認後に確定）

| `application_fc_type` | 対応する `relationship_type` | 備考 |
|---|---|---|
| `non_fc` | `operator`・`direct`・`group` | |
| `fc` | `franchise`・`sales_company` | |
| NULL | — | 既存行・無所属・レガシー営業（ブランド未選択）。無所属では DB 制約で NULL を強制 |

- 「不明」などの未確定値は設けない（2択で承認済み。選べない場合は説明文で補う）。登録済みブランド＋登録済み法人で判定できない組み合わせは本人の選択で解消する
- `relationship_type` に上記5種以外の値がないことは、migration の CHECK 制約（`operator`・`sales_company`・`group`・`direct`・`franchise`）で保証されている。dev の実データは Q07a で確認する

---

## 4. R4：再所属時の `is_visible`

### 4-1. 確認した事実

| 項目 | 事実 |
|---|---|
| 新規登録時の初期値 | register-profile API は `is_visible` を指定しない。DB の既定値による（Q01 で確認） |
| 本人による公開設定 | ダッシュボードで本人が切り替える。画面上は `status = 'active'` のときだけ切り替えられる（[dashboard/page.tsx:164-176](../../src/app/salesperson/dashboard/page.tsx#L164-L176)）。`is_visible` は `prevent_salesperson_company_change`・`block_status_self_approve` の保護対象外のため、トリガーでは制限されていない。本人の行の UPDATE を許す RLS ポリシーに status の条件があるかは未確認（Q08 で確認） |
| P1-2 の公開意思管理・`display_state` | `display_state` は**口コミ**（`anonymous_reviews`）の表示状態で、営業プロフィールの公開設定ではない。営業プロフィールの公開意思は現状 `is_visible` だけが担っている |
| 判断5で承認した保証 | 無所属では `is_visible = false` を DB 制約で保証する |

### 4-2. 問題

判断5のとおり無所属で `is_visible = false` を強制すると、`is_visible` が「本人の公開意思」と「無所属による強制非公開」の2つの意味を持つ。再所属したときに、本人がもともと公開を望んでいたのか、非公開を望んでいたのかが分からない。

| 再所属時の扱い | 結果 |
|---|---|
| 既定値（true の場合）に戻す | 無所属になる前に本人が非公開にしていた場合、本人の意思に反して公開される可能性がある |
| false のまま | 本人が公開を望んでいても、ダッシュボードで切り替えるまで公開されない。自動公開時の案内（「公開されました」）と食い違う |

### 4-3. 案の比較

| 案 | 内容 | メリット | デメリット |
|---|---|---|---|
| (a) 判断5のとおり強制し、再所属後も false のまま | `is_visible` の CHECK を維持 | 承認済みの保証を変えない | 本人の公開意思が失われる。再所属後の案内の調整が必要 |
| (b) 強制し、再所属時に既定値へ戻す | 同上＋API で戻す | 新規登録と同じ状態になる | 本人の非公開の意思に反して公開される可能性がある。不採用を推奨 |
| **(c) 無所属でも `is_visible` を強制しない（推奨）** | 無所属の非公開は「`affiliation_status` の CHECK（active 禁止）」と「公開ビューの WHERE」で保証し、`is_visible` は本人の公開意思だけを表す | 公開意思の仕組みを重複させない。再所属時に本人の意思がそのまま保たれる | 判断5で承認した保証項目「`is_visible = false`」を外す変更になる |

### 4-4. 推奨と理由

**(c) を推奨する（判断5の保証項目の見直しのため、ユーザー承認が必要）。**

- 公開の条件は `status = 'active' AND is_visible = true`（＋追加予定の `affiliation_status = 'affiliated'`）。無所属は `active` にできないため、`is_visible` の値に関係なく公開されない。`is_visible = false` の強制は公開防止のために必要ではない
- 「既存の本人公開意思管理と重複する仕組みは追加しない」という R4 の条件に合う
- 判断5の他の保証（active 禁止・`is_verified = false`・会社メール確認情報なし・トークン失効・承認による迂回の防止）は変えない

(c) を採用した場合の無所属の整合性制約（`step5-2-spec-decisions.md` §4-3 から `is_visible = false` を除く）:

```sql
CHECK (
  affiliation_status = 'affiliated'
  OR (
        status <> 'active'
    AND is_verified = false
    AND company_id IS NULL AND application_company_name IS NULL
    AND brand_id IS NULL AND application_brand_name IS NULL
    AND application_fc_type IS NULL
    AND application_email IS NULL AND company_email_verified_at IS NULL
  )
)
```

---

## 5. その他の承認済み事項の具体化

### 5-1. R5：QR口コミ画面の会社名

- 無所属にする更新で `company_name` を空にする（NULL か空文字かは Q01 の NOT NULL 制約の有無で決める）
- QR口コミ画面は、取得した会社名が空の場合に会社名の行を表示しない
- `get_salesperson_by_qr_token`・`submit_email_verified_review`（P1-5 で検証済み）は変更しない。QRコード・受付条件は維持し、口コミ投稿の入力項目は追加しない

### 5-2. R6：dev 用の案内

| 項目 | 方式 |
|---|---|
| 判定 | 確認メールの送信処理（`sendCompanyEmailVerification`）が、mock outbox に書き込んだか、Resend で送ったかを返す |
| 応答 | 確認メール送信 API（`/api/salesperson/company-email/send`）は、mock outbox を使った場合だけ応答に `delivery: 'mock'` を含める |
| クライアントの関与 | 送信 API はリクエスト本文を受け取らない（宛先も本人のプロフィールから取得）。クライアントが送信方式や案内を指定する手段はない |
| 本番への影響 | mock outbox は `NODE_ENV = 'development'`・Vercel 以外・`COMPANY_EMAIL_MOCK_OUTBOX` 設定ありの場合だけ使われる（[companyEmailVerification.ts:26-30](../../src/lib/companyEmailVerification.ts#L26-L30)）。本番の応答に `delivery` は含まれず、画面の表示も変わらない |
| 表示 | 登録完了画面とダッシュボードの再送で、`delivery: 'mock'` のときだけ「開発環境のため、実際のメールは送信されていません」と表示する |
| 秘密情報 | 応答・画面・ログに確認リンク・トークンを含めない（現行どおり） |

### 5-3. R7：後続タスクの依存関係

| タスク | 依存するもの | 優先順位への影響 |
|---|---|---|
| P1-12 | P1-10 の本番反映。R1 の所属変更記録（あれば P1-11 を待たずに口コミの所属を判定できる）。P1-2 第二段階（同じ `anonymous_reviews`・投稿 RPC を改修） | R1 を採用すれば P1-12 を先に実施できる。R1 を採用しない場合は、所属履歴を持つ P1-11 が先になる |
| P1-13 | P1-12（口コミ投稿画面の変更が重なる）・P1-6・P2-2（レート制限） | P1-12 と同時か直後に設計する |
| P1-11 | P1-8・P1-9（状態遷移・停止/却下の操作）・R1 の記録 | P1-8・P1-9 の確定後 |
| P3-1 | P1-12（法人・ブランド単位の内部データ）・利用規約/プライバシーポリシー | 最後 |

基本の順序（P1-12 → P1-13 → P1-11 → P3-1）は、R1 の採用を前提に成立する。

### 5-4. 確認で見つかった表示上の差異（記録のみ）

会社メール確認ページの `verified_pending` の案内文は「所属会社の登録ドメインと一致しないため、運営の確認後に公開されます」（[company-email/verify/page.tsx:8](../../src/app/salesperson/company-email/verify/page.tsx#L8)）。STEP3 以降、未登録ブランド・未登録法人では、ドメインが一致しても `verified_pending` になるため、その場合は案内文が実際の理由と異なる。STEP5-2-5（画面改修）で文言を「運営が所属を確認してから公開します」のように理由を限定しない表現にするかどうかは、承認事項とする（§8）。

---

## 6. R8：T-35 の実施手順

### 6-1. 事前確認（Claude が実施済み・2026-12-09 15:00 JST 時点）

| 確認項目 | 結果 |
|---|---|
| 対象テスト営業の一致（mock outbox） | `ie.hitooshi+sales02@gmail.com` 宛の行は1件（3行目・2026-12-09 13:48:00 JST 出力） |
| dev Supabase 接続先 | `.env.development.local` の `NEXT_PUBLIC_SUPABASE_URL` が `iesvkpkvuylkgqxdikbi` |
| localhost への遷移 | 確認リンクは `http://localhost:3000/salesperson/company-email/verify`（トークンは `#` 以降。形式は正常） |
| 処理するサーバー | ポート3000 は `npm run dev` から起動した `next dev`（dev 設定。`.env.development.local` を読む） |
| 確認リンクの有効期限 | 2026-12-10 13:48 JST まで（15:00 時点で残り約22.8時間） |
| 実行前の認証・公開状態 | **未確認**。DB の状態はユーザーが手順1で確認する |

確認リンク・トークンの値は表示・記録していない。

### 6-2. 手順（ユーザー操作）

**手順1：実行前の状態確認（dev SQL Editor・読み取り専用）**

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

**実施してよい条件（すべて満たす場合のみ手順2へ進む。1つでも違えば中止して結果を報告）**

| # | 条件 |
|---|---|
| 1 | T35-A が1行だけ |
| 2 | `status = 'pending'` |
| 3 | `company_email_verified = false`・`is_verified = false` |
| 4 | `domain_matches_company = false`（gmail.com は登録済み法人のドメインではない見込み。true の場合は結果が `published` に変わるため中止） |
| 5 | T35-B に、`created_at` が 2026-12-09 13:48 JST（04:48 UTC）頃の行があり、その行が `used = false`・`invalidated = false`・`not_expired = true`・`token_email_matches_profile = true` |
| 6 | T35-B で、条件5の行以外に未使用・未失効のトークンがない |

実行前の `is_visible` の値を控える。

**手順2：確認リンクを開く**

1. mock outbox ファイル `C:/Users/yuta/AppData/Local/Temp/eraberu-mock-outbox.jsonl` をテキストエディタで開く
2. 3行目（`"to"` が `ie.hitooshi+sales02@gmail.com` の行）の `"url"` の値をコピーする
3. ブラウザのアドレス欄に貼り付け、アドレスが `http://localhost:3000/salesperson/company-email/verify` で始まることを確認してから開く
4. 「会社メールアドレスを確認する」ボタンを1回押す
5. 表示された案内文を控える

確認リンクはチャット・報告・スクリーンショットに含めない。

**手順3：実行後の状態確認**

T35-A・T35-B を再度実行する。

### 6-3. 期待結果

| 項目 | 期待値 |
|---|---|
| 画面の案内 | 「会社メールアドレスを確認しました。所属会社の登録ドメインと一致しないため、運営の確認後に公開されます。」（`verified_pending`） |
| `status` | `pending` のまま |
| `is_verified` | `false` のまま |
| `is_visible` | 実行前と同じ値 |
| `company_email_verified` | `true`（`company_email_verified_at` に手順2の実行時刻が入る） |
| トークン（条件5の行） | `used = true`（`used_at` に実行時刻）・`invalidated = false` |
| ほかの未使用トークン | なし |

### 6-4. 報告していただく内容

T35-A・T35-B の実行前・実行後の結果と、画面の案内文。確認リンクは含めないでください。

### 6-5. 許可範囲

このテスト営業1件の会社メール確認状態の変更（`company_email_verified_at`・`is_verified`・トークンの `used_at`）だけを行う。メールの再送、ほかのテストデータ・既存営業の変更はしない。

---

## 7. dev DB 事前確認 SQL（Q00〜Q14）

一括実行版: [step5-2-2-dev-check.sql](./step5-2-2-dev-check.sql)

- dev SQL Editor（URL に `iesvkpkvuylkgqxdikbi` が含まれること）に全文を貼り付けて1回実行する。1行に1項目の結果が出る（`check_id`・`title`・`result`）
- `result` は JSON 配列。セルの表示が切れる場合は、結果を CSV でダウンロードするか、該当する1項目の SELECT だけを実行する
- すべて SELECT のみ。氏名・メールアドレス・トークンのハッシュ・OTP は出力しない
- P1-10 のテーブルを参照する項目があるため、P1-10 未反映の本番で実行するとエラーになる

| ID | 目的 | 確認する点 | 結果で決まる事項 |
|---|---|---|---|
| Q00 | 接続先の確認 | companies 71・brands 20・company_brands 76 か | dev であることの確認 |
| Q01 | 所属関連列の定義 | `company_name`・`application_email`・`status` の NULL 可否、`is_visible` の既定値、`updated_at` の有無 | R5（会社名を NULL にできるか）・R4・無所属の整合性制約の書き方 |
| Q02 | 重複・類似する既存列 | `affiliation`・`fc` などを含む列が `salesperson_profiles` にないか | 追加する列名の衝突の有無 |
| Q03 | salesperson_profiles の制約 | `status` の CHECK の有無と許可値、既存制約名 | 新しい CHECK 制約の名前・条件 |
| Q04 | トリガーの一覧と有効状態 | `block_company_self_change`・`block_status_self_approve`・`invalidate_tokens_on_affiliation_change`・`sync_salesperson_name_fields` などが有効か | 更新する関数名、記録用トリガーの追加位置 |
| Q05 | 所属情報の欠損 | `no_company_at_all` が 0 か。`both_company`・`both_brand` が 0 か | **R9（未確定区分の要否）** |
| Q06 | status・公開設定・認証状態の組み合わせ | 既存行の状態の分布 | 移行時の影響範囲 |
| Q07a | 関係種別の件数 | 5種以外の値がないか | R3 の対応表 |
| Q07b | FC区分が決まらない組み合わせ | B013×S015 の1組だけか | R2 の必須ラジオの対象 |
| Q08 | RLS ポリシー | 管理者の UPDATE ポリシーの条件、`offers` の INSERT ポリシーが API を経由しない書き込みを許すか | 管理者承認の迂回防止の確認、相談受付の DB 側の条件（P1-9 の範囲か） |
| Q09 | 口コミのある営業 | pending の営業に口コミがあるか | 所属データ喪失リスクの規模（dev） |
| Q10 | 確認トークンの残存 | 未使用・期限内のトークンの件数 | 移行時に失効させる対象の有無 |
| Q11 | STEP5-2 のテストデータ | 1行だけか。`reviews`・`unlocks`・`offers` が 0 か | STEP5-4 の削除対象 |
| Q12 | ブランド別の関係種別 | §3-2 の集計（migration ファイルから集計）と一致するか。`business_model` との対応 | R2 の判定表 |
| Q13 | salesperson_profiles を参照する外部キー | `anonymous_reviews` などの `ON DELETE` の動作 | R1 の保存期間（L-1） |
| Q14 | public スキーマの既定権限 | 新規テーブルに anon・authenticated へ自動付与される権限 | R1 の REVOKE の範囲 |

Q05・Q06・Q09・Q10 の件数には、Q11 のテストデータが含まれる。

---

## 8. DB確認後に必要となる最終判断

| # | 判断 | 判断材料 |
|---|---|---|
| 1 | R9：所属状態の未確定区分を設けるか | Q05 の `no_company_at_all` |
| 2 | 無所属時の `company_name` の値（NULL か空文字か） | Q01 |
| 3 | R4：`is_visible` の扱い（推奨 (c)：無所属でも強制しない。判断5の保証項目の見直し） | Q01（既定値）・§4 |
| 4 | R2：組み合わせ単位の自動判定（§3-4）と法人一覧のグループ表示の採用 | Q07b・Q12 |
| 5 | R2：本人が選ぶ場合のラジオの説明文（§3-5） | — |
| 6 | R3：値の対応の確定 | Q07a |
| 7 | R1：保存期間（L-1） | Q13 |
| 8 | R1：会社メールドメインの保存（L-2） | — |
| 9 | R1：本番の記録開始時点の扱い（L-3） | — |
| 10 | 追加する CHECK 制約・列の名前 | Q02・Q03 |
| 11 | 相談受付の DB 側の条件を P1-10 で扱うか（P1-9 へ回すか） | Q08 |
| 12 | `verified_pending` の案内文の修正を STEP5-2-5 に含めるか（§5-4） | — |

---

## 9. 記録の更新

| ファイル | 更新内容 |
|---|---|
| 本書 | 新規 |
| [step5-2-2-dev-check.sql](./step5-2-2-dev-check.sql) | 新規（dev 確認用の読み取り専用 SQL・一括実行版） |
| [step5-2-spec-decisions.md](./step5-2-spec-decisions.md) | §9 に R1〜R9 の回答状況を追記 |
| [step5-test-plan.md](./step5-test-plan.md) | T-35 の手順への参照を追記 |
| [TODO.md](../../TODO.md) | STEP5-2-2 の状況を更新 |
| [docs/backlog/affiliation-and-review-followups.md](../backlog/affiliation-and-review-followups.md) | P1-12 と R1 の依存関係を追記 |
| memory `project_p1_10_affiliation_scope.md` | R1〜R9 の状況と R2 の判定方式の発見を追記 |

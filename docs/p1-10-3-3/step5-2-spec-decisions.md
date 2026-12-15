# P1-10-3-3 STEP5-2 追加仕様・開発範囲の確定記録

**作成日**: 2026-12-09
**工程**: P1-10-3-3 STEP5-2-1（STEP5-2 ブラウザ検証の指摘対応・仕様整理）
**前提資料**: [step5-2-investigation-report.md](./step5-2-investigation-report.md)（調査）・[step5-2-decision-items.md](./step5-2-decision-items.md)（承認必要事項の提示）
**性質**: 仕様整理・記録のみ。アプリケーションコード・DB・テストデータは変更していない。

本書は、2026-12-09 のユーザー回答で確定した事項を記録する。step5-2-decision-items.md の推奨と異なる決定（判断5・判断6）は本書を正とする。

---

## 1. STEP5-2 ブラウザ検証の指摘事項

| ID | 指摘 | 分類 |
|---|---|---|
| A | 未登録ブランド選択時にFC区分の入力欄が表示されない | 仕様追加 |
| B | 住宅ブランドと所属法人の違いが分かりにくい | 表示改善 |
| C | 会社メールアドレスの @ より前の入力欄が小さい | 表示改善 |
| D | 現在住宅会社に所属していない元営業が登録できない | 仕様追加 |
| E | 会社メール確認のメールが届かない | dev環境の仕様どおり（mock outbox への出力を確認済み）。案内表示を改善 |

STEP5-2 のブラウザ検証は T-01 の途中で中断している。指摘対応の実装後に、更新したテスト計画書で再開する。

---

## 2. 承認済み事項

| # | 判断事項 | 決定 |
|---|---|---|
| 1 | 未登録ブランドの法人選択 | **承認**。法人の絞り込み入力とプルダウンで選択し、一覧にない法人は直接入力する。未登録ブランドでもFC区分を入力する。未確認のブランドと法人の関係を正式マスタ（`brands`・`company_brands`）へ自動登録しない |
| 2 | FC区分のDB保存 | **方針承認**。`application_fc_type` 列の追加を基本とする。FC区分の変更を所属変更の検知と会社メール確認状態のリセットの対象に含める |
| 3 | 無所属対応の範囲 | **承認**。今回は新規登録時の無所属、pending 営業の所属変更、無所属から所属ありへの変更、無所属営業の不正公開防止。公開中営業の退職・転職・再所属、所属履歴管理、公開停止・再公開の手続きは後続（P1-11） |
| 4 | 所属状態の管理 | **承認**。`affiliation_status` 列を追加し、所属ありと無所属を明確に区別する。未確定状態の要否は dev DB の確認結果を受けて確定する。既存の NULL 値を無所属と自動判定しない |
| 5 | 無所属営業の status | **pending 固定案は不採用**。所属状態と運営管理状態（`status`）を独立させる。無所属でも `pending`・`admin_hidden`・`suspended`・`rejected` を許容し、`active` は禁止する（§4） |
| 6 | 過去の口コミと所属情報 | 口コミは営業個人の評価資産として保持する。口コミテーブルへの所属情報の追加、口コミ投稿画面の変更、所属履歴管理は P1-10 から分離し、後続（P1-12）へ移管する |
| 7 | 再所属時の公開ルール | **承認**。新規登録と同じ企業認証・公開条件の判定を適用する。`suspended`・`rejected` の営業を自動で公開可能な状態にしない。公開中営業の退職・転職の実装は後続（P1-11） |
| 8 | dev環境の会社メール確認 | **承認**。dev では mock outbox の確認リンクを使う。`ie.hitooshi+sales02@gmail.com` 宛の出力を確認済みとし、送信不具合として扱わない。確認リンクによる認証完了は未検証のため別途検証する。dev で実メールを送っていないことが分かる案内表示を検討する（本番の案内・送信処理には影響させない） |
| 画面 | 所属状況の入力方法 | **B案を採用**。所属状況を独立した項目にし、住宅ブランドの選択肢に無所属を混在させない |

---

## 3. 営業登録画面の追加仕様

### A：未登録ブランドのFC区分

- 未登録ブランドでもFC区分を表示する
- 2択のラジオボタンを基本とし、選択を必須とする
- 未登録ブランドと法人の関係を推測で確定しない（申告値として保存するだけで、`company_brands` には登録しない）

### B：項目名と補足説明

| 項目 | 項目名 | 補足説明 |
|---|---|---|
| ブランド | 勤務先の住宅ブランド | お客様に住宅を販売する際に使用しているブランド名 |
| 法人 | 勤務先の正式な会社名（法人名） | 雇用契約書や給与明細などに記載されている会社名 |

入力分岐・バリデーションは変更しない。

### C：会社メールアドレスの入力幅

- @ より前のアカウント名の入力欄を拡大する
- PC ではアカウント名とドメインの入力幅を同程度にする。スマートフォンでは縦並びも検討する
- 既存のドメイン入力の4パターン（自由入力・承認済み1件・承認済み1件の変更入力・複数件のプルダウン）すべてに対応する

### D：所属状況の独立項目

選択肢:
- 現在、住宅会社に所属している
- 現在は無所属（退職・転職活動中など）

| 項目 | 所属あり | 無所属 |
|---|---|---|
| 住宅ブランド | 入力する | 不要（非表示） |
| FC区分 | 入力する | 不要（非表示） |
| 所属法人 | 入力する | 不要（非表示） |
| 会社メールアドレス | 入力・確認する | 確認の対象外（非表示） |
| プロフィール | 登録可 | 登録可 |
| QR口コミの収集 | 可 | 可（`suspended`・`rejected` の受付停止は維持） |
| 既存の口コミ | 保持 | 保持 |
| 施主向けの一般公開 | 条件を満たせば可 | 不可 |
| 施主からの相談受付 | 公開中なら可（現在は停止中） | 不可 |

所属状況を切り替えた場合、住宅ブランド・FC区分・所属法人・会社メールの入力値をリセットする（既存の「上流の変更で下流をリセットする」方式に合わせる）。保存時の認証状態の整合は §4・§5 による。

### E：dev環境の認証メール案内

- mock outbox を使った場合だけ、実際のメールは送信されていないことを画面に明示する
- 判定はサーバー側で行う（例: 確認メール送信 API が mock outbox を使った場合だけ応答に送信方法の区分を含める）。本番では mock outbox が使われないため、本番の表示は変わらない
- 確認リンク・トークンなどの秘密情報を画面・応答・ログに出さない

---

## 4. 無所属営業の認証・公開制御（判断5の具体化）

### 4-1. 保証すること

無所属（`affiliation_status = 'unaffiliated'`）の営業について、常に次を満たす。

| # | 保証 |
|---|---|
| 1 | `status` は `active` にならない（`pending`・`admin_hidden`・`suspended`・`rejected` は可） |
| 2 | `is_verified = false` |
| 3 | ~~`is_visible = false`~~ **廃止（2026-12-09 R4 案(c)）**。`is_visible` は本人の公開意思として強制変更しない。無所属は公開ビューの WHERE と保証1で非公開になる（[step5-2-2-final-design.md](./step5-2-2-final-design.md) §1・§3-3） |
| 4 | 会社メール確認の情報を残さない（`application_email`・`company_email_verified_at` が NULL） |
| 5 | 所属の申請情報を残さない（`brand_id`・`application_brand_name`・`company_id`・`application_company_name`・`application_fc_type` が NULL） |
| 6 | 発行済みの会社メール確認トークンは失効している |
| 7 | 管理者の承認操作（`pending → active`・`admin_hidden → active`）でも公開されない |

### 4-2. 責務の分担

| 層 | 責務 | 対応する保証 |
|---|---|---|
| DB制約（CHECK） | 無所属の行で 1〜5 を常に満たすことを保証する。service_role・postgres を含むすべての更新経路に効く | 1〜5・7 |
| トリガー `invalidate_tokens_on_affiliation_change` | 判定列に `affiliation_status`・`application_fc_type` を追加。所属状態の変更時に未使用トークンを同じトランザクションで失効させる | 6 |
| トリガー `prevent_salesperson_company_change` | 保護列に `affiliation_status`・`application_fc_type` を追加。営業本人と、ブラウザから操作する管理者（authenticated）が所属状態を直接変更できないようにする | 7 |
| `confirm_company_email` | 自動判定に `affiliation_status = 'affiliated'` を追加（防御的。無所属は会社メールが NULL のため、現行でも `invalid` になる） | 1・7 |
| 公開ビュー `safe_salesperson_profiles` | WHERE 句に `affiliation_status = 'affiliated'` を追加（列は追加しない）。制約が将来外れた場合の防御 | 公開防止 |
| register-profile API | 所属状況の受け取り。無所属のリクエストに所属項目が含まれていれば 400。無所属にする UPDATE で所属項目・確認状態を NULL にし、`is_verified = false` を設定する（`is_visible` は変更しない。2026-12-09 R4 で訂正）。更新は従来どおり `pending` の行に限る | 2〜5 |
| 確認メール送信 API | 変更不要。無所属は会社メールが NULL のため `issue_company_email_verification` が `no_email` を返す | 6 |
| 登録画面 | 無所属の場合は確認メール送信を呼ばない。無所属用の完了案内を表示する | — |
| 管理画面 | 無所属を別の分類で表示し、承認・再公開ボタンを出さない。DB制約で拒否された場合のエラー表示 | 7（最終的な防止はDB制約） |
| ダッシュボード | 無所属の案内表示（公開されないこと・口コミは受け付けること） | — |
| QR口コミ RPC | 変更不要。既存の受付条件 `status IN ('pending','active','admin_hidden')` で、無所属でも `pending`・`admin_hidden` なら受け付け、`suspended`・`rejected` は受け付けない | 口コミ継続 |
| 相談受付 API | 変更不要。公開ビューで営業の公開状態を確認しているため、無所属は相談を受け付けない（現在は `OFFERS_PAUSED` で停止中） | 相談不可 |

### 4-3. DB制約の案（列名・値は §7 の確認後に確定）

> **2026-12-09 置き換え**: 本節の案は [step5-2-2-final-design.md](./step5-2-2-final-design.md) §3-3 に置き換えた。変更点: `is_visible = false` を削除（R4 案(c)）、NULL による迂回を防ぐ書き方（`status IS DISTINCT FROM 'active'`・`is_verified IS FALSE`）に変更、`company_name` の NOT NULL を外して所属状態に応じた CHECK 制約を追加。以下は経緯として残す。

```sql
-- 所属状態
affiliation_status text NOT NULL DEFAULT 'affiliated'
  CHECK (affiliation_status IN ('affiliated', 'unaffiliated'))

-- 無所属の整合性
CHECK (
  affiliation_status = 'affiliated'
  OR (
        status <> 'active'
    AND is_verified = false
    AND is_visible = false
    AND company_id IS NULL
    AND application_company_name IS NULL
    AND brand_id IS NULL
    AND application_brand_name IS NULL
    AND application_fc_type IS NULL
    AND application_email IS NULL
    AND company_email_verified_at IS NULL
  )
)
```

- `company_name` の扱い（NULL か空文字か）は NOT NULL 制約の有無で決める（§7）
- 所属あり（`affiliated`）の行には新しい制約を課さない。既存のレガシー営業（ブランド未設定など）に影響させないため。新規登録時の必須チェックは従来どおり API で行う

### 4-4. 管理者承認による迂回の防止

- 管理画面の承認は、ブラウザから `status` を直接更新する方式（`pending → active`・`admin_hidden → active`）。DB制約により、無所属の行ではこの更新が拒否される
- 管理者も authenticated で操作するため、所属状態・所属項目の変更は `prevent_salesperson_company_change` で拒否される。管理者が所属を書き換えて公開する経路は作らない
- 承認しても `is_verified` を `true` にしない既存方針（[salesperson-verification-and-publishing.md](../salesperson-verification-and-publishing.md) §1-4）は維持する

---

## 5. FC区分（application_fc_type）の定義（判断2の具体化）

### 5-1. 既存の列との関係

| 既存の列 | 意味 | `application_fc_type` との違い |
|---|---|---|
| `brands.business_model` | ブランドの事業形態（マスタ） | ブランド単位の事実。営業個人の所属形態ではない |
| `company_brands.relationship_type` | 法人とブランドの関係（マスタ。`operator`・`direct`・`group`・`franchise`・`sales_company`） | 登録済みブランドと登録済み法人の組み合わせにだけ存在する。未登録の組み合わせでは使えない |
| （新規）`salesperson_profiles.application_fc_type` | 営業本人が申告した所属形態 | 未登録ブランド・未登録法人を含むすべての組み合わせで記録できる |

`salesperson_profiles` に同じ意味の列は現時点でない（migration の範囲で確認。§7 の SQL で dev の実際の列を確認する）。

### 5-2. 値の案

| 値 | 意味 | 対応する `relationship_type` |
|---|---|---|
| `non_fc` | ブランド運営会社・直営・グループ会社 | `operator`・`direct`・`group` |
| `fc` | FC加盟店・地域販売会社 | `franchise`・`sales_company` |
| NULL | 申告なし（既存行・無所属） | — |

- `relationship_type` の値 `direct` との混同を避けるため、値は `non_fc` / `fc` とする（承認が必要。§9）
- 対応表は現行の画面の定数（`FC_RELATIONSHIP_TYPES`・`NON_FC_RELATIONSHIP_TYPES`）と同じ。dev の `company_brands` にほかの値がないことを §7 の SQL で確認する

### 5-3. 保存・検証のルール

| 条件 | 扱い |
|---|---|
| 新規登録・所属あり | 必須 |
| 新規登録・無所属 | NULL（DB制約で強制） |
| 既存行 | NULL のまま。`company_brands` から推定して補完しない |
| レガシー営業（ブランド未設定）の登録再開 | ブランドを選択した場合は必須。選択しない場合はリクエストから省略し、既存値（NULL）を維持（ブランドの省略と同じ方式） |
| 登録済みブランド＋登録済み法人 | 申告値と `company_brands.relationship_type` が矛盾すれば 400（例: 申告 `fc` だが関係は `operator` だけ） |
| 未登録ブランド、または未登録法人 | 申告値をそのまま保存（照合できないため、管理者確認の材料とする） |
| 自動所属認証 | 判定には使わない（ブランドと法人の関係・ドメイン一致で判定する現行方式を維持） |

### 5-4. 所属変更の検知・競合防止への影響

| 対象 | 現行（STEP3-3） | 変更後 |
|---|---|---|
| 変更検知の対象 | 5項目（会社メール・法人ID・ブランドID・未登録法人名・未登録ブランド名） | 7項目（＋`application_fc_type`・`affiliation_status`） |
| 変更時のリセット | `company_email_verified_at = NULL`・`is_verified = false` を同じ UPDATE で設定 | 同じ |
| 条件付き UPDATE（競合防止） | WHERE 句に取得時の5項目 | WHERE 句に取得時の7項目（NULL は `.is()`、値は `.eq()`） |
| `invalidate_tokens_on_affiliation_change` | 5列 | 7列 |
| `prevent_salesperson_company_change` | 所属列・会社名・会社メール・確認日時・ユーザーID | ＋`affiliation_status`・`application_fc_type` |
| 省略と明示的な NULL の区別 | ブランド2項目に適用 | `application_fc_type`・`affiliation_status` にも適用（省略時は既存値を維持） |

---

## 6. 口コミの所属データが失われるリスク

### 6-1. 現行データで確認できる範囲

| データ | 現状 |
|---|---|
| `anonymous_reviews` | 営業ID・QRトークン・評価・本文・フェーズ・投稿日時などを持つ。投稿時点の法人・ブランドは記録していない |
| `salesperson_profiles` | 現在の所属（法人・会社メール）だけを持つ。変更前の値・変更日時の履歴はない（`updated_at` 列の有無は未確認。§7 の SQL で確認） |
| 本番のブランド情報 | P1-10 は本番未反映のため、本番の営業にはブランド列自体がない。本番反映後も既存営業は `brand_id = NULL` |

所属を一度も変更していない営業であれば、「口コミの投稿時点の法人 ≒ 現在の法人」と推定できる。ただし「一度も変更していない」ことを証明する記録はない。

### 6-2. 復元できなくなる情報

| 情報 | 失われる契機 |
|---|---|
| 変更前の所属（法人・ブランド・未登録名） | pending 営業が登録画面で所属を変更したとき（本番の現行コードでも可能）。P1-10 で、ブランド・FC区分の変更と、無所属への切替（所属項目をすべて NULL にする）が加わる |
| 所属を変更した日時 | 同上。どの口コミが変更前に投稿されたか判断できなくなる |
| 接客時点の所属 | 現在も記録していない。後続の口コミ投稿時の入力（P1-12）でしか得られない |

公開中（`active`）の営業は、登録画面がダッシュボードへ転送し、DBトリガーが所属の本人変更を拒否するため、現状は所属が変わらない。管理者が SQL で直接変更した場合は失われる。

### 6-3. 実営業テスト・口コミ収集への影響

- P1-5（2026-12-07）以降、本番で pending 営業も QR 口コミを受け付けている。pending 営業が口コミを集めたあとに所属を変更すると、それまでの口コミの所属を推定する根拠が失われる
- 本番で「口コミのある pending 営業」が何件あるかは未確認（本番にはアクセスしていない）。dev の件数は §7 の Q9 で確認できる。本番での確認は、実行するかどうかをユーザーが判断する

### 6-4. 後続タスクの実施時期の推奨

| タスク | 推奨時期 |
|---|---|
| P1-12 口コミデータ基盤強化 | P1-10 の本番反映の直後。少なくとも有料開示の再開（`UNLOCK_PAUSED` 解除）と一般公開の前 |
| P1-11 退職・転職・所属履歴管理 | 一般公開の前。公開中営業から退職・転職の申し出があった時点で優先度を上げる |

### 6-5. P1-10 内で先行対応が必要な情報

**判断**: P1-10 自体が所属を上書きする経路を増やす（ブランド・FC区分の変更、無所属への切替）。そのため、**変更前の所属を残す最小限の記録**を P1-10 で先行することを推奨する。口コミテーブル・口コミ画面・表示には手を入れない。

**最小限の変更案**（承認前は実装しない）:

| 項目 | 内容 |
|---|---|
| テーブル | `salesperson_affiliation_log`（追記専用） |
| 記録する内容 | 営業ID（外部キーにしないスナップショット）・記録日時・記録元のDBロール・変更前と変更後の7項目（所属状態・ブランドID・未登録ブランド名・法人ID・未登録法人名・会社名・FC区分）・会社メールの**ドメインのみ**（アドレス全体は保存しない）・`status`・`company_email_verified_at` の有無 |
| 記録の契機 | `salesperson_profiles` の INSERT と、所属7項目のいずれかが変わる UPDATE（AFTER トリガー） |
| 初期値 | migration の適用時点の既存行を1回だけ記録する（本番反映時の基準点になる） |
| 権限 | RLS 有効・ポリシーなし。anon・authenticated の権限をすべて剥奪。参照は postgres（SQL Editor）のみ。API・画面は作らない |
| 後続での利用 | P1-12 で、口コミの投稿日時とこの記録を照合し、根拠を付けて所属を補完する。P1-11 の所属履歴管理の土台にする |

**代替案**:

| 案 | 内容 | 評価 |
|---|---|---|
| 先行対応なし | 件数が少ないうちは運用で注意する | 上書き経路が増えるのに記録が残らない。推奨しない |
| 口コミのある pending 営業の所属変更を API で禁止 | 変更自体を止める | 承認済みの「pending 営業の所属変更」と矛盾する |
| 口コミテーブルに所属を記録 | 投稿時点の所属を口コミに持たせる | 判断6で P1-12 へ移管済み |

---

## 7. dev DB の事前確認（読み取り専用 SQL）

dev Supabase（`iesvkpkvuylkgqxdikbi`）の SQL Editor で実行する。個人情報（氏名・メールアドレス）と認証の秘密情報（トークンのハッシュ・OTP）は出力しない。Q11 だけはテストデータの特定のためにメールアドレスで絞り込むが、出力にはメールアドレスを含めない。

```sql
-- Q1. 所属関連列の型・NULL 可否・既定値
SELECT column_name, data_type, is_nullable, column_default
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name = 'salesperson_profiles'
  AND column_name IN (
    'status', 'is_visible', 'is_verified',
    'company_id', 'company_name', 'application_company_name',
    'application_email', 'company_email_verified_at',
    'brand_id', 'application_brand_name',
    'qr_token', 'created_at', 'updated_at'
  )
ORDER BY column_name;
```

```sql
-- Q2. 追加予定の列と重複・類似する既存列がないか
SELECT table_name, column_name, data_type
FROM information_schema.columns
WHERE table_schema = 'public'
  AND (
       column_name ILIKE '%affiliat%'
    OR column_name ILIKE '%fc%'
    OR column_name ILIKE '%franchise%'
    OR column_name ILIKE '%relationship%'
    OR column_name ILIKE '%business_model%'
  )
ORDER BY table_name, column_name;
```

```sql
-- Q3. salesperson_profiles の制約（CHECK・外部キー・一意制約など）
SELECT conname, contype, pg_get_constraintdef(oid) AS definition
FROM pg_constraint
WHERE conrelid = 'public.salesperson_profiles'::regclass
ORDER BY contype, conname;
```

```sql
-- Q4. salesperson_profiles のトリガーと有効状態
SELECT t.tgname,
       CASE t.tgenabled WHEN 'O' THEN 'enabled' WHEN 'D' THEN 'disabled' ELSE t.tgenabled::text END AS state,
       p.proname AS function_name,
       pg_get_triggerdef(t.oid) AS definition
FROM pg_trigger t
JOIN pg_proc p ON p.oid = t.tgfoid
WHERE t.tgrelid = 'public.salesperson_profiles'::regclass
  AND NOT t.tgisinternal
ORDER BY t.tgname;
```

```sql
-- Q5. 既存営業の所属情報の欠損（status 別の件数）
SELECT status,
       count(*) AS total,
       count(*) FILTER (WHERE company_id IS NULL AND application_company_name IS NULL)                                 AS no_company_ref,
       count(*) FILTER (WHERE company_id IS NULL AND application_company_name IS NULL AND coalesce(company_name, '') = '') AS no_company_at_all,
       count(*) FILTER (WHERE company_id IS NOT NULL AND application_company_name IS NOT NULL)                         AS both_company,
       count(*) FILTER (WHERE coalesce(application_email, '') = '')                                                    AS no_company_email,
       count(*) FILTER (WHERE brand_id IS NULL AND application_brand_name IS NULL)                                     AS no_brand,
       count(*) FILTER (WHERE brand_id IS NOT NULL AND application_brand_name IS NOT NULL)                             AS both_brand
FROM public.salesperson_profiles
GROUP BY status
ORDER BY status;
```

```sql
-- Q6. status・公開設定・認証状態の組み合わせ別の件数
SELECT status,
       is_visible,
       is_verified,
       (company_email_verified_at IS NOT NULL) AS company_email_verified,
       count(*)
FROM public.salesperson_profiles
GROUP BY 1, 2, 3, 4
ORDER BY 1, 2, 3, 4;
```

```sql
-- Q7. company_brands の関係種別と、FC・非FCの両方を持つ組み合わせの件数
SELECT relationship_type, count(*)
FROM public.company_brands
GROUP BY relationship_type
ORDER BY relationship_type;

SELECT count(*) AS mixed_pairs
FROM (
  SELECT company_id, brand_id
  FROM public.company_brands
  GROUP BY company_id, brand_id
  HAVING bool_or(relationship_type IN ('franchise', 'sales_company'))
     AND bool_or(relationship_type IN ('operator', 'direct', 'group'))
) x;
```

```sql
-- Q8. 管理者承認・相談受付に関わる RLS ポリシー
SELECT tablename, policyname, cmd, roles, qual, with_check
FROM pg_policies
WHERE schemaname = 'public'
  AND tablename IN ('salesperson_profiles', 'offers')
ORDER BY tablename, policyname;
```

```sql
-- Q9. 口コミのある営業の件数（status 別）。所属データ喪失リスクの規模の確認
SELECT sp.status,
       count(DISTINCT sp.id) AS salespersons_with_reviews,
       count(r.id)           AS reviews
FROM public.salesperson_profiles sp
JOIN public.anonymous_reviews r ON r.salesperson_id = sp.id
GROUP BY sp.status
ORDER BY sp.status;
```

```sql
-- Q10. 会社メール確認トークンの残存状況（status 別の件数のみ）
SELECT sp.status,
       count(*) AS total_tokens,
       count(*) FILTER (WHERE v.used_at IS NULL AND v.invalidated_at IS NULL AND v.expires_at > now()) AS live_tokens
FROM public.company_email_verifications v
JOIN public.salesperson_profiles sp ON sp.id = v.salesperson_id
GROUP BY sp.status
ORDER BY sp.status;
```

```sql
-- Q11. STEP5-2 で作成したテストデータの特定（§8 のクリーンアップ計画用。出力にメールアドレスを含めない）
SELECT sp.id,
       sp.user_id,
       sp.created_at,
       sp.status,
       sp.is_visible,
       sp.is_verified,
       (sp.company_email_verified_at IS NOT NULL) AS company_email_verified,
       (sp.brand_id IS NOT NULL)                  AS has_brand_id,
       (sp.application_brand_name IS NOT NULL)    AS has_app_brand_name,
       (sp.company_id IS NOT NULL)                AS has_company_id,
       (sp.application_company_name IS NOT NULL)  AS has_app_company_name,
       (SELECT count(*) FROM public.company_email_verifications v WHERE v.salesperson_id = sp.id) AS tokens,
       (SELECT count(*) FROM public.anonymous_reviews r          WHERE r.salesperson_id = sp.id) AS reviews,
       (SELECT count(*) FROM public.unlocked_profiles u          WHERE u.agent_id = sp.id)       AS unlocks,
       (SELECT count(*) FROM public.offers o                     WHERE o.salesperson_id = sp.id) AS offers
FROM public.salesperson_profiles sp
WHERE lower(trim(sp.application_email)) = 'ie.hitooshi+sales02@gmail.com';
```

Q5・Q6・Q9・Q10 の件数には、Q11 のテストデータ（1件の見込み）が含まれる。

### 7-1. 移行方針（確認結果を受けて確定）

| 列 | 移行方針 |
|---|---|
| `affiliation_status` | `ADD COLUMN ... NOT NULL DEFAULT 'affiliated'`。既存行は DEFAULT で所属ありになる。既存行の値を個別に推定・書き換えない。Q5 で所属情報がまったくない行（`no_company_at_all`）が見つかった場合は、その扱い（所属ありのまま管理者が個別確認するか、未確定値を設けるか）を改めて判断する |
| `application_fc_type` | `ADD COLUMN ... NULL`。既存行は NULL（申告なし）。`company_brands` からの推定による補完はしない |
| 無所属の整合性制約 | 既存行はすべて `affiliated` になるため、追加時に既存データで違反は起きない |
| 公開ビュー | WHERE 句の追加だけで、列は変えない（`CREATE OR REPLACE VIEW` で列順・型を維持） |
| 本番 | P1-10-5 の準備時に、同じ確認 SQL（Q11 を除く）を本番で実行するかどうかをユーザーが判断する |

---

## 8. テストデータの整理計画（STEP5-4 に追加。今回は削除しない）

> **2026-12-09 訂正**: Q11 で対象営業の口コミが1件あることが判明し、Q13 で `anonymous_reviews` が営業プロフィールの削除で連鎖削除（`ON DELETE CASCADE`）されることが確認された。本節の「口コミ 0件」「2026-12-09 作成」の前提は**誤り・未照合**として扱う。削除対象とする条件は [step5-2-2-final-design.md](./step5-2-2-final-design.md) §11 を正とする（営業IDの一致・口コミの作成経緯の確認・ユーザーによる検証用データであることの確認。確認できない場合は削除対象から除外）。下の 8-3 の SQL は口コミがあると 0件になるため、そのままでは使わない。

### 8-1. 対象

| 対象 | 特定方法 |
|---|---|
| 営業プロフィール | Q11 で `application_email` が `ie.hitooshi+sales02@gmail.com` の行。2026-12-09 の作成で、`status = 'pending'` の見込み |
| 会社メール確認トークン | 上記の営業IDに紐づく `company_email_verifications`（外部キーが `ON DELETE CASCADE` のため、営業プロフィールの削除で同時に削除される） |
| Supabase Auth のユーザー | Q11 の `user_id`。ログイン用メールは会社メールと異なる可能性があるため、`user_id` で特定する |
| mock outbox の該当行 | ローカルファイル。営業プロフィールの削除でトークンは無効になる。行を残してよいが、確認リンクを含むため共有しない |

### 8-2. 削除前の確認条件（すべて満たす場合のみ削除する）

- Q11 の結果が1行だけである
- `created_at` が 2026-12-09（STEP5-2 の検証日）である
- `reviews`・`unlocks`・`offers` がすべて 0 である
- STEP5-2 の確認リンクによる認証完了の検証（T-35）を実施する場合は、その完了後に削除する

### 8-3. 削除の手順案（STEP5-4 で実施。ユーザーが dev で実行）

```sql
-- 対象IDを Q11 で確認した値に置き換えて実行する。条件に合わない場合は 0 件となる
DELETE FROM public.salesperson_profiles sp
WHERE sp.id = '<Q11 の id>'
  AND sp.status = 'pending'
  AND NOT EXISTS (SELECT 1 FROM public.anonymous_reviews r WHERE r.salesperson_id = sp.id)
  AND NOT EXISTS (SELECT 1 FROM public.unlocked_profiles u WHERE u.agent_id = sp.id)
  AND NOT EXISTS (SELECT 1 FROM public.offers o WHERE o.salesperson_id = sp.id);
```

その後、Supabase Dashboard の Authentication > Users で Q11 の `user_id` のユーザーを削除する。

既存の営業7件・既存の口コミは対象に含めない。メールアドレスの部分一致（LIKE）による一括削除は行わない。

---

## 9. ユーザー承認が必要な残存事項

> **2026-12-09 回答状況**（詳細は [step5-2-2-db-check-and-approvals.md](./step5-2-2-db-check-and-approvals.md)）: R1 条件付き承認（最小限の記録）・R2 修正指示（固定ブランドは自動判定。ただしデータ確認の結果、ブランド単位の判定は成立せず、組み合わせ単位の判定を再提案）・R3 承認（`non_fc`/`fc`）・R4 保留（無所属でも `is_visible` を強制しない案を再提案）・R5 承認・R6 承認・R7 承認・R8 承認（T-35 のみ）・R9 保留（Q05 の結果待ち）
>
> **2026-12-09 最終整理**（[step5-2-2-final-design.md](./step5-2-2-final-design.md) §1）: R1 承認（`salesperson_affiliation_log`）・R2 承認（組み合わせ単位の判定）・R3 承認・R4 案(c)（`is_visible` を強制しない）・R5〜R8 維持・R9 2区分（未確定区分なし。既存7名は `affiliated`）

| # | 事項 | 推奨 |
|---|---|---|
| R1 | 所属変更の記録（`salesperson_affiliation_log`）を P1-10 で先行するか（§6-5） | 先行する（記録のみ・API・画面なし） |
| R2 | FC区分の入力方法を、登録済みブランドでもラジオボタン（選択必須）に統一するか | 統一する。現行のチェックボックスは「未操作」と「非FC」を区別できず、申告値として保存すると誤った申告が残る |
| R3 | `application_fc_type` の値を `non_fc` / `fc` とするか（§5-2） | `non_fc` / `fc` |
| R4 | 無所属から所属ありに戻したときの `is_visible` の値 | 新規登録時の既定値（Q1 で確認）に戻す。戻さないと、承認後も本人が切り替えるまで公開されない |
| R5 | QR口コミ画面で無所属営業の会社名をどう表示するか | 会社名の行を表示しない（文言の追加なし）。口コミ投稿画面の新仕様（P1-12・P1-13）には含めず、空欄を出さないための最小限の変更とする |
| R6 | dev の案内表示の判定方法（§3-E） | 確認メール送信 API が、mock outbox を使った場合だけ応答に送信方法の区分を含める。トークン・リンクは含めない |
| R7 | 後続タスクの番号（§10） | P1-11・P1-12・P1-13・P3-1 |
| R8 | `ie.hitooshi+sales02@gmail.com` の確認リンクで認証完了を検証するか（T-35） | リンクの有効期限（2026-12-10 13:48 JST 頃）内に検証するならテストデータの変更として承認が必要。期限を過ぎた場合は、新しいテストアカウントで実施する |
| R9 | 未確定状態の要否（判断4） | §7 の Q5 の結果を受けて判断する |

---

## 10. 後続タスクへの移管

詳細は [docs/backlog/affiliation-and-review-followups.md](../backlog/affiliation-and-review-followups.md) に記録した。

### 10-1. タスク番号案

既存の記録との重複を確認した結果:
- `P1-1`〜`P1-10` は [TODO.md](../../TODO.md) で使用済み。`P1-11` 以降は未使用
- `P2-1`〜`P2-6` は [p0-security-plan.md](../p0-security-plan.md) で使用済み（CHECK制約・レート制限・監査ログ等）
- `P3-x` は未使用

| 番号案 | タスク | 区分 |
|---|---|---|
| **P1-11** | 営業の退職・転職・所属履歴管理（後続タスクA） | 一般公開前 |
| **P1-12** | 口コミデータ基盤強化（後続タスクB） | 一般公開前 |
| **P1-13** | 口コミ投稿の信頼性・不正投稿対策（後続タスクC） | 一般公開前 |
| **P3-1** | 法人向けデータ事業（後続タスクD） | 一般公開後・事業拡張 |

### 10-2. 優先順位案

| 順位 | タスク | 理由 |
|---|---|---|
| 1 | P1-12 | 口コミは実営業テストで増え続けており、投稿時点のブランド・法人は後から復元できない。有料開示の再開前に必要 |
| 2 | P1-13 | 一般公開前の口コミの信頼性確保。P1-6（口コミ認証省略項目の最終確認）・P2-2（投稿レート制限）と合わせて設計する。口コミ投稿画面の変更が P1-12 と重なるため、P1-12 の直後か同時に設計する |
| 3 | P1-11 | 現在は公開中営業の所属変更の経路がなく、退職の申し出は運営が個別に対応する。P1-9（状態遷移の整理）・P1-8（停止・却下の操作）の確定が前提になる |
| 4 | P3-1 | 一般公開後、データの蓄積と、利用規約・プライバシーポリシーの整備の後 |

関連する既存タスク: P1-2 第二段階（口コミモデレーションの3軸設計。未適用ドラフト）は `anonymous_reviews` と投稿 RPC を改修するため、P1-12 と migration・RPC 改修の順序を調整する。

---

## 11. P1-10 の今回の実装範囲（確定）

- 未登録ブランドのFC区分の入力
- FC区分のDB保存（`application_fc_type`）
- ブランド・法人の項目名と説明の改善
- 会社メール入力欄の幅の改善
- 無所属営業の新規登録（`affiliation_status`）
- pending 営業の所属変更（所属あり ⇔ 無所属を含む）
- 無所属営業の認証・公開制御（§4）
- 管理者承認による公開条件の迂回防止
- dev の認証メール案内の改善
- 既存営業・口コミ・QRコードとの互換性の維持
- dev の機能検証・E2E検証
- テストデータの整理
- 本番反映の準備
- （R1 を承認した場合）所属変更の記録 `salesperson_affiliation_log`

含めないもの: 口コミ投稿機能の新仕様（P1-12・P1-13）、公開中営業の退職・転職（P1-11）、法人向けデータ事業（P3-1）。

---

## 12. P1-10 の残工程

| 工程 | 内容 | 状態 |
|---|---|---|
| P1-10-3-3 STEP5-1 | 検証準備・テスト計画書 | 完了 |
| P1-10-3-3 STEP5-2 | ブラウザ検証（T-01 で中断。指摘A〜E） | 中断 |
| STEP5-2-1 | 追加仕様の整理・開発範囲の確定・記録（本書） | 完了 |
| STEP5-2-2 | dev DB の事前確認（ユーザーが §7 の SQL を実行）→ 未確定事項の確定・残存事項の承認 | 次工程 |
| STEP5-2-3 | migration のドラフト作成 → レビュー → dev 適用（ユーザーが SQL Editor で実行）→ 検証 SQL | — |
| STEP5-2-4 | API の改修（register-profile・確認メール送信の dev 区分） | — |
| STEP5-2-5 | 画面の改修（登録画面・管理画面・ダッシュボード・QR口コミ画面の会社名表示） | — |
| STEP5-2-6 | テスト計画書の更新を反映し、ブラウザ検証を再開（T-01〜T-11・T-16〜T-35） | — |
| P1-10-3-3 STEP5-3 | API・認証・競合の検証 | — |
| P1-10-3-3 STEP5-4 | テストデータのクリーンアップ（§8 を含む） | — |
| P1-10-3-3 STEP6 | 最終報告・記録更新（security-model.md・salesperson-verification-and-publishing.md の更新を含む） | — |
| P1-10-3-4 | 会社管理画面 | — |
| P1-10-4 | dev 統合 E2E | — |
| P1-10-5 | 本番反映の準備・反映 | — |
| P1-10-6 | 本番検証・記録更新 | — |

security-model.md・salesperson-verification-and-publishing.md は、現在の実装の境界を記述した正本のため、実装の完了前には更新しない（記述と実装の不一致を避ける）。STEP6 で更新する。

---

## 13. 追加テストケース案

[step5-test-plan.md](./step5-test-plan.md) に反映済み（T-16〜T-35）。

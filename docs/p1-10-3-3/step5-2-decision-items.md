# P1-10-3-3 STEP5-2 承認必要事項・追加検討報告書

> **2026-12-09 ユーザー回答済み**。決定内容は [step5-2-spec-decisions.md](./step5-2-spec-decisions.md) を正とする。本書の推奨と異なる決定:
> - 判断5: pending 固定案は不採用。所属状態と `status` を独立させ、無所属でも `pending`・`admin_hidden`・`suspended`・`rejected` を許容し、`active` を禁止する
> - 判断6: 口コミへの所属情報の記録は P1-10 から分離し、P1-12（口コミデータ基盤強化）へ移管する
> - 判断3の②（公開中営業の退職・転職）は P1-11 として後続に分離する

**作成日**: 2026-12-09
**前提資料**: [step5-2-investigation-report.md](./step5-2-investigation-report.md)（前回調査）
**性質**: 調査・仕様整理のみ。コード・DB・テストデータは変更していない。メール再送なし。

---

## 0. 前回報告の訂正

| # | 前回の記載 | 訂正 |
|---|---|---|
| 1 | E（認証メール未着）を出力確認前に「正常動作」とまとめた | 断定は不適切だった。今回 mock outbox の出力を確認した（§3） |
| 2 | Supabase Auth の OTP 確認方法として `auth.users` の `confirmation_token` を SELECT する SQL を提示した | 秘密情報を画面に出す手順のため撤回する。OTP は受信メールまたは Dashboard の Auth Logs で確認する |
| 3 | 無所属営業の公開防止を「status / is_visible で除外される」とした | 不十分。管理画面の承認操作は `pending → active` を直接更新するため、無所属でも承認すれば公開される（§2-2-6） |
| 4 | STEP5-4 のクリーンアップ対象を `test-step5-%` のみとしていた | 今回の検証で会社メール `ie.hitooshi+sales02@gmail.com` のプロフィールが dev に作成されている。クリーンアップ対象に追加が必要（§3-4） |

---

## 1. 承認必要事項（8件）

### 判断1：未登録ブランド＋FCチェックONのときの法人選択方法

**判断事項**: 未登録ブランドは `company_brands` に関係がないため、FC区分で法人を絞り込めない。法人の選び方をどうするか。

| 案 | 内容 | メリット | デメリット |
|---|---|---|---|
| 1-1 | 全社プルダウン（現行）＋「その他・未登録法人」で直接入力 | 変更なし | 71社の長いリストからの選択。スマホで探しにくい。会社数の増加に弱い |
| 1-2 | 法人は直接入力のみ（未登録ブランド時はプルダウンを出さない） | 実装が単純 | 登録済み法人に所属していても `company_id` に紐づかず、管理者の確認と後の名寄せが手作業になる |
| 1-3 | 絞り込み用テキスト入力＋プルダウン＋「見つからない場合は直接入力」 | 部分一致で探せる。登録済み法人にはIDで紐づき、ない場合は直接入力できる。新規ライブラリ不要 | 画面部品が1つ増える。表記ゆれ（株式会社の有無など）への配慮が必要 |
| 1-4 | 検索付きコンボボックス部品を新規実装 | 操作性が最も良い | 実装・検証コストが大きい。キーボード操作・アクセシビリティの検証が必要 |

- **推奨**: 1-3
- **推奨理由**: 未登録ブランドでも登録済み法人に紐づけられれば、管理者確認の材料が増え、後でブランドを登録したときに `company_brands` を作りやすい。1-4 ほどの実装コストをかけずに、長いリストの問題を解消できる
- **影響**:
  - 画面: `page.tsx` の法人選択部に絞り込み入力を追加。未登録ブランド時は全社を対象にする
  - API: 変更なし（未登録ブランド＋登録済み法人は STEP3-3 で許容済み）
  - DB: 変更なし
- **補足**: 登録済みブランドでも絞り込み結果が多い場合（例: セキスイハイムの販売会社15社）に同じ部品を使える

### 判断2：FC区分のDB保存の要否とタイミング

**判断事項**: FC区分（直営・グループ側か、FC加盟店・地域販売会社側か）を申請情報として保存するか。

| 案 | 内容 | メリット | デメリット |
|---|---|---|---|
| 2-1 | 保存しない（画面の絞り込み専用） | 変更なし | 未登録ブランド・未登録法人の申請で、管理者が所属形態を判断できない |
| 2-2 | 登録済みブランド＋登録済み法人のときだけ `company_brands` から推定 | カラム追加なし | 未登録ブランド・未登録法人では推定できず、指摘Aの目的を満たさない |
| 2-3 | `salesperson_profiles` に申請値の列を追加（P1-10内） | すべての組み合わせで本人の申告を残せる。管理者の確認材料になる | migration が必要。所属変更検知・トリガー・APIの改修が必要 |
| 2-4 | 2-3 を P1-10-3-4（会社管理画面）以降に先送り | 今の工程が軽い | 先送りの間に登録された営業の申告値が残らない（後から復元できない） |

- **推奨**: 2-3（P1-10 内で実施。無所属対応の migration と同時に行う）
- **推奨理由**: 申告値は後から復元できない。無所属対応で `salesperson_profiles` の migration を行うため、同じ工程に入れれば適用・検証が1回で済む
- **列の案**（§2-1-3 で詳述）: `application_fc_type text NULL`、値は `'direct'`（直営・グループ側）/ `'fc'`（FC加盟店・地域販売会社側）
- **影響**:
  - DB: 列追加・CHECK制約。トリガー2件（`invalidate_tokens_on_affiliation_change`・`prevent_salesperson_company_change`）に列を追加
  - API: 受け取り・検証・変更検知の対象に追加
  - 画面: 登録時に送信。pending 復元時に `isFcModeManual` へ復元

### 判断3：無所属営業を P1-10 の範囲に含めるか

**判断事項**: 無所属営業の登録を P1-10 内で対応するか（ユーザー方針は「P1-10 内で対応する方向」）。

| 案 | 内容 | メリット | デメリット |
|---|---|---|---|
| 3-1 | P1-10-3-3 にすべて含める（登録・pending中の切替・退職・転職） | 1工程で完結 | 退職・転職は active 営業の所属変更という新機能で、現状は経路が存在しない。STEP5 検証中の工程が大きく膨らむ |
| 3-2 | P1-10 内で2段階に分ける。①登録時・pending 中の無所属（P1-10-3-3 に追加）②active 営業の退職・転職（P1-10 内の新サブ工程） | ①は既存の登録API・画面の延長で対応できる。②は新しい認可経路の設計を分けて承認できる | 工程が1つ増える |
| 3-3 | P1-10 の範囲外（後続工程） | P1-10 の範囲を守れる | 本番反映後に再度 migration が必要。方針と異なる |

- **推奨**: 3-2
- **推奨理由**: 現在、active 営業は登録画面からダッシュボードへ転送され、所属情報は `block_company_self_change` トリガーで本人変更が禁止されている。退職・転職の経路は新しい API または SECURITY DEFINER RPC が必要で、CLAUDE.md の規定どおり別途承認が必要になる。登録時の無所属とは設計の重さが異なる
- **影響**:
  - ①: migration・register-profile API・登録画面・管理画面・QR口コミ画面の表示
  - ②: 新API/RPC・ダッシュボードの導線（別途設計）

### 判断4：所属状態の持ち方（affiliation_status 列の方針）

**判断事項**: 無所属をどうデータ上で表現するか。

| 案 | 内容 | メリット | デメリット |
|---|---|---|---|
| 4-1 | 列を追加しない（所属5項目がすべて NULL なら無所属） | migration 不要 | 既存のレガシー営業（ブランドが NULL）や入力途中と区別できない。「NULL を無所属と同一視しない」に反する |
| 4-2 | `affiliation_status text NOT NULL DEFAULT 'affiliated'`、CHECK `IN ('affiliated','unaffiliated')` | 明示的に区別できる。既存行は DEFAULT で所属ありになる。CHECK で値を限定できる | migration が必要 |
| 4-3 | 4-2 に未確定値（`'unknown'` など）を加える | 既存データの所属が不明な場合に区別できる | 未確定の扱い（公開・認証・画面）をすべて決める必要がある |

- **推奨**: 4-2（ただし既存データの確認SQL（§2-2-1）の結果、所属情報がない行があれば 4-3 を再検討する）
- **推奨理由**: これまでの登録APIは法人・会社メールを必須にしてきたため、既存行は所属ありとして扱える見込み。ただし推測では決めず、dev・本番の両方で読み取り専用SQLを実行して確認する
- **影響**:
  - DB: 列追加・CHECK制約（§2-2 の整合性制約を含む）・VIEW の WHERE 句・トリガー関数3件の更新
  - API: 受け取り・排他検証・変更検知
  - 画面: 所属状況の入力（§2-3 B案）

### 判断5：無所属営業の status の扱い

**判断事項**: 無所属営業の `status` をどの値にするか。

| 案 | 内容 | メリット | デメリット |
|---|---|---|---|
| 5-1 | `pending` に固定し、DB制約で `active` を禁止する | 新しい status 値が不要。QR口コミ受付（`pending` 許可済み）がそのまま使える。管理者の誤承認を DB で止められる | 管理画面で「承認待ち」と混ざるため、無所属の分類表示が必要 |
| 5-2 | 新しい status 値 `'unaffiliated'` を追加 | 状態が一目で分かる | QR口コミ RPC 2件・管理画面の分類・ダッシュボードの分岐・status の CHECK 制約など修正箇所が多い。P1-5 で検証済みの受付条件を変えることになる |
| 5-3 | `active` ＋ `is_visible = false` | QR口コミも受付可能 | `is_visible` は営業本人がダッシュボードで切り替えられるため、本人操作で公開されてしまう。不採用 |

- **推奨**: 5-1
- **推奨理由**: 公開・認証・口コミの既存の判定をほぼ変えずに済み、公開防止を DB 制約で保証できる
- **制約の案**: `CHECK (affiliation_status = 'affiliated' OR status <> 'active')`
  - 管理画面から無所属営業を承認しようとすると DB が拒否する（23514）
  - 将来 `admin_hidden` / `suspended` / `rejected` との組み合わせをどう扱うかは P1-9（状態遷移の整理）で確定する
- **影響**:
  - DB: CHECK 制約
  - 管理画面: 無所属の分類表示と承認ボタンの非表示
  - ダッシュボード: 無所属の案内表示

### 判断6：退職時の既存口コミの扱い

**判断事項**: 所属あり → 無所属 → 再所属のときの過去の口コミの扱い。

| 案 | 内容 | メリット | デメリット |
|---|---|---|---|
| 6-1 | 口コミはそのまま保持する（現行構造のまま） | 変更なし。営業個人の実績として引き継がれる | 口コミに投稿時点の会社が記録されていないため、転職後は過去の口コミが新しい会社の名前の下に表示される |
| 6-2 | 保持し、口コミに投稿時点の所属を記録する（例: `company_name_at_review`） | 前の会社での評価だと区別できる。施主の誤解を防げる | `anonymous_reviews` の列追加と投稿 RPC（`submit_email_verified_review`）の改修が必要。口コミ管理の再設計（モデレーション3軸）とも調整が必要 |
| 6-3 | 退職時に過去の口コミを非表示にする | 誤解は生じない | 営業の実績が失われる。「過去の口コミ保持」の方針と異なる |

- **推奨**: 6-2（投稿時点の所属の記録だけを P1-10 内で開始し、表示への反映は有料開示の再開（`UNLOCK_PAUSED` 解除）前に行う）
- **推奨理由**: 投稿時点の所属は後から復元できない。記録は早く始めるほど正確になる。口コミの表示は現在、有料開示の停止中で施主に表示されていないため、表示の改修は後続でよい
- **影響**:
  - DB: `anonymous_reviews` に列追加、投稿 RPC の改修（P1-5 で検証済みの関数のため、再検証が必要）
  - API・画面: 記録の段階では変更なし
- **関連**: 既存の P1-9（非公開営業に対する開示済み施主の閲覧権限）とも関係する。無所属で `pending` になった営業の口コミを、開示済みの施主が引き続き閲覧できるかは P1-9 で決める

### 判断7：再所属時の status 遷移ルール

**判断事項**: 無所属 → 所属ありに戻るときに、何を条件に公開するか。

| 案 | 内容 | メリット | デメリット |
|---|---|---|---|
| 7-1 | 新規登録と同じ判定（会社メール確認でドメイン一致・ブランド関係ありなら自動公開、それ以外は管理者承認） | 既存の `confirm_company_email` の判定をそのまま使える。仕様が一貫する | 過去に問題のあった営業でも自動公開されうる |
| 7-2 | 再所属は常に管理者承認 | 運営が必ず確認できる | 運営の負担。新規登録より手間が多くなり、理由を説明しにくい |
| 7-3 | 7-1 を基本にし、`suspended` / `rejected` の営業は再所属しても自動公開しない | 7-1 の利点を保ちつつ、利用停止の迂回を防げる | 7-1 より条件が1つ増える |

- **推奨**: 7-3（なお現行の `confirm_company_email` は `pending` のときだけ `active` にするため、`suspended` / `rejected` は既にこの条件を満たしている）
- **推奨理由**: 現行の判定と一致し、追加の実装はほぼ不要。利用停止中の営業が所属変更で公開に戻ることを防げる
- **影響**:
  - DB: `confirm_company_email` の自動判定に `affiliation_status = 'affiliated'` を追加（防御的）
  - API・画面: 再所属時は会社メール確認が必須（所属情報の変更で認証状態がリセットされる既存の仕組みを使う）
- **注意**: active 営業の退職（所属あり → 無所属）の経路は判断3の②で設計する

### 判断8：dev環境での会社メール確認の検証手順

**判断事項**: 前回の判断8（dev の OTP 取得方法）は、§3 の確認で「報告されたアドレスは会社メールで、確認メールは mock outbox に出力されていた」と判明した。dev で会社メール確認を検証する手順と、画面表示をどうするか。

| 案 | 内容 | メリット | デメリット |
|---|---|---|---|
| 8-1 | ユーザーが mock outbox ファイルを開き、確認リンクをブラウザに貼って確認する | 設定変更・実メール送信が不要。リンクの遷移先は `http://localhost:3000`（dev） | 手作業が1つ増える |
| 8-2 | dev でも Resend による実送信を有効にする | 実運用に近い | 設定変更と実メールの送信が必要。今回の制約に反する |
| 8-3 | 8-1 に加え、dev 実行時だけ完了画面に「開発環境のためメールは送信されず、ファイルに出力されます」と表示する | 今回のような誤解を防げる | 表示用の分岐が増える（本番では表示されないことの確認が必要） |

- **推奨**: 8-1（8-3 の表示追加は任意。必要なら別途承認）
- **推奨理由**: 制約内で検証を継続できる。確認リンクにはトークンが含まれるため、Claude が抽出して報告やチャットに載せることはしない
- **影響**: 8-1 はなし。8-3 は `page.tsx` とダッシュボードの文言

---

## 2. 追加検討

### 2-1. 未登録ブランドのFC対応

#### 2-1-1. FCチェックの表示

- 表示条件を `!isBrandOther && isBrandSelected` から `isBrandSelected` に変更する（無所属の場合は所属入力ごと非表示。§2-3）
- 未登録ブランドでは `company_brands` から推定できないため、初期値は未選択とし、本人に選んでもらう
  - 現行のチェックボックスでは「未選択」と「直営側」を区別できない。未登録ブランドでは「直営・グループ会社／FC加盟店・地域販売会社」の2択ラジオとし、選択を必須にする案を推奨する

#### 2-1-2. 法人の選び方

判断1を参照（推奨: 絞り込み入力＋プルダウン＋直接入力）。

#### 2-1-3. FC区分の保持

| 項目 | 案 |
|---|---|
| 列 | `salesperson_profiles.application_fc_type text NULL` |
| 値 | `'direct'`（直営・グループ側）/ `'fc'`（FC加盟店・地域販売会社側） |
| 既存行 | NULL（申告なし）。レガシー営業の扱いは変えない |
| 新規登録 | 所属ありなら必須。無所属なら NULL |
| 登録済みブランド＋登録済み法人 | 申告値と `company_brands.relationship_type` が矛盾する場合（例: 申告 `fc` だが関係は `direct` のみ）は API で 400 |
| 未登録ブランド／未登録法人 | 申告値をそのまま保存（照合できないため管理者確認の材料とする） |
| 所属変更検知 | 認証対象項目に追加する（申告した所属形態が変わったら会社メール確認をやり直す）。対象は5項目＋FC区分＋所属状態の7項目になる |
| 自動認証 | 判定条件には使わない（ブランド・法人の関係とドメイン一致で判定する現行方式を維持） |

### 2-2. 無所属営業（affiliation_status 案）

#### 2-2-1. 既存データの移行

- `ADD COLUMN affiliation_status text NOT NULL DEFAULT 'affiliated'` により、既存行はすべて `'affiliated'` になる（データの書き換えは DEFAULT のみ）
- 適用前に、所属情報がない行がないかを dev・本番の両方で確認する。本番の確認は P1-10-5 の準備時にユーザーが実行する

確認SQL（読み取り専用・dev SQL Editor）:

```sql
-- 所属情報の有無別の件数
SELECT
  status,
  (company_id IS NOT NULL)                                       AS has_company_id,
  (application_company_name IS NOT NULL)                         AS has_app_company_name,
  (coalesce(company_name, '') <> '')                             AS has_company_name,
  (application_email IS NOT NULL)                                AS has_company_email,
  (brand_id IS NOT NULL OR application_brand_name IS NOT NULL)   AS has_brand,
  count(*)
FROM public.salesperson_profiles
GROUP BY 1, 2, 3, 4, 5, 6
ORDER BY 1, 2, 3, 4, 5, 6;

-- 関連列の NULL 可否と既定値
SELECT column_name, is_nullable, column_default
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name = 'salesperson_profiles'
  AND column_name IN ('company_name', 'application_email', 'status', 'is_visible', 'is_verified');

-- 既存の CHECK 制約
SELECT conname, pg_get_constraintdef(oid)
FROM pg_constraint
WHERE conrelid = 'public.salesperson_profiles'::regclass
  AND contype = 'c';
```

- `company_name` の NOT NULL 制約の有無はリポジトリの migration から確認できない（未確認）。無所属時に `company_name` を NULL にできるかは上記SQLの結果で決める

#### 2-2-2. 所属状態の値と意味

| 値 | 意味 | 所属5項目＋FC区分 | 会社メール確認 | 公開 |
|---|---|---|---|---|
| `affiliated` | 住宅会社に所属している（既存行はすべてこの値） | 現行のルール | 必要 | 現行のルール |
| `unaffiliated` | 現在は住宅会社に所属していない（元住宅営業） | すべて NULL | 対象外 | 不可 |

#### 2-2-3. 未確定状態の必要性

- **現時点では不要と判断する**（判断4）
- 理由: 既存行は登録APIで法人・会社メールが必須だった。登録途中の営業はプロフィール行が存在しないため、未確定状態は発生しない
- 例外: §2-2-1 のSQLで所属情報のない行が見つかった場合は、その行を `affiliated` のまま管理者が個別に確認するか、未確定値を設けるかを再検討する

#### 2-2-4. 状態遷移

```
[新規登録]
  ├─ 所属あり → affiliated / pending → 会社メール確認 → 自動公開 or 管理者承認 → active
  └─ 無所属   → unaffiliated / pending（active にはできない）

[pending 中の切替]（登録画面・既存の register-profile API の延長。判断3の①）
  affiliated(pending)   → unaffiliated(pending) : 所属項目をすべて NULL、確認状態をリセット
  unaffiliated(pending) → affiliated(pending)   : 所属項目を入力、会社メール確認が必須

[active 営業の退職・転職]（新しい経路が必要。判断3の②）
  affiliated(active) → unaffiliated(pending) : 公開から外れる。口コミは保持
  affiliated(active) → affiliated(pending)   : 転職。新しい所属で会社メール確認をやり直す
  admin_hidden / suspended / rejected の営業による所属変更の可否は P1-9 で決める
```

#### 2-2-5. 所属変更時の認証状態リセットとトークン失効

| 対象 | 変更内容 |
|---|---|
| register-profile API の変更検知 | 5項目に `affiliation_status`・`application_fc_type` を加えた7項目で判定。変更時は `company_email_verified_at = NULL`・`is_verified = false` を同じ UPDATE で設定 |
| 条件付き UPDATE | WHERE 句に取得時の7項目を追加（並行更新の検出） |
| `invalidate_tokens_on_affiliation_change` | 判定列に `affiliation_status`・`application_fc_type` を追加 |
| `prevent_salesperson_company_change` | 保護列に `affiliation_status`・`application_fc_type` を追加（営業本人が直接 UPDATE で所属状態を変えられないようにする。authenticated には UPDATE 権限が残っているため必須） |
| `issue_company_email_verification` | 変更不要。無所属は会社メールが NULL のため `no_email` を返す |

#### 2-2-6. 無所属時の公開防止（多層）

| 層 | 内容 | 防ぐもの |
|---|---|---|
| 1. 整合性制約 | `CHECK (affiliation_status = 'affiliated' OR (company_id IS NULL AND application_company_name IS NULL AND brand_id IS NULL AND application_brand_name IS NULL AND application_email IS NULL AND application_fc_type IS NULL AND company_email_verified_at IS NULL AND is_verified = false))` | 無所属なのに所属情報や確認済み状態が残ること |
| 2. 公開制約 | `CHECK (affiliation_status = 'affiliated' OR status <> 'active')` | 管理者の承認操作・SQL操作による無所属営業の active 化 |
| 3. 公開ビュー | `safe_salesperson_profiles` の WHERE 句に `AND sp.affiliation_status = 'affiliated'` を追加（列は追加しない） | 1・2 が将来の変更で外れた場合の防御 |
| 4. 自動認証 | `confirm_company_email` の自動判定に `affiliation_status = 'affiliated'` を追加 | 認証経由の active 化 |
| 5. 管理画面 | 無所属を別分類で表示し、承認ボタンを出さない | 運営の誤操作（最終的な防止は層2） |

- 現行の管理画面の承認は `status` を直接 `pending → active` にするため、層2がない場合は無所属でも公開される（前回報告の訂正3）
- 層3の VIEW の変更は WHERE 句のみで、security-model.md の「VIEW への列追加はしない」には該当しない。ただし公開面の境界の変更のため、security-model.md の更新が必要

#### 2-2-7. 管理者承認による認証迂回の防止

- 層2の CHECK 制約で、管理者でも無所属営業を active にできない
- 所属ありへの戻しは営業本人の登録画面（pending）からのみ行い、会社メール確認を必須にする。管理者が所属情報を直接書き換える経路は作らない（P1-10-3-4 の会社管理画面でも同様の方針とする）
- 承認しても `is_verified` は `true` にしない既存方針（salesperson-verification-and-publishing.md §1-4）は維持する

#### 2-2-8. QR口コミ収集の継続

- 無所属営業は `pending` のため、既存の QR 口コミ RPC（`status IN ('pending','active','admin_hidden')`）で受付が継続される。RPC の変更は不要
- ただし QR口コミ画面（[review/[token]/page.tsx:303](../../src/app/review/[token]/page.tsx#L303)・[:333](../../src/app/review/[token]/page.tsx#L333)）は `company_name` を表示する。無所属時に以前の会社名が残っていると、投稿者が現所属と誤解する
  - 対応案: 無所属時は `company_name` を NULL（NOT NULL 制約がある場合は空文字）にし、画面で「現在無所属」と表示する。`get_salesperson_by_qr_token` は `RETURNS TABLE` に列を追加しない方針とし、`company_name` が空のときに画面側で表示を切り替える

#### 2-2-9. 既存口コミの保持

- `anonymous_reviews` は `salesperson_id` で営業に紐づくため、所属の変更で口コミは失われない
- 投稿時点の所属の記録は判断6を参照

### 2-3. 画面：A案とB案の比較

| 観点 | A案：ブランド選択肢に「現在無所属」を追加 | B案：所属状況を独立項目にする |
|---|---|---|
| 分かりやすさ | ラベル「勤務先の住宅ブランド」と無所属の選択肢が合わない（指摘Bの改善方針と矛盾） | 「現在の所属状況」→ 所属ありの場合だけ詳細入力、と順序が明確 |
| 未登録ブランドとの混同 | 同じプルダウン内のセンチネル値（`__other_brand__` と並ぶ）になり、`isBrandSelected` などの既存判定に混入しやすい | 別の状態（`affiliation_status`）として扱うため混同しない |
| レガシー営業 | ブランド任意（未選択可）と無所属の区別が画面上あいまい | 所属状況「所属あり」が初期値で、ブランドは従来どおり任意 |
| API との対応 | ブランド値から所属状態を導く変換が必要 | 画面の項目と `affiliation_status` が1対1 |
| 下流項目のリセット | ブランド変更のリセット連鎖に無所属の分岐が加わる | 所属状況の変更で、ブランド・FC・法人・会社メールをまとめてリセット（既存の「上流の変更で下流をリセット」と同じ考え方） |
| 入力の手間 | 項目は増えない | 1問増える（初期値「所属あり」で大半の営業は操作不要） |
| 実装量 | 小さく見えるが、既存のブランド判定すべてに例外処理が入る | 項目の追加と表示条件の分岐。既存のブランド判定は変更なし |

- **推奨**: B案
- 画面の案:
  ```
  現在の所属状況 *
    ( ) 住宅会社に所属している
    ( ) 現在は所属していない（退職・転職活動中の元住宅営業）

  ── 所属している場合のみ表示 ──
  勤務先の住宅ブランド / FC区分 / 勤務先の正式な会社名（法人名）/ 会社メールアドレス

  ── 所属していない場合の案内 ──
  「所属していない間は施主向けの検索には公開されません。QRコードからの口コミは受け付けます。
    再就職後に所属情報を登録し、会社メールアドレスを確認すると公開できます。」
  ```
- 無所属で登録した場合は、登録後の確認メール送信（`company-email/send`）を呼ばず、完了画面に無所属用の案内を表示する

---

## 3. 認証メール未着（E）の確認結果

### 3-1. 確認方法

dev の mock outbox ファイル（`.env.development.local` の `COMPANY_EMAIL_MOCK_OUTBOX`）を読み取り専用で開き、各行の宛先・送信時刻・確認リンクの有無だけを抽出した。確認リンク（トークンを含む）は表示・記録していない。

### 3-2. 結果

| 項目 | 結果 |
|---|---|
| ファイル | 存在する（3行、最終更新 2026-12-09 13:48 JST） |
| `ie.hitooshi+sales02@gmail.com` 宛の出力 | **あり（1件）**。送信時刻 2026-12-09 13:48:00 JST、確認リンクあり |
| 他の行 | 2026-11-29（example.com 宛）・2026-12-07（別の gmail 宛）。今回の検証とは無関係 |
| 確認リンクの遷移先 | `NEXT_PUBLIC_SITE_URL=http://localhost:3000`（dev）。本番へは遷移しない |

### 3-3. 判定

- 報告された未着メールは**会社メール確認**（Supabase Auth の OTP ではない）
- 会社メール確認は、登録API → 確認メール送信API → `issue_company_email_verification`（発行成功）→ mock outbox への出力、まで完了していた
- dev は `NODE_ENV=development` かつ `COMPANY_EMAIL_MOCK_OUTBOX` 設定ありのため、Resend による実送信は行われない。これは CLAUDE.md の環境変数の定義（`COMPANY_EMAIL_MOCK_OUTBOX`（ローカル用））と、`companyEmailVerification.ts` の実装どおりの動作である
- Gmail のプラスアドレスについて: 登録APIは前後の空白除去と小文字化のみを行い、`+` 以降の除去はしない。宛先は入力どおり `ie.hitooshi+sales02@gmail.com` で出力されている。ドメイン（gmail.com）は登録済み法人のドメインと一致しないため、確認後は自動公開されず管理者承認待ちになる見込み（判定は確認時のサーバー側で行われる）
- **結論**: 出力を確認できたため、仕様どおりの動作と判断する。ただし完了画面の「確認メールを送りました」という表示は dev では誤解を招く（判断8）

### 3-4. 今後の取り扱い

- このプロフィールは dev に作成済み。STEP5-4 のクリーンアップ対象に追加が必要（計画書のクリーンアップSQLは `test-step5-%` のみを対象としている）
- 確認リンクの有効期限は発行から24時間（2026-12-10 13:48 JST 頃まで）。検証に使う場合は、ユーザーが outbox ファイルから直接リンクを開く（判断8-1）
- このプロフィールの状態確認SQL（読み取り専用・トークンのハッシュは出力しない）:

```sql
SELECT sp.id, sp.status, sp.is_verified,
       (sp.brand_id IS NOT NULL)          AS has_brand_id,
       sp.application_brand_name,
       (sp.company_id IS NOT NULL)        AS has_company_id,
       sp.application_company_name,
       (sp.company_email_verified_at IS NOT NULL) AS company_email_verified
FROM public.salesperson_profiles sp
WHERE sp.application_email = 'ie.hitooshi+sales02@gmail.com';

SELECT v.created_at, v.expires_at,
       (v.used_at IS NOT NULL)        AS used,
       (v.invalidated_at IS NOT NULL) AS invalidated
FROM public.company_email_verifications v
JOIN public.salesperson_profiles sp ON sp.id = v.salesperson_id
WHERE sp.application_email = 'ie.hitooshi+sales02@gmail.com'
ORDER BY v.created_at DESC;
```

---

## 4. 修正対象（承認後）

| 対象 | 内容 | 関係する判断 |
|---|---|---|
| migration（新規1本） | `affiliation_status`・`application_fc_type` 列、CHECK制約3件、`safe_salesperson_profiles` の WHERE、トリガー関数2件、`confirm_company_email` の判定 | 2・4・5・7 |
| migration（判断6を採用する場合） | `anonymous_reviews` の列追加、`submit_email_verified_review` の改修 | 6 |
| `src/app/api/salesperson/register-profile/route.ts` | 所属状態・FC区分の受け取り、排他検証、7項目の変更検知、条件付き UPDATE | 2・4 |
| `src/app/salesperson/register/page.tsx` | ラベル（B）、メール入力幅（C）、所属状況（B案）、FC区分ラジオ、法人の絞り込み入力 | 1・2・4 |
| `src/app/admin/page.tsx` | 無所属の分類表示・承認ボタン非表示 | 5 |
| `src/app/review/[token]/page.tsx` | 無所属時の会社名表示 | 4 |
| `src/app/salesperson/dashboard/page.tsx` | 無所属の案内表示 | 5 |
| `docs/security-model.md`・`docs/salesperson-verification-and-publishing.md` | 公開条件・所属状態の追記 | 4・5 |
| `docs/p1-10-3-3/step5-test-plan.md` | テストケース追加・クリーンアップ対象追加 | 全体 |
| 退職・転職の経路（新API/RPC） | 判断3の②で別途設計・承認 | 3 |

## 5. 推奨する実装順序

1. 指摘B（ラベル）・指摘C（メール入力幅）— 画面のみ。承認後すぐに実装可能
2. §2-2-1 の確認SQLをユーザーが dev で実行し、既存データと制約を確認
3. migration ドラフト作成 → ユーザー確認 → dev 適用（ユーザーが SQL Editor で実行）→ 検証SQL
4. register-profile API の改修
5. 登録画面の改修（所属状況・FC区分・法人の絞り込み）
6. 管理画面・QR口コミ画面・ダッシュボードの表示
7. テスト計画書の更新 → STEP5-2 のブラウザ検証を再開
8. 判断3の②（退職・転職の経路）の設計 → 承認 → 実装（P1-10 内の別サブ工程）

## 6. 追加テストケース案

| ID | 内容 | 期待結果 |
|---|---|---|
| T-16 | 未登録ブランド選択 → FC区分ラジオ表示・未選択で送信 | 「FC区分を選択してください」で送信できない |
| T-17 | 未登録ブランド＋FC区分＋法人の絞り込み入力で登録済み法人を選択 | 保存成功。`application_fc_type` と `company_id` が保存される |
| T-18 | 登録済みブランド＋登録済み法人で、申告FC区分と `company_brands` が矛盾するリクエストを送信 | 400 |
| T-19 | ラベル・補足文の表示 | 指摘Bの文言どおり |
| T-20 | 長いアカウント名・長いドメイン（PC・スマホ幅） | 見切れず入力・確認でき、スマホでは縦並び |
| T-21 | 所属状況「所属していない」で新規登録 | 所属入力欄が非表示。保存成功（`unaffiliated` / `pending`、所属項目すべて NULL）。確認メールは送信されない |
| T-22 | 無所属営業を管理画面で承認しようとする（SQL での UPDATE も含む） | 承認ボタンが表示されない。SQL では CHECK 制約違反 |
| T-23 | 無所属営業の QR口コミ投稿 | 受付される。画面に以前の会社名が表示されない |
| T-24 | pending 中に所属あり → 無所属に切替 | 所属項目が NULL になり、未使用トークンが失効 |
| T-25 | 無所属 → 所属ありに切替 → 会社メール確認 | 新規登録と同じ判定で公開／承認待ち |
| T-26 | 所属状態・FC区分のみを変更 | 認証状態がリセットされる |
| T-27 | 営業本人が直接 UPDATE で `affiliation_status` を変更（ブラウザの Supabase クライアント） | `prevent_salesperson_company_change` で拒否（42501） |
| T-28 | 無所属のリクエストに法人・ブランド・会社メールを含めて送信 | 400 |
| T-29 | 既存レガシー営業の登録再開 | 所属状況は「所属あり」で表示。従来どおり保存できる |

## 7. 承認が必要な事項（一覧）

| # | 判断事項 | 推奨 |
|---|---|---|
| 1 | 未登録ブランド時の法人選択方法 | 絞り込み入力＋プルダウン＋直接入力 |
| 2 | FC区分のDB保存 | P1-10 内で `application_fc_type` 列を追加し、認証対象項目に含める |
| 3 | 無所属対応の範囲 | P1-10 内で2段階（①登録・pending中、②active の退職・転職は別サブ工程） |
| 4 | 所属状態の持ち方 | `affiliation_status`（affiliated / unaffiliated）。未確定値は確認SQLの結果次第 |
| 5 | 無所属の status | `pending` 固定＋CHECK 制約で active 禁止 |
| 6 | 退職時の既存口コミ | 保持し、投稿時点の所属の記録を P1-10 内で開始 |
| 7 | 再所属時の status 遷移 | 新規登録と同じ判定（suspended / rejected は自動公開しない現行動作を維持） |
| 8 | dev の会社メール確認手順 | ユーザーが outbox ファイルから確認リンクを開く（dev 表示の追加は任意） |
| 追加 | 画面の構成 | B案（所属状況を独立項目にする） |
| 追加 | 未登録ブランドのFC区分入力 | 2択ラジオで選択必須 |

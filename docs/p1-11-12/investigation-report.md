# P1-11・P1-12 公開前最小実装の調査報告

**調査日**: 2026-12-15
**目的**: 12/24 有料化・一般公開に向けて、P1-11（営業の退職・転職・所属履歴管理）とP1-12（口コミデータ基盤強化）の公開前最小実装範囲を提案する。
**前提**: 本格的な所属履歴管理・ブランド別分析・法人向けデータ事業は対象外。

> **2026-12-15 追記（報告書作成後）**: 本書で提案した P1-12 最小実装（スナップショット5列＋施主確認ブランド3列・RPC改修・フロント表示）は、同日中に dev 実装・主要検証が完了した。
> - dev migration: `20261216000000_p1_12_review_brand_snapshot.sql` 適用済み
> - 動的検証: TOTAL=14 / PASS=13（T-08 は整合性のある拒否のため実装修正不要）
> - QR口コミE2E: snapshot_brand_name と review_brand_name の分離保存を確認
> - 次工程: コミット → 本番反映（P1-10 → P1-9 → P1-12 の順）
> - 詳細: [docs/p1-12/implementation-report.md](../p1-12/implementation-report.md)・memory/project_p1_12_review_brand.md

---

## 1. 現状の問題

### 1-1. anonymous_reviews に所属情報がない

`anonymous_reviews` の INSERT 列（QR口コミ: `submit_email_verified_review`、認証済み口コミ: `submit_authenticated_review`）は、いずれも営業の所属情報を含まない。

```
INSERT INTO anonymous_reviews (
  salesperson_id, qr_token, rating, content,
  ip_address, email_hash, phase, source, status, user_id
)
```

営業がどの会社・ブランドに所属していた時点の口コミなのかを、口コミ自体からは判断できない。

### 1-2. salesperson_profiles は現在の所属だけを持つ

`salesperson_profiles` の所属列（`company_id`, `company_name`, `brand_id`, `application_brand_name`, `application_company_name`, `application_fc_type`, `affiliation_status`）は現在値のみ。UPDATE で上書きされ、変更前の値は失われる。

### 1-3. salesperson_affiliation_log は存在するが限定的

P1-10-3-3 STEP5-2-3 で `salesperson_affiliation_log` を先行作成し、dev に適用済み。所属変更の変更前・変更後を追記専用で記録する。ただし：

- **本番には未適用**（P1-10 本番反映待ち）
- 本番適用前の所属変更は記録されていない
- baseline レコードは migration 適用時点のスナップショットであり、所属開始日ではない

### 1-4. 転職すると既存口コミが新しい会社の口コミに見える

現在の表示ロジックでは、口コミ表示時に `salesperson_profiles` の現在の `company_name` を表示する（QR口コミ画面 [src/app/review/[token]/page.tsx:302-307](../../../src/app/review/%5Btoken%5D/page.tsx#L302-L307)）。営業が転職すると、過去に別会社で受けた口コミが、新しい会社での評価として見える。

### 1-5. 無所属営業の口コミ収集は既に動作

P1-5（2026-12-07）で `pending` / `admin_hidden` の営業の QR 口コミ受付を開始済み。P1-10-3-3 で無所属営業も `pending` で登録可能になった。無所属営業が口コミを集めた後に所属を設定しても、既存口コミにはその情報が遡及しない。

---

## 2. 公開前に必要な最小限の仕様

12/24 までの最小実装として、以下の 3 点を提案する。

### 2-A. 口コミ投稿時に営業の所属スナップショットを記録（P1-12 最小）

**目的**: 口コミがどの会社・ブランド所属時の評価なのかを確定する。

**対象テーブル**: `anonymous_reviews`

**追加列**:
| 列 | 型 | 説明 |
|---|---|---|
| `snapshot_company_id` | uuid NULL | 投稿時点の営業の company_id |
| `snapshot_company_name` | text NULL | 投稿時点の company_name（companies テーブルから解決、または salesperson_profiles の値） |
| `snapshot_brand_id` | uuid NULL | 投稿時点の brand_id |
| `snapshot_brand_name` | text NULL | 投稿時点のブランド名（brands テーブルから解決、または application_brand_name） |
| `snapshot_affiliation_status` | text NULL | 投稿時点の affiliation_status |

**記録方法**: `submit_email_verified_review` と `submit_authenticated_review` の INSERT 文に、`salesperson_profiles` から取得した値を追加。SECURITY DEFINER RPC 内で行うため権限の変更は不要。

**既存口コミ**: NULL のまま。事実と異なるデータ補完は行わない。ただし `salesperson_affiliation_log` の baseline レコード（P1-10 本番適用時に作成）と口コミの `created_at` を照合すれば、根拠付きで補完できる可能性がある（公開後の対応）。

### 2-B. 口コミ表示時の所属ラベル（P1-12 最小）

**目的**: 転職後の口コミ誤認を防ぐ。

**表示ルール**:
1. `snapshot_brand_id` が存在し、営業の現在の `brand_id` と一致 → そのまま表示（現行と同じ）
2. `snapshot_brand_id` が存在し、現在と異なる → 「以前の住宅ブランドでの口コミ」と表示（過去のブランド名は非公開）
3. `snapshot_brand_id` が NULL（既存口コミ）→ 現行どおり表示（所属情報が不明のため区別しない）

**表示箇所**: 施主向けの口コミ表示（営業詳細ページ）。QR口コミ投稿画面の担当者確認表示は現行のまま。

### 2-C. 公開中営業の退職時の最小対応（P1-11 最小）

**目的**: 公開中の営業が退職した場合に、現在の所属と異なる情報を表示し続けることを防ぐ。

**方法**: 管理者が SQL Editor で `status` を `admin_hidden` にする運用（現行の手順と同じ）。P1-9 の許可リスト方式（`status = 'active' AND affiliation_status = 'affiliated'`）により、`admin_hidden` になった時点で施主からの閲覧・新規開示が停止する。

**公開前に追加実装が必要な理由はない**: 公開中営業の退職・転職の自動化（P1-11 本体）は、管理画面操作の整備（P1-8）とセットで行う。公開直後は営業数が少なく、SQL による個別対応で運用可能。

---

## 3. 推奨実装方法

### 3-1. migration（1本）

```sql
-- anonymous_reviews にスナップショット列を追加
ALTER TABLE public.anonymous_reviews
  ADD COLUMN snapshot_company_id          uuid,
  ADD COLUMN snapshot_company_name        text,
  ADD COLUMN snapshot_brand_id            uuid,
  ADD COLUMN snapshot_brand_name          text,
  ADD COLUMN snapshot_affiliation_status  text;

-- snapshot_affiliation_status の値制約
ALTER TABLE public.anonymous_reviews
  ADD CONSTRAINT anonymous_reviews_snapshot_affiliation_status_check
    CHECK (snapshot_affiliation_status IS NULL
           OR snapshot_affiliation_status IN ('affiliated', 'unaffiliated'));
```

追加列はすべて NULL 許容。既存口コミは NULL（所属情報未確定）。カラム権限は既存の anonymous_reviews の方針に合わせる（authenticated からの直接 SELECT は制限済み、RPC 経由で返す列を制御）。

### 3-2. RPC 改修（2本）

**submit_email_verified_review**: 営業を `salesperson_profiles` から取得する既存の SELECT に、`company_id`, `company_name`, `brand_id`, `application_brand_name`, `affiliation_status` を追加。INSERT 列にスナップショットを含める。ブランド名は `brands` テーブルから解決し、なければ `application_brand_name` を使用。法人名は `companies` テーブルから解決し、なければ `company_name` を使用。

**submit_authenticated_review**: 同様。営業の存在確認で使用する既存の `salesperson_profiles` SELECT にスナップショット列を追加。

### 3-3. フロント表示の修正

口コミ表示で `snapshot_brand_id` を参照し、現在のブランドと比較する。異なる場合は「以前の住宅ブランドでの口コミ」ラベルを表示。

表示に使う口コミデータは、既存の SECURITY DEFINER RPC（`get_unlocked_salesperson_profile` 等）が anonymous_reviews を JOIN して返す箇所、または詳細ページが直接口コミを取得する箇所に `snapshot_brand_id` を追加して取得する。

### 3-4. P1-2 第二段階との調整

P1-2 第二段階（口コミモデレーション3軸）も `anonymous_reviews` と投稿 RPC を改修する。P1-12 の migration を先に適用し、P1-2 はスナップショット列を含む前提で RPC を書き換える。RPC は `CREATE OR REPLACE` のため、migration の順序さえ守れば競合しない。

---

## 4. 既存データへの影響

| 対象 | 影響 |
|---|---|
| 既存 anonymous_reviews | スナップショット列は NULL。表示上は現行と同じ挙動（区別なし） |
| 既存 contract_reviews | 変更なし。レガシーテーブルのため今回は対象外 |
| salesperson_profiles | 変更なし |
| salesperson_affiliation_log | 変更なし。公開後の既存口コミ補完で使用可能 |
| RLS / カラム権限 | スナップショット列を authenticated の直接 SELECT 対象にするかどうかは、既存の anonymous_reviews の権限方針に合わせる（新列も SELECT 不可にし、RPC 経由のみ） |
| Edge Function / Stripe | 変更なし |
| QR口コミ投稿画面 | 変更なし（投稿フローは現行のまま。サーバー側でスナップショットを自動取得） |
| 認証フロー | 変更なし |

---

## 5. 公開後への移管事項

| 項目 | 説明 |
|---|---|
| 既存口コミの所属情報の補完 | `salesperson_affiliation_log` の baseline と口コミの `created_at` を照合して、根拠付きで `snapshot_*` を UPDATE する。補完の根拠と確認状態を管理する列（P1-12 仕様書の「内部データ」節）は公開後に追加 |
| 施主によるブランド入力（P1-12 完全版） | 初回口コミでブランドの入力・選択を必須にする。口コミ投稿画面の変更は P1-13（氏名照合）と合わせて設計 |
| 追加口コミの所属継承 | 同一施主×同一営業の追加口コミに、初回口コミの所属情報を継承するロジック |
| 法人の未確定管理 | `snapshot_company_id` が NULL の口コミを、確定済み法人の集計に混入させない仕組み |
| 公開中営業の退職・転職の自動化（P1-11 本体） | 管理画面からの操作（P1-8）、所属変更 API/RPC、会社メール再認証、公開停止・再公開条件 |
| 所属履歴の画面表示（P1-11） | 管理者向け。SQL Editor での参照から管理画面での閲覧に移行 |
| 内部分析基盤（P1-12 完全版） | 法人別・ブランド別の集計、投稿時点と接客時点の区別 |
| 口コミ投稿の信頼性向上（P1-13） | 氏名照合・試行履歴・レート制限 |

---

## 6. ユーザーの判断が必要な仕様

### 判断1: スナップショット列の範囲

提案では `company_id`, `company_name`, `brand_id`, `brand_name`, `affiliation_status` の5列。最小限として `brand_id` + `brand_name` の2列だけでも転職時のブランド変更検知は可能。ただし法人情報を後から追加すると ALTER TABLE が再度必要になる。

**推奨**: 5列（将来の法人別分析に備えて、コストが低い今の段階で列を確保する）。

### 判断2: 既存口コミの表示ラベル

スナップショットが NULL（既存口コミ）の場合の表示：
- **A案**: 区別なし（現行どおり）。誤認のリスクは残るが、公開時点では営業数が少なく転職者もいないため、実害は低い。
- **B案**: 「所属情報未確定」のラベルを付ける。正確だが、全既存口コミにラベルが付き、見栄えが悪い。

**推奨**: A案（区別なし）。転職者が出た時点でスナップショット NULL の口コミが問題になるが、それまでに `salesperson_affiliation_log` からの補完を実施する。

### 判断3: P1-12 最小実装の実施時期

- **A案**: P1-10 本番反映と同時（P1-10 の migration の最後にスナップショット列追加を含める）
- **B案**: P1-10 本番反映の後、有料開示再開（`UNLOCK_PAUSED` 解除）の前に別途実施
- **C案**: 一般公開後に実施（リスク容認）

**推奨**: A案。P1-10 本番反映時にブランド関連テーブルが作られるため、スナップショット列もこの時点で追加するのが最も効率的。実装量は migration 1本 + RPC 修正 2本 + 表示修正で、1〜2日の作業。

### 判断4: 公開前に P1-11（退職対応）の追加実装が必要か

現状、公開中営業の所属変更経路は存在しない（登録画面はダッシュボードへ転送、所属列は DB トリガーで本人変更拒否）。退職対応は管理者の SQL 操作（`status` を `admin_hidden` に変更）で対応可能。

**推奨**: 追加実装不要。12/24 時点では SQL 運用で対応し、P1-11 は公開後に着手する。

---

## まとめ

| 分類 | 公開前に実装するもの | 公開後に移管するもの |
|---|---|---|
| P1-12 | スナップショット5列追加、RPC 2本修正、表示ラベル | 既存口コミ補完、施主ブランド入力、追加口コミ継承、法人未確定管理、内部分析 |
| P1-11 | なし（SQL運用で対応） | 退職・転職の自動化、管理画面操作、所属履歴表示 |

公開前の実装量: migration 1本 + RPC 修正 2本 + フロント表示修正。見積もり 1〜2日。

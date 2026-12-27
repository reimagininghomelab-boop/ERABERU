# 口コミ管理・モデレーション dev 検証手順（2026-12-25 更新）

dev（Supabase ERABERU-dev `iesvkpkvuylkgqxdikbi`）だけで行う。本番（`jydawtmlshofviszztbu`）では行わない。

## 0. 最終結果（2026-12-25・dev 検証は終了。再実施しない）

- **完了**: precheck P-00〜P-17／migration 2本（20261225000000 → 20261225010000）の適用／SQL A 問題なし／B 35/35 PASS（新仕様で再実行）／C 0／D 整合／E 11件（すべて authenticator 経由・missing_actor 0・admin_without_reason 0。旧仕様の admin_restore_display 1件は削除しない）／F PASS／Edge Function の dev デプロイ／ブラウザ（営業ダッシュボード・管理画面・KPI は手動更新で反映・営業本人の非表示→再公開→再非表示・運営非表示→解除・本文と評価の保持）
- **省略（PASS と扱わない）**: QR の実投稿、ログイン済み施主の実投稿、運営非表示中の営業画面の実機確認、4-2 の一時関数による未確認制限の確認
- **未検証（PASS と扱わない）**: 本物の create-checkout-session と /api/offers/create の未確認制限（停止フラグにより到達しない）
- 7 のエラー（PGRST202・Unterminated regexp）は再発なし。原因は推定で、断定しない
- 本番の手順: [production-release-runbook.md](./production-release-runbook.md)（2026-12-28 実行済み・成功。申し送り: verification.sql は B（書き込みを含む）と読み取り専用 SQL が同一ファイルのため、本番で全文実行しないこと）

## 1. DB 検証の結果（2026-12-25 ユーザー実施・完了済み。再実施しない）

| 項目 | 結果 |
|---|---|
| 事前確認 P-00〜P-17 | 完了。分類不能データ・トリガー・参照なし |
| migration 20261225000000 | dev 適用成功（再適用しない） |
| SQL A（A-01〜A-11） | すべて問題なし（status と3軸の不一致 0・トリガー 2・直接書き込み権限なし・3軸列/秘匿4列の直接 SELECT 不可・監査ログ RLS・RPC 権限・SECURITY DEFINER 7・残存列権限 0・旧集計関数の外部実行権限なし） |
| SQL B | `VERIFY_RESULT TOTAL=35 PASS=35 FAIL=0`（N/A なし）。初回は B-33 が 42725 で失敗 → 名前付き引数・service_role 実行に修正して再実行 |
| SQL C | 残存データ 0（test_reviews / test_qr_reviews / orphan_logs / test_logs） |
| SQL D | 営業 10名。active 5名は新旧集計一致、pending 5名の新集計は NULL。数値の不一致 0・口コミ件数の変化なし |

pending の NULL: `get_salesperson_review_summary` は「active・所属あり・（公開設定 ON または開示済みの施主）」または「営業本人」だけに値を返す。D は postgres（auth.uid() なし）で実行したため、pending は NULL になる。定義どおりで、外部閲覧制限と整合する。**pending 営業の本人が呼んだ場合に値が返ること**は SQL の F で確認する（画面は公開ビュー経由のため、pending 本人の集計は画面では見えない）。

## 2. 追加の SQL 確認（読み取り専用）

- **F**（verification.sql の末尾）: pending 営業の本人として集計を取得できること、他の営業・匿名では NULL になること
- **E**（ブラウザ確認の後に実行）: 監査ログの操作主体の記録

## 3. 実行順

1. 4（Edge Function の dev 反映）→ 5（ブラウザ確認）→ E → F

## 4. Edge Function（dev）

CLI は本番にリンクされている。**必ず `--project-ref iesvkpkvuylkgqxdikbi` を付ける**（付け忘れると本番に反映される）。デプロイはユーザーが実行する（Claude は実行しない）。

### 4-1. create-checkout-session を dev に反映（停止の維持の確認）
```
npx supabase functions deploy create-checkout-session --project-ref iesvkpkvuylkgqxdikbi
```
- 確認: dev の詳細ページから関数を呼ぶ、または curl で呼ぶと **503（「プロフィール開示機能は現在準備中です」）**。`UNLOCK_PAUSED = true` を維持したまま
- この 503 は「停止フラグ」によるもの。今回追加した未確認制限（409）とは別の経路で、停止中は未確認制限のコードまで到達しない

### 4-2. 未確認制限の判定だけを分離して確認（停止フラグを解除しない）
一時的な検証用関数 `docs/review-moderation/edge-restriction-test/index.ts.sample` を使う（拡張子 .sample は、Deno の型を持たないため TypeScript の型チェックと next build の対象に入れないため）（Stripe に接続せず、Checkout も作らない）。

1. `docs/review-moderation/edge-restriction-test/index.ts.sample` を `supabase/functions/review-restriction-check-dev/index.ts` にコピーする（コピー先は supabase/functions のため型チェックの対象外）
2. `npx supabase functions deploy review-restriction-check-dev --project-ref iesvkpkvuylkgqxdikbi`
3. 営業 A（有効な未確認口コミあり）と営業 B（未確認なし）の ID に対し、施主アカウントのアクセストークンで呼ぶ（トークンはブラウザの dev で DevTools の Local Storage の Supabase セッションから取得）
   ```
   curl -i -X POST "https://iesvkpkvuylkgqxdikbi.supabase.co/functions/v1/review-restriction-check-dev" -H "Authorization: Bearer <施主のアクセストークン>" -H "Content-Type: application/json" -d '{"salesperson_id":"<営業ID>"}'
   ```
4. 期待
   | 状況 | 結果 |
   |---|---|
   | 未確認の有効な口コミあり | 409 `restricted: true` |
   | 運営非表示のみ・置き換え済みのみ | 200 `restricted: false`（営業 A の未確認をすべて確認すると 200 に変わる） |
   | 未確認 0 件 | 200 |
   | トークンなし | 401 |
   | 判定の失敗（例: 不正な salesperson_id・anon キーのみのトークン） | 500 または 409（いずれも通さない） |
5. 終わったら削除する: `npx supabase functions delete review-restriction-check-dev --project-ref iesvkpkvuylkgqxdikbi` と、コピーしたフォルダの削除（コミットしない）

> 4-2 は「判定ブロックと同じロジック」の確認で、本物の create-checkout-session 内の実行ではない。本物の関数内での動作は停止フラグを解除するまで**未検証**のまま残る。

## 5. ブラウザ検証（dev・`npm run dev`・最小項目）

アカウント: 営業 A（QR 受付中）、営業 B、管理者、施主（ログイン済み）、QR 投稿用メール。

### 投稿（回帰）
- [ ] QR の実投稿：投稿画面に「管理者が確認してから公開されます」がない。完了画面は「口コミを受け付けました」「ご協力ありがとうございました。」のみ
- [ ] ログイン済み施主の口コミ投稿（投稿資格のある施主）：完了し、`review_consents` に記録される
- [ ] 営業 A のダッシュボードに、どちらの口コミも「未確認」で表示され、未確認の件数案内が出る

### 営業ダッシュボード
- [ ] 未確認 → 公開する／非表示にする（理由なし）。公開中 → 非表示。**非表示 → 「公開する」で再公開できる**（回数制限なし。仕様変更 2026-12-25）。非表示中の案内に運営への連絡を促す文言がない
- [ ] 本文・評価・投稿日が操作の前後で変わらない。変更履歴が出る
- [ ] 未確認 0 件で案内が消える

### 管理画面
- [ ] 運営の非表示（理由必須。空は不可）→ 解除（理由必須）。**「本人の非表示を公開に戻す」ボタンがない**（廃止）。解除しても営業本人の公開／非表示の状態は変わらない
- [ ] KPI：営業が公開／非表示／未確認／運営が非表示が、SQL の件数と一致する

### 運営非表示後の営業 A
- [ ] 本文・評価・投稿日・理由・日時・履歴・「集計から除外」の注記・運営連絡先が表示され、公開する／非表示にするボタンがない
- [ ] 営業 B でログインしても営業 A の口コミ・理由は見えない

### 施主・投稿者
- [ ] 詳細ページ：評価件数と口コミ総数が区別され、公開／担当者が非表示／未確認の件数と割合が表示される。運営非表示は含まれない
- [ ] 開示ボタン・相談フォームは停止中の表示のまま（UNLOCK_PAUSED / OFFERS_PAUSED）
- [ ] 投稿者のマイページ：「公開中」「非公開」だけで、営業の非表示・運営の措置の区別・理由が出ない。ブラウザの Network で anonymous_reviews への直接取得に display_state などの3軸の値が含まれない

### 未確認制限（画面）
- 画面の開示ボタン・相談フォームは停止フラグのため表示されず、制限の表示を見ることはできない。**画面上の未確認制限は未検証**（停止フラグ解除後に確認）。判定そのものは 4-2 と SQL（B02・B06・B29・B35）で確認する
- 相談の受諾制限は**未実装**（受諾機能の実装時に対応）

## 6. SQL E（ブラウザ確認の後）
verification.sql の E を実行する。期待:
- PostgREST 経由（`db_session_user = 'authenticator'`）の `salesperson_set_display` / `admin_*` で `missing_actor = 0`
- `admin_without_reason = 0`
- SQL Editor 由来（`postgres`）の行（B の取り消し済み分は残らない）が、操作主体 NULL でも想定どおりであること

## 7. ブラウザ検証開始時のエラー対応（2026-12-25）

### PGRST202（get_my_salesperson_reviews が見つからない）
アプリの接続先は dev（`.env.development.local` のプロジェクト ID = `iesvkpkvuylkgqxdikbi`）で、引数なしの呼び出しも関数の定義（引数なし）と一致している。SQL A-07 で関数と権限の存在も確認済みのため、**PostgREST のスキーマキャッシュが SQL Editor 適用後の新しい関数を読み込んでいない**可能性が高い。

1. （読み取り専用）関数が見えているか確認する
   ```sql
   SELECT p.oid::regprocedure AS function,
          has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated_exec
   FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public'
     AND p.proname IN ('get_my_salesperson_reviews', 'admin_get_review_states', 'get_salesperson_review_summary',
                       'salesperson_set_review_display', 'admin_moderate_review', 'is_salesperson_review_restricted');
   ```
   期待: 6行
2. dev の SQL Editor でスキーマキャッシュを再読み込みする（データは変更されない）
   ```sql
   NOTIFY pgrst, 'reload schema';
   ```
3. ダッシュボードを再読み込みして確認する。`admin_get_review_states`・`get_salesperson_review_summary` も同じ原因で失敗していた可能性があるため、管理画面と詳細ページも見直す
4. まだ失敗する場合: ブラウザの Network で失敗した RPC のリクエスト URL のホスト（プロジェクト ID のみ）とレスポンス本文の `message` / `hint` を共有する

### 管理画面の「Unterminated regexp literal」（admin/page.tsx 701行付近）
現在のソースでは再現しない（tsc・本番相当ビルド（Turbopack）・ESLint の構文解析・dev サーバー上の /admin がいずれも正常）。JSX の構造も 699〜704 行付近を含め閉じている。編集の途中の状態、または Turbopack のキャッシュが古いことが原因と考えられる。

1. dev サーバーを止める → プロジェクト直下の `.next` フォルダを削除する → `npm run dev` で再起動する
2. なお再現する場合は、エラー表示の行の前後（エラー画面の該当コード）と、`git diff --stat src/app/admin/page.tsx` の結果を共有する（最終更新: 2026-12-25 14:12）

## 8. 仕様変更（2026-12-25）: 営業本人による再公開の許可 — 追加 migration の適用と最小限の再検証

仕様: 営業本人は unconfirmed → visible / concealed、visible → concealed、**concealed → visible** を実行できる（回数制限なし・理由不要・履歴は記録）。運営非表示（violation）中と置き換え済みは引き続き操作不可。運営の restore_display（代理再公開）は廃止。運営の解除（clear）後も営業本人の display_state は維持される。

既存の検証結果（35/35 PASS ほか）は旧仕様の履歴として保持する。影響する項目だけを再検証する。

### 適用（dev・ユーザー実施）
1. `supabase/migrations/20261225010000_review_moderation_self_republish.sql` を dev の SQL Editor で全文実行する（20261225000000 は再適用しない。関数2つの CREATE OR REPLACE のみ。データ・権限は変更されない）
2. PostgREST のキャッシュ再読み込み: `NOTIFY pgrst, 'reload schema';`（BUG-01 と同じ。関数の中身だけの変更でも念のため）
3. 本番では 20261225000000 → 20261225010000 の順に適用する（本番未適用）

### 再検証（最小限）
1. verification.sql の **B 全体を再実行**（B-08・B-14・B-17・B-18 が変更点。期待: `VERIFY_RESULT TOTAL=35 PASS=35 FAIL=0`）
   - B-08: 営業本人の再公開 → 同じ状態への変更の拒否 → 再非表示。本文・評価・集計総数が不変
   - B-17: 運営の restore_display は `invalid_action` で拒否され状態不変 → 解除後に営業本人が再公開できる
   - B-13: 運営非表示中の営業の操作は `admin_moderated`（旧のまま）
   - B-18: 履歴 7件（営業5・運営2）、`admin_restore_display` の記録なし
2. A・C・D・F は再実行不要（権限・構造は変更なし）。C は B 実行後の残存確認として任意
3. ブラウザ: ダッシュボードで非表示の口コミに「公開する」が出て再公開できること、運営非表示中はボタンがないこと、管理画面に「本人の非表示を公開に戻す」がないこと

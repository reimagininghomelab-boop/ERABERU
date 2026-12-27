# 口コミ管理・モデレーション 本番反映手順（2026-12-25 作成・2026-12-28 実行済み・成功）

- 対象: migration `20261225000000_review_moderation_3axis.sql` → `20261225010000_review_moderation_self_republish.sql`、アプリ（Vercel）、Edge Function `create-checkout-session`
- 実行者: すべてユーザー（本番 DB 操作・push・デプロイは Claude が行わない）。各段階の実行前に承認を取る
- 停止フラグ（UNLOCK_PAUSED / OFFERS_PAUSED / AI_INTRO_PAUSED / AI_CHAT_PAUSED / SEARCH_PAUSED）はすべて true のまま。この手順では変更しない
- 本番にテストデータを作らない。**verification.sql の B は本番で実行しない**（一時 INSERT を含むため）

## 実行結果（2026-12-28・成功）

commit 92e4cd7（旧 8c683a8）。migration 2本の適用・push・Vercel Ready・Edge Function デプロイ・本番 DB 検証（A・M-01・M-02・D）・スモーク（503 の HTTP 応答を含む）を完了。**予定外**: verification.sql 全文が実行され B も本番で走った（35/35 PASS・全ロールバック・C 残存 0。外部副作用は未検証）。**本番では B を実行しない**という本書の規則に反するため、今後は読み取り専用 SQL のみを直接提示する。省略: 営業詳細・ダッシュボード・QR 投稿画面・実投稿・実際の公開／非表示操作・PostgREST キャッシュ更新結果の確認。詳細は TODO.md。以下は実行前に作成した手順（記録として保持）。

## 2026-12-28 時点の本番の確認結果と改訂点

- 本番事前確認: **18/18 PASS**（2026-12-25）。対象 migration 2本の履歴登録なし
- 本番 create-checkout-session の配置済みコードに UNLOCK_PAUSED = true と 503 応答処理があることを確認済み。**実際の HTTP 応答は未検証**（6-3 で確認する）
- バックアップ（12-28 確認）: 最新 2026-12-27 04:15:57 JST・Physical backup 7世代・**PITR 無効**。取得時点: ユーザー 14・営業プロフィール 8・口コミ 0・同意記録 1・分類不能口コミ 0。取得後の新規: ユーザー 4・営業プロフィール 3・口コミ 0。**バックアップ後の既存データ更新は未確認**
- DB 全体の復元は、バックアップ後の新規登録データを失うため**最終手段**。第一の取り消しは migration のトランザクション失敗時の自動取り消しと、rollback（DB の個別取り消し＋アプリの Instant Rollback）
- **適用前権限の保存は未確認**（2 の項目 3。本番 P-06 の結果が保存済みかを確認し、未保存なら適用前に保存する）
- **順序の変更**: DB 適用の前にローカル commit を済ませ、DB 適用・検証の後に push する（push が Vercel の自動デプロイを起動するため。DB より先にアプリが出ないようにする）
- 訂正: 以前の報告の「新しい関数はすべて anon からも実行権限を外している」は不正確。**公開用の集計 RPC（get_salesperson_review_summary）は anon から実行可能**（詳細ページが anon キーで取得するため・仕様）。**操作系 RPC（salesperson_set_review_display・admin_moderate_review・get_my_salesperson_reviews・admin_get_review_states・is_salesperson_review_restricted）は anon から実行不可**。確認は SQL A-07

## 順序の理由（切替期間の影響）

**ローカル commit → DB 適用・検証 → push / Vercel → Edge Function の順に反映する。** 逆順は不可（push 後に DB がないと新アプリが動かない）。

- 新アプリと旧 DB の組み合わせは動かない。新しい RPC がないため、営業ダッシュボードの口コミ・管理画面・詳細ページの集計がエラーになる
- 旧アプリと新 DB の組み合わせ（DB 適用から Vercel Ready までの数分間）は許容範囲。DB 適用後は速やかに push する
  - QR 投稿は動く（投稿関数は変更していない）。新しい口コミは「未確認」になり、施主には表示されない
  - 旧ダッシュボードは status を見る。新しい口コミは非表示扱いになり、表示切替は失敗する（直接 UPDATE の権限を剥奪済み）
  - 旧管理画面の公開・非表示ボタンは直接 UPDATE のため失敗する。**この間は管理画面を操作しない**
  - 旧詳細ページの口コミ集計は表示されない（旧集計関数の実行権限を剥奪済み。取得失敗は非表示として扱う既存実装）
- 新しい Edge Function は新しい RPC（is_salesperson_review_restricted）を呼ぶため、DB の後に反映する。UNLOCK_PAUSED = true の間は早期に 503 を返すため、Edge Function の反映が遅れても影響はない

## 0. ローカル commit（DB 適用の前・ユーザー実施。push はしない）

対象: 変更 11 ファイル（TODO.md・src の 9 ファイル・supabase/functions/create-checkout-session/index.ts）と、新規の docs/review-moderation/・src/lib/reviewModeration.ts・migration 2本。**AGENTS.md は含めない。**
```
git add TODO.md src supabase docs/review-moderation
git status --short   # AGENTS.md が ?? のまま残り、ほかに ?? が無いことを確認
git commit -m "feat: review moderation 3-axis model, salesperson self-republish, unconfirmed restriction"
```
（コミットメッセージの末尾に、使用しているツールの指定する Co-Authored-By 行を付ける）

## 1. 事前確認（本番・読み取り専用）

本番の SQL Editor で `docs/review-moderation/precheck.sql` を実行する。

**P-00 の注記は本番では読み替える**: アドレスバーが `https://supabase.com/dashboard/project/jydawtmlshofviszztbu/...` であることを確認する（dev の `iesvkpkvuylkgqxdikbi` なら本番ではないため中止）。

| 項目 | 本番での期待 | 外れた場合 |
|---|---|---|
| P-01 status の分布 | visible / superseded のみ | **中止して報告**（hidden などがあると migration が中止される。運営の措置か営業の非表示かの分類を決める必要がある） |
| P-02 列 | 3軸の列がない。review_brand_name / review_brand_status がある（P1-12 適用済み） | 中止して報告 |
| P-03 同名オブジェクト | 0 行 | 中止して報告 |
| P-04 トリガー | 既存トリガーを把握する（dev との差を記録） | 通知などの副作用があるトリガーがあれば報告 |
| P-06 権限 | 適用前の権限を**記録として保存する**（取り消し時に使う） | — |
| P-07 / P-12 関数 | INSERT / UPDATE を含む関数はすべて SECURITY DEFINER で、所有者が postgres。submit_email_verified_review は service_role のみ、submit_authenticated_review は authenticated 可・anon 不可 | **中止して報告**（所有者が postgres 以外だと、再投稿時の status 更新がトリガーで拒否される） |
| P-13 | 0 行 | 中止して報告 |
| P-16 旧集計関数の参照 | 0 行 | 報告（実行権限の剥奪で壊れる DB オブジェクトがある） |
| P-17 link_anonymous_reviews_by_ip | 無効化済み（UPDATE なし。2026-12-22 確認済みの状態のまま） | 報告（今回とは別課題） |

## 2. バックアップと取り消しの準備

1. Supabase Dashboard → Database → Backups で、直近の自動バックアップがあることを確認する（プラン・PITR の有無は**未確認**。ここで確認する）
2. 適用前の状態を SQL Editor で取得し、CSV で保存する（個人を特定できる列は含めない）:
   ```sql
   SELECT id, salesperson_id, status, created_at FROM public.anonymous_reviews ORDER BY created_at;
   ```
3. 1 の P-06 の結果（適用前の権限）を保存する
4. 取り消しが必要になった場合: `docs/review-moderation/rollback.sql` の内容を本番用に確認してから使う。ただし、新アプリが新しい RPC を使うため、**DB だけを戻すと新アプリが動かない**。戻す場合は、アプリを 8c683a8 に戻す（Vercel の Instant Rollback）ことと組にする。履歴（review_moderation_logs）は消えるため、先に SELECT で退避する。権限は P-06 の記録にあった分だけ戻す

## 3. migration の適用（本番・ユーザー実施）

1. `20261225000000_review_moderation_3axis.sql` の全文を本番の SQL Editor で実行する（1つのトランザクションとして実行され、途中で失敗すればすべて取り消される）
   - 0 の事前確認で中止した場合（分類できない行がある）は、何も変更されていない。報告する
   - 11 の DO ブロックで「書き込み権限が残っています」と出た場合も、すべて取り消される。報告する
2. 成功を確認してから `20261225010000_review_moderation_self_republish.sql` の全文を実行する（関数2つの CREATE OR REPLACE のみ）
3. PostgREST のキャッシュを再読み込みする: `NOTIFY pgrst, 'reload schema';`（dev の BUG-01 PGRST202 の対策）

## 4. 適用後の確認（本番・読み取り専用）

1. verification.sql の **A**（A-01〜A-11）。期待: すべて PASS。A-09 は INFO（公開中の件数が適用前の visible の件数と一致すること）
2. 追加 migration の反映確認:
   ```sql
   SELECT p.proname,
          p.prosrc LIKE '%restore_display%' AS has_restore_display,
          p.prosrc LIKE '%display_state = ''concealed'' AND p_display_state = ''visible''%' AS allows_republish
   FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public' AND p.proname IN ('admin_moderate_review', 'salesperson_set_review_display');
   ```
   期待: admin_moderate_review は has_restore_display = false、salesperson_set_review_display は allows_republish = true
3. verification.sql の **D**（新旧集計の比較・参考）。期待: active の営業は、口コミがすべて公開の状態のため新旧で件数と平均が一致する。pending などは新集計が NULL（SQL Editor からは対象外になるため）
4. 実行しない: **B**（テストデータを作る）。F は書き込みはないが本番では不要（dev で PASS 済み）。C は B を実行しないため不要
5. E（監査ログ）は、本番で実際の操作が発生した後に任意で確認する

## 5. アプリの反映（push はユーザー実施。commit は手順 0 で済み）

1. commit は 0 で済んでいること（AGENTS.md は対象外）
2. DB 適用・4 の確認が完了してから push → Vercel のデプロイが Ready になることを確認する
3. Vercel の環境変数は変更しない（今回の変更で新しい環境変数はない）

## 6. Edge Function の本番反映（ユーザー実施）

1. 反映前に、Supabase Dashboard → Edge Functions → create-checkout-session で、本番に配置されている版の更新日を確認・記録する
   - 本番版には P1-9 の公開状態チェックが未反映（TODO.md の既存記録）。本番版に UNLOCK_PAUSED = true と 503 応答処理があることは配置済みコードで確認済み（2026-12-25）。実際の HTTP 応答は未検証
   - 今回の反映で、UNLOCK_PAUSED（503）・P1-9 の公開状態チェック・未確認制限（409）がまとめて本番に入る
2. デプロイ（project-ref の付け忘れに注意。CLI は本番にリンクされている）:
   ```
   npx supabase functions deploy create-checkout-session --project-ref jydawtmlshofviszztbu
   ```
3. 確認: 本番の詳細ページから開示を試す、または関数を呼ぶと **503（「プロフィール開示機能は現在準備中です」）**。Stripe Checkout は作られない

## 7. 本番のスモークテスト（テストデータを作らない）

| # | 確認 | 期待 |
|---|---|---|
| S-1 | 管理画面の口コミ一覧 | 既存の口コミが表示状態つきで表示される。ボタンは「運営として非表示にする」または「運営の非表示を解除する」のみ（「本人の非表示を公開に戻す」がない） |
| S-2 | 管理画面の KPI（手動更新） | 口コミの内訳（営業が公開・営業が非表示・営業が未確認・運営が非表示）が表示され、「取得件数が一致しません」の警告が出ない |
| S-3 | 公開中の営業の詳細ページ（ログインなし） | 口コミの集計（件数・平均・表示割合）が表示される。開示・相談は停止中の表示のまま |
| S-4 | 営業ダッシュボード（本番の運営用営業アカウントがある場合のみ） | 口コミ一覧が表示される。既存の口コミは「公開中」。操作はしなくてよい |
| S-5 | QR 投稿画面の表示 | 完了後の文言に「管理者が確認してから公開されます」がない（画面の表示だけを見る。本番で投稿はしない） |
| S-6 | Edge Function | 6-3 のとおり 503 |

- 運営非表示・解除の操作は、本番で実際に必要になった時に行う（スモークテストでは操作しない）
- 実投稿の確認（QR・ログイン済み施主）は dev でも未実施。本番でも PASS として記録しない

## 8. 運用上の注意（反映後）

- 反映後に届く新しい口コミは「未確認」で始まる。未確認が1件でもある営業は、有料開示・相談が制限される（停止中のため現時点では表示のみ）。有料化の前に、営業に「ダッシュボードで口コミを確認して公開・非表示を選ぶ」ことを案内する
- 既存の公開中の口コミは「公開」のまま移行される（営業の確認済みとして扱う）

## 9. 有料開示・相談の再開前に必須の残作業（この手順の対象外）

- 本物の create-checkout-session 内での未確認制限（409）の実動作確認（停止中のため未検証）
- /api/offers/create の未確認制限の実動作確認（停止中のため未検証）
- 相談の受諾機能を作る場合、受諾時に is_salesperson_review_restricted で判定する（現行コードに受諾操作がない）
- 決済の競合の暫定方針（未確認の口コミができる前に始まった決済は成功させる。できた後の新しい Checkout は拒否する）の詳細を決済改修時に決める

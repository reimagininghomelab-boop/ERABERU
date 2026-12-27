# ERABERU 実装TODO

## 2026-12-24 公開目標 残作業分類（2026-12-18 更新）

12月24日有料化を第一目標、安全な一般公開を最低目標とする残作業の分類。
相談機能（AIチャット・マッチング）及びAI紹介文の公開は、有料化の必須条件としない。

### A：安全な一般公開に必須

| 項目 | 状態 | 備考 |
|---|---|---|
| ~~利用規約ページ（コンテンツ整備）~~ | **完了** | 2026-12-18：事業者名・制定日・バージョン1.0反映済み |
| ~~プライバシーポリシーページ（コンテンツ整備）~~ | **完了** | 2026-12-18：事業者名・制定日・バージョン1.0反映済み |
| ~~特定商取引法表記（コンテンツ整備）~~ | **完了** | 2026-12-18：所在地（〒170-0013 東京都豊島区東池袋2丁目62番8号 BIGオフィスプラザ池袋1206）・事業者名・電話番号・連絡先反映済み |
| ~~問い合わせ窓口整備~~ | **完了** | ie.hitooshi@gmail.com 全ページ記載済み |
| ~~運営者情報ページ~~ | **完了** | 各法的ページのフッターに運営者情報記載済み（2026-12-18） |
| ~~TOP説明文の整備~~ | **完了** | 「得意分野で探す」「経験者の評価で評判を確認」に修正（2026-12-21） |
| ~~AIルート認証修正（A-1/A-2）~~ | **完了** | AI_CHAT_PAUSED=true 追加済み（2026-12-15） |
| ~~P1-9 commit・本番反映~~ | **本番 DB 適用完了（2026-12-21）** | migration #14 PASS（Phase 5）。コードの反映は Phase 7（別途承認） |
| ~~P1-10 STEP5-4 テストデータクリーンアップ~~ | **完了** | E2Eテスト口コミ・同意記録 残存0件（2026-12-17） |
| ~~P1-10-3-3 STEP6 最終報告~~ | **完了** | security-model.md・salesperson-verification-and-publishing.md 更新済み（2026-12-17） |
| ~~`buyer_style_averages` ビューの公開前確認~~ | **確認完了・公開の妨げにならない（2026-12-21）** | 本番の実測: 通常のビュー（relkind=v・reloptions null）・参照元は contract_reviews だけ・is_updatable / is_insertable_into ともに NO・ルール0件・トリガー0件・承認済みで review_styles が NULL でない口コミを営業ごとに集計・0行。書き込み系の権限は実際には使えず、PostgREST からは DDL も実行できない。現行コードは参照していない（e56aff5 で削除済み）。→ 権限の整理は公開後の改善事項（下の「公開後改善」を参照） |
| ~~Storage のプロフィール画像アクセス制御の是正（公開前必須）~~ | **完了・本番 DB 適用済み（2026-12-21）** | 本番に残っていた PERMISSIVE の SELECT ポリシー `Public read profile images`（TO public）により、購入者限定の制御が実質的に無効になっていた（本番のオブジェクトは0件で漏えいなし）。追加 migration `20261221000000_restrict_profile_image_access.sql` で、このポリシーを削除し、`storage_buyer_can_read_profile_image` に active かつ affiliated の判定を追加した。dev 検証は4工程 PASS（動的検証 11/11）、本番適用後の構造確認も PASS（ポリシー5件・読み取り許可は予定の2件・関数 ACL を維持・バケットは private・件数は変化なし）。旧コード・新コードとも署名付き URL（300秒）だけを使うため影響なし。手順・結果は production-deployment-plan.md §12-2。migration と検証 SQL は未コミット |
| ~~P1-10-5 本番反映（DDL→データ→RPC/トリガー→CHECK）~~ | **本番 DB 適用完了（2026-12-21）** | migration #1〜#13・#6b PASS（Phase 2〜4）。コードの反映は Phase 7（別途承認） |
| P1-10-6 本番検証 | DB 部分完了（2026-12-21） | migration ごとの適用後確認は全件 PASS。画面・API の確認は Phase 8 の本番スモークテストで行う |
| ~~P1-12 commit・本番反映~~ | **本番 DB 適用完了（2026-12-21）** | migration #15（BUG-02 修正を含む）・#16 PASS（Phase 6）。修正した #15 は未コミット。コードの反映は Phase 7（別途承認） |
| ~~dev統合検証（cross-cutting権限・制約確認）~~ | **完了** | V-01〜V-14 PASS（2026-12-15）+ S-01〜S-18 PASS（2026-12-17） |
| ~~dev最終E2E検証~~ | **完了** | E-01〜E-21・E-残1〜5 全PASS（2026-12-17）。停止フラグ4項目 HTTP 503実動作確認・通信秘匿確認済み。UNLOCK_PAUSED Edge Function実動作は本番反映準備へ移管 |
| 施主登録時の利用規約・同意確認機能 | **dev検証完了** | フロント同意チェック（施主・営業）・user_metadata記録・営業API検証追加（2026-12-17）。dev検証PASS：規約リンク・未同意制限・新規登録・OTP再送・メアド変更時リセット・既存ログイン非表示・DB保存3/3・API未同意拒否HTTP 400。制約: user_metadataはユーザー変更可・施主はAPI迂回可能・認証/課金判定には不使用。公開後: 同意記録の改ざん防止・施主登録のサーバー側同意制御 |
| ~~[BUG-01] 施主口コミ版数不一致~~ | **修正完了・dev検証PASS（2026-12-20）** | migration #15 直接修正 + fix migration #16 (20261218) 追加。dev検証結果: phase=after_start / source=authenticated_user / status=visible / terms_version=terms_1.0 / privacy_1.0 / review_consent_2026-06-11 / user_id_matches=true / has_ip=true / has_ua=true。RPC側不正バージョン拒否: authenticated模擬DOブロック → invalid_consent_version PASS（他エラー混入なし）。API側: route.ts定数（TERMS_VERSION=terms_1.0）コード確認済み・RPC実測と区別記録。クリーンアップ: 検証用口コミ2件・同意記録0件（ID完全一致削除確認）。**本番 DB の修正完了（2026-12-21 #15・#16 PASS）**。ただし、稼働中の旧コード（dff3e2d）は旧定数を送るため、**Phase 7 のデプロイ完了までは、ログイン済み施主の口コミ投稿が失敗する一時的な不整合が残る**（本番に投稿資格を持つ施主はおらず実害なし）。次工程: Phase 7 → 本番スモークテスト |
| ~~[BUG-02] 本番の関数用デフォルト権限により #15 の自己検証が失敗~~ | **修正完了・本番 DB 適用完了（2026-12-21）** | 本番の関数用デフォルト権限（postgres / public スキーマ）が anon に EXECUTE を付与するため、#15 の get_review_target_brand に anon が残り ASSERT が失敗する問題。本番未適用の #15 に `REVOKE ALL … FROM anon` を1文追加して適用し、anon false を確認（P6-03 PASS）。修正ファイルは未コミット（Phase 7 の前にコミットが必要）。詳細は production-deployment-plan.md §10 |
| ~~[BUG-03] QR 口コミの投稿者の誤紐づけ（一般公開前必須）~~ | **完了（2026-12-22・本番を含む）** | Phase 8 の A-14 で発見。原因は、QR 画面の Magic Link 経路が、既存のセッションを認証したメールと照合せずに採用していたことと、QR 経路に自己口コミの防止がなかったこと。f58ebc9 で修正し（DB の変更なし）、dev 検証 V-1〜V-8・本番の IP 紐づけの確認・本番での再テスト P-1〜P-4 がすべて PASS（P-1 の口コミ 1956feba-… が buyer01 に紐づき、同意記録とメールハッシュも整合）。旧 A-8b の口コミなど本番のテストデータは、後片付けの手順で削除する（準備済み・別途承認）。詳細は [phase8-smoke-test.md](./docs/launch-prep/phase8-smoke-test.md) の BUG-03 の節 |
| 本番反映前のユーザー確認 | **本番 DB migration 18本完了・Phase 7 デプロイ完了（2026-12-21）** | Phase 7: commit 19b27d7 を main に fast-forward で統合し push、Vercel Production Ready（Commit 19b27d7）。BUG-01 の一時的な不整合は解消。次は Phase 8 の本番スモークテスト。当初予定の17本（#1〜#16・#6b）と追加の1本（#18 プロフィール画像の閲覧制御）がすべて PASS。**現時点で把握している、一般公開前に必須の DB 修正はすべて完了**。残り: 修正分のコミット → Phase 7（main への統合・Vercel デプロイ、別途承認）→ 本番スモークテスト。停止フラグ4件は true のまま維持する。手順は [production-deployment-plan.md](./docs/launch-prep/production-deployment-plan.md) |
| ~~Phase 8 本番スモークテスト（技術的な必須検証）~~ | **完了（2026-12-23）** | A-2〜A-14 PASS・BUG-03 完了（本番を含む）。本番のテストデータは削除済み（C-1 → D-1〜D-3 → C-2 すべて PASS。保護対象5件を保持。C-2: auth_users=5・salesperson_profiles=1・anonymous_reviews=0・review_consents=1・image_objects=0）。法的ページの日付は 2026-12-23 に決定（制定日＝正式な適用開始日＝2026-12-24、別の行・再同意機能・コード修正はなし、公開前の同意記録は保持）。**営業向けの一般公開が可能な状態（2026-12-23 判定）。実際の公開日は別途記録する**。詳細は [phase8-smoke-test.md](./docs/launch-prep/phase8-smoke-test.md) |
| 本番統合E2E（Stripe・QR口コミ・登録フロー） | 未完 | — |

### 依存関係セキュリティ修正（2026-12-17 完了）

| 項目 | 結果 |
|---|---|
| next | 16.2.1 → **16.5.2** (Active LTS) |
| eslint-config-next | 16.2.1 → 16.5.2 |
| npm audit 全依存 | 22件 → **0件** |
| npm audit 本番依存 | 9件 → **0件** |
| TypeScript型チェック | PASS |
| 更新起因lintエラー | なし（既存87件は公開後対応） |
| dev起動・主要10ページ | HTTP 200確認 |
| commit | fea58b9 (migration/pc-backup) |
| 本番反映 | **未反映**（P1-9/10/12と同時） |
| 本番ビルド検証（npm run build） | **PASS**（2026-12-17 Next.js 16.5.2 ビルド確認・32ページ全生成） |

後続確認事項（ユーザー操作）：
- ~~Vercel Settings → General → Node.js Version が 20.x 以上か確認~~ → **24.x 確認済み（2026-12-18）**
- ~~Vercel Environment Variables → Preview のスコープ確認~~ → **NEXT_PUBLIC_SUPABASE_URL / NEXT_PUBLIC_SUPABASE_ANON_KEY / SUPABASE_SERVICE_ROLE_KEY / OPENAI_API_KEY を Production 限定に変更・Preview Branch Tracking OFF（2026-12-18）**。その他の変数のスコープは未確認

### B：有料化に必須（A完了後）

**事業方針（2026-12-23）**: 2026-12-24 は営業向けの一般公開（営業登録・口コミ収集を優先）。有料開示とエンドユーザー向けの有料サービスは 2027年の年明けの開始を目指す。停止フラグ4件は true のまま。有料化の前に phase8-smoke-test.md の B-1〜B-5（Edge Function の再デプロイ、Stripe の E2E、購入済み施主の画像アクセス、開示後の表示、相談とログイン済み口コミの E2E）を行う。

| 項目 | 状態 | 備考 |
|---|---|---|
| Stripe有料開示フロー本番動作確認（テストカード） | 未完 | 決済→webhook→開示のE2E |
| Edge Function create-checkout-session 本番再デプロイ | 未完 | 本番版に P1-9 の公開状態チェック（safe view 不在で 403）が未反映。UNLOCK_PAUSED=true の間は影響なし・解除前に必須 |
| ~~Vercel Pro 移行~~ | **完了** | 2026-12-18 ユーザー確認済み |

### D：事業準備（非エンジニアリング）

| 項目 | 状態 | 備考 |
|---|---|---|
| ~~バーチャルオフィス契約・所在地確定~~ | **完了** | GMOバーチャルオフィス契約済み・所在地確定・特商法ページ反映済み（2026-12-18） |
| 事業専用端末確保 | 未完 | — |
| povo2.0 新規契約（事業専用番号取得） | 未完 | 電話番号開示体制の整備のため |
| 電話番号開示体制の整備 | 未完 | 特商法に基づく請求時の開示対応。**有料化の必須条件** |
| Stripe本番環境有効化 | **中断中** | 顧客サポート電話番号の登録画面で中断。事業専用電話番号取得後に再開 |
| Stripe test/live環境・Price ID確認 | 未確認 | Price ID: `price_1TJaCs2NjGKceYcpO5dp3nS2`（create-checkout-session にハードコード）。test/live の確認は Stripe Dashboard で要 |
| Stripeの事業者情報掲載要件確認 | 未確認 | 有料化前に必須 |
| Vercelプロジェクト名称変更 | 公開後移管 | — |

### C：公開後対応可能

P1-1・P1-2・P1-3・P1-4・P1-6・P1-7・P1-8・P1-11・P1-13・P1-14・P2-ADMIN・サイト理念ページ・営業登録メリットページ・独自ドメイン・P3-1・ERUコイン・ヘッダー「マイページ」改称・施主マイページ機能拡充

**備考**: P1-2（口コミモデレーション）・P1-6（認証省略確認）・P1-13（不正投稿対策）はセキュリティに関わるが、現行のQR+メール認証+admin手動管理で一般公開は可能。重大な個人情報・同意・公開制御上の問題が発見された場合のみAに昇格する。

**開発優先順位（2026-12-25 更新・有料化に向けた方針）**:
1. 事業専用の電話番号・Stripe 本番の準備（事業側で並行して進める。クリティカルパス）
2. 口コミ非表示機能（hide_own_review）の復旧（施主向け一般公開の前に必須）→ 口コミ管理・モデレーション（3軸）として本番反映完了 2026-12-28（下記）
3. webhook の安全性の改善（保存失敗時に 200 を返さない・再送と復旧の手順）
4. 返金・問い合わせ対応の整備
5. 決済機能・Edge Function の整備（Price ID・本番の環境変数・create-checkout-session の再デプロイ・テスト決済の通し確認）
6. 営業検索の再開の準備（SEARCH_PAUSED。再開前に検索とマッチングの流れを通しで確認）
7. 有料化前の統合検証（phase8-smoke-test.md の B-1〜B-5）
8. 施主向けの一般公開と有料化
9. P5：保留・再評価（上記）
10. P1：有料化後に再検討
11. P2：保留
- AI 機能・相談機能は停止を継続する。運営者自身と動作検証の協力者の決済は、初回有料開示の事業 KPI に含めない

**口コミ管理・モデレーション（3軸モデル）（2026-12-28 本番反映完了・commit 92e4cd7）**:
- **本番反映完了（2026-12-28・最終判定: 成功）**: 本番 jydawtmlshofviszztbu・main・commit 92e4cd7（旧 8c683a8）。migration 20261225000000・20261225010000 適用成功／push 成功／Vercel Production Ready（13秒）／create-checkout-session 本番デプロイ成功
  - **完了（本番DB）**: 事前確認 18/18 PASS・分類不能 0件／A-01〜A-08 PASS・A-09 全状態 0件・A-10/A-11 PASS／M-01（代理再公開の廃止）PASS・M-02（営業本人の再公開）PASS／D 営業8名（active 6 は新旧一致・pending 2 は仕様どおり NULL）
  - **予定外**: verification.sql 全文が本番 SQL Editor で実行され、dev 限定の B も実行された（TOTAL=35 PASS=35 FAIL=0・最後の例外で全ロールバック・C の test_reviews / test_qr_reviews / orphan_logs / test_logs はすべて 0件）。外部への副作用までは検証していない。**今後の本番 SQL は読み取り専用のものだけを直接提示し、書き込みを含む検証 SQL と混在させない**
  - **完了（スモーク）**: 管理画面・運営KPI（口コミ4分類）・DB 結果と KPI の一致・営業検索の準備中表示・Edge Function の配置済みコード確認（UNLOCK_PAUSED=true・P1-9 の公開状態チェック・未確認制限の反映）・HTTP POST で 503「プロフィール開示機能は現在準備中です」
  - **省略・未確認（PASS と扱わない）**: 営業詳細ページ・営業ダッシュボード・QR 投稿画面・QR／ログイン済み施主の実投稿・本番での実際の公開／非表示操作・PostgREST キャッシュ更新の実行結果
  - KPI（12-28 01:17 JST）: 営業 8（会社メール認証済み 7・公開設定 ON 8・公開条件充足 6＝active 6・pending 2）・口コミ 0・保有営業 0
  - 安全管理: 停止フラグ5種 true 維持・PITR 無効・最新確認済みバックアップ 2026-12-27 04:15:57 JST（取得後の新規ユーザー 4・営業 3）・DB 全体の復元は最終手段・事前確認結果はリポジトリ外に保存済み・復旧用記録と AGENTS.md はコミット対象外
  - **有料開示・相談の再開前に必須**: 決済経路の未確認制限・営業公開状態チェックの実動作検証／相談 API の未確認制限の実動作検証／決済競合の処理方針の確定／相談受諾機能の実装時に未確認制限を追加／営業詳細ページの確認／ログイン済み施主の口コミ投稿経路の回帰検証（既存の後続課題も維持）
  - **次工程**: 営業詳細・ダッシュボード・QR 投稿画面の本番での表示確認（実データを変えない範囲）→ 決済・相談再開に向けた上記の検証と方針確定
- 手順: dev [dev-verification-runbook.md](./docs/review-moderation/dev-verification-runbook.md)（完了）／本番 [production-release-runbook.md](./docs/review-moderation/production-release-runbook.md)（**未実行**。DB → push / Vercel → Edge Function の順。本番では verification.sql の B を実行しない）。DB 操作・SQL・デプロイ・push はユーザーが行う
- 仕様の正本: 2026-12-25 運営確定仕様＋同日の仕様変更（営業本人の再公開を許可・運営の restore_display 廃止）。3軸 = display_state（unconfirmed / visible / concealed）・moderation_state（none / violation）・review_state（active / superseded）。status は3軸から導出する互換列（BEFORE トリガー＋CHECK 制約）
- migration（本番では順に適用）: [20261225000000_review_moderation_3axis.sql](./supabase/migrations/20261225000000_review_moderation_3axis.sql)（status が visible / superseded 以外の行があれば中止。visible → visible/none/active、superseded → unconfirmed/none/superseded）→ [20261225010000_review_moderation_self_republish.sql](./supabase/migrations/20261225010000_review_moderation_self_republish.sql)（関数2つの CREATE OR REPLACE のみ）
- 状態変更は RPC のみ: salesperson_set_review_display（営業本人。unconfirmed→visible/concealed・visible→concealed・concealed→visible。運営非表示中・置き換え済みは不可）／admin_moderate_review（violate・clear のみ・理由必須・display_state を変えない）。anonymous_reviews の INSERT/UPDATE/DELETE/TRUNCATE を anon・authenticated から剥奪（列権限の UPDATE (status) も剥奪）。3軸の列は authenticated に SELECT を付与しない。旧集計関数 get_salesperson_review_stats(uuid) は削除せず EXECUTE を剥奪
- 履歴: review_moderation_logs（追記専用・RLS 有効・クライアント権限なし）。過去の admin_restore_display の記録と CHECK 制約は保持（dev に旧仕様の記録 1件。削除しない）
- 参照: get_my_salesperson_reviews／admin_get_review_states／get_salesperson_review_summary（anon 可。対象は active・所属あり・公開 ON または開示済み、または営業本人）／is_salesperson_review_restricted
- 未確認制限（有効な未確認が1件以上）: Edge Function create-checkout-session・/api/offers/create でサーバー側判定（取得失敗は拒否）。画面でも表示を切り替える（停止フラグが優先）
- 投稿画面: 「投稿された口コミは管理者が確認してから公開されます。」「確認後に公開されます。」を削除（同意バージョン review_consent_2026-06-11 は変更なし）
- **完了（dev・2026-12-25 ユーザー実施）**: precheck P-00〜P-17／migration 2本の適用／SQL A 全項目問題なし／B `TOTAL=35 PASS=35 FAIL=0`（新仕様で再実行）／C 残存 0／D active の新旧一致・pending は NULL（対象条件どおり）／E 11件・すべて authenticator 経由・missing_actor 0・admin_without_reason 0／F PASS／Edge Function の dev デプロイ／ブラウザ: 営業ダッシュボード・管理画面・KPI（手動更新で反映。自動更新は対象外）・営業本人の非表示→再公開→再非表示・運営非表示→解除・本文と評価の保持
- **dev のエラー（再発なし・原因は推定で断定しない）**: PGRST202（スキーマキャッシュの可能性。`NOTIFY pgrst, 'reload schema';` 後に再発なし）／管理画面の Unterminated regexp literal（再現せず。.next 削除・再起動後に再発なし）
- **最終レビュー（2026-12-25・Claude）**: 変更コードと migration 2本を確認し、重大な問題なし。代理再公開ボタンの削除・施主の集計と閲覧範囲・投稿者に措置を伝えない設計・停止フラグ（5種すべて true）・既存機能への影響（旧アプリと新 DB の切替期間を含む）はコードで確認。修正は migration 冒頭の状態コメントのみ（SQL の処理は変更なし）。tsc 0・ユニットテスト 13+11 PASS・本番相当ビルド PASS（.env なしの一時 worktree・32ページ）
- **省略（運営判断・PASS と扱わない）**: QR の実投稿、ログイン済み施主の実投稿、運営非表示中の営業画面の実機確認、Edge Function の一時関数による未確認制限の分離確認
- **未検証（PASS と扱わない）**: 本物の create-checkout-session 内の未確認制限（409）と /api/offers/create の制限（停止フラグにより到達しない）、本番での全項目
- **本番の Edge Function（2026-12-25 確認）**: 配置済みコードに UNLOCK_PAUSED = true と 503 応答処理あり（実際の HTTP 応答は未検証）。P1-9 の公開状態チェックは未反映。今回の反映でまとめて入る（手順書 6）
- **本番反映直前の確認（2026-12-28）**: 本番事前確認 18/18 PASS（12-25）・migration 2本の履歴なし・最新バックアップ 2026-12-27 04:15:57 JST（Physical 7世代・**PITR 無効**）・取得時 ユーザー 14／営業 8／口コミ 0／同意 1／分類不能 0・取得後に新規ユーザー 4・営業 3・口コミ 0。バックアップ後の既存データ更新は未確認。DB 全体の復元は新規登録を失うため最終手段。**適用前権限の保存は未確認**。最終レビュー以降のコード変更なし・停止フラグ5種 true・HEAD = origin/main = 8c683a8。**手順の順序を変更: ローカル commit（AGENTS.md 除外）→ DB 適用・検証 → push → Edge Function**。訂正: 集計 RPC get_salesperson_review_summary は anon 実行可、操作系 RPC は anon 実行不可（以前の「すべて anon から外している」は不正確）
- **後続課題（今回の対象外）**:
  - **決済再開前に必須**: 決済経路での未確認制限の実動作確認、決済の競合の詳細（暫定方針: 未確認口コミの発生前に開始された決済は成立・発生後の新規 Checkout は拒否。既存 Checkout の有効期間・再利用・返金・利用条件への記載）
  - **相談再開前に必須**: /api/offers/create の未確認制限の実動作確認。相談の受諾機能を作る場合は受諾時に同じ RPC で判定する（**未実装**）
  - ログイン済み施主の投稿の回帰確認（公開後の最初の該当投稿で確認）
  - link_anonymous_reviews_by_ip の整理（下記「公開後改善」）
  - 旧 QR 投稿関数の旧4引数・5引数版の整理
  - 管理者判定の一元化（auth.email() と UUID の混在）
  - 有料化前に、営業へ「ダッシュボードで未確認の口コミを公開・非表示にする」ことを案内する（未確認があると有料開示・相談が制限されるため）
- **有料化前に必要（記録のみ・未実装）**:
  - 決済中の競合（2026-12-25 暫定方針を採用）: 未確認口コミの発生前に開始された決済は成立させる。発生後の新規 Checkout 作成は拒否する（実装済み・dev 未検証）。**決済基盤の改修時に必ず検討する**: 既存 Checkout の有効期間・再利用・競合・返金の扱い、利用条件への記載
  - 有料開示の仕様（¥1,000／営業1名・現時点の情報・有効期間1か月・非表示口コミは対象外・期間中に公開された口コミは閲覧可・自動更新なし）。有効期限の実装は決済改修と合わせる
  - 投稿者への説明: 投稿フォームの注記「投稿された口コミは管理者が確認してから公開されます。」を削除した（2026-12-25 ユーザー指示。同意文言の外の注記のため同意バージョン review_consent_2026-06-11 は変更なし）。投稿完了画面の「確認後に公開されます。」も削除（2026-12-25 ユーザー指示。「口コミを受け付けました」「ご協力ありがとうございました。」は維持）
  - 口コミ専用の問い合わせ窓口（予定）。現状は既存の運営連絡先を案内し、存在しない URL は置かない
- 別論点（記録のみ）: 第三者の個人情報を含む口コミについて、営業本人に見せる範囲を制限する仕組み（現状は運営非表示にしても営業本人には本文が見える）／投稿者に確認・修正を依頼する仕組み（将来）

**計測基盤 P3・P4（2026-12-25 本番反映完了・commit 8ae807a）**:
- 本番反映（2026-12-25）: 8ae807a を main に fast-forward で統合して push し、Vercel Production Ready を確認。DB の変更・migration・環境変数の変更はなし。本番の確認（ユーザー実施）: 管理画面の KPI の表示・数値・再集計が PASS、営業検索の準備中表示が PASS
- **本番で実機未検証（PASS と扱わない）**: 営業ダッシュボードに追加した UI（QR カードの案内・依頼文）、新規営業登録の完了画面の案内、suspended・rejected など特殊な status での QR 表示条件。本番にテスト営業を作らない方針のため。根拠は dev の検証とコードレビュー。実営業の利用時や P5 で確認する
- P4 営業向けオンボーディング: ダッシュボードの QR カードに「任意」の表示、投稿手順・依頼時のお願い（折りたたみ）、口コミ依頼文のひな形とコピー機能を追加。「会員登録なしで」の文言を修正。登録完了画面に「口コミの受付【任意】」の案内を追加。QR の受付条件は src/lib/reviewRequest.ts（DB の QR 口コミ RPC と同じ pending / active / admin_hidden）
- P3 管理画面の運営 KPI: src/components/AdminKpiSummary.tsx・src/lib/adminKpi.ts。既存の管理者 RLS の範囲でブラウザから取得し、集計に要る列だけを読む（新規 DB・API・関数なし）。count: 'exact' と range で全件を取得し、総件数と一致しない場合・取得エラーの場合は警告を表示する（0件として表示しない）。JST・週は月曜始まり。テストデータを含み、anonymous_reviews のみ（contract_reviews は含まない）
- 営業検索の停止フラグ SEARCH_PAUSED を src/lib/featureFlags.ts に共通化（検索画面と KPI の注記で共用）
- dev 検証（2026-12-25 ユーザー実施）: SQL ①（KPI 照合・status 内訳・列権限・RLS）②（アカウント選定）③（非管理者の RLS：自分のプロフィール 1件・他営業 0件・自分の口コミ 3件・他営業の口コミ 0件）すべて PASS。管理画面と SQL の集計が一致（営業 10・公開条件充足 5 = safe view 5・累計投稿 10・最新版 9・保有営業 4 / 40%）。ブラウザ確認: KPI 表示・再集計・非管理者のアクセス制限・QR カード・任意性の表示・手順と注意事項・依頼文（会社名・氏名・URL の反映）・コピー・スマートフォン幅・検索の準備中表示が PASS。最初に実行した SQL（営業3・口コミ0）は本番で実行した可能性が高いため不採用
- **dev で実機未検証（PASS と扱わない）**: 登録完了画面の「口コミの受付【任意】」（新規営業登録テストはユーザー判断で省略。コードレビューで代替：追加は表示だけで登録処理は変更なし・所属あり／無所属とも status = pending で表示）、suspended / rejected の QR 非表示（コード上、既存条件と一致することで代替）
- 自動検証: tsc 0・ESLint 新規 0／既存ページは HEAD と同数・本番相当ビルド（.env*.local のない一時 worktree で dev の NEXT_PUBLIC_* のみ）webpack・Turbopack とも PASS（32ページ）
- ユニットテスト 11件: [docs/launch-prep/p3-p4-kpi-unit-test.mjs](./docs/launch-prep/p3-p4-kpi-unit-test.mjs)（`node docs/launch-prep/p3-p4-kpi-unit-test.mjs`。JST 境界4・営業 KPI 1・口コミ KPI 4・QR 受付条件 1・依頼文 1）
- 既知の制限（公開後改善）:
  - 既存の管理画面の一覧（担当者管理・口コミ）は Supabase の取得上限（既定1,000件）でページ分割していない。KPI パネルは対策済み
  - 管理者判定の方式が混在している: 画面の表示制御は ADMIN_EMAILS（メールアドレス、Header.tsx・admin/page.tsx）、DB のトリガー block_status_self_approve は管理者 UUID、管理者 RLS は auth.uid() と auth.email() が混在（2026-12-25 dev の SQL ①の5で確認）。営業プロフィールの主要な管理者権限は auth.uid() 基準、匿名口コミ（anonymous_reviews）の管理者権限と一部の QR 関連の管理者権限は auth.email() 基準。ポリシー定義は migration になく、RLS は変更していない。実際の境界は RLS とトリガー。方式の整理と docs/security-model.md への記録は既存の「ADMIN_EMAILS 環境変数化」と合わせて行う
- **計測基盤 P2（詳細な行動分析）: 保留**。利用者数・口コミ数が増えるまで着手しない（2026-12-24 判断）

**P5：管理者向け営業ダッシュボード閲覧機能（2026-12-25 事前調査完了・実装保留）**:
- 目的: 本番にテスト営業を追加せず、既存営業の画面表示を確認する／KPI へのテストデータ混入を防ぐ／運営管理と問い合わせ対応を効率化する
- 調査結果: ダッシュボード（約1,630行）は本人の user_id で全データを取得する。書き込みは、ブラウザから Supabase へ直接行うもの（公開設定・QR 再発行・プロフィール・画像・口コミ状態）と、API 経由（会社情報・確認メール。呼び出した本人のプロフィールだけが対象）に分かれる。管理者は管理画面ですでに全営業の情報（QR トークン・会社メール・相談の連絡先を含む）を取得できるため、閲覧モードで見せる情報が権限を超えることはない。管理者の更新権限は RLS にすでにあり、DB だけで閲覧専用を強制する手段はない。管理者によるプロフィール画像の読み取り権限は【未確認】（migration に見当たらない）
- 方式の候補（いずれも採用は未確定）: A 既存ダッシュボードへの閲覧モード追加（約2.5〜3日・ハンドラー約10個の判定と回帰確認が必要）／B 書き込み処理を持たない管理者専用画面（約1.5日・二重管理になる）／C 表示部品の共通化（約5日以上）。将来は「書き込みを持たない管理者専用画面 + 既存の表示部品の共通化」の組み合わせも検討する
- 保留の理由: DB 側で閲覧専用を強制できずアプリ側の制御に依存する／既存の営業ダッシュボードに影響する／実装と検証に約2.5〜3日かかる／有料化の必須項目より優先度が低い
- 再検討の条件: 営業からの問い合わせや不具合調査が増えたとき／運営管理上の具体的な必要が生じたとき／有料化に必要な開発が完了したとき
- 保留中の代替手段: 管理画面の KPI と担当者管理、dev の同じ状態のテスト営業、実営業に画面を見てもらう

**計測基盤 P1：登録流入経路の計測（2026-12-25 記録・未実装）**:
- 採用候補は Vercel Web Analytics の**サーバー側イベント送信**（`@vercel/analytics/server` の `track()`）。ブラウザにスクリプトを置かず、ページビューを送らない。LP の `utm_source` を許可リストで正規化した値（`src`）だけを属性として送り、DB には保存しない
- 実装前に必要なこと:
  - パッケージがサーバー側で送る内容（リクエストヘッダー・URL などを自動で付けるか）をソースで確認する
  - 本番の前に、送信内容を手元で検証する（`fetch` を差し替えたテストで、送り先と本文を記録して確認する。Preview 環境は Deployment Protection により 401 になるため、手元の検証を正とする）
  - 登録処理を遅らせない・計測のエラーで登録を失敗させない（送信の完了を待たず、例外は握りつぶす）
  - 重複イベントを防ぐ（新規 INSERT が成功したときだけ送る。OTP の再送・再送信では送らない）
  - 計測だけを独立して止められる停止フラグを設ける
  - プライバシーポリシーの外部サービス一覧（Vercel の用途に「アクセス解析」を書き足すか）と、電気通信事業法の外部送信規律の確認
- 費用: Pro に含まれる独自イベント（属性2つまで・$0.03 / 1,000件）。UTM の集計画面（Web Analytics Plus +$10/月）は使わない

**公開後改善（追加 2026-12-21）**:
- 管理者メールアドレス直書き（ADMIN_EMAILS）を環境変数化（Header.tsx・admin/page.tsx・AI API 2ルート）。現状はサーバー側認可（AI ルート）と RLS（admin DB 操作）が実際の認可境界のため機能上の問題はない
- admin/page.tsx の管理者 RLS ポリシーの判定方式を docs/security-model.md に記録する（2026-12-25 dev 確認: auth.uid() と auth.email() が混在。営業プロフィールの主要な管理者権限は auth.uid()、匿名口コミと一部の QR 関連の管理者権限は auth.email()。統一するかは別途判断）
- **link_anonymous_reviews_by_ip(text)（別課題・2026-12-25 記録）**: SECURITY DEFINER・anon / authenticated / service_role から実行可能（dev で確認）。呼び出し元は /api/review/link-to-user ← login 画面（QR 経由ログイン後）。本番は 2026-12-22 に無効化（常に 0・UPDATE なし）を確認済み。dev の定義は未確認（precheck P-17 で確認する）。現行の口コミの ip_address には実 IP ではなく 'email_verified' / 'authenticated_user' が入るため、仮に IP 照合の本文が有効なら、任意の値の指定で他人の口コミを自分に紐づけられる恐れがある（本番は無効化済みのため現時点の実害は確認されていない）。対応: anon の EXECUTE 剥奪、関数の DROP と呼び出しの削除（既存 P1-6）。口コミ管理の migration とは無関係
- `buyer_style_averages` ビューの不要な権限を剥奪する（`REVOKE ALL ON TABLE public.buyer_style_averages FROM anon, authenticated;`）。現行コードでは使っていないが、作成者の権限で動くため参照元（contract_reviews）の RLS を迂回して読める権限が残っている。本番は0行で、contract_reviews への新規投稿経路もないため公開の妨げにはならない（2026-12-21 本番確認）。ビューそのものの削除も検討する
- **別案件（2026-12-22 Phase 8 で発見・仕様不具合とは断定しない・要調査）**:
  - 営業登録まわりの案内文が、手動承認を前提としているかどうか（承認待ちの説明・自動承認との関係）
  - 未登録の会社を選んだとき、および会社メールのドメインが一致しないときの案内
  - 口コミ投稿完了画面の「公開」に関する文言。口コミ自体の公開ステータス（status=visible）と、営業本人・一般の施主に実際に表示される条件（営業が公開中かどうかなど）を区別して整理する
  - 登録済みの施主にも「無料会員登録」ボタンが表示される
- **口コミの真正性（BUG-03 の対象外・公開後に検討。2026-12-22）**: BUG-03 では、対象営業本人のアカウント・ログイン用メール・現在の会社メールからの投稿だけを拒否する。次の5件は公開後に検討する
  - 別のメールアドレスを使った自己口コミの検知（過去の会社メールを含む）
  - 知人や友人に口コミの投稿を依頼する行為の検知
  - 営業同士の相互評価の検知
  - AI による不正な口コミの検知と、施主としての真正性の分析
  - 新たな本人確認の制度の導入
- **公開後の最初の該当投稿で確認**: ログイン済み施主の口コミ投稿（BUG-01）の本番 E2E。公開前の本番 E2E は省略（2026-12-21 ユーザー了承）。投稿の成功・review_consents の terms_1.0 / privacy_1.0 / review_consent_2026-06-11・source=authenticated_user を確認する（docs/launch-prep/phase8-smoke-test.md）
- **実営業の参加時に確認**: 会社ドメインが一致するメールでの企業認証（is_verified=true・pending から active への自動遷移）。Phase 8 ではドメイン不一致の送信・受信・リンク認証だけを確認する
- 今後の migration で関数・ビューを新規作成するときは、PUBLIC に加えて anon からも明示的に権限を剥奪する（本番の既定の権限付与が anon / authenticated に付くため。BUG-02 参照）

**公開後改善（追加 2026-12-17）**:
- ヘッダーの「相談・口コミ管理」を「マイページ」に変更（施主・営業共通のナビ文言整理）
- 施主マイページの機能拡充（開示履歴・口コミ一覧・アカウント設定など）

### 停止フラグ解除条件（各フラグ独立判断）

- **UNLOCK_PAUSED → false**: P1-9本番反映後（有料開示セキュリティ修正の適用が前提）。加えて、プロフィール画像の閲覧制御の是正（migration `20261221000000`）が本番に適用済みであること（2026-12-21 適用済み）。加えて、口コミモデレーション migration（`20261225000000`・`20261225010000`）の本番適用と、未確認制限を入れた create-checkout-session の再デプロイ、決済経路での未確認制限の実動作確認
- **OFFERS_PAUSED → false**: Stripe有料開示フロー本番E2E確認後。加えて、口コミモデレーション migration（`20261225000000`・`20261225010000`）の本番適用、/api/offers/create の未確認制限の実動作確認、相談の受諾機能を作る場合の未確認制限のサーバー側判定
- **AI_INTRO_PAUSED → false**: 本番データ確認後（データ不足時は graceful degradation 済み）。有料化の前提ではない
- **AI_CHAT_PAUSED → false**: 相談機能を公開する判断後。有料化の前提ではない（search/page.tsx に定数追加済み・停止中は AI ボタンと?ai=1自動オープンを非表示、2026-12-21）

---

## 優先度：高

### 法務（6月中）
- [ ] 利用規約ページ作成
- [ ] プライバシーポリシーページ作成
- [ ] 問い合わせ窓口整備

### 運営・コンテンツ（7月）
- [ ] TOP説明文の整備
- [ ] サイト理念ページ作成
- [ ] 営業登録メリットページ作成
- [ ] 運営者情報ページ作成

### 検証（7月）
- [ ] **施主向け一般公開前・必須** 営業本人による口コミ非表示機能の改修・再開（2026-12-25 3軸モデルで実装・本番反映済み（2026-12-28）。上記「口コミ管理・モデレーション」参照）。現状ダッシュボードのボタンは無効（「改修中」）で、`hide_own_review` RPC 未実装（口コミモデレーション恒久設計 P1-2第二段階）。再開後、営業向けトップページに口コミ非表示のFAQを追記する（2026-12-23）
- [ ] **施主向け一般公開前** 営業検索画面の準備中表示を解除する（`src/app/search/page.tsx` の `SEARCH_PAUSED` を false に戻す）。解除前に検索・マッチングフローを再確認する（2026-12-23 一時停止）
- [ ] 初回利用導線の通し確認
- [ ] 営業登録フローの通し確認
- [ ] 施主検索・マッチングフローの通し確認

### 認証・登録UX改善（P1・一般公開前）
- [ ] **P1-1** 未認証アカウントの自動削除（猶予7日・関連データあり保護・管理画面での識別）
- [ ] **P1-2** 登録画面でのメールアドレス明示・訂正導線（OTP認証待ち画面）。口コミ管理3軸モデル（display_state='unconfirmed'導入・「営業未確認」状態の実装）も含む（ドラフトはmemory/project_review_moderation_redesign.md参照）
- [ ] **P1-3** リロード後のOTP再送導線改善（案内文・ボタン名称。パスワード保存は禁止）
- [ ] **P1-4** 施主・営業登録画面の明確な区別（見出し・ボタン文言・OTP画面での対象者明示）
- [x] **P1-5** QR口コミ受付のstatus条件不一致解消（2026-12-07完了。本番E2E：pending営業QR口コミ投稿・管理画面反映・テスト口コミ削除・一般施主向け非表示確認PASS。営業ダッシュボードQR表示・admin_hidden受付制御は実営業テスト・dev検証採用で代替。commit dff3e2d。復旧用SQL: [docs/deferred-code/rollback-p1-5-qr-status.sql](./docs/deferred-code/rollback-p1-5-qr-status.sql)）
- [ ] **P1-6** 一般公開前の口コミ認証省略項目の最終確認（[docs/otp-implementation.md](./docs/otp-implementation.md) 参照）
- [ ] **P1-7** suspended・rejectedの管理画面上の識別（suspended/rejectedは「other」に統合され識別不能）
- [ ] **P1-8** 利用停止・登録却下および解除操作の整備（現在はSQL直接操作のみ）
- [ ] **P1-9** 有料開示セキュリティ改修（2026-12-15 dev実装・検証完了）。許可リスト方式: `status = 'active' AND affiliation_status = 'affiliated'` を3つのSECURITY DEFINER RPC・anonymous_reviews RLS・Edge Function（create-checkout-session）に適用。ヘルパー関数 `is_salesperson_viewable_by_buyer` でRLS干渉を回避。`get_salesperson_name_for_reviewer` のanon/PUBLIC EXECUTE剥奪・search_path空設定。dev migration適用済み・動的検証14/14 PASS（T-01〜T-14）。次工程: コミット→本番反映。残: contract_reviews ポリシー（UIガードあり・公開後対応）。公開前統合検証に移管: anonymous_reviews許可カラムRLS実動作・非公開時購入済み閲覧権限維持・営業状態別閲覧制限/復帰・Edge Function実動作・静的属性/実行権限/残留確認・本番反映/本番検証
- [ ] **P1-11** 営業の退職・転職・所属履歴管理（公開中営業の退職・無所属への変更・転職/再所属・所属変更時の会社メール再認証・公開停止/再公開条件・内部の所属履歴・過去の口コミ/QRコード維持）。P1-10-3-3 STEP5-2 で分離（2026-12-09）。前提: P1-8・P1-9。仕様メモ: [docs/backlog/affiliation-and-review-followups.md](./docs/backlog/affiliation-and-review-followups.md)。優先順位案 3
- [ ] **P1-12** 口コミデータ基盤強化（2026-12-15 dev実装・検証完了）。anonymous_reviews に 8列追加（スナップショット5列＋施主確認ブランド3列）。口コミ投稿時にスナップショット自動記録。施主がブランドを選択・確認するUI追加（QR・認証済み両経路）。口コミ表示にブランドラベル追加。既存口コミは未変更（全列NULL）。動的検証: TOTAL=14 PASS=13 FAIL=1（T-08はstatus_check拒否=整合性あり・誤PASSなし）。QR口コミE2E: snapshot_brand_name=アイ工務店/review_brand_name=積水ハウス（分離保存）確認済み。次工程: コミット→本番反映（P1-10後）。公開後移管: 本格的所属履歴管理(P1-11)・既存口コミのブランド補完・スナップショット活用。実装報告: [docs/p1-12/implementation-report.md](./docs/p1-12/implementation-report.md)
- [ ] **P1-13** 口コミ投稿の信頼性・不正投稿対策（担当営業のフルネーム照合をメール送信時にサーバー側で実施・結果は次画面で一致/不一致のみ表示・試行履歴とレート制限）。P1-6・P2-2（p0-security-plan.md）・P1-12 と合わせて設計。仕様メモ: 同上。優先順位案 2
- [ ] **P1-14** QR口コミ投稿のメール認証改善（2026-12-15 調査済み）。現状: `signInWithOtp` + `shouldCreateUser: true` により新規メールは「Confirm signup」テンプレート（8桁OTP）、既存メールは「Magic Link」テンプレート（リンク形式）が送信される。JWT有効期限（3600秒）切れで認証後1時間以上経過後の投稿が失敗する（`getUser(access_token)` 401）。Magic Link統一案は採用しない。改善項目: (1) QR口コミのメール認証方式を8桁OTPに統一（新規・既存ともOTPコードを送信）、(2) 投稿直前のセッション有効性確認・必要に応じた更新、(3) 再認証時の口コミ入力内容保持、(4) 認証期限切れ時の案内改善。本番の認証メールテンプレート・認証関連設定の確認は本番統合E2Eに含める。

### 管理・運営ツール
- [ ] **P2-ADMIN** 管理者画面の再設計・運営業務効率化。管理者画面（admin/page.tsx）の改善：営業の状態遷移操作（承認・非公開・利用停止・却下・解除）をUIから実行可能にする、一括操作、フィルタ・検索・ソート改善、無所属営業の管理導線、所属変更履歴の閲覧、口コミモデレーション改善。前提: P1-8・P1-9。

---

## 優先度：低

### 独自ドメイン（eraberu.jp）
- [ ] MVPが固まったタイミングで Vercel にドメイン設定
- [ ] eraberu.jp は取得済み

### 法人向けデータ事業（一般公開後）
- [ ] **P3-1** 法人向けデータ事業（法人別・ブランド別・FC加盟法人別の営業品質分析、フェーズ別満足度、時系列、業界平均比較、口コミ件数と実評価者数の区別、統計情報の提供・販売）。個人を特定できない統計が基本。事業化前に利用規約・プライバシーポリシー・データ提供条件・少数データによる個人特定リスクを検討。前提: P1-12。仕様メモ: [docs/backlog/affiliation-and-review-followups.md](./docs/backlog/affiliation-and-review-followups.md)。優先順位案 4

### ERUコイン（SETUP Lab統合時）
- [ ] 詳細は memory/eru_coin.md 参照
- [ ] 他サービス（MANABERU等）との統合が前提

---

## 完了済み

### P1-10 住宅会社・ブランドDB整備
- [x] **P1-10-3-2** dev環境へのP1-10 migration適用・最終検証（2026-12-08完了）
  - Phase 1 DDL（companies拡張・brands/company_brands/company_licenses/salesperson_brandsテーブル）適用
  - Phase 2 データ投入（71社・20ブランド・76company_brands・65company_licenses）適用
  - 全25セクション最終検証PASS。既存営業7件・口コミ7件維持確認。
- [x] **P1-10-3-3 STEP3-2** 企業認証RPC・トリガーのdev DB反映及び検証（2026-12-09完了）
  - migration `20261209000000_p1_10_3_3_auth_brand_check.sql` dev適用済み
  - セクションA〜E: トリガー有効・RPC権限・権限設定すべて確認PASS
  - セクションF: 16件PASS / 0件FAIL / 0件SKIP（confirm RPC 7件・BEFOREトリガー 6件・AFTERトリガー 3件）
  - 次工程: **P1-10-3-3 STEP3-3** バックエンドAPI実装（register-profile route.ts 修正）
- [x] **P1-10-3-3 STEP3-3** バックエンドAPI実装（ブランド選択・5項目変更検知・ドメイン分離入力）（2026-12-09完了。register-profile route.ts 修正・ブランドバリデーション・5項目スナップショットWHERE・競合409・報告書 docs/p1-10-3-3/）
- [x] **P1-10-3-3 STEP4** 登録画面フロントエンド（register/page.tsx：ブランド選択・FC区分・法人絞り込み・メール分離入力）（2026-12-09完了。ブランドUI・FCトグル・会社絞り込み・メール分離・レガシー互換・ESLint 0 errors）
- [x] **P1-10-3-3 STEP5** dev機能検証（2026-12-14 主要機能検証終了）
  - [x] **STEP5-1** 検証準備（環境確認・シナリオ整理・テスト計画書作成）（2026-12-09。[docs/p1-10-3-3/step5-test-plan.md](./docs/p1-10-3-3/step5-test-plan.md)）
  - [x] **STEP5-2** ブラウザ機能検証（2026-12-14 主要機能検証終了・未コミット）。TEST-A: 会社情報設定タブ全PASS（UI-01〜06修正・DC-01〜10 PASS）。TEST-B: 無所属登録→完了画面→ダッシュボード→QRコード→管理画面カテゴリ→承認ボタン非表示 PASS。静的確認: T-32/T-29/T-24/T-19/T-13/T-14/T-16/T-30/T-33/T-66/D3 全PASS。tsc 0・ESLint既存anyのみ
    - [x] **STEP5-2-1** 追加仕様の整理・開発範囲の確定・記録（2026-12-09。[docs/p1-10-3-3/step5-2-spec-decisions.md](./docs/p1-10-3-3/step5-2-spec-decisions.md)）
    - [x] **STEP5-2-2** dev DB 事前確認・残存事項の承認（2026-12-09完了。Q00〜Q22 ユーザー実行済み・T-35 PASS（15:53 JST）・R1〜R9 確定・設計修正3件。正本: [docs/p1-10-3-3/step5-2-2-final-design.md](./docs/p1-10-3-3/step5-2-2-final-design.md)）
    - [x] **STEP5-2-3** migration DB 基盤実装・SQL 検証完了（2026-12-10）。dev migration ①② 適用済み・67/67 PASS。TC-Log-1/3/3b は **公開後移管**
    - [x] **STEP5-2-4** API 改修（2026-12-11完了）。D3暫定措置・楽観ロック競合・企業認証競合は **公開後移管**
    - [x] **STEP5-2-5** 画面改修（2026-12-14完了・未コミット）。D3暫定措置解消済み
  - 未実施検証（公開後移管）: TC-Log-1/3/3b・楽観ロック競合系・company_name管理画面反映・認証メール異常系・SP実機確認
  - [x] **STEP5-4** テストデータクリーンアップ（2026-12-17完了。E2Eテスト口コミ・同意記録 残存0件）
- [x] **P1-10-3-3 STEP6** 最終報告・記録更新（2026-12-17完了。security-model.md・salesperson-verification-and-publishing.md 更新済み）
- [ ] **P1-10-5** 本番反映準備・反映（migration適用順: DDL→データ→RPC/トリガー→CHECK制約→コードデプロイ。dev専用seedは本番不適用）
- [ ] **P1-10-6** 本番検証・記録更新

### システム
- [x] 一覧・詳細ページ
- [x] Supabase Auth（メール確認オフ）
- [x] Stripe決済 → 開示フロー
- [x] 決済済み営業マンをトップページで実名・緑カード表示
- [x] 口コミ表示セクション（開示後のみ）
- [x] AI紹介文（開示前プレースホルダー → 実データ表示）
- [x] 口コミ投稿フォーム（星評価・テキスト・成約価格）
- [x] 検索・フィルター（キーワード・エリア・得意分野・資格）
- [x] 営業マンセルフ登録フロー
- [x] 管理者RLS修正（auth.email → auth.uid）（営業プロフィール等。匿名口コミと一部の QR 関連の管理者権限は auth.email() のまま。2026-12-25 確認）
- [x] Vercel Production Branch 設定修正
- [x] PC版営業選択UIをマスター・詳細型レイアウトに刷新
- [x] TOPページ全面再構成・Headerをナビ付き白テーマに刷新

### AI機能
- [x] OpenAI API（gpt-4o-mini）でプロフィール・口コミから紹介文生成
- [x] `salesperson_profiles.ai_summary` に保存
- [x] 詳細ページの開示前・開示後に表示
- [x] 管理画面から生成・確認・再生成
- [x] 承認済み口コミをメイン情報として使用
- [x] 個人情報（氏名・住所・勤務地）を紹介文から除外
- [x] データ不足時は生成拒否＋既存紹介文を削除
- [x] 語尾をデータ根拠の言い回しに統一
- [x] AIに相談して探す機能（チャット形式UI）をNext.js APIルート経由に刷新
- [x] 口コミ承認時のAI紹介文自動再生成

### QR口コミ投稿フロー
- [x] QRコード経由の口コミ投稿フロー（営業別QRトークン）
- [x] メール認証付き投稿（Supabase Magic Link → OTP方式へ移行済み）
- [x] サーバー側ペッパーハッシュ（SHA-256 + EMAIL_HASH_PEPPER）でメールを匿名化
- [x] フェーズ選択（契約前／契約後／着工後／引渡後）
- [x] 同一メール × 同一営業 × 同一フェーズの重複投稿は上書き方式（superseded）
- [x] 管理画面に「上書き済み」タブ追加（管理者のみ閲覧、データは保持）
- [x] 営業ダッシュボードはsuperseded口コミを非表示
- [x] 投稿時に施主の user_id を口コミに紐づけ

### 認証
- [x] 営業・施主の登録メール認証をOTP方式へ移行（2026-12-07）
- [x] 匿名口コミのメール認証にOTPフォームを追加（Magic Linkも継続併用）
- [x] OTP再送60秒クールダウン・リロード後の認証状態復元

### セキュリティ・権限管理
- [x] anonymous_reviews の email_hash / ip_address / user_id を authenticated/anon から SELECT 不可に設定
- [x] get_my_submitted_phases() SECURITY DEFINER 関数で施主が自分の投稿フェーズをRPC経由で取得
- [x] 全入力フィールドの文字色を視認性の高い色に統一（text-gray-800）
- [x] QR口コミ受付のstatus条件修正（pending/admin_hidden追加）・本番DB反映・本番E2E完了（2026-12-07。P1-5）

# ERABERU 実装TODO

## 2026-12-24 公開目標 残作業分類（2026-12-15 セキュリティ監査後更新）

12月24日有料化を第一目標、安全な一般公開を最低目標とする残作業の分類。
相談機能（AIチャット・マッチング）及びAI紹介文の公開は、有料化の必須条件としない。

### A：安全な一般公開に必須

| 項目 | 状態 | 備考 |
|---|---|---|
| 利用規約ページ（コンテンツ整備） | 未完 | ページ存在・内容要整備 |
| プライバシーポリシーページ（コンテンツ整備） | 未完 | 同上 |
| 特定商取引法表記（コンテンツ整備） | 未完 | 有料化に法的不可欠 |
| 問い合わせ窓口整備 | 未完 | 最低限の連絡先 |
| 運営者情報ページ | 未完 | 表示義務 |
| TOP説明文の整備 | 未完 | 最低限のサービス説明 |
| ~~AIルート認証修正（A-1/A-2）~~ | **完了** | AI_CHAT_PAUSED=true 追加済み（2026-12-15） |
| P1-9 commit・本番反映 | dev検証済 | セキュリティ修正・必須 |
| P1-10 STEP5-4 テストデータクリーンアップ | 未完 | 本番反映前 |
| P1-10-3-3 STEP6 最終報告 | 未完 | 本番反映前 |
| P1-10-5 本番反映（DDL→データ→RPC/トリガー→CHECK） | 未完 | P1-12の前提 |
| P1-10-6 本番検証 | 未完 | — |
| P1-12 commit・本番反映 | dev検証済 | P1-10後 |
| ~~dev統合検証（cross-cutting権限・制約確認）~~ | **完了** | V-01〜V-14 PASS（2026-12-15） |
| 本番統合E2E（Stripe・QR口コミ・登録フロー） | 未完 | — |

### B：有料化に必須（A完了後）

| 項目 | 状態 | 備考 |
|---|---|---|
| Stripe有料開示フロー本番動作確認（テストカード） | 未完 | 決済→webhook→開示のE2E |

### C：公開後対応可能

P1-1・P1-2・P1-3・P1-4・P1-6・P1-7・P1-8・P1-11・P1-13・P1-14・P2-ADMIN・サイト理念ページ・営業登録メリットページ・独自ドメイン・P3-1・ERUコイン

**備考**: P1-2（口コミモデレーション）・P1-6（認証省略確認）・P1-13（不正投稿対策）はセキュリティに関わるが、現行のQR+メール認証+admin手動管理で一般公開は可能。重大な個人情報・同意・公開制御上の問題が発見された場合のみAに昇格する。

### 停止フラグ解除条件（各フラグ独立判断）

- **UNLOCK_PAUSED → false**: P1-9本番反映後（有料開示セキュリティ修正の適用が前提）
- **OFFERS_PAUSED → false**: Stripe有料開示フロー本番E2E確認後
- **AI_INTRO_PAUSED → false**: 本番データ確認後（データ不足時は graceful degradation 済み）。有料化の前提ではない
- **AI_CHAT_PAUSED（新設予定）→ false**: 相談機能を公開する判断後。有料化の前提ではない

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
  - [ ] **STEP5-4** テストデータクリーンアップ（本番反映前に実施）
- [ ] **P1-10-3-3 STEP6** 最終報告・記録更新（security-model.md の公開条件・所属状態の追記を含む）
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
- [x] 管理者RLS修正（auth.email → auth.uid）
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

# STEP5-2-4 完了記録

**完了日**: 2026-12-11  
**工程**: P1-10-3-3 STEP5-2-4 — API 改修（register-profile / company-email/send）

---

## 完了内容

### 実装済みAPI（未コミット・次工程STEP5-2-5と合わせてcommit予定）

| ファイル | 主な変更 |
|---|---|
| `src/app/api/salesperson/register-profile/route.ts` | affiliation_status・application_fc_type 追加、FC判定ロジック、7項目楽観ロック、D2分岐、正規化auth reset |
| `src/lib/companyEmailVerification.ts` | EmailSendResult 判別可能union型、mock/resend分岐 |
| `src/app/api/salesperson/company-email/send/route.ts` | EmailSendResult対応、deliveryフィールド返却 |
| `src/app/api/salesperson/signup/route.ts` | 関連修正 |
| `src/app/salesperson/register/page.tsx` | 関連修正 |

### 検証結果サマリ

| フェーズ | PASS | STATIC_OK | INCONCLUSIVE | BLOCKED | FAIL |
|---|---|---|---|---|---|
| D-3 本体 | 76 | 3 | 3 | 4 | 0 |
| D-3-E 追加 | 17 | 3 | 1 | 2 | 0 |

---

## STEP5-2-6 移管事項

| ID | 内容 | 移管理由 |
|---|---|---|
| TC-Log-1 | 並行更新時のaffiliation_log記録 | FC区分API改修後に実施 |
| TC-Log-3 | SECURITY DEFINERログ記録の権限境界 | 同上 |
| TC-Log-3b | ログ記録失敗時のAPI挙動 | 同上 |
| NORM-01-TOKEN | 正規化起因トークン失効E2E | 検証時に有効トークンなし。§3-2で間接確認済み |
| ADD-AUTH-03 Layer3 | confirm RPC内部の所属判定E2E | トリガー無効化が必要（§12禁止） |
| M-05/M-07 | Resend失敗・例外 | 外部送信禁止 |
| M-04/M-06 | mock書き込み失敗・設定不足 | 再現コードによる参考検証のみ。実APIエラー未検証 |
| M-09 | 送信失敗時のトークン失効E2E | 実行中サーバーがmock成功するため失敗パスに到達不可 |
| ADD-AUTH-02 | issue RPC内部の所属判定E2E | 静的分析のみ。実APIはno_emailで先に遮断される |
| F-18 | 有所属でブランドなしINSERT→400 | INSERTスロット不足（D-4後に単独テスト可） |
| D1 INSERT auto-fill | fc_typeキー省略+server_determined INSERT | INSERTスロット不足 |
| C-02相当（楽観ロック競合） | 並行更新時の409実行時確認 | テストで並行リクエストが直列化されINCONCLUSIVE。静的設計確認済み |
| TC-競合-企業認証 | 所属変更中の企業認証完了競合 | FOR UPDATE + AFTER UPDATEトリガーの静的設計確認のみ |

---

## 本番反映前解除確認事項（D3暫定措置）

FC区分省略時のINSERT user_required→NULLの暫定措置（route.ts line 423-424）。  
STEP5-2-5で新画面がfc_typeキーを常に送信するようになった後、以下を確認すること:
1. user_required時のfc_typeキー省略を400で拒否するサーバー側ガードの追加要否
2. 旧画面が残る経路の有無
3. fc_type=NULLの既存データの扱い方針

---

## 次工程

**STEP5-2-5**: 画面改修  
- 登録画面: 所属状況・FC区分ラジオ・法人の絞り込み・項目名・メール入力幅・dev案内
- 管理画面: 無所属の分類と承認ボタン非表示
- ダッシュボード: 無所属の案内
- QR口コミ画面: 無所属時の会社名非表示
- 会社メール確認ページ: verified_pending案内文修正

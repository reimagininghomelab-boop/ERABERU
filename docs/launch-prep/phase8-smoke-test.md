# Phase 8 本番スモークテスト手順（2026-12-21）

対象: 本番 ie-hitooshi.jp（commit 19b27d7）／ 実施者: ユーザー（ブラウザ・curl・本番 SQL Editor の読み取り専用 SQL）

## 前提と方針

- 既存の営業（テスト参加者1名）・既存の同意記録には触れない。その営業の QR は使わない
- テスト用のアカウントは新しく作る（自分で受信できるメールアドレスを使う。例: Gmail の `+` エイリアス）
  - テスト営業: 姓「テスト」で登録し、**pending（未承認）のまま**にする。管理画面で承認しない → 公開ビュー・検索には出ない
  - テスト施主: 別のアドレスで登録する
- 停止フラグ4件（AI_INTRO / AI_CHAT / UNLOCK / OFFERS）は true のまま
- dev で検証済みの細かい分岐は繰り返さない。本番固有の問題（環境変数・メール送信・本番 DB との組み合わせ・Storage の設定）と、主要な動作を確認する
- テストデータの削除は、テストの完了後に、対象 ID を確認したうえで別途承認を得て行う

## A. 一般公開前の必須確認

| # | 操作 | 期待結果 |
|---|---|---|
| A-1 法的ページ | `/terms` `/privacy` `/commercial-transactions` を開く | 3ページとも表示される。事業者名・所在地・連絡先・制定日/適用開始日（2026年12月24日）が表示される |
| A-2 営業登録・規約同意 | `/salesperson/register` で、同意チェックを外したまま進もうとする → 次に同意して登録する | 未同意では進めない。同意すると 8桁の OTP 入力画面に進む |
| A-3 メール認証（OTP） | 届いた 8桁のコードを入力する | 数分以内にメールが届き、認証が完了して次の工程に進む |
| A-4 プロフィール設定 | 所属会社を選ぶ（承認しないため公開されない）。部署・エリアなどを入力して保存する | 保存が完了する（500 エラーなどが出ない） |
| A-5 プロフィール画像 | ダッシュボードで画像をアップロードする | 自分のダッシュボードに画像が表示される（本人の読み取りが維持されている） |
| A-6 企業認証メール（送信・受信・リンク） | 会社情報設定で、**どの住宅会社のドメインとも一致しないアドレス**（Gmail など）を会社メールとして登録し、確認メールを送る → 届いたリンクを開く | メールが届き（Resend・本番の送信元）、リンクを開くと確認完了の画面になる。ダッシュボードは「会社メール確認済み」になるが、**「会社ドメイン一致」のバッジは付かない**。確認 SQL で company_email_confirmed=true・**is_verified=false・status=pending のまま**・safe_view_rows=0 |
| A-7 施主登録・規約同意 | 別のブラウザ（またはプライベートウィンドウ）で `/auth/login` から施主として新規登録する | 未同意では登録できない。同意すると OTP 認証が完了する |
| A-8a QR 口コミ（未登録のアドレス） | テスト営業のダッシュボードにある QR の URL を開く → 担当営業の確認 →「メール認証」で**まだ使っていないアドレス**を入力 → 届いた 8桁のコードを入力 → 同意して「検討・商談中」で投稿する | 新規ユーザーとして OTP で認証され、ブランド選択欄が表示され、投稿が完了する。投稿後は自動でログアウトする |
| A-8b QR 口コミ（A-7 で登録した施主のアドレスを再利用） | 同じ QR の URL を開き、A-7 の施主のアドレスでメール認証して投稿する（フェーズは「検討・商談中」でよい） | 登録済みのユーザーには Magic Link 形式のメールが届く（Supabase の標準動作・P1-14 で確認済み）。リンクを開く（またはコードを入力する）とフォームに進み、投稿が完了する。口コミは A-7 の施主アカウントに紐づく |
| A-9 管理画面 | 管理者アカウントで `/admin` を開く | 営業一覧にテスト営業（pending）、口コミ一覧に A-8a・A-8b の口コミが表示される。**承認・状態変更はしない** |
| A-10 停止中の機能（画面） | `/search` を開く。テスト営業のダッシュボードを開く | 検索画面に AI ボタンがない（`?ai=1` を付けても開かない）。ダッシュボードの AI 紹介文生成が停止中の表示になる |
| A-11 停止中の機能（API） | 下の curl ①を実行する | 5本は HTTP 503（停止中のメッセージ）。`ai/auto-regenerate` だけは HTTP 200 で `{"triggered":false,"reason":"AI紹介文は現在停止中です"}`（実装どおり）。どの API も、停止判定が認証・OpenAI 呼び出しより前にあるため、未ログインのままでも停止の応答が返ることが「実行されない」ことの確認になる |
| A-12 Edge Function | 下の curl ②を実行する | HTTP 503 で「プロフィール開示機能は現在準備中です」。401 が返った場合は、停止状態の証明としては不十分なため**条件付き判定**とする（本番にデプロイ済みの旧版で認証が先に判定されている可能性がある）。その場合は、アプリ側の購入導線が UNLOCK_PAUSED=true で止まっていること（19b27d7 でデプロイ済み）と unlocked_profiles=0 を根拠に、一般公開は可とする。停止状態の証明は B-1（Edge Function の再デプロイ）で行い、有料開示の再開条件とする |
| A-13 画像の匿名アクセス | 下の curl ③を実行する（A-5 の後） | 一覧は `[]`。署名付き URL の発行は失敗する（Object not found など）。公開 URL も取得できない |
| A-14 DB 確認 | 下の確認 SQL を本番 SQL Editor で1回実行する | 下の期待値と一致する |

### curl ①: 停止中の API（Git Bash）

```bash
for p in ai/chat ai/match-agents ai/generate-own-intro ai/sales-intro ai/auto-regenerate offers/create; do
  printf '%s ' "$p"; curl -s -w ' HTTP %{http_code}\n' -X POST "https://ie-hitooshi.jp/api/$p" -H 'Content-Type: application/json' -d '{}'
done
```

期待される出力（各行の本文と HTTP ステータス）:
- ai/chat・ai/match-agents → `{"error":"この機能は現在メンテナンス中です"} HTTP 503`
- ai/generate-own-intro・ai/sales-intro → `{"error":"AI紹介文の生成は現在停止中です"} HTTP 503`
- ai/auto-regenerate → `{"triggered":false,"reason":"AI紹介文は現在停止中です"} HTTP 200`
- offers/create → `{"error":"相談機能は現在準備中です"} HTTP 503`

合格条件: 上のとおり停止のメッセージが返ること（401・400・500 や、AI の生成結果が返った場合は不合格）。さらに、確認 SQL で offers=0 であること

### curl ②③: Edge Function・Storage

`<URL>` は本番の Supabase の URL（NEXT_PUBLIC_SUPABASE_URL）、`<ANON>` は公開用の anon キー（NEXT_PUBLIC_SUPABASE_ANON_KEY）、`<UID>` は確認 SQL で得たテスト営業の user_id。

```bash
# ② Edge Function（503 が期待値）
curl -s -o /dev/null -w '%{http_code}\n' -X POST "<URL>/functions/v1/create-checkout-session" \
  -H "apikey: <ANON>" -H "Authorization: Bearer <ANON>" -H 'Content-Type: application/json' -d '{}'

# ③-1 一覧（[] が期待値）
curl -s -X POST "<URL>/storage/v1/object/list/profile-images" \
  -H "apikey: <ANON>" -H "Authorization: Bearer <ANON>" -H 'Content-Type: application/json' \
  -d '{"prefix":"<UID>","limit":10}'; echo
# ③-2 署名付き URL の発行（失敗が期待値）
curl -s -X POST "<URL>/storage/v1/object/sign/profile-images/<UID>/avatar.jpg" \
  -H "apikey: <ANON>" -H "Authorization: Bearer <ANON>" -H 'Content-Type: application/json' \
  -d '{"expiresIn":60}'; echo
# ③-3 公開 URL（失敗が期待値。バケットは private）
curl -s -o /dev/null -w '%{http_code}\n' "<URL>/storage/v1/object/public/profile-images/<UID>/avatar.jpg"
```

### 確認 SQL（読み取りのみ・A-14）

メールアドレス・氏名は出力しない。

```sql
WITH tu AS (   -- テスト用アカウント（ie.hitooshi+xxx01@gmail.com）。メールアドレスは出力しない
  SELECT u.id, split_part(split_part(u.email, '+', 2), '@', 1) AS label,
         u.email_confirmed_at, u.raw_user_meta_data
  FROM auth.users u
  WHERE u.email LIKE 'ie.hitooshi+%01@gmail.com'
),
t AS (
  SELECT sp.id, sp.user_id FROM public.salesperson_profiles sp WHERE sp.user_id IN (SELECT id FROM tu)
)
SELECT jsonb_build_object(
  'test_users', (SELECT jsonb_agg(jsonb_build_object(
      'label', tu.label, 'id', tu.id,
      'email_confirmed', tu.email_confirmed_at IS NOT NULL,
      'terms_version', tu.raw_user_meta_data->>'terms_version',
      'privacy_version', tu.raw_user_meta_data->>'privacy_version',
      'is_salesperson', EXISTS (SELECT 1 FROM t WHERE t.user_id = tu.id)) ORDER BY tu.label)
    FROM tu),
  'test_salesperson', (SELECT jsonb_agg(jsonb_build_object(
      'id', sp.id, 'user_id', sp.user_id, 'status', sp.status,
      'affiliation_status', sp.affiliation_status, 'is_visible', sp.is_visible,
      'is_verified', sp.is_verified,
      'company_email_confirmed', sp.company_email_verified_at IS NOT NULL,
      'has_image', sp.profile_image_url IS NOT NULL))
    FROM public.salesperson_profiles sp WHERE sp.id IN (SELECT id FROM t)),
  'test_reviews', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'id', ar.id, 'phase', ar.phase, 'status', ar.status, 'source', ar.source,
      'user_label', (SELECT tu.label FROM tu WHERE tu.id = ar.user_id),
      'snapshot_company', ar.snapshot_company_name IS NOT NULL,
      'snapshot_affiliation', ar.snapshot_affiliation_status,
      'review_brand_status', ar.review_brand_status,
      'consent', (SELECT jsonb_agg(jsonb_build_object('terms', rc.terms_version,
                    'privacy', rc.privacy_policy_version, 'text', rc.consent_text_version))
                  FROM public.review_consents rc WHERE rc.review_id = ar.id)) ORDER BY ar.created_at), '[]'::jsonb)
    FROM public.anonymous_reviews ar WHERE ar.salesperson_id IN (SELECT id FROM t)),
  'counts', jsonb_build_object(
    'salesperson_profiles', (SELECT count(*) FROM public.salesperson_profiles),
    'anonymous_reviews',    (SELECT count(*) FROM public.anonymous_reviews),
    'review_consents',      (SELECT count(*) FROM public.review_consents),
    'unlocked_profiles',    (SELECT count(*) FROM public.unlocked_profiles),
    'offers',               (SELECT count(*) FROM public.offers),
    'safe_view_rows',       (SELECT count(*) FROM public.safe_salesperson_profiles),
    'image_objects',        (SELECT count(*) FROM storage.objects WHERE bucket_id = 'profile-images'))
) AS result;
```

期待値:
- test_users: 3件（sales01 / buyer01 / review01）
  - sales01: email_confirmed=true・terms_1.0 / privacy_1.0・is_salesperson=true
  - buyer01: email_confirmed=true・terms_1.0 / privacy_1.0・is_salesperson=false
  - review01: email_confirmed=true・規約バージョンは null（QR の画面から新規作成されたユーザー。仕様どおり。口コミの同意は review_consents に記録される）・is_salesperson=false
  - company01: 会社メールは auth ユーザーを作らないため、**出てこないのが正常**（出てきた場合は報告する）
- test_salesperson: 1件。status=**pending**・affiliation_status=affiliated・company_email_confirmed=true・**is_verified=false**（ドメイン不一致のため企業認証済みにならない）・has_image=true。**status が active なら停止**
- test_reviews: 2件。どちらも phase=pre_contract・status=visible・**source=qr_email_verified**・snapshot_company=true・snapshot_affiliation=affiliated。user_label は review01（A-8a）と buyer01（A-8b。登録済みの施主アカウントに紐づく）。consent は各1件で `terms_1.0 / privacy_1.0 / review_consent_2026-06-11`
- counts: salesperson_profiles=2（既存1＋テスト1）・anonymous_reviews=2・review_consents=3（既存1＋テスト2）・**unlocked_profiles=0・offers=0**（停止中の機能が実行されていない）・**safe_view_rows=0**・image_objects=1

## 停止条件（どれか1つで中断し、結果を報告する）

- 500 エラー、または画面が真っ白になる・応答がない
- OTP メール・企業認証メールが10分以上届かない（迷惑メールフォルダも確認する）
- 未同意のまま登録・投稿できてしまう
- 匿名ユーザーで画像の一覧取得・署名付き URL の発行・公開 URL での取得のいずれかができる
- 停止中の API・Edge Function が 503 以外を返す（特に 200）
- 確認 SQL の値が期待値と違う（特に、規約バージョンが terms_1.0 / privacy_1.0 でない、既存データの件数が変わった、safe_view_rows が0でない）
- テスト営業が検索・公開ページに表示される、または status が active になる（A-6 で会社ドメインが一致した場合に起こる）

中断時は追加の操作をせず報告する。修正・データ変更は、承認を得てから行う。

## 一般公開の判定

A-1〜A-14 がすべて PASS であれば、一般公開してよいと判定する。

## ログイン済み施主の口コミ投稿（BUG-01）の扱い

- 画面（`/review/write/[id]`）は、営業が公開ビュー（active・公開・所属あり）にいる場合だけ開ける。さらに投稿には、相談（offers・停止中）か、契約後フェーズの QR 口コミが必要
- このため本番で E2E を行うには、実在の会社に所属するテスト営業を一時的に公開する必要がある。架空の営業が実在の会社の社員として公開されることになるため、**公開前の E2E は行わない**
- 公開前の判定は、確認済みの事実で行う: DB の定数（P6-04 PASS: terms_1.0 / privacy_1.0 / review_consent_2026-06-11）、デプロイ済みのコード 19b27d7 の API 定数（terms_1.0 / privacy_1.0）、dev での E2E PASS（2026-12-20）
- **公開前の本番 E2E は省略する（2026-12-21 ユーザー了承）**。公開後、最初に該当する投稿（公開中の営業に対して、契約後フェーズの QR 口コミを投稿済みの施主が、ログイン済みの経路で投稿）があったときに確認する。確認事項: 投稿が成功すること・review_consents が terms_1.0 / privacy_1.0 / review_consent_2026-06-11 で記録されること・source=authenticated_user。失敗した場合はエラー表示だけで、データの不整合は起きない

## B. 有料開示の再開前の確認（今回は実施しない）

UNLOCK_PAUSED / OFFERS_PAUSED の解除を判断する前に行う。

- B-1 create-checkout-session Edge Function を本番に再デプロイする（P1-9 の公開状態チェック付き）。デプロイ後も UNLOCK_PAUSED=true で 503 を返すことを確認する
- B-2 Stripe テストモードでの決済 → webhook → 開示（unlocked_profiles）の E2E
- B-3 購入済み施主の画像アクセス: active かつ affiliated の営業の画像は表示され、非 active・無所属になった後は取得できないこと（dev 動的検証 S-04〜S-07 の本番版）
- B-4 開示後の実名・プロフィール・口コミの表示（P1-9 の RPC）と、営業を非公開にした後の扱い
- B-5 相談（offers）の作成とメール通知、その後のログイン済み施主の口コミ投稿（BUG-01 の E2E を含む）

## テストデータの後片付け（テスト完了後・別途承認）

対象: テスト営業（プロフィール・画像・QR 口コミ・同意記録・会社メール確認トークン・所属変更記録）、テスト施主・テスト営業の auth ユーザー。確認 SQL で得た ID を使い、削除 SQL を別途作成して承認を得てから実行する。それまでは、テスト営業を pending のまま（非公開）にしておく。

## 実施記録

| # | 結果（2026-12-21〜22） |
|---|---|
| A-1 | PC で3ページの表示を確認。スマートフォンでの表示と制定日の最終確認は保留 |
| A-2 | 営業登録は成功。規約に同意しないときの拒否は確認保留 |
| A-3 | PASS（OTP 認証） |
| A-4 | PASS（プロフィール登録） |
| A-5 | PASS（プロフィール画像の登録） |
| A-6 | 画面上は PASS（会社メール認証）。is_verified=false・pending のままであることは A-14 で確認する |
| A-7 | PASS（施主登録） |
| A-8a | 投稿成功（未登録のアドレス・OTP） |
| A-8b | 投稿は成功したが、**投稿者が buyer01 ではなく sales01（対象営業本人）になっていた**（A-14 で判明。BUG-03）。登録済み施主のアドレスを再利用・Magic Link 形式 |
| A-9 | PASS。営業2件（承認待ち2件・公開0件）・口コミ2件 |
| A-10 | PASS。AI 紹介文の生成機能とボタンがない・AI 検索がない |
| A-11 | PASS（6本とも期待どおり） |
| A-12 | PASS（Edge Function が 503 を返した） |
| A-13 | 未実施（BUG-03 によりテストを停止） |
| A-14 | 件数・規約・status=pending・is_verified=false・ブランドのスナップショットは期待どおり。**A-8b の投稿者だけが sales01 で異常** → BUG-03 として停止（2026-12-22） |

**テストの状態（2026-12-22）**: BUG-03 の発見により停止中。本番のテストデータ（A-8b の口コミ 938890e9-aab2-48a1-98e8-c55c846fbc33 を含む）は、BUG-03 の修正確認が終わるまで削除しない。再開時の残り項目: A-13、A-1（スマートフォンでの表示・制定日）、A-2（規約に同意しないときの拒否）、BUG-03 修正後の A-8b の再テスト（下記の「本番反映と本番での再テスト（BUG-03）」の P-1〜P-4）。

テスト用アカウント（後片付けの対象）: 営業 sales01・会社メール company01・施主 buyer01・QR 口コミ review01（いずれも `ie.hitooshi+<label>@gmail.com`）

## BUG-03: QR 口コミの投稿者の誤紐づけ（一般公開前必須）

状態: **dev 検証完了（2026-12-22）・本番反映待ち**。V-1〜V-8 と IP 紐づけの確認がすべて PASS。一時的な診断ログは削除済み。BUG-03 全体は、本番反映と本番での再テスト（P-1〜P-4）が終わるまで完了扱いにしない。本番のテストデータは修正確認まで削除しない。

### 事象

A-14 で、A-8b（登録済み施主 buyer01 のアドレス・Magic Link 方式）の口コミ（ID 938890e9-aab2-48a1-98e8-c55c846fbc33）の投稿者（user_id）が、buyer01 ではなく対象営業本人の sales01 になっていた。メールハッシュと同意記録も、同じく sales01 の名義で作られる（API が投稿者のアカウントから作るため）。

### 原因（コードと、インストール済みの auth-js 2.100.1・@supabase/ssr 0.9.0 のソースで確認）

1. QR 画面の Magic Link 経路（`src/app/review/[token]/page.tsx` の `processEmailVerification`）は、`getSession()` で得たセッションを、そのまま投稿用のトークンにしている。そのセッションが、今回認証したメールのものかどうかを確認していない。
2. ブラウザ用クライアントは PKCE 方式。戻り URL の `code` を交換できないとき、auth-js は既存のセッションを残す。
   - code verifier がない（メールを送信したブラウザとは別のブラウザ・プロファイルでリンクを開いた）場合は、コールバックと判定せず何もしない。
   - 交換に失敗した（リンクが使用済み・期限切れ、再送した後に古い方のリンクを開いた）場合は、「URL でのログインに失敗しても既存のセッションは消さない」という仕様。
3. QR 画面は、メールを送信する前に既存のセッションを破棄しない（`signInWithOtp` も既存のセッションを消さない）。
4. その結果、sales01 がログインしたままのブラウザで、2. のどちらかが起きると、sales01 のセッションのまま投稿フォームに進む。API（`submit-email-verified`）は、渡されたアクセストークンの本人を投稿者として確定するので、sales01 の名義で登録された。
5. QR 経路（API と RPC `submit_email_verified_review`）には自己口コミの防止がないため、対象営業本人の投稿でも拒否されなかった。

A-8b で 2. のどちらが起きたかは未確認（リンクをどのブラウザで開いたか、再送したか、による）。どちらの場合も、下記の修正で防げる。800ms の待ち時間は関係しない（`getSession()` は初期化と code の交換が終わるまで待つ）。

### 調査6点の結論

| # | 項目 | 結論 |
|---|---|---|
| 1 | 投稿者 ID の決定経路 | 画面が保持したアクセストークン → API が `auth.getUser(access_token)` で本人を確定 → `p_user_id` とメールハッシュに使用。OTP 経路では `verifyOtp` の戻り値、Magic Link 経路では `getSession()` の値がトークンになる |
| 2 | OTP と Magic Link の違い | OTP: 入力したメールで `verifyOtp` を呼び、その戻り値のセッションを使う → 正しい本人になる（A-8a は正常）。Magic Link: ブラウザに残っている任意のセッションを使う → 既存のセッションに置き換わることがある。未登録のアドレスには OTP、登録済みのアドレスには Magic Link が届く（Supabase の標準動作・P1-14） |
| 3 | 既存セッションの影響 | Magic Link 経路だけが影響を受ける。営業でも施主でも、ログイン中の人の名義で投稿される。さらに、投稿後の `signOut()`（既定は全端末）により、その人は全端末でログアウトされる |
| 4 | 認証メールと投稿者の照合 | 画面・API・RPC のどこにもない |
| 5 | 自己口コミの防止 | QR 経路にはない（OTP・Magic Link とも）。営業が自分の QR から自分のメールで投稿すると受理される。ログイン済みの経路の RPC `submit_authenticated_review` には自己評価防止がある |
| 6 | 他の経路への波及 | ログイン済みの経路（`/review/write/[id]` → `submit-authenticated`）は、ログイン中の本人として投稿する設計で、入力したメールとの食い違いが起きない。自己評価防止もあり、影響なし。QR 経由でログインした後の IP 名寄せ（`link-to-user` → `link_anonymous_reviews_by_ip`）は、security-model.md の記載では関数の本体を無効化済み（常に0を返す）。本番の関数本体はこの調査では確認していない（下の確認 SQL）。口コミを投稿する経路は、この3つ以外にはない |

確認 SQL（本番・読み取りのみ。IP 名寄せが無効化されていることの確認。関数本体を出力する）:

```sql
SELECT p.oid::regprocedure AS func, p.prosrc
FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public' AND p.proname = 'link_anonymous_reviews_by_ip';
```

期待値: 本体が「0を返すだけ」の内容（anonymous_reviews を UPDATE しない）。UPDATE を含む場合は報告する。

### 修正内容（2026-12-22 実装・dev 検証完了）

承認範囲: F-1〜F-5、自己口コミの拒否（ユーザー ID・ログイン用メール・会社メール）、この判定に限った既存の service_role による対象営業の参照。DB の変更・権限の追加はない。

変更ファイル:

| ファイル | 内容 |
|---|---|
| `src/lib/reviewEmailAuth.ts`（新規） | アクセストークンの amr から、メール認証（`otp` / `magiclink` / `email/signup`）の最新時刻を取り出す処理。メールの正規化。画面用の送信記録（localStorage に、送信したメール・QR トークン・送信時刻だけを保存） |
| `src/app/review/[token]/page.tsx` | F-1: Magic Link で戻ったとき、次をすべて満たす場合だけフォームに進む。①このブラウザでこの QR の送信記録がある ②セッションのメールが送信したメールと一致する ③セッションが送信の後にメール認証で作られている（端末の時計のずれは5分まで許容）④戻り URL に error がない。満たさない場合は、既存のセッションを使わずにエラーを表示する（その人のログインは消さない）。OTP 経路でも、戻り値のセッションのメールを照合する。F-3: 送信の前に `signOut({ scope: 'local' })`。F-4: 投稿後の `signOut` を `{ scope: 'local' }` に変更。F-5: フォームに認証済みのメールアドレスを表示する。API に `expected_email` を送る。API が 401 または不一致（409）を返したら、メール認証からやり直させる |
| `src/app/api/review/submit-email-verified/route.ts` | 投稿者は `auth.getUser(access_token)` で検証した本人だけを根拠にする（従来どおり）。追加した判定: ①トークンの amr に、24時間以内のメール認証の記録がある（パスワードでログインしたまま残っていたセッションは 401）②`expected_email` が本人のメールと一致する（不一致は 409。照合だけに使い、本人確認の根拠にはしない）③自己口コミの拒否（403）: 対象営業の `user_id`、ログイン用メール（`auth.admin.getUserById`）、登録済みの会社メール（`application_email`）のいずれかと一致した場合。比較はすべてサーバー側で、正規化（前後の空白除去・小文字化）してから行う。QR トークンが UUID の形式でなければ 404 |

設計上の注意:

- amr の時刻は Supabase Auth がセッションの作成時に記録する値で、トークンを更新しても変わらない（Supabase Auth のソースで確認）。API では、署名を検証済みのトークンからだけ読む。
- 既知の制約: メールを送ったブラウザと別のブラウザで Magic Link を開くと、エラーになる（PKCE の仕様上、別のブラウザでは元々認証できない）。エラー文で、送信したブラウザで開くよう案内する。
- 対象営業の参照は、この判定のためだけに行う。値は応答にもログにも出さない。
- 会社メールの照合は、現在登録されている `application_email` だけを対象にする。過去の会社メールや別アドレスによる自己口コミは、今回の対象外（TODO.md の公開後の検討事項）。

### ローカル検証の結果（2026-12-22・Claude が実施）

| 確認 | 結果 |
|---|---|
| `tsc --noEmit` | PASS（エラー0件） |
| ESLint（変更した3ファイル） | 変更前と同じ既存の指摘4件だけ（`any` の使用1件・宣言前の参照2件・useEffect の依存の警告1件）。今回の変更による増加なし |
| amr の解析の単体確認（Node） | 11/11 PASS（magiclink / otp / email/signup の取り出し、パスワードだけのトークンは null、amr なし・壊れたトークン・型違いは null、日本語を含むトークン、メールの正規化） |
| API の拒否経路（ローカルの dev サーバー・`.env.development.local`・DB への書き込みなし） | QR トークンが UUID でない → 404、access_token なし → 400、不正なトークン → 401、**amr とメールアドレスを入れて偽造したトークン → 401**（クライアントが送った値を信用しない）、規約に同意しない → 400、QR ページ → 200 |
| ビルド（`NEXT_TELEMETRY_DISABLED=1 npx next build`・`.env.development.local` だけが存在することを確認） | PASS |

### dev 検証の結果（2026-12-22・1回目）

環境: localhost:3000。ブラウザ A = Chrome の通常のウィンドウ（営業でログインした状態から開始）、ブラウザ B = Edge の InPrivate（登録済みの施主でログイン）。

| # | 結果 |
|---|---|
| V-1 | 画面上は PASS（OTP 認証・認証済みメールアドレスの表示・受付完了）。DB 上の投稿者 ID と同意記録は未確認（V-8 で確認する）。**このテストデータは保持し、V-1 は再実施しない** |
| V-2 | **FAIL**。A から登録済み施主に送信し、同じ Chrome プロファイルで最新の Magic Link を開いたところ、「メール認証を確認できませんでした」と表示され、フォームに進めなかった。B のログイン維持は未確認 |
| V-3〜V-8 | 未実施 |

### V-2 FAIL の原因と修正（2026-12-22）

**原因**: 開発モードの React StrictMode が、mount 時の effect を2回実行するため（Next.js の App Router では既定で有効）。

1. Magic Link の確認処理（`processEmailVerification`）が、2回並行して動いた。
2. 1回目は判定をすべて通過し、送信記録を消してから、担当者の読み込み（通信）に進んだ。
3. 2回目は、1回目が送信記録を消した後にそれを読み出したため「送信記録なし」で失敗し、エラー画面に切り替える処理に進んだ。
4. 2回目の通信が後に終わるため、1回目が表示したフォームを、2回目のエラー画面が上書きした。

認証自体（Magic Link のセッション確立・メールの一致・認証方式・認証時刻）は成功していたと判断した。本番では mount 時の effect は1回だけなので、この経路では起きない。ただし、画面の非表示→再表示で effect が再実行されることがあるため、本番でも同じ対策を有効にする。

**各観点の確認結果**:

| 観点 | 結果 |
|---|---|
| Magic Link のセッション確立と、画面の判定のタイミング | 問題なし。`getSession()` は、クライアントの初期化（URL の code の交換を含む）が終わるまで待つ（auth-js 2.100.1 のソースで確認） |
| 送信記録の保存と読み出し | **原因**。保存（localStorage・送信成功の後）は正常。並行して実行された2回目が、1回目が消した後に読み出していた |
| QR トークンと認証メールの照合 | 問題なし。保存時と判定時で、同じ `useParams` の値を比べている |
| 認証方式と認証時刻 | 問題なし。PKCE の Magic Link では、フロー状態に `magiclink` が保存され、トークンの交換時に amr の `magiclink`（交換した時刻）として記録される（Supabase Auth のソースで確認）。判定で許可している方式に含まれる |
| Supabase Auth のリダイレクト | 問題なし。エラーの文言は `?v=1` 付きで QR ページに戻ったときにだけ表示されるため、許可された URL に戻っている |
| 同じプロファイルの別タブで認証した場合 | localStorage（送信記録）と Cookie（セッション・PKCE の code verifier）は、同じプロファイルのタブ間で共有されるため、別タブでも成立する。同じリンクを2回開いた場合、2回目は送信記録が消費済みのためエラーになる（安全側。再送で回復できる） |

Node 上のモデルでも確認した。旧ロジック（2回並行・送信記録の消去・直列化されたセッション取得）では、1回目が認証に成功しても最終的にエラー画面になった。修正後のロジックでは2回目が実行されず、フォームに進んだ。

**修正**（`src/app/review/[token]/page.tsx`。認証の条件は変えていない）: 初期化（Magic Link の確認・担当者の読み込み）を、`useRef` を使って QR トークンごとに1回だけ実行する。

**一時的な dev 専用の診断ログ（commit の前に削除する）**:

- 開発モードのときだけ、ブラウザのコンソールに `[BUG-03 diag]` で始まる行を出す。
- 出力するのは、判定ごとの真偽、amr の認証方式名、送信から認証までの秒数、戻り URL に code があるかどうかだけ。メールアドレス・トークン・code の値は出さない。
- 該当する箇所は、`debugReviewAuth`（page.tsx）と `getAmrMethodsForDiagnostics`（reviewEmailAuth.ts）。

**ローカル検証（修正後）**: tsc PASS。ESLint は変更前からある4件だけ。ビルド PASS（`.env.development.local` だけが存在することを確認）。

**再検証の方法**:

- V-1 は再実施しない。V-2 から続ける。
- V-2 の③で Magic Link を開く前に、A の Chrome で DevTools のコンソールを開いておく。
- 期待するコンソールの出力:
  - `init { magicLinkReturn: true, hasCode: true }`
  - `init skipped (duplicate effect run)`
  - `magic link check { linkFailed: false, hasPending: true, tokenMatches: true, hasSession: true, emailMatches: true, amrMethods: ['magiclink'], authAfterSendSec: （正の数）, verified: true }`
- V-2 が再び失敗した場合は、`magic link check` の行の内容を報告する（秘密情報は含まれない）。
- V-3・V-4 では、`magic link check` の `verified: false` と、どの判定が false になったかを、参考として控える。

### dev 検証の結果（2026-12-22・2回目）

| # | 結果 |
|---|---|
| V-1 | 画面上 PASS（1回目。再実施なし）。DB の整合性は V-8 で確認する |
| V-2 | **PASS**。buyer01 の Magic Link で認証し、認証済みメールアドレスが表示され、口コミの受付が完了した。別のブラウザ B の施主のログインも維持された。診断ログ: `init` → `init skipped (duplicate effect run)` → `magic link check`（emailMatches=true・amrMethods=['magiclink']・authAfterSendSec=73・verified=true）。effect の二重実行が原因だったこと、修正後は1回だけ判定して通過することを確認した |
| V-3 | **PASS**。別のブラウザでリンクを開くと認証エラーになり、投稿フォームに進まなかった。既存の営業のログインも維持された |
| V-4 | **PASS**。使用済みのリンクの再利用を拒否した |
| V-5 | 画面上 PASS（ログイン用メールによる自己口コミを拒否）。表示された文言は API の 403 の分岐だけが返すものなので、HTTP 403 だったと判断できる。コードは V-7a で確認する |
| V-6 | 画面上 PASS（会社メールによる自己口コミを拒否）。V-5 と同じ理由で 403 と判断できる |
| V-7 | 一部実施（下記）。ユーザーの操作が必要な部分は未実施 |
| V-8 | 未実施 |

**一時的な診断ログの削除（2026-12-22）**: `debugReviewAuth` と `getAmrMethodsForDiagnostics` を削除した。`src/` に残っていないこと、ビルドの成果物に `[BUG-03 diag]` が含まれないことを確認した。削除後の確認: tsc PASS、ESLint は変更前からある4件だけ、単体確認 11/11 PASS、最終ビルド PASS（`.env.development.local` だけが存在することを確認）。

### V-7 API への直接アクセス

**Claude が実施した部分（2026-12-22・localhost:3000 の dev サーバー・DB への書き込みなし）**:

| # | 要求 | 結果 |
|---|---|---|
| L-1 | アクセストークンなし | 400 |
| L-2 | 不正なアクセストークン | 401 |
| L-3 | 偽造したトークン（amr に `magiclink`、照合用メールも一致させたもの） | 401（署名の検証で拒否。クライアントが送った値は信用しない） |
| L-4 | 偽造したトークン・照合用メールなし | 401 |
| L-5 | QR トークンが UUID の形式でない | 404 |

すべての要求で、ブランド区分に不正な値（`v7_probe`）を送っている。そのため、仮に判定をすり抜けても、RPC がブランド区分の不正として登録前に返すので、口コミは登録されない。

**ユーザーが操作する部分**: 本物のトークンが必要な 403・409 と、パスワードでログインしたセッションの拒否（401）を確認する。

下のスニペットは、ブラウザの Cookie からセッションを読み、API に直接要求を送る。表示するのはステータスコードと判定フラグだけで、トークンやメールアドレスは表示しない。ブランド区分は不正な値にしているため、どの要求も口コミを登録しない。localhost でしか動かない。

```js
// V-7: API への直接アクセスの確認（localhost の dev 専用）。トークンやメールアドレスは表示しない。
(async () => {
  if (location.hostname !== 'localhost') { console.log('localhost 以外では実行しない'); return }
  const qr = location.pathname.split('/')[2]
  const jar = Object.fromEntries(document.cookie.split('; ').filter(Boolean).map(c => { const i = c.indexOf('='); return [c.slice(0, i), decodeURIComponent(c.slice(i + 1))] }))
  const name = Object.keys(jar).map(k => k.replace(/\.\d+$/, '')).find(k => /^sb-.+-auth-token$/.test(k))
  if (!name) { console.log('セッションの Cookie が見つからない'); return }
  let raw = jar[name] ?? Object.keys(jar).filter(k => k.startsWith(name + '.')).sort((a, b) => a.split('.').pop() - b.split('.').pop()).map(k => jar[k]).join('')
  if (raw.startsWith('base64-')) {
    const bin = atob(raw.slice(7).replace(/-/g, '+').replace(/_/g, '/'))
    raw = new TextDecoder().decode(Uint8Array.from(bin, c => c.charCodeAt(0)))
  }
  const s = JSON.parse(raw)
  const base = { token: qr, rating: 3, content: 'V-7 probe', phase: 'pre_contract', consentAccepted: true, review_brand_status: 'v7_probe', access_token: s.access_token }
  const send = async (label, extra) => {
    const r = await fetch('/api/review/submit-email-verified', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ ...base, ...extra }) })
    const j = await r.json().catch(() => ({}))
    console.log(label, r.status, { selfReview: !!j.selfReview, authMismatch: !!j.authMismatch })
  }
  await send('V-7a 本人のメールで照合', { expected_email: s.user?.email })
  await send('V-7b 別のメールで照合', { expected_email: `mismatch-${Date.now()}@example.invalid` })
  await send('V-7c 照合用メールなし', {})
})()
```

| # | 準備 | 期待値 |
|---|---|---|
| V-7（メール認証のセッション） | A で S の QR を開き、S-login で送信する → 最新のリンクを A で開く → フォームが表示されたら**投稿せず**、DevTools のコンソールにスニペットを貼り付けて実行する（Chrome で貼り付けが止められた場合は、表示に従って `allow pasting` と入力する） | V-7a **403**・selfReview=true。V-7b **409**・authMismatch=true。V-7c **409**・authMismatch=true |
| V-7d（パスワードのセッション） | A で `/auth/login` から S としてログインする → `/review/<S の QR トークン>` を開く（メールは送信しない）→ 同じスニペットを実行する | 3件とも **401**（営業のダッシュボードのログインでは投稿できない＝今回の不具合の原因となった経路を API で拒否） |

報告するのは、各行のラベル・ステータスコード・フラグだけにする。400（ブランド情報が不正）が返った場合は、判定をすり抜けている（ただし登録はされない）ので FAIL として報告する。

### V-8 dev DB の整合性（ユーザーが dev の SQL Editor で実行・読み取りのみ）

前の節の「整合性 SQL」に、メールハッシュの形式の確認を加えたもの。メールアドレスは出力しない。

```sql
WITH x(label, email) AS (
  VALUES ('S-login', lower('<営業Sのログイン用メール>')),
         ('S-company', lower('<営業Sの会社メール>')),
         ('P', lower('<施主Pのアドレス>')),
         ('N', lower('<未登録のアドレスN>'))
),
tu AS (SELECT u.id, x.label FROM x JOIN auth.users u ON u.email = x.email),
sp AS (SELECT id, user_id FROM public.salesperson_profiles WHERE qr_token = '<営業SのQRトークン>'::uuid)
SELECT ar.id, ar.created_at, ar.source, ar.status,
       (SELECT tu.label FROM tu WHERE tu.id = ar.user_id) AS user_label,
       (ar.user_id = (SELECT user_id FROM sp)) AS by_target_salesperson,
       (ar.email_hash ~ '^[0-9a-f]{64}$') AS hash_format_ok,
       (SELECT count(*) FROM public.review_consents rc WHERE rc.review_id = ar.id) AS consents,
       (SELECT bool_and(rc.user_id = ar.user_id AND rc.email_hash = ar.email_hash)
          FROM public.review_consents rc WHERE rc.review_id = ar.id) AS consent_matches,
       (SELECT count(DISTINCT ar2.user_id) FROM public.anonymous_reviews ar2
         WHERE ar2.email_hash = ar.email_hash) AS users_per_hash
FROM public.anonymous_reviews ar
WHERE ar.salesperson_id = (SELECT id FROM sp)
ORDER BY ar.created_at DESC
LIMIT 10;
```

期待値:

- 今回の検証で増えた口コミは2件だけ。V-1 は user_label=N、V-2 は user_label=P。
- 2件とも、source=qr_email_verified・by_target_salesperson=false・hash_format_ok=true・consents=1・consent_matches=true・users_per_hash=1。
- user_label が S-login・S-company の口コミ、または by_target_salesperson=true の口コミがない（V-3〜V-7 による登録がない）。
- 検証より前に、同じ営業へ投稿した口コミがある場合は、created_at で区別する。

### IP による口コミの紐づけの確認（調査6点の6・読み取りのみ）

QR 経由のログイン後に呼ばれる `link_anonymous_reviews_by_ip` が、無効化されたまま（口コミを更新しない）であることを確認する。security-model.md と p0-security-plan.md には「本番は常に0を返す（無効化済み）」と記録されている。migration に定義はない（SQL Editor で無効化された）。**本番の SQL Editor で実行する**（dev で実行してもよい）。関数の本体は出力しない。

```sql
SELECT p.oid::regprocedure AS func,
       p.prosecdef AS security_definer,
       lower(p.prosrc) ~ '\mupdate\M' AS body_has_update,
       lower(p.prosrc) ~ 'anonymous_reviews' AS body_mentions_reviews,
       length(p.prosrc) AS body_length,
       has_function_privilege('anon', p.oid, 'EXECUTE') AS anon_exec,
       has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated_exec
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public' AND p.proname = 'link_anonymous_reviews_by_ip';
```

期待値:

- 1行が返り、body_has_update=false・body_mentions_reviews=false（無効化されている）。
- authenticated_exec=true は想定どおり（ログインしたユーザーの JWT で呼ばれ、0を返す）。
- 0行の場合は、関数が削除されている。紐づけは起きない（ログイン画面は呼び出しの失敗を無視する）ため、問題なしとして報告する。
- body_has_update=true、または body_mentions_reviews=true の場合は、紐づけが有効な可能性があるため、停止して報告する。

**BUG-03 の完了条件**: V-7（V-7a〜c・V-7d）と V-8 が期待どおりで、IP 紐づけの確認で無効化が確認できたとき、dev 検証を完了とする。その後、commit → push（ユーザー）→ デプロイ → 本番で A-8b を再テストする（それぞれ別途承認）。

### dev 検証の結果（2026-12-22・3回目）→ dev 検証完了

| # | 結果 |
|---|---|
| V-7a | **PASS**。403・selfReview=true（ログイン用メールでメール認証したセッションによる自己口コミを、API で拒否） |
| V-7b | **PASS**。409・authMismatch=true |
| V-7c | **PASS**。409・authMismatch=true |
| V-7d | **PASS**。3件とも 401・selfReview=false・authMismatch=false（パスワードでログインしたセッションでは投稿できない） |
| V-8 | **PASS**。正常な投稿は2件（V-1: id=7b2a8183-6bff-4f75-9a10-049a7c14ea3b・user_label=N、V-2: id=5557d158-2c20-4452-b13b-d4cb713369a5・user_label=P）。どちらも source=qr_email_verified・status=visible・by_target_salesperson=false・hash_format_ok=true・consents=1・consent_matches=true・users_per_hash=1。それ以外の口コミの登録はなかった（2026-12-07 の既存の口コミ1件は対象外） |
| IP 紐づけ（本番・読み取りのみ） | **PASS**。`link_anonymous_reviews_by_ip(text)`: security_definer=true・body_has_update=false・body_mentions_reviews=false・body_length=59。無効化を維持していて、追加の修正は不要。anon_exec=true・authenticated_exec=true だが、本体は口コミを更新しないため、紐づけは起きない（関数の DROP は TODO.md の既存の公開後項目 P1-6） |

**判定（2026-12-22）**: V-1〜V-8 と IP 紐づけの確認がすべて期待どおりのため、**BUG-03 の dev 検証は完了**。BUG-03 全体は、本番反映と本番での再テストが終わるまで完了扱いにしない。

dev の検証データ（V-1・V-2 の口コミ2件と同意記録）は残している。削除は別途承認を得てから行う。

### 本番反映と本番での再テスト（BUG-03）

DB の変更はないため、migration の適用は不要。コードだけを反映する。

1. commit（BUG-03 関連のファイルだけ）
2. push（ユーザーが実施。main は fast-forward。force push は禁止）
3. Vercel の Production デプロイが Ready になり、Commit が手順1の ID であることを確認する
4. 本番での再テスト（下の P-1〜P-4。テスト用の営業 sales01 の QR だけを使い、実営業の参加者には影響を与えない）
5. Phase 8 の残りの項目（A-13、A-1 のスマートフォンでの表示と制定日、A-2 の規約に同意しないときの拒否）
6. 本番のテストデータの後片付け（別途承認）

ロールバック: コードだけの変更なので、Vercel の Instant Rollback で 19b27d7 に戻せる。DB の作業は不要。

| # | 操作（本番 ie-hitooshi.jp・ブラウザ A = 通常、B = InPrivate） | 期待値 |
|---|---|---|
| P-1 | A で sales01 としてログインした後、同じブラウザで sales01 の QR を開き、buyer01 で送信する → 最新の Magic Link を A で開く → 投稿する | フォームに buyer01 のアドレスが表示され、投稿が完了する（A-8b の再テスト） |
| P-2 | A で sales01 としてログインする。B で sales01 の QR を開き、buyer01 で送信する。届いたリンクを A のアドレスバーに貼って開く | エラーになり、フォームに進まない。A の sales01 のログインは維持される |
| P-3 | sales01 の QR を開き、sales01 のログイン用メールで認証してから投稿する | 「担当営業ご本人の…」と表示され、投稿されない |
| P-4 | A-14 の確認 SQL（本番・読み取りのみ）を実行する | test_reviews に、user_label=buyer01 の口コミが1件増える（status=visible・source=qr_email_verified・consent 1件）。旧 A-8b の口コミ（user_label=sales01）は残っている。counts は A-14 の時点から anonymous_reviews と review_consents が1件ずつ増え、それ以外は変わらない |

P-1〜P-4 が期待どおりなら、BUG-03 を完了とする。旧 A-8b の口コミ（sales01 の名義）は、テストデータの後片付けで削除する（別途承認）。

### dev 検証の手順（ユーザーが操作する）

準備:

- `npm run dev` を起動し、表示に `Environments: .env.development.local` があることを確認する（本番には接続しない）。
- dev の Supabase の Auth → URL Configuration で、Redirect URLs に `http://localhost:3000/review/**`（または `http://localhost:3000/**`）があることを確認する。ない場合は、Magic Link の戻り先がトップページになり、V-2 以降を実施できないので報告する。
- dev のテスト用アカウント（受信できるアドレスを使う）:
  - 営業 S: QR トークンがある営業。ログイン用メール S-login、会社メール S-company（会社情報設定タブに登録済み。受信できるアドレスであること。必要なら dev で登録し直す）
  - 施主 P: 登録済みの施主（Magic Link が届く）
  - 未登録のアドレス N（OTP が届く）
- ブラウザ環境を2つ使う: A（通常のブラウザ）と、B（別のブラウザ、またはシークレットウィンドウ）。B は「別の端末」の代わりにも使う。
- 投稿が成功するのは V-1・V-2 の2件だけ。それ以外はすべて拒否されるのが期待値。

| # | 対象 | 操作 | 期待値 |
|---|---|---|---|
| V-1 | 未登録メールの OTP 投稿 | A（ログインなし）で S の QR を開き、N で送信 → 8桁のコードを入力 → 投稿 | フォームに N が表示される。投稿が成功する |
| V-2 | 登録済みメールの Magic Link 投稿・同じブラウザに別アカウントのセッションが残っている場合・他端末のログイン状態の維持 | ①B で P として `/auth/login` からログインし、下の「セッション数 SQL」を実行して値を控える ②A で S としてログインした後、同じブラウザで S の QR を開き、P で送信する（このとき A の S はログアウトされる＝F-3）③届いた最新のリンクを A で開く → 投稿する ④B で `/mypage` を再読み込みし、セッション数 SQL を再実行する | ③フォームに P が表示され、投稿が成功する。④B は P のログインのまま。セッション数は①と同じ値（A のセッションだけが消える）。0 になったら FAIL（全端末ログアウト） |
| V-3 | 別のブラウザのセッションが残っている場合（今回の不具合の再現手順） | A で S としてログインする。B で S の QR を開き、P で送信する。届いたリンクの URL をコピーし、A のアドレスバーに貼って開く | フォームに進まず、「メール認証を確認できませんでした…」のエラーが表示される。A の S のログインは維持される（ダッシュボードを再読み込みして確認）。投稿されない |
| V-4 | 認証リンクの失敗 | A で S の QR を開き、P で送信する → 60秒後に再送する → **古い方**のメールのリンクを A で開く。続けて、V-2 で使ったリンクをもう一度開く | どちらもフォームに進まずエラーになる。投稿されない |
| V-5 | 営業本人のログイン用メールによる自己口コミ | A で S の QR を開き、S-login で送信する → リンクを A で開く → フォームで入力して投稿する | フォームまでは進む（S-login と表示される）。投稿時に「担当営業ご本人のアカウントまたはメールアドレスからは、口コミを投稿できません。」と表示され、投稿されない（403）。**ここで画面を閉じずに V-7 へ** |
| V-6 | 営業本人の会社メールによる自己口コミ | A で S の QR を開き、S-company で送信する → コード入力（未登録のアドレスなら OTP）またはリンク → 投稿する | V-5 と同じメッセージで拒否される（403）。投稿されない |
| V-7 | API への直接アクセス（自己口コミ・メールの不一致） | V-5 の画面で DevTools → Network を開き、失敗した `submit-email-verified` の要求を右クリック →「Copy as cURL (bash)」。Git Bash で ①そのまま実行する ②`--data-raw` 内の `expected_email` の値だけを別のアドレスに書き換えて実行する | ①403（自己口コミ）②409（メールの不一致）。どちらも投稿されない。**コピーした cURL にはアクセストークンが含まれるため、共有・保存しない。結果はステータスコードだけを報告する** |
| V-8 | 正常投稿の整合性 | 下の「整合性 SQL」を実行する | V-1 の口コミ: user_label=N。V-2 の口コミ: user_label=P。どちらも by_target_salesperson=false・consents=1・consent_matches=true・users_per_hash=1。V-3〜V-7 による口コミは存在しない（件数は2件増えただけ） |

セッション数 SQL（dev・読み取りのみ。V-2 の①と④で実行する）:

```sql
SELECT count(*) AS p_sessions
FROM auth.sessions s
JOIN auth.users u ON u.id = s.user_id
WHERE u.email = lower('<施主Pのアドレス>');
```

整合性 SQL（dev・読み取りのみ。メールアドレスは出力しない）:

```sql
WITH x(label, email) AS (
  VALUES ('S-login', lower('<営業Sのログイン用メール>')),
         ('S-company', lower('<営業Sの会社メール>')),
         ('P', lower('<施主Pのアドレス>')),
         ('N', lower('<未登録のアドレスN>'))
),
tu AS (SELECT u.id, x.label FROM x JOIN auth.users u ON u.email = x.email),
sp AS (SELECT id, user_id FROM public.salesperson_profiles WHERE qr_token = '<営業SのQRトークン>'::uuid)
SELECT ar.id, ar.created_at, ar.source,
       (SELECT tu.label FROM tu WHERE tu.id = ar.user_id) AS user_label,
       (ar.user_id = (SELECT user_id FROM sp)) AS by_target_salesperson,
       (SELECT count(*) FROM public.review_consents rc WHERE rc.review_id = ar.id) AS consents,
       (SELECT bool_and(rc.user_id = ar.user_id AND rc.email_hash = ar.email_hash)
          FROM public.review_consents rc WHERE rc.review_id = ar.id) AS consent_matches,
       (SELECT count(DISTINCT ar2.user_id) FROM public.anonymous_reviews ar2
         WHERE ar2.email_hash = ar.email_hash) AS users_per_hash
FROM public.anonymous_reviews ar
WHERE ar.salesperson_id = (SELECT id FROM sp)
ORDER BY ar.created_at DESC
LIMIT 10;
```

メールハッシュは、サーバー専用のペッパーを使って API が投稿者のメールから作るため、SQL では元のメールとの対応を直接確認できない。そこで、「同意記録のハッシュと一致する」ことと、「同じハッシュが1人のユーザーにしか対応しない」ことで整合性を確認する。

判定: V-1〜V-8 がすべて期待どおりなら PASS。dev の検証用の口コミ（V-1・V-2 の2件）と同意記録は、検証の後に ID を指定して削除する（別途承認）。

dev PASS の後の流れ（それぞれ別途承認）: commit → push（ユーザー）→ Vercel デプロイ → 本番で A-8b を再テストする（V-1・V-2 に相当する手順と、V-3 の拒否）→ Phase 8 の残りの項目。

### 本番のテストデータの扱い

A-8b の口コミ（sales01 の名義）と同意記録は、修正をデプロイした後の A-8b の再テストが終わるまで保持する。その後、既存の後片付けの手順で、ほかのテストデータと一緒に削除する（別途承認）。

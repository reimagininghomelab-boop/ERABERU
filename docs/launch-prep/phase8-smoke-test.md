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
| A-13 画像の匿名アクセス | 下の「A-13 の実施手順」（2026-12-22 改訂）を行う（A-5 の後） | 実在するオブジェクトの正確なパスに対して、一覧は `[]`、署名付き URL の発行・公開 URL・認証付き取得はいずれも失敗する。存在しないパスでの拒否は PASS にしない |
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

### curl ②③: Edge Function・Storage（③は旧手順。A-13 は下の改訂手順を使う）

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

### A-13 の実施手順（2026-12-22 改訂・存在するオブジェクトの正確なパスで確認する）

Storage は、オブジェクトが存在しない場合も、権限がなくて読めない場合も、同じ「Object not found」を返す。そのため、**存在しないパスで拒否されても PASS にしない**。手順1で本番にオブジェクトが実在することと、その正確なパスを確認し、手順2でそのパスに匿名でアクセスして拒否されることを確認する。

手順1（本番 SQL Editor・読み取りのみ）:

```sql
SELECT o.name AS object_name,
       o.bucket_id,
       b.public AS bucket_public,
       o.created_at,
       o.metadata->>'size' AS size_bytes,
       o.metadata->>'mimetype' AS mimetype,
       (o.name = sp.profile_image_url) AS matches_profile_image_url,
       sp.status AS salesperson_status
FROM auth.users u
JOIN storage.objects o
  ON o.bucket_id = 'profile-images' AND o.name LIKE u.id::text || '/%'
JOIN storage.buckets b ON b.id = o.bucket_id
LEFT JOIN public.salesperson_profiles sp ON sp.user_id = u.id
WHERE u.email = 'ie.hitooshi+sales01@gmail.com';
```

期待値: 1行（`<sales01 の user_id>/avatar.jpg`）・bucket_public=false・size_bytes が0より大きい・matches_profile_image_url=true・salesperson_status=pending。0行の場合は A-13 を実施できないため報告する（存在しないパスでの確認は行わない）。

手順2（PowerShell。Windows PowerShell 5.1 と PowerShell 7 の両方で動く）: anon キーは Vercel の環境変数 `NEXT_PUBLIC_SUPABASE_ANON_KEY` の値を、オブジェクト名は手順1の object_name を、それぞれ入力する。どちらも画面とコマンド履歴には残らない。成功した場合も、署名付き URL や画像の内容は表示せず、ステータスコードと長さだけを表示する。

```powershell
$URL  = 'https://jydawtmlshofviszztbu.supabase.co'
$ANON = Read-Host 'anon キー（NEXT_PUBLIC_SUPABASE_ANON_KEY）'
$OBJ  = (Read-Host '手順1の object_name').Trim()
if ($OBJ -notmatch '^[0-9a-f-]{36}/[^/]+$') { throw 'object_name の形式が違う（<uuid>/<ファイル名>）' }
$H = @{ apikey = $ANON; Authorization = "Bearer $ANON" }
function Probe($Label, $Method, $Uri, $Body) {
  $p = @{ Uri = $Uri; Method = $Method; Headers = $H; UseBasicParsing = $true }
  if ($Body) { $p.Body = $Body; $p.ContentType = 'application/json' }
  try {
    $r = Invoke-WebRequest @p
    $len = if ($r.RawContentLength) { $r.RawContentLength } else { $r.Content.Length }
    '{0}: {1} 成功（内容は表示しない・長さ {2}）' -f $Label, [int]$r.StatusCode, $len
  } catch {
    $code = if ($_.Exception.Response) { [int]$_.Exception.Response.StatusCode } else { 'ERR' }
    $msg  = if ($_.ErrorDetails -and $_.ErrorDetails.Message) { $_.ErrorDetails.Message } else { $_.Exception.Message }
    '{0}: {1} {2}' -f $Label, $code, $msg
  }
}
$prefix = $OBJ.Split('/')[0]
Probe 'A13-1 一覧'             POST "$URL/storage/v1/object/list/profile-images" (@{ prefix = $prefix; limit = 10 } | ConvertTo-Json)
Probe 'A13-2 署名付きURL発行'  POST "$URL/storage/v1/object/sign/profile-images/$OBJ" '{"expiresIn":60}'
Probe 'A13-3 公開URL'          GET  "$URL/storage/v1/object/public/profile-images/$OBJ" $null
Probe 'A13-4 認証付き取得'     GET  "$URL/storage/v1/object/authenticated/profile-images/$OBJ" $null
Remove-Variable ANON
```

期待値:

- A13-1: 200 で、内容が `[]`。オブジェクトが実在するのに、一覧に出てこない。
- A13-2・A13-3・A13-4: いずれも失敗する（400 または 404。メッセージは Object not found / Bucket not found など）。
- 「成功」の行が1つでもあれば FAIL として停止する。

手順1でオブジェクトの実在を確認し、手順2で同じパスが拒否されることを確認できたときだけ PASS とする。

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

## テストデータの後片付け（2026-12-22 準備・実行は別途承認）

状態: **完了（2026-12-23）**。C-1 Q1〜Q3 PASS → D-1（画像と空フォルダを Dashboard から削除）→ D-2 正常終了 → D-3（認証ユーザー3件を Dashboard から削除）→ C-2 全項目 PASS。

実施メモ: D-1 で画像を削除した後に `.emptyFolderPlaceholder` が残り、D-2 の安全装置（Storage オブジェクトの残存検査）で停止した。Dashboard の Storage から空フォルダを削除し、残存0件を確認してから D-2 を再実行して、正常終了した。安全装置と SQL のロジックは変更していない。

C-2 の実測: auth_users=5・salesperson_profiles=1・anonymous_reviews=0・review_consents=1・image_objects=0・unlocked_profiles=0・offers=0・safe_view_rows=0。orphans 4項目と、テストデータの残存5項目はすべて0。保護対象5件（既存の review02 のアカウントを含む）は保持した。

### 削除対象（今回の Phase 8 で作成したものだけ）

| 種別 | 対象 | 件数 | 削除の経路 |
|---|---|---|---|
| Storage | `profile-images/f6d7eba2-2f76-4958-af7d-88a00783c7f8/avatar.jpg`（sales01 の画像・15,222 バイト） | 1 | **Dashboard の Storage 画面から削除**（Storage API の正式な経路。`storage.objects` を直接 DELETE しない） |
| 同意記録 | review_consents のうち、テスト口コミ3件に紐づくもの | 3 | D-2 の SQL |
| 口コミ | テスト営業への口コミ（A-8a の review01、旧 A-8b 938890e9-… の sales01、P-1 1956feba-… の buyer01） | 3 | D-2 の SQL |
| 営業 | sales01 の salesperson_profiles（pending） | 1 | D-2 の SQL |
| 会社メール確認・所属変更記録 | テスト営業の company_email_verifications・salesperson_affiliation_log | C-1 で確認 | 営業の削除で連鎖削除（ON DELETE CASCADE。所属変更記録は UPDATE と TRUNCATE だけが禁止で、DELETE は可能） |
| 認証ユーザー | sales01・buyer01・review01（`ie.hitooshi+<label>@gmail.com`。company01 は auth ユーザーを作らない） | 3 | **Dashboard の Authentication → Users から削除**（identities・sessions などは Supabase が削除する） |

対象外（削除しない）:

- 既存の実営業テスト参加者（salesperson_profiles の残り1件）と、その auth ユーザー
- 既存の同意記録（review_consents の残り1件）
- `signup_rate_limits`（ペッパー付きのハッシュだけで、個人を特定できない。時間の経過で役目を終える）
- Supabase の Auth の監査ログ、Vercel のログ、受信箱のメール（管理外）
- dev のデータ（別の承認事項）

### 依存関係と順序

1. **D-1 Storage の画像** を先に削除する。auth ユーザーが Storage のオブジェクトを所有していると、ユーザーを削除できない場合がある。D-2 の SQL は、画像が残っていると停止する。
2. **D-2 DB の行** を1つの DO ブロックで削除する。全体が1つのトランザクションなので、途中で失敗すればすべて元に戻る。順序は、同意記録 → 口コミ → 営業（会社メール確認と所属変更記録は連鎖削除）。最後に、保護対象の行が変わっていないことと、認証ユーザーの削除を妨げる参照が残っていないことを確認する。
3. **D-3 認証ユーザー** を Dashboard から削除する。public スキーマの CASCADE 参照（C-1 の Q2 で確認したもの）も、Supabase の削除で一緒に消える。
4. **C-2 削除後の確認**。

### C-1 削除前の確認（本番 SQL Editor・読み取りのみ。Q1〜Q3 を順に実行する）

Q1 対象と保護対象の一覧:

```sql
WITH tu AS (
  SELECT u.id, split_part(split_part(u.email, '+', 2), '@', 1) AS label
  FROM auth.users u WHERE u.email LIKE 'ie.hitooshi+%01@gmail.com'
),
sp AS (SELECT s.id, s.user_id, s.status FROM public.salesperson_profiles s WHERE s.user_id IN (SELECT id FROM tu)),
ar AS (SELECT a.id, a.user_id FROM public.anonymous_reviews a WHERE a.salesperson_id IN (SELECT id FROM sp))
SELECT jsonb_build_object(
  'test_users', (SELECT jsonb_agg(jsonb_build_object('label', label, 'id', id) ORDER BY label) FROM tu),
  'other_plus_address_users', (SELECT count(*) FROM auth.users u
                                WHERE u.email LIKE 'ie.hitooshi+%@gmail.com' AND u.id NOT IN (SELECT id FROM tu)),
  'test_salesperson', (SELECT jsonb_agg(jsonb_build_object('id', sp.id, 'status', sp.status,
                         'is_sales01_uid', sp.user_id = 'f6d7eba2-2f76-4958-af7d-88a00783c7f8')) FROM sp),
  'test_reviews', (SELECT jsonb_agg(jsonb_build_object('id', ar.id,
                     'user_label', (SELECT tu.label FROM tu WHERE tu.id = ar.user_id)) ORDER BY ar.id) FROM ar),
  'test_review_consents', (SELECT count(*) FROM public.review_consents rc WHERE rc.review_id IN (SELECT id FROM ar)),
  'stray_test_consents', (SELECT count(*) FROM public.review_consents rc
                           WHERE rc.user_id IN (SELECT id FROM tu)
                             AND (rc.review_id IS NULL OR rc.review_id NOT IN (SELECT id FROM ar))),
  'test_user_reviews_elsewhere', (SELECT count(*) FROM public.anonymous_reviews a
                                   WHERE a.user_id IN (SELECT id FROM tu) AND a.id NOT IN (SELECT id FROM ar)),
  'company_email_verifications', (SELECT count(*) FROM public.company_email_verifications v WHERE v.salesperson_id IN (SELECT id FROM sp)),
  'affiliation_log', (SELECT count(*) FROM public.salesperson_affiliation_log l WHERE l.salesperson_id IN (SELECT id FROM sp)),
  'favorites', (SELECT count(*) FROM public.favorites f
                 WHERE f.user_id IN (SELECT id FROM tu) OR f.salesperson_id IN (SELECT id FROM sp)),
  'storage_objects', (SELECT jsonb_agg(jsonb_build_object('bucket', o.bucket_id, 'name', o.name))
                        FROM storage.objects o WHERE split_part(o.name, '/', 1) IN (SELECT id::text FROM tu)),
  'protected', jsonb_build_object(
    'auth_users',           (SELECT count(*) FROM auth.users WHERE id NOT IN (SELECT id FROM tu)),
    'salesperson_profiles', (SELECT count(*) FROM public.salesperson_profiles WHERE id NOT IN (SELECT id FROM sp)),
    'anonymous_reviews',    (SELECT count(*) FROM public.anonymous_reviews WHERE id NOT IN (SELECT id FROM ar)),
    'review_consents',      (SELECT count(*) FROM public.review_consents
                              WHERE review_id IS NULL OR review_id NOT IN (SELECT id FROM ar)),
    'image_objects',        (SELECT count(*) FROM storage.objects
                              WHERE bucket_id = 'profile-images' AND split_part(name, '/', 1) NOT IN (SELECT id::text FROM tu))),
  'baseline_orphans', jsonb_build_object(
    'consents_without_review', (SELECT count(*) FROM public.review_consents rc
                                 WHERE rc.review_id IS NOT NULL
                                   AND NOT EXISTS (SELECT 1 FROM public.anonymous_reviews a WHERE a.id = rc.review_id)))
) AS result;
```

期待値:

- **対象**:
  - test_users は3件（buyer01・review01・sales01）。
  - test_salesperson は1件（status=pending・is_sales01_uid=true）。
  - test_reviews は3件で、938890e9-…（sales01）・1956feba-…（buyer01）・review01 の1件。
  - test_review_consents=3。
  - storage_objects は1件（`profile-images` / `f6d7eba2-…/avatar.jpg`）。
- **0であるべき項目**: stray_test_consents=0・test_user_reviews_elsewhere=0・favorites=0。
- **保護対象**: salesperson_profiles=1・anonymous_reviews=0・review_consents=1。auth_users・image_objects・baseline_orphans の値を控えておく（C-2 で比べる）。
- other_plus_address_users は参考値（`+01` 以外の過去のテスト用アドレス。今回は削除しない）。

Q2 外部キーと、テストデータへの参照の件数（削除時の動作を本番から読み取る）:

```sql
-- 2026-12-22 修正: `= ANY ((SELECT ...))` は二重の括弧でもサブクエリとして解釈され、uuid = uuid[] の型エラーになるため、IN に変更した
WITH tu AS (SELECT array_agg(u.id) AS ids FROM auth.users u WHERE u.email LIKE 'ie.hitooshi+%01@gmail.com'),
sp AS (SELECT array_agg(s.id) AS ids FROM public.salesperson_profiles s
        WHERE s.user_id IN (SELECT u.id FROM auth.users u WHERE u.email LIKE 'ie.hitooshi+%01@gmail.com')),
ar AS (SELECT array_agg(a.id) AS ids FROM public.anonymous_reviews a
        WHERE a.salesperson_id IN (SELECT s.id FROM public.salesperson_profiles s
                                     JOIN auth.users u ON u.id = s.user_id
                                    WHERE u.email LIKE 'ie.hitooshi+%01@gmail.com')),
fk AS (
  SELECT c.conrelid::regclass AS tbl, a.attname AS col,
         CASE c.confrelid WHEN 'auth.users'::regclass THEN 'auth.users'
                          WHEN 'public.salesperson_profiles'::regclass THEN 'salesperson_profiles'
                          ELSE 'anonymous_reviews' END AS ref,
         CASE c.confdeltype WHEN 'a' THEN 'NO ACTION' WHEN 'r' THEN 'RESTRICT' WHEN 'c' THEN 'CASCADE'
                            WHEN 'n' THEN 'SET NULL' WHEN 'd' THEN 'SET DEFAULT' END AS on_delete
  FROM pg_constraint c
  JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = c.conkey[1]
  WHERE c.contype = 'f' AND array_length(c.conkey, 1) = 1
    AND c.confrelid IN ('auth.users'::regclass, 'public.salesperson_profiles'::regclass, 'public.anonymous_reviews'::regclass)
)
SELECT fk.tbl::text AS table_name, fk.col, fk.ref, fk.on_delete,
       (xpath('/row/c/text()', query_to_xml(format('SELECT count(*) AS c FROM %s WHERE %I = ANY (%L::uuid[])',
          fk.tbl, fk.col,
          CASE fk.ref WHEN 'auth.users' THEN (SELECT ids FROM tu)::text
                      WHEN 'salesperson_profiles' THEN (SELECT ids FROM sp)::text
                      ELSE (SELECT ids FROM ar)::text END), false, true, '')))[1]::text::int AS refs_to_test
FROM fk
ORDER BY refs_to_test DESC, 1, 2;
```

期待値と判定:

- refs_to_test が1以上の行は、次のどれかであること。
  - auth スキーマのテーブル（identities・sessions など。Supabase の削除で消える）
  - salesperson_profiles.user_id
  - anonymous_reviews・review_consents の各列
  - company_email_verifications.salesperson_id・salesperson_affiliation_log.salesperson_id（CASCADE）
- **それ以外の public のテーブルで1以上の行があれば、削除の前に報告する**（手順に追加するかどうかを判断する）。
- 1以上の行の on_delete が NO ACTION または RESTRICT で、D-2 が削除しないテーブルのものであれば、D-3 が失敗する。D-2 の最後の確認でも停止する。

Q3 削除に関係するトリガー:

```sql
SELECT t.tgrelid::regclass AS table_name, t.tgname, t.tgenabled, pg_get_triggerdef(t.oid) AS definition
FROM pg_trigger t
WHERE NOT t.tgisinternal
  AND t.tgrelid IN ('public.anonymous_reviews'::regclass, 'public.review_consents'::regclass,
                    'public.salesperson_profiles'::regclass, 'public.company_email_verifications'::regclass,
                    'public.salesperson_affiliation_log'::regclass, 'public.favorites'::regclass, 'auth.users'::regclass)
ORDER BY 1, 2;
```

判定: 定義に `DELETE` を含むトリガーがあれば、内容を報告する（削除で別のデータが変わらないかを確認する）。所属変更記録の `block_affiliation_log_update`（UPDATE）と `block_affiliation_log_truncate`（TRUNCATE）は、DELETE を止めないので問題ない。

**C-1 が期待どおりで、Q2・Q3 に想定外の項目がない場合だけ、D-1〜D-3 に進む**（実行は別途承認）。

**C-1 の実測結果（2026-12-22・Q1〜Q3 すべて PASS）**:

| 区分 | 内容 |
|---|---|
| 保護対象 | 認証ユーザー5件・営業プロフィール1件・同意記録1件・口コミ0件・画像0件 |
| 削除対象 | 認証ユーザー3件（sales01 f6d7eba2-2f76-4958-af7d-88a00783c7f8、buyer01 ad3a5263-c7e0-47b2-bdee-41d802d7b872、review01 be3dc9c4-d812-422f-8012-ea44582dea43）、営業プロフィール1件（8e3f6f5c-27c5-44ed-834c-849a9a9a1dec）、口コミ3件（b3de9372-b285-4c5e-9917-50a979e3e007・938890e9-aab2-48a1-98e8-c55c846fbc33・1956feba-d30c-4afb-bcbe-49c1ecaa7ea8）、同意記録3件、画像1件、所属変更記録2件、会社メール確認記録1件 |
| 0件の確認 | 他の営業への口コミ・テスト口コミに紐づかない同意記録・お気に入りは、いずれも0件 |
| 外部キー・トリガー | 想定どおり |
| 手順書の修正 | Q2 で ANY の型エラーが発生したため、CTE を IN に修正した（上の Q2） |

D-2 は、この実測値（UUID と件数）で対象を限定するように改訂した。

### D-1 Storage の画像（Dashboard から）

Supabase Dashboard → Storage → `profile-images` → フォルダ `f6d7eba2-2f76-4958-af7d-88a00783c7f8` → `avatar.jpg` を選んで Delete。ほかのフォルダやファイルは選ばない。

### D-2 DB の行（本番 SQL Editor・1つの DO ブロック）

対象は、確定済みの UUID（2026-12-22 C-1 の実測）だけに限定する。認証ユーザーの UUID とメールアドレス、営業プロフィールの UUID・所有者・状態、口コミの UUID・所属先・投稿者、同意記録の投稿者とメールハッシュの一致を確認する。どれか1つでも想定と違えば、何も削除せずに停止する。

営業プロフィールの UUID は、C-1 Q1 の実測値 `8e3f6f5c-27c5-44ed-834c-849a9a9a1dec`。口コミ b3de9372-b285-4c5e-9917-50a979e3e007 の投稿者が review01 であることは、P-4 の本番 DB 検証で確認済み。

```sql
DO $$
DECLARE
  -- 確定済みの UUID（2026-12-22 C-1 の実測で確認）
  c_sales01  CONSTANT uuid := 'f6d7eba2-2f76-4958-af7d-88a00783c7f8';
  c_buyer01  CONSTANT uuid := 'ad3a5263-c7e0-47b2-bdee-41d802d7b872';
  c_review01 CONSTANT uuid := 'be3dc9c4-d812-422f-8012-ea44582dea43';
  c_sp_text  CONSTANT text := '8e3f6f5c-27c5-44ed-834c-849a9a9a1dec';  -- 営業プロフィール（C-1 Q1 の実測値）
  c_rv_a8a   CONSTANT uuid := 'b3de9372-b285-4c5e-9917-50a979e3e007';  -- A-8a（投稿者 review01）
  c_rv_a8b   CONSTANT uuid := '938890e9-aab2-48a1-98e8-c55c846fbc33';  -- 旧 A-8b（投稿者 sales01）
  c_rv_p1    CONSTANT uuid := '1956feba-d30c-4afb-bcbe-49c1ecaa7ea8';  -- P-1（投稿者 buyer01）
  v_users   uuid[];
  v_reviews uuid[];
  v_sp      uuid;
  n bigint;
  fp_sp_before text; fp_ar_before text; fp_rc_before text;
  fp_sp_after  text; fp_ar_after  text; fp_rc_after  text;
  r record;
BEGIN
  -- 0. UUID の形式
  IF c_sp_text !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN
    RAISE EXCEPTION '営業プロフィールの ID が UUID の形式ではない: %（何も削除していない）', c_sp_text;
  END IF;
  v_sp      := c_sp_text::uuid;
  v_users   := ARRAY[c_sales01, c_buyer01, c_review01];
  v_reviews := ARRAY[c_rv_a8a, c_rv_a8b, c_rv_p1];

  -- 1-1. 認証ユーザー: UUID とメールアドレスが一致し、パターンに一致するユーザーはこの3件だけ
  SELECT count(*) INTO n FROM auth.users u
   WHERE (u.id, lower(u.email)) IN ((c_sales01,  'ie.hitooshi+sales01@gmail.com'),
                                    (c_buyer01,  'ie.hitooshi+buyer01@gmail.com'),
                                    (c_review01, 'ie.hitooshi+review01@gmail.com'));
  IF n <> 3 THEN RAISE EXCEPTION '認証ユーザーの UUID とメールアドレスが一致しない（% / 3 件）', n; END IF;
  IF EXISTS (SELECT 1 FROM auth.users u WHERE u.email LIKE 'ie.hitooshi+%01@gmail.com' AND NOT (u.id = ANY (v_users))) THEN
    RAISE EXCEPTION 'パターンに一致する想定外の認証ユーザーがある';
  END IF;

  -- 1-2. 営業プロフィール: UUID・所有者（sales01）・pending が一致し、テスト用ユーザーの営業はこの1件だけ
  IF NOT EXISTS (SELECT 1 FROM public.salesperson_profiles s
                  WHERE s.id = v_sp AND s.user_id = c_sales01 AND s.status = 'pending') THEN
    RAISE EXCEPTION '営業プロフィールの UUID・所有者・状態が一致しない';
  END IF;
  IF EXISTS (SELECT 1 FROM public.salesperson_profiles s WHERE s.user_id = ANY (v_users) AND s.id <> v_sp) THEN
    RAISE EXCEPTION 'テスト用ユーザーに別の営業プロフィールがある';
  END IF;

  -- 1-3. 口コミ: UUID・所属先（テスト営業）・投稿者の組み合わせが一致し、テスト営業の口コミはこの3件だけ
  SELECT count(*) INTO n FROM public.anonymous_reviews a
   WHERE a.salesperson_id = v_sp
     AND (a.id, a.user_id) IN ((c_rv_a8a, c_review01), (c_rv_a8b, c_sales01), (c_rv_p1, c_buyer01));
  IF n <> 3 THEN RAISE EXCEPTION '口コミの UUID・所属先・投稿者が一致しない（% / 3 件）', n; END IF;
  IF EXISTS (SELECT 1 FROM public.anonymous_reviews a WHERE a.salesperson_id = v_sp AND NOT (a.id = ANY (v_reviews))) THEN
    RAISE EXCEPTION 'テスト営業に想定外の口コミがある';
  END IF;
  IF EXISTS (SELECT 1 FROM public.anonymous_reviews a WHERE a.user_id = ANY (v_users) AND NOT (a.id = ANY (v_reviews))) THEN
    RAISE EXCEPTION 'テスト用ユーザーが他の営業に投稿した口コミがある（対象外のため停止）';
  END IF;

  -- 1-4. 同意記録: テスト口コミに紐づくものが3件で、投稿者・メールハッシュが口コミと一致する
  SELECT count(*) INTO n FROM public.review_consents rc WHERE rc.review_id = ANY (v_reviews);
  IF n <> 3 THEN RAISE EXCEPTION 'テスト口コミの同意記録の件数が想定と違う: %', n; END IF;
  SELECT count(*) INTO n FROM public.review_consents rc
    JOIN public.anonymous_reviews a ON a.id = rc.review_id
   WHERE rc.review_id = ANY (v_reviews) AND rc.user_id = a.user_id AND rc.email_hash = a.email_hash;
  IF n <> 3 THEN RAISE EXCEPTION '同意記録の投稿者・メールハッシュが口コミと一致しない（% / 3 件）', n; END IF;
  IF EXISTS (SELECT 1 FROM public.review_consents rc
              WHERE rc.user_id = ANY (v_users) AND (rc.review_id IS NULL OR NOT (rc.review_id = ANY (v_reviews)))) THEN
    RAISE EXCEPTION 'テスト口コミに紐づかない、テスト用ユーザーの同意記録がある（停止）';
  END IF;

  -- 1-5. その他の依存（C-1 の実測: お気に入り0件・会社メール確認1件・所属変更記録2件・画像は D-1 で削除済みであること）
  IF EXISTS (SELECT 1 FROM public.favorites f WHERE f.user_id = ANY (v_users) OR f.salesperson_id = v_sp) THEN
    RAISE EXCEPTION 'テストデータに関係するお気に入りがある（停止）';
  END IF;
  SELECT count(*) INTO n FROM public.company_email_verifications v WHERE v.salesperson_id = v_sp;
  IF n <> 1 THEN RAISE EXCEPTION '会社メール確認記録の件数が想定と違う: %', n; END IF;
  SELECT count(*) INTO n FROM public.salesperson_affiliation_log l WHERE l.salesperson_id = v_sp;
  IF n <> 2 THEN RAISE EXCEPTION '所属変更記録の件数が想定と違う: %', n; END IF;
  IF EXISTS (SELECT 1 FROM storage.objects o WHERE split_part(o.name, '/', 1) IN (SELECT unnest(v_users)::text)) THEN
    RAISE EXCEPTION 'テスト用ユーザーの Storage オブジェクトが残っている。先に D-1（Dashboard の Storage）で削除する';
  END IF;

  -- 2. 保護対象の指紋（削除前。テストデータ以外の行の集合）
  SELECT count(*) || ':' || md5(coalesce(string_agg(s.id::text, ',' ORDER BY s.id), '')) INTO fp_sp_before
    FROM public.salesperson_profiles s WHERE s.id <> v_sp;
  SELECT count(*) || ':' || md5(coalesce(string_agg(a.id::text, ',' ORDER BY a.id), '')) INTO fp_ar_before
    FROM public.anonymous_reviews a WHERE NOT (a.id = ANY (v_reviews));
  SELECT count(*) || ':' || md5(coalesce(string_agg(md5(rc::text), ',' ORDER BY md5(rc::text)), '')) INTO fp_rc_before
    FROM public.review_consents rc WHERE rc.review_id IS NULL OR NOT (rc.review_id = ANY (v_reviews));

  -- 3. 削除（確定済みの UUID だけを対象にする。同意記録 → 口コミ → 営業。会社メール確認・所属変更記録は連鎖削除）
  DELETE FROM public.review_consents WHERE review_id = ANY (v_reviews);
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 3 THEN RAISE EXCEPTION '同意記録の削除件数が想定と違う: %', n; END IF;

  DELETE FROM public.anonymous_reviews WHERE id = ANY (v_reviews) AND salesperson_id = v_sp;
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 3 THEN RAISE EXCEPTION '口コミの削除件数が想定と違う: %', n; END IF;

  DELETE FROM public.salesperson_profiles WHERE id = v_sp AND user_id = c_sales01;
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 1 THEN RAISE EXCEPTION '営業の削除件数が想定と違う: %', n; END IF;

  IF EXISTS (SELECT 1 FROM public.company_email_verifications v WHERE v.salesperson_id = v_sp)
     OR EXISTS (SELECT 1 FROM public.salesperson_affiliation_log l WHERE l.salesperson_id = v_sp) THEN
    RAISE EXCEPTION '連鎖削除されるはずの記録が残っている（すべて元に戻す）';
  END IF;

  -- 4. 保護対象の行が変わっていないこと
  SELECT count(*) || ':' || md5(coalesce(string_agg(s.id::text, ',' ORDER BY s.id), '')) INTO fp_sp_after
    FROM public.salesperson_profiles s;
  SELECT count(*) || ':' || md5(coalesce(string_agg(a.id::text, ',' ORDER BY a.id), '')) INTO fp_ar_after
    FROM public.anonymous_reviews a;
  SELECT count(*) || ':' || md5(coalesce(string_agg(md5(rc::text), ',' ORDER BY md5(rc::text)), '')) INTO fp_rc_after
    FROM public.review_consents rc;
  IF fp_sp_before <> fp_sp_after OR fp_ar_before <> fp_ar_after OR fp_rc_before <> fp_rc_after THEN
    RAISE EXCEPTION '保護対象の行が変化した（すべて元に戻す）: sp % -> %, reviews % -> %, consents % -> %',
      fp_sp_before, fp_sp_after, fp_ar_before, fp_ar_after, fp_rc_before, fp_rc_after;
  END IF;

  -- 5. 認証ユーザーの削除を妨げる参照（auth スキーマ以外の NO ACTION / RESTRICT）が残っていないこと
  FOR r IN
    SELECT c.conrelid::regclass AS tbl, a.attname AS col
      FROM pg_constraint c
      JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = c.conkey[1]
      JOIN pg_class k ON k.oid = c.conrelid
      JOIN pg_namespace ns ON ns.oid = k.relnamespace
     WHERE c.contype = 'f' AND array_length(c.conkey, 1) = 1
       AND c.confrelid = 'auth.users'::regclass
       AND c.confdeltype IN ('a', 'r')
       AND ns.nspname <> 'auth'
  LOOP
    EXECUTE format('SELECT count(*) FROM %s WHERE %I = ANY ($1)', r.tbl, r.col) INTO n USING v_users;
    IF n > 0 THEN
      RAISE EXCEPTION '認証ユーザーの削除を妨げる参照が残る: %.%（% 件）。すべて元に戻す', r.tbl, r.col, n;
    END IF;
  END LOOP;

  RAISE NOTICE 'テストデータの削除: 同意記録 3・口コミ 3・テスト営業 1・会社メール確認 1・所属変更記録 2（後の2つは連鎖削除）';
END $$;
```

成功すると、エラーなしで完了する。エラーで止まった場合は、何も削除されていない。メッセージを報告する。

- 指紋の不一致が、実行中に実営業の参加者が投稿・登録したことによるものであれば、再実行してよい。
- それ以外の理由で止まった場合は、原因を確認するまで再実行しない。

### D-3 認証ユーザー（Dashboard から）

Supabase Dashboard → Authentication → Users で `ie.hitooshi+` を検索する。`ie.hitooshi+sales01@gmail.com`・`ie.hitooshi+buyer01@gmail.com`・`ie.hitooshi+review01@gmail.com` の3件だけを、1件ずつ Delete user で削除する。`+` のない運営用アドレスや、ほかのユーザーは選ばない。

### C-2 削除後の確認（本番 SQL Editor・読み取りのみ）

```sql
SELECT jsonb_build_object(
  'test_users_remaining',       (SELECT count(*) FROM auth.users WHERE email LIKE 'ie.hitooshi+%01@gmail.com'),
  'test_identities_remaining',  (SELECT count(*) FROM auth.identities WHERE user_id = 'f6d7eba2-2f76-4958-af7d-88a00783c7f8'),
  'test_salesperson_remaining', (SELECT count(*) FROM public.salesperson_profiles WHERE user_id = 'f6d7eba2-2f76-4958-af7d-88a00783c7f8'),
  'known_test_reviews_remaining', (SELECT count(*) FROM public.anonymous_reviews
                                    WHERE id IN ('938890e9-aab2-48a1-98e8-c55c846fbc33', '1956feba-d30c-4afb-bcbe-49c1ecaa7ea8')),
  'test_storage_objects',       (SELECT count(*) FROM storage.objects WHERE split_part(name, '/', 1) = 'f6d7eba2-2f76-4958-af7d-88a00783c7f8'),
  'orphans', jsonb_build_object(
    'reviews_without_salesperson', (SELECT count(*) FROM public.anonymous_reviews a
                                     WHERE NOT EXISTS (SELECT 1 FROM public.salesperson_profiles s WHERE s.id = a.salesperson_id)),
    'consents_without_review',     (SELECT count(*) FROM public.review_consents rc
                                     WHERE rc.review_id IS NOT NULL
                                       AND NOT EXISTS (SELECT 1 FROM public.anonymous_reviews a WHERE a.id = rc.review_id)),
    'email_verifications_without_salesperson', (SELECT count(*) FROM public.company_email_verifications v
                                     WHERE NOT EXISTS (SELECT 1 FROM public.salesperson_profiles s WHERE s.id = v.salesperson_id)),
    'affiliation_log_without_salesperson', (SELECT count(*) FROM public.salesperson_affiliation_log l
                                     WHERE NOT EXISTS (SELECT 1 FROM public.salesperson_profiles s WHERE s.id = l.salesperson_id))),
  'counts', jsonb_build_object(
    'auth_users',           (SELECT count(*) FROM auth.users),
    'salesperson_profiles', (SELECT count(*) FROM public.salesperson_profiles),
    'anonymous_reviews',    (SELECT count(*) FROM public.anonymous_reviews),
    'review_consents',      (SELECT count(*) FROM public.review_consents),
    'image_objects',        (SELECT count(*) FROM storage.objects WHERE bucket_id = 'profile-images'),
    'unlocked_profiles',    (SELECT count(*) FROM public.unlocked_profiles),
    'offers',               (SELECT count(*) FROM public.offers),
    'safe_view_rows',       (SELECT count(*) FROM public.safe_salesperson_profiles))
) AS result;
```

期待値:

- `*_remaining` と test_storage_objects がすべて0。
- orphans は reviews・email_verifications・affiliation_log が0。consents_without_review は C-1 の baseline_orphans と同じ値。
- counts は C-1 の protected と同じ値。auth_users・salesperson_profiles=1・anonymous_reviews=0・review_consents=1・image_objects。unlocked_profiles=0・offers=0・safe_view_rows=0。
- 実営業の参加者がその間に登録・投稿していれば、その分だけ増える。

## 実施記録

| # | 結果（2026-12-21〜22） |
|---|---|
| A-1 | **PASS**（2026-12-23。日付は「法的ページの日付の最終方針」のとおり）。画面上 PASS（2026-12-22）。法的ページ3件を 400×645 のレスポンシブ表示で確認した（崩れ・文字の欠落・横スクロールなし）。スマートフォン実機は未確認。利用規約・プライバシーポリシーの制定日は 2026年12月24日。適用開始日の行はなく、特商法の表記に日付はない（判断は下の「法的ページの日付」） |
| A-2 | 画面上 PASS（2026-12-22）。既存のテスト営業の情報を入力し、規約に同意しないまま確認メールの送信を操作したが、メール認証画面に進まなかった。メールの配送と DB は未確認 |
| A-3 | PASS（OTP 認証） |
| A-4 | PASS（プロフィール登録） |
| A-5 | PASS（プロフィール画像の登録） |
| A-6 | 画面上は PASS（会社メール認証）。is_verified=false・pending のままであることは A-14 で確認する |
| A-7 | PASS（施主登録） |
| A-8a | 投稿成功（未登録のアドレス・OTP） |
| A-8b | 投稿は成功したが、投稿者が buyer01 ではなく sales01（対象営業本人）になっていた（A-14 で判明。BUG-03）。**BUG-03 の修正後に本番で再テストし、PASS**（P-1・P-4。口コミ 1956feba-d30c-4afb-bcbe-49c1ecaa7ea8 が buyer01 に紐づく） |
| A-9 | PASS。営業2件（承認待ち2件・公開0件）・口コミ2件 |
| A-10 | PASS。AI 紹介文の生成機能とボタンがない・AI 検索がない |
| A-11 | PASS（6本とも期待どおり） |
| A-12 | PASS（Edge Function が 503 を返した） |
| A-13 | **PASS**（2026-12-22）。実在する画像 `f6d7eba2-2f76-4958-af7d-88a00783c7f8/avatar.jpg`（bucket_public=false・15,222 バイト・profile_image_url と一致・営業は pending）に対して、匿名で、A13-1 一覧 200・空配列、A13-2 署名付き URL の発行 400、A13-3 公開 URL 400、A13-4 認証付き取得 400 |
| A-14 | 件数・規約・status=pending・is_verified=false・ブランドのスナップショットは期待どおり。**A-8b の投稿者だけが sales01 で異常** → BUG-03 として停止（2026-12-22） |

**テストの状態（2026-12-22）**: A-2〜A-14 は PASS（A-2 は画面上）。A-8b は BUG-03 の修正後に本番で再テストして PASS。**BUG-03 は本番を含めて完了**。A-1 は画面上 PASS で、法的ページの日付の扱いがユーザーの最終判断待ち。本番のテストデータは保持している（後片付けの手順は準備済み・実行は別途承認）。

### 法的ページの日付（2026-12-22 確認・コードの変更なし）

- **確定記録**: production-deployment-plan.md §1（2026-12-18 完了）に「制定日/適用開始日 2026年12月24日」、§2 に「`src/app/terms/page.tsx`（制定日・適用開始日・事業者情報反映）」とある。
- **実装**: 利用規約・プライバシーポリシーとも「制定日：2026年12月24日」「バージョン：1.0」だけ。df3fa96 で「制定日：2026年●月●日」の仮の値を置き換えただけで、適用開始日の行は当初から存在しない。特商法の表記に日付はない。
- **判断**:
  - 適用開始日を、制定日とは別の行として表示することを定めた仕様は、記録上見当たらない。「制定日/適用開始日」が2つの表示項目を指すのか、「制定日をもって適用を開始する（同じ日）」という意味なのかは、記録からは確定できない（**未確認**）。A-1 の期待値は、この記録をそのまま写したもの。
  - 制定日と、記録上の適用開始日（どちらも 2026年12月24日）は一致しているため、日付の値に食い違いはない。
  - **A-1 の日付の確認は「表示されている日付は記録と一致」とし、別の行を追加するかどうかはユーザーの判断事項とする**。
- **法令面（参考。法的な助言ではない）**: 利用規約・プライバシーポリシー・特商法の表記に、適用開始日の記載を義務づける規定は把握していない。規約を変更するときの効力発生日の周知は、規約の第17条（規約の変更）に定めがある。
- **注意点**: 本番では、既に terms_1.0 / privacy_1.0 への同意を記録している（テスト登録など）。ページ上の制定日は 2026年12月24日のため、それより前に登録・同意したユーザーは、同意日が制定日より前になる。12月24日より前に実営業の参加者が登録する可能性がある場合は、扱いの判断が必要。
- **選択肢**:
  - (a) 現状のまま（制定日を適用開始日として扱うことを、記録で明確にする。コードの変更なし）
  - (b) 「施行日」などの行を追加する（コードの変更。承認が必要）

### 法的ページの日付の最終方針（2026-12-23 ユーザー決定）

- 制定日と正式な適用開始日は、ともに 2026年12月24日とする。適用開始日を別の行として表示することはしない。
- 特商法ページの日付の表記は、現状のままとする。
- 正式公開より前の同意記録は、変更せずに保持する。
- 規約に実質的な変更がないことを前提に、既存ユーザーに再同意を求める機能は追加しない。
- コードは修正しない。A-1 は、この方針で PASS とする。

### 判定（2026-12-23）

**Phase 8 と、公開前の技術的な必須工程は完了。営業向けの一般公開が可能な状態**。実際の一般公開日は、公開した時点で別途記録する（目標 2026-12-24）。

- 事業方針: 営業登録と口コミ収集を優先する。有料開示は 2027年の年明けの開始を目指す。停止フラグ4件は true のまま維持する。
- 任意: A-1 のスマートフォン実機での表示（レスポンシブ表示は PASS）、dev の検証データ（V-1・V-2）の後片付け（承認制）。

## BUG-03: QR 口コミの投稿者の誤紐づけ（一般公開前必須）

状態: **完了（2026-12-22）**。f58ebc9 を本番に反映し、本番での再テスト P-1〜P-4 がすべて PASS。dev 検証 V-1〜V-8 と、IP 紐づけの確認も PASS。旧 A-8b の口コミを含む本番のテストデータは、「テストデータの後片付け」の手順で削除する（別途承認）。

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
| P-4 | **PASS**（2026-12-22）。P-1 の口コミ 1956feba-d30c-4afb-bcbe-49c1ecaa7ea8: user_label=buyer01・is_buyer01=true・by_target_salesperson=false・hash_format_ok=true・consents=1・consent_matches=true・users_per_hash=1・同意バージョンは期待どおり。P-2・P-3 による追加の投稿なし。旧 A-8b の口コミは保持。テスト営業は pending・in_safe_view=false。counts: anonymous_reviews=3・review_consents=4・unlocked_profiles=0・offers=0・safe_view_rows=0 |

P-1〜P-4 が期待どおりなら、BUG-03 を完了とする。旧 A-8b の口コミ（sales01 の名義）は、テストデータの後片付けで削除する（別途承認）。

### 本番での再テストの結果（2026-12-22）

本番反映: commit f58ebc9・Vercel Production / main / Ready（ビルド12秒）。

| # | 結果 |
|---|---|
| P-1 | **PASS**。buyer01 の Magic Link 認証と、口コミ「BUG-03 本番検証 P-1」の受付を確認した |
| P-2 | **PASS**。別のブラウザでは認証エラーになり、投稿フォームに進まず、営業のログインも維持された |
| P-3 | **PASS**。sales01 本人の口コミの投稿を拒否した |
| P-4 | 未実施（下の SQL） |

### P-4 本番 DB の確認（本番 SQL Editor・読み取りのみ・そのまま実行できる）

メールアドレス・氏名・本文は出力しない。テスト用アカウントは `ie.hitooshi+xxx01@gmail.com` のパターンで特定し、ラベルだけを出力する。

```sql
WITH tu AS (
  SELECT u.id, split_part(split_part(u.email, '+', 2), '@', 1) AS label
  FROM auth.users u
  WHERE u.email LIKE 'ie.hitooshi+%01@gmail.com'
),
sp AS (
  SELECT s.id, s.user_id, s.status, s.is_visible
  FROM public.salesperson_profiles s
  WHERE s.user_id = (SELECT id FROM tu WHERE label = 'sales01')
),
r AS (
  SELECT ar.*, (SELECT tu.label FROM tu WHERE tu.id = ar.user_id) AS user_label
  FROM public.anonymous_reviews ar
  WHERE ar.salesperson_id IN (SELECT id FROM sp)
)
SELECT jsonb_build_object(
  'p1_review', (SELECT jsonb_agg(jsonb_build_object(
      'id', r.id,
      'created_at', r.created_at,
      'user_label', r.user_label,
      'is_buyer01', r.user_id = (SELECT id FROM tu WHERE label = 'buyer01'),
      'by_target_salesperson', r.user_id = (SELECT user_id FROM sp),
      'status', r.status,
      'source', r.source,
      'phase', r.phase,
      'hash_format_ok', r.email_hash ~ '^[0-9a-f]{64}$',
      'consents', (SELECT count(*) FROM public.review_consents rc WHERE rc.review_id = r.id),
      'consent_matches', (SELECT bool_and(rc.user_id = r.user_id AND rc.email_hash = r.email_hash)
                            FROM public.review_consents rc WHERE rc.review_id = r.id),
      'consent_versions', (SELECT jsonb_agg(jsonb_build_array(rc.terms_version, rc.privacy_policy_version, rc.consent_text_version))
                             FROM public.review_consents rc WHERE rc.review_id = r.id),
      'users_per_hash', (SELECT count(DISTINCT ar2.user_id) FROM public.anonymous_reviews ar2
                           WHERE ar2.email_hash = r.email_hash)))
    FROM r WHERE r.content LIKE '%BUG-03 本番検証 P-1%'),
  'test_reviews', (SELECT jsonb_agg(jsonb_build_object(
      'id', r.id, 'created_at', r.created_at, 'user_label', r.user_label, 'status', r.status) ORDER BY r.created_at)
    FROM r),
  'old_a8b', (SELECT jsonb_build_object('exists', count(*) = 1, 'user_label', max(r.user_label))
    FROM r WHERE r.id = '938890e9-aab2-48a1-98e8-c55c846fbc33'),
  'test_salesperson', (SELECT jsonb_build_object(
      'status', sp.status,
      'is_visible', sp.is_visible,
      'in_safe_view', EXISTS (SELECT 1 FROM public.safe_salesperson_profiles v WHERE v.id = sp.id))
    FROM sp),
  'counts', jsonb_build_object(
    'anonymous_reviews', (SELECT count(*) FROM public.anonymous_reviews),
    'review_consents',   (SELECT count(*) FROM public.review_consents),
    'unlocked_profiles', (SELECT count(*) FROM public.unlocked_profiles),
    'offers',            (SELECT count(*) FROM public.offers),
    'safe_view_rows',    (SELECT count(*) FROM public.safe_salesperson_profiles))
) AS result;
```

期待値:

- **p1_review**: ちょうど1件。
  - user_label=buyer01・is_buyer01=true・by_target_salesperson=false
  - status=visible・source=qr_email_verified
  - hash_format_ok=true・consents=1・consent_matches=true・users_per_hash=1
  - consent_versions=`[["terms_1.0","privacy_1.0","review_consent_2026-06-11"]]`
  - 0件または2件以上の場合は FAIL。
- **test_reviews**: ちょうど3件（A-8a の review01、旧 A-8b の sales01、P-1 の buyer01）。4件目があれば、P-2・P-3 で投稿されたことになるので FAIL。
- **old_a8b**: exists=true・user_label=sales01（旧テスト口コミが保持されている）。
- **test_salesperson**: status=pending・in_safe_view=false（非公開のまま）。is_visible は参考値（公開の境界は、公開ビューに含まれるかどうか）。
- **counts**: A-14 の時点と比べて、anonymous_reviews と review_consents がそれぞれ +1。unlocked_profiles=0・offers=0・safe_view_rows は A-14 と同じ（0）。実営業の参加者が A-14 の後に口コミを投稿していれば、その分も増える。その場合は、test_reviews の件数で判定する。

P-4 が期待どおりなら、BUG-03 を完了とする。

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

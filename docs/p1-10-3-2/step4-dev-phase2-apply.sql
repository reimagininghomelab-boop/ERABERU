-- ============================================================
-- P1-10-3-2 STEP4 Phase 2データ適用SQL（dev専用）
-- 対象環境: ERABERU-dev（iesvkpkvuylkgqxdikbi）のみ
-- 実行場所: dev SQL Editor（Phase 1 DDL + STEP3-1 GRANT修正適用後）
-- 本番環境には実行しない。既存migrationファイルは変更しない。
-- ============================================================
--
-- 対象migration（適用順）:
--   1. 20261208200000_p1_10_insert_companies.sql  : R-key 20件更新 + S-key 50件INSERT
--   2. 20261208200100_p1_10_insert_brands.sql     : brands 20件INSERT
--   3. 20261208200200_p1_10_insert_company_brands.sql : company_brands 76件INSERT
--   4. 20261208200300_p1_10_insert_company_licenses.sql : company_licenses 65件INSERT
--
-- トランザクション境界:
--   Phase 2 全体を単一トランザクションで実行する。
--   各migrationファイルはトランザクション境界を持たないため、
--   このファイルの BEGIN〜COMMIT が唯一の境界となる。
--   COMMIT前検証（DOブロック）が失敗した場合、例外により
--   トランザクション全体が自動ロールバックされる。
--
-- COMMIT前検証（DOブロック）で確認する内容:
--   - companies合計 = 71（21既存 + 50 S-key新規）
--   - R-key法人 = 20（UPDATE成功）
--   - S-key法人 = 50（INSERT成功）
--   - brands = 20
--   - company_brands = 76
--   - company_licenses = 65
--   - S021未登録
--   - S046未登録
--   - R006にtoyotahome-tokyo.comなし
--   - R007にhyogo.panahome.co.jpなし
--   - R013にsumitomo-rd.co.jpなし
--   - R020にsekisui.com・816c.jpなし
--   - S015のB013関係がsales_company + groupの2件
--
-- 実行方法:
--   このファイル全体を dev SQL Editor に貼り付け、一括実行する。
--   成功時は "COMMIT" が表示される。
--   失敗時は "ERROR" が表示され、DBは変更前の状態を維持する。
--
-- 実行前確認:
--   Phase 1 DDL（step3-dev-phase1-apply.sql）が適用済みであること
--   STEP3-1 GRANT修正（step3-1-dev-grant-fix.sql）が適用済みであること
--   step3-dev-phase1-verify.sql および step3-1-dev-grant-verify.sql が全セクションPASSであること
-- ============================================================

BEGIN;


-- ============================================================
-- [1/4] 20261208200000_p1_10_insert_companies.sql
-- R-key 20件更新 + S-key 50件INSERT
-- ============================================================
-- P1-10 Phase 2: companies データ反映
-- 既存20社の列値更新 + 新規52社INSERT
-- 適用前に Phase 1 DDL が全て適用済みであること

-- === R-key会社: 既存行の列値更新（20件） ===

-- R001: アイフルホーム
UPDATE public.companies SET
  company_key = 'R001',
  legal_name = '株式会社LIXIL住宅研究所',
  corporate_number = '7010601028473',
  postal_code = '141-0033',
  headquarters_address = '東京都品川区西品川1-1-1（大崎ガーデンタワー）',
  website_url = 'https://www.lixil-jk.co.jp/',
  verification_status = 'needs_review',
  verified_at = '2026-12-07',
  verification_source_url = 'https://www.houjin-bangou.nta.go.jp/henkorireki-johoto.html?selHouzinNo=7010601028473',
  admin_note = 'ブランド公式サイトは eyefulhome.jp。旧所在地（江東区大島等）の二次情報が流通しているため needs_review。LIFULL（株式会社LIFULL）とは別法人。運営は株式会社LIXIL住宅研究所アイフルホームカンパニー。',
  domains = '{}',
  updated_at = now()
WHERE name = 'アイフルホーム';

-- R002: アイ工務店
UPDATE public.companies SET
  company_key = 'R002',
  legal_name = '株式会社アイ工務店',
  corporate_number = '4120001145299',
  postal_code = '530-0001',
  headquarters_address = '大阪府大阪市北区梅田1丁目13番1号 大阪梅田ツインタワーズ・サウス15F',
  website_url = 'https://www.ai-koumuten.co.jp/',
  verification_status = 'verified',
  verified_at = '2026-12-07',
  verification_source_url = 'https://www.houjin-bangou.nta.go.jp/henkorireki-johoto.html?selHouzinNo=4120001145299',
  admin_note = '同名別法人（有限会社アイ工務店等）が存在するため法人番号で区別すること。2025年8月に現所在地へ変更。',
  domains = ARRAY['ai-koumuten.co.jp'],
  updated_at = now()
WHERE name = 'アイ工務店';

-- R003: アキュラホーム
UPDATE public.companies SET
  company_key = 'R003',
  legal_name = '株式会社AQ Group',
  corporate_number = '3030001000431',
  postal_code = '331-0052',
  headquarters_address = '埼玉県さいたま市西区三橋5-976-1',
  website_url = 'http://www.aqura.co.jp/company/aqgroup/',
  verification_status = 'verified',
  verified_at = '2026-12-07',
  verification_source_url = 'https://www.houjin-bangou.nta.go.jp/henkorireki-johoto.html?selHouzinNo=3030001000431',
  admin_note = '旧商号は株式会社アキュラホーム（2023年3月商号変更）。別法人「ＡＱ ＧＲＯＵＰ株式会社」（豊島区）とは別法人。',
  domains = ARRAY['aqura.co.jp'],
  updated_at = now()
WHERE name = 'アキュラホーム';

-- R004: クレバリーホーム
UPDATE public.companies SET
  company_key = 'R004',
  legal_name = '株式会社クレバリーホーム',
  corporate_number = '2040001097617',
  postal_code = '299-1144',
  headquarters_address = '千葉県君津市東坂田4丁目3番3号 4階',
  website_url = 'https://www.cleverlyhome.com/',
  verification_status = 'verified',
  verified_at = '2026-12-07',
  verification_source_url = 'https://www.houjin-bangou.nta.go.jp/henkorireki-johoto.html?selHouzinNo=2040001097617',
  admin_note = '旧商号は株式会社新昭和FCパートナーズ（2022年4月商号変更）。新昭和グループのFC本部。',
  domains = '{}',
  updated_at = now()
WHERE name = 'クレバリーホーム';

-- R005: タマホーム
UPDATE public.companies SET
  company_key = 'R005',
  legal_name = 'タマホーム株式会社',
  corporate_number = '7010401057862',
  postal_code = '108-0074',
  headquarters_address = '東京都港区高輪3丁目22番9号 タマホーム本社ビル',
  website_url = 'https://www.tamahome.jp/',
  verification_status = 'verified',
  verified_at = '2026-12-07',
  verification_source_url = 'https://www.houjin-bangou.nta.go.jp/henkorireki-johoto.html?selHouzinNo=7010401057862',
  admin_note = '東証プライム上場。旧グループ会社は本体へ吸収合併され集約。',
  domains = ARRAY['tamahome.jp'],
  updated_at = now()
WHERE name = 'タマホーム';

-- R006: トヨタホーム
UPDATE public.companies SET
  company_key = 'R006',
  legal_name = 'トヨタホーム株式会社',
  corporate_number = '9180001052824',
  postal_code = '461-0001',
  headquarters_address = '愛知県名古屋市東区泉1丁目23番22号（トヨタホーム栄ビル）',
  website_url = 'https://www.toyotahome.co.jp/',
  verification_status = 'verified',
  verified_at = '2026-12-07',
  verification_source_url = 'https://www.houjin-bangou.nta.go.jp/henkorireki-johoto.html?selHouzinNo=9180001052824',
  admin_note = 'プライム ライフ テクノロジーズ株式会社の連結子会社。対面販売の多くは地域販売会社が担う。',
  domains = ARRAY['toyotahome.co.jp'],
  updated_at = now()
WHERE name = 'トヨタホーム';

-- R007: パナソニック ホームズ
UPDATE public.companies SET
  company_key = 'R007',
  legal_name = 'パナソニックホームズ株式会社',
  corporate_number = '5120901024972',
  postal_code = '560-8543',
  headquarters_address = '大阪府豊中市新千里西町1丁目1番4号',
  website_url = 'https://homes.panasonic.com/',
  verification_status = 'verified',
  verified_at = '2026-12-07',
  verification_source_url = 'https://www.houjin-bangou.nta.go.jp/henkorireki-johoto.html?selHouzinNo=5120901024972',
  admin_note = '旧商号パナホーム株式会社（2018年商号変更）。公式HPは panasonic.com のサブドメイン homes.panasonic.com。',
  domains = ARRAY['panasonic-homes.com', 'gg.panasonic-homes.com'],
  updated_at = now()
WHERE name = 'パナソニック ホームズ';

-- R008: ミサワホーム
UPDATE public.companies SET
  company_key = 'R008',
  legal_name = 'ミサワホーム株式会社',
  corporate_number = '5011101035813',
  postal_code = '163-0833',
  headquarters_address = '東京都新宿区西新宿2丁目4番1号（新宿NSビル）',
  website_url = 'https://www.misawa.co.jp/',
  verification_status = 'needs_review',
  verified_at = '2026-12-07',
  verification_source_url = 'https://www.houjin-bangou.nta.go.jp/henkorireki-johoto.html?selHouzinNo=5011101035813',
  admin_note = '郵便番号は法人番号公表サイトに記載がなくグループ会社概要によるため needs_review。プライム ライフ テクノロジーズ株式会社の連結子会社。',
  domains = ARRAY['home.misawa.co.jp'],
  updated_at = now()
WHERE name = 'ミサワホーム';

-- R009: ヤマダホームズ
UPDATE public.companies SET
  company_key = 'R009',
  legal_name = '株式会社ヤマダホームズ',
  corporate_number = '7120001061675',
  postal_code = '370-0841',
  headquarters_address = '群馬県高崎市栄町1番1号',
  website_url = 'https://yamadahomes.jp/',
  verification_status = 'verified',
  verified_at = '2026-12-07',
  verification_source_url = 'https://www.houjin-bangou.nta.go.jp/henkorireki-johoto.html?selHouzinNo=7120001061675',
  admin_note = '企業情報サイトは yamadahomes.co.jp。千葉県に同名別法人（法人番号1040001098871）が存在するため法人番号での特定が必須。',
  domains = ARRAY['yamadahomes.jp'],
  updated_at = now()
WHERE name = 'ヤマダホームズ';

-- R010: ユニバーサルホーム
UPDATE public.companies SET
  company_key = 'R010',
  legal_name = '株式会社ユニバーサルホーム',
  corporate_number = '5010001124965',
  postal_code = '104-0032',
  headquarters_address = '東京都中央区八丁堀2丁目7番1号',
  website_url = 'https://www.universalhome.co.jp/',
  verification_status = 'verified',
  verified_at = '2026-12-07',
  verification_source_url = 'https://www.houjin-bangou.nta.go.jp/henkorireki-johoto.html?selHouzinNo=5010001124965',
  admin_note = '飯田グループホールディングス傘下。FCチェーン本部と直営店を運営。',
  domains = ARRAY['univa-e.jp'],
  updated_at = now()
WHERE name = 'ユニバーサルホーム';

-- R011: 一条工務店
UPDATE public.companies SET
  company_key = 'R011',
  legal_name = '株式会社一条工務店',
  corporate_number = '4010601022396',
  postal_code = '135-0042',
  headquarters_address = '東京都江東区木場5-10-10',
  website_url = 'https://www.ichijo.co.jp/',
  verification_status = 'verified',
  verified_at = '2026-12-07',
  verification_source_url = 'https://www.houjin-bangou.nta.go.jp/henkorireki-johoto.html?selHouzinNo=4010601022396',
  admin_note = '公式HPには浜松本社（静岡県浜松市中央区大久保町1227-6）も併記。会社概要の数値はグループ計表記あり。',
  domains = ARRAY['ichijo.co.jp'],
  updated_at = now()
WHERE name = '一条工務店';

-- R012: 三井ホーム
UPDATE public.companies SET
  company_key = 'R012',
  legal_name = '三井ホーム株式会社',
  corporate_number = '2011101020537',
  postal_code = '136-0082',
  headquarters_address = '東京都江東区新木場1-18-6 新木場センタービル',
  website_url = 'https://www.mitsuihome.co.jp/',
  verification_status = 'verified',
  verified_at = '2026-12-07',
  verification_source_url = 'https://info.gbiz.go.jp/hojin/ichiran?hojinBango=2011101020537',
  admin_note = '2024年5月に新宿区西新宿から移転。旧住所を記載した情報源が残る。三井不動産株式会社の完全子会社。',
  domains = ARRAY['mitsuihome.co.jp'],
  updated_at = now()
WHERE name = '三井ホーム';

-- R013: 住友不動産
UPDATE public.companies SET
  company_key = 'R013',
  legal_name = '住友不動産株式会社',
  corporate_number = '8011101010739',
  postal_code = '163-0820',
  headquarters_address = '東京都新宿区西新宿二丁目4番1号（新宿NSビル）',
  website_url = 'https://www.sumitomo-rd.co.jp/',
  verification_status = 'verified',
  verified_at = '2026-12-07',
  verification_source_url = 'https://info.gbiz.go.jp/hojin/ichiran?hojinBango=8011101010739',
  admin_note = '注文住宅事業は2025年4月に住友不動産ハウジング株式会社（法人番号8011101109242）へ分社化。本行は本体法人情報であり、注文住宅営業の所属先ではない。',
  domains = '{}',
  updated_at = now()
WHERE name = '住友不動産';

-- R014: 住友林業
UPDATE public.companies SET
  company_key = 'R014',
  legal_name = '住友林業株式会社',
  corporate_number = '4010001090011',
  postal_code = '100-0004',
  headquarters_address = '東京都千代田区大手町一丁目3番2号（経団連会館）',
  website_url = 'https://sfc.jp/',
  verification_status = 'verified',
  verified_at = '2026-12-07',
  verification_source_url = 'https://info.gbiz.go.jp/hojin/ichiran?hojinBango=4010001090011',
  admin_note = '郵便番号は公表サイト所在地対応が100-0004、公式HP表示は事業所用100-8270で異なるため両者を区別して記録。',
  domains = ARRAY['sfc.co.jp'],
  updated_at = now()
WHERE name = '住友林業';

-- R015: 大和ハウス工業
UPDATE public.companies SET
  company_key = 'R015',
  legal_name = '大和ハウス工業株式会社',
  corporate_number = '6120001059662',
  postal_code = '530-8241',
  headquarters_address = '大阪府大阪市北区梅田三丁目3番5号',
  website_url = 'https://www.daiwahouse.co.jp/',
  verification_status = 'verified',
  verified_at = '2026-12-07',
  verification_source_url = 'https://www.houjin-bangou.nta.go.jp/henkorireki-johoto.html?selHouzinNo=6120001059662',
  admin_note = '東京本社（東京都千代田区飯田橋三丁目13番1号）との二本社体制。',
  domains = ARRAY['daiwahouse.jp'],
  updated_at = now()
WHERE name = '大和ハウス工業';

-- R016: 日本ハウスホールディングス
UPDATE public.companies SET
  company_key = 'R016',
  legal_name = '株式会社日本ハウスホールディングス',
  corporate_number = '6400001001397',
  postal_code = '102-0072',
  headquarters_address = '東京都千代田区飯田橋四丁目3番8号 日本ハウスHD飯田橋ビル',
  website_url = 'https://www.nihonhouse-hd.co.jp/company/summary/',
  verification_status = 'verified',
  verified_at = '2026-12-07',
  verification_source_url = 'https://www.houjin-bangou.nta.go.jp/henkorireki-johoto.html?selHouzinNo=6400001001397',
  admin_note = '同名別法人（株式会社日本ハウス等）が複数存在するため法人番号での識別が必須。',
  domains = ARRAY['nihonhouse-hd.co.jp'],
  updated_at = now()
WHERE name = '日本ハウスホールディングス';

-- R017: ヘーベルハウス
UPDATE public.companies SET
  company_key = 'R017',
  legal_name = '旭化成ホームズ株式会社',
  corporate_number = '3011101001453',
  postal_code = '101-8101',
  headquarters_address = '東京都千代田区神田神保町1-105 神保町三井ビルディング',
  website_url = 'https://www.asahi-kasei.co.jp/j-koho/company/profile/index.html/',
  verification_status = 'verified',
  verified_at = '2026-12-07',
  verification_source_url = 'https://www.houjin-bangou.nta.go.jp/henkorireki-johoto.html?selHouzinNo=3011101001453',
  admin_note = '「ヘーベルハウス」はブランド名であり法人名ではない。ブランドサイトは hebel-haus.com。旭化成株式会社の100%子会社。',
  domains = ARRAY['om.asahi-kasei.co.jp'],
  updated_at = now()
WHERE name = 'ヘーベルハウス';

-- R018: 桧家住宅
UPDATE public.companies SET
  company_key = 'R018',
  legal_name = '株式会社ヒノキヤグループ',
  corporate_number = '2030001032649',
  postal_code = '100-0005',
  headquarters_address = '東京都千代田区丸の内1-8-3 丸の内トラストタワー本館',
  website_url = 'https://www.hinokiya.jp/company/',
  verification_status = 'verified',
  verified_at = '2026-12-07',
  verification_source_url = 'https://www.houjin-bangou.nta.go.jp/henkorireki-johoto.html?selHouzinNo=2030001032649',
  admin_note = '「桧家住宅」はブランド／カンパニー名。旧・株式会社桧家住宅は2023年7月に吸収合併され消滅済みのためマスタに残さない。コーポレートサイトは hinokiya-group.jp。',
  domains = ARRAY['hinokiya.jp'],
  updated_at = now()
WHERE name = '桧家住宅';

-- R019: 積水ハウス
UPDATE public.companies SET
  company_key = 'R019',
  legal_name = '積水ハウス株式会社',
  corporate_number = '8120001059652',
  postal_code = '531-0076',
  headquarters_address = '大阪市北区大淀中一丁目1番88号 梅田スカイビル タワーイースト',
  website_url = 'https://www.sekisuihouse.co.jp/company/info/outline/',
  verification_status = 'verified',
  verified_at = '2026-12-07',
  verification_source_url = 'https://www.houjin-bangou.nta.go.jp/henkorireki-johoto.html?selHouzinNo=8120001059652',
  admin_note = '独立した上場会社であり、セキスイハイム（積水化学工業）とは別法人・別ブランド。',
  domains = ARRAY['sekisuihouse.co.jp'],
  updated_at = now()
WHERE name = '積水ハウス';

-- R020: セキスイハイム
UPDATE public.companies SET
  company_key = 'R020',
  legal_name = '積水化学工業株式会社',
  corporate_number = '1120001059650',
  postal_code = '530-8565',
  headquarters_address = '大阪市北区西天満2丁目4番4号（大阪本社）',
  website_url = 'https://www.sekisuiheim.com/',
  verification_status = 'verified',
  verified_at = '2026-12-07',
  verification_source_url = 'https://www.houjin-bangou.nta.go.jp/henkorireki-johoto.html?selHouzinNo=1120001059650',
  admin_note = '「セキスイハイム」はブランド名。本行はブランド運営法人（積水化学工業）の情報であり、実際の販売法人は地域販売会社14社。本社郵便番号は会社公表情報による。東京本社（東京都港区虎ノ門2丁目10番4号）との2本社制。',
  domains = '{}',
  updated_at = now()
WHERE name = 'セキスイハイム';

-- === S-key会社: 新規行INSERT（52件） ===

-- S015: 住友不動産ハウジング株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '住友不動産ハウジング株式会社', ARRAY['sumitomo-rd.co.jp'], 'S015', '住友不動産ハウジング株式会社', 'unverified', now());

-- S001: 北海道セキスイハイム株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '北海道セキスイハイム株式会社', ARRAY['sekisui.com'], 'S001', '北海道セキスイハイム株式会社', 'unverified', now());

-- S002: セキスイハイム東北株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), 'セキスイハイム東北株式会社', ARRAY['sekisui.com'], 'S002', 'セキスイハイム東北株式会社', 'unverified', now());

-- S003: 東京セキスイハイム株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '東京セキスイハイム株式会社', ARRAY['sekisui.com'], 'S003', '東京セキスイハイム株式会社', 'unverified', now());

-- S004: 茨城セキスイハイム株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '茨城セキスイハイム株式会社', '{}', 'S004', '茨城セキスイハイム株式会社', 'unverified', now());

-- S005: 栃木セキスイハイム株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '栃木セキスイハイム株式会社', ARRAY['sekisui.com'], 'S005', '栃木セキスイハイム株式会社', 'unverified', now());

-- S006: 群馬セキスイハイム株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '群馬セキスイハイム株式会社', ARRAY['sekisui.com'], 'S006', '群馬セキスイハイム株式会社', 'unverified', now());

-- S007: セキスイハイム信越株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), 'セキスイハイム信越株式会社', ARRAY['sekisui.com'], 'S007', 'セキスイハイム信越株式会社', 'unverified', now());

-- S008: セキスイハイム東海株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), 'セキスイハイム東海株式会社', '{}', 'S008', 'セキスイハイム東海株式会社', 'unverified', now());

-- S009: セキスイハイム中部株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), 'セキスイハイム中部株式会社', '{}', 'S009', 'セキスイハイム中部株式会社', 'unverified', now());

-- S010: セキスイハイム近畿株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), 'セキスイハイム近畿株式会社', ARRAY['sekisui.com'], 'S010', 'セキスイハイム近畿株式会社', 'unverified', now());

-- S011: セキスイハイム山陽株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), 'セキスイハイム山陽株式会社', '{}', 'S011', 'セキスイハイム山陽株式会社', 'unverified', now());

-- S012: セキスイハイム中四国株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), 'セキスイハイム中四国株式会社', ARRAY['816c.jp'], 'S012', 'セキスイハイム中四国株式会社', 'unverified', now());

-- S013: セキスイハイム東四国株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), 'セキスイハイム東四国株式会社', ARRAY['sekisui.com'], 'S013', 'セキスイハイム東四国株式会社', 'unverified', now());

-- S014: セキスイハイム九州株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), 'セキスイハイム九州株式会社', ARRAY['sekisui.com'], 'S014', 'セキスイハイム九州株式会社', 'unverified', now());

-- S016: トヨタホーム東京株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), 'トヨタホーム東京株式会社', ARRAY['toyotahome.co.jp', 'toyotahome-tokyo.com'], 'S016', 'トヨタホーム東京株式会社', 'unverified', now());

-- S017: トヨタホーム名古屋株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), 'トヨタホーム名古屋株式会社', ARRAY['toyotahome.co.jp'], 'S017', 'トヨタホーム名古屋株式会社', 'unverified', now());

-- S018: トヨタホーム近畿株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), 'トヨタホーム近畿株式会社', ARRAY['toyotahome.co.jp'], 'S018', 'トヨタホーム近畿株式会社', 'unverified', now());

-- S019: トヨタホーム九州株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), 'トヨタホーム九州株式会社', '{}', 'S019', 'トヨタホーム九州株式会社', 'unverified', now());

-- S020: トヨタホーム愛知株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), 'トヨタホーム愛知株式会社', '{}', 'S020', 'トヨタホーム愛知株式会社', 'unverified', now());

-- S022: パナソニック ホームズ多摩株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), 'パナソニック ホームズ多摩株式会社', ARRAY['gg.panasonic-homes.com'], 'S022', 'パナソニック ホームズ多摩株式会社', 'unverified', now());

-- S023: パナソニック ホームズ大分株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), 'パナソニック ホームズ大分株式会社', ARRAY['gg.panasonic-homes.com'], 'S023', 'パナソニック ホームズ大分株式会社', 'unverified', now());

-- S024: 株式会社パナホーム兵庫
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '株式会社パナホーム兵庫', ARRAY['hyogo.panahome.co.jp'], 'S024', '株式会社パナホーム兵庫', 'unverified', now());

-- S025: 株式会社パナホーム静岡
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '株式会社パナホーム静岡', '{}', 'S025', '株式会社パナホーム静岡', 'unverified', now());

-- S026: パナソニック ホームズ京都株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), 'パナソニック ホームズ京都株式会社', '{}', 'S026', 'パナソニック ホームズ京都株式会社', 'unverified', now());

-- S027: 株式会社松栄パナホーム熊本
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '株式会社松栄パナホーム熊本', '{}', 'S027', '株式会社松栄パナホーム熊本', 'unverified', now());

-- S028: ミサワホーム北海道株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), 'ミサワホーム北海道株式会社', ARRAY['home.misawa.co.jp'], 'S028', 'ミサワホーム北海道株式会社', 'unverified', now());

-- S029: 株式会社ミサワホーム静岡
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '株式会社ミサワホーム静岡', ARRAY['home.misawa.co.jp'], 'S029', '株式会社ミサワホーム静岡', 'unverified', now());

-- S030: ミサワホーム中国株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), 'ミサワホーム中国株式会社', ARRAY['home.misawa.co.jp'], 'S030', 'ミサワホーム中国株式会社', 'unverified', now());

-- S031: ミサワホーム九州株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), 'ミサワホーム九州株式会社', ARRAY['home.misawa.co.jp'], 'S031', 'ミサワホーム九州株式会社', 'unverified', now());

-- S032: ミサワホーム近畿株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), 'ミサワホーム近畿株式会社', ARRAY['home.misawa.co.jp'], 'S032', 'ミサワホーム近畿株式会社', 'unverified', now());

-- S033: 栃木ミサワホーム株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '栃木ミサワホーム株式会社', ARRAY['home.misawa.co.jp'], 'S033', '栃木ミサワホーム株式会社', 'unverified', now());

-- S034: ミサワホーム北越株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), 'ミサワホーム北越株式会社', ARRAY['home.misawa.co.jp'], 'S034', 'ミサワホーム北越株式会社', 'unverified', now());

-- S035: ミサワホーム甲信株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), 'ミサワホーム甲信株式会社', ARRAY['home.misawa.co.jp'], 'S035', 'ミサワホーム甲信株式会社', 'unverified', now());

-- S036: 東北ミサワホーム株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '東北ミサワホーム株式会社', '{}', 'S036', '東北ミサワホーム株式会社', 'unverified', now());

-- S037: 北陸ミサワホーム株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '北陸ミサワホーム株式会社', '{}', 'S037', '北陸ミサワホーム株式会社', 'unverified', now());

-- S038: 旭化成不動産レジデンス株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '旭化成不動産レジデンス株式会社', '{}', 'S038', '旭化成不動産レジデンス株式会社', 'unverified', now());

-- S039: 積水ハウス建設中国四国株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '積水ハウス建設中国四国株式会社', ARRAY['sekisuihouse.co.jp'], 'S039', '積水ハウス建設中国四国株式会社', 'unverified', now());

-- S040: 積水ハウスGMパートナーズ株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '積水ハウスGMパートナーズ株式会社', ARRAY['sekisuihouse.co.jp'], 'S040', '積水ハウスGMパートナーズ株式会社', 'unverified', now());

-- S041: 積水ハウスシャーメゾンPM東京株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '積水ハウスシャーメゾンPM東京株式会社', ARRAY['sekisuihouse.co.jp'], 'S041', '積水ハウスシャーメゾンPM東京株式会社', 'unverified', now());

-- S042: 積水ハウスシャーメゾンPM中国四国株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '積水ハウスシャーメゾンPM中国四国株式会社', ARRAY['sekisuihouse.co.jp'], 'S042', '積水ハウスシャーメゾンPM中国四国株式会社', 'unverified', now());

-- S043: 積水ハウスリフォーム株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '積水ハウスリフォーム株式会社', ARRAY['sekisuihouse.co.jp'], 'S043', '積水ハウスリフォーム株式会社', 'unverified', now());

-- S044: 積水ハウス サポートプラス株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '積水ハウス サポートプラス株式会社', ARRAY['sekisuihouse.co.jp'], 'S044', '積水ハウス サポートプラス株式会社', 'unverified', now());

-- S045: 株式会社アローズ
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '株式会社アローズ', '{}', 'S045', '株式会社アローズ', 'unverified', now());

-- S047: 有限会社神門組
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '有限会社神門組', '{}', 'S047', '有限会社神門組', 'unverified', now());

-- S048: 伊藤建設株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '伊藤建設株式会社', '{}', 'S048', '伊藤建設株式会社', 'unverified', now());

-- S049: 株式会社SAFE
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '株式会社SAFE', '{}', 'S049', '株式会社SAFE', 'unverified', now());

-- S050: 株式会社AFC建託
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '株式会社AFC建託', '{}', 'S050', '株式会社AFC建託', 'unverified', now());

-- S051: ネクストライフ株式会社
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), 'ネクストライフ株式会社', '{}', 'S051', 'ネクストライフ株式会社', 'unverified', now());

-- S052: 株式会社住生活研究所
INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)
VALUES (gen_random_uuid(), '株式会社住生活研究所', '{}', 'S052', '株式会社住生活研究所', 'unverified', now());



-- ============================================================
-- [2/4] 20261208200100_p1_10_insert_brands.sql
-- brands 20件INSERT
-- ============================================================
-- P1-10 Phase 2: brands データ反映（20件）

-- B001: アイフルホーム
INSERT INTO public.brands (id, brand_key, name, brand_website_url, operator_legal_name, business_model, direct_sales, franchise_sales, group_company_sales, notes)
VALUES (gen_random_uuid(), 'B001', 'アイフルホーム', 'https://www.eyefulhome.jp/', '株式会社LIXIL住宅研究所', 'franchise', 'no', 'yes', 'yes', '本部直営営業の存在は表記が揺れ一意に特定できていない。本部法人の情報を加盟法人のものとして扱わない。');

-- B002: アイ工務店
INSERT INTO public.brands (id, brand_key, name, brand_website_url, operator_legal_name, business_model, direct_sales, franchise_sales, group_company_sales, notes)
VALUES (gen_random_uuid(), 'B002', 'アイ工務店', 'https://www.ai-koumuten.co.jp/', '株式会社アイ工務店', 'direct', 'yes', 'unknown', 'unknown', 'FC展開・グループ販売は公式情報の調査範囲で確認されなかった（なしと断定しない）。');

-- B003: アキュラホーム
INSERT INTO public.brands (id, brand_key, name, brand_website_url, operator_legal_name, business_model, direct_sales, franchise_sales, group_company_sales, notes)
VALUES (gen_random_uuid(), 'B003', 'アキュラホーム', 'https://www.aqura.co.jp/', '株式会社AQ Group', 'mixed', 'yes', 'yes', 'yes', '直営支店の営業とFC加盟工務店の営業では所属法人が異なる。');

-- B004: クレバリーホーム
INSERT INTO public.brands (id, brand_key, name, brand_website_url, operator_legal_name, business_model, direct_sales, franchise_sales, group_company_sales, notes)
VALUES (gen_random_uuid(), 'B004', 'クレバリーホーム', 'https://www.cleverlyhome.com/', '株式会社クレバリーホーム', 'franchise', 'unknown', 'yes', 'yes', '本部はFC本部。本部直営の住宅販売営業は確認できなかった。');

-- B005: タマホーム
INSERT INTO public.brands (id, brand_key, name, brand_website_url, operator_legal_name, business_model, direct_sales, franchise_sales, group_company_sales, notes)
VALUES (gen_random_uuid(), 'B005', 'タマホーム', 'https://www.tamahome.jp/', 'タマホーム株式会社', 'direct', 'yes', 'unknown', 'no', '住宅販売は本体直営中心。グループ会社は不動産・金融等の周辺事業。');

-- B006: トヨタホーム
INSERT INTO public.brands (id, brand_key, name, brand_website_url, operator_legal_name, business_model, direct_sales, franchise_sales, group_company_sales, notes)
VALUES (gen_random_uuid(), 'B006', 'トヨタホーム', 'https://www.toyotahome.co.jp/', 'トヨタホーム株式会社', 'group_sales', 'yes', 'no', 'yes', 'ディーラー制。エリアにより営業の所属法人が異なる。');

-- B007: パナソニック ホームズ
INSERT INTO public.brands (id, brand_key, name, brand_website_url, operator_legal_name, business_model, direct_sales, franchise_sales, group_company_sales, notes)
VALUES (gen_random_uuid(), 'B007', 'パナソニック ホームズ', 'https://homes.panasonic.com/', 'パナソニックホームズ株式会社', 'group_sales', 'yes', 'no', 'yes', '地域子会社は別法人で許可・免許も各社個別保有。');

-- B008: ミサワホーム
INSERT INTO public.brands (id, brand_key, name, brand_website_url, operator_legal_name, business_model, direct_sales, franchise_sales, group_company_sales, notes)
VALUES (gen_random_uuid(), 'B008', 'ミサワホーム', 'https://www.misawa.co.jp/', 'ミサワホーム株式会社', 'group_sales', 'yes', 'no', 'yes', '全国の大半のエリアは地域販売会社が販売・施工。');

-- B009: ヤマダホームズ
INSERT INTO public.brands (id, brand_key, name, brand_website_url, operator_legal_name, business_model, direct_sales, franchise_sales, group_company_sales, notes)
VALUES (gen_random_uuid(), 'B009', 'ヤマダホームズ', 'https://yamadahomes.jp/', '株式会社ヤマダホームズ', 'direct', 'yes', 'unknown', 'no', '事業目的にFC加盟店への経営指導を含むが、FC加盟店による住宅販売の実態は未確認。');

-- B010: ユニバーサルホーム
INSERT INTO public.brands (id, brand_key, name, brand_website_url, operator_legal_name, business_model, direct_sales, franchise_sales, group_company_sales, notes)
VALUES (gen_random_uuid(), 'B010', 'ユニバーサルホーム', 'https://www.universalhome.co.jp/', '株式会社ユニバーサルホーム', 'franchise', 'yes', 'yes', 'yes', '販売の大半はFC加盟法人。直営店は全国6都道府県・11店。');

-- B011: 一条工務店
INSERT INTO public.brands (id, brand_key, name, brand_website_url, operator_legal_name, business_model, direct_sales, franchise_sales, group_company_sales, notes)
VALUES (gen_random_uuid(), 'B011', '一条工務店', 'https://www.ichijo.co.jp/', '株式会社一条工務店', 'mixed', 'yes', 'unknown', 'yes', '地域別グループ企業がFCか子会社・関連会社かは未確認。地域により所属法人が異なる。');

-- B012: 三井ホーム
INSERT INTO public.brands (id, brand_key, name, brand_website_url, operator_legal_name, business_model, direct_sales, franchise_sales, group_company_sales, notes)
VALUES (gen_random_uuid(), 'B012', '三井ホーム', 'https://www.mitsuihome.co.jp/', '三井ホーム株式会社', 'mixed', 'yes', 'yes', 'yes', '本体の営業所一覧に代理店法人の営業所も混在して掲載されている。');

-- B013: 住友不動産の注文住宅
INSERT INTO public.brands (id, brand_key, name, brand_website_url, operator_legal_name, business_model, direct_sales, franchise_sales, group_company_sales, notes)
VALUES (gen_random_uuid(), 'B013', '住友不動産の注文住宅', 'https://www.sumitomo-rd.co.jp/', '住友不動産株式会社', 'group_sales', 'no', 'no', 'yes', '2025年4月分社化。以後の注文住宅営業の所属は住友不動産ハウジング株式会社であり、本体ではない。');

-- B014: 住友林業（住友林業の家）
INSERT INTO public.brands (id, brand_key, name, brand_website_url, operator_legal_name, business_model, direct_sales, franchise_sales, group_company_sales, notes)
VALUES (gen_random_uuid(), 'B014', '住友林業（住友林業の家）', 'https://sfc.jp/', '住友林業株式会社', 'direct', 'yes', 'no', 'no', '国内注文住宅は本体直営。リフォームは住友林業ホームテック株式会社等が担うが注文住宅営業とは別。');

-- B015: ダイワハウス
INSERT INTO public.brands (id, brand_key, name, brand_website_url, operator_legal_name, business_model, direct_sales, franchise_sales, group_company_sales, notes)
VALUES (gen_random_uuid(), 'B015', 'ダイワハウス', 'https://www.daiwahouse.co.jp/', '大和ハウス工業株式会社', 'direct', 'yes', 'no', 'no', '注文住宅は本体中心。仲介・賃貸管理等はグループ会社が担うが注文住宅営業とは別。');

-- B016: 日本ハウス
INSERT INTO public.brands (id, brand_key, name, brand_website_url, operator_legal_name, business_model, direct_sales, franchise_sales, group_company_sales, notes)
VALUES (gen_random_uuid(), 'B016', '日本ハウス', 'https://www.nihonhouse-hd.co.jp/', '株式会社日本ハウスホールディングス', 'direct', 'yes', 'unknown', 'no', 'FC展開は公式ページに明示がなく未確認。住宅販売は本体の日本ハウス事業部。');

-- B017: ヘーベルハウス
INSERT INTO public.brands (id, brand_key, name, brand_website_url, operator_legal_name, business_model, direct_sales, franchise_sales, group_company_sales, notes)
VALUES (gen_random_uuid(), 'B017', 'ヘーベルハウス', 'https://www.hebel-haus.com/', '旭化成ホームズ株式会社', 'direct', 'yes', 'no', 'yes', 'グループ会社による販売は工程別分担（施工・リフォーム・不動産流通）であり、新築販売主体は本体。リフォーム等の担当者は別法人所属。');

-- B018: 桧家住宅
INSERT INTO public.brands (id, brand_key, name, brand_website_url, operator_legal_name, business_model, direct_sales, franchise_sales, group_company_sales, notes)
VALUES (gen_random_uuid(), 'B018', '桧家住宅', 'https://www.hinokiya.jp/', '株式会社ヒノキヤグループ', 'mixed', 'yes', 'yes', 'yes', '直営エリアとFC加盟エリアで契約主体・所属法人が異なる。');

-- B019: 積水ハウス
INSERT INTO public.brands (id, brand_key, name, brand_website_url, operator_legal_name, business_model, direct_sales, franchise_sales, group_company_sales, notes)
VALUES (gen_random_uuid(), 'B019', '積水ハウス', 'https://www.sekisuihouse.co.jp/', '積水ハウス株式会社', 'direct', 'yes', 'no', 'yes', 'グループ会社による販売は工程・事業別分担（施工・リフォーム・不動産）であり、新築販売主体は本体。');

-- B020: セキスイハイム
INSERT INTO public.brands (id, brand_key, name, brand_website_url, operator_legal_name, business_model, direct_sales, franchise_sales, group_company_sales, notes)
VALUES (gen_random_uuid(), 'B020', 'セキスイハイム', 'https://www.sekisuiheim.com/', '積水化学工業株式会社（住宅カンパニー）', 'group_sales', 'no', 'no', 'yes', 'ブランド運営法人と実際の販売・契約法人が異なる典型例。エリアにより所属法人が変わる。');



-- ============================================================
-- [3/4] 20261208200200_p1_10_insert_company_brands.sql
-- company_brands 76件INSERT
-- ============================================================
-- P1-10 Phase 2: company_brands データ反映（76件）
-- FK参照はcompany_key/brand_keyのサブクエリで解決

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'operator', NULL, 'https://www.eyefulhome.jp/', '2026-12-07'::date, '本部直営営業の存在は表記が揺れ一意に特定できていない。本部法人の情報を加盟法人のものとして扱わない。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R001' AND b.brand_key = 'B001';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'operator', NULL, 'https://www.ai-koumuten.co.jp/', '2026-12-07'::date, 'FC展開・グループ販売は公式情報の調査範囲で確認されなかった（なしと断定しない）。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R002' AND b.brand_key = 'B002';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'operator', NULL, 'http://www.aqura.co.jp/company/aqgroup/', '2026-12-07'::date, '直営支店の営業とFC加盟工務店の営業では所属法人が異なる。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R003' AND b.brand_key = 'B003';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'operator', NULL, 'https://www.cleverlyhome.com/release/pdf/2026/20260130.pdf', '2026-12-07'::date, '本部はFC本部。本部直営の住宅販売営業は確認できなかった。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R004' AND b.brand_key = 'B004';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'operator', NULL, 'https://www.tamahome.jp/', '2026-12-07'::date, '住宅販売は本体直営中心。グループ会社は不動産・金融等の周辺事業。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R005' AND b.brand_key = 'B005';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'operator', NULL, 'https://en-gage.net/toyotahome_career10/', '2026-12-07'::date, 'ディーラー制。エリアにより営業の所属法人が異なる。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R006' AND b.brand_key = 'B006';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'operator', NULL, 'https://homes.panasonic.com/company/network/', '2026-12-07'::date, '地域子会社は別法人で許可・免許も各社個別保有。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R007' AND b.brand_key = 'B007';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'operator', NULL, 'https://www.misawa.co.jp/corporate/group/group.html', '2026-12-07'::date, '全国の大半のエリアは地域販売会社が販売・施工。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R008' AND b.brand_key = 'B008';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'operator', NULL, 'https://www.yamadahomes.co.jp/corporate/outline/', '2026-12-07'::date, '事業目的にFC加盟店への経営指導を含むが、FC加盟店による住宅販売の実態は未確認。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R009' AND b.brand_key = 'B009';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'operator', NULL, 'https://www.universalhome.co.jp/company/recruit/about.html', '2026-12-07'::date, '販売の大半はFC加盟法人。直営店は全国6都道府県・11店。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R010' AND b.brand_key = 'B010';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'operator', NULL, 'https://www.ichijo.co.jp/corporate/outline/', '2026-12-07'::date, '地域別グループ企業がFCか子会社・関連会社かは未確認。地域により所属法人が異なる。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R011' AND b.brand_key = 'B011';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'operator', NULL, 'https://www.mitsuihome.co.jp/company/office/', '2026-12-07'::date, '本体の営業所一覧に代理店法人の営業所も混在して掲載されている。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R012' AND b.brand_key = 'B012';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'operator', NULL, 'https://sumifu-housing.co.jp/company/', '2026-12-07'::date, '2025年4月分社化。以後の注文住宅営業の所属は住友不動産ハウジング株式会社であり、本体ではない。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R013' AND b.brand_key = 'B013';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'operator', NULL, 'https://sfc.jp/information/company/aboutus/', '2026-12-07'::date, '国内注文住宅は本体直営。リフォームは住友林業ホームテック株式会社等が担うが注文住宅営業とは別。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R014' AND b.brand_key = 'B014';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'operator', NULL, 'https://www.daiwahouse.co.jp/company/outline/index.html', '2026-12-07'::date, '注文住宅は本体中心。仲介・賃貸管理等はグループ会社が担うが注文住宅営業とは別。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R015' AND b.brand_key = 'B015';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'operator', NULL, 'https://www.nihonhouse-hd.co.jp/company/summary/', '2026-12-07'::date, 'FC展開は公式ページに明示がなく未確認。住宅販売は本体の日本ハウス事業部。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R016' AND b.brand_key = 'B016';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'operator', NULL, 'https://www.asahi-kasei.co.jp/homes/career/sales.html/', '2026-12-07'::date, 'グループ会社による販売は工程別分担（施工・リフォーム・不動産流通）であり、新築販売主体は本体。リフォーム等の担当者は別法人所属。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R017' AND b.brand_key = 'B017';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'operator', NULL, 'https://www.hinokiya.jp/company/', '2026-12-07'::date, '直営エリアとFC加盟エリアで契約主体・所属法人が異なる。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R018' AND b.brand_key = 'B018';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'operator', NULL, 'https://www.sekisuihouse.co.jp/company/info/outline/', '2026-12-07'::date, 'グループ会社による販売は工程・事業別分担（施工・リフォーム・不動産）であり、新築販売主体は本体。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R019' AND b.brand_key = 'B019';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'operator', NULL, 'https://www.sekisuiheim.com/whole/', '2026-12-07'::date, 'ブランド運営法人と実際の販売・契約法人が異なる典型例。エリアにより所属法人が変わる。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R020' AND b.brand_key = 'B020';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '全国', 'https://sumifu-housing.co.jp/company/', '2026-12-07'::date, '2025年4月分社化。以後の注文住宅営業の所属は本法人であり、運営法人（住友不動産株式会社）とは別法人。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S015' AND b.brand_key = 'B013';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '北海道', 'https://www.hokkaido-heim.com/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S001' AND b.brand_key = 'B020';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '青森・秋田・岩手・山形・宮城・福島', 'https://www.heim-tohoku.co.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S002' AND b.brand_key = 'B020';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '東京・神奈川・千葉・埼玉・山梨', 'https://www.tokyo816.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S003' AND b.brand_key = 'B020';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '茨城', 'https://www.ibaraki-heim.co.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S004' AND b.brand_key = 'B020';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '栃木', 'https://t816.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S005' AND b.brand_key = 'B020';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '群馬', 'https://gs816.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S006' AND b.brand_key = 'B020';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '長野・新潟', 'https://sekisui-hs.co.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S007' AND b.brand_key = 'B020';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '静岡', 'https://www.816t.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S008' AND b.brand_key = 'B020';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '愛知・岐阜・三重・福井・石川・富山', 'https://www.816chubu.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S009' AND b.brand_key = 'B020';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '滋賀・京都・大阪・奈良・和歌山・兵庫（北部・南東部）', 'https://www.816kinki.com/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S010' AND b.brand_key = 'B020';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '兵庫（南西部）', 'https://www.sekisuiheim.co.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S011' AND b.brand_key = 'B020';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '岡山・広島・山口・鳥取・島根・愛媛', 'https://www.816c.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S012' AND b.brand_key = 'B020';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '香川・徳島・高知', 'https://www.816.co.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S013' AND b.brand_key = 'B020';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '福岡・佐賀・長崎・大分・熊本・宮崎・鹿児島', 'https://www.heim-k.com/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S014' AND b.brand_key = 'B020';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'group', '全国（北海道〜九州の事業所）', 'https://sumifu-housing.co.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S015' AND b.brand_key = 'B013';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'direct', '全国（地域販売会社経由）', 'https://www.toyotahome.co.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R006' AND b.brand_key = 'B006';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '東京都・神奈川県・千葉県・埼玉県・山梨県', 'https://www.toyotahome-tokyo.com/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S016' AND b.brand_key = 'B006';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '愛知県（長野県南部は信州カンパニー）', 'https://nagoya.toyotahome.co.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S017' AND b.brand_key = 'B006';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '大阪府・兵庫県・滋賀県・奈良県・京都府・和歌山県・徳島県', 'https://kinki.toyotahome.co.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S018' AND b.brand_key = 'B006';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '福岡県・佐賀県（熊本県・大分県にも展示場）', 'https://kyushu.toyotahome.co.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S019' AND b.brand_key = 'B006';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '愛知県', 'https://aichi.toyotahome.co.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S020' AND b.brand_key = 'B006';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'direct', '全国', 'https://homes.panasonic.com/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R007' AND b.brand_key = 'B007';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '東京都多摩地域', 'https://homes.panasonic.com/phtm/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S022' AND b.brand_key = 'B007';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '大分県', 'https://homes.panasonic.com/phot/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S023' AND b.brand_key = 'B007';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '兵庫県', 'https://www.ph-hyogo.com/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S024' AND b.brand_key = 'B007';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '静岡県', 'https://panasizu.co.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S025' AND b.brand_key = 'B007';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '京都府', 'https://homes.panasonic.com/phkk/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S026' AND b.brand_key = 'B007';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '熊本県', 'https://www.kumamoto-panahome.co.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S027' AND b.brand_key = 'B007';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '北海道', 'https://hokkaido.misawa.co.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S028' AND b.brand_key = 'B008';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '静岡県', 'https://shizuoka.misawa.co.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S029' AND b.brand_key = 'B008';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '中国地方（岡山・広島・山口・鳥取・島根）', 'https://misawa-chugoku.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S030' AND b.brand_key = 'B008';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '九州', 'https://kyushu.misawa.co.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S031' AND b.brand_key = 'B008';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '近畿（滋賀・京都・奈良・大阪・兵庫・和歌山）', 'https://misawa-kinki.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S032' AND b.brand_key = 'B008';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '栃木県', '（公式HPはミサワホーム本体サイト内の拠点ページ）', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S033' AND b.brand_key = 'B008';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '新潟県・富山県', '（ミサワホーム本体サイト内の販売会社）', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S034' AND b.brand_key = 'B008';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '長野県・山梨県', '（ミサワホーム本体サイト内の販売会社）', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S035' AND b.brand_key = 'B008';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '東北（山形県で確認）', 'https://www.misawa.co.jp/navi/tenjijo/detail/yamagata/64/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S036' AND b.brand_key = 'B008';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'sales_company', '北陸（石川・富山・福井）', 'http://hokuriku-misawa.co.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S037' AND b.brand_key = 'B008';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'direct', '全国', 'https://www.asahi-kasei.co.jp/hebel/model/index.html/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R017' AND b.brand_key = 'B017';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'group', '首都圏を中心に全国', 'https://www.afr-web.co.jp', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S038' AND b.brand_key = 'B017';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'direct', '全国', 'https://www.sekisuihouse.co.jp/liaison/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R019' AND b.brand_key = 'B019';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'group', '中国・四国（中国5県・四国4県）', 'https://www.sekisuihouse-k.jp', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S039' AND b.brand_key = 'B019';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'group', '全国（東京・名古屋・大阪・神戸・福岡ほか）', 'https://www.gmpartners.sekisuihouse.co.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S040' AND b.brand_key = 'B019';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'group', '首都圏', 'https://www.sekisuihouse-f-tokyo.co.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S041' AND b.brand_key = 'B019';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'group', '中国・四国', 'https://www.sekisuihouse-f-chugokushikoku.co.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S042' AND b.brand_key = 'B019';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'group', '全国', 'https://www.sekisuihousereform.co.jp', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S043' AND b.brand_key = 'B019';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'group', '全国', 'https://www.sekisuihouse-supportplus.co.jp', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S044' AND b.brand_key = 'B019';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'direct', '全国の直営店11店（札幌豊平・札幌中央・浦和・武蔵野・小金井府中・平塚・横浜平沼・相模原古淵・静岡南・清水・沖縄）', 'https://www.universalhome.co.jp/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'R010' AND b.brand_key = 'B010';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'franchise', '広島県（広島西店・廿日市店）', 'http://www.arrows-inc.com/', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S045' AND b.brand_key = 'B010';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'franchise', '島根県（出雲大田店）', 'https://www.universalhome.co.jp/blog/izumonakano/ （公式サイト内店舗ブログ）', '2026-12-08'::date, '販売会社・展示場起点調査（2026-12-08）で確認した関係。ドメイン評価は company_domains 参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S047' AND b.brand_key = 'B010';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'franchise', NULL, NULL, '2026-12-08'::date, 'FC加盟法人のサンプル確認（将来候補）。網羅調査は未実施。詳細は sources の FC加盟法人サンプル記録参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S048' AND b.brand_key = 'B001';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'franchise', NULL, NULL, '2026-12-08'::date, 'FC加盟法人のサンプル確認（将来候補）。網羅調査は未実施。詳細は sources の FC加盟法人サンプル記録参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S049' AND b.brand_key = 'B001';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'franchise', NULL, NULL, '2026-12-08'::date, 'FC加盟法人のサンプル確認（将来候補）。網羅調査は未実施。詳細は sources の FC加盟法人サンプル記録参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S050' AND b.brand_key = 'B004';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'franchise', NULL, NULL, '2026-12-08'::date, 'FC加盟法人のサンプル確認（将来候補）。網羅調査は未実施。詳細は sources の FC加盟法人サンプル記録参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S051' AND b.brand_key = 'B004';

INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)
SELECT gen_random_uuid(), c.id, b.id, 'franchise', NULL, NULL, '2026-12-08'::date, 'FC加盟法人のサンプル確認（将来候補）。網羅調査は未実施。詳細は sources の FC加盟法人サンプル記録参照。'
FROM public.companies c, public.brands b
WHERE c.company_key = 'S052' AND b.brand_key = 'B004';



-- ============================================================
-- [4/4] 20261208200300_p1_10_insert_company_licenses.sql
-- company_licenses 65件INSERT
-- ============================================================
-- P1-10 Phase 2: company_licenses データ反映（65件）
-- FK参照はcompany_keyのサブクエリで解決

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'construction', '国土交通大臣許可（特-7）第23876号', '国土交通大臣', NULL, '特定建設業', NULL, 'verified', '2026-12-07'::date, 'https://www.ie-miru.jp/cms/yoyaku/aikoumutennagasaki/events/153759?from_cms_kc=true', '旧サイクル表記（特-2）が二次情報に残るが最新の公開物件情報の（特-7）を採用。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R002';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'real_estate', '国土交通大臣免許（3）第8277号', '国土交通大臣', NULL, NULL, NULL, 'verified', '2026-12-07'::date, 'https://www.ie-miru.jp/cms/yoyaku/aikoumutennagasaki/events/153759?from_cms_kc=true', '有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R002';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '第1-61214', NULL, NULL, '一級建築士事務所', NULL, 'needs_review', '2026-12-07'::date, 'https://www.ie-miru.jp/cms/yoyaku/aikoumutennagasaki/events/153759?from_cms_kc=true', '物件ページ表記「一級建築士事務所登録：第１-61214」。事務所名称・登録行政庁は同ページで確認できず needs_review。支店ごとに別登録の事例あり。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R002';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'construction', '国土交通大臣 許可（特-6）第21113号', '国土交通大臣', NULL, '特定建設業', NULL, 'verified', '2026-12-07'::date, 'http://www.aqura.co.jp/company/aqgroup/', '公式会社概要の「許可・登録・免許」欄による。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R003';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'real_estate', '国土交通大臣（5）第6982号', '国土交通大臣', NULL, NULL, NULL, 'verified', '2026-12-07'::date, 'http://www.aqura.co.jp/company/aqgroup/', '有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R003';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '埼玉県知事登録（1）第12013号', '埼玉県知事', NULL, '一級建築士事務所', NULL, 'verified', '2026-12-07'::date, 'http://www.aqura.co.jp/company/aqgroup/', '本社登録のみ確認。旧資料に東京都知事登録第53714号の二次情報あり（情報源間の不一致として記録）。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R003';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'construction', '国土交通大臣許可（特-5）第26559号', '国土交通大臣', NULL, '特定建設業', NULL, 'needs_review', '2026-12-07'::date, 'https://suumo.jp/chumon/tn_aomori/rn_cleverlyhome/', '公式HP会社概要で許可番号の掲載を確認できず、第三者ポータル（SUUMO）出典のため needs_review。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R004';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'real_estate', '国土交通大臣（2）第9137号', '国土交通大臣', NULL, NULL, NULL, 'needs_review', '2026-12-07'::date, 'https://suumo.jp/chumon/tn_aomori/rn_cleverlyhome/', '第三者ポータル出典のため needs_review。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R004';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'construction', '国土交通大臣許可（特-5）第19013号', '国土交通大臣', NULL, '特定建設業', NULL, 'verified', '2026-12-07'::date, 'https://www.tamahome.jp/', '同一番号で特定・一般の2件。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R005';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'construction', '国土交通大臣許可（般-5）第19013号', '国土交通大臣', NULL, '一般建設業', NULL, 'verified', '2026-12-07'::date, 'https://www.tamahome.jp/', '同一番号で特定・一般の2件。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R005';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'real_estate', '国土交通大臣（5）第6857号', '国土交通大臣', NULL, NULL, '2029-04-20'::date, 'verified', '2026-12-07'::date, 'https://www.takken.metro.tokyo.lg.jp/detail?office_maxkensu=10&licenseno=00006857&disp=2&officepage=1', '東京都の宅建業者免許情報提供サービスで有効期限（令和11年4月20日）まで確認。'
FROM public.companies c
WHERE c.company_key = 'R005';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '（長野）D第79201号', '長野県知事', 'タマホーム株式会社長野支店一級建築士事務所', '一級建築士事務所', NULL, 'verified', '2026-12-07'::date, 'https://www.pref.nagano.lg.jp/kenchiku/happyou/260528press.html', '支店登録の確認事例。本社（東京）の登録番号は未確認で、支店単位の管理が必要。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R005';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'construction', '国土交通大臣許可（特-5）第20325号', '国土交通大臣', NULL, '特定建設業', NULL, 'verified', '2026-12-07'::date, 'https://aichi.toyotahome.co.jp/wp-content/uploads/2025/10/sagashi2511.pdf', '公式分譲広告（2025年10月制作）の土地売主欄で確認。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R006';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'real_estate', '国土交通大臣（5）第6467号', '国土交通大臣', NULL, NULL, NULL, 'verified', '2026-12-07'::date, 'https://aichi.toyotahome.co.jp/wp-content/uploads/2025/10/sagashi2511.pdf', '有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R006';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '愛知県知事（い-30）第10478号', '愛知県知事', NULL, '一級建築士事務所', NULL, 'needs_review', '2026-12-07'::date, 'https://www.toyotahome.co.jp/corporate/pdf/corporateprofile_200623.pdf', '2021年時点の公式会社案内PDFの表記。基準日時点の更新後の括弧番号・有効期限は未確認のため needs_review。本社登録分のみ。'
FROM public.companies c
WHERE c.company_key = 'R006';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'construction', '国土交通大臣許可（特-7）第6164号', '国土交通大臣', NULL, '特定建設業', NULL, 'verified', '2026-12-07'::date, 'https://homes.panasonic.com/company/info/about/', '公式会社概要に許可年月日2026年3月4日の記載あり。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R007';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'real_estate', '国土交通大臣免許（15）第982号', '国土交通大臣', NULL, NULL, NULL, 'verified', '2026-12-07'::date, 'https://homes.panasonic.com/company/info/about/', '有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R007';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '大阪府知事登録（ニ）第23377号', '大阪府知事', NULL, '一級建築士事務所', NULL, 'verified', '2026-12-07'::date, 'https://homes.panasonic.com/company/info/about/', '公式表記は「他」とあり、他地域の登録事務所は網羅調査していない。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R007';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'construction', '国土交通大臣許可（特-4）第22353号', '国土交通大臣', NULL, '特定建設業', NULL, 'verified', '2026-12-07'::date, 'https://www.misawa.co.jp/fudosan/search/id/9524432/feature.html', '二次情報に旧更新周期の表記（特-24、特-29）が残るため公式ページの（特-4）を採用（情報源間の不一致として記録）。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R008';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'real_estate', '国土交通大臣（4）第7576号', '国土交通大臣', NULL, NULL, NULL, 'verified', '2026-12-07'::date, 'https://www.misawa.co.jp/fudosan/search/id/9524432/feature.html', '有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R008';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '東京都知事登録第53910号', '東京都知事', NULL, '一級建築士事務所', NULL, 'needs_review', '2026-12-07'::date, 'https://land.home4u.jp/company/1000008', '公式HP会社概要で登録の掲載を確認できず二次情報源（HOME4U）によるため needs_review。本社登録分のみ。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R008';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'construction', '国土交通大臣許可（般-5）第4645号', '国土交通大臣', NULL, '一般建設業', NULL, 'verified', '2026-12-07'::date, 'https://www.yamadahomes.co.jp/corporate/outline/', '公式会社概要の登録欄による。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R009';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'real_estate', '国土交通大臣（16）第382号', '国土交通大臣', NULL, NULL, NULL, 'verified', '2026-12-07'::date, 'https://www.yamadahomes.co.jp/corporate/outline/', '有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R009';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '群馬県知事登録第4935号', '群馬県知事', NULL, '二級建築士事務所', NULL, 'verified', '2026-12-07'::date, 'https://www.yamadahomes.co.jp/corporate/outline/', '公式表記は「他」とあり他地域登録は未網羅。二次情報源には一級建築士事務所登録の表記も見られるが公式の二級表記を採用（情報源間の不一致として記録）。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R009';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'construction', '国土交通大臣（特-2）第20087号', '国土交通大臣', NULL, '特定建設業', NULL, 'needs_review', '2026-12-07'::date, 'https://www.lvnmatch.jp/shop/detail/4fa5uh/', '公式HP会社概要で許可番号の掲載を確認できず二次情報源によるため needs_review。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R010';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'real_estate', '国土交通大臣（4）第7980号', '国土交通大臣', NULL, NULL, NULL, 'needs_review', '2026-12-07'::date, 'http://rebuild.hapisumu.jp/h-company/98785/', '公式HPで免許番号の掲載を確認できず二次情報源によるため needs_review。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R010';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'construction', '国土交通大臣許可（特-7）第10540号', '国土交通大臣', NULL, '特定建設業', NULL, 'verified', '2026-12-07'::date, 'https://www.ichijo.co.jp/land/area/detail/?m_id=QS00405-2023&kbn_value=2', '公式HP分譲地物件概要ページの売主表示で確認。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R011';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'real_estate', '国土交通大臣（7）第5369号', '国土交通大臣', NULL, NULL, '2028-07-21'::date, 'verified', '2026-12-07'::date, 'https://www.takken.metro.tokyo.lg.jp/detail?office_maxkensu=10&licenseno=00005369&disp=2&officepage=1', '東京都の宅建業者免許情報提供サービスで有効期限（令和10年7月21日）まで確認。'
FROM public.companies c
WHERE c.company_key = 'R011';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '東京都知事登録第43659号', '東京都知事', '（株）一条工務店一級建築士東京事務所', '一級建築士事務所', NULL, 'verified', '2026-12-07'::date, 'https://www.mlit.go.jp/jutakukentiku/build/content/001372057.pdf', '国土交通省公表の団体所属建築士事務所一覧で確認できた分のみ（網羅調査はしていない）。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R011';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '静岡県知事登録(1)第7733号', '静岡県知事', '（株）一条工務店一級建築士大久保事務所', '一級建築士事務所', NULL, 'verified', '2026-12-07'::date, 'https://www.mlit.go.jp/jutakukentiku/build/content/001372057.pdf', '同上。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R011';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '北海道知事登録(石)第5490号', '北海道知事', '（株）一条工務店一級建築士札幌事務所', '一級建築士事務所', NULL, 'verified', '2026-12-07'::date, 'https://www.mlit.go.jp/jutakukentiku/build/content/001372057.pdf', '同上。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R011';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '大阪府知事登録(ハ)第21835号', '大阪府知事', '（株）一条工務店一級建築士大阪事務所', '一級建築士事務所', NULL, 'verified', '2026-12-07'::date, 'https://www.mlit.go.jp/jutakukentiku/build/content/001372057.pdf', '同上。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R011';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'construction', '国土交通大臣許可（特-4）第8030号', '国土交通大臣', NULL, '特定建設業', NULL, 'verified', '2026-12-07'::date, 'https://www.mitsuihome.co.jp/company/corporate_info/', '公式会社概要による。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R012';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'real_estate', '国土交通大臣（13）第2531号', '国土交通大臣', NULL, NULL, '2031-06-12'::date, 'verified', '2026-12-07'::date, 'https://www.takken.metro.tokyo.lg.jp/detail?office_maxkensu=10&licenseno=00002531&disp=2&officepage=2', '東京都の宅建業者免許情報提供サービスで有効期限（令和13年6月12日）まで確認。'
FROM public.companies c
WHERE c.company_key = 'R012';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '第35409号', NULL, '三井ホーム株式会社施設事業本部一級建築士事務所', '一級建築士事務所', NULL, 'needs_review', '2026-12-07'::date, 'https://www.mlit.go.jp/jutakukentiku/build/content/001372057.pdf', '国土交通省公表一覧で確認。登録行政庁の表記が同資料の抽出で明示されず needs_review。本社移転前の所在地を含む旧時点一覧の可能性がある。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R012';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '第16173号', NULL, '三井ホーム株式会社東京事業本部一級建築士事務所', '一級建築士事務所', NULL, 'needs_review', '2026-12-07'::date, 'https://www.mlit.go.jp/jutakukentiku/build/content/001372057.pdf', '同上。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R012';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '第19310204号', NULL, '三井ホーム株式会社東北統括支店一級建築士事務所', '一級建築士事務所', NULL, 'needs_review', '2026-12-07'::date, 'https://www.mlit.go.jp/jutakukentiku/build/content/001372057.pdf', '同上。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R012';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'construction', '国土交通大臣許可（特-7）第4638号', '国土交通大臣', NULL, '特定建設業', NULL, 'verified', '2026-12-07'::date, 'https://www.sumitomo-rd.co.jp/corporate/date/', '住友不動産株式会社本体の許可。注文住宅の販売法人である住友不動産ハウジング株式会社の許可ではない（同社の許可は公式会社概要での直接確認が未完了のため行を作成していない）。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R013';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'real_estate', '国土交通大臣（17）第38号', '国土交通大臣', NULL, NULL, '2028-12-22'::date, 'verified', '2026-12-07'::date, 'https://www.takken.metro.tokyo.lg.jp/detail?licenseno=00000038&disp=2', '本体の免許。有効期限（令和10年12月22日）まで確認。'
FROM public.companies c
WHERE c.company_key = 'R013';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '東京都知事登録 第2139号', '東京都知事', NULL, '一級建築士事務所', NULL, 'verified', '2026-12-07'::date, 'https://www.sumitomo-rd.co.jp/corporate/date/', '本体の登録（公式会社概要の「許認可等」）。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R013';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '東京都知事登録 第50008号', '東京都知事', '住友不動産株式会社注文住宅一級建築士事務所', '一級建築士事務所', NULL, 'needs_review', '2026-12-07'::date, 'https://www.mlit.go.jp/jutakukentiku/build/content/001372057.pdf', '分社化（2025年4月）前の体制に基づく一覧の可能性があり、現在の帰属（住友不動産ハウジング株式会社への移管の有無）は未確認のため needs_review。'
FROM public.companies c
WHERE c.company_key = 'R013';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '東京都知事登録 第60898号', '東京都知事', '住友不動産株式会社注文住宅東京一級建築士事務所', '一級建築士事務所', NULL, 'needs_review', '2026-12-07'::date, 'https://www.mlit.go.jp/jutakukentiku/build/content/001372057.pdf', '同上。'
FROM public.companies c
WHERE c.company_key = 'R013';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'construction', '国土交通大臣許可（特-7）第4237号', '国土交通大臣', NULL, '特定建設業', NULL, 'verified', '2026-12-07'::date, 'https://sfc.jp/information/company/aboutus/', '古い求人情報等に（特-2）の旧周期表記があるが公式会社概要の現行表記（特-7）を採用。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R014';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'real_estate', '国土交通大臣（15）第687号', '国土交通大臣', NULL, NULL, '2027-02-10'::date, 'verified', '2026-12-07'::date, 'https://www.takken.metro.tokyo.lg.jp/detail?disp=2&licenseno=00000687', '有効期限（令和9年2月10日）まで確認。'
FROM public.companies c
WHERE c.company_key = 'R014';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '東京都知事登録 第42765号', '東京都知事', '住友林業（株）住宅・建築事業本部東京西支店一級建築士事務所', '一級建築士事務所', NULL, 'verified', '2026-12-07'::date, 'https://www.mlit.go.jp/jutakukentiku/build/content/001372057.pdf', '国土交通省公表一覧で確認できた分のみ。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R014';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '愛知県知事登録（い-29）第13330号', '愛知県知事', '住友林業（株）住宅・建築事業本部名古屋南支店一級建築士事務所', '一級建築士事務所', NULL, 'verified', '2026-12-07'::date, 'https://www.mlit.go.jp/jutakukentiku/build/content/001372057.pdf', '同上。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R014';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '静岡県知事登録(6)第4699号', '静岡県知事', '住友林業（株）住宅・建築事業本部浜松支店一級建築士事務所', '一級建築士事務所', NULL, 'verified', '2026-12-07'::date, 'https://www.mlit.go.jp/jutakukentiku/build/content/001372057.pdf', '同上。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R014';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'construction', '国土交通大臣許可（特-7）第5279号', '国土交通大臣', NULL, '特定建設業', NULL, 'verified', '2026-12-07'::date, 'https://www.daiwahouse.co.jp/company/outline/index.html', '公式会社概要による。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R015';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'real_estate', '国土交通大臣（16）第245号', '国土交通大臣', NULL, NULL, NULL, 'verified', '2026-12-07'::date, 'https://www.daiwahouse.co.jp/company/outline/index.html', '有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R015';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '大阪府知事登録（レ）第537号', '大阪府知事', '大和ハウス工業株式会社一級建築士事務所', '一級建築士事務所', NULL, 'verified', '2026-12-07'::date, 'https://www.mlit.go.jp/jutakukentiku/build/content/001372057.pdf', '本社所在地で確認できた登録のみ（全国の網羅調査はしていない）。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R015';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '大阪府知事登録（ニ）第21225号', '大阪府知事', '大和ハウス工業株式会社木造住宅一級建築士事務所', '一級建築士事務所', NULL, 'verified', '2026-12-07'::date, 'https://www.mlit.go.jp/jutakukentiku/build/content/001372057.pdf', '同上。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R015';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '大阪府知事登録（ハ）第21689号', '大阪府知事', '大和ハウス工業株式会社集合住宅一級建築士事務所', '一級建築士事務所', NULL, 'verified', '2026-12-07'::date, 'https://www.mlit.go.jp/jutakukentiku/build/content/001372057.pdf', '同上。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R015';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '大阪府知事登録（ハ）第22488号', '大阪府知事', '大和ハウス工業株式会社流通一級建築士事務所', '一級建築士事務所', NULL, 'verified', '2026-12-07'::date, 'https://www.mlit.go.jp/jutakukentiku/build/content/001372057.pdf', '同上。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R015';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'construction', '国土交通大臣許可（特-1）第4959号', '国土交通大臣', NULL, '特定建設業', NULL, 'needs_review', '2026-12-07'::date, 'https://www.nihonhouse-hd.co.jp/company/summary/', '番号本体「第4959号」は一致するが、更新回数表記は媒体により（特-21）等の旧表記が混在するため needs_review。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R016';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'real_estate', '国土交通大臣免許（13）第2167号', '国土交通大臣', NULL, NULL, NULL, 'needs_review', '2026-12-07'::date, 'https://www.nihonhouse-hd.co.jp/company/summary/', '番号本体は公式表記で確認。求人媒体に（10）等の旧表記があるため needs_review。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R016';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'construction', '国土交通大臣許可（特-8）第9454号', '国土交通大臣', NULL, '特定建設業', NULL, 'needs_review', '2026-12-07'::date, 'https://www.asahi-kasei.co.jp/hebel/lineup/bunjyo-project/property_ushikubonishi.html/?hebelccid=37965', '番号本体「第9454号」は一致するが、更新回数表記は媒体により（特-3）等の旧表記が混在するため needs_review。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R017';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'real_estate', '国土交通大臣免許（12）第2739号', '国土交通大臣', NULL, NULL, NULL, 'verified', '2026-12-07'::date, 'https://www.asahi-kasei.co.jp/hebel/lineup/bunjyo-project/property_ushikubonishi.html/?hebelccid=37965', '公式物件ページの社名表示による。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R017';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'construction', '国土交通大臣許可（特-5）第28832号', '国土交通大臣', NULL, '特定建設業', NULL, 'verified', '2026-12-07'::date, 'https://www.hinokiya.jp/company/', '公式HP企業概要ページの「建設業登録」表記による。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R018';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'real_estate', '国土交通大臣免許（1）第10420号', '国土交通大臣', NULL, NULL, NULL, 'verified', '2026-12-07'::date, 'https://www.hinokiya.jp/company/', '有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R018';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '東京都知事登録 第59949号', '東京都知事', '株式会社ヒノキヤグループ（桧家住宅カンパニー本部）', '一級建築士事務所', NULL, 'verified', '2026-12-07'::date, 'https://www.hinokiya.jp/company/', '本部登録分のみ。他地域の登録事務所は未網羅。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R018';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'construction', '国土交通大臣許可（特-7）第5295号', '国土交通大臣', NULL, '特定建設業', NULL, 'verified', '2026-12-07'::date, 'https://www.sekisuihouse.co.jp/company/info/outline/', '同一番号で特定・一般の2件。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R019';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'construction', '国土交通大臣許可（般-7）第5295号', '国土交通大臣', NULL, '一般建設業', NULL, 'verified', '2026-12-07'::date, 'https://www.sekisuihouse.co.jp/company/info/outline/', '同一番号で特定・一般の2件。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R019';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'real_estate', '国土交通大臣免許（16）第540号', '国土交通大臣', NULL, NULL, NULL, 'verified', '2026-12-07'::date, 'https://www.sekisuihouse.co.jp/company/info/outline/', '有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R019';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'architect_office', '大阪府知事登録（ハ）第23748号 他', '大阪府知事', '積水ハウス株式会社', '一級建築士事務所', NULL, 'verified', '2026-12-07'::date, 'https://www.sekisuihouse.co.jp/company/info/outline/', '本社登録分。「他」とあり他拠点の登録は未網羅。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R019';

INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)
SELECT gen_random_uuid(), c.id, 'construction', '国土交通大臣許可 第5117号', '国土交通大臣', NULL, '特定建設業', NULL, 'needs_review', '2026-12-07'::date, 'https://tsukulink.net/tokyo/822022?resource%5Bid%5D=423719&resource%5Btype%5D=Construction', 'ブランド運営法人（積水化学工業）の許可。公式HP会社概要での直接確認ができず第三者データベースによるため needs_review。地域販売会社14社は各社が独自に許可を保有し、本番号で代用しない。有効期限は確認できなかった（推測で補完しない）'
FROM public.companies c
WHERE c.company_key = 'R020';



-- ============================================================
-- COMMIT前検証（DOブロック）
-- 件数・誤割り当て・整合性が期待値と一致しない場合、例外を発生させてロールバックする
-- ============================================================

DO $$
DECLARE
  v_companies_total     integer;
  v_r_key_count         integer;
  v_s_key_count         integer;
  v_brands_total        integer;
  v_company_brands_total  integer;
  v_company_licenses_total integer;
  v_s021_count          integer;
  v_s046_count          integer;
  v_r006_bad_domain     integer;
  v_r007_bad_domain     integer;
  v_r013_bad_domain     integer;
  v_r020_bad_domain     integer;
  v_s015_sales_company  integer;
  v_s015_group          integer;
BEGIN
  -- 件数確認
  SELECT COUNT(*) INTO v_companies_total         FROM public.companies;
  SELECT COUNT(*) INTO v_r_key_count             FROM public.companies WHERE company_key LIKE 'R%';
  SELECT COUNT(*) INTO v_s_key_count             FROM public.companies WHERE company_key LIKE 'S%';
  SELECT COUNT(*) INTO v_brands_total            FROM public.brands;
  SELECT COUNT(*) INTO v_company_brands_total    FROM public.company_brands;
  SELECT COUNT(*) INTO v_company_licenses_total  FROM public.company_licenses;

  ASSERT v_companies_total        = 71, format('companies: expected 71, got %s', v_companies_total);
  ASSERT v_r_key_count            = 20, format('R-key: expected 20, got %s', v_r_key_count);
  ASSERT v_s_key_count            = 50, format('S-key: expected 50, got %s', v_s_key_count);
  ASSERT v_brands_total           = 20, format('brands: expected 20, got %s', v_brands_total);
  ASSERT v_company_brands_total   = 76, format('company_brands: expected 76, got %s', v_company_brands_total);
  ASSERT v_company_licenses_total = 65, format('company_licenses: expected 65, got %s', v_company_licenses_total);

  -- S021・S046 未登録確認
  SELECT COUNT(*) INTO v_s021_count FROM public.companies WHERE company_key = 'S021';
  SELECT COUNT(*) INTO v_s046_count FROM public.companies WHERE company_key = 'S046';
  ASSERT v_s021_count = 0, 'S021 must not exist';
  ASSERT v_s046_count = 0, 'S046 must not exist';

  -- ドメイン誤割り当て確認
  SELECT COUNT(*) INTO v_r006_bad_domain
  FROM public.companies
  WHERE company_key = 'R006' AND 'toyotahome-tokyo.com' = ANY(domains);
  ASSERT v_r006_bad_domain = 0, 'R006 must not have toyotahome-tokyo.com';

  SELECT COUNT(*) INTO v_r007_bad_domain
  FROM public.companies
  WHERE company_key = 'R007' AND 'hyogo.panahome.co.jp' = ANY(domains);
  ASSERT v_r007_bad_domain = 0, 'R007 must not have hyogo.panahome.co.jp';

  SELECT COUNT(*) INTO v_r013_bad_domain
  FROM public.companies
  WHERE company_key = 'R013' AND 'sumitomo-rd.co.jp' = ANY(domains);
  ASSERT v_r013_bad_domain = 0, 'R013 must not have sumitomo-rd.co.jp';

  SELECT COUNT(*) INTO v_r020_bad_domain
  FROM public.companies
  WHERE company_key = 'R020'
    AND ('sekisui.com' = ANY(domains) OR '816c.jp' = ANY(domains));
  ASSERT v_r020_bad_domain = 0, 'R020 must not have sekisui.com or 816c.jp';

  -- S015 の B013 双関係（sales_company + group）確認
  SELECT COUNT(*) INTO v_s015_sales_company
  FROM public.company_brands cb
  JOIN public.companies c ON cb.company_id = c.id
  JOIN public.brands b    ON cb.brand_id   = b.id
  WHERE c.company_key = 'S015' AND b.brand_key = 'B013' AND cb.relationship_type = 'sales_company';

  SELECT COUNT(*) INTO v_s015_group
  FROM public.company_brands cb
  JOIN public.companies c ON cb.company_id = c.id
  JOIN public.brands b    ON cb.brand_id   = b.id
  WHERE c.company_key = 'S015' AND b.brand_key = 'B013' AND cb.relationship_type = 'group';

  ASSERT v_s015_sales_company = 1, 'S015-B013 sales_company relation not found';
  ASSERT v_s015_group         = 1, 'S015-B013 group relation not found';

  RAISE NOTICE 'COMMIT pre-checks PASSED: companies=%, brands=%, company_brands=%, company_licenses=%',
    v_companies_total, v_brands_total, v_company_brands_total, v_company_licenses_total;
END $$;

COMMIT;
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


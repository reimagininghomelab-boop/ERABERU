-- ==========================================================
-- 本番 companies 名称差異の補完（#6 と #8 の間に挿入）
-- ==========================================================
-- 背景:
--   migration #6 (20261208200000) は R-key 20社の UPDATE を
--   短縮ブランド名（例: 'タマホーム'）で行う。
--   本番 DB の companies には正式法人名（例: 'タマホーム株式会社'）
--   または括弧付き名称（例: '旭化成ホームズ株式会社（ヘーベルハウス）'）
--   で登録されており、#6 の UPDATE が 0 件になる 12 社が存在する。
--
--   本 migration はその 12 社に対し、実際の本番名称で company_key 等を補完する。
--   dev 環境は既に短縮名で #6 が適用済みのため、AND company_key IS NULL
--   ガードにより全 UPDATE が 0 件（no-op）となる。
--
-- 適用条件:
--   Phase 1 DDL (#1〜#5) が適用済みであること（company_key 列の存在が前提）
--   #6 より後・#8 より前に実行すること（タイムスタンプで自動保証）
--
-- 変更しないもの:
--   name 列（会社名は変更しない）
--   既に company_key が設定済みの行（AND company_key IS NULL ガード）
-- ==========================================================

-- R005: タマホーム（本番名: タマホーム株式会社）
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
WHERE name = 'タマホーム株式会社' AND company_key IS NULL;

-- R006: トヨタホーム（本番名: トヨタホーム株式会社）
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
WHERE name = 'トヨタホーム株式会社' AND company_key IS NULL;

-- R007: パナソニック ホームズ（本番名: パナソニック ホームズ株式会社）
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
WHERE name = 'パナソニック ホームズ株式会社' AND company_key IS NULL;

-- R008: ミサワホーム（本番名: ミサワホーム株式会社）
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
WHERE name = 'ミサワホーム株式会社' AND company_key IS NULL;

-- R009: ヤマダホームズ（本番名: ヤマダホームズ株式会社）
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
  admin_note = '企業情報サイトは yamadahomes.co.jp。千葉県に同名別法人（法人番号1040001098871）が存在するため法人番号での識別が必須。',
  domains = ARRAY['yamadahomes.jp'],
  updated_at = now()
WHERE name = 'ヤマダホームズ株式会社' AND company_key IS NULL;

-- R012: 三井ホーム（本番名: 三井ホーム株式会社）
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
WHERE name = '三井ホーム株式会社' AND company_key IS NULL;

-- R013: 住友不動産（本番名: 住友不動産株式会社）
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
WHERE name = '住友不動産株式会社' AND company_key IS NULL;

-- R014: 住友林業（本番名: 住友林業株式会社）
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
WHERE name = '住友林業株式会社' AND company_key IS NULL;

-- R015: 大和ハウス工業（本番名: 大和ハウス工業株式会社）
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
WHERE name = '大和ハウス工業株式会社' AND company_key IS NULL;

-- R017: ヘーベルハウス（本番名: 旭化成ホームズ株式会社（ヘーベルハウス））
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
WHERE name = '旭化成ホームズ株式会社（ヘーベルハウス）' AND company_key IS NULL;

-- R019: 積水ハウス（本番名: 積水ハウス株式会社）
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
WHERE name = '積水ハウス株式会社' AND company_key IS NULL;

-- R020: セキスイハイム（本番名: 積水化学工業株式会社（セキスイハイム））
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
WHERE name = '積水化学工業株式会社（セキスイハイム）' AND company_key IS NULL;

-- ============================================================
-- 適用後確認クエリ（本番・dev SQL Editor でそのまま実行可）
-- ============================================================
-- 期待値:
--   本番: 12件 updated（上記12社に company_key が設定される）
--   dev:  0件 updated（全社すでに company_key 設定済みのため no-op）
--
-- SELECT name, company_key
-- FROM public.companies
-- WHERE name IN (
--   'タマホーム株式会社', 'トヨタホーム株式会社', 'パナソニック ホームズ株式会社',
--   'ミサワホーム株式会社', 'ヤマダホームズ株式会社', '三井ホーム株式会社',
--   '住友不動産株式会社', '住友林業株式会社', '大和ハウス工業株式会社',
--   '旭化成ホームズ株式会社（ヘーベルハウス）', '積水ハウス株式会社',
--   '積水化学工業株式会社（セキスイハイム）'
-- )
-- ORDER BY company_key;

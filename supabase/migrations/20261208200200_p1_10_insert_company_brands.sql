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


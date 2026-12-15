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


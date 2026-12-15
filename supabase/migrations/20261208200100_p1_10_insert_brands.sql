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


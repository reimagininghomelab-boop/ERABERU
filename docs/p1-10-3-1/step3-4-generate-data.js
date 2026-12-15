/**
 * STEP3・STEP4: 正規化対応表・DB反映データ生成スクリプト
 *
 * 入力: 調査原本JSON（コマンドライン引数またはデフォルトパス）
 * 出力:
 *   docs/p1-10-3-1/step3-id-normalization.json   ... 正規化対応表（company_key/brand_key → UUID）
 *   docs/p1-10-3-1/step4-companies-data.json     ... companiesテーブル反映用データ
 *   docs/p1-10-3-1/step4-brands-data.json        ... brandsテーブル反映用データ
 *   docs/p1-10-3-1/step4-company-brands-data.json
 *   docs/p1-10-3-1/step4-company-licenses-data.json
 *   docs/p1-10-3-1/step4-domains-assignment.json ... domainsの会社への割り当て
 *   docs/p1-10-3-1/step4-domains-exclusion.json  ... 除外リスト
 *
 * 実行方法:
 *   cd C:\Users\yuta\Documents\ERABERU
 *   node docs/p1-10-3-1/step3-4-generate-data.js [JSONファイルパス]
 *
 *   JSONファイルパスを省略した場合: docs/research/company_master_latest_20261208.json
 *
 * 前提:
 *   - Node.js 18+ (crypto.randomUUID)
 *   - 調査原本JSONは読み取り専用（変更しない）
 *   - DBへのSQL実行は行わない（出力はJSONファイルのみ）
 *   - UUIDは実行のたびに新しい値が生成される
 */

'use strict';

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

// --- パス設定 ---
const ROOT = path.resolve(__dirname, '../..');
const OUTPUT_DIR = path.resolve(__dirname);

const inputArg = process.argv[2];
const INPUT_JSON = inputArg
  ? path.resolve(inputArg)
  : path.join(ROOT, 'docs/research/company_master_latest_20261208.json');

// --- 入力JSON読み込み ---
if (!fs.existsSync(INPUT_JSON)) {
  console.error(`[ERROR] 入力JSONが見当たりません: ${INPUT_JSON}`);
  process.exit(1);
}

console.log(`[INFO] 入力JSON: ${INPUT_JSON}`);
const raw = JSON.parse(fs.readFileSync(INPUT_JSON, 'utf8'));

/** シートデータをオブジェクト配列に変換する */
function sheetToObjects(sheetName) {
  const sheet = raw.sheets[sheetName];
  if (!sheet) {
    console.error(`[WARN] シート "${sheetName}" が見つかりません`);
    return [];
  }
  return sheet.rows.map(row =>
    Object.fromEntries(sheet.headers.map((h, i) => [h, row[i] ?? null]))
  );
}

// --- シートデータ取得 ---
const companiesSheet = sheetToObjects('companies');
const brandsSheet = sheetToObjects('brands');
const companyBrandsSheet = sheetToObjects('company_brands');
const companyLicensesSheet = sheetToObjects('company_licenses');
const companyDomainsSheet = sheetToObjects('company_domains');

// --- ヘッダー確認 ---
console.log('--- シートヘッダー確認 ---');
Object.entries(raw.sheets).forEach(([name, sheet]) => {
  console.log(`  ${name}: [${sheet.headers.join(', ')}] (${sheet.rows.length}行)`);
});
console.log('');

// ============================================================
// STEP3: 正規化対応表
// ============================================================

// --- R-key会社 (companies シート: R001-R020) ---
const companyIdMap = {}; // company_key -> uuid

const normalizedCompanies = companiesSheet.map(row => {
  const key = row.research_id;
  const uuid = crypto.randomUUID();
  if (!key) {
    console.warn('[WARN] research_id が空の行:', JSON.stringify(row).slice(0, 100));
    return null;
  }
  companyIdMap[key] = uuid;
  return {
    company_key: key,
    uuid,
    name: row.name,
    legal_name: row.legal_name,
    is_existing: true,
  };
}).filter(Boolean);

// --- 除外・保留S-keyリスト ---
// S021: トヨタホーム販売会社グループ（共同採用）— 独立法人ではないため除外
// S046: 運営法人名未特定（ワークホームズ系店舗グループ）— 法人特定不可のため保留
const EXCLUDE_S_KEYS = ['S021', 'S046'];

// --- ブランド名正規化マップ ---
// 調査原本の表記揺れを正規化（調査原本JSONは変更しない）
const BRAND_NAME_NORMALIZE = {
  '住友不動産（注文住宅）': '住友不動産の注文住宅', // S015: B013に正規化
};

// --- S-key会社 (company_brands シートから抽出) ---
const sKeyEntries = new Map(); // S-key -> { legal_name, brand_name }
companyBrandsSheet.forEach(row => {
  const key = row.company_key;
  if (key && key.startsWith('S') && !sKeyEntries.has(key)) {
    if (EXCLUDE_S_KEYS.includes(key)) return; // 除外・保留キーはスキップ
    sKeyEntries.set(key, {
      legal_name: row.legal_name,
      brand_name: row.brand_name,
    });
  }
});

console.log('[INFO] 除外・保留S-key: ' + EXCLUDE_S_KEYS.join(', '));

const normalizedSCompanies = [];
for (const [key, info] of sKeyEntries) {
  const uuid = crypto.randomUUID();
  companyIdMap[key] = uuid;
  normalizedSCompanies.push({
    company_key: key,
    uuid,
    name: info.legal_name,
    legal_name: info.legal_name,
    is_existing: false,
    source_brand: info.brand_name,
  });
}

// --- ブランド (brands シート: B001-B020) ---
const brandIdMap = {}; // brand_key -> uuid

const normalizedBrands = brandsSheet.map(row => {
  const key = row.brand_id;
  const uuid = crypto.randomUUID();
  if (!key) {
    console.warn('[WARN] brand_id が空の行:', JSON.stringify(row).slice(0, 100));
    return null;
  }
  brandIdMap[key] = uuid;
  return {
    brand_key: key,
    uuid,
    name: row.brand_name,
    operator: row.operator_legal_name,
  };
}).filter(Boolean);

// brand_name -> brand_key マッピング（company_brands での名前→ID変換用）
// 正規化マップを適用してから登録する
const brandNameToKey = {};
brandsSheet.forEach(row => {
  if (row.brand_name && row.brand_id) {
    brandNameToKey[row.brand_name] = row.brand_id;
  }
});
// 正規化後の名前もマッピングに追加
Object.entries(BRAND_NAME_NORMALIZE).forEach(([from, to]) => {
  if (brandNameToKey[to]) {
    brandNameToKey[from] = brandNameToKey[to];
  }
});

// STEP3 出力
const step3Output = {
  generated_at: new Date().toISOString(),
  companies_r: normalizedCompanies,
  companies_s: normalizedSCompanies,
  brands: normalizedBrands,
  excluded_s_keys: EXCLUDE_S_KEYS,
  brand_name_normalize: BRAND_NAME_NORMALIZE,
  summary: {
    r_companies: normalizedCompanies.length,
    s_companies: normalizedSCompanies.length,
    total_companies: normalizedCompanies.length + normalizedSCompanies.length,
    brands: normalizedBrands.length,
    excluded_s_keys: EXCLUDE_S_KEYS.length,
  },
};

fs.writeFileSync(
  path.join(OUTPUT_DIR, 'step3-id-normalization.json'),
  JSON.stringify(step3Output, null, 2),
  'utf8'
);
console.log('[STEP3] step3-id-normalization.json を出力しました');

// ============================================================
// STEP4: DB反映用データ生成
// ============================================================

// --- domains 割り当て ---
// company_domains シートから suitability=suitable & recommended_action=keep/add を抽出
// 割り当ては research_id（グループ親会社キー）ではなく legal_name（販売法人名）を基点とする。
// research_id=R006 の行に legal_name=トヨタホーム東京株式会社 とある場合、
// ドメインはトヨタホーム東京（S016）にのみ割り当て、R006には割り当てない。
const domainsAssignment = {}; // company_key -> string[]
const domainsExclusion = [];

// 認証ドメイン割り当て除外法人キー（法人情報は登録するがdomainsは付与しない）
// R020: 積水化学工業株式会社 — 直接住宅販売しない親会社（販売はS001-S014が担う）
const EXCLUDE_DOMAIN_COMPANY_KEYS = ['R020'];

// legal_name → company_key ルックアップ（R-key + S-key 両方を対象）
const legalNameToCompanyKey = {};
companiesSheet.forEach(row => {
  if (row.legal_name) legalNameToCompanyKey[row.legal_name] = row.research_id;
});
for (const [sKey, info] of sKeyEntries) {
  if (info.legal_name) legalNameToCompanyKey[info.legal_name] = sKey;
}

companyDomainsSheet.forEach(row => {
  const legalName = row.legal_name;
  const domain = row.domain;
  const suitability = row.suitability;
  const recommendedAction = row.recommended_action;

  if (suitability !== 'suitable' || !['keep', 'add'].includes(recommendedAction)) {
    domainsExclusion.push({
      research_id: row.research_id,
      legal_name: legalName,
      domain,
      suitability,
      recommended_action: recommendedAction,
    });
    return;
  }

  if (!legalName || !domain) return;

  const companyKey = legalNameToCompanyKey[legalName];
  if (!companyKey) {
    // S021など、除外・保留S-keyの法人名、または未登録法人
    domainsExclusion.push({
      research_id: row.research_id,
      legal_name: legalName,
      domain,
      suitability,
      recommended_action: recommendedAction,
      reason: 'no_company_match',
    });
    return;
  }

  if (EXCLUDE_DOMAIN_COMPANY_KEYS.includes(companyKey)) {
    // R020など、直接住宅販売しない親会社はドメイン割り当て対象外
    domainsExclusion.push({
      research_id: row.research_id,
      company_key: companyKey,
      legal_name: legalName,
      domain,
      suitability,
      recommended_action: recommendedAction,
      reason: 'excluded_domain_company',
    });
    return;
  }

  if (!domainsAssignment[companyKey]) {
    domainsAssignment[companyKey] = [];
  }
  if (!domainsAssignment[companyKey].includes(domain)) {
    domainsAssignment[companyKey].push(domain);
  }
});

// --- companies データ ---
// R-key: 既存20社の列値更新用
const companiesUpdateData = companiesSheet.map(row => {
  const key = row.research_id;
  return {
    id: companyIdMap[key],
    company_key: key,
    name: row.name,
    legal_name: row.legal_name,
    corporate_number: row.corporate_number || null,
    postal_code: row.postal_code || null,
    headquarters_address: row.headquarters_address || null,
    website_url: row.website_url || null,
    verification_status: row.verification_status || 'unverified',
    verified_at: row.verified_at || null,
    verification_source_url: row.verification_source_url || null,
    admin_note: row.admin_note || null,
    domains: domainsAssignment[key] || [],
  };
});

// S-key: 新規50社のINSERT用（52社 - S021/S046除外 = 50社）
const companiesInsertData = normalizedSCompanies.map(sc => {
  return {
    id: sc.uuid,
    name: sc.legal_name,
    domains: domainsAssignment[sc.company_key] || [],
    company_key: sc.company_key,
    legal_name: sc.legal_name,
    corporate_number: null,
    postal_code: null,
    headquarters_address: null,
    website_url: null,
    verification_status: 'unverified',
    verified_at: null,
    verification_source_url: null,
    admin_note: null,
  };
});

// --- brands データ ---
const brandsData = brandsSheet.map(row => {
  const key = row.brand_id;
  return {
    id: brandIdMap[key],
    brand_key: key,
    name: row.brand_name,
    brand_website_url: row.brand_website_url || null,
    operator_legal_name: row.operator_legal_name || null,
    business_model: row.business_model || null,
    direct_sales: row.direct_sales || null,
    franchise_sales: row.franchise_sales || null,
    group_company_sales: row.group_company_sales || null,
    notes: row.notes || null,
  };
});

// --- company_brands データ ---
const companyBrandsData = [];
const companyBrandsErrors = [];

companyBrandsSheet.forEach(row => {
  const companyKey = row.company_key;
  const brandName = row.brand_name;

  // 除外・保留S-keyはcompany_brandsにも含めない
  if (EXCLUDE_S_KEYS.includes(companyKey)) return;

  const brandKey = brandNameToKey[brandName];
  const normalizedBrandName = BRAND_NAME_NORMALIZE[brandName] || brandName;

  const companyUuid = companyIdMap[companyKey];
  const brandUuid = brandKey ? brandIdMap[brandKey] : null;

  if (!companyUuid) {
    companyBrandsErrors.push({ reason: 'company_key not found', company_key: companyKey, brand_name: brandName });
    return;
  }
  if (!brandUuid) {
    companyBrandsErrors.push({ reason: 'brand_name not found', company_key: companyKey, brand_name: brandName, normalized: normalizedBrandName });
    return;
  }

  companyBrandsData.push({
    id: crypto.randomUUID(),
    company_id: companyUuid,
    brand_id: brandUuid,
    company_key: companyKey,
    brand_key: brandKey,
    relationship_type: row.relationship_type || null,
    sales_area: row.sales_area || null,
    source_url: row.source_url || null,
    checked_at: row.checked_at || null,
    notes: row.notes || null,
  });
});

// --- company_licenses データ ---
const companyLicensesData = [];
const companyLicensesErrors = [];

companyLicensesSheet.forEach(row => {
  const companyKey = row.research_id;
  const companyUuid = companyIdMap[companyKey];

  if (!companyUuid) {
    companyLicensesErrors.push({ reason: 'research_id not found', research_id: companyKey, license_type: row.license_type });
    return;
  }

  companyLicensesData.push({
    id: crypto.randomUUID(),
    company_id: companyUuid,
    company_key: companyKey,
    license_type: row.license_type || 'other',
    license_number: row.license_number || null,
    issuing_authority: row.issuing_authority || null,
    office_name: row.office_name || null,
    license_classification: row.license_classification || null,
    expires_on: row.expires_on || null,
    verification_status: row.verification_status || 'unverified',
    verified_at: row.verified_at || null,
    verification_source_url: row.verification_source_url || null,
    admin_note: row.admin_note || null,
  });
});

// --- STEP4 出力 ---
const outputs = {
  'step4-companies-data.json': {
    generated_at: new Date().toISOString(),
    update_existing: companiesUpdateData,
    insert_new: companiesInsertData,
    summary: {
      update_count: companiesUpdateData.length,
      insert_count: companiesInsertData.length,
      total: companiesUpdateData.length + companiesInsertData.length,
    },
  },
  'step4-brands-data.json': {
    generated_at: new Date().toISOString(),
    records: brandsData,
    count: brandsData.length,
  },
  'step4-company-brands-data.json': {
    generated_at: new Date().toISOString(),
    records: companyBrandsData,
    errors: companyBrandsErrors,
    count: companyBrandsData.length,
    error_count: companyBrandsErrors.length,
  },
  'step4-company-licenses-data.json': {
    generated_at: new Date().toISOString(),
    records: companyLicensesData,
    errors: companyLicensesErrors,
    count: companyLicensesData.length,
    error_count: companyLicensesErrors.length,
  },
  'step4-domains-assignment.json': {
    generated_at: new Date().toISOString(),
    assignment: domainsAssignment,
    company_count: Object.keys(domainsAssignment).length,
    domain_entries: Object.values(domainsAssignment).reduce((s, d) => s + d.length, 0),
  },
  'step4-domains-exclusion.json': {
    generated_at: new Date().toISOString(),
    excluded: domainsExclusion,
    count: domainsExclusion.length,
  },
};

Object.entries(outputs).forEach(([filename, data]) => {
  fs.writeFileSync(path.join(OUTPUT_DIR, filename), JSON.stringify(data, null, 2), 'utf8');
  console.log(`[STEP4] ${filename} を出力しました`);
});

// --- サマリ ---
console.log('');
console.log('=== 生成サマリ ===');
console.log(`  companies (更新):  ${companiesUpdateData.length}件`);
console.log(`  companies (新規):  ${companiesInsertData.length}件`);
console.log(`  brands:            ${brandsData.length}件`);
console.log(`  company_brands:    ${companyBrandsData.length}件 (エラー: ${companyBrandsErrors.length}件)`);
console.log(`  company_licenses:  ${companyLicensesData.length}件 (エラー: ${companyLicensesErrors.length}件)`);
console.log(`  domains割り当て:   ${Object.keys(domainsAssignment).length}社分`);
console.log(`  domains除外:       ${domainsExclusion.length}件`);

if (companyBrandsErrors.length > 0) {
  console.log('');
  console.log('[WARN] company_brands で未解決のエントリ:');
  companyBrandsErrors.forEach(e => console.log(`  ${e.reason}: ${e.company_key} / ${e.brand_name}`));
}

if (companyLicensesErrors.length > 0) {
  console.log('');
  console.log('[WARN] company_licenses で未解決のエントリ:');
  companyLicensesErrors.forEach(e => console.log(`  ${e.reason}: ${e.research_id} / ${e.license_type}`));
}

/**
 * STEP6: STEP4出力JSONからINSERT/UPDATE migration SQLを生成する
 *
 * 入力: docs/p1-10-3-1/step4-*.json
 * 出力: supabase/migrations/20261208200000-200300 の4ファイル
 *
 * FK参照はcompany_key/brand_keyのサブクエリで解決するため、
 * 生成されたUUIDに依存しない。
 *
 * 実行: node docs/p1-10-3-1/step6-generate-insert-sql.js
 */

'use strict';

const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '../..');
const DATA_DIR = path.resolve(__dirname);
const MIGRATIONS_DIR = path.join(ROOT, 'supabase/migrations');

function readJson(filename) {
  return JSON.parse(fs.readFileSync(path.join(DATA_DIR, filename), 'utf8'));
}

function esc(val) {
  if (val === null || val === undefined) return 'NULL';
  return "'" + String(val).replace(/'/g, "''") + "'";
}

function escArray(arr) {
  if (!arr || arr.length === 0) return "'{}'";
  return "ARRAY[" + arr.map(d => esc(d)).join(', ') + ']';
}

// --- companies SQL ---
const companiesData = readJson('step4-companies-data.json');
// Also read the original JSON for existing_name mapping
const rawJson = JSON.parse(fs.readFileSync(
  path.join(ROOT, 'docs/research/company_master_latest_20261208.json'), 'utf8'
));
const companiesSheet = rawJson.sheets.companies;
const companyRows = companiesSheet.rows.map(row =>
  Object.fromEntries(companiesSheet.headers.map((h, i) => [h, row[i] ?? null]))
);

let companiesSql = `-- P1-10 Phase 2: companies データ反映
-- 既存20社の列値更新 + 新規52社INSERT
-- 適用前に Phase 1 DDL が全て適用済みであること

`;

// R-key: UPDATE existing rows (match by existing_name)
companiesSql += '-- === R-key会社: 既存行の列値更新（20件） ===\n\n';
companyRows.forEach(row => {
  const key = row.research_id;
  const matchData = companiesData.update_existing.find(u => u.company_key === key);
  if (!matchData) return;

  companiesSql += `-- ${key}: ${row.existing_name}\n`;
  companiesSql += `UPDATE public.companies SET\n`;
  companiesSql += `  company_key = ${esc(key)},\n`;
  companiesSql += `  legal_name = ${esc(row.legal_name)},\n`;
  companiesSql += `  corporate_number = ${esc(row.corporate_number)},\n`;
  companiesSql += `  postal_code = ${esc(row.postal_code)},\n`;
  companiesSql += `  headquarters_address = ${esc(row.headquarters_address)},\n`;
  companiesSql += `  website_url = ${esc(row.website_url)},\n`;
  companiesSql += `  verification_status = ${esc(row.verification_status || 'unverified')},\n`;
  companiesSql += `  verified_at = ${row.verified_at ? esc(row.verified_at) : 'NULL'},\n`;
  companiesSql += `  verification_source_url = ${esc(row.verification_source_url)},\n`;
  companiesSql += `  admin_note = ${esc(row.admin_note)},\n`;
  companiesSql += `  domains = ${escArray(matchData.domains)},\n`;
  companiesSql += `  updated_at = now()\n`;
  companiesSql += `WHERE name = ${esc(row.existing_name)};\n\n`;
});

// S-key: INSERT new rows
companiesSql += '-- === S-key会社: 新規行INSERT（52件） ===\n\n';
companiesData.insert_new.forEach(row => {
  companiesSql += `-- ${row.company_key}: ${row.name}\n`;
  companiesSql += `INSERT INTO public.companies (id, name, domains, company_key, legal_name, verification_status, updated_at)\n`;
  companiesSql += `VALUES (gen_random_uuid(), ${esc(row.name)}, ${escArray(row.domains)}, ${esc(row.company_key)}, ${esc(row.legal_name)}, 'unverified', now());\n\n`;
});

fs.writeFileSync(
  path.join(MIGRATIONS_DIR, '20261208200000_p1_10_insert_companies.sql'),
  companiesSql, 'utf8'
);
console.log('[SQL] 20261208200000_p1_10_insert_companies.sql を出力しました');

// --- brands SQL ---
const brandsData = readJson('step4-brands-data.json');

let brandsSql = `-- P1-10 Phase 2: brands データ反映（20件）\n\n`;
brandsData.records.forEach(row => {
  brandsSql += `-- ${row.brand_key}: ${row.name}\n`;
  brandsSql += `INSERT INTO public.brands (id, brand_key, name, brand_website_url, operator_legal_name, business_model, direct_sales, franchise_sales, group_company_sales, notes)\n`;
  brandsSql += `VALUES (gen_random_uuid(), ${esc(row.brand_key)}, ${esc(row.name)}, ${esc(row.brand_website_url)}, ${esc(row.operator_legal_name)}, ${esc(row.business_model)}, ${esc(row.direct_sales)}, ${esc(row.franchise_sales)}, ${esc(row.group_company_sales)}, ${esc(row.notes)});\n\n`;
});

fs.writeFileSync(
  path.join(MIGRATIONS_DIR, '20261208200100_p1_10_insert_brands.sql'),
  brandsSql, 'utf8'
);
console.log('[SQL] 20261208200100_p1_10_insert_brands.sql を出力しました');

// --- company_brands SQL ---
const cbData = readJson('step4-company-brands-data.json');

let cbSql = `-- P1-10 Phase 2: company_brands データ反映（${cbData.count}件）
-- FK参照はcompany_key/brand_keyのサブクエリで解決

`;
cbData.records.forEach(row => {
  cbSql += `INSERT INTO public.company_brands (id, company_id, brand_id, relationship_type, sales_area, source_url, checked_at, notes)\n`;
  cbSql += `SELECT gen_random_uuid(), c.id, b.id, ${esc(row.relationship_type)}, ${esc(row.sales_area)}, ${esc(row.source_url)}, ${row.checked_at ? esc(row.checked_at) + '::date' : 'NULL'}, ${esc(row.notes)}\n`;
  cbSql += `FROM public.companies c, public.brands b\n`;
  cbSql += `WHERE c.company_key = ${esc(row.company_key)} AND b.brand_key = ${esc(row.brand_key)};\n\n`;
});

if (cbData.errors.length > 0) {
  cbSql += `-- === 未解決エントリ（手動確認要） ===\n`;
  cbData.errors.forEach(e => {
    cbSql += `-- ${e.reason}: company_key=${e.company_key}, brand_name=${e.brand_name}\n`;
  });
}

fs.writeFileSync(
  path.join(MIGRATIONS_DIR, '20261208200200_p1_10_insert_company_brands.sql'),
  cbSql, 'utf8'
);
console.log('[SQL] 20261208200200_p1_10_insert_company_brands.sql を出力しました');

// --- company_licenses SQL ---
const clData = readJson('step4-company-licenses-data.json');

let clSql = `-- P1-10 Phase 2: company_licenses データ反映（${clData.count}件）
-- FK参照はcompany_keyのサブクエリで解決

`;
clData.records.forEach(row => {
  clSql += `INSERT INTO public.company_licenses (id, company_id, license_type, license_number, issuing_authority, office_name, license_classification, expires_on, verification_status, verified_at, verification_source_url, admin_note)\n`;
  clSql += `SELECT gen_random_uuid(), c.id, ${esc(row.license_type)}, ${esc(row.license_number)}, ${esc(row.issuing_authority)}, ${esc(row.office_name)}, ${esc(row.license_classification)}, ${row.expires_on ? esc(row.expires_on) + '::date' : 'NULL'}, ${esc(row.verification_status)}, ${row.verified_at ? esc(row.verified_at) + '::date' : 'NULL'}, ${esc(row.verification_source_url)}, ${esc(row.admin_note)}\n`;
  clSql += `FROM public.companies c\n`;
  clSql += `WHERE c.company_key = ${esc(row.company_key)};\n\n`;
});

fs.writeFileSync(
  path.join(MIGRATIONS_DIR, '20261208200300_p1_10_insert_company_licenses.sql'),
  clSql, 'utf8'
);
console.log('[SQL] 20261208200300_p1_10_insert_company_licenses.sql を出力しました');

console.log('');
console.log('=== INSERT SQL 生成完了 ===');
console.log(`  companies: ${companiesData.summary.update_count} UPDATE + ${companiesData.summary.insert_count} INSERT`);
console.log(`  brands: ${brandsData.count} INSERT`);
console.log(`  company_brands: ${cbData.count} INSERT (${cbData.error_count} エラー)`);
console.log(`  company_licenses: ${clData.count} INSERT`);

// 所属情報（ブランド・法人・FC区分・会社メール）の共通ロジック。
// DB アクセス・環境変数・秘密情報を含まない純粋関数のみを置く（画面からも import できる）。
// DB を参照する処理と DB エラーの解釈は affiliationLogic.server.ts に置く。

export type FcType = 'non_fc' | 'fc'
export type AffiliationStatus = 'affiliated' | 'unaffiliated'

// company_brands.relationship_type（DB CHECK で5値に限定）→ FC区分
export const FC_RELATIONSHIP_MAP: Readonly<Record<string, FcType>> = {
  operator: 'non_fc',
  direct: 'non_fc',
  group: 'non_fc',
  franchise: 'fc',
  sales_company: 'fc',
}

export type FcDetermination =
  | { mode: 'forced_null' }
  | { mode: 'server_determined'; value: FcType }
  | { mode: 'user_required' }
  | { mode: 'no_brand' }

// ---------------------------------------------------------------
// 名称の正規化
// ---------------------------------------------------------------

export function normalizeText(value: unknown): string {
  return typeof value === 'string' ? value.trim() : ''
}

export function normalizeOptionalText(value: unknown): string | null {
  return normalizeText(value) || null
}

export function normalizeEmail(value: unknown): string {
  return normalizeText(value).toLowerCase()
}

// ---------------------------------------------------------------
// FC区分判定
// ---------------------------------------------------------------

export type FcDeterminationInput = {
  isUnaffiliated: boolean
  effectiveBrandId: string | null
  effectiveAppBrandName: string | null
  companyId: string | null
  isOtherCompany: boolean
}

export type FcPreDetermination =
  | FcDetermination
  | { mode: 'needs_relationship_lookup'; companyId: string; brandId: string }

// company_brands を参照せずに決まる判定。参照が必要な場合は needs_relationship_lookup を返す
export function classifyFcDetermination(input: FcDeterminationInput): FcPreDetermination {
  if (input.isUnaffiliated) return { mode: 'forced_null' }
  if (input.effectiveAppBrandName) return { mode: 'user_required' }
  if (!input.effectiveBrandId) return { mode: 'no_brand' }
  if (input.isOtherCompany || !input.companyId) return { mode: 'user_required' }
  return { mode: 'needs_relationship_lookup', companyId: input.companyId, brandId: input.effectiveBrandId }
}

export type RelationshipFcResult =
  | { ok: true; determination: Extract<FcDetermination, { mode: 'server_determined' | 'user_required' }> }
  | { ok: false; reason: 'no_relationship' | 'unknown_relationship_type' }

// 登録済みブランド×登録済み法人の関係種別から FC区分を判定する。
// 関係なし・未知の種別は判定不能として返す（API はそれぞれ 400 / 500 とする）
export function determineFcFromRelationshipTypes(relationshipTypes: readonly unknown[]): RelationshipFcResult {
  if (relationshipTypes.length === 0) return { ok: false, reason: 'no_relationship' }

  const fcSides = new Set<FcType>()
  for (const type of relationshipTypes) {
    if (typeof type !== 'string' || !Object.prototype.hasOwnProperty.call(FC_RELATIONSHIP_MAP, type)) {
      return { ok: false, reason: 'unknown_relationship_type' }
    }
    fcSides.add(FC_RELATIONSHIP_MAP[type])
  }

  if (fcSides.size === 1) {
    return { ok: true, determination: { mode: 'server_determined', value: [...fcSides][0] } }
  }
  return { ok: true, determination: { mode: 'user_required' } }
}

// ---------------------------------------------------------------
// FC区分の検証と解決（送信値と判定結果から、保存する FC区分を決める）
// value: undefined は「FC区分を更新しない（既存値を維持）」
// ---------------------------------------------------------------

export type FcTypeResolutionInput = {
  isUnaffiliated: boolean
  fcTypeInBody: boolean
  fcTypeValue: FcType | undefined
  determination: FcDetermination
  isInsert: boolean
  // UPDATE 時のみ参照する（INSERT では使わない）
  brandCompanyChanged: boolean
}

export type FcTypeResolution =
  | { ok: true; value: FcType | null | undefined }
  | { ok: false; error: string }

export function resolveFcType(input: FcTypeResolutionInput): FcTypeResolution {
  const { determination } = input

  if (input.isUnaffiliated) return { ok: true, value: null }

  if (input.fcTypeInBody && input.fcTypeValue !== undefined) {
    if (determination.mode === 'server_determined') {
      if (input.fcTypeValue !== determination.value) {
        return {
          ok: false,
          error: `FC区分が自動判定結果と一致しません。この組み合わせでは「${determination.value === 'fc' ? 'FC' : '非FC'}」となります`,
        }
      }
      return { ok: true, value: input.fcTypeValue }
    }
    if (determination.mode === 'user_required') return { ok: true, value: input.fcTypeValue }
    if (determination.mode === 'no_brand') {
      return { ok: false, error: 'ブランド情報がない状態ではFC区分を指定できません' }
    }
    return { ok: true, value: undefined }
  }

  if (!input.fcTypeInBody) {
    if (determination.mode === 'forced_null') return { ok: true, value: null }

    if (input.isInsert) {
      if (determination.mode === 'server_determined') return { ok: true, value: determination.value }
      if (determination.mode === 'user_required') {
        return { ok: false, error: '勤務先の運営形態（FC区分）を選択してください' }
      }
      return { ok: true, value: undefined }
    }

    // UPDATE: ブランド・法人4項目に変更がなければ既存の FC区分を維持する（レガシーの NULL も維持）
    if (!input.brandCompanyChanged) return { ok: true, value: undefined }
    if (determination.mode === 'server_determined') return { ok: true, value: determination.value }
    if (determination.mode === 'user_required') {
      return { ok: false, error: '所属情報を変更した場合は勤務先の運営形態（FC区分）を選択してください' }
    }
    return { ok: true, value: null }
  }

  return { ok: true, value: undefined }
}

// ---------------------------------------------------------------
// 所属情報の変更検知
// ---------------------------------------------------------------

export type BrandCompanyInput = {
  brandFieldsProvided: boolean
  brandId: string | null
  applicationBrandName: string | null
  companyId: string | null
  isOtherCompany: boolean
  applicationCompanyName: string | null
}

export type ExistingBrandCompany = {
  brand_id: string | null
  application_brand_name: string | null
  company_id: string | null
  application_company_name: string | null
}

// FC区分の再判定が必要かを決める、ブランド・法人4項目の変更検知
export function detectBrandCompanyChanged(input: BrandCompanyInput, existing: ExistingBrandCompany): boolean {
  return (
    (input.brandFieldsProvided && input.brandId !== (existing.brand_id ?? null)) ||
    (input.brandFieldsProvided && input.applicationBrandName !== (existing.application_brand_name ?? null)) ||
    input.companyId !== (existing.company_id ?? null) ||
    (input.isOtherCompany ? input.applicationCompanyName : null) !== (existing.application_company_name ?? null)
  )
}

// 企業認証（会社メールの確認状態・is_verified）のリセット対象となる7項目。
// DB の invalidate_tokens_on_affiliation_change と同じ7列
export const TRACKED_AFFILIATION_COLUMNS = [
  'application_email',
  'company_id',
  'application_company_name',
  'brand_id',
  'application_brand_name',
  'affiliation_status',
  'application_fc_type',
] as const

export type TrackedAffiliationColumn = (typeof TRACKED_AFFILIATION_COLUMNS)[number]

export type TrackedAffiliationValues = Record<TrackedAffiliationColumn, string | null>

// undefined の項目は「保存しない（既存値を維持）」として比較から除く
export type AffiliationSaveValues = Record<TrackedAffiliationColumn, string | null | undefined>

export function detectAffiliationChanged(save: AffiliationSaveValues, existing: TrackedAffiliationValues): boolean {
  return TRACKED_AFFILIATION_COLUMNS.some(
    (column) => save[column] !== undefined && save[column] !== existing[column]
  )
}

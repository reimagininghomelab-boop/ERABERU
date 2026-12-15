// 所属情報の共通ロジックのうち、API ルート（サーバー）専用の処理。
// 画面（'use client'）から import しない。DB クライアントは呼び出し元から受け取り、
// 環境変数・service_role キーはこのファイルで扱わない。
import type { SupabaseClient } from '@supabase/supabase-js'
import {
  classifyFcDetermination,
  determineFcFromRelationshipTypes,
  type FcDetermination,
  type FcDeterminationInput,
} from './affiliationLogic'

// ---------------------------------------------------------------
// FC区分判定（ブランド・法人の組み合わせ検証を含む）
// ---------------------------------------------------------------

export type FcDeterminationErrorReason =
  | 'relationship_lookup_failed'
  | 'no_relationship'
  | 'unknown_relationship_type'

export const FC_DETERMINATION_ERRORS: Readonly<Record<FcDeterminationErrorReason, { status: number; message: string }>> = {
  relationship_lookup_failed: { status: 500, message: 'ブランド・法人関係の確認に失敗しました' },
  no_relationship: { status: 400, message: '選択されたブランドと法人の組み合わせは登録されていません' },
  unknown_relationship_type: { status: 500, message: 'サーバーエラーが発生しました' },
}

export type FcDeterminationResult =
  | { ok: true; determination: FcDetermination }
  | { ok: false; reason: FcDeterminationErrorReason }

// 登録済みブランド×登録済み法人の場合だけ company_brands を参照する
export async function resolveFcDetermination(
  client: SupabaseClient,
  input: FcDeterminationInput
): Promise<FcDeterminationResult> {
  const pre = classifyFcDetermination(input)
  if (pre.mode !== 'needs_relationship_lookup') return { ok: true, determination: pre }

  const { data: rels, error } = await client
    .from('company_brands')
    .select('id, relationship_type')
    .eq('company_id', pre.companyId)
    .eq('brand_id', pre.brandId)
  if (error) return { ok: false, reason: 'relationship_lookup_failed' }

  const result = determineFcFromRelationshipTypes(
    (rels ?? []).map((r: { relationship_type: unknown }) => r.relationship_type)
  )
  if (!result.ok) return { ok: false, reason: result.reason }
  return { ok: true, determination: result.determination }
}

// ---------------------------------------------------------------
// salesperson_profiles の CHECK 制約違反（23514）の利用者向けメッセージ
// ---------------------------------------------------------------

const INPUT_ERROR_MESSAGE = '氏名・フリガナの入力内容を確認してください'

const CONSTRAINT_ERROR_MESSAGES: Readonly<Record<string, string>> = {
  salesperson_profiles_kana_format: INPUT_ERROR_MESSAGE,
  salesperson_profiles_kana_pair: INPUT_ERROR_MESSAGE,
  salesperson_profiles_affiliation_status_check: '所属状態の値が不正です',
  salesperson_profiles_application_fc_type_check: 'FC区分の値が不正です',
  salesperson_profiles_company_name_by_affiliation_check: '無所属の場合、会社情報は入力できません',
  salesperson_profiles_unaffiliated_consistency_check: '無所属の場合、所属関連情報は入力できません',
  salesperson_profiles_department_by_affiliation_check: '無所属の場合、所属詳細は入力できません',
}

function extractConstraintName(message: string): string | null {
  const match = message.match(/violates check constraint "([^"]+)"/)
  return match ? match[1] : null
}

export function classifyConstraintError(message: string): { userMessage: string; logConstraint: string } {
  const constraint = extractConstraintName(message)
  if (constraint && Object.prototype.hasOwnProperty.call(CONSTRAINT_ERROR_MESSAGES, constraint)) {
    return { userMessage: CONSTRAINT_ERROR_MESSAGES[constraint], logConstraint: constraint }
  }
  return { userMessage: '入力内容を確認してください', logConstraint: 'unknown' }
}

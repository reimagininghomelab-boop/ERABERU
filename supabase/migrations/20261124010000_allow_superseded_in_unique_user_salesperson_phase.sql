-- anonymous_reviews: unique_user_salesperson_phase の対象から superseded の行を除外する
--
-- 背景（修正理由）:
--   submit_email_verified_review（6引数版）は、再投稿時に既存の口コミを status='superseded' に更新し、
--   同じ (user_id, salesperson_id, phase) の新しい口コミを INSERT する（確定仕様: TODO.md
--   「同一メール × 同一営業 × 同一フェーズの重複投稿は上書き方式（superseded）」）。
--   一方、既存の部分 UNIQUE INDEX unique_user_salesperson_phase は
--   (user_id, salesperson_id, phase) WHERE user_id IS NOT NULL で、superseded の旧行も対象に含むため、
--   user_id を持つ再投稿は必ず 23505 で失敗していた（RPC は 1 呼び出し内で完結するため、
--   UPDATE もロールバックされ、旧口コミは visible のまま・同意記録も作られず API は 500 を返す）。
--   これは M3（EXECUTE 権限の変更）が原因ではない。RPC 本体は M3 で変更していない。
--
-- 追加経緯（確認できた範囲）:
--   コミット ca3784d（2026-05-24）のメッセージに「DBにunique制約とsubmit_authenticated_review RPCを追加」、
--   memory に「ログイン: DB unique制約 (user_id, salesperson_id, phase) WHERE user_id IS NOT NULL」とあり、
--   ログイン施主の口コミを営業×フェーズごとに 1 件へ制限する最終防壁が目的と推定される。
--   インデックスを作成した SQL 本体と適用日はリポジトリ・git 履歴に無い（未確認）。
--   上書き仕様の追加（コミット 0ac1724・2026-06-08）はこのインデックスより後。
--   submit_authenticated_review の重複判定は元から status != 'superseded' で、
--   「superseded は重複とみなさない」考え方と整合していなかったのはインデックスだけだった。
--
-- このマイグレーションで行うこと:
--   unique_user_salesperson_phase を再作成し、条件を
--     user_id IS NOT NULL AND status IS DISTINCT FROM 'superseded'
--   にする。有効な口コミ（superseded 以外）は、従来どおり
--   同一 (user_id, salesperson_id, phase) で 1 件に制限される。
--   status が NULL の行は IS DISTINCT FROM により対象に含まれる（重複防止から漏れない）。
--   RPC 本体・テーブル定義・他のインデックス・権限・RLS には触れない。
--
-- 影響範囲:
--   submit_authenticated_review : 影響なし（同じ基準の EXISTS 判定が先に走り、重複は従来どおり 409）
--   submit_email_verified_review（6引数版）: 再投稿が成功するようになる
--   submit_anonymous_review : M1 で実行不可。user_id が NULL のためインデックス対象外
--   同時投稿 : 先に完了した投稿が有効な行を作ると、後続の INSERT は 23505 で失敗する（有効な行は 1 件のまま）
--
-- 適用前の確認クエリ（手動・読み取り専用。結果をロールバック用に保存する）:
--   SELECT indexname, indexdef FROM pg_indexes
--   WHERE schemaname = 'public' AND tablename = 'anonymous_reviews'
--     AND indexname = 'unique_user_salesperson_phase';
--
--   -- 制約由来のインデックスではないこと（0 行であること。DROP INDEX の前提）
--   SELECT conname FROM pg_constraint WHERE conindid = 'public.unique_user_salesperson_phase'::regclass;
--
--   -- status の分布と NULL の有無
--   SELECT status, count(*) FROM public.anonymous_reviews GROUP BY 1;
--
--   -- 上書きが過去に成立していたか（本番で > 0 なら、本番のインデックス定義が dev と異なる可能性がある）
--   SELECT count(*) FILTER (WHERE user_id IS NOT NULL) AS superseded_with_user,
--          count(*) FILTER (WHERE user_id IS NULL)     AS superseded_without_user
--   FROM public.anonymous_reviews WHERE status = 'superseded';
--
-- dev での適用・検証結果（ERABERU-dev・適用済み。本番は未適用）:
--   適用 SQL : 下記の BEGIN〜COMMIT と同一
--   PASS : RPC 権限剥奪後の QR 口コミ投稿
--   PASS : 旧口コミが superseded に変更される
--   PASS : 新口コミが visible で登録される
--   PASS : 新旧の口コミで投稿者 ID・メールハッシュが保持される
--   PASS : 新旧の口コミと同意記録（review_consents）が紐付く
--
-- 適用順序:
--   1. 本番で上記の事前確認クエリを実行し、本番のインデックス定義と上書きの有無を確認する
--      （本番のインデックス定義は現時点で未確認。dev と異なる場合は本 SQL を適用せず再検討する）
--   2. 本 migration を適用する（M3 の migration とは独立。M3 の本番検証で上書きテストを行う場合は本 migration を先に適用する）
--   3. 同じ条件で 2 回投稿し、旧行が superseded・新行が visible になること、
--      /review/write/[salesperson_id] の同一フェーズ二重投稿が従来どおり 409 になることを確認する
--
-- P1-2（review_state への移行）での見直し事項:
--   現行の条件は status 列に依存する。P1-2 では status を dual-write で維持するため当面動作するが、
--   status を廃止・凍結する段階で、条件を review_state（review_state <> 'superseded'）に付け替えること。
--   docs / migrations-draft の P1-2 には本インデックスの扱いが書かれていない。

BEGIN;

DROP INDEX public.unique_user_salesperson_phase;

CREATE UNIQUE INDEX unique_user_salesperson_phase
  ON public.anonymous_reviews
  USING btree (user_id, salesperson_id, phase)
  WHERE (
    user_id IS NOT NULL
    AND status IS DISTINCT FROM 'superseded'
  );

COMMIT;

-- 適用後の確認クエリ（手動・読み取り専用）:
--   SELECT indexname, indexdef FROM pg_indexes
--   WHERE schemaname = 'public' AND tablename = 'anonymous_reviews'
--     AND indexname = 'unique_user_salesperson_phase';
--   → indexdef に UNIQUE と WHERE (user_id IS NOT NULL AND status IS DISTINCT FROM 'superseded') が含まれること
--
-- 復元 SQL（必要な場合のみ手動実行。適用前に保存した indexdef と一致させる）:
--   BEGIN;
--   DROP INDEX public.unique_user_salesperson_phase;
--   CREATE UNIQUE INDEX unique_user_salesperson_phase
--     ON public.anonymous_reviews
--     USING btree (user_id, salesperson_id, phase)
--     WHERE (user_id IS NOT NULL);
--   COMMIT;
--
-- 復元時の注意:
--   本 migration の適用後に上書きが 1 件でも成立すると、同じ (user_id, salesperson_id, phase) の行が
--   superseded と有効で 2 件以上になり、上記の復元 SQL は CREATE UNIQUE INDEX で 23505 になり失敗する。
--   上書き済みデータが存在する場合、旧インデックスへの単純な復元はできない。
--   復元が必要な場合は、先に次の確認を行い、整理方針（旧行の扱い）をユーザーが決めてから実施する:
--     SELECT user_id, salesperson_id, phase, count(*)
--     FROM public.anonymous_reviews
--     WHERE user_id IS NOT NULL
--     GROUP BY 1, 2, 3 HAVING count(*) > 1;

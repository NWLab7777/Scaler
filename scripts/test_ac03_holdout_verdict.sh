#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

python3 "${repo_root}/scripts/check_ac01_contract.py"
python3 "${repo_root}/scripts/check_ac03_governed_versions_contract.py"
python3 "${repo_root}/scripts/check_ac03_scenario_set_contract.py"
python3 "${repo_root}/scripts/check_ac03_evaluation_sessions_contract.py"
python3 "${repo_root}/scripts/check_ac03_u07_threshold_contract.py"
python3 "${repo_root}/scripts/check_ac03_u07_resolution_contract.py"
python3 "${repo_root}/scripts/check_ac03_calibration_policy_contract.py"
python3 "${repo_root}/scripts/check_ac03_holdout_lifecycle_contract.py"
python3 "${repo_root}/scripts/check_ac03_holdout_integrity_contract.py"
python3 "${repo_root}/scripts/check_ac03_evaluation_metric_results_contract.py"
python3 "${repo_root}/scripts/check_ac03_shared_judgment_verdict_contract.py"
python3 "${repo_root}/scripts/check_ac03_holdout_verdict_contract.py"

sql_files=(
  "${repo_root}/supabase/migrations/20260726033822_ac01_knowledge_ledger.sql"
  "${repo_root}/supabase/migrations/20260726033823_ac02_approval_lifecycle.sql"
  "${repo_root}/supabase/migrations/20260726033825_ac02_mcp_access_matrix.sql"
  "${repo_root}/supabase/migrations/20260726033829_ac03_governed_evaluation_versions.sql"
  "${repo_root}/supabase/migrations/20260726033831_ac03_scenario_set_versions.sql"
  "${repo_root}/supabase/migrations/20260726033832_ac03_evaluation_sessions.sql"
  "${repo_root}/supabase/migrations/20260726033834_ac03_u07_threshold.sql"
  "${repo_root}/supabase/migrations/20260726033835_ac03_u07_resolution.sql"
  "${repo_root}/supabase/migrations/20260726034139_ac03_holdout_lifecycle.sql"
  "${repo_root}/supabase/migrations/20260726034438_ac03_calibration_policy.sql"
  "${repo_root}/supabase/migrations/20260726034141_ac03_holdout_integrity.sql"
  "${repo_root}/supabase/migrations/20260726034142_ac03_evaluation_metric_results.sql"
  "${repo_root}/supabase/migrations/20260726034144_ac03_shared_judgment_verdict.sql"
  "${repo_root}/supabase/migrations/20260726034440_ac03_holdout_verdict.sql"
  "${repo_root}/supabase/seed.sql"
  "${repo_root}/supabase/seed_ac02_mcp_access_matrix.sql"
  "${repo_root}/supabase/seed_ac03_governed_evaluation_versions.sql"
  "${repo_root}/supabase/seed_ac03_scenario_set_versions.sql"
  "${repo_root}/supabase/seed_ac03_evaluation_sessions.sql"
  "${repo_root}/supabase/seed_ac03_u07_threshold.sql"
  "${repo_root}/supabase/seed_ac03_u07_resolution.sql"
  "${repo_root}/supabase/seed_ac03_calibration_policy.sql"
  "${repo_root}/supabase/seed_ac03_holdout_lifecycle.sql"
  "${repo_root}/supabase/seed_ac03_holdout_integrity.sql"
  "${repo_root}/supabase/seed_ac03_evaluation_metric_results.sql"
  "${repo_root}/supabase/seed_ac03_shared_judgment_verdict.sql"
  "${repo_root}/tests/ac03_holdout_verdict_acceptance.sql"
)

if command -v psql >/dev/null 2>&1 && [[ -n "${DATABASE_URL:-}" ]]; then
  for sql_file in "${sql_files[@]}"; do
    psql "${DATABASE_URL}" -v ON_ERROR_STOP=1 -f "${sql_file}"
  done
  exit 0
fi

if ! command -v docker >/dev/null 2>&1 || ! docker info >/dev/null 2>&1; then
  echo "AC03 Sub-AC 4 holdout-verdict requires DATABASE_URL plus psql, or a running Docker daemon." >&2
  exit 2
fi

container_name="scaler-ac03-holdout-verdict-${RANDOM}-$$"
cleanup() { docker rm -f "${container_name}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
docker run --detach --name "${container_name}" --env POSTGRES_PASSWORD=scaler_acceptance \
  --env POSTGRES_DB=scaler_acceptance postgres:16-alpine >/dev/null
for _ in $(seq 1 30); do
  docker exec "${container_name}" pg_isready -U postgres -d scaler_acceptance >/dev/null 2>&1 && break
  sleep 1
done
docker exec "${container_name}" pg_isready -U postgres -d scaler_acceptance >/dev/null
for sql_file in "${sql_files[@]}"; do
  docker exec --interactive "${container_name}" psql -U postgres -d scaler_acceptance \
    -v ON_ERROR_STOP=1 < "${sql_file}"
done

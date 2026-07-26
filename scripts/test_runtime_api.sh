#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

python3 "${repo_root}/scripts/check_runtime_api_contract.py"
deno check \
  "${repo_root}/supabase/functions/auth-onboarding/index.ts" \
  "${repo_root}/supabase/functions/scaler-mcp/index.ts" \
  "${repo_root}/supabase/functions/notion-collector/index.ts"

source "${repo_root}/scripts/lib/tracked_migrations.sh"
load_tracked_migrations "${repo_root}"
sql_files=(
  "${migration_files[@]}"
  "${repo_root}/supabase/seed.sql"
  "${repo_root}/tests/runtime_api_acceptance.sql"
)

if command -v psql >/dev/null 2>&1 && [[ -n "${DATABASE_URL:-}" ]]; then
  psql_args=("${DATABASE_URL}" -v ON_ERROR_STOP=1)
  for sql_file in "${sql_files[@]}"; do psql "${psql_args[@]}" -f "${sql_file}"; done
  exit 0
fi

if ! command -v docker >/dev/null 2>&1 || ! docker info >/dev/null 2>&1; then
  echo "Runtime API acceptance requires DATABASE_URL plus psql, or a running Docker daemon." >&2
  exit 2
fi

container_name="scaler-runtime-api-${RANDOM}-$$"
cleanup() { docker rm -f "${container_name}" >/dev/null 2>&1 || true; }
trap cleanup EXIT

docker run --detach --name "${container_name}" \
  --env POSTGRES_PASSWORD=scaler_acceptance \
  --env POSTGRES_DB=scaler_acceptance \
  postgres:16-alpine >/dev/null

for _ in $(seq 1 30); do
  if docker exec "${container_name}" pg_isready -U postgres -d scaler_acceptance >/dev/null 2>&1; then break; fi
  sleep 1
done
docker exec "${container_name}" pg_isready -U postgres -d scaler_acceptance >/dev/null

docker exec --interactive "${container_name}" \
  psql -U postgres -d scaler_acceptance -v ON_ERROR_STOP=1 <<'SQL'
create role anon nologin;
create role authenticated nologin;
create role service_role nologin;
SQL

for sql_file in "${sql_files[@]}"; do
  docker exec --interactive "${container_name}" \
    psql -U postgres -d scaler_acceptance -v ON_ERROR_STOP=1 < "${sql_file}"
done

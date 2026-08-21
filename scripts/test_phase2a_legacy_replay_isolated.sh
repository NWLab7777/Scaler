#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
pinned_commit="5a4a630043213b114be50d4153038799edaa9529"
manifest="${repo_root}/docs/dev-scaler/phase-2a/LEGACY_MIGRATION_LINEAGE.json"

for variable_name in DATABASE_URL SUPABASE_DB_URL PGHOST PGSERVICE PGSERVICEFILE; do
  if [[ -n "${!variable_name:-}" ]]; then
    echo "Legacy replay REFUSED: external database routing environment is set." >&2
    exit 1
  fi
done

python3 "${repo_root}/scripts/check_phase2a_legacy_isolation.py" >/dev/null

if [[ "${EUID}" -eq 0 ]]; then
  echo "Legacy replay NOT_VERIFIED: initdb must run as an unprivileged user." >&2
  exit 2
fi

pg_bindir=""
if command -v pg_config >/dev/null 2>&1; then
  pg_bindir="$(pg_config --bindir)"
fi
for command_name in initdb pg_ctl createdb psql; do
  if [[ -z "${pg_bindir}" || ! -x "${pg_bindir}/${command_name}" ]]; then
    echo "Legacy replay NOT_VERIFIED: disposable PostgreSQL tools are unavailable." >&2
    exit 2
  fi
done

temp_root="$(mktemp -d)"
pgdata="${temp_root}/data"
socket_dir="${temp_root}/socket"
server_log="${temp_root}/postgres.log"
sql_log="${temp_root}/sql.log"
server_started=0

cleanup() {
  if [[ "${server_started}" -eq 1 ]]; then
    "${pg_bindir}/pg_ctl" -D "${pgdata}" -m immediate stop >/dev/null 2>&1 || true
  fi
  rm -rf -- "${temp_root}"
}
trap cleanup EXIT INT TERM

mkdir -p "${socket_dir}"
if ! "${pg_bindir}/initdb" \
  -D "${pgdata}" \
  --no-sync \
  --auth-local=trust \
  --auth-host=reject \
  >"${sql_log}" 2>&1; then
  echo "Legacy replay NOT_VERIFIED: disposable PostgreSQL initialization failed." >&2
  exit 2
fi

if ! "${pg_bindir}/pg_ctl" \
  -D "${pgdata}" \
  -l "${server_log}" \
  -o "-c listen_addresses='' -c unix_socket_directories='${socket_dir}' -c fsync=off -c synchronous_commit=off -c full_page_writes=off" \
  start >"${sql_log}" 2>&1; then
  echo "Legacy replay NOT_VERIFIED: disposable PostgreSQL startup failed." >&2
  exit 2
fi
server_started=1

pg_args=(-h "${socket_dir}" -p 5432 -U "$(id -un)")
"${pg_bindir}/createdb" "${pg_args[@]}" scaler_acceptance >"${sql_log}" 2>&1

git -C "${repo_root}" show \
  "${pinned_commit}:tests/acceptance_roles.sql" \
  >"${temp_root}/acceptance_roles.sql"
"${pg_bindir}/psql" \
  "${pg_args[@]}" \
  -d scaler_acceptance \
  -v ON_ERROR_STOP=1 \
  -f "${temp_root}/acceptance_roles.sql" \
  >"${sql_log}" 2>&1

mapfile -t migration_paths < <(
  python3 - "${manifest}" <<'PY'
import json
import pathlib
import sys

manifest = json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
for entry in manifest["entries"]:
    print(entry["path"])
PY
)

if [[ "${#migration_paths[@]}" -ne 66 ]]; then
  echo "Legacy replay FAIL: manifest migration count changed." >&2
  exit 1
fi

ordinal=0
for migration_path in "${migration_paths[@]}"; do
  ordinal=$((ordinal + 1))
  extracted="${temp_root}/migration-${ordinal}.sql"
  git -C "${repo_root}" show \
    "${pinned_commit}:${migration_path}" \
    >"${extracted}"
  if ! "${pg_bindir}/psql" \
    "${pg_args[@]}" \
    -d scaler_acceptance \
    -v ON_ERROR_STOP=1 \
    -f "${extracted}" \
    >"${sql_log}" 2>&1; then
    echo "Legacy replay FAIL: migration ordinal ${ordinal} did not apply." >&2
    exit 1
  fi
done

database_name="$(
  "${pg_bindir}/psql" "${pg_args[@]}" -d scaler_acceptance -Atqc \
    "select current_database()"
)"
role_count="$(
  "${pg_bindir}/psql" "${pg_args[@]}" -d scaler_acceptance -Atqc \
    "select count(*) from pg_catalog.pg_roles where rolname in ('anon', 'authenticated', 'service_role')"
)"
extension_count="$(
  "${pg_bindir}/psql" "${pg_args[@]}" -d scaler_acceptance -Atqc \
    "select count(*) from pg_catalog.pg_extension where extname in ('pgcrypto', 'btree_gist')"
)"
schema_exists="$(
  "${pg_bindir}/psql" "${pg_args[@]}" -d scaler_acceptance -Atqc \
    "select (to_regnamespace('scaler') is not null)::int"
)"

if [[ "${database_name}" != "scaler_acceptance" ]] \
  || [[ "${role_count}" != "3" ]] \
  || [[ "${extension_count}" != "2" ]] \
  || [[ "${schema_exists}" != "1" ]]; then
  echo "Legacy replay FAIL: post-replay invariants were not satisfied." >&2
  exit 1
fi

echo "Legacy replay PASS: backend=ephemeral-initdb migrations=${#migration_paths[@]} seeds=0"

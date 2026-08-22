#!/usr/bin/env bash
set -euo pipefail
case "${-}" in
  *x*) set +x ;;
esac

if [[ "$#" -ne 2 ]]; then
  echo "Usage: $0 <repository-root> <postgres-major>" >&2
  exit 2
fi
repo_root="$1"
expected_major="$2"
if [[ "${expected_major}" != "16" && "${expected_major}" != "17" ]]; then
  echo "Phase 2B-Core replay FAIL: unsupported PostgreSQL major." >&2
  exit 1
fi
if [[ ! -d "${repo_root}/neokai/supabase/migrations" ]] \
  || [[ ! -f "${repo_root}/tests/phase2b/supabase_test_roles.sql" ]] \
  || [[ ! -f "${repo_root}/tests/phase2b/core_acceptance.sql" ]] \
  || [[ ! -f "${repo_root}/scripts/phase2b_core_schema_fingerprint.sql" ]] \
  || [[ ! -f "${repo_root}/tests/phase2b/EXPECTED_SCHEMA_FINGERPRINT.txt" ]]; then
  echo "Phase 2B-Core replay FAIL: replay inputs are incomplete." >&2
  exit 1
fi

unset \
  DATABASE_URL \
  SUPABASE_DB_URL \
  PGHOST \
  PGHOSTADDR \
  PGPORT \
  PGUSER \
  PGPASSWORD \
  PGDATABASE \
  PGSERVICE \
  PGSERVICEFILE \
  PGOPTIONS \
  PGCTLTIMEOUT

for command_name in initdb pg_ctl createdb psql id mktemp mkdir rm tail tr; do
  if ! command -v "${command_name}" >/dev/null 2>&1; then
    echo "Phase 2B-Core replay NOT_VERIFIED: required tool unavailable." >&2
    exit 2
  fi
done
if [[ "${EUID}" -eq 0 ]]; then
  echo "Phase 2B-Core replay NOT_VERIFIED: unprivileged user required." >&2
  exit 2
fi
if ! local_user="$(id -un 2>/dev/null)"; then
  echo "Phase 2B-Core replay NOT_VERIFIED: local user unavailable." >&2
  exit 2
fi

shopt -s nullglob
active_migrations=("${repo_root}"/neokai/supabase/migrations/*.sql)
active_seeds=("${repo_root}"/neokai/supabase/seed*.sql)
if [[ "${#active_migrations[@]}" -ne 1 ]]; then
  echo "Phase 2B-Core replay FAIL: expected one active migration." >&2
  exit 1
fi
if [[ "${#active_seeds[@]}" -ne 0 ]]; then
  echo "Phase 2B-Core replay FAIL: active seeds are forbidden." >&2
  exit 1
fi
if [[ "$(basename "${active_migrations[0]}")" \
  != "20260821130000_phase2b_core.sql" ]]; then
  echo "Phase 2B-Core replay FAIL: migration path is not authorized." >&2
  exit 1
fi

expected_fingerprint="$(
  tr -d '[:space:]' \
    <"${repo_root}/tests/phase2b/EXPECTED_SCHEMA_FINGERPRINT.txt"
)"
if [[ ! "${expected_fingerprint}" =~ ^[0-9a-f]{64}$ ]]; then
  echo "Phase 2B-Core replay FAIL: expected fingerprint is not anchored." >&2
  exit 1
fi

temp_root=""
pgdata=""
socket_dir=""
server_log=""
sql_log=""
server_may_be_running=0

report_sql_failure() {
  if [[ -n "${sql_log}" && -s "${sql_log}" ]]; then
    echo "Phase 2B-Core replay diagnostic from isolated PostgreSQL:" >&2
    tail -n 20 "${sql_log}" >&2
  fi
}

cleanup() {
  local cleanup_failed=0
  local shutdown_confirmed=1
  local status_result=0
  if [[ "${server_may_be_running}" -eq 1 && -n "${pgdata}" ]]; then
    if ! pg_ctl \
      -D "${pgdata}" \
      -m immediate \
      -w \
      -t 60 \
      stop >/dev/null 2>&1; then
      if pg_ctl -D "${pgdata}" status >/dev/null 2>&1; then
        cleanup_failed=1
        shutdown_confirmed=0
      else
        status_result=$?
        if [[ "${status_result}" -ne 3 ]]; then
          cleanup_failed=1
          shutdown_confirmed=0
        fi
      fi
    fi
  fi
  if [[ "${shutdown_confirmed}" -eq 1 ]] \
    && [[ -n "${temp_root}" && -d "${temp_root}" ]]; then
    if ! rm -rf -- "${temp_root}"; then
      cleanup_failed=1
    fi
  fi
  return "${cleanup_failed}"
}

on_exit() {
  local status=$?
  trap - EXIT INT TERM
  if ! cleanup; then
    echo "Phase 2B-Core replay FAIL: cleanup failed." >&2
    if [[ "${status}" -eq 0 ]]; then
      status=1
    fi
  fi
  exit "${status}"
}

on_signal() {
  local status="$1"
  trap - EXIT INT TERM
  cleanup || echo "Phase 2B-Core replay FAIL: signal cleanup failed." >&2
  exit "${status}"
}

trap on_exit EXIT
trap 'on_signal 130' INT
trap 'on_signal 143' TERM

if ! temp_root="$(mktemp -d /tmp/phase2b-core-replay.XXXXXXXXXX)"; then
  echo "Phase 2B-Core replay NOT_VERIFIED: temp directory unavailable." >&2
  exit 2
fi
pgdata="${temp_root}/data"
socket_dir="${temp_root}/socket"
server_log="${temp_root}/postgres.log"
sql_log="${temp_root}/sql.log"
mkdir -p "${socket_dir}"

if ! initdb \
  -D "${pgdata}" \
  --no-sync \
  --auth-local=trust \
  --auth-host=reject \
  >"${sql_log}" 2>&1; then
  echo "Phase 2B-Core replay NOT_VERIFIED: initdb failed." >&2
  exit 2
fi

server_may_be_running=1
if ! pg_ctl \
  -D "${pgdata}" \
  -l "${server_log}" \
  -o "-c listen_addresses='' -c unix_socket_directories='${socket_dir}' -c fsync=off -c synchronous_commit=off -c full_page_writes=off" \
  -w \
  -t 60 \
  start >"${sql_log}" 2>&1; then
  echo "Phase 2B-Core replay NOT_VERIFIED: local PostgreSQL startup failed." >&2
  exit 2
fi

pg_args=(-h "${socket_dir}" -p 5432 -U "${local_user}")
if ! createdb "${pg_args[@]}" neokai_acceptance >"${sql_log}" 2>&1; then
  echo "Phase 2B-Core replay NOT_VERIFIED: database creation failed." >&2
  exit 2
fi

query_scalar() {
  psql \
    -X \
    "${pg_args[@]}" \
    -d neokai_acceptance \
    -Atqc "$1" \
    2>>"${sql_log}"
}

if ! actual_major="$(
  query_scalar "select current_setting('server_version_num')::int / 10000"
)"; then
  echo "Phase 2B-Core replay NOT_VERIFIED: version query failed." >&2
  exit 2
fi
if [[ "${actual_major}" != "${expected_major}" ]]; then
  echo "Phase 2B-Core replay FAIL: PostgreSQL major mismatch." >&2
  exit 1
fi

if ! available_extension_count="$(
  query_scalar \
    "select count(*) from pg_catalog.pg_available_extensions where name in ('pgcrypto', 'btree_gist')"
)"; then
  echo "Phase 2B-Core replay NOT_VERIFIED: extension query failed." >&2
  exit 2
fi
if [[ "${available_extension_count}" != "2" ]]; then
  echo "Phase 2B-Core replay NOT_VERIFIED: required extensions unavailable." >&2
  exit 2
fi

if ! psql \
  -X \
  "${pg_args[@]}" \
  -d neokai_acceptance \
  -v ON_ERROR_STOP=1 \
  -f "${active_migrations[0]}" \
  >"${sql_log}" 2>&1; then
  report_sql_failure
  echo "Phase 2B-Core replay FAIL: active migration failed." >&2
  exit 1
fi

if ! psql \
  -X \
  "${pg_args[@]}" \
  -d neokai_acceptance \
  -v ON_ERROR_STOP=1 \
  -f "${repo_root}/tests/phase2b/supabase_test_roles.sql" \
  >"${sql_log}" 2>&1; then
  echo "Phase 2B-Core replay NOT_VERIFIED: test role setup failed." >&2
  exit 2
fi

if ! fingerprint_one="$(
  psql \
    -X \
    "${pg_args[@]}" \
    -d neokai_acceptance \
    -Atq \
    -v ON_ERROR_STOP=1 \
    -f "${repo_root}/scripts/phase2b_core_schema_fingerprint.sql" \
    2>>"${sql_log}"
)"; then
  echo "Phase 2B-Core replay FAIL: schema fingerprint failed." >&2
  exit 1
fi
if ! fingerprint_two="$(
  psql \
    -X \
    "${pg_args[@]}" \
    -d neokai_acceptance \
    -Atq \
    -v ON_ERROR_STOP=1 \
    -f "${repo_root}/scripts/phase2b_core_schema_fingerprint.sql" \
    2>>"${sql_log}"
)"; then
  echo "Phase 2B-Core replay FAIL: repeat fingerprint failed." >&2
  exit 1
fi
if [[ "${fingerprint_one}" != "${fingerprint_two}" ]] \
  || [[ "${fingerprint_one}" != "${expected_fingerprint}" ]]; then
  echo "Phase 2B-Core replay FAIL: schema fingerprint drift: expected=${expected_fingerprint} actual=${fingerprint_one} repeat=${fingerprint_two}." >&2
  exit 1
fi

if ! psql \
  -X \
  "${pg_args[@]}" \
  -d neokai_acceptance \
  -v ON_ERROR_STOP=1 \
  -f "${repo_root}/tests/phase2b/core_acceptance.sql" \
  >"${sql_log}" 2>&1; then
  report_sql_failure
  echo "Phase 2B-Core replay FAIL: acceptance contract failed." >&2
  exit 1
fi

echo "Phase 2B-Core replay PASS: postgres=${actual_major} migrations=1 seeds=0 fingerprint=${fingerprint_one}"

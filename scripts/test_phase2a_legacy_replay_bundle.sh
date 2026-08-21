#!/usr/bin/env bash
set -euo pipefail
case "${-}" in
  *x*) set +x ;;
esac

if [[ "$#" -ne 2 ]]; then
  echo "Usage: $0 <bundle-directory> <postgres-major>" >&2
  exit 2
fi
bundle_root="$1"
expected_major="$2"
expected_checksums_sha256="29df0307bc18b5f1bbb37efe8ad2d1a4d4a51508ae58eaf34da65067a76555b3"
if [[ "${expected_major}" != "16" && "${expected_major}" != "17" ]]; then
  echo "Phase 2A bundle replay FAIL: unsupported PostgreSQL major." >&2
  exit 1
fi
if [[ ! -d "${bundle_root}/migrations" ]] \
  || [[ ! -f "${bundle_root}/acceptance_roles.sql" ]] \
  || [[ ! -f "${bundle_root}/bundle.json" ]] \
  || [[ ! -f "${bundle_root}/checksums.sha256" ]]; then
  echo "Phase 2A bundle replay FAIL: bundle is incomplete." >&2
  exit 1
fi

unset \
  DATABASE_URL \
  SUPABASE_DB_URL \
  PGHOST \
  PGHOSTADDR \
  PGSERVICE \
  PGSERVICEFILE \
  PGCTLTIMEOUT

for command_name in initdb pg_ctl createdb psql id mktemp mkdir rm sha256sum awk grep; do
  if ! command -v "${command_name}" >/dev/null 2>&1; then
    echo "Phase 2A bundle replay NOT_VERIFIED: required tool unavailable." >&2
    exit 2
  fi
done
if [[ "${EUID}" -eq 0 ]]; then
  echo "Phase 2A bundle replay NOT_VERIFIED: unprivileged user required." >&2
  exit 2
fi
if ! local_user="$(id -un 2>/dev/null)"; then
  echo "Phase 2A bundle replay NOT_VERIFIED: local user unavailable." >&2
  exit 2
fi

actual_checksums_sha256="$(
  sha256sum "${bundle_root}/checksums.sha256" | awk '{print $1}'
)"
if [[ "${actual_checksums_sha256}" != "${expected_checksums_sha256}" ]]; then
  echo "Phase 2A bundle replay FAIL: bundle checksum contract changed." >&2
  exit 1
fi
if ! (
  cd "${bundle_root}"
  sha256sum --check checksums.sha256 >/dev/null 2>&1
); then
  echo "Phase 2A bundle replay FAIL: bundle content hash mismatch." >&2
  exit 1
fi
for metadata_token in \
  '"source_commit": "5a4a630043213b114be50d4153038799edaa9529"' \
  '"migration_count": 66' \
  '"seed_count": 0' \
  '"lineage_sha256": "33b8bb21d5b5aa2ad8aac2e64670067e0bb890554ffd7ade995b5d3dd0e2a2db"'; do
  if ! grep -Fq "${metadata_token}" "${bundle_root}/bundle.json"; then
    echo "Phase 2A bundle replay FAIL: bundle metadata mismatch." >&2
    exit 1
  fi
done

shopt -s nullglob
migration_files=("${bundle_root}"/migrations/*.sql)
seed_files=("${bundle_root}"/seed*.sql "${bundle_root}"/migrations/*seed*.sql)
if [[ "${#migration_files[@]}" -ne 66 ]]; then
  echo "Phase 2A bundle replay FAIL: expected 66 migrations." >&2
  exit 1
fi
if [[ "${#seed_files[@]}" -ne 0 ]]; then
  echo "Phase 2A bundle replay FAIL: seed file entered replay bundle." >&2
  exit 1
fi

temp_root=""
pgdata=""
socket_dir=""
server_log=""
sql_log=""
server_may_be_running=0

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
    echo "Phase 2A bundle replay FAIL: cleanup failed." >&2
    if [[ "${status}" -eq 0 ]]; then
      status=1
    fi
  fi
  exit "${status}"
}

on_signal() {
  local status="$1"
  trap - EXIT INT TERM
  cleanup || echo "Phase 2A bundle replay FAIL: signal cleanup failed." >&2
  exit "${status}"
}

trap on_exit EXIT
trap 'on_signal 130' INT
trap 'on_signal 143' TERM

if ! temp_root="$(mktemp -d /tmp/phase2a-ci-replay.XXXXXXXXXX)"; then
  echo "Phase 2A bundle replay NOT_VERIFIED: temp directory unavailable." >&2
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
  echo "Phase 2A bundle replay NOT_VERIFIED: initdb failed." >&2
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
  echo "Phase 2A bundle replay NOT_VERIFIED: local PostgreSQL startup failed." >&2
  exit 2
fi

pg_args=(-h "${socket_dir}" -p 5432 -U "${local_user}")
if ! createdb "${pg_args[@]}" scaler_acceptance >"${sql_log}" 2>&1; then
  echo "Phase 2A bundle replay NOT_VERIFIED: database creation failed." >&2
  exit 2
fi

query_scalar() {
  psql \
    -X \
    "${pg_args[@]}" \
    -d scaler_acceptance \
    -Atqc "$1" \
    2>>"${sql_log}"
}

if ! actual_major="$(
  query_scalar "select current_setting('server_version_num')::int / 10000"
)"; then
  echo "Phase 2A bundle replay NOT_VERIFIED: version query failed." >&2
  exit 2
fi
if [[ "${actual_major}" != "${expected_major}" ]]; then
  echo "Phase 2A bundle replay FAIL: PostgreSQL major mismatch." >&2
  exit 1
fi

if ! available_extension_count="$(
  query_scalar \
    "select count(*) from pg_catalog.pg_available_extensions where name in ('pgcrypto', 'btree_gist')"
)"; then
  echo "Phase 2A bundle replay NOT_VERIFIED: extension query failed." >&2
  exit 2
fi
if [[ "${available_extension_count}" != "2" ]]; then
  echo "Phase 2A bundle replay NOT_VERIFIED: required extensions unavailable." >&2
  exit 2
fi

if ! psql \
  -X \
  "${pg_args[@]}" \
  -d scaler_acceptance \
  -v ON_ERROR_STOP=1 \
  -f "${bundle_root}/acceptance_roles.sql" \
  >"${sql_log}" 2>&1; then
  echo "Phase 2A bundle replay NOT_VERIFIED: compatibility prelude failed." >&2
  exit 2
fi

ordinal=0
for migration_path in "${migration_files[@]}"; do
  ordinal=$((ordinal + 1))
  if ! psql \
    -X \
    "${pg_args[@]}" \
    -d scaler_acceptance \
    -v ON_ERROR_STOP=1 \
    -f "${migration_path}" \
    >"${sql_log}" 2>&1; then
    echo "Phase 2A bundle replay FAIL: migration ordinal ${ordinal} failed." >&2
    exit 1
  fi
done

if ! database_name="$(query_scalar "select current_database()")" \
  || ! role_count="$(
    query_scalar \
      "select count(*) from pg_catalog.pg_roles where rolname in ('anon', 'authenticated', 'service_role')"
  )" \
  || ! extension_count="$(
    query_scalar \
      "select count(*) from pg_catalog.pg_extension where extname in ('pgcrypto', 'btree_gist')"
  )" \
  || ! schema_exists="$(
    query_scalar "select (to_regnamespace('scaler') is not null)::int"
  )"; then
  echo "Phase 2A bundle replay FAIL: invariant query failed." >&2
  exit 1
fi

if [[ "${database_name}" != "scaler_acceptance" ]] \
  || [[ "${role_count}" != "3" ]] \
  || [[ "${extension_count}" != "2" ]] \
  || [[ "${schema_exists}" != "1" ]]; then
  echo "Phase 2A bundle replay FAIL: replay invariants failed." >&2
  exit 1
fi

echo "Phase 2A bundle replay PASS: postgres=${actual_major} migrations=${ordinal} seeds=0"

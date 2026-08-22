#!/usr/bin/env bash
set -euo pipefail
case "${-}" in
  *x*) set +x ;;
esac

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
pinned_commit="5a4a630043213b114be50d4153038799edaa9529"
manifest="${repo_root}/docs/dev-scaler/phase-2a/LEGACY_MIGRATION_LINEAGE.json"

for variable_name in \
  DATABASE_URL \
  SUPABASE_DB_URL \
  PGHOST \
  PGHOSTADDR \
  PGSERVICE \
  PGSERVICEFILE; do
  if [[ -n "${!variable_name:-}" ]]; then
    echo "Legacy replay REFUSED: external database routing environment is set." >&2
    exit 1
  fi
done
unset DATABASE_URL SUPABASE_DB_URL PGHOST PGHOSTADDR PGSERVICE PGSERVICEFILE
unset PGCTLTIMEOUT

for required_command in python3 git pg_config id mktemp mkdir rm; do
  if ! command -v "${required_command}" >/dev/null 2>&1; then
    echo "Legacy replay NOT_VERIFIED: required local tooling is unavailable." >&2
    exit 2
  fi
done
if ! python3 -c "import tomllib" >/dev/null 2>&1; then
  echo "Legacy replay NOT_VERIFIED: required Python capability is unavailable." >&2
  exit 2
fi

if [[ "${EUID}" -eq 0 ]]; then
  echo "Legacy replay NOT_VERIFIED: initdb must run as an unprivileged user." >&2
  exit 2
fi
if ! local_user="$(id -un 2>/dev/null)"; then
  echo "Legacy replay NOT_VERIFIED: local PostgreSQL user discovery failed." >&2
  exit 2
fi

if ! git -C "${repo_root}" cat-file -e "${pinned_commit}^{commit}" 2>/dev/null \
  || ! git -C "${repo_root}" \
    cat-file -e "${pinned_commit}:tests/acceptance_roles.sql" 2>/dev/null; then
  echo "Legacy replay NOT_VERIFIED: pinned Git objects are unavailable." >&2
  exit 2
fi

if ! python3 \
  "${repo_root}/scripts/check_phase2a_legacy_isolation.py" >/dev/null; then
  echo "Legacy replay FAIL: Phase 2A isolation contract is invalid." >&2
  exit 1
fi

if ! pg_bindir="$(pg_config --bindir 2>/dev/null)"; then
  echo "Legacy replay NOT_VERIFIED: PostgreSQL tool discovery failed." >&2
  exit 2
fi
for command_name in initdb pg_ctl createdb psql; do
  if [[ -z "${pg_bindir}" || ! -x "${pg_bindir}/${command_name}" ]]; then
    echo "Legacy replay NOT_VERIFIED: disposable PostgreSQL tools are unavailable." >&2
    exit 2
  fi
done

temp_root=""
pgdata=""
socket_dir=""
server_log=""
sql_log=""
server_started=0

cleanup() {
  local cleanup_failed=0
  local shutdown_confirmed=1
  if [[ "${server_started}" -eq 1 && -n "${pgdata}" ]]; then
    if ! "${pg_bindir}/pg_ctl" \
      -D "${pgdata}" \
      -m immediate \
      -w \
      -t 60 \
      stop >/dev/null 2>&1; then
      cleanup_failed=1
      shutdown_confirmed=0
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
    echo "Legacy replay FAIL: disposable PostgreSQL cleanup failed." >&2
    if [[ "${status}" -eq 0 ]]; then
      status=1
    fi
  fi
  exit "${status}"
}

on_signal() {
  local status="$1"
  trap - EXIT INT TERM
  if ! cleanup; then
    echo "Legacy replay FAIL: cleanup after signal failed." >&2
  fi
  exit "${status}"
}

trap on_exit EXIT
trap 'on_signal 130' INT
trap 'on_signal 143' TERM

if ! temp_root="$(mktemp -d /tmp/phase2a-replay.XXXXXXXXXX)"; then
  echo "Legacy replay NOT_VERIFIED: disposable directory creation failed." >&2
  exit 2
fi
pgdata="${temp_root}/data"
socket_dir="${temp_root}/socket"
server_log="${temp_root}/postgres.log"
sql_log="${temp_root}/sql.log"

if ! mkdir -p "${socket_dir}"; then
  echo "Legacy replay NOT_VERIFIED: disposable socket directory failed." >&2
  exit 2
fi
if ! "${pg_bindir}/initdb" \
  -D "${pgdata}" \
  --no-sync \
  --auth-local=trust \
  --auth-host=reject \
  >"${sql_log}" 2>&1; then
  echo "Legacy replay NOT_VERIFIED: disposable PostgreSQL initialization failed." >&2
  exit 2
fi

server_started=1
if ! "${pg_bindir}/pg_ctl" \
  -D "${pgdata}" \
  -l "${server_log}" \
  -o "-c listen_addresses='' -c unix_socket_directories='${socket_dir}' -c fsync=off -c synchronous_commit=off -c full_page_writes=off" \
  -w \
  -t 60 \
  start >"${sql_log}" 2>&1; then
  echo "Legacy replay NOT_VERIFIED: disposable PostgreSQL startup failed." >&2
  exit 2
fi

pg_args=(-h "${socket_dir}" -p 5432 -U "${local_user}")
if ! "${pg_bindir}/createdb" \
  "${pg_args[@]}" \
  scaler_acceptance >"${sql_log}" 2>&1; then
  echo "Legacy replay NOT_VERIFIED: disposable database creation failed." >&2
  exit 2
fi

if ! available_extension_count="$(
  "${pg_bindir}/psql" \
    -X \
    "${pg_args[@]}" \
    -d scaler_acceptance \
    -Atqc \
    "select count(*) from pg_catalog.pg_available_extensions where name in ('pgcrypto', 'btree_gist')" \
    2>>"${sql_log}"
)"; then
  echo "Legacy replay NOT_VERIFIED: extension discovery failed." >&2
  exit 2
fi
if [[ "${available_extension_count}" != "2" ]]; then
  echo "Legacy replay NOT_VERIFIED: required local extensions are unavailable." >&2
  exit 2
fi

if ! git -C "${repo_root}" show \
  "${pinned_commit}:tests/acceptance_roles.sql" \
  >"${temp_root}/acceptance_roles.sql" 2>>"${sql_log}"; then
  echo "Legacy replay NOT_VERIFIED: compatibility prelude extraction failed." >&2
  exit 2
fi
if ! "${pg_bindir}/psql" \
  -X \
  "${pg_args[@]}" \
  -d scaler_acceptance \
  -v ON_ERROR_STOP=1 \
  -f "${temp_root}/acceptance_roles.sql" \
  >"${sql_log}" 2>&1; then
  echo "Legacy replay NOT_VERIFIED: compatibility prelude failed." >&2
  exit 2
fi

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
  if ! git -C "${repo_root}" show \
    "${pinned_commit}:${migration_path}" \
    >"${extracted}" 2>>"${sql_log}"; then
    echo "Legacy replay FAIL: pinned migration extraction failed." >&2
    exit 1
  fi
  if ! "${pg_bindir}/psql" \
    -X \
    "${pg_args[@]}" \
    -d scaler_acceptance \
    -v ON_ERROR_STOP=1 \
    -f "${extracted}" \
    >"${sql_log}" 2>&1; then
    echo "Legacy replay FAIL: migration ordinal ${ordinal} did not apply." >&2
    exit 1
  fi
done

query_scalar() {
  "${pg_bindir}/psql" \
    -X \
    "${pg_args[@]}" \
    -d scaler_acceptance \
    -Atqc "$1" \
    2>>"${sql_log}"
}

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
  echo "Legacy replay FAIL: post-replay verification query failed." >&2
  exit 1
fi

if [[ "${database_name}" != "scaler_acceptance" ]] \
  || [[ "${role_count}" != "3" ]] \
  || [[ "${extension_count}" != "2" ]] \
  || [[ "${schema_exists}" != "1" ]]; then
  echo "Legacy replay FAIL: post-replay invariants were not satisfied." >&2
  exit 1
fi

echo "Legacy replay PASS: backend=ephemeral-initdb migrations=${#migration_paths[@]} seeds=0"

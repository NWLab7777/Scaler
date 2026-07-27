#!/usr/bin/env bash
set -euo pipefail

ops_script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ops_repo_root="$(cd "${ops_script_dir}/../.." && pwd)"

ops_now() {
  date -u +%Y-%m-%dT%H:%M:%SZ
}

ops_die() {
  printf '%s ERROR %s\n' "$(ops_now)" "$*" >&2
  exit 1
}

ops_require_command() {
  command -v "$1" >/dev/null 2>&1 || ops_die "required command is missing: $1"
}

ops_require_var() {
  local name="$1"
  [[ -n "${!name:-}" ]] || ops_die "required configuration is missing: ${name}"
}

ops_load_config() {
  local default_path="${HOME}/Library/Application Support/Scaler/config.env"
  SCALER_CONFIG_PATH="${SCALER_CONFIG_PATH:-${default_path}}"
  [[ -f "${SCALER_CONFIG_PATH}" ]] || ops_die "configuration file not found: ${SCALER_CONFIG_PATH}"
  local permissions
  permissions="$(stat -f '%Lp' "${SCALER_CONFIG_PATH}")"
  [[ "${permissions}" == "600" ]] || ops_die "configuration must have mode 600: ${SCALER_CONFIG_PATH}"
  set -a
  source "${SCALER_CONFIG_PATH}"
  set +a
  for name in \
    SCALER_REPO_DIR SCALER_EXPECTED_BRANCH SCALER_EXPECTED_SHA \
    SCALER_PROJECT_REF SCALER_SUPABASE_URL SCALER_DB_HOST SCALER_DB_PORT \
    SCALER_DB_NAME SCALER_DB_USER SCALER_DB_PASSWORD_KEYCHAIN_SERVICE \
    SCALER_KEYCHAIN_ACCOUNT SCALER_STORAGE_BUCKET SCALER_STATE_ROOT; do
    ops_require_var "${name}"
  done
  [[ "${SCALER_REPO_DIR}" == "${ops_repo_root}" ]] || \
    ops_die "SCALER_REPO_DIR does not match this checkout"
  [[ "${SCALER_SUPABASE_URL}" == "https://${SCALER_PROJECT_REF}.supabase.co" ]] || \
    ops_die "Supabase URL and project ref do not match"
  [[ "${SCALER_EXPECTED_SHA}" =~ ^[0-9a-f]{40}$ ]] || \
    ops_die "SCALER_EXPECTED_SHA must be a full Git SHA"
  [[ "${SCALER_OPERATOR_ACTOR_ID:-}" =~ ^[0-9a-f-]{36}$ ]] || \
    ops_die "SCALER_OPERATOR_ACTOR_ID must be a UUID"
  [[ "${SCALER_BACKUP_SCHEDULE_HOURS:-12}" =~ ^[0-9]+$ ]] || \
    ops_die "SCALER_BACKUP_SCHEDULE_HOURS must be an integer"
  [[ "${SCALER_BACKUP_MAX_AGE_HOURS:-13}" =~ ^[0-9]+$ ]] || \
    ops_die "SCALER_BACKUP_MAX_AGE_HOURS must be an integer"
  [[ "${SCALER_MIN_FREE_DISK_PERCENT:-20}" =~ ^[0-9]+$ ]] || \
    ops_die "SCALER_MIN_FREE_DISK_PERCENT must be an integer"
  umask 077
  mkdir -p \
    "${SCALER_STATE_ROOT}/backups" \
    "${SCALER_STATE_ROOT}/dreaming" \
    "${SCALER_STATE_ROOT}/recovery" \
    "${SCALER_STATE_ROOT}/status" \
    "${SCALER_STATE_ROOT}/logs"
}

ops_sha256() {
  shasum -a 256 "$1" | awk '{print $1}'
}

ops_keychain_secret() {
  local service="$1"
  [[ -n "${service}" ]] || ops_die "Keychain service name is empty"
  security find-generic-password \
    -a "${SCALER_KEYCHAIN_ACCOUNT}" \
    -s "${service}" \
    -w
}

ops_load_db_password() {
  SCALER_DB_PASSWORD_VALUE="$(
    ops_keychain_secret "${SCALER_DB_PASSWORD_KEYCHAIN_SERVICE}"
  )"
  [[ -n "${SCALER_DB_PASSWORD_VALUE}" ]] || ops_die "database password is empty"
}

ops_psql() {
  PGPASSWORD="${SCALER_DB_PASSWORD_VALUE}" \
  PGSSLMODE=require \
    psql -X -v ON_ERROR_STOP=1 \
      -h "${SCALER_DB_HOST}" \
      -p "${SCALER_DB_PORT}" \
      -U "${SCALER_DB_USER}" \
      -d "${SCALER_DB_NAME}" \
      "$@"
}

ops_load_rclone_secret() {
  ops_require_var SCALER_RCLONE_CONFIG
  [[ -f "${SCALER_RCLONE_CONFIG}" ]] || \
    ops_die "rclone configuration not found: ${SCALER_RCLONE_CONFIG}"
  if [[ -n "${SCALER_RCLONE_CONFIG_PASSWORD_KEYCHAIN_SERVICE:-}" ]]; then
    RCLONE_CONFIG_PASS="$(
      ops_keychain_secret "${SCALER_RCLONE_CONFIG_PASSWORD_KEYCHAIN_SERVICE}"
    )"
    export RCLONE_CONFIG_PASS
  fi
}

ops_rclone() {
  rclone --config "${SCALER_RCLONE_CONFIG}" "$@"
}

ops_write_json() {
  local target="$1"
  local payload="$2"
  local temp
  mkdir -p "$(dirname "${target}")"
  temp="$(mktemp "${target}.tmp.XXXXXX")"
  printf '%s\n' "${payload}" > "${temp}"
  mv "${temp}" "${target}"
}

ops_new_run_id() {
  ops_require_command uuidgen
  uuidgen | tr '[:upper:]' '[:lower:]'
}

ops_validate_run_id() {
  [[ "$1" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$ ]] || \
    ops_die "invalid run id: $1"
}

ops_remote_path() {
  local run_id="$1"
  printf '%s/%s\n' "${SCALER_OFFSITE_REMOTE%/}" "${run_id}"
}

ops_write_pending() {
  local target="$1"
  local component="$2"
  local reason="$3"
  local payload
  payload="$(jq -cn \
    --arg status pending \
    --arg component "${component}" \
    --arg reason "${reason}" \
    --arg observed_at "$(ops_now)" \
    --arg project_ref "${SCALER_PROJECT_REF}" \
    --arg git_sha "$(git -C "${ops_repo_root}" rev-parse HEAD)" \
    '{status:$status,component:$component,reason:$reason,observed_at:$observed_at,project_ref:$project_ref,git_sha:$git_sha,evidence_created:false}')"
  ops_write_json "${target}" "${payload}"
  printf '%s\n' "${payload}"
}

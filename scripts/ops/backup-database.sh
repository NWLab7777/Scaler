#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${script_dir}/common.sh"

ops_load_config
for command_name in age jq openssl pg_dump psql rclone security shasum tar; do
  ops_require_command "${command_name}"
done
"${script_dir}/preflight.sh" backup >/dev/null
ops_load_db_password
ops_load_rclone_secret
ops_require_var SCALER_AGE_RECIPIENT
ops_require_var SCALER_OFFSITE_REMOTE

run_id="${SCALER_BACKUP_RUN_ID:-$(ops_new_run_id)}"
ops_validate_run_id "${run_id}"
run_dir="${SCALER_STATE_ROOT}/backups/${run_id}"
mkdir -p "${run_dir}"
[[ ! -e "${run_dir}/database.json" ]] || ops_die "database backup already exists"

temporary="$(mktemp -d "${SCALER_STATE_ROOT}/backups/.database.XXXXXX")"
cleanup() {
  rm -rf "${temporary}"
}
trap cleanup EXIT

started_at="$(ops_now)"
database_dump="${temporary}/database.dump"
PGPASSWORD="${SCALER_DB_PASSWORD_VALUE}" \
PGSSLMODE=require \
  pg_dump \
    -h "${SCALER_DB_HOST}" \
    -p "${SCALER_DB_PORT}" \
    -U "${SCALER_DB_USER}" \
    -d "${SCALER_DB_NAME}" \
    --format=custom \
    --no-owner \
    --no-privileges \
    --schema=scaler \
    --schema=public \
    --file="${database_dump}"

ops_psql -At -c "
select coalesce(
  jsonb_agg(auth_user_id::text order by auth_user_id::text),
  '[]'::jsonb
)
from (
  select distinct auth_user_id
  from scaler.actor_auth_bindings
  where auth_user_id is not null
) identity;
" > "${temporary}/auth-user-ids.json"

ledger_state="$(ops_psql -At -c "
select jsonb_build_object(
  'ledger_hash', scaler.canonical_ledger_hash(),
  'manifest_hash', scaler.canonical_manifest_hash(),
  'table_count', (
    select count(*)::int from pg_class relation
    join pg_namespace namespace on namespace.oid = relation.relnamespace
    where namespace.nspname = 'scaler' and relation.relkind = 'r'
  ),
  'rls_table_count', (
    select count(*)::int from pg_class relation
    join pg_namespace namespace on namespace.oid = relation.relnamespace
    where namespace.nspname = 'scaler' and relation.relkind = 'r'
      and relation.relrowsecurity
  ),
  'trigger_count', (
    select count(*)::int from pg_trigger trigger
    join pg_class relation on relation.oid = trigger.tgrelid
    join pg_namespace namespace on namespace.oid = relation.relnamespace
    where namespace.nspname = 'scaler' and not trigger.tgisinternal
  ),
  'auth_binding_count', (
    select count(*)::int from scaler.actor_auth_bindings
  )
);")"

tar -C "${temporary}" -cf "${temporary}/database.tar" \
  database.dump auth-user-ids.json
database_backup_hash="$(ops_sha256 "${temporary}/database.tar")"
age -r "${SCALER_AGE_RECIPIENT}" \
  -o "${run_dir}/database.tar.age" \
  "${temporary}/database.tar"
encrypted_hash="$(ops_sha256 "${run_dir}/database.tar.age")"
encrypted_byte_length="$(stat -f '%z' "${run_dir}/database.tar.age")"
remote_dir="$(ops_remote_path "${run_id}")"
ops_rclone copyto \
  "${run_dir}/database.tar.age" \
  "${remote_dir}/database.tar.age" \
  --immutable
completed_at="$(ops_now)"

preflight_state="$(cat "${SCALER_STATE_ROOT}/status/preflight-backup.json")"
payload="$(jq -cn \
  --arg status succeeded \
  --arg run_id "${run_id}" \
  --arg project_ref "${SCALER_PROJECT_REF}" \
  --arg started_at "${started_at}" \
  --arg completed_at "${completed_at}" \
  --arg recovery_point_at "${completed_at}" \
  --arg database_backup_hash "${database_backup_hash}" \
  --arg encrypted_hash "${encrypted_hash}" \
  --argjson encrypted_byte_length "${encrypted_byte_length}" \
  --arg encrypted_file "${run_dir}/database.tar.age" \
  --arg offsite_ref "${remote_dir}/database.tar.age" \
  --arg policy_id "$(jq -r '.remote.storage_backup_policy_id' <<<"${preflight_state}")" \
  --arg ledger_hash "$(jq -r '.ledger_hash' <<<"${ledger_state}")" \
  --arg manifest_hash "$(jq -r '.manifest_hash' <<<"${ledger_state}")" \
  --argjson table_count "$(jq -r '.table_count' <<<"${ledger_state}")" \
  --argjson rls_table_count "$(jq -r '.rls_table_count' <<<"${ledger_state}")" \
  --argjson trigger_count "$(jq -r '.trigger_count' <<<"${ledger_state}")" \
  --argjson auth_binding_count "$(jq -r '.auth_binding_count' <<<"${ledger_state}")" \
  '{status:$status,run_id:$run_id,project_ref:$project_ref,started_at:$started_at,completed_at:$completed_at,recovery_point_at:$recovery_point_at,storage_backup_policy_version_id:$policy_id,database_backup_hash:$database_backup_hash,encrypted_artifact_sha256:$encrypted_hash,encrypted_byte_length:$encrypted_byte_length,encrypted_file:$encrypted_file,encrypted_offsite_location_ref:$offsite_ref,ledger_hash:$ledger_hash,manifest_hash:$manifest_hash,table_count:$table_count,rls_table_count:$rls_table_count,trigger_count:$trigger_count,auth_binding_count:$auth_binding_count}')"
ops_write_json "${run_dir}/database.json" "${payload}"
printf '%s\n' "${payload}"

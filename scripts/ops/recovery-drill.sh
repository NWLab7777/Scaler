#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${script_dir}/common.sh"

ops_load_config
for command_name in age docker jq openssl python3 security shasum tar; do
  ops_require_command "${command_name}"
done
"${script_dir}/preflight.sh" recovery >/dev/null

backup_run_id="${1:-}"
[[ -n "${backup_run_id}" ]] || ops_die "backup run id is required"
ops_validate_run_id "${backup_run_id}"
"${script_dir}/verify-backup.sh" "${backup_run_id}" >/dev/null

backup_dir="${SCALER_STATE_ROOT}/backups/${backup_run_id}"
database_state="$(cat "${backup_dir}/database.json")"
storage_state="$(cat "${backup_dir}/storage.json")"
recovery_point_at="$(jq -r '.recovery_point_at' <<<"${database_state}")"
shopt -s nullglob
for prior in "${SCALER_STATE_ROOT}"/recovery/*/recovery-drill-candidate.json; do
  [[ "$(jq -r '.recovery_point_at' "${prior}")" != "${recovery_point_at}" ]] || \
    ops_die "a successful candidate already uses this recovery point"
done
shopt -u nullglob

ops_require_var SCALER_AGE_IDENTITY_KEYCHAIN_SERVICE
identity="$(ops_keychain_secret "${SCALER_AGE_IDENTITY_KEYCHAIN_SERVICE}")"
[[ -n "${identity}" ]] || ops_die "age identity is empty"
drill_id="$(ops_new_run_id)"
drill_dir="${SCALER_STATE_ROOT}/recovery/${drill_id}"
mkdir -p "${drill_dir}"
temporary="$(mktemp -d "${SCALER_STATE_ROOT}/recovery/.drill.XXXXXX")"
compose_file="${ops_repo_root}/ops/mac-studio/compose.yaml"
compose_project="scaler-recovery-${drill_id//[^a-zA-Z0-9]/}"
SCALER_RECOVERY_DB_PASSWORD="$(openssl rand -hex 24)"
export SCALER_RECOVERY_DB_PASSWORD
container_started=false
cleanup() {
  if [[ "${container_started}" == "true" ]]; then
    docker compose -p "${compose_project}" -f "${compose_file}" \
      --profile recovery down -v >/dev/null 2>&1 || true
  fi
  unset SCALER_RECOVERY_DB_PASSWORD
  rm -rf "${temporary}"
}
trap cleanup EXIT

printf '%s\n' "${identity}" > "${temporary}/age-identity.txt"
age -d -i "${temporary}/age-identity.txt" \
  -o "${temporary}/database.tar" "$(jq -r '.encrypted_file' <<<"${database_state}")"
age -d -i "${temporary}/age-identity.txt" \
  -o "${temporary}/storage.tar" "$(jq -r '.encrypted_file' <<<"${storage_state}")"
[[ "$(ops_sha256 "${temporary}/database.tar")" == \
  "$(jq -r '.database_backup_hash' <<<"${database_state}")" ]] || \
  ops_die "decrypted database artifact hash mismatch"
mkdir -p "${temporary}/database" "${temporary}/storage"
tar -C "${temporary}/database" -xf "${temporary}/database.tar"
tar -C "${temporary}/storage" -xf "${temporary}/storage.tar"
[[ "$(ops_sha256 "${temporary}/storage/storage-manifest.json")" == \
  "$(jq -r '.storage_manifest_hash' <<<"${storage_state}")" ]] || \
  ops_die "decrypted Storage manifest hash mismatch"

started_at="$(ops_now)"
started_epoch="$(date +%s)"
docker compose -p "${compose_project}" -f "${compose_file}" \
  --profile recovery up -d --wait
container_started=true

docker compose -p "${compose_project}" -f "${compose_file}" exec -T recovery-db \
  psql -X -v ON_ERROR_STOP=1 -U postgres -d scaler_recovery <<'SQL'
create role anon nologin;
create role authenticated nologin;
create role service_role nologin;
create schema extensions;
create extension pgcrypto with schema extensions;
create extension btree_gist with schema extensions;
create schema auth;
create table auth.users (id uuid primary key);
SQL

jq -r '.[]' "${temporary}/database/auth-user-ids.json" | while IFS= read -r auth_id; do
  [[ "${auth_id}" =~ ^[0-9a-f-]{36}$ ]] || ops_die "invalid backed-up auth user id"
  docker compose -p "${compose_project}" -f "${compose_file}" exec -T recovery-db \
    psql -X -v ON_ERROR_STOP=1 -U postgres -d scaler_recovery \
    -c "insert into auth.users (id) values ('${auth_id}'::uuid);" >/dev/null
done

docker compose -p "${compose_project}" -f "${compose_file}" \
  cp "${temporary}/database/database.dump" recovery-db:/tmp/database.dump >/dev/null
docker compose -p "${compose_project}" -f "${compose_file}" exec -T recovery-db \
  pg_restore --exit-on-error --no-owner --no-privileges \
    -U postgres -d scaler_recovery /tmp/database.dump

restored_state="$(docker compose -p "${compose_project}" -f "${compose_file}" \
  exec -T recovery-db psql -X -At -v ON_ERROR_STOP=1 -U postgres -d scaler_recovery -c "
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
  'auth_binding_count', (select count(*)::int from scaler.actor_auth_bindings),
  'missing_auth_users', (
    select count(*)::int from scaler.actor_auth_bindings binding
    left join auth.users auth_user on auth_user.id = binding.auth_user_id
    where binding.auth_user_id is not null and auth_user.id is null
  )
);")"

python3 "${script_dir}/build-storage-manifest.py" \
  "${temporary}/storage/objects" "${SCALER_STORAGE_BUCKET}" \
  > "${temporary}/restored-storage-manifest.json"
restored_storage_hash="$(ops_sha256 "${temporary}/restored-storage-manifest.json")"
restored_storage_count="$(jq -r '.object_count' "${temporary}/restored-storage-manifest.json")"
completed_at="$(ops_now)"
completed_epoch="$(date +%s)"
measured_rto_minutes="$(((completed_epoch - started_epoch + 59) / 60))"
measured_rpo_minutes="$(python3 -c 'from datetime import datetime; import sys; print(max(0, int((datetime.fromisoformat(sys.argv[2].replace("Z", "+00:00"))-datetime.fromisoformat(sys.argv[1].replace("Z", "+00:00"))).total_seconds() // 60)))' "${recovery_point_at}" "${started_at}")"
preflight_state="$(cat "${SCALER_STATE_ROOT}/status/preflight-recovery.json")"

schema_passed="$(jq -n \
  --argjson actual "$(jq -r '.table_count' <<<"${restored_state}")" \
  --argjson expected "$(jq -r '.table_count' <<<"${database_state}")" \
  '$actual == $expected')"
rls_passed="$(jq -n \
  --argjson actual "$(jq -r '.rls_table_count' <<<"${restored_state}")" \
  --argjson expected "$(jq -r '.rls_table_count' <<<"${database_state}")" \
  '$actual == $expected')"
trigger_passed="$(jq -n \
  --argjson actual "$(jq -r '.trigger_count' <<<"${restored_state}")" \
  --argjson expected "$(jq -r '.trigger_count' <<<"${database_state}")" \
  '$actual == $expected')"
auth_passed="$(jq -n \
  --argjson actual "$(jq -r '.auth_binding_count' <<<"${restored_state}")" \
  --argjson expected "$(jq -r '.auth_binding_count' <<<"${database_state}")" \
  --argjson missing "$(jq -r '.missing_auth_users' <<<"${restored_state}")" \
  '$actual == $expected and $missing == 0')"

success="$(jq -n \
  --arg expected_ledger "$(jq -r '.ledger_hash' <<<"${database_state}")" \
  --arg restored_ledger "$(jq -r '.ledger_hash' <<<"${restored_state}")" \
  --arg expected_manifest "$(jq -r '.manifest_hash' <<<"${database_state}")" \
  --arg restored_manifest "$(jq -r '.manifest_hash' <<<"${restored_state}")" \
  --arg expected_storage "$(jq -r '.storage_manifest_hash' <<<"${storage_state}")" \
  --arg restored_storage "${restored_storage_hash}" \
  --argjson expected_count "$(jq -r '.storage_object_count' <<<"${storage_state}")" \
  --argjson restored_count "${restored_storage_count}" \
  --argjson rpo "${measured_rpo_minutes}" \
  --argjson rto "${measured_rto_minutes}" \
  --argjson target_rpo "$(jq -r '.remote.target_rpo_minutes' <<<"${preflight_state}")" \
  --argjson target_rto "$(jq -r '.remote.target_rto_minutes' <<<"${preflight_state}")" \
  --argjson schema "${schema_passed}" \
  --argjson rls "${rls_passed}" \
  --argjson trigger "${trigger_passed}" \
  --argjson auth "${auth_passed}" \
  '$expected_ledger == $restored_ledger and $expected_manifest == $restored_manifest and $expected_storage == $restored_storage and $expected_count == $restored_count and $rpo <= $target_rpo and $rto <= $target_rto and $schema and $rls and $trigger and $auth')"

status_payload="$(jq -cn \
  --arg status "$([[ "${success}" == "true" ]] && printf succeeded || printf failed)" \
  --arg drill_id "${drill_id}" \
  --arg backup_run_id "${backup_run_id}" \
  --arg completed_at "${completed_at}" \
  --argjson checks "$(jq -n --argjson schema "${schema_passed}" --argjson rls "${rls_passed}" --argjson trigger "${trigger_passed}" --argjson auth "${auth_passed}" '{schema:$schema,rls:$rls,trigger:$trigger,auth:$auth}')" \
  '{status:$status,drill_id:$drill_id,source_backup_run_id:$backup_run_id,completed_at:$completed_at,checks:$checks,evidence_created:false}')"
ops_write_json "${drill_dir}/status.json" "${status_payload}"
[[ "${success}" == "true" ]] || ops_die "recovery drill did not satisfy every approved objective and hash check"

body="$(jq -cn \
  --arg evidence_type recovery_drill_run_candidate \
  --arg governance_status candidate \
  --argjson governance_eligible false \
  --arg drill_id "${drill_id}" \
  --arg policy_id "$(jq -r '.remote.recovery_objective_id' <<<"${preflight_state}")" \
  --arg environment_ref "${compose_project}" \
  --arg source_backup_ref "${backup_run_id}" \
  --arg recovery_point_at "${recovery_point_at}" \
  --arg started_at "${started_at}" \
  --arg completed_at "${completed_at}" \
  --arg expected_ledger "$(jq -r '.ledger_hash' <<<"${database_state}")" \
  --arg restored_ledger "$(jq -r '.ledger_hash' <<<"${restored_state}")" \
  --arg expected_manifest "$(jq -r '.manifest_hash' <<<"${database_state}")" \
  --arg restored_manifest "$(jq -r '.manifest_hash' <<<"${restored_state}")" \
  --arg expected_storage "$(jq -r '.storage_manifest_hash' <<<"${storage_state}")" \
  --arg restored_storage "${restored_storage_hash}" \
  --arg actor_id "${SCALER_OPERATOR_ACTOR_ID}" \
  --argjson rpo "${measured_rpo_minutes}" \
  --argjson rto "${measured_rto_minutes}" \
  --argjson object_count "${restored_storage_count}" \
  '{evidence_type:$evidence_type,governance_status:$governance_status,governance_eligible:$governance_eligible,recovery_drill_run_id:$drill_id,recovery_objective_version_id:$policy_id,isolated_environment_ref:$environment_ref,source_backup_ref:$source_backup_ref,recovery_point_at:$recovery_point_at,started_at:$started_at,completed_at:$completed_at,measured_rpo_minutes:$rpo,measured_rto_minutes:$rto,expected_ledger_hash:$expected_ledger,restored_ledger_hash:$restored_ledger,expected_manifest_hash:$expected_manifest,restored_manifest_hash:$restored_manifest,expected_storage_manifest_hash:$expected_storage,restored_storage_manifest_hash:$restored_storage,expected_storage_object_count:$object_count,restored_storage_object_count:$object_count,schema_validation_passed:true,rls_validation_passed:true,trigger_validation_passed:true,auth_validation_passed:true,status:"succeeded",initiated_by_actor_id:$actor_id,official_knowledge_changed:false}')"
body_path="${temporary}/evidence-body.json"
printf '%s\n' "${body}" > "${body_path}"
candidate="$(jq -cn \
  --argjson body "${body}" \
  --arg artifact_hash "$(ops_sha256 "${body_path}")" \
  '$body + {evidence_artifact_hash:$artifact_hash}')"
candidate_path="${drill_dir}/recovery-drill-candidate.json"
ops_write_json "${candidate_path}" "${candidate}"
ops_sha256 "${candidate_path}" > "${candidate_path}.sha256"
ops_write_json "${drill_dir}/status.json" "$(jq '.evidence_created = true' <<<"${status_payload}")"
printf '%s\n' "${candidate}"

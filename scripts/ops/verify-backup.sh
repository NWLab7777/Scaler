#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${script_dir}/common.sh"

ops_load_config
for command_name in jq rclone security shasum; do
  ops_require_command "${command_name}"
done
ops_load_rclone_secret
run_id="${1:-${SCALER_BACKUP_RUN_ID:-}}"
[[ -n "${run_id}" ]] || ops_die "backup run id is required"
ops_validate_run_id "${run_id}"
run_dir="${SCALER_STATE_ROOT}/backups/${run_id}"
database_metadata="${run_dir}/database.json"
storage_metadata="${run_dir}/storage.json"
[[ -f "${database_metadata}" ]] || ops_die "database metadata is missing"
[[ -f "${storage_metadata}" ]] || ops_die "Storage metadata is missing"

database_state="$(cat "${database_metadata}")"
storage_state="$(cat "${storage_metadata}")"
[[ "$(jq -r '.status' <<<"${database_state}")" == "succeeded" ]] || \
  ops_die "database backup did not succeed"
[[ "$(jq -r '.status' <<<"${storage_state}")" == "succeeded" ]] || \
  ops_die "Storage backup did not succeed"
[[ "$(jq -r '.run_id' <<<"${database_state}")" == "${run_id}" ]] || \
  ops_die "database run id mismatch"
[[ "$(jq -r '.run_id' <<<"${storage_state}")" == "${run_id}" ]] || \
  ops_die "Storage run id mismatch"

database_file="$(jq -r '.encrypted_file' <<<"${database_state}")"
storage_file="$(jq -r '.encrypted_file' <<<"${storage_state}")"
[[ "$(ops_sha256 "${database_file}")" == \
  "$(jq -r '.encrypted_artifact_sha256' <<<"${database_state}")" ]] || \
  ops_die "encrypted database artifact hash mismatch"
[[ "$(ops_sha256 "${storage_file}")" == \
  "$(jq -r '.encrypted_artifact_sha256' <<<"${storage_state}")" ]] || \
  ops_die "encrypted Storage artifact hash mismatch"

remote_dir="$(ops_remote_path "${run_id}")"
remote_state="$(ops_rclone size "${remote_dir}" --json)"
[[ "$(jq -r '.count' <<<"${remote_state}")" == "2" ]] || \
  ops_die "off-site backup must contain exactly two encrypted artifacts"
expected_remote_bytes="$(jq -n \
  --argjson database "$(jq -r '.encrypted_byte_length' <<<"${database_state}")" \
  --argjson storage "$(jq -r '.encrypted_byte_length' <<<"${storage_state}")" \
  '$database + $storage')"
[[ "$(jq -r '.bytes' <<<"${remote_state}")" == "${expected_remote_bytes}" ]] || \
  ops_die "off-site backup byte count mismatch"
remote_database_hash="$(ops_rclone cat "${remote_dir}/database.tar.age" | shasum -a 256 | awk '{print $1}')"
remote_storage_hash="$(ops_rclone cat "${remote_dir}/storage.tar.age" | shasum -a 256 | awk '{print $1}')"
[[ "${remote_database_hash}" == "$(jq -r '.encrypted_artifact_sha256' <<<"${database_state}")" ]] || \
  ops_die "off-site database artifact hash mismatch"
[[ "${remote_storage_hash}" == "$(jq -r '.encrypted_artifact_sha256' <<<"${storage_state}")" ]] || \
  ops_die "off-site Storage artifact hash mismatch"

candidate="$(jq -cn \
  --arg evidence_type storage_backup_run_candidate \
  --arg governance_status candidate \
  --argjson governance_eligible false \
  --arg run_id "${run_id}" \
  --arg project_ref "${SCALER_PROJECT_REF}" \
  --arg policy_id "$(jq -r '.storage_backup_policy_version_id' <<<"${database_state}")" \
  --arg started_at "$(jq -r '.started_at' <<<"${database_state}")" \
  --arg completed_at "$(jq -r '.completed_at' <<<"${storage_state}")" \
  --arg database_backup_hash "$(jq -r '.database_backup_hash' <<<"${database_state}")" \
  --arg storage_manifest_hash "$(jq -r '.storage_manifest_hash' <<<"${storage_state}")" \
  --arg offsite_ref "${remote_dir}" \
  --arg offsite_database_hash "${remote_database_hash}" \
  --arg offsite_storage_hash "${remote_storage_hash}" \
  --arg actor_id "${SCALER_OPERATOR_ACTOR_ID}" \
  --argjson object_count "$(jq -r '.storage_object_count' <<<"${storage_state}")" \
  --argjson total_bytes "$(jq -r '.storage_total_bytes' <<<"${storage_state}")" \
  '{evidence_type:$evidence_type,governance_status:$governance_status,governance_eligible:$governance_eligible,run_id:$run_id,storage_backup_run_id:$run_id,project_ref:$project_ref,storage_backup_policy_version_id:$policy_id,started_at:$started_at,completed_at:$completed_at,status:"succeeded",database_backup_hash:$database_backup_hash,storage_manifest_hash:$storage_manifest_hash,storage_object_count:$object_count,storage_total_bytes:$total_bytes,encrypted_offsite_location_ref:$offsite_ref,offsite_database_artifact_sha256:$offsite_database_hash,offsite_storage_artifact_sha256:$offsite_storage_hash,initiated_by_actor_id:$actor_id,official_knowledge_changed:false}')"
candidate_path="${run_dir}/storage-backup-run-candidate.json"
ops_write_json "${candidate_path}" "${candidate}"
ops_sha256 "${candidate_path}" > "${candidate_path}.sha256"
ops_write_json "${SCALER_STATE_ROOT}/status/last-verified-backup.json" "${candidate}"
printf '%s\n' "${candidate}"

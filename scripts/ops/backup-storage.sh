#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${script_dir}/common.sh"

ops_load_config
for command_name in age jq openssl python3 rclone security shasum tar; do
  ops_require_command "${command_name}"
done
"${script_dir}/preflight.sh" backup >/dev/null
ops_load_rclone_secret
ops_require_var SCALER_AGE_RECIPIENT
ops_require_var SCALER_STORAGE_SOURCE_REMOTE
ops_require_var SCALER_OFFSITE_REMOTE

run_id="${SCALER_BACKUP_RUN_ID:-}"
[[ -n "${run_id}" ]] || ops_die "SCALER_BACKUP_RUN_ID is required"
ops_validate_run_id "${run_id}"
run_dir="${SCALER_STATE_ROOT}/backups/${run_id}"
[[ -f "${run_dir}/database.json" ]] || ops_die "database backup must finish first"
[[ ! -e "${run_dir}/storage.json" ]] || ops_die "Storage backup already exists"

temporary="$(mktemp -d "${SCALER_STATE_ROOT}/backups/.storage.XXXXXX")"
cleanup() {
  rm -rf "${temporary}"
}
trap cleanup EXIT

objects_dir="${temporary}/objects"
mkdir -p "${objects_dir}"
started_at="$(ops_now)"
ops_rclone copy \
  "${SCALER_STORAGE_SOURCE_REMOTE%/}" \
  "${objects_dir}" \
  --immutable \
  --create-empty-src-dirs \
  --checkers 8 \
  --transfers 4

python3 "${script_dir}/build-storage-manifest.py" \
  "${objects_dir}" \
  "${SCALER_STORAGE_BUCKET}" \
  > "${temporary}/storage-manifest.json"
storage_manifest_hash="$(ops_sha256 "${temporary}/storage-manifest.json")"
object_count="$(jq -r '.object_count' "${temporary}/storage-manifest.json")"
total_bytes="$(jq -r '.total_bytes' "${temporary}/storage-manifest.json")"
tar -C "${temporary}" -cf "${temporary}/storage.tar" \
  storage-manifest.json objects
age -r "${SCALER_AGE_RECIPIENT}" \
  -o "${run_dir}/storage.tar.age" \
  "${temporary}/storage.tar"
encrypted_hash="$(ops_sha256 "${run_dir}/storage.tar.age")"
encrypted_byte_length="$(stat -f '%z' "${run_dir}/storage.tar.age")"
remote_dir="$(ops_remote_path "${run_id}")"
ops_rclone copyto \
  "${run_dir}/storage.tar.age" \
  "${remote_dir}/storage.tar.age" \
  --immutable
completed_at="$(ops_now)"

payload="$(jq -cn \
  --arg status succeeded \
  --arg run_id "${run_id}" \
  --arg project_ref "${SCALER_PROJECT_REF}" \
  --arg started_at "${started_at}" \
  --arg completed_at "${completed_at}" \
  --arg storage_manifest_hash "${storage_manifest_hash}" \
  --arg encrypted_hash "${encrypted_hash}" \
  --argjson encrypted_byte_length "${encrypted_byte_length}" \
  --arg encrypted_file "${run_dir}/storage.tar.age" \
  --arg offsite_ref "${remote_dir}/storage.tar.age" \
  --argjson object_count "${object_count}" \
  --argjson total_bytes "${total_bytes}" \
  '{status:$status,run_id:$run_id,project_ref:$project_ref,started_at:$started_at,completed_at:$completed_at,storage_manifest_hash:$storage_manifest_hash,storage_object_count:$object_count,storage_total_bytes:$total_bytes,encrypted_artifact_sha256:$encrypted_hash,encrypted_byte_length:$encrypted_byte_length,encrypted_file:$encrypted_file,encrypted_offsite_location_ref:$offsite_ref}')"
ops_write_json "${run_dir}/storage.json" "${payload}"
printf '%s\n' "${payload}"

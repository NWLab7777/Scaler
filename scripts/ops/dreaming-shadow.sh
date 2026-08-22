#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${script_dir}/common.sh"

ops_load_config
for command_name in jq security shasum; do
  ops_require_command "${command_name}"
done
set +e
preflight_output="$("${script_dir}/preflight.sh" dreaming 2>&1)"
preflight_code=$?
set -e
if [[ "${preflight_code}" -eq 3 ]]; then
  reason="$(jq -r '.reason' "${SCALER_STATE_ROOT}/status/preflight-dreaming.json")"
  ops_write_pending "${SCALER_STATE_ROOT}/status/dreaming-shadow.json" \
    dreaming-shadow "${reason}"
  exit 0
fi
[[ "${preflight_code}" -eq 0 ]] || ops_die "Dreaming preflight failed: ${preflight_output}"

if [[ -z "${SCALER_DREAMING_EXECUTOR:-}" || -z "${SCALER_DREAMING_EXECUTOR_SHA256:-}" ]]; then
  ops_write_pending "${SCALER_STATE_ROOT}/status/dreaming-shadow.json" \
    dreaming-shadow approved_executor_not_configured
  exit 0
fi
ops_require_var SCALER_DREAMING_AGENT_ACTOR_ID
[[ "${SCALER_DREAMING_AGENT_ACTOR_ID}" =~ ^[0-9a-f-]{36}$ ]] || \
  ops_die "SCALER_DREAMING_AGENT_ACTOR_ID must be a UUID"
[[ -x "${SCALER_DREAMING_EXECUTOR}" ]] || ops_die "Dreaming executor is not executable"
[[ "$(ops_sha256 "${SCALER_DREAMING_EXECUTOR}")" == \
  "${SCALER_DREAMING_EXECUTOR_SHA256}" ]] || ops_die "Dreaming executor hash mismatch"

run_id="$(ops_new_run_id)"
run_dir="${SCALER_STATE_ROOT}/dreaming/${run_id}"
mkdir -p "${run_dir}"
preflight_state="$(cat "${SCALER_STATE_ROOT}/status/preflight-dreaming.json")"
input_path="${run_dir}/input.json"
output_path="${run_dir}/executor-output.json"
input_payload="$(jq -cn \
  --arg run_id "${run_id}" \
  --arg project_ref "${SCALER_PROJECT_REF}" \
  --arg git_sha "$(git -C "${ops_repo_root}" rev-parse HEAD)" \
  --arg policy_id "$(jq -r '.remote.dreaming_policy_id' <<<"${preflight_state}")" \
  --arg agent_actor_id "${SCALER_DREAMING_AGENT_ACTOR_ID}" \
  --arg started_at "$(ops_now)" \
  '{run_id:$run_id,dreaming_runtime_run_id:$run_id,project_ref:$project_ref,git_sha:$git_sha,dreaming_policy_version_id:$policy_id,initiated_by_actor_id:$agent_actor_id,stage:"shadow",knowledge_scope:"approved_current_read_only",official_writes_allowed:false,candidate_writes_allowed:false,critical_error_output:"proposal_only",started_at:$started_at}')"
ops_write_json "${input_path}" "${input_payload}"
"${SCALER_DREAMING_EXECUTOR}" "${input_path}" "${output_path}"
[[ -f "${output_path}" ]] || ops_die "Dreaming executor did not produce JSON output"
jq -e -f "${ops_repo_root}/ops/mac-studio/dreaming-shadow-output.jq" \
  "${output_path}" >/dev/null || ops_die "Dreaming output violates the shadow-only contract"

candidate="$(jq -cn \
  --arg evidence_type dreaming_shadow_run_candidate \
  --arg governance_status candidate \
  --argjson governance_eligible false \
  --arg run_id "${run_id}" \
  --arg project_ref "${SCALER_PROJECT_REF}" \
  --arg git_sha "$(git -C "${ops_repo_root}" rev-parse HEAD)" \
  --arg policy_id "$(jq -r '.remote.dreaming_policy_id' <<<"${preflight_state}")" \
  --arg agent_actor_id "${SCALER_DREAMING_AGENT_ACTOR_ID}" \
  --arg input_hash "$(ops_sha256 "${input_path}")" \
  --arg output_hash "$(ops_sha256 "${output_path}")" \
  --arg executor_hash "${SCALER_DREAMING_EXECUTOR_SHA256}" \
  --arg completed_at "$(ops_now)" \
  --arg started_at "$(jq -r '.started_at' "${input_path}")" \
  --argjson output "$(cat "${output_path}")" \
  '{evidence_type:$evidence_type,governance_status:$governance_status,governance_eligible:$governance_eligible,run_id:$run_id,dreaming_runtime_run_id:$run_id,project_ref:$project_ref,git_sha:$git_sha,dreaming_policy_version_id:$policy_id,initiated_by_actor_id:$agent_actor_id,stage:"shadow",execution_environment:"production",started_at:$started_at,completed_at:$completed_at,status:"succeeded",input_sha256:$input_hash,executor_sha256:$executor_hash,output_sha256:$output_hash,run_evidence_hash:$output_hash,official_knowledge_changed:false,candidate_writes:0,human_review_status:"pending",rollback_evidence_status:"pending",output:$output}')"
candidate_path="${run_dir}/dreaming-shadow-run-candidate.json"
ops_write_json "${candidate_path}" "${candidate}"
ops_sha256 "${candidate_path}" > "${candidate_path}.sha256"
ops_write_json "${SCALER_STATE_ROOT}/status/dreaming-shadow.json" "${candidate}"
printf '%s\n' "${candidate}"

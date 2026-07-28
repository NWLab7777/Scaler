#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${script_dir}/common.sh"

mode="${1:-base}"
case "${mode}" in
  base|backup|recovery|dreaming) ;;
  *) ops_die "unsupported preflight mode: ${mode}" ;;
esac

ops_load_config
for command_name in git jq docker psql security shasum; do
  ops_require_command "${command_name}"
done

current_branch="$(git -C "${ops_repo_root}" branch --show-current)"
current_sha="$(git -C "${ops_repo_root}" rev-parse HEAD)"
[[ "${current_branch}" == "${SCALER_EXPECTED_BRANCH}" ]] || \
  ops_die "unexpected Git branch: ${current_branch}"
[[ "${current_sha}" == "${SCALER_EXPECTED_SHA}" ]] || \
  ops_die "Git SHA does not match SCALER_EXPECTED_SHA"
[[ -z "$(git -C "${ops_repo_root}" status --porcelain)" ]] || \
  ops_die "Scaler checkout is not clean"
docker info >/dev/null
if [[ "${mode}" == "backup" ]]; then
  ops_require_command pg_dump
  [[ "$(pg_dump --version | awk '{print $3}' | cut -d. -f1)" == "17" ]] || \
    ops_die "pg_dump major version 17 is required"
fi

ops_load_db_password
dreaming_agent_id="${SCALER_DREAMING_AGENT_ACTOR_ID:-}"
dreaming_agent_sql="null::uuid"
if [[ -n "${dreaming_agent_id}" ]]; then
  [[ "${dreaming_agent_id}" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]] || \
    ops_die "SCALER_DREAMING_AGENT_ACTOR_ID must be a UUID"
  dreaming_agent_sql="'${dreaming_agent_id}'::uuid"
fi
remote_state="$(ops_psql -At -c "
select jsonb_build_object(
  'repair_migrations', (
    select count(*)::int
    from supabase_migrations.schema_migrations
    where version in ('20260727054558', '20260727054912')
  ),
  'retention_policy_id', (
    select retention_policy_version_id
    from scaler.retention_policy_versions
    where effective_at <= now()
    order by effective_at desc, retention_policy_version_id desc
    limit 1
  ),
  'storage_backup_policy_id', (
    select storage_backup_policy_version_id
    from scaler.storage_backup_policy_versions
    where effective_at <= now()
    order by effective_at desc, storage_backup_policy_version_id desc
    limit 1
  ),
  'database_backup_interval_hours', (
    select database_backup_interval_hours
    from scaler.storage_backup_policy_versions
    where effective_at <= now()
    order by effective_at desc, storage_backup_policy_version_id desc
    limit 1
  ),
  'storage_backup_interval_hours', (
    select storage_backup_interval_hours
    from scaler.storage_backup_policy_versions
    where effective_at <= now()
    order by effective_at desc, storage_backup_policy_version_id desc
    limit 1
  ),
  'recovery_objective_id', (
    select recovery_objective_version_id
    from scaler.recovery_objective_versions
    where effective_at <= now()
    order by effective_at desc, recovery_objective_version_id desc
    limit 1
  ),
  'target_rpo_minutes', (
    select target_rpo_minutes
    from scaler.recovery_objective_versions
    where effective_at <= now()
    order by effective_at desc, recovery_objective_version_id desc
    limit 1
  ),
  'target_rto_minutes', (
    select target_rto_minutes
    from scaler.recovery_objective_versions
    where effective_at <= now()
    order by effective_at desc, recovery_objective_version_id desc
    limit 1
  ),
  'dreaming_policy_id', (
    select dreaming_policy_version_id
    from scaler.dreaming_policy_versions
    where effective_at <= now()
    order by effective_at desc, dreaming_policy_version_id desc
    limit 1
  ),
  'dreaming_agent_valid', exists (
    select 1
    from scaler.actors
    where actor_id = ${dreaming_agent_sql}
      and actor_kind = 'agent'
      and human_sponsor_actor_id is not null
  ),
  'dreaming_stage', scaler.current_dreaming_stage()
);")"

status="ready"
reason="ready"
if [[ "$(jq -r '.repair_migrations' <<<"${remote_state}")" != "2" ]]; then
  status="pending"
  reason="required_forward_migrations_not_deployed"
elif [[ "${mode}" == "backup" ]] && {
  [[ "$(jq -r '.retention_policy_id // empty' <<<"${remote_state}")" == "" ]] || \
  [[ "$(jq -r '.storage_backup_policy_id // empty' <<<"${remote_state}")" == "" ]];
}; then
  status="pending"
  reason="approved_retention_or_storage_backup_policy_missing"
elif [[ "${mode}" == "backup" ]] && {
  (( ${SCALER_BACKUP_SCHEDULE_HOURS:-12} > $(jq -r '.database_backup_interval_hours' <<<"${remote_state}") )) || \
  (( ${SCALER_BACKUP_SCHEDULE_HOURS:-12} > $(jq -r '.storage_backup_interval_hours' <<<"${remote_state}") ));
}; then
  status="pending"
  reason="configured_schedule_slower_than_approved_backup_policy"
elif [[ "${mode}" == "recovery" ]] && \
  [[ "$(jq -r '.recovery_objective_id // empty' <<<"${remote_state}")" == "" ]]; then
  status="pending"
  reason="approved_recovery_objective_missing"
elif [[ "${mode}" == "dreaming" ]] && \
  [[ "$(jq -r '.dreaming_policy_id // empty' <<<"${remote_state}")" == "" ]]; then
  status="pending"
  reason="approved_dreaming_policy_missing"
elif [[ "${mode}" == "dreaming" ]] && \
  [[ "$(jq -r '.dreaming_agent_valid' <<<"${remote_state}")" != "true" ]]; then
  status="pending"
  reason="sponsored_dreaming_agent_missing"
fi

payload="$(jq -cn \
  --arg status "${status}" \
  --arg reason "${reason}" \
  --arg mode "${mode}" \
  --arg project_ref "${SCALER_PROJECT_REF}" \
  --arg git_sha "${current_sha}" \
  --arg observed_at "$(ops_now)" \
  --argjson remote "${remote_state}" \
  '{status:$status,reason:$reason,mode:$mode,project_ref:$project_ref,git_sha:$git_sha,observed_at:$observed_at,remote:$remote}')"
ops_write_json "${SCALER_STATE_ROOT}/status/preflight-${mode}.json" "${payload}"
printf '%s\n' "${payload}"
[[ "${status}" == "ready" ]] || exit 3

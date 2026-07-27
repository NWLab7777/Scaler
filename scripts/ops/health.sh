#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${script_dir}/common.sh"

ops_load_config
for command_name in curl docker jq python3 security; do
  ops_require_command "${command_name}"
done

docker_status=ok
docker info >/dev/null 2>&1 || docker_status=failed
disk_free_percent="$(df -Pk "${SCALER_STATE_ROOT}" | awk 'NR == 2 {gsub(/%/, "", $5); print 100 - $5}')"
remote_status=ok
set +e
"${script_dir}/preflight.sh" base >/dev/null 2>&1
preflight_code=$?
set -e
if [[ "${preflight_code}" -eq 3 ]]; then
  remote_status=pending
elif [[ "${preflight_code}" -ne 0 ]]; then
  remote_status=failed
fi

backup_status=pending
backup_age_hours=null
preflight_path="${SCALER_STATE_ROOT}/status/preflight-base.json"
policy_id=""
if [[ -f "${preflight_path}" ]]; then
  policy_id="$(jq -r '.remote.storage_backup_policy_id // empty' "${preflight_path}")"
fi
last_backup="${SCALER_STATE_ROOT}/status/last-verified-backup.json"
if [[ -f "${last_backup}" ]]; then
  completed_at="$(jq -r '.completed_at' "${last_backup}")"
  backup_age_hours="$(python3 -c 'from datetime import datetime, timezone; import sys; print(max(0, int((datetime.now(timezone.utc)-datetime.fromisoformat(sys.argv[1].replace("Z", "+00:00"))).total_seconds() // 3600)))' "${completed_at}")"
  if (( backup_age_hours <= ${SCALER_BACKUP_MAX_AGE_HOURS:-13} )); then
    backup_status=ok
  else
    backup_status=stale
  fi
elif [[ -n "${policy_id}" ]]; then
  backup_status=missing
fi

dreaming_status=pending
dreaming_path="${SCALER_STATE_ROOT}/status/dreaming-shadow.json"
if [[ -f "${dreaming_path}" ]]; then
  dreaming_status="$(jq -r '.status // .governance_status // "unknown"' "${dreaming_path}")"
fi
overall=ok
if [[ "${docker_status}" == failed || "${remote_status}" == failed || \
      "${backup_status}" == stale || "${backup_status}" == missing ]] || \
   (( disk_free_percent < ${SCALER_MIN_FREE_DISK_PERCENT:-20} )); then
  overall=critical
elif [[ "${remote_status}" == pending || "${backup_status}" == pending || \
        "${dreaming_status}" == pending ]]; then
  overall=pending
fi

payload="$(jq -cn \
  --arg status "${overall}" \
  --arg docker "${docker_status}" \
  --arg remote "${remote_status}" \
  --arg backup "${backup_status}" \
  --arg dreaming "${dreaming_status}" \
  --arg observed_at "$(ops_now)" \
  --argjson disk_free_percent "${disk_free_percent}" \
  --argjson backup_age_hours "${backup_age_hours}" \
  '{status:$status,observed_at:$observed_at,docker:$docker,remote_preflight:$remote,disk_free_percent:$disk_free_percent,backup_status:$backup,backup_age_hours:$backup_age_hours,dreaming_status:$dreaming}')"
ops_write_json "${SCALER_STATE_ROOT}/status/health.json" "${payload}"
printf '%s\n' "${payload}"

if [[ "${overall}" == critical && -n "${SCALER_DISCORD_WEBHOOK_KEYCHAIN_SERVICE:-}" ]]; then
  webhook="$(ops_keychain_secret "${SCALER_DISCORD_WEBHOOK_KEYCHAIN_SERVICE}")"
  [[ "${webhook}" =~ ^https://(discord\.com|discordapp\.com)/api/webhooks/[A-Za-z0-9_./-]+$ ]] || \
    ops_die "Discord Webhook stored in Keychain has an invalid URL"
  printf 'url = "%s"\n' "${webhook}" | curl --config - --fail --silent --show-error \
    -H 'Content-Type: application/json' \
    -d "$(jq -cn --arg content "Scaler Mac Studio health is critical. Inspect ${SCALER_STATE_ROOT}/status/health.json" '{content:$content}')" \
    >/dev/null
fi
[[ "${overall}" != critical ]]

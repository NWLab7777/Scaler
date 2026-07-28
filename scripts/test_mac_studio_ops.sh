#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${repo_root}"

python3 scripts/check_mac_studio_ops_contract.py
python3 -m py_compile \
  scripts/check_mac_studio_ops_contract.py \
  scripts/ops/build-storage-manifest.py
bash -n scripts/ops/*.sh
plutil -lint ops/mac-studio/launchd/*.plist >/dev/null
source scripts/ops/common.sh
generated_run_id="$(ops_new_run_id)"
ops_validate_run_id "${generated_run_id}"

valid_dreaming_output='{"status":"succeeded","stage":"shadow","official_knowledge_mutation_count":0,"candidate_write_count":0,"proposals":[{"dreaming_proposed_action_id":"10000000-0000-4000-8000-000000000001","repair_type":"normalize_derived_metadata","target_ref":"derived:test","target_kind":"derived_candidate","importance":40,"confidentiality_active":false,"legal_risk_active":false,"edit_restriction_active":false,"finance_scope":false,"security_scope":false,"independently_eligible":true,"operation_outcome":"HOLD","applied_to_candidate":false,"official_knowledge_mutation_count":0,"proposed_payload_hash":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","proposed_at":"2026-07-27T00:00:00Z","rationale":"Synthetic contract fixture."}]}'
jq -e -f ops/mac-studio/dreaming-shadow-output.jq \
  <<<"${valid_dreaming_output}" >/dev/null
if jq -e -f ops/mac-studio/dreaming-shadow-output.jq \
  <<<"$(jq '.candidate_write_count = 1' <<<"${valid_dreaming_output}")" >/dev/null; then
  printf 'FAIL: Dreaming filter accepted a candidate write\n' >&2
  exit 1
fi

fixture="$(mktemp -d)"
cleanup() {
  SCALER_RECOVERY_DB_PASSWORD="test-only-password" \
    docker compose -p scaler-ops-smoke -f ops/mac-studio/compose.yaml \
      --profile recovery down -v >/dev/null 2>&1 || true
  rm -rf "${fixture}"
}
trap cleanup EXIT
mkdir -p "${fixture}/objects/nested"
printf 'alpha\n' > "${fixture}/objects/a.txt"
printf 'beta\n' > "${fixture}/objects/nested/b.txt"
python3 scripts/ops/build-storage-manifest.py \
  "${fixture}/objects" knowledge-artifacts-private \
  > "${fixture}/manifest.json"
[[ "$(jq -r '.object_count' "${fixture}/manifest.json")" == "2" ]]
[[ "$(jq -r '.total_bytes' "${fixture}/manifest.json")" == "11" ]]

SCALER_RECOVERY_DB_PASSWORD="test-only-password" \
  docker compose -p scaler-ops-smoke -f ops/mac-studio/compose.yaml \
    --profile recovery config >/dev/null
SCALER_RECOVERY_DB_PASSWORD="test-only-password" \
  docker compose -p scaler-ops-smoke -f ops/mac-studio/compose.yaml \
    --profile recovery up -d --wait
SCALER_RECOVERY_DB_PASSWORD="test-only-password" \
  docker compose -p scaler-ops-smoke -f ops/mac-studio/compose.yaml \
    exec -T recovery-db pg_isready -U postgres -d scaler_recovery >/dev/null
agent_gate="$(SCALER_RECOVERY_DB_PASSWORD="test-only-password" \
  docker compose -p scaler-ops-smoke -f ops/mac-studio/compose.yaml \
    exec -T recovery-db psql -X -At -v ON_ERROR_STOP=1 \
      -U postgres -d scaler_recovery -c "
with actors(actor_id, actor_kind, human_sponsor_actor_id) as (
  values (
    '00000000-0000-0000-0000-000000000101'::uuid,
    'agent'::text,
    '00000000-0000-0000-0000-000000000002'::uuid
  )
)
select jsonb_build_object(
  'empty_agent_valid', exists (
    select 1 from actors
    where actor_id = null::uuid
      and actor_kind = 'agent'
      and human_sponsor_actor_id is not null
  ),
  'known_agent_valid', exists (
    select 1 from actors
    where actor_id = '00000000-0000-0000-0000-000000000101'::uuid
      and actor_kind = 'agent'
      and human_sponsor_actor_id is not null
  )
);")"
[[ "$(jq -r '.empty_agent_valid' <<<"${agent_gate}")" == "false" ]]
[[ "$(jq -r '.known_agent_valid' <<<"${agent_gate}")" == "true" ]]
printf 'PASS: Mac Studio ops static and PostgreSQL 17 smoke checks\n'

#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
project_ref="${SCALER_SUPABASE_PROJECT_REF:-hdqqfodlmiratsgohaft}"
port="${SCALER_AUTH_CALLBACK_PORT:-3000}"

api_keys_json="$(supabase projects api-keys \
  --project-ref "${project_ref}" \
  --output-format json)"
publishable_key="$(printf '%s' "${api_keys_json}" | jq -er \
  '.keys[] | select(.type == "publishable" and .name == "default") | .api_key')"
unset api_keys_json

SCALER_SUPABASE_URL="https://${project_ref}.supabase.co" \
SCALER_SUPABASE_PUBLISHABLE_KEY="${publishable_key}" \
  exec python3 "${repo_root}/tools/auth-callback/server.py" --port "${port}"

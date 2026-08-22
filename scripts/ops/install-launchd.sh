#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${script_dir}/common.sh"

ops_load_config
for command_name in launchctl plutil sed; do
  ops_require_command "${command_name}"
done
template_dir="${ops_repo_root}/ops/mac-studio/launchd"
target_dir="${HOME}/Library/LaunchAgents"
mkdir -p "${target_dir}"

escape_sed() {
  printf '%s' "$1" | sed 's/[&|]/\\&/g'
}

repo_escaped="$(escape_sed "${ops_repo_root}")"
config_escaped="$(escape_sed "${SCALER_CONFIG_PATH}")"
state_escaped="$(escape_sed "${SCALER_STATE_ROOT}")"
for template in "${template_dir}"/*.plist; do
  label="$(basename "${template}")"
  target="${target_dir}/${label}"
  temporary="$(mktemp "${target}.tmp.XXXXXX")"
  sed \
    -e "s|__SCALER_REPO_DIR__|${repo_escaped}|g" \
    -e "s|__SCALER_CONFIG_PATH__|${config_escaped}|g" \
    -e "s|__SCALER_STATE_ROOT__|${state_escaped}|g" \
    "${template}" > "${temporary}"
  plutil -lint "${temporary}" >/dev/null
  mv "${temporary}" "${target}"
  launchctl bootout "gui/${UID}" "${target}" >/dev/null 2>&1 || true
  launchctl bootstrap "gui/${UID}" "${target}"
done
printf 'Installed Scaler launch agents from %s\n' "${template_dir}"

#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${script_dir}/common.sh"

ops_load_config
run_id="$(ops_new_run_id)"
export SCALER_BACKUP_RUN_ID="${run_id}"
"${script_dir}/backup-database.sh" >/dev/null
"${script_dir}/backup-storage.sh" >/dev/null
"${script_dir}/verify-backup.sh" "${run_id}"

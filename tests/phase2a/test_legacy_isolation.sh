#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
temp_root="$(mktemp -d)"
cleanup() { rm -rf -- "${temp_root}"; }
trap cleanup EXIT INT TERM

generator="${repo_root}/scripts/generate_phase2a_legacy_lineage.py"
checker="${repo_root}/scripts/check_phase2a_legacy_isolation.py"
replay="${repo_root}/scripts/test_phase2a_legacy_replay_isolated.sh"
manifest="${repo_root}/docs/dev-scaler/phase-2a/LEGACY_MIGRATION_LINEAGE.json"

python3 "${generator}" --check
python3 "${generator}" --output "${temp_root}/manifest-1.json"
python3 "${generator}" --output "${temp_root}/manifest-2.json"
cmp "${temp_root}/manifest-1.json" "${temp_root}/manifest-2.json"
cmp "${temp_root}/manifest-1.json" "${manifest}"
python3 "${checker}"

cp -a "${repo_root}/supabase/migrations" "${temp_root}/legacy-migrations"
first_migration="$(
  python3 - "${manifest}" <<'PY'
import json
import pathlib
import sys

manifest = json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
print(pathlib.PurePosixPath(manifest["entries"][0]["path"]).name)
PY
)"
printf '\n-- synthetic drift\n' >>"${temp_root}/legacy-migrations/${first_migration}"
if python3 "${checker}" \
  --worktree-migrations-root "${temp_root}/legacy-migrations" \
  >/dev/null 2>&1; then
  echo "Expected legacy migration drift to fail." >&2
  exit 1
fi

cp -a "${repo_root}/neokai/supabase" "${temp_root}/active-project-ref"
python3 - \
  "${repo_root}/supabase/config.toml" \
  "${temp_root}/active-project-ref/config.toml" <<'PY'
import pathlib
import sys
import tomllib

legacy = tomllib.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
target = pathlib.Path(sys.argv[2])
text = target.read_text(encoding="utf-8")
text = text.replace("neokai-dev-scaler-local", legacy["project_id"])
target.write_text(text, encoding="utf-8")
PY
if python3 "${checker}" \
  --active-root "${temp_root}/active-project-ref" \
  --skip-orchestrator-contract \
  >/dev/null 2>&1; then
  echo "Expected legacy project identifier leakage to fail." >&2
  exit 1
fi

cp -a "${repo_root}/neokai/supabase" "${temp_root}/active-seed"
printf 'select 1;\n' >"${temp_root}/active-seed/seed.sql"
if python3 "${checker}" \
  --active-root "${temp_root}/active-seed" \
  --skip-orchestrator-contract \
  >/dev/null 2>&1; then
  echo "Expected active seed SQL to fail." >&2
  exit 1
fi

cp -a "${repo_root}/neokai/supabase" "${temp_root}/active-migration"
printf 'select 1;\n' >"${temp_root}/active-migration/migrations/phase2b.sql"
if python3 "${checker}" \
  --active-root "${temp_root}/active-migration" \
  --skip-orchestrator-contract \
  >/dev/null 2>&1; then
  echo "Expected unauthorized Phase 2B migration to fail." >&2
  exit 1
fi

if DATABASE_URL="postgresql://example.invalid/test" "${replay}" >/dev/null 2>&1; then
  echo "Expected remote database routing to be refused." >&2
  exit 1
fi

echo "Phase 2A isolation tests PASS"

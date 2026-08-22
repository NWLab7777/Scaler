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
  "${repo_root}" \
  "${temp_root}/active-project-ref/config.toml" <<'PY'
import pathlib
import sys

repo_root = pathlib.Path(sys.argv[1])
sys.path.insert(0, str(repo_root / "scripts"))
from check_phase2a_legacy_isolation import pinned_legacy_config

legacy = pinned_legacy_config()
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

python3 - \
  "${repo_root}" \
  "${checker}" \
  "${temp_root}" <<'PY'
import pathlib
import shutil
import subprocess
import sys

repo_root = pathlib.Path(sys.argv[1])
checker = pathlib.Path(sys.argv[2])
temp_root = pathlib.Path(sys.argv[3])
sys.path.insert(0, str(repo_root / "scripts"))
from check_phase2a_legacy_isolation import legacy_forbidden_tokens

tokens = legacy_forbidden_tokens()
for kind in ("fixed UUID", "legacy project reference", "legacy endpoint"):
    token = next((value for value, token_kind in tokens.items() if token_kind == kind), None)
    if token is None:
        raise SystemExit(f"missing pinned token category: {kind}")
    active_root = temp_root / ("active-" + kind.replace(" ", "-"))
    shutil.copytree(repo_root / "neokai/supabase", active_root)
    (active_root / "synthetic-leak.txt").write_text(token + "\n", encoding="utf-8")
    result = subprocess.run(
        [
            sys.executable,
            str(checker),
            "--active-root",
            str(active_root),
            "--skip-orchestrator-contract",
        ],
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    output = result.stdout + result.stderr
    if result.returncode == 0 or kind not in output:
        raise SystemExit(f"pinned leakage category was not rejected: {kind}")
    if token in output:
        raise SystemExit(f"pinned leakage value was exposed: {kind}")
PY

cp -a "${repo_root}/neokai/supabase" "${temp_root}/active-seed"
printf 'select 1;\n' >"${temp_root}/active-seed/seed.sql"
if python3 "${checker}" \
  --active-root "${temp_root}/active-seed" \
  --skip-orchestrator-contract \
  >/dev/null 2>&1; then
  echo "Expected active seed SQL to fail." >&2
  exit 1
fi

cp -a "${repo_root}/neokai/supabase" "${temp_root}/active-renamed-seed"
python3 - \
  "${repo_root}" \
  "${temp_root}/active-renamed-seed/renamed-input.sql" <<'PY'
import pathlib
import sys

repo_root = pathlib.Path(sys.argv[1])
target = pathlib.Path(sys.argv[2])
sys.path.insert(0, str(repo_root / "scripts"))
from check_phase2a_legacy_isolation import PINNED_COMMIT, git_bytes, pinned_legacy_paths

seed_path = next(
    path
    for path in pinned_legacy_paths()
    if pathlib.PurePosixPath(path).parent == pathlib.PurePosixPath("supabase")
    and pathlib.PurePosixPath(path).name.startswith("seed")
)
target.write_bytes(git_bytes("show", f"{PINNED_COMMIT}:{seed_path}"))
PY
set +e
renamed_seed_output="$(
  python3 "${checker}" \
    --active-root "${temp_root}/active-renamed-seed" \
    --skip-orchestrator-contract \
    2>&1
)"
renamed_seed_status=$?
set -e
if [[ "${renamed_seed_status}" -ne 1 ]] \
  || [[ "${renamed_seed_output}" != *"legacy seed content"* ]]; then
  echo "Expected renamed legacy seed content to fail." >&2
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

cp -a "${repo_root}/neokai/supabase" "${temp_root}/active-schema-path"
cat >>"${temp_root}/active-schema-path/config.toml" <<'TOML'

[db.migrations]
schema_paths = ["../../supabase/migrations/*.sql"]
TOML
if python3 "${checker}" \
  --active-root "${temp_root}/active-schema-path" \
  --skip-orchestrator-contract \
  >/dev/null 2>&1; then
  echo "Expected legacy schema path reference to fail." >&2
  exit 1
fi

cp "${repo_root}/neokai/orchestrator-paths.json" "${temp_root}/orchestrator.json"
python3 - "${temp_root}/orchestrator.json" <<'PY'
import json
import pathlib
import sys

path = pathlib.Path(sys.argv[1])
contract = json.loads(path.read_text(encoding="utf-8"))
contract["legacy"]["mutable"] = True
path.write_text(json.dumps(contract), encoding="utf-8")
PY
if python3 "${checker}" \
  --orchestrator-contract "${temp_root}/orchestrator.json" \
  >/dev/null 2>&1; then
  echo "Expected mutable legacy ownership to fail." >&2
  exit 1
fi

cp "${repo_root}/neokai/orchestrator-paths.json" \
  "${temp_root}/orchestrator-boolean.json"
python3 - "${temp_root}/orchestrator-boolean.json" <<'PY'
import json
import pathlib
import sys

path = pathlib.Path(sys.argv[1])
contract = json.loads(path.read_text(encoding="utf-8"))
contract["schema_version"] = True
contract["active"]["authorized_migration_count"] = False
path.write_text(json.dumps(contract), encoding="utf-8")
PY
if python3 "${checker}" \
  --orchestrator-contract "${temp_root}/orchestrator-boolean.json" \
  >/dev/null 2>&1; then
  echo "Expected boolean numeric contract fields to fail." >&2
  exit 1
fi

cp "${repo_root}/neokai/orchestrator-paths.json" \
  "${temp_root}/orchestrator-integer-flags.json"
python3 - "${temp_root}/orchestrator-integer-flags.json" <<'PY'
import json
import pathlib
import sys

path = pathlib.Path(sys.argv[1])
contract = json.loads(path.read_text(encoding="utf-8"))
contract["legacy"]["mutable"] = 0
contract["active"]["remote_project_link_authorized"] = 0
contract["active"]["deployment_authorized"] = 0
path.write_text(json.dumps(contract), encoding="utf-8")
PY
if python3 "${checker}" \
  --orchestrator-contract "${temp_root}/orchestrator-integer-flags.json" \
  >/dev/null 2>&1; then
  echo "Expected integer authorization flags to fail." >&2
  exit 1
fi

set +e
refusal_output="$(
  DATABASE_URL="postgresql://example.invalid/test" "${replay}" 2>&1
)"
refusal_status=$?
set -e
if [[ "${refusal_status}" -ne 1 ]] \
  || [[ "${refusal_output}" != *"Legacy replay REFUSED"* ]]; then
  echo "Expected external database routing to be refused explicitly." >&2
  exit 1
fi

set +e
hostaddr_output="$(PGHOSTADDR="127.0.0.1" "${replay}" 2>&1)"
hostaddr_status=$?
set -e
if [[ "${hostaddr_status}" -ne 1 ]] \
  || [[ "${hostaddr_output}" != *"Legacy replay REFUSED"* ]]; then
  echo "Expected PGHOSTADDR routing to be refused explicitly." >&2
  exit 1
fi

set +e
trace_output="$(
  DATABASE_URL="postgresql://user:phase2a-sentinel@example.invalid/test" \
    bash -x "${replay}" 2>&1
)"
trace_status=$?
set -e
if [[ "${trace_status}" -ne 1 ]] \
  || [[ "${trace_output}" == *"phase2a-sentinel"* ]]; then
  echo "Expected traced refusal to redact connection values." >&2
  exit 1
fi

echo "Phase 2A isolation tests PASS"

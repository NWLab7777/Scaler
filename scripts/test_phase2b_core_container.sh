#!/usr/bin/env bash
set -euo pipefail
case "${-}" in
  *x*) set +x ;;
esac

if [[ "$#" -ne 1 ]]; then
  echo "Usage: $0 <16|17>" >&2
  exit 2
fi
postgres_major="$1"
if [[ "${postgres_major}" != "16" && "${postgres_major}" != "17" ]]; then
  echo "Phase 2B-Core container replay FAIL: unsupported PostgreSQL major." >&2
  exit 1
fi

for variable_name in \
  DATABASE_URL \
  SUPABASE_DB_URL \
  PGHOST \
  PGHOSTADDR \
  PGSERVICE \
  PGSERVICEFILE \
  DOCKER_HOST \
  DOCKER_CONTEXT; do
  if [[ -n "${!variable_name:-}" ]]; then
    echo "Phase 2B-Core container replay REFUSED: external routing is configured." >&2
    exit 1
  fi
done
unset \
  DATABASE_URL \
  SUPABASE_DB_URL \
  PGHOST \
  PGHOSTADDR \
  PGSERVICE \
  PGSERVICEFILE \
  DOCKER_HOST \
  DOCKER_CONTEXT

for command_name in docker python3; do
  if ! command -v "${command_name}" >/dev/null 2>&1; then
    echo "Phase 2B-Core container replay NOT_VERIFIED: required tool unavailable." >&2
    exit 2
  fi
done
if ! docker_endpoint="$(
  docker context inspect --format '{{.Endpoints.docker.Host}}' 2>/dev/null
)"; then
  echo "Phase 2B-Core container replay NOT_VERIFIED: Docker context unavailable." >&2
  exit 2
fi
case "${docker_endpoint}" in
  unix://*) ;;
  *)
    echo "Phase 2B-Core container replay REFUSED: Docker endpoint is not local." >&2
    exit 1
    ;;
esac
if ! docker info >/dev/null 2>&1; then
  echo "Phase 2B-Core container replay NOT_VERIFIED: Docker unavailable." >&2
  exit 2
fi

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
python3 "${repo_root}/scripts/check_phase2a_legacy_isolation.py" >/dev/null
python3 "${repo_root}/scripts/check_phase2b_core_contract.py" >/dev/null
"${repo_root}/tests/phase2b/test_successor_authorization.py" >/dev/null

container_name="phase2b-pg${postgres_major}-${GITHUB_RUN_ID:-local}-$$"
cleanup() {
  docker rm -fv "${container_name}" >/dev/null 2>&1 || true
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

docker run \
  --rm \
  --name "${container_name}" \
  --pull=never \
  --network none \
  --read-only \
  --cap-drop ALL \
  --security-opt no-new-privileges \
  --pids-limit 256 \
  --tmpfs /tmp:rw,exec,nosuid,nodev,size=512m,mode=1777 \
  --tmpfs /var/lib/postgresql/data:rw,nosuid,nodev,size=64m,mode=0777 \
  --user postgres \
  --mount "type=bind,src=${repo_root},dst=/repo,readonly" \
  --entrypoint /repo/scripts/test_phase2b_core_bundle.sh \
  "postgres:${postgres_major}" \
  /repo \
  "${postgres_major}"

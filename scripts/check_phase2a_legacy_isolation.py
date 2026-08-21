#!/usr/bin/env python3
from __future__ import annotations

import argparse
import hashlib
import json
import pathlib
import re
import sys
import tomllib

from generate_phase2a_legacy_lineage import (
    ACTIVE_MIGRATION_ROOT,
    EXPECTED_MIGRATION_COUNT,
    LEGACY_MIGRATION_ROOT,
    MANIFEST_PATH,
    ROOT,
    build_manifest,
    render_manifest,
)


DEFAULT_ACTIVE_ROOT = ROOT / "neokai/supabase"
DEFAULT_WORKTREE_MIGRATIONS = ROOT / LEGACY_MIGRATION_ROOT
ORCHESTRATOR_PATHS = ROOT / "neokai/orchestrator-paths.json"
UUID_LITERAL = re.compile(
    r"(?<![0-9a-f])[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-"
    r"[0-9a-f]{4}-[0-9a-f]{12}(?![0-9a-f])",
    re.IGNORECASE,
)
ABSOLUTE_URL = re.compile(r"https?://[^\s\"'<>]+", re.IGNORECASE)
LOWERCASE_REF = re.compile(r"(?<![a-z0-9])[a-z0-9]{20}(?![a-z0-9])")


def sha256_file(path: pathlib.Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def canonical_worktree_paths(root: pathlib.Path) -> list[tuple[str, pathlib.Path]]:
    return [
        (
            str(pathlib.PurePosixPath(LEGACY_MIGRATION_ROOT) / path.relative_to(root)),
            path,
        )
        for path in sorted(root.rglob("*.sql"))
    ]


def validate_manifest_and_worktree(
    manifest_path: pathlib.Path,
    worktree_migrations: pathlib.Path,
) -> dict:
    expected = build_manifest()
    committed = manifest_path.read_text(encoding="utf-8")
    if committed != render_manifest(expected):
        raise AssertionError("legacy lineage manifest is not canonical")
    if expected["migration_count"] != EXPECTED_MIGRATION_COUNT:
        raise AssertionError("legacy lineage migration count changed")

    entries = expected["entries"]
    if [entry["ordinal"] for entry in entries] != list(
        range(1, EXPECTED_MIGRATION_COUNT + 1)
    ):
        raise AssertionError("legacy lineage ordinals are not contiguous")
    if [entry["path"] for entry in entries] != sorted(
        entry["path"] for entry in entries
    ):
        raise AssertionError("legacy lineage paths are not sorted")
    if any(
        entry["classification"] != "vernier_legacy_migration"
        for entry in entries
    ):
        raise AssertionError("legacy lineage classification changed")

    actual = canonical_worktree_paths(worktree_migrations)
    expected_paths = [entry["path"] for entry in entries]
    actual_paths = [path for path, _ in actual]
    if actual_paths != expected_paths:
        added = sorted(set(actual_paths) - set(expected_paths))
        removed = sorted(set(expected_paths) - set(actual_paths))
        raise AssertionError(
            "legacy migration path drift detected: "
            f"added_count={len(added)} removed_count={len(removed)}"
        )
    for entry, (_, path) in zip(entries, actual, strict=True):
        if path.is_symlink():
            raise AssertionError(
                f"legacy migration symlink is forbidden: {entry['path']}"
            )
        if sha256_file(path) != entry["sha256"]:
            raise AssertionError(
                f"legacy migration content drift detected at ordinal {entry['ordinal']}"
            )
    return expected


def legacy_forbidden_tokens() -> dict[str, str]:
    tokens: dict[str, str] = {}
    legacy_config_path = ROOT / "supabase/config.toml"
    legacy_config = tomllib.loads(legacy_config_path.read_text(encoding="utf-8"))
    legacy_project_id = legacy_config.get("project_id")
    if isinstance(legacy_project_id, str) and legacy_project_id:
        tokens[legacy_project_id.lower()] = "project identifier"

    legacy_files = list((ROOT / "supabase/migrations").glob("*.sql"))
    legacy_files.extend((ROOT / "supabase").glob("seed*.sql"))
    for optional_root in (
        ROOT / "supabase/functions",
        ROOT / "apps/scaler-auth-onboarding",
        ROOT / "ops/mac-studio",
    ):
        if optional_root.exists():
            legacy_files.extend(path for path in optional_root.rglob("*") if path.is_file())

    for path in legacy_files:
        try:
            text = path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            continue
        for value in UUID_LITERAL.findall(text):
            tokens[value.lower()] = "fixed UUID"
        for value in LOWERCASE_REF.findall(text.lower()):
            tokens[value] = "legacy reference"
        for value in ABSOLUTE_URL.findall(text):
            lowered = value.lower().rstrip("),.;")
            if "supabase." in lowered or "vercel.app" in lowered:
                tokens[lowered] = "legacy endpoint"

    for seed in (ROOT / "supabase").glob("seed*.sql"):
        tokens[seed.name.lower()] = "legacy seed"
    return tokens


def validate_active_path(active_root: pathlib.Path) -> None:
    legacy_root = (ROOT / "supabase").resolve()
    resolved_active = active_root.resolve()
    if resolved_active == legacy_root or legacy_root in resolved_active.parents:
        raise AssertionError("NeoKAI active workdir resolves inside legacy supabase")
    if not active_root.is_dir():
        raise AssertionError("NeoKAI active Supabase workdir is missing")

    active_paths = [active_root, *active_root.rglob("*")]
    symlinks = [path for path in active_paths if path.is_symlink()]
    if symlinks:
        raise AssertionError("symlinks are forbidden in the NeoKAI active workdir")

    config_path = active_root / "config.toml"
    migrations_path = active_root / "migrations"
    if not config_path.is_file() or not migrations_path.is_dir():
        raise AssertionError("NeoKAI active config or migrations directory is missing")
    active_migrations = sorted(migrations_path.rglob("*.sql"))
    if active_migrations:
        raise AssertionError(
            f"Phase 2A active migration path must be empty; found={len(active_migrations)}"
        )

    config_text = config_path.read_text(encoding="utf-8")
    config = tomllib.loads(config_text)
    project_id = config.get("project_id")
    if not isinstance(project_id, str) or not project_id:
        raise AssertionError("NeoKAI local project_id is missing")
    legacy_project_id = tomllib.loads(
        (ROOT / "supabase/config.toml").read_text(encoding="utf-8")
    ).get("project_id")
    if project_id == legacy_project_id:
        raise AssertionError("NeoKAI active config reused the legacy project identifier")
    seed_config = config.get("db", {}).get("seed", {})
    if seed_config.get("enabled") is not False:
        raise AssertionError("NeoKAI seed must remain disabled in Phase 2A")
    if seed_config.get("sql_paths"):
        raise AssertionError("NeoKAI active config must not reference seed SQL")
    migration_config = config.get("db", {}).get("migrations", {})
    if migration_config.get("schema_paths"):
        raise AssertionError(
            "NeoKAI active config must not reference external migration schemas"
        )
    if LEGACY_MIGRATION_ROOT in config_text:
        raise AssertionError("NeoKAI active config referenced legacy migrations")
    if config.get("functions"):
        raise AssertionError("NeoKAI Edge Functions are not authorized in Phase 2A")

    forbidden = legacy_forbidden_tokens()
    violations: list[str] = []
    for path in active_root.rglob("*"):
        if not path.is_file():
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            violations.append(f"{path.relative_to(active_root)}: binary file")
            continue
        lowered = text.lower()
        if ABSOLUTE_URL.search(text):
            violations.append(f"{path.relative_to(active_root)}: absolute endpoint")
        if UUID_LITERAL.search(text):
            violations.append(f"{path.relative_to(active_root)}: hard-coded UUID")
        if path.name.lower().startswith("seed") and path.suffix.lower() == ".sql":
            violations.append(f"{path.relative_to(active_root)}: seed SQL")
        for token, kind in forbidden.items():
            if token and token in lowered:
                violations.append(f"{path.relative_to(active_root)}: {kind}")
    if violations:
        raise AssertionError(
            "forbidden legacy material entered the NeoKAI active path: "
            + ", ".join(sorted(set(violations)))
        )


def validate_orchestrator_contract(contract_path: pathlib.Path) -> None:
    contract = json.loads(contract_path.read_text(encoding="utf-8"))
    schema_version = contract.get("schema_version")
    if (
        type(schema_version) is not int
        or schema_version != 1
        or contract.get("phase") != "2A"
    ):
        raise AssertionError("orchestrator schema version or phase changed")
    legacy = contract.get("legacy", {})
    expected_legacy = {
        "supabase_workdir": "supabase",
        "migration_root": LEGACY_MIGRATION_ROOT,
        "ownership": "vernier_legacy_replay_only",
        "mutable": False,
    }
    if (
        type(legacy.get("mutable")) is not bool
        or legacy.get("mutable") is not False
    ):
        raise AssertionError("orchestrator legacy mutability flag is invalid")
    if legacy != expected_legacy:
        raise AssertionError("orchestrator legacy ownership contract changed")
    active = contract.get("active", {})
    authorized_migration_count = active.get("authorized_migration_count")
    if (
        type(authorized_migration_count) is not int
        or authorized_migration_count != 0
    ):
        raise AssertionError("orchestrator active migration count is invalid")
    for key in ("remote_project_link_authorized", "deployment_authorized"):
        if type(active.get(key)) is not bool or active.get(key) is not False:
            raise AssertionError(
                f"orchestrator active authorization flag is invalid: {key}"
            )
    expected_active = {
        "supabase_workdir": "neokai/supabase",
        "migration_root": ACTIVE_MIGRATION_ROOT,
        "ownership": "neokai_dev_scaler",
        "authorized_migration_count": 0,
        "remote_project_link_authorized": False,
        "deployment_authorized": False,
    }
    if active != expected_active:
        raise AssertionError("orchestrator active ownership contract changed")


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Check Phase 2A legacy lineage and active-path isolation."
    )
    parser.add_argument("--manifest", type=pathlib.Path, default=MANIFEST_PATH)
    parser.add_argument(
        "--worktree-migrations-root",
        type=pathlib.Path,
        default=DEFAULT_WORKTREE_MIGRATIONS,
    )
    parser.add_argument(
        "--active-root",
        type=pathlib.Path,
        default=DEFAULT_ACTIVE_ROOT,
    )
    parser.add_argument(
        "--skip-orchestrator-contract",
        action="store_true",
        help="used only by isolated negative tests",
    )
    parser.add_argument(
        "--orchestrator-contract",
        type=pathlib.Path,
        default=ORCHESTRATOR_PATHS,
    )
    args = parser.parse_args()

    manifest = validate_manifest_and_worktree(
        args.manifest,
        args.worktree_migrations_root,
    )
    validate_active_path(args.active_root)
    if not args.skip_orchestrator_contract:
        validate_orchestrator_contract(args.orchestrator_contract)
    print(
        "Phase 2A legacy isolation PASS: "
        f"legacy_migrations={manifest['migration_count']} "
        f"active_migrations=0 lineage_sha256={manifest['lineage_sha256']}"
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (
        AssertionError,
        FileNotFoundError,
        json.JSONDecodeError,
        OSError,
        tomllib.TOMLDecodeError,
    ) as error:
        print(f"Phase 2A legacy isolation FAIL: {error}", file=sys.stderr)
        raise SystemExit(1)

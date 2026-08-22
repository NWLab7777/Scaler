#!/usr/bin/env python3
from __future__ import annotations

import argparse
import functools
import hashlib
import json
import os
import pathlib
import re
import subprocess
import sys
import tomllib

from generate_phase2a_legacy_lineage import (
    ACTIVE_MIGRATION_ROOT,
    EXPECTED_MIGRATION_COUNT,
    LEGACY_MIGRATION_ROOT,
    MANIFEST_PATH,
    PINNED_COMMIT,
    ROOT,
    build_manifest,
    git_bytes,
    render_manifest,
)


DEFAULT_ACTIVE_ROOT = ROOT / "neokai/supabase"
DEFAULT_WORKTREE_MIGRATIONS = ROOT / LEGACY_MIGRATION_ROOT
ORCHESTRATOR_PATHS = ROOT / "neokai/orchestrator-paths.json"
SUCCESSOR_AUTHORIZATION = (
    ROOT / "neokai/authorizations/phase2b-core.json"
)
APPROVED_PHASE2B_BASE_COMMIT = (
    "59dfce1d2c3fdaf95bc73f15df2d4d3a1600e32e"
)
PHASE2B_AUTHORIZATION_ID = "neokai-phase2b-core-bootstrap"
PHASE2B_MIGRATION_PATH = (
    "neokai/supabase/migrations/20260821130000_phase2b_core.sql"
)
PHASE2B_MIGRATION_SHA256: str | None = (
    "3a5bddaa228502522d347e4370ace663b7cc0fc89f1aa22f3887982bc5a95bcb"
)
PHASE2B_ENTITIES = (
    "Actor",
    "ActorBinding",
    "Mission",
    "Source",
    "SourceRevision",
    "ContextPacket",
    "RunReceipt",
    "ApprovalRequest",
    "ApprovalDecision",
    "ExecutionAuthorization",
)
PHASE2B_PROHIBITED_SCOPE = (
    "ConnectorBinding",
    "ProjectionBinding",
    "SyncRun",
    "SyncConflict",
    "external_connectors",
    "deployment",
    "remote_project_link",
    "edge_functions",
    "oauth",
    "storage",
    "mcp",
    "buzz",
    "grok",
    "github_mutation",
)
FORBIDDEN_INTEGRATION_IDENTIFIERS = (
    "connectorbinding",
    "connectorbindings",
    "projectionbinding",
    "projectionbindings",
    "syncrun",
    "syncruns",
    "syncconflict",
    "syncconflicts",
    "externalconnector",
    "externalconnectors",
)
FORBIDDEN_DYNAMIC_SQL = re.compile(
    r"\bexecute\b(?!\s+function\b)|\bformat\s*\(|\bchr\s*\(|u&[\"']|\\",
    re.IGNORECASE | re.MULTILINE,
)
SHA256_HEX = re.compile(r"[0-9a-f]{64}")
UUID_LITERAL = re.compile(
    r"(?<![0-9a-f])[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-"
    r"[0-9a-f]{4}-[0-9a-f]{12}(?![0-9a-f])",
    re.IGNORECASE,
)
ABSOLUTE_URL = re.compile(r"https?://[^\s\"'<>]+", re.IGNORECASE)
PROJECT_REF = re.compile(
    r"(?:project_ref|supabase_project_ref)[^\n]{0,160}?"
    r"[\"'= ]([a-z0-9]{20})(?![a-z0-9])",
    re.IGNORECASE,
)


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


@functools.lru_cache(maxsize=1)
def pinned_legacy_paths() -> tuple[str, ...]:
    paths = git_bytes(
        "ls-tree",
        "-r",
        "--name-only",
        PINNED_COMMIT,
        "--",
        "supabase",
        "apps/scaler-auth-onboarding",
        "ops/mac-studio",
    ).decode().splitlines()
    selected: list[str] = []
    for path in paths:
        pure_path = pathlib.PurePosixPath(path)
        if path == "supabase/config.toml":
            selected.append(path)
        elif path.startswith("supabase/migrations/"):
            selected.append(path)
        elif path.startswith("supabase/functions/"):
            selected.append(path)
        elif (
            pure_path.parent == pathlib.PurePosixPath("supabase")
            and pure_path.name.startswith("seed")
            and pure_path.suffix == ".sql"
        ):
            selected.append(path)
        elif path.startswith("apps/scaler-auth-onboarding/"):
            selected.append(path)
        elif path.startswith("ops/mac-studio/"):
            selected.append(path)
    return tuple(sorted(selected))


@functools.lru_cache(maxsize=1)
def pinned_legacy_config() -> dict:
    return tomllib.loads(
        git_bytes("show", f"{PINNED_COMMIT}:supabase/config.toml").decode()
    )


@functools.lru_cache(maxsize=1)
def legacy_forbidden_tokens() -> dict[str, str]:
    tokens: dict[str, str] = {}
    legacy_config = pinned_legacy_config()
    legacy_project_id = legacy_config.get("project_id")
    if isinstance(legacy_project_id, str) and legacy_project_id:
        tokens[legacy_project_id.lower()] = "project identifier"

    for path in pinned_legacy_paths():
        try:
            text = git_bytes("show", f"{PINNED_COMMIT}:{path}").decode()
        except UnicodeDecodeError:
            continue
        for value in UUID_LITERAL.findall(text):
            tokens[value.lower()] = "fixed UUID"
        for value in PROJECT_REF.findall(text):
            tokens[value.lower()] = "legacy project reference"
        for value in ABSOLUTE_URL.findall(text):
            lowered = value.lower().rstrip("),.;")
            if "supabase." in lowered or "vercel.app" in lowered:
                tokens[lowered] = "legacy endpoint"

    for path in pinned_legacy_paths():
        pure_path = pathlib.PurePosixPath(path)
        if (
            pure_path.parent == pathlib.PurePosixPath("supabase")
            and pure_path.name.startswith("seed")
            and pure_path.suffix == ".sql"
        ):
            tokens[pure_path.name.lower()] = "legacy seed"
    return tokens


@functools.lru_cache(maxsize=1)
def legacy_seed_fingerprints() -> set[str]:
    fingerprints: set[str] = set()
    for path in pinned_legacy_paths():
        pure_path = pathlib.PurePosixPath(path)
        if (
            pure_path.parent == pathlib.PurePosixPath("supabase")
            and pure_path.name.startswith("seed")
            and pure_path.suffix == ".sql"
        ):
            fingerprints.add(
                hashlib.sha256(
                    git_bytes("show", f"{PINNED_COMMIT}:{path}")
                ).hexdigest()
            )
    return fingerprints


def validate_active_path(active_root: pathlib.Path) -> list[pathlib.Path]:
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

    config_text = config_path.read_text(encoding="utf-8")
    config = tomllib.loads(config_text)
    project_id = config.get("project_id")
    if not isinstance(project_id, str) or not project_id:
        raise AssertionError("NeoKAI local project_id is missing")
    legacy_project_id = pinned_legacy_config().get("project_id")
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
    forbidden_seed_fingerprints = legacy_seed_fingerprints()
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
        if sha256_file(path) in forbidden_seed_fingerprints:
            violations.append(
                f"{path.relative_to(active_root)}: legacy seed content"
            )
        for token, kind in forbidden.items():
            if token and token in lowered:
                violations.append(f"{path.relative_to(active_root)}: {kind}")
    if violations:
        raise AssertionError(
            "forbidden legacy material entered the NeoKAI active path: "
            + ", ".join(sorted(set(violations)))
        )
    return active_migrations


def git_output(repository_root: pathlib.Path, *args: str) -> bytes:
    environment = os.environ.copy()
    for key in tuple(environment):
        if key.startswith("GIT_"):
            environment.pop(key)
    environment.update(
        {
            "GIT_CONFIG_GLOBAL": os.devnull,
            "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_NO_REPLACE_OBJECTS": "1",
        }
    )
    return subprocess.run(
        ["git", "-c", "core.hooksPath=/dev/null", "-C", str(repository_root), *args],
        check=True,
        env=environment,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    ).stdout


def validate_successor_legacy_unchanged(
    repository_root: pathlib.Path,
    base_commit: str,
) -> None:
    try:
        git_output(repository_root, "cat-file", "-e", f"{base_commit}^{{commit}}")
        base_paths = git_output(
            repository_root,
            "ls-tree",
            "-r",
            "-z",
            "--name-only",
            base_commit,
            "--",
            "supabase",
        ).decode().rstrip("\0").split("\0")
    except subprocess.CalledProcessError as error:
        raise AssertionError(
            "successor base commit or legacy tree cannot be verified"
        ) from error
    if base_paths == [""]:
        base_paths = []

    legacy_root = repository_root / "supabase"
    if not legacy_root.is_dir() or legacy_root.is_symlink():
        raise AssertionError("successor authorization cannot change root supabase")
    actual_paths = sorted(
        path.relative_to(repository_root).as_posix()
        for path in legacy_root.rglob("*")
        if path.is_file() or path.is_symlink()
    )
    if sorted(base_paths) != actual_paths:
        raise AssertionError("successor authorization cannot change root supabase")
    for relative_path in actual_paths:
        path = repository_root / relative_path
        if path.is_symlink():
            raise AssertionError("successor authorization cannot change root supabase")
        try:
            base_content = git_output(
                repository_root,
                "show",
                f"{base_commit}:{relative_path}",
            )
        except subprocess.CalledProcessError as error:
            raise AssertionError(
                "successor base commit or legacy tree cannot be verified"
            ) from error
        if path.read_bytes() != base_content:
            raise AssertionError(
                "successor authorization cannot change root supabase"
            )


def validate_successor_authorization(
    active_root: pathlib.Path,
    active_migrations: list[pathlib.Path],
    authorization_path: pathlib.Path,
    expected_migration_path: str,
    expected_migration_sha256: str,
    repository_root: pathlib.Path = ROOT,
    verify_legacy_tree: bool = True,
) -> dict:
    if not authorization_path.is_file() or authorization_path.is_symlink():
        raise AssertionError("Phase 2B successor authorization is missing or unsafe")
    resolved_authorization = authorization_path.resolve()
    resolved_repository = repository_root.resolve()
    if (
        resolved_authorization == resolved_repository
        or resolved_repository not in resolved_authorization.parents
    ):
        raise AssertionError("successor authorization escaped repository root")
    authorization_relative = authorization_path.relative_to(repository_root)
    path_cursor = repository_root
    for path_part in authorization_relative.parts:
        path_cursor = path_cursor / path_part
        if path_cursor.is_symlink():
            raise AssertionError("successor authorization path contains a symlink")

    authorization = json.loads(
        authorization_path.read_text(encoding="utf-8")
    )
    expected_keys = {
        "schema_version",
        "authorization_id",
        "phase",
        "base_commit",
        "successor_of",
        "migration_root",
        "authorized_migration_count",
        "authorized_migrations",
        "authorized_entities",
        "prohibited_scope",
        "remote_project_link_authorized",
        "deployment_authorized",
        "termination_condition",
        "preserves_phase2a_legacy_contract",
    }
    if set(authorization) != expected_keys:
        raise AssertionError("successor authorization fields are invalid")
    if (
        type(authorization.get("schema_version")) is not int
        or authorization["schema_version"] != 1
        or authorization.get("authorization_id") != PHASE2B_AUTHORIZATION_ID
        or authorization.get("phase") != "2B-Core"
        or authorization.get("base_commit") != APPROVED_PHASE2B_BASE_COMMIT
    ):
        raise AssertionError("successor authorization identity is invalid")
    if authorization.get("successor_of") != {
        "phase": "2A",
        "contract": "neokai/orchestrator-paths.json",
        "base_commit": APPROVED_PHASE2B_BASE_COMMIT,
    }:
        raise AssertionError("successor relationship is invalid")
    if authorization.get("migration_root") != ACTIVE_MIGRATION_ROOT:
        raise AssertionError("successor migration root is invalid")
    if expected_migration_path != PHASE2B_MIGRATION_PATH:
        raise AssertionError("successor migration anchor path is invalid")
    if SHA256_HEX.fullmatch(expected_migration_sha256) is None:
        raise AssertionError("successor migration anchor SHA-256 is invalid")

    authorized_count = authorization.get("authorized_migration_count")
    authorized_migrations = authorization.get("authorized_migrations")
    if (
        type(authorized_count) is not int
        or authorized_count != 1
        or not isinstance(authorized_migrations, list)
        or len(authorized_migrations) != authorized_count
        or len(active_migrations) != authorized_count
    ):
        raise AssertionError("successor migration count is invalid")
    if authorization.get("authorized_entities") != list(PHASE2B_ENTITIES):
        raise AssertionError("successor entity scope is invalid")
    if authorization.get("prohibited_scope") != list(PHASE2B_PROHIBITED_SCOPE):
        raise AssertionError("successor prohibited scope is invalid")
    for key in (
        "remote_project_link_authorized",
        "deployment_authorized",
    ):
        if type(authorization.get(key)) is not bool or authorization[key] is not False:
            raise AssertionError(f"successor authorization flag is invalid: {key}")
    if (
        type(authorization.get("preserves_phase2a_legacy_contract")) is not bool
        or authorization["preserves_phase2a_legacy_contract"] is not True
    ):
        raise AssertionError("successor legacy preservation flag is invalid")
    if authorization.get("termination_condition") != (
        "superseded by an approved Phase 2C authorization"
    ):
        raise AssertionError("successor termination condition is invalid")

    expected_paths: list[str] = []
    for entry in authorized_migrations:
        if not isinstance(entry, dict) or set(entry) != {"path", "sha256"}:
            raise AssertionError("successor migration entry is invalid")
        path_value = entry.get("path")
        digest_value = entry.get("sha256")
        if not isinstance(path_value, str) or not isinstance(digest_value, str):
            raise AssertionError("successor migration entry types are invalid")
        pure_path = pathlib.PurePosixPath(path_value)
        if (
            pure_path.is_absolute()
            or ".." in pure_path.parts
            or str(pure_path.parent) != ACTIVE_MIGRATION_ROOT
            or pure_path.suffix != ".sql"
        ):
            raise AssertionError("successor migration path is invalid")
        if SHA256_HEX.fullmatch(digest_value) is None:
            raise AssertionError("successor migration SHA-256 is invalid")
        if (
            path_value != expected_migration_path
            or digest_value != expected_migration_sha256
        ):
            raise AssertionError("successor migration is not independently anchored")
        expected_paths.append(path_value)
    if expected_paths != sorted(set(expected_paths)):
        raise AssertionError("successor migration paths are not unique and sorted")

    actual_entries: list[tuple[str, pathlib.Path]] = []
    for migration_path in active_migrations:
        try:
            relative_path = migration_path.resolve().relative_to(
                repository_root.resolve()
            )
        except ValueError as error:
            raise AssertionError(
                "successor migration escaped repository root"
            ) from error
        actual_entries.append((relative_path.as_posix(), migration_path))
    actual_entries.sort()
    if [path for path, _ in actual_entries] != expected_paths:
        raise AssertionError("successor migration paths do not match authorization")

    authorized_by_path = {
        entry["path"]: entry["sha256"] for entry in authorized_migrations
    }
    for path_value, migration_path in actual_entries:
        if sha256_file(migration_path) != authorized_by_path[path_value]:
            raise AssertionError("successor migration content hash changed")
        sql = migration_path.read_text(encoding="utf-8")
        collapsed_sql = re.sub(r"[^a-z0-9]+", "", sql.lower())
        if any(
            identifier in collapsed_sql
            for identifier in FORBIDDEN_INTEGRATION_IDENTIFIERS
        ) or FORBIDDEN_DYNAMIC_SQL.search(sql):
            raise AssertionError("Phase 2B-Integration DDL is forbidden")

    if verify_legacy_tree:
        validate_successor_legacy_unchanged(
            repository_root,
            APPROVED_PHASE2B_BASE_COMMIT,
        )
    return authorization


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
        "supabase_workdir": ".",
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
        "supabase_workdir": "neokai",
        "migration_root": ACTIVE_MIGRATION_ROOT,
        "ownership": "neokai_dev_scaler",
        "authorized_migration_count": 0,
        "remote_project_link_authorized": False,
        "deployment_authorized": False,
    }
    if active != expected_active:
        raise AssertionError("orchestrator active ownership contract changed")
    for lane in (legacy, active):
        derived_migration_root = str(
            pathlib.PurePosixPath(lane["supabase_workdir"])
            / "supabase"
            / "migrations"
        )
        if derived_migration_root != lane["migration_root"]:
            raise AssertionError(
                "orchestrator Supabase workdir does not own its migration root"
            )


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
    override_mode = (
        args.manifest != MANIFEST_PATH
        or args.worktree_migrations_root != DEFAULT_WORKTREE_MIGRATIONS
        or args.active_root != DEFAULT_ACTIVE_ROOT
        or args.skip_orchestrator_contract
        or args.orchestrator_contract != ORCHESTRATOR_PATHS
    )
    if args.active_root != DEFAULT_ACTIVE_ROOT and not args.skip_orchestrator_contract:
        raise AssertionError(
            "custom active roots require negative-test isolation"
        )
    if args.skip_orchestrator_contract and args.active_root == DEFAULT_ACTIVE_ROOT:
        raise AssertionError(
            "the repository active path cannot skip its orchestrator contract"
        )

    manifest = validate_manifest_and_worktree(
        args.manifest,
        args.worktree_migrations_root,
    )
    active_migrations = validate_active_path(args.active_root)
    successor_phase: str | None = None
    if active_migrations:
        if args.active_root != DEFAULT_ACTIVE_ROOT:
            raise AssertionError(
                "custom active migrations are never successor-authorized"
            )
        if PHASE2B_MIGRATION_SHA256 is None:
            raise AssertionError(
                "Phase 2B successor migration digest is not anchored"
            )
        successor = validate_successor_authorization(
            args.active_root,
            active_migrations,
            SUCCESSOR_AUTHORIZATION,
            PHASE2B_MIGRATION_PATH,
            PHASE2B_MIGRATION_SHA256,
        )
        successor_phase = successor["phase"]
    elif SUCCESSOR_AUTHORIZATION.exists() and args.active_root == DEFAULT_ACTIVE_ROOT:
        raise AssertionError(
            "successor authorization requires its active migration"
        )
    if not args.skip_orchestrator_contract:
        validate_orchestrator_contract(args.orchestrator_contract)
    if override_mode:
        raise AssertionError(
            "negative-test overrides cannot produce a successful result"
        )
    if successor_phase is not None:
        print(
            "Phase 2A legacy isolation PASS: "
            f"legacy_migrations={manifest['migration_count']} "
            f"successor_phase={successor_phase} "
            f"active_migrations={len(active_migrations)} "
            f"lineage_sha256={manifest['lineage_sha256']}"
        )
        return 0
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

#!/usr/bin/env python3
from __future__ import annotations

import hashlib
import json
import pathlib
import shutil
import subprocess
import sys
import tempfile
import uuid


ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))

from check_phase2a_legacy_isolation import (  # noqa: E402
    ACTIVE_MIGRATION_ROOT,
    APPROVED_PHASE2B_BASE_COMMIT,
    PHASE2B_AUTHORIZATION_ID,
    PHASE2B_ENTITIES,
    PHASE2B_MIGRATION_PATH,
    PHASE2B_PROHIBITED_SCOPE,
    legacy_forbidden_tokens,
    validate_active_path,
    validate_successor_authorization,
    validate_successor_legacy_unchanged,
)


MIGRATION_NAME = pathlib.PurePosixPath(PHASE2B_MIGRATION_PATH).name


def sha256_file(path: pathlib.Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def write_json(path: pathlib.Path, value: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2) + "\n", encoding="utf-8")


def authorization_for(migration_path: pathlib.Path) -> dict:
    relative_path = pathlib.PurePosixPath(ACTIVE_MIGRATION_ROOT) / MIGRATION_NAME
    return {
        "schema_version": 1,
        "authorization_id": PHASE2B_AUTHORIZATION_ID,
        "phase": "2B-Core",
        "base_commit": APPROVED_PHASE2B_BASE_COMMIT,
        "successor_of": {
            "phase": "2A",
            "contract": "neokai/orchestrator-paths.json",
            "base_commit": APPROVED_PHASE2B_BASE_COMMIT,
        },
        "migration_root": ACTIVE_MIGRATION_ROOT,
        "authorized_migration_count": 1,
        "authorized_migrations": [
            {
                "path": relative_path.as_posix(),
                "sha256": sha256_file(migration_path),
            }
        ],
        "authorized_entities": list(PHASE2B_ENTITIES),
        "prohibited_scope": list(PHASE2B_PROHIBITED_SCOPE),
        "remote_project_link_authorized": False,
        "deployment_authorized": False,
        "termination_condition": (
            "superseded by an approved Phase 2C authorization"
        ),
        "preserves_phase2a_legacy_contract": True,
    }


class Fixture:
    def __init__(self, root: pathlib.Path) -> None:
        self.root = root
        self.active_root = root / "neokai/supabase"
        self.migrations_root = self.active_root / "migrations"
        self.authorization_path = (
            root / "neokai/authorizations/phase2b-core.json"
        )
        self.migrations_root.mkdir(parents=True)
        shutil.copy2(
            ROOT / "neokai/supabase/config.toml",
            self.active_root / "config.toml",
        )
        self.migration_path = self.migrations_root / MIGRATION_NAME
        self.migration_path.write_text("select 1;\n", encoding="utf-8")
        self.anchor_sha256 = sha256_file(self.migration_path)
        self.authorization = authorization_for(self.migration_path)
        self.save_authorization()

    def save_authorization(self) -> None:
        write_json(self.authorization_path, self.authorization)

    def validate(self) -> None:
        active_migrations = validate_active_path(self.active_root)
        validate_successor_authorization(
            self.active_root,
            active_migrations,
            self.authorization_path,
            PHASE2B_MIGRATION_PATH,
            self.anchor_sha256,
            repository_root=self.root,
            verify_legacy_tree=False,
        )


def expect_failure(name: str, expected_message: str, mutate) -> None:
    with tempfile.TemporaryDirectory(prefix=f"phase2b-{name}-") as directory:
        fixture = Fixture(pathlib.Path(directory))
        mutate(fixture)
        try:
            fixture.validate()
        except AssertionError as error:
            if expected_message not in str(error):
                raise AssertionError(
                    f"negative case failed for wrong reason: {name}: {error}"
                ) from error
            return
        raise AssertionError(f"negative case unexpectedly passed: {name}")


def test_legacy_tree_change() -> None:
    with tempfile.TemporaryDirectory(prefix="phase2b-legacy-drift-") as directory:
        repository = pathlib.Path(directory)
        migration = repository / "supabase/migrations/legacy.sql"
        migration.parent.mkdir(parents=True)
        migration.write_text("select 1;\n", encoding="utf-8")
        (repository / ".gitignore").write_text(
            "supabase/*.ignored\n",
            encoding="utf-8",
        )
        subprocess.run(
            ["git", "init", "-q", str(repository)],
            check=True,
        )
        subprocess.run(
            ["git", "-C", str(repository), "config", "user.name", "Phase2B Test"],
            check=True,
        )
        subprocess.run(
            [
                "git",
                "-C",
                str(repository),
                "config",
                "user.email",
                "phase2b-test@example.invalid",
            ],
            check=True,
        )
        subprocess.run(
            [
                "git",
                "-C",
                str(repository),
                "add",
                ".gitignore",
                "supabase/migrations/legacy.sql",
            ],
            check=True,
        )
        subprocess.run(
            ["git", "-C", str(repository), "commit", "-qm", "legacy baseline"],
            check=True,
        )
        base_commit = subprocess.run(
            ["git", "-C", str(repository), "rev-parse", "HEAD"],
            check=True,
            text=True,
            stdout=subprocess.PIPE,
        ).stdout.strip()
        validate_successor_legacy_unchanged(repository, base_commit)
        migration.write_text("select 2;\n", encoding="utf-8")
        try:
            validate_successor_legacy_unchanged(repository, base_commit)
        except AssertionError as error:
            if "cannot change root supabase" not in str(error):
                raise
        else:
            raise AssertionError("legacy migration drift unexpectedly passed")

        migration.write_text("select 1;\n", encoding="utf-8")
        ignored = repository / "supabase/local.ignored"
        ignored.write_text("not allowed\n", encoding="utf-8")
        try:
            validate_successor_legacy_unchanged(repository, base_commit)
        except AssertionError as error:
            if "cannot change root supabase" not in str(error):
                raise
            return
        raise AssertionError("ignored legacy addition unexpectedly passed")


def test_cli_override_cannot_succeed() -> None:
    with tempfile.TemporaryDirectory(prefix="phase2b-cli-override-") as directory:
        active_root = pathlib.Path(directory) / "active"
        (active_root / "migrations").mkdir(parents=True)
        shutil.copy2(
            ROOT / "neokai/supabase/config.toml",
            active_root / "config.toml",
        )
        result = subprocess.run(
            [
                sys.executable,
                str(ROOT / "scripts/check_phase2a_legacy_isolation.py"),
                "--active-root",
                str(active_root),
                "--skip-orchestrator-contract",
            ],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
            text=True,
        )
        if (
            result.returncode != 1
            or "negative-test overrides cannot produce" not in result.stderr
        ):
            raise AssertionError(
                "negative-test CLI override did not fail closed"
            )


def symlink_authorization_parent(fixture: Fixture) -> None:
    authorization = fixture.authorization_path.read_bytes()
    fixture.authorization_path.unlink()
    fixture.authorization_path.parent.rmdir()
    alternate = fixture.root / "alternate-authorizations"
    alternate.mkdir()
    (alternate / "phase2b-core.json").write_bytes(authorization)
    fixture.authorization_path.parent.symlink_to(
        alternate,
        target_is_directory=True,
    )


def replace_migration_and_reauthorize(fixture: Fixture, sql: str) -> None:
    fixture.migration_path.write_text(sql, encoding="utf-8")
    fixture.anchor_sha256 = sha256_file(fixture.migration_path)
    fixture.authorization["authorized_migrations"] = [
        {
            "path": PHASE2B_MIGRATION_PATH,
            "sha256": fixture.anchor_sha256,
        }
    ]
    fixture.save_authorization()


def main() -> int:
    cases = [
        (
            "missing-authorization",
            "missing or unsafe",
            lambda fixture: fixture.authorization_path.unlink(),
        ),
        (
            "wrong-base",
            "identity is invalid",
            lambda fixture: (
                fixture.authorization.__setitem__("base_commit", "0" * 40),
                fixture.save_authorization(),
            ),
        ),
        (
            "count-mismatch",
            "count is invalid",
            lambda fixture: (
                fixture.authorization.__setitem__(
                    "authorized_migration_count", 2
                ),
                fixture.save_authorization(),
            ),
        ),
        (
            "successor-mismatch",
            "relationship is invalid",
            lambda fixture: (
                fixture.authorization.__setitem__(
                    "successor_of",
                    {
                        "phase": "2A",
                        "contract": "other.json",
                        "base_commit": APPROVED_PHASE2B_BASE_COMMIT,
                    },
                ),
                fixture.save_authorization(),
            ),
        ),
        (
            "entity-scope",
            "entity scope is invalid",
            lambda fixture: (
                fixture.authorization.__setitem__(
                    "authorized_entities",
                    list(PHASE2B_ENTITIES[:-1]),
                ),
                fixture.save_authorization(),
            ),
        ),
        (
            "prohibited-scope",
            "prohibited scope is invalid",
            lambda fixture: (
                fixture.authorization.__setitem__(
                    "prohibited_scope",
                    list(PHASE2B_PROHIBITED_SCOPE[:-1]),
                ),
                fixture.save_authorization(),
            ),
        ),
        (
            "legacy-preservation-type",
            "legacy preservation flag is invalid",
            lambda fixture: (
                fixture.authorization.__setitem__(
                    "preserves_phase2a_legacy_contract", 1
                ),
                fixture.save_authorization(),
            ),
        ),
        (
            "termination-condition",
            "termination condition is invalid",
            lambda fixture: (
                fixture.authorization.__setitem__(
                    "termination_condition", "never"
                ),
                fixture.save_authorization(),
            ),
        ),
        (
            "extra-field",
            "fields are invalid",
            lambda fixture: (
                fixture.authorization.__setitem__("unexpected", True),
                fixture.save_authorization(),
            ),
        ),
        (
            "path-mismatch",
            "independently anchored",
            lambda fixture: (
                fixture.authorization["authorized_migrations"][0].__setitem__(
                    "path",
                    f"{ACTIVE_MIGRATION_ROOT}/renamed.sql",
                ),
                fixture.save_authorization(),
            ),
        ),
        (
            "sha-mismatch",
            "independently anchored",
            lambda fixture: (
                fixture.authorization["authorized_migrations"][0].__setitem__(
                    "sha256", "0" * 64
                ),
                fixture.save_authorization(),
            ),
        ),
        (
            "content-drift",
            "content hash changed",
            lambda fixture: fixture.migration_path.write_text(
                "select 2;\n",
                encoding="utf-8",
            ),
        ),
        (
            "second-migration",
            "count is invalid",
            lambda fixture: (
                fixture.migrations_root / "20260821130001_unauthorized.sql"
            ).write_text("select 2;\n", encoding="utf-8"),
        ),
        (
            "remote-enabled",
            "flag is invalid",
            lambda fixture: (
                fixture.authorization.__setitem__(
                    "remote_project_link_authorized", True
                ),
                fixture.save_authorization(),
            ),
        ),
        (
            "deployment-enabled",
            "flag is invalid",
            lambda fixture: (
                fixture.authorization.__setitem__(
                    "deployment_authorized", True
                ),
                fixture.save_authorization(),
            ),
        ),
        (
            "connector-ddl",
            "Integration DDL is forbidden",
            lambda fixture: replace_migration_and_reauthorize(
                fixture,
                "create table connector_bindings(id bigint);\n",
            ),
        ),
        (
            "external-connector-ddl",
            "Integration DDL is forbidden",
            lambda fixture: replace_migration_and_reauthorize(
                fixture,
                "create table external_connectors(id bigint);\n",
            ),
        ),
        (
            "dynamic-connector-ddl",
            "Integration DDL is forbidden",
            lambda fixture: replace_migration_and_reauthorize(
                fixture,
                "do $$ begin execute 'connector_' || 'bindings'; end $$;\n",
            ),
        ),
        (
            "unicode-connector-ddl",
            "Integration DDL is forbidden",
            lambda fixture: replace_migration_and_reauthorize(
                fixture,
                'create table U&"connector\\005Fbindings"(id bigint);\n',
            ),
        ),
        (
            "psql-generated-ddl",
            "Integration DDL is forbidden",
            lambda fixture: replace_migration_and_reauthorize(
                fixture,
                "select 'create table ' || 'connector_' || 'bindings(id int)'"
                " \\gexec\n",
            ),
        ),
        (
            "seed",
            "seed SQL",
            lambda fixture: (fixture.active_root / "seed.sql").write_text(
                "select 1;\n",
                encoding="utf-8",
            ),
        ),
        (
            "legacy-identifier",
            "forbidden legacy material",
            lambda fixture: (fixture.active_root / "leak.txt").write_text(
                next(iter(legacy_forbidden_tokens())) + "\n",
                encoding="utf-8",
            ),
        ),
        (
            "endpoint",
            "absolute endpoint",
            lambda fixture: (fixture.active_root / "endpoint.txt").write_text(
                "https://" + "example.invalid\n",
                encoding="utf-8",
            ),
        ),
        (
            "uuid",
            "hard-coded UUID",
            lambda fixture: (fixture.active_root / "uuid.txt").write_text(
                str(uuid.uuid4()) + "\n",
                encoding="utf-8",
            ),
        ),
        (
            "integer-boolean",
            "flag is invalid",
            lambda fixture: (
                fixture.authorization.__setitem__(
                    "remote_project_link_authorized", 0
                ),
                fixture.save_authorization(),
            ),
        ),
        (
            "path-escape",
            "path is invalid",
            lambda fixture: (
                fixture.authorization["authorized_migrations"][0].__setitem__(
                    "path", "../escape.sql"
                ),
                fixture.save_authorization(),
            ),
        ),
        (
            "symlink",
            "symlinks are forbidden",
            lambda fixture: (
                fixture.active_root / "linked-config.toml"
            ).symlink_to(fixture.active_root / "config.toml"),
        ),
        (
            "authorization-parent-symlink",
            "path contains a symlink",
            symlink_authorization_parent,
        ),
    ]
    for name, expected_message, mutate in cases:
        expect_failure(name, expected_message, mutate)
    test_legacy_tree_change()
    test_cli_override_cannot_succeed()

    with tempfile.TemporaryDirectory(prefix="phase2b-valid-") as directory:
        Fixture(pathlib.Path(directory)).validate()
    print(f"Phase 2B successor authorization tests PASS: cases={len(cases) + 3}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

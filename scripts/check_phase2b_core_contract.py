#!/usr/bin/env python3
from __future__ import annotations

import pathlib
import re
import sys

from check_phase2a_legacy_isolation import (
    ABSOLUTE_URL,
    DEFAULT_ACTIVE_ROOT,
    EXPECTED_MIGRATION_COUNT,
    FORBIDDEN_INTEGRATION_IDENTIFIERS,
    PHASE2B_ENTITIES,
    PHASE2B_MIGRATION_PATH,
    PHASE2B_MIGRATION_SHA256,
    SUCCESSOR_AUTHORIZATION,
    UUID_LITERAL,
    validate_active_path,
    validate_manifest_and_worktree,
    validate_successor_authorization,
)
from generate_phase2a_legacy_lineage import (
    MANIFEST_PATH,
    ROOT,
)


EXPECTED_TABLES = {
    "actors",
    "actor_bindings",
    "missions",
    "sources",
    "source_revisions",
    "context_packets",
    "run_receipts",
    "approval_requests",
    "approval_decisions",
    "execution_authorizations",
}
APPEND_ONLY_TABLES = {
    "source_revisions",
    "context_packets",
    "run_receipts",
    "approval_requests",
    "approval_decisions",
    "execution_authorizations",
}


def main() -> int:
    manifest = validate_manifest_and_worktree(
        MANIFEST_PATH,
        ROOT / "supabase/migrations",
    )
    if manifest["migration_count"] != EXPECTED_MIGRATION_COUNT:
        raise AssertionError("legacy migration count changed")

    active_migrations = validate_active_path(DEFAULT_ACTIVE_ROOT)
    if len(active_migrations) != 1:
        raise AssertionError("Phase 2B-Core requires exactly one active migration")
    if PHASE2B_MIGRATION_SHA256 is None:
        raise AssertionError("Phase 2B-Core migration digest is not anchored")
    authorization = validate_successor_authorization(
        DEFAULT_ACTIVE_ROOT,
        active_migrations,
        SUCCESSOR_AUTHORIZATION,
        PHASE2B_MIGRATION_PATH,
        PHASE2B_MIGRATION_SHA256,
    )
    if authorization["authorized_entities"] != list(PHASE2B_ENTITIES):
        raise AssertionError("authorized entity scope changed")

    migration_path = ROOT / PHASE2B_MIGRATION_PATH
    sql = migration_path.read_text(encoding="utf-8")
    lowered = sql.lower()
    collapsed = re.sub(r"[^a-z0-9]+", "", lowered)
    if UUID_LITERAL.search(sql) or ABSOLUTE_URL.search(sql):
        raise AssertionError("fixed identifier or endpoint entered core migration")
    if any(
        token in collapsed for token in FORBIDDEN_INTEGRATION_IDENTIFIERS
    ):
        raise AssertionError("Phase 2B-Integration identifier entered migration")
    for forbidden in (
        "create role",
        "service_role",
        "authenticated",
        "supabase/migrations",
        "schema_paths",
        "seed.sql",
        "insert into auth.",
    ):
        if forbidden in lowered:
            raise AssertionError(f"forbidden core migration token: {forbidden}")

    created_tables = set(
        re.findall(
            r"\bcreate\s+table\s+neokai\.([a-z][a-z0-9_]*)",
            lowered,
        )
    )
    if created_tables != EXPECTED_TABLES:
        raise AssertionError(
            "core table scope mismatch: "
            f"added={sorted(created_tables - EXPECTED_TABLES)} "
            f"missing={sorted(EXPECTED_TABLES - created_tables)}"
        )
    for table in sorted(EXPECTED_TABLES):
        if f"alter table neokai.{table} enable row level security;" not in lowered:
            raise AssertionError(f"RLS contract missing for {table}")
    for table in sorted(APPEND_ONLY_TABLES):
        trigger_pattern = re.compile(
            rf"create\s+trigger\s+[a-z0-9_]+\s+"
            rf"before\s+update\s+or\s+delete\s+on\s+neokai\.{table}\b"
        )
        if trigger_pattern.search(lowered) is None:
            raise AssertionError(f"append-only trigger missing for {table}")

    print(
        "Phase 2B-Core contract PASS: "
        f"legacy_migrations={EXPECTED_MIGRATION_COUNT} "
        "active_migrations=1 seeds=0 tables=10"
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (AssertionError, FileNotFoundError, OSError, ValueError) as error:
        print(f"Phase 2B-Core contract FAIL: {error}", file=sys.stderr)
        raise SystemExit(1)

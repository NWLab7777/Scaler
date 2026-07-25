#!/usr/bin/env python3
from __future__ import annotations

import hashlib
import itertools
import pathlib
import sys


ROOT = pathlib.Path(__file__).resolve().parents[1]
MIGRATION = ROOT / "supabase/migrations/202607250003_ac02_mcp_access_matrix.sql"
SEED = ROOT / "supabase/seed_ac02_mcp_access_matrix.sql"
ACCEPTANCE = ROOT / "tests/ac02_mcp_access_acceptance.sql"


def require(text: str, token: str, source: pathlib.Path) -> None:
    if token.lower() not in text.lower():
        raise AssertionError(f"{source.relative_to(ROOT)} is missing {token!r}")


def main() -> int:
    migration = MIGRATION.read_text(encoding="utf-8")
    seed = SEED.read_text(encoding="utf-8")
    acceptance = ACCEPTANCE.read_text(encoding="utf-8")
    capabilities = ("query", "propose", "edit_candidate", "request_approval", "approve")
    grant_states = ("active", "expired", "future", "revoked")
    actor_kinds = ("human", "agent")
    fixtures = list(itertools.product(capabilities, grant_states, actor_kinds))

    if len(fixtures) != 40 or len(set(fixtures)) != 40:
        raise AssertionError("dimension product is not exactly 40 unique fixtures")
    allows = [cell for cell in fixtures if cell[1] == "active" and not (cell[0] == "approve" and cell[2] == "agent")]
    if len(allows) != 9:
        raise AssertionError("active grants do not produce exactly 9 allowed cells")

    for source, text in ((MIGRATION, migration), (SEED, seed), (ACCEPTANCE, acceptance)):
        if text.count("$$") % 2:
            raise AssertionError(f"{source.relative_to(ROOT)} has unbalanced dollar quotes")

    for token in (
        "create table scaler.capability_grants",
        "create table scaler.access_decisions",
        "create table scaler.query_executions",
        "create function scaler.execute_mcp_access_fixture_case",
        "create function scaler.validate_access_decision",
        "create function scaler.validate_query_execution",
        "agents can never receive approve capability",
        "evaluated_before_retrieval boolean not null check (evaluated_before_retrieval)",
    ):
        require(migration, token, MIGRATION)
    for token in (
        "(1, 'query')",
        "(5, 'approve')",
        "(1, 'active')",
        "(4, 'revoked')",
        "agent_approve_prohibited",
    ):
        require(seed, token, SEED)
    for token in (
        "actual <> 40",
        "actual <> 9",
        "actual <> 31",
        "a denied request executed retrieval or returned a row",
        "one or more MCP fixtures changed the graph",
        "database accepted a direct agent approve grant",
    ):
        require(acceptance, token, ACCEPTANCE)

    contract_hash = hashlib.sha256("\n".join(":".join(cell) for cell in fixtures).encode()).hexdigest()
    print(
        "AC02.2 contract preflight PASS: "
        f"fixtures={len(fixtures)} allows={len(allows)} denies={len(fixtures) - len(allows)} "
        f"dimension_product_hash={contract_hash}"
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except AssertionError as error:
        print(f"AC02.2 contract preflight FAIL: {error}", file=sys.stderr)
        raise SystemExit(1)

#!/usr/bin/env python3
from __future__ import annotations

import hashlib
import itertools
import pathlib
import sys


ROOT = pathlib.Path(__file__).resolve().parents[1]
MIGRATION = ROOT / "supabase/migrations/202607250002_ac02_approval_lifecycle.sql"
SEED = ROOT / "supabase/seed_ac02_approval_matrix.sql"
ACCEPTANCE = ROOT / "tests/ac02_approval_matrix_acceptance.sql"


def require(text: str, token: str, source: pathlib.Path) -> None:
    if token.lower() not in text.lower():
        raise AssertionError(f"{source.relative_to(ROOT)} is missing {token!r}")


def main() -> int:
    migration = MIGRATION.read_text(encoding="utf-8")
    seed = SEED.read_text(encoding="utf-8")
    acceptance = ACCEPTANCE.read_text(encoding="utf-8")

    bands = ("reference", "operational", "core", "major", "critical")
    owners = ("owner", "ceo", "cto")
    booleans = (False, True)
    overlays = ("none", "risk", "domain", "risk_and_domain")
    configurations = list(
        itertools.product(bands, owners, booleans, booleans, overlays, overlays, overlays)
    )
    if len(configurations) != 3840 or len(set(configurations)) != 3840:
        raise AssertionError("dimension product is not exactly 3,840 unique configurations")
    decisions = [(configuration, mode) for configuration in configurations for mode in ("complete", "first_actor_omitted")]
    if len(decisions) != 7680:
        raise AssertionError("fixture modes do not produce exactly 7,680 decisions")

    for source, text in ((MIGRATION, migration), (SEED, seed), (ACCEPTANCE, acceptance)):
        if text.count("$$") % 2:
            raise AssertionError(f"{source.relative_to(ROOT)} has unbalanced dollar quotes")

    for token in (
        "create table scaler.approval_decision_table",
        "create table scaler.approval_requirement_snapshots",
        "create function scaler.approval_requirements(",
        "create function scaler.required_actors_satisfied(",
        "create function scaler.execute_approval_matrix_case(",
        "cross_review_must_differ_from_owner",
        "first_actor_omitted",
    ):
        require(migration, token, MIGRATION)
    for token in (
        "(30, 'reference')",
        "(50, 'operational')",
        "(70, 'core')",
        "(85, 'major')",
        "(95, 'critical')",
        "configuration_count = 3840",
        "decision_count = 7680",
    ):
        require(migration + seed, token, SEED)
    for token in (
        "actual <> 3840",
        "actual <> 7680",
        "registered requirement expectations differ from independent policy derivation",
        "a denied transition changed authoritative target state",
        "more than one vote for a transition",
        "registered decision hashes is not reproducible",
    ):
        require(acceptance, token, ACCEPTANCE)

    contract_hash = hashlib.sha256("\n".join(map(str, configurations)).encode()).hexdigest()
    print(
        "AC02.1 contract preflight PASS: "
        f"configurations={len(configurations)} decisions={len(decisions)} "
        f"dimension_product_hash={contract_hash}"
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except AssertionError as error:
        print(f"AC02.1 contract preflight FAIL: {error}", file=sys.stderr)
        raise SystemExit(1)

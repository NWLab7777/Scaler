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
    "mission_state_events",
    "source_state_events",
    "context_packets",
    "run_receipts",
    "approval_requests",
    "approval_decisions",
    "execution_authorizations",
}
APPEND_ONLY_TABLES = {
    "source_revisions",
    "mission_state_events",
    "source_state_events",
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
    table_contracts = {
        "actor_bindings": (
            "verified_by_actor_id uuid references neokai.actors(id)",
            "verification_evidence_sha256 text",
            "verification_method text",
        ),
        "missions": (
            "created_by_actor_id uuid not null references neokai.actors(id)",
            "bootstrap_evidence_hash text",
        ),
        "sources": (
            "created_by_actor_id uuid not null references neokai.actors(id)",
            "bootstrap_evidence_hash text",
        ),
        "source_revisions": (
            "created_by_actor_id uuid not null references neokai.actors(id)",
            "proposal_hash text not null",
            "approval_decision_id uuid",
            "bootstrap_evidence_hash text",
        ),
        "mission_state_events": ("approval_decision_id uuid",),
        "source_state_events": ("approval_decision_id uuid",),
        "context_packets": (
            "approved_source_revision_ids uuid[] not null",
            "candidate_source_revision_ids uuid[] not null",
        ),
        "run_receipts": (
            "actions jsonb not null",
            "artifacts jsonb not null",
            "verification jsonb not null",
            "external_changes jsonb not null",
            "failures jsonb not null",
            "next_state jsonb not null",
            "authority_context jsonb not null",
        ),
        "approval_decisions": (
            "actor_binding_id uuid not null references neokai.actor_bindings(id)",
            "actor_binding_verification_evidence_sha256 text not null",
            "context_packet_id uuid not null references neokai.context_packets(id)",
            "context_packet_hash text not null",
            "authority_mode neokai.authority_mode not null",
            "single_human_exception_required boolean not null",
            "authority_snapshot_hash text not null",
        ),
        "approval_requests": (
            "request_version bigint not null",
            "approved_human_actor_ids uuid[] not null",
            "required_quorum integer not null",
            "independent_review_required_before_execution boolean not null",
            "review_timing text not null",
            "authority_snapshot_hash text not null",
        ),
        "execution_authorizations": (
            "approval_actor_binding_id uuid not null references neokai.actor_bindings(id)",
            "binding_verification_evidence_sha256 text not null",
            "authority_mode neokai.authority_mode not null",
            "single_human_exception_required boolean not null",
            "authority_snapshot_hash text not null",
        ),
    }
    for table, required_contracts in table_contracts.items():
        match = re.search(
            rf"\bcreate\s+table\s+neokai\.{table}\s*\((.*?)\n\);",
            lowered,
            re.DOTALL,
        )
        if match is None:
            raise AssertionError(f"cannot inspect table contract: {table}")
        for required_contract in required_contracts:
            if required_contract not in match.group(1):
                raise AssertionError(
                    f"{table} contract missing: {required_contract}"
                )
    for required_contract in (
        "authoritative_source_state_hash",
        "authoritative_approval_state_hash",
        "mission_state_events",
        "source_state_events",
        "source revision must succeed the current source head",
        "context packet authoritative source state is stale",
        "context packet authoritative approval state is stale",
        "approval request packet and target missions differ",
        "approved bootstrap state requires approved founder evidence",
        "source_revision_proposal_hash",
        "state_event_proposal_hash",
        "run_receipts_a_authorization",
        "only the approved founder may create an approval decision",
        "submitted human binding is not active and verified",
        "approval request authority snapshot mismatch",
        "approval decision authority lineage mismatch",
        "execution authorization authority lineage mismatch",
        "run receipt submitted authority context mismatch",
    ):
        if required_contract not in lowered:
            raise AssertionError(
                f"Phase 2B.1 closure contract missing: {required_contract}"
            )

    acceptance_sql = (
        ROOT / "tests/phase2b/core_acceptance.sql"
    ).read_text(encoding="utf-8").lower()
    for adversarial_case in (
        "non-founder human approval",
        "approved bootstrap requires designated founder",
        "candidate founder governance approval",
        "rejected founder governance approval",
        "deferred founder governance approval",
        "retracted founder governance approval",
        "superseded founder governance approval",
        "approved binding without verification provenance",
        "candidate actor binding approval",
        "retracted actor binding approval",
        "expired actor binding approval",
        "mismatched actor binding approval",
        "altered approved human actor set",
        "altered required quorum",
        "altered independent review requirement",
        "altered review timing",
        "altered authority snapshot hash",
        "execution authorization authority snapshot mismatch",
        "execution authorization approval binding mismatch",
        "execution authorization binding evidence mismatch",
        "execution authorization exception lineage mismatch",
        "run receipt authority snapshot mismatch",
        "run receipt approval binding mismatch",
        "run receipt binding evidence mismatch",
        "run receipt exception lineage mismatch",
        "critical authorization receipt exception propagation",
    ):
        if adversarial_case not in acceptance_sql:
            raise AssertionError(
                f"authority adversarial case missing: {adversarial_case}"
            )

    print(
        "Phase 2B-Core contract PASS: "
        f"legacy_migrations={EXPECTED_MIGRATION_COUNT} "
        "active_migrations=1 seeds=0 tables=12"
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (AssertionError, FileNotFoundError, OSError, ValueError) as error:
        print(f"Phase 2B-Core contract FAIL: {error}", file=sys.stderr)
        raise SystemExit(1)

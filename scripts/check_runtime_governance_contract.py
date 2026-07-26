#!/usr/bin/env python3
from __future__ import annotations

import pathlib
import sys


ROOT = pathlib.Path(__file__).resolve().parents[1]
MIGRATIONS = (
    ROOT / "supabase/migrations/20260726012615_production_approval_gates.sql",
    ROOT / "supabase/migrations/20260726012629_retention_and_storage_backup_policy.sql",
    ROOT / "supabase/migrations/20260726012630_recovery_drill_evidence.sql",
    ROOT / "supabase/migrations/20260726012631_dreaming_runtime_policy.sql",
)
ACCEPTANCE = ROOT / "tests/runtime_governance_acceptance.sql"
RUNNER = ROOT / "scripts/test_runtime_governance.sh"


def require(text: str, token: str, source: pathlib.Path) -> None:
    if token.lower() not in text.lower():
        raise AssertionError(f"{source.relative_to(ROOT)} is missing {token!r}")


def main() -> int:
    paths = (*MIGRATIONS, ACCEPTANCE, RUNNER)
    files = {path: path.read_text(encoding="utf-8") for path in paths}
    for source in (*MIGRATIONS, ACCEPTANCE):
        if files[source].count("$$") % 2:
            raise AssertionError(f"{source.relative_to(ROOT)} has unbalanced dollar quotes")

    production, retention, recovery, dreaming = (files[path] for path in MIGRATIONS)
    for token in (
        "create function scaler.governed_transition_approved",
        "create table scaler.production_restore_requests",
        "create table scaler.production_restore_request_approvals",
        "create table scaler.production_restore_executions",
        "expires_at <= requested_at + interval '30 minutes'",
        "production_restore_request_approved",
        "request has already been consumed",
        "legacy production restore path is disabled",
    ):
        require(production, token, MIGRATIONS[0])

    for token in (
        "create table scaler.retention_policy_versions",
        "create table scaler.retention_rules",
        "create table scaler.legal_holds",
        "create table scaler.storage_backup_policy_versions",
        "create table scaler.storage_backup_runs",
        "create table scaler.u02_closure_evidence",
        "legal_hold_overrides_deletion boolean not null check (legal_hold_overrides_deletion)",
        "database and Storage backup within twenty-four hours",
    ):
        require(retention, token, MIGRATIONS[1])

    for token in (
        "create table scaler.recovery_objective_versions",
        "create table scaler.recovery_drill_runs",
        "create table scaler.recovery_closure_evidence",
        "latest two consecutive, distinct, successful drills within ninety days",
        "expected_storage_manifest_hash = new.restored_storage_manifest_hash",
        "schema_validation_passed",
        "rls_validation_passed",
        "trigger_validation_passed",
        "auth_validation_passed",
        "U02ClosureEvidence",
        "RecoveryClosureEvidence",
    ):
        require(recovery, token, MIGRATIONS[2])

    for token in (
        "create table scaler.dreaming_policy_versions",
        "minimum_shadow_weeks >= 4",
        "minimum_shadow_runs >= 8",
        "minimum_reviewed_actions >= 50",
        "maximum_false_correction_rate between 0 and 0.02",
        "create table scaler.dreaming_metric_windows",
        "create table scaler.dreaming_stage_transitions",
        "create function scaler.current_dreaming_stage",
        "official_knowledge_mutation_count = 0",
        "DreamingStage:candidate_write",
        "CEO, CTO, and security approval",
        "automatically fails down to shadow",
    ):
        require(dreaming, token, MIGRATIONS[3])
    if "authoritative_write" in dreaming.lower():
        raise AssertionError("Dreaming migration must not define an authoritative-write stage")

    for token in (
        "one representative approval incorrectly satisfied a restore request",
        "one-time restore approval was reusable",
        "expired production restore request was executable",
        "validated U02 and U03 closures did not open the restore policy gate",
        "isolated_recovery_drills",
        "observed_shadow_weeks",
        "official_knowledge_mutations",
        "failed latest Dreaming metric window did not automatically fail down to shadow",
        "'PASS' as runtime_governance",
        "rollback;",
    ):
        require(files[ACCEPTANCE], token, ACCEPTANCE)

    for token in (
        "supabase/migrations/*.sql",
        "seed_ac07_production_restore_policy.sql",
        ACCEPTANCE.name,
        pathlib.Path(__file__).name,
    ):
        require(files[RUNNER], token, RUNNER)

    print(
        "Runtime governance preflight PASS: restore=CEO+CTO+one-time "
        "U02=retention+storage U03=two-drills U04=4-week-D1 official-write=blocked"
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (AssertionError, OSError) as error:
        print(f"Runtime governance preflight FAIL: {error}", file=sys.stderr)
        raise SystemExit(1)

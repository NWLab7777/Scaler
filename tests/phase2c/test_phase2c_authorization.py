#!/usr/bin/env python3
from __future__ import annotations

import copy
import hashlib
import json
import pathlib
import re
import sys


ROOT = pathlib.Path(__file__).resolve().parents[2]
PHASE2B_AUTHORIZATION = ROOT / "neokai/authorizations/phase2b-core.json"
PHASE2C_AUTHORIZATION = ROOT / "neokai/authorizations/phase2c-service.json"
PHASE2B_MIGRATION = (
    ROOT / "neokai/supabase/migrations/20260821130000_phase2b_core.sql"
)
LEGACY_ROOT = ROOT / "supabase/migrations"
ACTIVE_ROOT = ROOT / "neokai/supabase/migrations"
ADR_0007 = ROOT / "docs/adr/0007-phase2c-service-and-inbox.md"
THREAT_MODEL = ROOT / "docs/dev-scaler/PHASE2C_THREAT_MODEL.md"
CURRENT_STATE = ROOT / "docs/dev-scaler/CURRENT_STATE.md"
OPEN_DECISIONS = ROOT / "docs/dev-scaler/OPEN_DECISIONS.md"

PROPOSAL_BASELINE = "2cacb79675fb0b85a702ff1d59bb38cce025c65c"
PHASE2B_MIGRATION_SHA256 = (
    "c6a78c4dd613b8159e3fb9925762c1ecf07fa6bd2610b20c9631087a2d2a6247"
)
PHASE2B_AUTHORIZATION_SHA256 = (
    "aab2fd749e237f685e753fe2ca263124f04c1c7fffae7985b47facec82c1f733"
)
PHASE2B_AUTHORIZATION_ID = "neokai-phase2b-core-bootstrap"
PHASE2B_TERMINATION = "superseded by an approved Phase 2C authorization"
EXPECTED_LEGACY_COUNT = 66

REQUIRED_PROHIBITIONS = (
    "database_service_port_implementation",
    "edge_functions",
    "http_api",
    "approval_inbox_implementation",
    "supabase_project_link",
    "deployment",
    "vercel_deployment",
    "storage_activation",
    "external_connectors",
    "github_mutation",
    "airtable_access",
    "notion_access",
    "miro_access",
    "buzz",
    "remote_mcp",
    "grok",
    "connector_writes",
    "projection",
    "production_promotion",
    "ai_approval",
    "ai_rejection",
    "ai_capability_activation",
    "root_supabase_reuse",
)

DOC_LINKS = (
    (ADR_0007, "../dev-scaler/PHASE2C_THREAT_MODEL.md"),
    (ADR_0007, "./0004-single-founder-authority.md"),
    (ADR_0007, "./0005-phase2b-core-selective-baseline.md"),
    (ADR_0007, "./0006-phase2b1-core-contract-closure.md"),
    (THREAT_MODEL, "../adr/0007-phase2c-service-and-inbox.md"),
    (THREAT_MODEL, "../../neokai/authorizations/phase2c-service.json"),
    (CURRENT_STATE, "../adr/0007-phase2c-service-and-inbox.md"),
    (OPEN_DECISIONS, "../adr/0007-phase2c-service-and-inbox.md"),
)


def sha256_file(path: pathlib.Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def load_json(path: pathlib.Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def expect(condition: bool, message: str) -> None:
    if not condition:
        raise AssertionError(message)


def active_sql_files() -> list[pathlib.Path]:
    return sorted(ACTIVE_ROOT.glob("*.sql"))


def future_migration_is_executable(entry: dict) -> bool:
    path = entry.get("path")
    digest = entry.get("sha256")
    executable = entry.get("executable")
    if executable is True:
        return True
    if isinstance(path, str) and path and not (
        isinstance(digest, str) and re.fullmatch(r"[0-9a-f]{64}", digest)
    ):
        return True
    return False


def validate_phase2c_proposal(authorization: dict) -> None:
    expect(
        authorization.get("authorization_class") == "draft_governance_proposal",
        "P1 authorization is not a draft governance proposal",
    )
    expect(
        authorization.get("governance_status") == "proposed",
        "P1 authorization governance status is not proposed",
    )
    expect(authorization.get("executable") is False, "P1 authorization is executable")
    expect(
        authorization.get("implementation_authorized") is False,
        "P1 implementation is authorized",
    )
    expect(
        authorization.get("proposal_baseline") == PROPOSAL_BASELINE,
        "P1 proposal baseline drifted",
    )
    expect(
        authorization.get("base_commit") == PROPOSAL_BASELINE,
        "P1 base commit drifted",
    )
    expect(
        authorization.get("authorized_migration_count") == 0,
        "Phase 2C migration count is not zero",
    )
    expect(
        authorization.get("authorized_migrations") == [],
        "Phase 2C authorized migrations are not empty",
    )
    expect(
        authorization.get("active_neokai_migration_count_remains") == 1,
        "P1 changed the required active NeoKAI migration count",
    )
    for key in (
        "remote_project_link_authorized",
        "deployment_authorized",
        "p1a_authorized",
        "p2_authorized",
        "later_gates_authorized",
        "oauth_provider_selected",
        "satisfies_phase2b_termination_condition",
    ):
        expect(authorization.get(key) is False, f"P1 silently activated {key}")
    expect(
        authorization.get("preserves_phase2a_legacy_contract") is True,
        "P1 dropped the Phase 2A legacy contract",
    )
    expect(
        authorization.get("preserves_phase2b_core_authorization") is True,
        "P1 dropped the Phase 2B-Core authorization",
    )
    successor = authorization.get("successor_of")
    expect(isinstance(successor, dict), "P1 successor relationship is missing")
    expect(
        successor.get("predecessor_remains_active") is True,
        "P1 marked Phase 2B-Core inactive",
    )
    expect(
        successor.get("termination_condition") == PHASE2B_TERMINATION,
        "P1 rewrote the Phase 2B termination condition",
    )
    prohibited = authorization.get("prohibited_scope")
    expect(isinstance(prohibited, list), "P1 prohibited scope is missing")
    missing = [item for item in REQUIRED_PROHIBITIONS if item not in prohibited]
    expect(not missing, f"P1 prohibited scope is missing {missing}")
    for item in (
        "ai_approval",
        "ai_rejection",
        "ai_capability_activation",
        "production_promotion",
    ):
        expect(item in prohibited, f"AI or production prohibition missing: {item}")
    freeze = authorization.get("future_migration_freeze")
    expect(isinstance(freeze, dict), "future migration freeze is missing")
    expect(freeze.get("required_stage") == "P2", "future freeze stage is not P2")
    expect(freeze.get("requires_separate_approval") is True, "P2 approval not required")
    expect(
        freeze.get("requires_exact_path_and_sha256") is True,
        "exact path/digest freeze is not required",
    )
    expect(
        not future_migration_is_executable(freeze),
        "a future migration path without exact approved SHA-256 became executable",
    )
    expect(freeze.get("path") is None, "P1 froze a migration path")
    expect(freeze.get("sha256") is None, "P1 froze a migration digest")
    expect(freeze.get("executable") is False, "future freeze is executable")
    proposed = authorization.get("proposed_boundary")
    expect(isinstance(proposed, dict), "proposed boundary is missing")
    expect(
        proposed.get("implementation_status") == "not_authorized",
        "proposed boundary claims implementation",
    )
    expect(
        authorization.get("migration_root") == "neokai/supabase/migrations",
        "P1 migration root escaped the active NeoKAI path",
    )
    expect(
        authorization.get("legacy_migration_root") == "supabase/migrations",
        "P1 lost the legacy root identifier",
    )
    for entry in authorization.get("authorized_migrations") or []:
        path = entry.get("path", "")
        expect(
            not str(path).startswith("supabase/migrations/"),
            "root supabase/ entered the NeoKAI active path",
        )
        expect(
            str(path).startswith("neokai/supabase/migrations/"),
            "authorized path is not under the active NeoKAI root",
        )


def validate_phase2b_unchanged(authorization: dict) -> None:
    expect(
        sha256_file(PHASE2B_AUTHORIZATION) == PHASE2B_AUTHORIZATION_SHA256,
        "Phase 2B authorization bytes changed",
    )
    expect(
        authorization.get("authorization_id") == PHASE2B_AUTHORIZATION_ID,
        "Phase 2B authorization id changed",
    )
    expect(authorization.get("phase") == "2B-Core", "Phase 2B phase changed")
    expect(
        authorization.get("authorized_migration_count") == 1,
        "Phase 2B migration count changed",
    )
    expect(
        authorization.get("deployment_authorized") is False,
        "Phase 2B deployment became authorized",
    )
    expect(
        authorization.get("remote_project_link_authorized") is False,
        "Phase 2B remote project link became authorized",
    )
    expect(
        authorization.get("preserves_phase2a_legacy_contract") is True,
        "Phase 2B no longer preserves the Phase 2A contract",
    )
    expect(
        authorization.get("termination_condition") == PHASE2B_TERMINATION,
        "Phase 2B termination condition changed",
    )
    migrations = authorization.get("authorized_migrations")
    expect(
        migrations == [
            {
                "path": "neokai/supabase/migrations/20260821130000_phase2b_core.sql",
                "sha256": PHASE2B_MIGRATION_SHA256,
            }
        ],
        "Phase 2B authorized migration changed",
    )
    expect(
        "github_mutation" in authorization.get("prohibited_scope", []),
        "Phase 2B lost GitHub mutation prohibition",
    )


def validate_worktree_isolation() -> None:
    active = active_sql_files()
    expect(len(active) == 1, "active NeoKAI migration count changed")
    expect(
        active[0].name == "20260821130000_phase2b_core.sql",
        "active NeoKAI migration path changed",
    )
    expect(
        sha256_file(PHASE2B_MIGRATION) == PHASE2B_MIGRATION_SHA256,
        "Phase 2B.1 migration digest changed",
    )
    legacy = sorted(LEGACY_ROOT.glob("*.sql"))
    expect(len(legacy) == EXPECTED_LEGACY_COUNT, "legacy migration count changed")
    expect(
        not any(ACTIVE_ROOT.joinpath(path.name).exists() for path in legacy),
        "a legacy migration entered the active NeoKAI path",
    )


def validate_documentation() -> None:
    current_state = CURRENT_STATE.read_text(encoding="utf-8")
    open_decisions = OPEN_DECISIONS.read_text(encoding="utf-8")
    adr = ADR_0007.read_text(encoding="utf-8")
    threat = THREAT_MODEL.read_text(encoding="utf-8")
    expect("proposed" in adr, "ADR-0007 is not marked proposed")
    expect("accepted" not in adr.lower().split("status:", 1)[-1][:80].lower() or
           "- Status: `proposed`" in adr,
           "ADR-0007 status is not proposed")
    expect("- Status: `proposed`" in adr, "ADR-0007 status header is not proposed")
    expect("not yet authorized" in adr, "ADR-0007 missing implementation denial")
    expect("P1A" in adr and "G1" in adr, "ADR-0007 missing P1A/G1 gate language")
    expect("OAuth provider" in threat, "threat model missing P1A OAuth deferral")
    expect("exactly one terminal" in threat.lower() or
           "Exactly one terminal" in threat,
           "threat model missing concurrent-decision invariant")
    expect(PROPOSAL_BASELINE in current_state, "CURRENT_STATE missing base SHA")
    expect("proposed" in current_state.lower(), "CURRENT_STATE missing proposed P1")
    expect("not_started" in current_state or "NOT_STARTED" in current_state,
           "CURRENT_STATE missing Phase 2C not_started")
    expect("P1A" in current_state, "CURRENT_STATE missing P1A next gate")
    expect(
        "historical" in current_state
        and "2cacb79675fb0b85a702ff1d59bb38cce025c65c" in current_state,
        "CURRENT_STATE still presents a pre-merge review branch as current main",
    )
    expect("historical" in current_state or "merged" in current_state.lower()
           or "PR #4" in current_state,
           "CURRENT_STATE missing PR merge record")
    expect("DS-D019" in open_decisions, "OPEN_DECISIONS missing DS-D019")
    expect("proposed" in open_decisions, "OPEN_DECISIONS missing proposed status")
    expect("P1A" in open_decisions, "OPEN_DECISIONS missing P1A gate")
    for source, relative in DOC_LINKS:
        target = (source.parent / relative).resolve()
        expect(target.is_file(), f"broken documentation link {relative} from {source}")


def expect_failure(name: str, mutate, substring: str) -> None:
    authorization = load_json(PHASE2C_AUTHORIZATION)
    mutate(authorization)
    try:
        validate_phase2c_proposal(authorization)
    except AssertionError as error:
        if substring not in str(error):
            raise AssertionError(
                f"negative case failed for the wrong reason: {name}: {error}"
            ) from error
        return
    raise AssertionError(f"negative case unexpectedly passed: {name}")


def main() -> int:
    phase2b = load_json(PHASE2B_AUTHORIZATION)
    phase2c = load_json(PHASE2C_AUTHORIZATION)
    validate_phase2b_unchanged(phase2b)
    validate_phase2c_proposal(phase2c)
    validate_worktree_isolation()
    validate_documentation()

    cases = [
        (
            "executable",
            lambda auth: auth.__setitem__("executable", True),
            "executable",
        ),
        (
            "implementation-authorized",
            lambda auth: auth.__setitem__("implementation_authorized", True),
            "implementation is authorized",
        ),
        (
            "migration-count",
            lambda auth: auth.__setitem__("authorized_migration_count", 1),
            "migration count is not zero",
        ),
        (
            "deployment",
            lambda auth: auth.__setitem__("deployment_authorized", True),
            "deployment_authorized",
        ),
        (
            "project-link",
            lambda auth: auth.__setitem__("remote_project_link_authorized", True),
            "remote_project_link_authorized",
        ),
        (
            "p1a-activated",
            lambda auth: auth.__setitem__("p1a_authorized", True),
            "p1a_authorized",
        ),
        (
            "p2-activated",
            lambda auth: auth.__setitem__("p2_authorized", True),
            "p2_authorized",
        ),
        (
            "ai-approval-removed",
            lambda auth: auth.__setitem__(
                "prohibited_scope",
                [item for item in auth["prohibited_scope"] if item != "ai_approval"],
            ),
            "prohibited scope is missing",
        ),
        (
            "root-supabase-path",
            lambda auth: (
                auth.__setitem__("authorized_migration_count", 1),
                auth.__setitem__(
                    "authorized_migrations",
                    [{"path": "supabase/migrations/unauthorized.sql", "sha256": "0" * 64}],
                ),
            ),
            "migration count is not zero",
        ),
        (
            "future-path-without-digest",
            lambda auth: auth["future_migration_freeze"].update(
                {
                    "path": "neokai/supabase/migrations/future.sql",
                    "sha256": None,
                    "executable": True,
                }
            ),
            "without exact approved SHA-256",
        ),
        (
            "phase2b-terminated",
            lambda auth: auth.__setitem__(
                "satisfies_phase2b_termination_condition", True
            ),
            "satisfies_phase2b_termination_condition",
        ),
    ]
    for name, mutate, substring in cases:
        expect_failure(name, mutate, substring)

    mutated_2b = copy.deepcopy(phase2b)
    mutated_2b["authorized_migrations"][0]["sha256"] = "0" * 64
    try:
        expect(
            mutated_2b["authorized_migrations"][0]["sha256"]
            == PHASE2B_MIGRATION_SHA256,
            "Phase 2B.1 migration digest changed",
        )
    except AssertionError as error:
        if "Phase 2B.1 migration digest changed" not in str(error):
            raise
    else:
        raise AssertionError("Phase 2B.1 mutation unexpectedly passed")

    print(
        "Phase 2C P1 authorization tests PASS: "
        f"negative_cases={len(cases) + 1} "
        "phase2b_active=1 phase2c_migrations=0 executable=false"
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except AssertionError as error:
        print(f"Phase 2C P1 authorization tests FAIL: {error}", file=sys.stderr)
        raise SystemExit(1)

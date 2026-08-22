#!/usr/bin/env python3
from __future__ import annotations

import copy
import hashlib
import json
import pathlib
import re
import subprocess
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
PHASE2C_WORKFLOW = ROOT / ".github/workflows/phase2c-governance.yml"

PROPOSAL_BASELINE = "2cacb79675fb0b85a702ff1d59bb38cce025c65c"
PHASE2C_AUTHORIZATION_ID = "neokai-phase2c-service-proposal"
PHASE2C_PHASE = "2C-Service"
PHASE2C_TERMINATION = (
    "does not supersede Phase 2B-Core until an approved, "
    "executable Phase 2C authorization exists"
)
PHASE2B_MIGRATION_SHA256 = (
    "c6a78c4dd613b8159e3fb9925762c1ecf07fa6bd2610b20c9631087a2d2a6247"
)
PHASE2B_AUTHORIZATION_SHA256 = (
    "aab2fd749e237f685e753fe2ca263124f04c1c7fffae7985b47facec82c1f733"
)
PHASE2B_AUTHORIZATION_ID = "neokai-phase2b-core-bootstrap"
PHASE2B_CONTRACT = "neokai/authorizations/phase2b-core.json"
PHASE2B_BASE_COMMIT = "59dfce1d2c3fdaf95bc73f15df2d4d3a1600e32e"
PHASE2B_TERMINATION = "superseded by an approved Phase 2C authorization"
EXPECTED_LEGACY_COUNT = 66
SHA256_RE = re.compile(r"[0-9a-f]{64}")
APPROVAL_INBOX = "proposed_normal_human_surface"
PHASE2C_WORKFLOW_SHA256 = (
    "50e66673c2d934f81edfdd3d30dca66a5668ad6e4976b268e88807f4f7571b9d"
)
CHECKOUT_PIN = "actions/checkout@11d5960a326750d5838078e36cf38b85af677262"
REQUIRED_WORKFLOW_COMMANDS = (
    "python3 tests/phase2c/test_phase2c_authorization.py",
    "python3 scripts/generate_phase2a_legacy_lineage.py --check",
    "python3 scripts/check_phase2a_legacy_isolation.py",
    "python3 scripts/check_phase2b_core_contract.py",
    "tests/phase2b/test_successor_authorization.py",
)

EXPECTED_SERVICE_PORTS = [
    "create_mission",
    "issue_context_packet",
    "get_context_packet",
    "append_run_receipt",
    "create_approval_request",
    "record_human_decision",
    "get_task_status",
]

P1_ALLOWED_PATHS = frozenset(
    {
        ".github/workflows/phase2c-governance.yml",
        "docs/adr/0007-phase2c-service-and-inbox.md",
        "docs/dev-scaler/CURRENT_STATE.md",
        "docs/dev-scaler/OPEN_DECISIONS.md",
        "docs/dev-scaler/PHASE2C_THREAT_MODEL.md",
        "neokai/authorizations/phase2c-service.json",
        "tests/phase2c/test_phase2c_authorization.py",
    }
)

PHASE2C_KEYS = {
    "schema_version",
    "authorization_id",
    "phase",
    "authorization_class",
    "governance_status",
    "executable",
    "implementation_authorized",
    "p1a_authorized",
    "p2_authorized",
    "later_gates_authorized",
    "satisfies_phase2b_termination_condition",
    "proposal_baseline",
    "base_commit",
    "successor_of",
    "migration_root",
    "legacy_migration_root",
    "authorized_migration_count",
    "authorized_migrations",
    "active_neokai_migration_count_remains",
    "preserves_phase2a_legacy_contract",
    "preserves_phase2b_core_authorization",
    "remote_project_link_authorized",
    "deployment_authorized",
    "oauth_provider_selected",
    "future_migration_freeze",
    "proposed_boundary",
    "prohibited_scope",
    "termination_condition",
}

SUCCESSOR_KEYS = {
    "phase",
    "contract",
    "authorization_id",
    "base_commit",
    "termination_condition",
    "predecessor_remains_active",
}

FREEZE_KEYS = {
    "required_stage",
    "requires_separate_approval",
    "requires_reviewed_base_sha",
    "requires_exact_path_and_sha256",
    "path",
    "sha256",
    "executable",
    "note",
}

BOUNDARY_KEYS = {
    "service_ports",
    "approval_inbox",
    "implementation_status",
}

MIGRATION_ENTRY_KEYS = {
    "path",
    "sha256",
}

FALSE_FLAGS = (
    "executable",
    "implementation_authorized",
    "p1a_authorized",
    "p2_authorized",
    "later_gates_authorized",
    "satisfies_phase2b_termination_condition",
    "remote_project_link_authorized",
    "deployment_authorized",
    "oauth_provider_selected",
)

TRUE_FLAGS = (
    "preserves_phase2a_legacy_contract",
    "preserves_phase2b_core_authorization",
)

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
    "mcp",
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


def expect_exact_keys(value: object, allowed: set[str], message: str) -> dict:
    expect(isinstance(value, dict), message)
    extra = set(value) - allowed
    missing = allowed - set(value)
    expect(not extra, "unknown grant/path field")
    expect(not missing, message)
    return value


def expect_int(value: object, message: str) -> int:
    expect(type(value) is int, message)
    return value


def expect_bool_type(value: object, message: str) -> None:
    expect(type(value) is bool, message)


def active_sql_files() -> list[pathlib.Path]:
    return sorted(ACTIVE_ROOT.glob("*.sql"))


def future_migration_path_lacks_exact_sha256(entry: dict) -> bool:
    path = entry.get("path")
    digest = entry.get("sha256")
    if not (isinstance(path, str) and path):
        return False
    return not (isinstance(digest, str) and SHA256_RE.fullmatch(digest))


def git_lines(*args: str) -> list[str]:
    result = subprocess.run(
        ["git", *args],
        cwd=ROOT,
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    expect(
        result.returncode == 0,
        "P1 file scope check could not read git diff",
    )
    return [line for line in result.stdout.splitlines() if line]


def repository_changed_paths(base: str) -> set[str]:
    return set(
        git_lines("diff", "--name-only", f"{base}...HEAD")
        + git_lines("diff", "--name-only", "HEAD")
        + git_lines("diff", "--name-only", "--cached")
        + git_lines("ls-files", "--others", "--exclude-standard")
    )


def exact_scope_delta(
    changed: set[str] | frozenset[str],
    allowed: set[str] | frozenset[str],
) -> tuple[set[str], set[str]]:
    changed_set = set(changed)
    allowed_set = set(allowed)
    unexpected = changed_set - allowed_set
    missing = allowed_set - changed_set
    return unexpected, missing


def validate_exact_scope(
    changed: set[str] | frozenset[str],
    allowed: set[str] | frozenset[str],
) -> None:
    unexpected, missing = exact_scope_delta(changed, allowed)
    expect(not unexpected, f"P1 file scope escaped: {sorted(unexpected)}")
    expect(not missing, f"P1 file scope missing: {sorted(missing)}")
    expect(
        set(changed) == set(allowed),
        "P1 file scope is not an exact allowed set",
    )


def validate_authorized_migrations(authorization: dict) -> None:
    migrations = authorization.get("authorized_migrations")
    expect(type(migrations) is list, "authorized migrations list is malformed")
    for entry in migrations:
        expect(isinstance(entry, dict), "authorized migration entry is malformed")
        extra = set(entry) - MIGRATION_ENTRY_KEYS
        expect(not extra, "unknown grant/path field")
        missing = MIGRATION_ENTRY_KEYS - set(entry)
        expect(not missing, "authorized migration entry is malformed")
        path = entry.get("path")
        digest = entry.get("sha256")
        expect(
            isinstance(path, str) and isinstance(digest, str),
            "authorized migration entry is malformed",
        )
        expect(
            not path.startswith("supabase/migrations/"),
            "root supabase/ entered the NeoKAI active path",
        )
        expect(
            path.startswith("neokai/supabase/migrations/"),
            "authorized path is not under the active NeoKAI root",
        )


def validate_phase2c_proposal(authorization: dict) -> None:
    expect(isinstance(authorization, dict), "P1 authorization is not an object")
    expect_exact_keys(
        authorization,
        PHASE2C_KEYS,
        "authorization fields are invalid",
    )
    expect_int(authorization.get("schema_version"), "schema_version is not an int")
    expect(
        authorization.get("schema_version") == 1,
        "P1 schema_version drifted",
    )
    expect_int(
        authorization.get("authorized_migration_count"),
        "migration count is not an int",
    )
    expect_int(
        authorization.get("active_neokai_migration_count_remains"),
        "migration count is not an int",
    )
    for key in FALSE_FLAGS + TRUE_FLAGS:
        expect_bool_type(
            authorization.get(key),
            f"P1 flag type is invalid: {key}",
        )
    validate_authorized_migrations(authorization)
    expect(
        authorization.get("authorization_id") == PHASE2C_AUTHORIZATION_ID,
        "P1 authorization_id drifted",
    )
    expect(
        authorization.get("phase") == PHASE2C_PHASE,
        "P1 phase drifted",
    )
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
    successor = expect_exact_keys(
        authorization.get("successor_of"),
        SUCCESSOR_KEYS,
        "P1 successor relationship is missing",
    )
    expect(
        successor.get("phase") == "2B-Core",
        "P1 successor phase drifted",
    )
    expect(
        successor.get("contract") == PHASE2B_CONTRACT,
        "P1 successor contract drifted",
    )
    expect(
        successor.get("authorization_id") == PHASE2B_AUTHORIZATION_ID,
        "P1 successor authorization_id drifted",
    )
    expect(
        successor.get("base_commit") == PHASE2B_BASE_COMMIT,
        "P1 successor base commit drifted",
    )
    expect_bool_type(
        successor.get("predecessor_remains_active"),
        "P1 successor flag type is invalid: predecessor_remains_active",
    )
    expect(
        successor.get("predecessor_remains_active") is True,
        "P1 marked Phase 2B-Core inactive",
    )
    expect(
        successor.get("termination_condition") == PHASE2B_TERMINATION,
        "P1 rewrote the Phase 2B termination condition",
    )
    expect(
        authorization.get("termination_condition") == PHASE2C_TERMINATION,
        "P1 termination condition drifted",
    )
    prohibited = authorization.get("prohibited_scope")
    expect(isinstance(prohibited, list), "P1 prohibited scope is missing")
    missing = [item for item in REQUIRED_PROHIBITIONS if item not in prohibited]
    expect(not missing, f"P1 prohibited scope is missing {missing}")
    expect("mcp" in prohibited, "generic MCP prohibition missing")
    expect("remote_mcp" in prohibited, "remote_mcp prohibition missing")
    for item in (
        "ai_approval",
        "ai_rejection",
        "ai_capability_activation",
        "production_promotion",
    ):
        expect(item in prohibited, f"AI or production prohibition missing: {item}")
    freeze = expect_exact_keys(
        authorization.get("future_migration_freeze"),
        FREEZE_KEYS,
        "future migration freeze is missing",
    )
    expect(freeze.get("required_stage") == "P2", "future freeze stage is not P2")
    expect_bool_type(
        freeze.get("requires_separate_approval"),
        "P1 freeze flag type is invalid: requires_separate_approval",
    )
    expect(freeze.get("requires_separate_approval") is True, "P2 approval not required")
    expect_bool_type(
        freeze.get("requires_reviewed_base_sha"),
        "P1 freeze flag type is invalid: requires_reviewed_base_sha",
    )
    expect(
        freeze.get("requires_reviewed_base_sha") is True,
        "reviewed base SHA is not required",
    )
    expect_bool_type(
        freeze.get("requires_exact_path_and_sha256"),
        "P1 freeze flag type is invalid: requires_exact_path_and_sha256",
    )
    expect(
        freeze.get("requires_exact_path_and_sha256") is True,
        "exact path/digest freeze is not required",
    )
    expect(
        not future_migration_path_lacks_exact_sha256(freeze),
        "a future migration path without exact approved SHA-256 is present",
    )
    expect(freeze.get("path") is None, "P1 froze a migration path")
    expect(freeze.get("sha256") is None, "P1 froze a migration digest")
    expect_bool_type(
        freeze.get("executable"),
        "P1 freeze flag type is invalid: executable",
    )
    expect(freeze.get("executable") is False, "future freeze is executable")
    proposed = expect_exact_keys(
        authorization.get("proposed_boundary"),
        BOUNDARY_KEYS,
        "proposed boundary is missing",
    )
    expect(
        proposed.get("service_ports") == EXPECTED_SERVICE_PORTS,
        "service port set drifted",
    )
    expect(
        len(proposed.get("service_ports") or []) == 7,
        "extra service port added",
    )
    expect(
        proposed.get("approval_inbox") == APPROVAL_INBOX,
        "approval_inbox drifted",
    )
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


def validate_p1_regular_files() -> None:
    expect(len(P1_ALLOWED_PATHS) == 7, "P1 allowed path count drifted")
    for relative in sorted(P1_ALLOWED_PATHS):
        path = ROOT / relative
        expect(not path.is_symlink(), f"P1 path is a symlink: {relative}")
        expect(path.is_file(), f"P1 path is not a regular file: {relative}")


def validate_p1_file_scope() -> None:
    changed = repository_changed_paths(PROPOSAL_BASELINE)
    validate_exact_scope(changed, P1_ALLOWED_PATHS)
    validate_p1_regular_files()


def validate_phase2c_workflow() -> None:
    expect(not PHASE2C_WORKFLOW.is_symlink(), "Phase 2C workflow is a symlink")
    expect(PHASE2C_WORKFLOW.is_file(), "Phase 2C workflow is missing")
    expect(
        sha256_file(PHASE2C_WORKFLOW) == PHASE2C_WORKFLOW_SHA256,
        "Phase 2C workflow digest drifted",
    )
    text = PHASE2C_WORKFLOW.read_text(encoding="utf-8")
    expect("pull_request:" in text, "Phase 2C workflow missing pull_request trigger")
    expect("push:" in text, "Phase 2C workflow missing push trigger")
    expect("paths:" not in text, "Phase 2C workflow still has a path filter")
    expect(CHECKOUT_PIN in text, "Phase 2C workflow checkout pin drifted")
    expect("fetch-depth: 0" in text, "Phase 2C workflow fetch-depth drifted")
    expect(
        "persist-credentials: false" in text,
        "Phase 2C workflow persist-credentials drifted",
    )
    expect(
        "Enforce exact P1 file scope" in text,
        "Phase 2C workflow missing exact P1 scope step",
    )
    expect(
        "unexpected = changed - ALLOWED" in text,
        "Phase 2C workflow missing unexpected set formula",
    )
    expect(
        "missing = ALLOWED - changed" in text,
        "Phase 2C workflow missing missing set formula",
    )
    expect(
        "if unexpected or missing:" in text,
        "Phase 2C workflow does not fail closed on scope mismatch",
    )
    for command in REQUIRED_WORKFLOW_COMMANDS:
        expect(command in text, f"Phase 2C workflow missing {command}")


def validate_exact_scope_cases() -> None:
    allowed = set(P1_ALLOWED_PATHS)
    expect(len(allowed) == 7, "P1 allowed path count drifted")
    unexpected, missing = exact_scope_delta(allowed, allowed)
    expect(
        unexpected == set() and missing == set(),
        "exact 7-file scope unexpectedly failed",
    )
    validate_exact_scope(allowed, allowed)

    omitted = "docs/adr/0007-phase2c-service-and-inbox.md"
    reduced = set(allowed)
    reduced.remove(omitted)
    unexpected, missing = exact_scope_delta(reduced, allowed)
    expect(unexpected == set(), "missing-file case reported an unexpected path")
    expect(missing == {omitted}, "missing allowed file was not detected")
    try:
        validate_exact_scope(reduced, allowed)
    except AssertionError as error:
        expect(
            "P1 file scope missing" in str(error),
            f"missing allowed file failed for the wrong reason: {error}",
        )
    else:
        raise AssertionError("missing allowed file unexpectedly passed")

    extra = "neokai/supabase/migrations/unauthorized.sql"
    expanded = set(allowed)
    expanded.add(extra)
    unexpected, missing = exact_scope_delta(expanded, allowed)
    expect(missing == set(), "extra-file case reported a missing path")
    expect(unexpected == {extra}, "out-of-scope file was not detected")
    try:
        validate_exact_scope(expanded, allowed)
    except AssertionError as error:
        expect(
            "P1 file scope escaped" in str(error),
            f"out-of-scope file failed for the wrong reason: {error}",
        )
    else:
        raise AssertionError("out-of-scope file unexpectedly passed")


def validate_documentation() -> None:
    current_state = CURRENT_STATE.read_text(encoding="utf-8")
    open_decisions = OPEN_DECISIONS.read_text(encoding="utf-8")
    adr = ADR_0007.read_text(encoding="utf-8")
    threat = THREAT_MODEL.read_text(encoding="utf-8")
    expect("proposed" in adr, "ADR-0007 is not marked proposed")
    expect(
        "- Status: `proposed`" in adr,
        "ADR-0007 status header is not proposed",
    )
    expect("not yet authorized" in adr, "ADR-0007 missing implementation denial")
    expect("P1A" in adr and "G1" in adr, "ADR-0007 missing P1A/G1 gate language")
    expect(
        "packet-scoped candidate metadata" in adr,
        "ADR-0007 missing Cursor packet-scoped authority limit",
    )
    expect(
        "GitHub mutation" in adr and "connector" in adr and "deploy" in adr.lower(),
        "ADR-0007 missing Cursor GitHub/connector/deployment denial",
    )
    expect(
        "human approve" in adr.lower() or "approve/reject" in adr.lower(),
        "ADR-0007 missing Cursor approve/reject denial",
    )
    expect("get_task_status" in adr, "ADR-0007 missing get_task_status")
    expect(
        "read-only lineage" in adr.lower() or "lineage summary" in adr.lower(),
        "ADR-0007 missing get_task_status lineage summary",
    )
    expect("stale" in adr.lower() and "current" in adr.lower(),
           "ADR-0007 missing stale/current lineage language")
    expect("OAuth provider" in threat, "threat model missing P1A OAuth deferral")
    expect(
        "Exactly one terminal" in threat,
        "threat model missing concurrent-decision invariant",
    )
    expect(
        "packet-scoped candidate metadata" in threat,
        "threat model missing Cursor packet-scoped authority limit",
    )
    expect(
        "get_task_status" in threat
        and ("read-only lineage" in threat.lower() or "lineage summary" in threat.lower()),
        "threat model missing get_task_status lineage summary",
    )
    expect(PROPOSAL_BASELINE in current_state, "CURRENT_STATE missing base SHA")
    expect("proposed" in current_state.lower(), "CURRENT_STATE missing proposed P1")
    expect(
        "not_started" in current_state or "NOT_STARTED" in current_state,
        "CURRENT_STATE missing Phase 2C not_started",
    )
    expect("P1A" in current_state, "CURRENT_STATE missing P1A next gate")
    expect("PR #4" in current_state, "CURRENT_STATE missing PR #4 merge record")
    expect(
        "predecessor" in current_state.lower() or "review baseline" in current_state,
        "CURRENT_STATE missing predecessor/review baseline wording",
    )
    expect(
        f'current_main: "{PROPOSAL_BASELINE}"' not in current_state,
        "CURRENT_STATE still claims the P1 predecessor SHA as current_main",
    )
    expect(
        f"현재 `main`: `{PROPOSAL_BASELINE}`" not in current_state,
        "CURRENT_STATE still labels the P1 predecessor SHA as current main",
    )
    expect(
        f"현재 `main`은 `{PROPOSAL_BASELINE}`" not in current_state,
        "CURRENT_STATE still asserts the P1 predecessor SHA is current main",
    )
    expect("DS-D019" in open_decisions, "OPEN_DECISIONS missing DS-D019")
    expect("proposed" in open_decisions, "OPEN_DECISIONS missing proposed status")
    expect("## 제안된 결정" in open_decisions, "OPEN_DECISIONS missing proposed section")
    confirmed_section = open_decisions.split("## 확정된 결정", 1)[1].split("## ", 1)[0]
    expect(
        "DS-D019" not in confirmed_section,
        "DS-D019 is still listed among confirmed decisions",
    )
    expect("DS-D020" in open_decisions, "OPEN_DECISIONS missing DS-D020")
    d020_line = next(
        line for line in open_decisions.splitlines() if "DS-D020" in line
    )
    expect(
        "deferred" in d020_line,
        "DS-D020 is no longer deferred",
    )
    expect("P1A" in open_decisions, "OPEN_DECISIONS missing P1A gate")
    expect(
        f"현재 `main`: `{PROPOSAL_BASELINE}`" not in open_decisions,
        "OPEN_DECISIONS still labels the P1 predecessor SHA as current main",
    )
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


def expect_phase2b_failure(name: str, mutate, substring: str) -> None:
    authorization = copy.deepcopy(load_json(PHASE2B_AUTHORIZATION))
    mutate(authorization)
    try:
        validate_phase2b_unchanged(authorization)
    except AssertionError as error:
        if substring not in str(error):
            raise AssertionError(
                f"Phase 2B mutation failed for the wrong reason: {name}: {error}"
            ) from error
        return
    raise AssertionError(f"Phase 2B mutation unexpectedly passed: {name}")


def main() -> int:
    phase2b = load_json(PHASE2B_AUTHORIZATION)
    phase2c = load_json(PHASE2C_AUTHORIZATION)
    validate_phase2b_unchanged(phase2b)
    validate_phase2c_proposal(phase2c)
    validate_worktree_isolation()
    validate_p1_file_scope()
    validate_phase2c_workflow()
    validate_exact_scope_cases()
    validate_documentation()

    cases = [
        (
            "schema-version",
            lambda auth: auth.__setitem__("schema_version", 2),
            "schema_version drifted",
        ),
        (
            "schema-version-bool",
            lambda auth: auth.__setitem__("schema_version", True),
            "schema_version is not an int",
        ),
        (
            "authorization-id",
            lambda auth: auth.__setitem__("authorization_id", "other"),
            "authorization_id drifted",
        ),
        (
            "phase",
            lambda auth: auth.__setitem__("phase", "2C-Implemented"),
            "phase drifted",
        ),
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
            "migration-count-bool",
            lambda auth: auth.__setitem__("authorized_migration_count", False),
            "migration count is not an int",
        ),
        (
            "deployment",
            lambda auth: auth.__setitem__("deployment_authorized", True),
            "deployment_authorized",
        ),
        (
            "flag-int",
            lambda auth: auth.__setitem__("deployment_authorized", 0),
            "flag type is invalid: deployment_authorized",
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
            "generic-mcp-removed",
            lambda auth: auth.__setitem__(
                "prohibited_scope",
                [item for item in auth["prohibited_scope"] if item != "mcp"],
            ),
            "missing ['mcp']",
        ),
        (
            "unknown-grant-field",
            lambda auth: auth.__setitem__("grant", True),
            "unknown grant/path field",
        ),
        (
            "unknown-path-field",
            lambda auth: auth.__setitem__(
                "implementation_path",
                "apps/approval-inbox/page.tsx",
            ),
            "unknown grant/path field",
        ),
        (
            "successor-phase",
            lambda auth: auth["successor_of"].__setitem__("phase", "2C-Service"),
            "successor phase drifted",
        ),
        (
            "approval-inbox",
            lambda auth: auth["proposed_boundary"].__setitem__(
                "approval_inbox",
                "implemented_inbox",
            ),
            "approval_inbox drifted",
        ),
        (
            "malformed-migration-list",
            lambda auth: auth.__setitem__(
                "authorized_migrations",
                {"path": "neokai/supabase/migrations/future.sql"},
            ),
            "authorized migrations list is malformed",
        ),
        (
            "malformed-migration-entry",
            lambda auth: auth.__setitem__(
                "authorized_migrations",
                ["neokai/supabase/migrations/future.sql"],
            ),
            "authorized migration entry is malformed",
        ),
        (
            "unknown-migration-grant",
            lambda auth: auth.__setitem__(
                "authorized_migrations",
                [
                    {
                        "path": "neokai/supabase/migrations/future.sql",
                        "sha256": "0" * 64,
                        "grant": True,
                    }
                ],
            ),
            "unknown grant/path field",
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
            "root supabase/ entered the NeoKAI active path",
        ),
        (
            "reviewed-base-sha-not-required",
            lambda auth: auth["future_migration_freeze"].__setitem__(
                "requires_reviewed_base_sha", False
            ),
            "reviewed base SHA is not required",
        ),
        (
            "future-path-without-digest",
            lambda auth: auth["future_migration_freeze"].update(
                {
                    "path": "neokai/supabase/migrations/future.sql",
                    "sha256": None,
                }
            ),
            "without exact approved SHA-256",
        ),
        (
            "future-executable-flag",
            lambda auth: auth["future_migration_freeze"].__setitem__(
                "executable", True
            ),
            "future freeze is executable",
        ),
        (
            "extra-service-port",
            lambda auth: auth["proposed_boundary"]["service_ports"].append(
                "eighth_port"
            ),
            "service port set drifted",
        ),
        (
            "termination-condition",
            lambda auth: auth.__setitem__("termination_condition", "superseded"),
            "termination condition drifted",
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

    expect_phase2b_failure(
        "phase2b-migration-digest",
        lambda auth: auth["authorized_migrations"][0].__setitem__(
            "sha256",
            "0" * 64,
        ),
        "Phase 2B authorized migration changed",
    )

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

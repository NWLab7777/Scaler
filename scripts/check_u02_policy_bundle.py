#!/usr/bin/env python3
from __future__ import annotations

import hashlib
import json
import pathlib
import re
import sys


ROOT = pathlib.Path(__file__).resolve().parents[1]
BUNDLE_PATH = ROOT / "docs/policies/u02-retention-storage-backup-v1.json"
DOCUMENT_PATH = ROOT / "docs/policies/u02-retention-storage-backup-v1.md"
MIGRATION_PATH = (
    ROOT
    / "supabase/migrations/20260728031122_bind_u02_policy_approval_payloads.sql"
)
AUTH_MIGRATION_PATH = (
    ROOT
    / "supabase/migrations/20260728034020_u02_authenticated_policy_approval.sql"
)
ENV_EXAMPLE_PATH = ROOT / "ops/mac-studio/env.example"

CEO_ID = "00000000-0000-0000-0000-000000000001"
CTO_ID = "00000000-0000-0000-0000-000000000002"
SHA256_RE = re.compile(r"^[0-9a-f]{64}$")


def canonical_hash(value: object) -> str:
    payload = json.dumps(
        value,
        ensure_ascii=False,
        sort_keys=True,
        separators=(",", ":"),
    ).encode("utf-8")
    return hashlib.sha256(payload).hexdigest()


def require(condition: bool, message: str) -> None:
    if not condition:
        raise AssertionError(message)


def main() -> int:
    bundle = json.loads(BUNDLE_PATH.read_text(encoding="utf-8"))
    document = DOCUMENT_PATH.read_text(encoding="utf-8")
    migration = MIGRATION_PATH.read_text(encoding="utf-8")
    auth_migration = AUTH_MIGRATION_PATH.read_text(encoding="utf-8")
    env_example = ENV_EXAMPLE_PATH.read_text(encoding="utf-8")

    require(bundle["schema_version"] == "scaler.u02.policy-bundle.v1", "schema version drifted")
    require(bundle["project_ref"] == "hdqqfodlmiratsgohaft", "wrong Supabase project")
    require(bundle["governance_status"] == "candidate", "draft must remain candidate")
    require(bundle["governance_eligible"] is False, "draft cannot be governance eligible")
    require(bundle["official_policy"] is False, "draft cannot claim official policy")

    approval = bundle["approval_requirement"]
    require(approval["owner_actor_id"] == CEO_ID, "U02 policy owner must be CEO")
    require(
        approval["required_approver_actor_ids"] == [CEO_ID, CTO_ID],
        "U02 requires distinct CEO and CTO approvals",
    )
    require(
        approval["distinct_authenticated_sessions_required"] is True,
        "approval must require distinct authenticated sessions",
    )

    retention = bundle["retention_policy"]
    retention_hash = canonical_hash(retention["document"])
    require(SHA256_RE.fullmatch(retention_hash) is not None, "invalid retention hash")
    require(retention["document_sha256"] == retention_hash, "retention document hash drifted")
    expected_retention_target = (
        f"RetentionPolicy:{retention['retention_policy_version_id']}:sha256:{retention_hash}"
    )
    require(
        retention["approval_target_ref"] == expected_retention_target,
        "retention approval target is not hash-bound",
    )

    rules = retention["document"]["data_class_rules"]
    expected_classes = {
        "knowledge_ledger",
        "audit_evidence",
        "security_records",
        "financial_records",
        "source_artifacts",
        "runtime_telemetry",
    }
    require({rule["data_class"] for rule in rules} == expected_classes, "retention classes drifted")
    require(len(rules) == len(expected_classes), "retention classes must be unique")
    by_class = {rule["data_class"]: rule for rule in rules}
    for rule in rules:
        require(rule["legal_hold_overrides_deletion"] is True, "legal hold must override deletion")
        require(
            rule["retain_indefinitely"] == (rule["retention_days"] is None),
            f"invalid indefinite retention shape for {rule['data_class']}",
        )
    require(by_class["knowledge_ledger"]["retain_indefinitely"] is True, "ledger must be indefinite")
    require(by_class["audit_evidence"]["retention_days"] >= 2555, "audit evidence must retain 7 years")
    require(by_class["security_records"]["retention_days"] >= 1095, "security records must retain 3 years")
    require(by_class["financial_records"]["retention_days"] >= 3650, "finance records must retain 10 years")
    require(by_class["source_artifacts"]["retention_days"] >= 1095, "source artifacts must retain 3 years")
    require(by_class["runtime_telemetry"]["retention_days"] <= 180, "telemetry must stay minimized")

    backup = bundle["storage_backup_policy"]
    backup_hash = canonical_hash(backup["document"])
    require(SHA256_RE.fullmatch(backup_hash) is not None, "invalid backup hash")
    require(backup["document_sha256"] == backup_hash, "backup document hash drifted")
    expected_backup_target = (
        "StorageBackupPolicy:"
        f"{backup['storage_backup_policy_version_id']}:sha256:{backup_hash}"
    )
    require(
        backup["approval_target_ref"] == expected_backup_target,
        "backup approval target is not hash-bound",
    )
    backup_document = backup["document"]
    require(backup_document["database_backup_interval_hours"] == 12, "DB backup interval drifted")
    require(backup_document["storage_backup_interval_hours"] == 12, "Storage backup interval drifted")
    require(backup_document["offsite_copy_required"] is True, "offsite copy is required")
    require(backup_document["encryption_required"] is True, "encryption is required")
    require(backup_document["restore_test_interval_days"] <= 30, "restore test must be monthly")
    require(backup_document["minimum_immutability_days"] >= 30, "offsite copy must be immutable")
    credentials = backup_document["credential_separation"]
    require(credentials["source_credential_read_only"] is True, "source credential must be read-only")
    require(
        credentials["source_static_full_access_key_forbidden"] is True,
        "static full-access source key must be forbidden",
    )
    require(
        credentials["offsite_credential_list_read_create_only"] is True,
        "offsite credential must support list, read, and create only",
    )
    require(credentials["offsite_delete_capability"] is False, "offsite credential cannot delete")
    require(credentials["independent_failure_domain_required"] is True, "offsite must be independent")
    require("SCALER_BACKUP_SCHEDULE_HOURS=12" in env_example, "Mac Studio schedule drifted")

    for token in (
        "retention_policy_approval_target_ref",
        "storage_backup_policy_approval_target_ref",
        "exact document hash",
        "from public, anon, authenticated, service_role",
    ):
        require(token in migration, f"approval binding migration is missing {token!r}")
    for token in (
        bundle["bundle_id"],
        retention_hash,
        backup_hash,
        "scaler_review_u02_policy_candidate",
        "scaler_request_u02_policy_approval",
        "scaler_confirm_u02_policy_approval",
        "distinct active Supabase Auth sessions",
        "u02_closure_evidence_created_by_this_workflow', false",
        "u02_closure_evidence_exists', exists",
    ):
        require(token in auth_migration, f"Auth approval migration is missing {token!r}")
    for token in (
        retention_hash,
        backup_hash,
        expected_retention_target,
        expected_backup_target,
        "candidate",
        "공식 정책: 아니오",
    ):
        require(token in document, f"human review document is missing {token!r}")

    print(
        "U02 policy bundle PASS: candidate-only CEO-owned CEO+CTO exact-hash approval "
        "retention=6-classes backup=12h encrypted-offsite restore-test=30d"
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (AssertionError, KeyError, OSError, ValueError) as error:
        print(f"U02 policy bundle FAIL: {error}", file=sys.stderr)
        raise SystemExit(1)

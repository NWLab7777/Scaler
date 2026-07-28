#!/usr/bin/env python3
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
REQUIRED = [
    "ops/mac-studio/compose.yaml",
    "ops/mac-studio/env.example",
    "ops/mac-studio/README.md",
    "ops/mac-studio/dreaming-shadow-output.jq",
    "ops/mac-studio/launchd/com.vernier.scaler.health.plist",
    "ops/mac-studio/launchd/com.vernier.scaler.backup.plist",
    "ops/mac-studio/launchd/com.vernier.scaler.dreaming-shadow.plist",
    "scripts/ops/common.sh",
    "scripts/ops/preflight.sh",
    "scripts/ops/backup-database.sh",
    "scripts/ops/backup-storage.sh",
    "scripts/ops/verify-backup.sh",
    "scripts/ops/recovery-drill.sh",
    "scripts/ops/dreaming-shadow.sh",
    "scripts/ops/health.sh",
    "scripts/ops/install-launchd.sh",
]


def fail(message: str) -> None:
    print(f"FAIL: {message}", file=sys.stderr)
    raise SystemExit(1)


for relative in REQUIRED:
    if not (ROOT / relative).is_file():
        fail(f"missing {relative}")

migration_versions: dict[str, Path] = {}
for migration in sorted((ROOT / "supabase/migrations").glob("*.sql")):
    if " " in migration.name:
        fail(f"migration filename must not contain spaces: {migration.name}")
    version = migration.name.split("_", 1)[0]
    if not version.isdigit():
        fail(f"migration filename must start with a numeric version: {migration.name}")
    if version in migration_versions:
        fail(
            "migration version is duplicated: "
            f"{migration_versions[version].name}, {migration.name}"
        )
    migration_versions[version] = migration

compose = (ROOT / "ops/mac-studio/compose.yaml").read_text()
if "postgres:17.9-alpine" not in compose or "internal: true" not in compose:
    fail("recovery compose must pin PostgreSQL 17.9 and use an internal network")
if re.search(r"^\s+ports:\s*$", compose, re.MULTILINE):
    fail("recovery database must not publish a host port")

env = (ROOT / "ops/mac-studio/env.example").read_text()
for forbidden in ("PASSWORD=", "TOKEN=", "SECRET=", "WEBHOOK_URL="):
    if forbidden in env:
        fail(f"env.example contains secret-shaped field {forbidden}")
if "KEYCHAIN_SERVICE=" not in env:
    fail("env.example must refer to Keychain service names")
if 'SCALER_STATE_ROOT="/Users/scalerops/Library/Application Support/Scaler"' not in env:
    fail("env.example must quote SCALER_STATE_ROOT because it contains spaces")
if "PATH=/opt/homebrew/opt/libpq@17/bin:" not in env:
    fail("env.example must expose PostgreSQL 17 tools to launchd")

ops_files = list((ROOT / "scripts/ops").glob("*.sh"))
ops_text = "\n".join(path.read_text() for path in ops_files)
for relation in (
    "storage_backup_runs",
    "recovery_drill_runs",
    "dreaming_runtime_runs",
    "dreaming_proposed_actions",
):
    if re.search(rf"insert\s+into\s+scaler\.{relation}", ops_text, re.IGNORECASE):
        fail(f"ops scripts must not write {relation} directly")
if re.search(r"notion", ops_text, re.IGNORECASE):
    fail("ops scripts must not access Notion")
for token in (
    "governance_status candidate",
    "governance_eligible false",
    "official_knowledge_changed:false",
):
    if token not in ops_text:
        fail(f"candidate evidence boundary missing: {token}")
if "uuidgen" not in (ROOT / "scripts/ops/common.sh").read_text():
    fail("candidate run identifiers must be promotable UUIDs")

preflight = (ROOT / "scripts/ops/preflight.sh").read_text()
if ":'dreaming_agent_id'" in preflight:
    fail("preflight must not rely on psql variable interpolation inside -c")
for token in (
    "20260727054558",
    "20260727054912",
    "approved_retention_or_storage_backup_policy_missing",
    "configured_schedule_slower_than_approved_backup_policy",
    "approved_recovery_objective_missing",
    "approved_dreaming_policy_missing",
    "sponsored_dreaming_agent_missing",
):
    if token not in preflight:
        fail(f"preflight gate missing: {token}")

dreaming = (ROOT / "scripts/ops/dreaming-shadow.sh").read_text()
dreaming_filter = (ROOT / "ops/mac-studio/dreaming-shadow-output.jq").read_text()
for token in (
    '.stage == "shadow"',
    ".official_knowledge_mutation_count == 0",
    ".candidate_write_count == 0",
    "approved_executor_not_configured",
    "critical_error_proposal",
    "SCALER_DREAMING_AGENT_ACTOR_ID",
    "independently_eligible",
    "proposed_payload_hash",
):
    if token not in dreaming + dreaming_filter:
        fail(f"Dreaming Shadow boundary missing: {token}")

recovery = (ROOT / "scripts/ops/recovery-drill.sh").read_text()
for token in (
    "expected_ledger_hash",
    "restored_ledger_hash",
    "expected_storage_manifest_hash",
    "restored_storage_manifest_hash",
    "a successful candidate already uses this recovery point",
    "--profile recovery down -v",
):
    if token not in recovery:
        fail(f"recovery evidence boundary missing: {token}")

health = (ROOT / "ops/mac-studio/launchd/com.vernier.scaler.health.plist").read_text()
if "<integer>900</integer>" not in health:
    fail("health schedule must run every fifteen minutes")
backup = (ROOT / "ops/mac-studio/launchd/com.vernier.scaler.backup.plist").read_text()
if backup.count("<key>Hour</key>") != 2:
    fail("backup schedule must run twice daily")
dreaming_plist = (ROOT / "ops/mac-studio/launchd/com.vernier.scaler.dreaming-shadow.plist").read_text()
if dreaming_plist.count("<key>Weekday</key>") != 2:
    fail("Dreaming Shadow schedule must run twice weekly")

readme = (ROOT / "ops/mac-studio/README.md").read_text()
for phrase in (
    "관리형 Supabase를 공식 원장으로 유지",
    "Notion은 읽거나 수정하지 않는다",
    "공식 증거로 승격",
    "실제 복구 훈련",
):
    if phrase not in readme:
        fail(f"README operational boundary missing: {phrase}")
if "brew install libpq@17 age rclone jq" not in readme:
    fail("README must install the PostgreSQL 17 client explicitly")

print("PASS: Mac Studio ops contract")

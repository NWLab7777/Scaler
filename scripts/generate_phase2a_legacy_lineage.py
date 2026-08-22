#!/usr/bin/env python3
from __future__ import annotations

import argparse
import hashlib
import json
import pathlib
import subprocess
import sys
from typing import Any


ROOT = pathlib.Path(__file__).resolve().parents[1]
PINNED_COMMIT = "5a4a630043213b114be50d4153038799edaa9529"
LEGACY_MIGRATION_ROOT = "supabase/migrations"
ACTIVE_MIGRATION_ROOT = "neokai/supabase/migrations"
EXPECTED_MIGRATION_COUNT = 66
MANIFEST_PATH = (
    ROOT / "docs/dev-scaler/phase-2a/LEGACY_MIGRATION_LINEAGE.json"
)

SPECIALIZE_PATHS = {
    "supabase/migrations/20260726033822_ac01_knowledge_ledger.sql",
    "supabase/migrations/20260726033823_ac02_approval_lifecycle.sql",
    "supabase/migrations/20260726033825_ac02_mcp_access_matrix.sql",
    "supabase/migrations/20260726064453_authenticated_approval_identities.sql",
}
LEGACY_ONLY_PATHS = {
    "supabase/migrations/20260726033826_ac02_notion_authorization_matrix.sql",
    "supabase/migrations/20260726035244_dreaming_runtime_policy.sql",
    "supabase/migrations/20260726102931_runtime_api_and_notion_ingestion.sql",
    "supabase/migrations/20260728031122_bind_u02_policy_approval_payloads.sql",
    "supabase/migrations/20260728034020_u02_authenticated_policy_approval.sql",
}


def git_bytes(*args: str) -> bytes:
    return subprocess.run(
        ("git", "-C", str(ROOT), *args),
        check=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    ).stdout


def reuse_disposition(path: str) -> str:
    if path in LEGACY_ONLY_PATHS:
        return "legacy_only"
    if path in SPECIALIZE_PATHS:
        return "specialize"
    return "deferred"


def build_manifest() -> dict[str, Any]:
    resolved_commit = git_bytes("rev-parse", PINNED_COMMIT).decode().strip()
    if resolved_commit != PINNED_COMMIT:
        raise AssertionError(
            f"pinned commit resolved unexpectedly: {resolved_commit}"
        )
    tree = git_bytes("rev-parse", f"{PINNED_COMMIT}^{{tree}}").decode().strip()
    paths = [
        line
        for line in git_bytes(
            "ls-tree",
            "-r",
            "--name-only",
            PINNED_COMMIT,
            "--",
            LEGACY_MIGRATION_ROOT,
        )
        .decode()
        .splitlines()
        if line.endswith(".sql")
    ]
    if paths != sorted(paths):
        raise AssertionError("pinned migration paths are not sorted")
    if len(paths) != EXPECTED_MIGRATION_COUNT:
        raise AssertionError(
            f"expected {EXPECTED_MIGRATION_COUNT} pinned migrations, found {len(paths)}"
        )

    entries: list[dict[str, Any]] = []
    lineage_rows: list[str] = []
    for ordinal, path in enumerate(paths, start=1):
        content = git_bytes("show", f"{PINNED_COMMIT}:{path}")
        content_hash = hashlib.sha256(content).hexdigest()
        disposition = reuse_disposition(path)
        entry = {
            "ordinal": ordinal,
            "path": path,
            "sha256": content_hash,
            "classification": "vernier_legacy_migration",
            "reuse_disposition": disposition,
        }
        entries.append(entry)
        lineage_rows.append(
            "|".join(
                (
                    str(ordinal),
                    path,
                    content_hash,
                    entry["classification"],
                    disposition,
                )
            )
        )

    lineage_sha256 = hashlib.sha256(
        ("\n".join(lineage_rows) + "\n").encode("utf-8")
    ).hexdigest()
    return {
        "schema_version": 1,
        "source": {
            "git_commit": PINNED_COMMIT,
            "git_tree": tree,
        },
        "legacy_migration_root": LEGACY_MIGRATION_ROOT,
        "active_migration_root": ACTIVE_MIGRATION_ROOT,
        "migration_count": len(entries),
        "digest_algorithm": "sha256",
        "lineage_sha256": lineage_sha256,
        "entries": entries,
    }


def render_manifest(manifest: dict[str, Any]) -> str:
    return json.dumps(
        manifest,
        ensure_ascii=False,
        indent=2,
        sort_keys=False,
    ) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Generate the deterministic Phase 2A legacy migration lineage."
    )
    action = parser.add_mutually_exclusive_group()
    action.add_argument(
        "--write",
        action="store_true",
        help=f"write {MANIFEST_PATH.relative_to(ROOT)}",
    )
    action.add_argument(
        "--check",
        action="store_true",
        help="verify the committed manifest is byte-identical",
    )
    action.add_argument(
        "--output",
        type=pathlib.Path,
        help="write canonical output to a caller-provided path",
    )
    args = parser.parse_args()

    rendered = render_manifest(build_manifest())
    if args.write:
        MANIFEST_PATH.parent.mkdir(parents=True, exist_ok=True)
        MANIFEST_PATH.write_text(rendered, encoding="utf-8")
        return 0
    if args.check:
        existing = MANIFEST_PATH.read_text(encoding="utf-8")
        if existing != rendered:
            raise AssertionError(
                f"{MANIFEST_PATH.relative_to(ROOT)} is not canonical"
            )
        return 0
    if args.output:
        args.output.write_text(rendered, encoding="utf-8")
        return 0
    sys.stdout.write(rendered)
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (
        AssertionError,
        OSError,
        subprocess.CalledProcessError,
        UnicodeError,
    ) as error:
        print(f"Phase 2A lineage generation FAIL: {error}", file=sys.stderr)
        raise SystemExit(1)

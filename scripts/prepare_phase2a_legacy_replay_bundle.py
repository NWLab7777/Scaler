#!/usr/bin/env python3
from __future__ import annotations

import argparse
import hashlib
import json
import pathlib
import subprocess
import sys

from generate_phase2a_legacy_lineage import (
    EXPECTED_MIGRATION_COUNT,
    MANIFEST_PATH,
    PINNED_COMMIT,
    build_manifest,
    git_bytes,
    render_manifest,
)


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Prepare pinned Phase 2A migration blobs for isolated CI replay."
    )
    parser.add_argument("output", type=pathlib.Path)
    args = parser.parse_args()

    if args.output.exists():
        raise AssertionError("bundle output path already exists")
    manifest = build_manifest()
    if MANIFEST_PATH.read_text(encoding="utf-8") != render_manifest(manifest):
        raise AssertionError("committed lineage manifest is not canonical")
    if manifest["migration_count"] != EXPECTED_MIGRATION_COUNT:
        raise AssertionError("lineage migration count changed")

    migrations_dir = args.output / "migrations"
    migrations_dir.mkdir(parents=True)
    prelude = git_bytes(
        "show",
        f"{PINNED_COMMIT}:tests/acceptance_roles.sql",
    )
    (args.output / "acceptance_roles.sql").write_bytes(prelude)

    for entry in manifest["entries"]:
        content = git_bytes("show", f"{PINNED_COMMIT}:{entry['path']}")
        if hashlib.sha256(content).hexdigest() != entry["sha256"]:
            raise AssertionError(
                f"pinned migration hash mismatch at ordinal {entry['ordinal']}"
            )
        output_path = migrations_dir / f"{entry['ordinal']:03d}.sql"
        output_path.write_bytes(content)

    metadata = {
        "schema_version": 1,
        "source_commit": PINNED_COMMIT,
        "migration_count": EXPECTED_MIGRATION_COUNT,
        "seed_count": 0,
        "lineage_sha256": manifest["lineage_sha256"],
    }
    (args.output / "bundle.json").write_text(
        json.dumps(metadata, indent=2) + "\n",
        encoding="utf-8",
    )
    checksum_paths = [
        args.output / "acceptance_roles.sql",
        args.output / "bundle.json",
        *sorted(migrations_dir.glob("*.sql")),
    ]
    checksum_lines = [
        f"{hashlib.sha256(path.read_bytes()).hexdigest()}  "
        f"{path.relative_to(args.output).as_posix()}"
        for path in checksum_paths
    ]
    (args.output / "checksums.sha256").write_text(
        "\n".join(checksum_lines) + "\n",
        encoding="utf-8",
    )
    print(
        "Phase 2A replay bundle PASS: "
        f"migrations={EXPECTED_MIGRATION_COUNT} seeds=0"
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (
        AssertionError,
        FileExistsError,
        OSError,
        subprocess.CalledProcessError,
    ) as error:
        print(f"Phase 2A replay bundle FAIL: {error}", file=sys.stderr)
        raise SystemExit(1)

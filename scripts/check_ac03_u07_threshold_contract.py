#!/usr/bin/env python3
# /// script
# requires-python = ">=3.11"
# ///
# ─── How to run ───
# python3 scripts/check_ac03_u07_threshold_contract.py
from __future__ import annotations

import pathlib
import sys


ROOT = pathlib.Path(__file__).resolve().parents[1]
MIGRATION = ROOT / "supabase/migrations/202607250009_ac03_u07_threshold.sql"
SEED = ROOT / "supabase/seed_ac03_u07_threshold.sql"
ACCEPTANCE = ROOT / "tests/ac03_u07_threshold_acceptance.sql"
RUNNER = ROOT / "scripts/test_ac03_u07_threshold.sh"


def require(text: str, token: str, source: pathlib.Path) -> None:
    if token.lower() not in text.lower():
        raise AssertionError(f"{source.relative_to(ROOT)} is missing {token!r}")


def main() -> int:
    paths = (MIGRATION, SEED, ACCEPTANCE, RUNNER)
    files = {path: path.read_text(encoding="utf-8") for path in paths}
    for source in (MIGRATION, SEED, ACCEPTANCE):
        if files[source].count("$$") % 2:
            raise AssertionError(f"{source.relative_to(ROOT)} has unbalanced dollar quotes")

    for token in (
        "create table scaler.threshold_calculation_registrations",
        "create function scaler.calculate_u07_threshold",
        "configured_resample_count <> 10000",
        "sha256_counter_v1",
        "lower_quantile",
        "before update or delete on scaler.threshold_calculation_registrations",
    ):
        require(files[MIGRATION], token, MIGRATION)

    for token in (
        "insert into scaler.threshold_calculation_registrations",
        "20260725",
    ):
        require(files[SEED], token, SEED)

    for token in (
        "identical registered inputs and seed produced different U07 results",
        "lower confidence bound",
        "resample_count <> 10000",
        "'PASS' as ac03_sub_ac_3_3_1",
    ):
        require(files[ACCEPTANCE], token, ACCEPTANCE)

    for token in (
        "202607250009_ac03_u07_threshold.sql",
        "seed_ac03_u07_threshold.sql",
        "ac03_u07_threshold_acceptance.sql",
    ):
        require(files[RUNNER], token, RUNNER)

    print("AC03 Sub-AC 3.3.1 contract preflight PASS: U07 resamples=10000 deterministic=true")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (AssertionError, FileNotFoundError) as error:
        print(f"AC03 Sub-AC 3.3.1 contract preflight FAIL: {error}", file=sys.stderr)
        raise SystemExit(1)

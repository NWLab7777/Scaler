from __future__ import annotations

import pathlib
import re


def require_ac07_acceptance_runner(
    text: str,
    source: pathlib.Path,
    root: pathlib.Path,
) -> None:
    def matches(pattern: str) -> list[re.Match[str]]:
        return list(re.finditer(pattern, text, re.MULTILINE))

    unique_patterns = (
        (
            "active acceptance database guard source",
            r'^source "\$\{repo_root\}/scripts/lib/acceptance_database\.sh"$',
        ),
        (
            "acceptance roles entry",
            r'^  "\$\{repo_root\}/tests/acceptance_roles\.sql"$',
        ),
        (
            "tracked migrations entry",
            r'^  "\$\{migration_files\[@\]\}"$',
        ),
        (
            "DATABASE_URL branch",
            r'^if command -v psql >/dev/null 2>&1 && \[\[ -n "\$\{DATABASE_URL:-\}" \]\]; then$',
        ),
        (
            "active acceptance database guard call",
            r'^  require_acceptance_database "\$\{DATABASE_URL\}"$',
        ),
    )
    positions: dict[str, int] = {}
    for label, pattern in unique_patterns:
        found = matches(pattern)
        if len(found) != 1:
            raise AssertionError(
                f"{source.relative_to(root)} must contain exactly one {label}; found={len(found)}"
            )
        positions[label] = found[0].start()

    expected_order = (
        "active acceptance database guard source",
        "acceptance roles entry",
        "tracked migrations entry",
        "DATABASE_URL branch",
        "active acceptance database guard call",
    )
    ordered_positions = [positions[label] for label in expected_order]
    if ordered_positions != sorted(ordered_positions):
        raise AssertionError(
            f"{source.relative_to(root)} has unsafe acceptance bootstrap ordering"
        )

    loops = matches(r'^for sql_file in "\$\{sql_files\[@\]\}"; do$')
    if len(loops) != 2:
        raise AssertionError(
            f"{source.relative_to(root)} must execute the shared sql_files list "
            f"once for DATABASE_URL and once for Docker; found={len(loops)}"
        )
    if not positions["active acceptance database guard call"] < loops[0].start() < loops[1].start():
        raise AssertionError(
            f"{source.relative_to(root)} must guard DATABASE_URL before either SQL loop"
        )

    branch_end = text.find("\nfi", loops[0].end())
    if branch_end < 0 or not loops[0].start() < branch_end < loops[1].start():
        raise AssertionError(
            f"{source.relative_to(root)} SQL loops are not separated by the DATABASE_URL branch"
        )

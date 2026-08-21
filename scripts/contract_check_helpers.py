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

    database_loops = matches(r'^  for sql_file in "\$\{sql_files\[@\]\}"; do$')
    docker_loops = matches(r'^for sql_file in "\$\{sql_files\[@\]\}"; do$')
    if len(database_loops) != 1 or len(docker_loops) != 1:
        raise AssertionError(
            f"{source.relative_to(root)} must execute the shared sql_files list "
            "once for DATABASE_URL and once for Docker; "
            f"database_loops={len(database_loops)} docker_loops={len(docker_loops)}"
        )
    database_loop = database_loops[0]
    docker_loop = docker_loops[0]
    if not positions["active acceptance database guard call"] < database_loop.start():
        raise AssertionError(
            f"{source.relative_to(root)} must guard DATABASE_URL before its SQL loop"
        )

    branch_end = text.find("\nfi", database_loop.end())
    if branch_end < 0 or not database_loop.start() < branch_end < docker_loop.start():
        raise AssertionError(
            f"{source.relative_to(root)} SQL loops are not separated by the DATABASE_URL branch"
        )

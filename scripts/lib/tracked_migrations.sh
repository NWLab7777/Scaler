#!/usr/bin/env bash

load_tracked_migrations() {
  local repo_root="$1"
  local relative_path
  migration_files=()

  if git -C "${repo_root}" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    while IFS= read -r relative_path; do
      migration_files+=("${repo_root}/${relative_path}")
    done < <(git -C "${repo_root}" ls-files 'supabase/migrations/*.sql' | LC_ALL=C sort)
  else
    while IFS= read -r relative_path; do
      migration_files+=("${relative_path}")
    done < <(find "${repo_root}/supabase/migrations" -type f -name '*.sql' ! -name '* 2.sql' | LC_ALL=C sort)
  fi

  if [[ "${#migration_files[@]}" -eq 0 ]]; then
    echo "No canonical migration files were found." >&2
    return 1
  fi
}

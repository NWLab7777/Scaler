#!/usr/bin/env bash

require_acceptance_database() {
  local database_url="$1"
  local database_name
  local missing_cluster_roles

  database_name="$(
    psql "${database_url}" -v ON_ERROR_STOP=1 -Atqc \
      'select current_database()'
  )"
  if [[ "${database_name}" != "scaler_acceptance" ]]; then
    echo "Refusing acceptance migrations outside the scaler_acceptance database." >&2
    return 1
  fi

  missing_cluster_roles="$(
    psql "${database_url}" -v ON_ERROR_STOP=1 -Atqc "
      select coalesce(string_agg(required.role_name, ',' order by required.role_name), '')
      from (values ('anon'), ('authenticated'), ('service_role')) required(role_name)
      where not exists (
        select 1
        from pg_catalog.pg_roles existing
        where existing.rolname = required.role_name
      )
    "
  )"
  if [[ -n "${missing_cluster_roles}" ]] \
    && [[ "${SCALER_ACCEPTANCE_ALLOW_CLUSTER_ROLES:-0}" != "1" ]]; then
    echo "Acceptance requires cluster-wide roles (${missing_cluster_roles})." >&2
    echo "Use the isolated Docker path or set SCALER_ACCEPTANCE_ALLOW_CLUSTER_ROLES=1 for a disposable cluster." >&2
    return 1
  fi
}

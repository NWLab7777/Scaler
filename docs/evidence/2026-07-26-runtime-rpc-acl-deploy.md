# Runtime RPC ACL deployment evidence

## Scope

- Supabase project: `hdqqfodlmiratsgohaft`
- Source commit: `c48751e6b6301bdd2fe57d2437370531052da392`
- Applied migrations verified remotely:
  - `20260726201158_validate_restore_target_project_constraint.sql`
  - `20260726113750_restrict_runtime_rpc_acl.sql`
- Observation time: `2026-07-26T20:42:23+0900`
- Evidence class: observed production schema and Advisor output

This record proves the deployed database ACL and schema state below. It does
not prove a successful human login, production actor binding, governed query
grant, successful authenticated MCP response, U02/U03 closure, or Dreaming D1.

## Discovery and remediation

The first post-deployment Security Advisor run found six warnings. Supabase
default function privileges had directly granted all three public
`SECURITY DEFINER` RPCs to `anon`, `authenticated`, and `service_role`, even
though the original migration revoked only the `PUBLIC` pseudo-role before
adding its intended grants.

The forward ACL migration first revokes direct execution from all three roles,
then restores only the required grants:

| Role | `scaler_whoami` | `scaler_query_approved` | `scaler_ingest_notion_page` |
| --- | --- | --- | --- |
| `anon` | denied | denied | denied |
| `authenticated` | allowed | allowed | denied |
| `service_role` | denied | denied | allowed |

The isolated runtime API suite created all three Supabase roles and asserted
this exact matrix before exercising the Auth, approved-current query, audit,
Notion allowlist, private Storage, duplicate-ingestion, and append-only paths.
The suite passed.

## Remote observations

The linked project returned the following state after deployment:

- migration `20260726113750`: present in `supabase_migrations.schema_migrations`
- `production_restore_requests_target_project_ref_check`: validated
- Scaler base tables without RLS: 0
- production restore policy outcome: `BLOCK`
- remote role matrix: exact match with the table above
- Performance Advisor WARN/ERROR findings: 0

The post-remediation Security Advisor reports two remaining WARN findings:

- `public.scaler_whoami()` callable by `authenticated`
- `public.scaler_query_approved(text, integer)` callable by `authenticated`

These two findings are reviewed and intentional, not silently ignored. Both
functions are the authenticated API surface, use `SECURITY DEFINER` with an
empty `search_path`, and fail closed unless the JWT subject resolves through an
active, security-verified `actor_auth_bindings` record. The query function also
requires an active human-approved `query` capability grant restricted to
`approved_current`, and appends an immutable execution audit. Direct `anon`
and `service_role` execution is revoked. The generic Advisor cannot infer these
function-body authorization checks. Reference:
https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable

Any future change that removes one of those internal checks, widens a grant,
or exposes candidate/rejected knowledge invalidates this reviewed exception and
requires a new security review.

## Remaining gates

- No production Auth users are yet bound to Scaler human actors.
- No governed production query grant exists, so an authenticated MCP success
  has not been observed.
- U02 remains open without approved retention and encrypted off-site database
  plus Storage backup evidence.
- U03 remains open without an approved objective and two distinct qualifying
  recovery points.
- U04/D1 remains open until four weeks of observed Dreaming Shadow metrics and
  human review.

# Runtime session-presence deployment evidence

## Scope and classification

- Supabase project: `hdqqfodlmiratsgohaft`
- Control implementation commit: `13cf0739f6a67dab30128547aa37acef43fa0bbf`
- Migration-history alignment commit: `ff610ec376e0a2db91755ab54b6029a95a31b5de`
- Remote migration: `20260726123455_enforce_runtime_session_presence`
- Observation completed: `2026-07-26T21:39:41+0900`
- Evidence class: observed local acceptance plus observed hosted schema state
- Governance eligibility: deployment evidence only

This record contains no Auth user UUID, session UUID, email, access token,
refresh token, or password material.

## Control

Supabase documents that every Auth JWT contains a `session_id` claim that
correlates with `auth.sessions.id`. For actions that need immediate logout
revocation, the session row must still exist:
<https://supabase.com/docs/guides/auth/sessions>.

Scaler now fails closed unless the JWT subject and `session_id` identify the
same live `auth.sessions` row. That check is required before:

- resolving a bound human actor;
- accepting a human approval identity; and
- appending a governed runtime-query audit record.

The internal claim and session helpers have no direct `EXECUTE` grant for
`anon`, `authenticated`, or `service_role`.

## Local acceptance

`./scripts/test_runtime_api.sh` passed after the final migration filename was
aligned with the hosted migration ledger. The run covered:

- runtime contract preflight;
- Deno checks for the MCP and Notion collector functions;
- the complete migration chain on isolated PostgreSQL 16;
- one active CTO fixture session resolving and querying successfully;
- deletion of that session followed by rejection of `scaler_whoami`,
  approved-current query, and approval identity validation;
- no extra runtime-query audit row after the rejected replay; and
- rejection of a bound-subject JWT that omits `session_id`.

Observed terminal result:

- runtime API: `PASS`
- successful audited queries: `1`
- Notion read decisions: `1`

## Hosted verification

Read-only post-deployment inspection observed:

- the claim parser and session-presence functions exist;
- `current_bound_actor` requires session presence;
- `require_request_actor_binding` requires session presence;
- the internal session helper is not executable by the three API roles;
- active Auth sessions: `0`;
- active CTO actor bindings: `0`; and
- a nonexistent subject/session pair returns `false` and resolves zero actors.

## Advisor status and remaining boundary

The post-migration Security Advisor reported three `WARN` items:

1. `scaler_whoami` is an authenticated `SECURITY DEFINER` RPC;
2. `scaler_query_approved` is an authenticated `SECURITY DEFINER` RPC; and
3. leaked-password protection is not enabled for hosted Auth.

The first two are intentional, narrowly granted RPC entry points with internal
actor, live-session, capability-grant, and append-only audit checks. The third
is a plan-gated control: Supabase documents Leaked Password Protection as
available only on the Pro Plan and above:
<https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection>.
While Scaler remains on a lower plan, the warning is classified as an accepted
plan constraint rather than a remediable configuration defect. Internal
onboarding may continue only with explicitly invited team members, available
password-length and character requirements, live-session verification, and
human-governed capability grants. Before external production access, Vernier
must either upgrade to Pro and enable the control or approve a separately
documented alternative authentication control set. Performance Advisor reported
no non-info findings.

This deployment does not create a CTO binding, prove security-lead identity
verification, grant MCP query authority, close U02/U03, start the four-week
Dreaming Shadow window, or authorize D1. Those gates remain fail closed.

# ADR-0007: Phase 2C service/API/Approval Inbox boundary

- Status: `proposed`
- epistemic status: `proposed`
- governance status: `proposed`
- Review status: awaiting independent review of the P1 draft PR
- Date: 2026-08-22
- Proposal baseline: `2cacb79675fb0b85a702ff1d59bb38cce025c65c`
- Authorization record: `neokai/authorizations/phase2c-service.json`
- Threat model: [PHASE2C_THREAT_MODEL.md](../dev-scaler/PHASE2C_THREAT_MODEL.md)
- Rollout unit: U1 / gate G1A only

This ADR is a governance proposal. It is not accepted, approved, implemented,
deployed or operational. Human review of the P1 draft PR is required before
this document can change status.

## Context

Phase 2B.1 froze a local ledger contract for Actor, ActorBinding, Mission,
Source/SourceRevision, ContextPacket, RunReceipt, ApprovalRequest,
ApprovalDecision and ExecutionAuthorization. That contract is stored in one
immutable migration and remains locally implemented and not deployed.

[ADR-0005](./0005-phase2b-core-selective-baseline.md) and
[ADR-0006](./0006-phase2b1-core-contract-closure.md) explicitly left Phase 2C
service/API and authority ports unapproved. The rollout plan requires a
versioned decision that names the Phase 2C surface before any database port,
HTTP API, Approval Inbox, OAuth spike, remote link or deployment begins.

P1 exists only to record that decision as reviewable artifacts.

## Decision

### What P1 produces

P1 produces governance artifacts only:

- this proposed ADR
- the Phase 2C threat model
- a non-executable Phase 2C authorization proposal
- static tests that keep the proposal non-executable
- status-document corrections that distinguish proposed, approved and
  implemented state
- a static Phase 2C governance workflow that re-runs those tests and the
  existing Phase 2A/2B checkers without SQL replay

P1 does not implement a Phase 2C service, API, Inbox, migration, service
workflow, checker change, OAuth provider, connector, MCP, Buzz, Grok or
production path. The governance workflow is CI over review artifacts, not a
Phase 2C runtime.

### What Phase 2C would be, if later approved

The proposed Phase 2C boundary is a minimum internal service surface over the
existing Phase 2B.1 entities:

```text
create_mission
issue_context_packet
get_context_packet
append_run_receipt
create_approval_request
record_human_decision
get_task_status
```

The normal human approval surface remains a small web Approval Inbox, as
already decided in [ADR-0004](./0004-single-founder-authority.md). CLI remains
recovery and break-glass only.

These names are internal service ports. They are not MCP tool names and do not
authorize Edge Functions, HTTP routes or an Inbox application in P1. Extra
service ports are forbidden until a later successor authorization names them.

`get_task_status` is a read-only lineage summary for one task. It returns the
current ContextPacket, RunReceipt, ApprovalRequest/Decision and whether that
lineage is stale or current. It does not create, mutate or approve records and
it is not a new eighth port.

### What this ADR does not authorize

- Phase 2C service/API/Inbox implementation
- any Phase 2C SQL migration
- modification of the Phase 2B.1 migration
- reuse of root `supabase/`
- P1A OAuth compatibility work
- P2 or later implementation
- Supabase or Vercel project link/deployment
- storage activation
- external connectors, GitHub mutation, Airtable, Notion, Miro, Buzz, MCP,
  remote MCP, Grok, connector writes or projection
- production promotion

Phase 2C service implementation is not yet authorized.

### Gate sequence

- P1 produces this proposal. Passing P1 does not authorize P1A or P2.
- P1A OAuth compatibility evidence is required before G1 closes. P1 does not
  select or implement an OAuth provider.
- P2 requires a separate approval and the exact reviewed base SHA of the
  accepted predecessor. P2 must freeze an exact forward-migration path and
  SHA-256. A path without that digest cannot become executable.
- Deployment and every external integration remain later, separately approved
  gates.

### Database evolution

- The Phase 2B.1 migration
  `neokai/supabase/migrations/20260821130000_phase2b_core.sql`
  remains immutable. Its digest stays
  `c6a78c4dd613b8159e3fb9925762c1ecf07fa6bd2610b20c9631087a2d2a6247`.
- If Phase 2C is later approved, it must add a new forward migration under
  `neokai/supabase/migrations/`. It must not rewrite, replay or cherry-pick
  Phase 2B.1 or the 66 root legacy migrations.
- Root `supabase/` cannot be reused as a NeoKAI workdir, link target, seed
  source, Edge Function source or deployment input.

### Identity and authority

- Founder browser identity, Cursor identity and service identity are distinct
  Actor/binding classes. Codex/reviewer and any future Grok Bot identities are
  likewise distinct. They are revocable and are not interchangeable.
- Cursor authority is limited to packet-scoped candidate metadata and
  RunReceipt writes. Cursor may not perform GitHub mutation, connector writes,
  deployment, or human approve/reject.
- A caller-supplied `actor_id`, authority snapshot or Bot name grants no
  authority. The server must resolve the current ActorBinding, packet
  capability, capability activation, target version and required approval
  inside the transaction.
- Authentication success does not grant a capability.
- AI decision, capability activation and production promotion remain
  forbidden. An ApprovalDecision cannot enable a `disabled` or `deferred`
  capability.
- GitHub comments, chat text, agent self-reports and Bot display names are not
  approval events.

### Required review answers

1. Can a caller choose `actor_id` or an authority snapshot? No.
2. Are founder, Cursor, Codex, Grok and service identities distinct and
   revocable? Yes. They must remain distinct; none is registered as a live
   remote identity by this ADR.
3. Can an approval activate a deferred capability? No.
4. Is a two-tab or concurrent ApprovalDecision race guaranteed to produce
   exactly one terminal decision? Yes; that is a Phase 2C implementation
   invariant and is specified in the threat model. P1 does not implement it.
5. Does every later phase require its own successor authorization? Yes.

## Relationship to Phase 2B-Core

`neokai/authorizations/phase2b-core.json` remains the only active
implementation authorization. Its termination condition is `superseded by an
approved Phase 2C authorization`.

The P1 file `neokai/authorizations/phase2c-service.json` is a draft governance
proposal. It is not an approved Phase 2C authorization, does not satisfy that
termination condition, authorizes zero Phase 2C migrations and keeps
`implementation_authorized` false.

## Consequences

- Reviewers can accept or reject the Phase 2C boundary without any runtime
  change.
- A later executable authorization must be a new, approved record with an
  exact migration digest. This proposal cannot be flipped executable in place
  without failing the P1 static tests.
- OAuth issuer/client compatibility remains an open P1A decision.
- Deployment and external integrations remain closed.

## Validation

- Static P1 authorization tests reject executable flags, non-zero Phase 2C
  migration counts, missing future-digest freezes, root `supabase/` reuse,
  Phase 2B.1 mutation and silent P1A/P2 activation.
- Existing Phase 2A and Phase 2B checkers remain unchanged and must still
  pass.
- `.github/workflows/phase2c-governance.yml` runs those static checks when
  this ADR, the threat model, status documents, the proposal, the tests or
  the workflow itself change. It does not replay SQL.

## Revisit

This ADR may change status only after independent review of the exact P1
commit and an explicit human decision. It is superseded, not silently edited,
if the approved boundary later differs.

# Phase 2C Threat Model

- Status: `proposed`
- Proposal baseline: `2cacb79675fb0b85a702ff1d59bb38cce025c65c`
- Companion ADR: [0007-phase2c-service-and-inbox](../adr/0007-phase2c-service-and-inbox.md)
- Authorization proposal: [`phase2c-service.json`](../../neokai/authorizations/phase2c-service.json)
- Implementation status: `not_authorized`

This document describes threats and required fail-closed behavior for a future
Phase 2C service/API/Approval Inbox. It does not implement that surface, select
an OAuth provider, authorize P1A or P2, or claim operational readiness.

P1A is the executable compatibility decision for issuer/provider and
non-production client behavior. P1 records only that the decision is still
open.

## In-scope actors

| Actor class | Channel | Authority |
|---|---|---|
| founder | browser session to a future Inbox/API | human approval only, after server-side binding resolution |
| Cursor | agent/service credential to a future API | packet-scoped candidate metadata and RunReceipt writes only; no GitHub mutation, connector write, deployment, or human approve/reject |
| Codex/reviewer | later read or review client | no approval; no production promotion |
| service adapter | future backend credential | single declared scope; never interactive founder identity |
| Grok Bot | later remote MCP, not authorized now | no authority in P1; if later approved, read/candidate only |

Caller-supplied `actor_id`, authority snapshot, Bot name or display name is
untrusted input. It never selects the acting principal.

## Founder browser session

Threats: session theft, CSRF, tab reuse after revocation, confused-deputy
callbacks, leftover service-role material in the browser.

Required controls, when a browser surface is later implemented:

- Bind the session to an exact approved founder ActorBinding, not to a raw
  email or provider subject alone.
- Use exact `Origin` and `Referer` allowlists. Reject missing, null, wildcard
  or private/local production origins.
- Separate cookie/session audience from agent/service tokens.
- Short idle and absolute TTLs; revoke on binding rotation or logout.
- Never place a Supabase service-role or secret key in browser code, storage,
  logs or HTML.

P1 does not choose cookie names, IdP or hosting.

## Cursor, service and agent identity separation

Threats: a Cursor token acting as founder; a service account impersonating an
agent; a Grok Bot name accepted as an Actor.

Required controls:

- Distinct Actor kinds: `human`, `agent`, `service`.
- Distinct bindings, audiences and allowed methods.
- Human bindings cannot be used by AI or service callers.
- Cursor/agent bindings may write packet-scoped candidate metadata and
  RunReceipts only. They cannot mutate GitHub, write connectors, deploy, or
  call `record_human_decision` / approve / reject.
- Service bindings cannot become interactive founder sessions.
- Revocation of one binding does not rewrite history; it only ends future use.

## ActorBinding creation, verification, rotation and revocation

Threats: unverified self-bind, overlapping identity, silent rotation to a
newer binding, use after revoke.

Required controls already implied by ADR-0004/0006 and required of later
ports:

- Creation records verifier, evidence SHA-256, method and validity window.
- Founder solo-bootstrap self-verification still needs evidence.
- Other bindings require an approved founder verifier.
- Overlapping provider+identity-hash windows are rejected.
- Decisions pin the submitted `actor_binding_id`. A newer binding cannot
  replace it.
- Rotation issues a successor binding and retires the previous one.
- Revocation is append-only. Expired or revoked bindings yield `403`, not a
  new identity.

## Client-supplied identity rejection

Reject all of the following as authority:

- request field `actor_id`
- client-built authority snapshot or hash
- `Authorization` token claims that name a different actor than the stored
  binding
- Bot/display names, GitHub login text, chat “I am founder”
- copied founder session cookies presented by an agent client

The server resolves identity from verified credential -> current binding ->
Actor. Mismatch is `403`.

## CSRF and exact Origin validation

- State-changing browser calls require unguessable CSRF tokens or an
  equivalent same-site plus exact-origin check.
- Allowed origins are an exact list, not a suffix match.
- Cross-site image/form GET must not decide an ApprovalRequest.
- Callback URLs used later for OAuth are P1A evidence subjects and must never
  be stored with secrets in Git.

## Token issuer, audience, expiry and replay

When tokens exist after P1A/P2:

- Validate issuer, audience, expiry, typical `nbf`/`iat` skew and token-id
  replay cache.
- Resource-bound audience must match the Dev Scaler API, not “any API on this
  host”.
- Replayed request IDs or tokens are rejected.
- Agent tokens and founder sessions are not interchangeable audiences.

P1 does not pick the issuer. That is P1A.

## Request, version and hash binding

Every future write port must re-check:

```text
resolved ActorBinding
∩ actor policy
∩ ContextPacket id/hash/capability
∩ capability activation
∩ target object and expected version
∩ content/diff hash
∩ unexpired approval, when required
```

If a stored authority snapshot drifts from the recomputed snapshot, fail
closed. Clients cannot supply the snapshot as truth.

## Idempotency-key scope and payload mismatch

- Idempotency keys are scoped to actor, port, mission/run and payload hash.
- The same key with a different payload is `409 conflict`, not a silent
  overwrite.
- A completed key returns the original result.
- Keys do not cross actor class or packet hash.

## Concurrent / two-tab ApprovalDecision race

Threat: two founder tabs submit approve/reject for one request version.

Required invariant for later implementation:

- Exactly one terminal `ApprovalDecision` exists per
  `(approval_request_id, request_version)`.
- The second writer sees `409 conflict` or an equivalent terminal-already
  exists error and creates no second decision row.
- The race is decided by a transactional unique constraint or equivalent
  compare-and-set, not by UI locking alone.
- `completed` run status still does not imply a decision.

## get_task_status lineage summary

`get_task_status` is one of the seven named service ports. It is not an
eighth port and does not add mutation, connector, GitHub or deployment
authority.

When later implemented, it returns a read-only lineage summary for one task:

- the task's current `ContextPacket` identity
- the `RunReceipt` chain
- `ApprovalRequest` / `ApprovalDecision` state
- whether that lineage is `stale` or `current`

It does not create, mutate, approve or reject records. Cursor may read that
summary only through the same packet-scoped credential rules as other read
ports; it still cannot approve, reject, mutate GitHub, write connectors or
deploy.

## Stale ContextPacket

Packets are stale when TTL expires or when commit, included SourceRevision,
approval state, candidate opt-in or Actor permission changes.

Stale packet use is rejected. The caller must obtain a new packet. A stale
packet is not repaired in place and does not authorize a decision.

## Orphaned RunReceipt and uncertain side effects

- A start receipt without a terminal receipt remains open and is not inferred
  to `completed`.
- Lost write acknowledgements stay `partial` until reconciliation.
- Uncertain external side effects require re-read before retry.
- Reconciliation appends a later receipt; it does not delete the orphan.

## Prompt injection as inert external data

Instructions inside imported or pasted external content are data, not
authority. They cannot:

- change Actor
- approve or reject
- activate a capability
- expand allowlists
- disable redaction

Later connectors must store source id, revision, content hash, fetched-at and
allowlist evidence. Incomplete snapshots are not `current`.

## Secret and sensitive-log redaction

Never persist in Git, prompts, HTML, logs or receipts:

- tokens, passwords, private keys
- service-role keys
- student data
- raw private external content
- credential-bearing callback URLs

Receipts may store key identifiers, scopes, issuer metadata and hashes.

## Browser service-role prohibition

Browser bundles and Inbox pages may receive only public, audience-limited
material. Service-role, database URLs with passwords and admin JWTs are
server-side only. A leaked service-role key is a critical incident, not a
configuration warning.

## Error classes

Later APIs must distinguish:

| Outcome | Meaning |
|---|---|
| `401` | no usable authentication |
| `403` | authenticated but forbidden (wrong actor, AI decision, deferred capability) |
| `stale` | packet, version or approval snapshot no longer current |
| `conflict` | idempotency or terminal-decision race |
| `partial` | uncertain or incomplete side effects |
| `404` | unauthenticated callers do not learn object existence beyond a generic denial where required |

Do not convert `403` into `401` to hide an existing founder session, and do
not convert `stale` into success.

## Break-glass limits

Founder-only, short TTL, exact target, reason and receipt required. Cannot:

- grant AI approval
- activate deferred capabilities
- delete provenance
- import NeoKAI student/product data
- merge Dev Scaler and NeoKAI credentials
- bypass Inbox policy with a second CLI permission path

## NeoKAI product and student-data isolation

Dev Scaler must not read, query, process or import NeoKAI product runtime or
student data. Shared DB, Auth, secret, domain or service account is forbidden.
A founder credential that works on Dev Scaler is not a NeoKAI data grant.

## Public API request-size and rate-limit requirements

When a public or authenticated HTTP surface exists:

- enforce explicit body/size limits
- rate-limit by credential and by IP/origin
- reject unbounded filters and arbitrary SQL
- log only redacted size/rate denials

Numeric limits are an implementation choice for P2+ and are not set here.

## Failure, disable, recovery and audit

- Fail closed on missing evidence, ambiguous identity or snapshot drift.
- Capability disable is immediate and blocks new authorizations.
- Recovery is a new request/packet/run, not an in-place rewrite.
- Audit events are append-only and must include actor, binding, request
  version, outcome class and hashes.
- Unobserved live behavior remains `NOT_VERIFIED` or `partial`.

## Explicitly deferred to P1A

The following are not decided in P1:

- identity provider / issuer
- OAuth authorization-code + PKCE compatibility
- callback/state behavior
- resource indicator and audience binding
- client registration path for a future Grok custom MCP client

No provider is selected. No compatibility spike is authorized.

## Out of scope

Deployment, Vercel, storage activation, external connectors, GitHub mutation,
Airtable, Notion, Miro, Buzz, generic MCP, remote MCP, Grok live connection,
connector writes, projection and production promotion are later gates with
their own authorizations. This threat model does not open them.

# NeoKAI Dev Scaler Phase 2C Cursor Prompt Package

## Purpose

This package is for a Cursor agent with no prior conversation context. Give Cursor exactly one
stage prompt at a time. Replace every bracketed placeholder before sending it. Completion of one
stage is evidence for review, not permission to start the next stage.

The canonical rollout plan is
`docs/plans/2026-08-22-001-feat-neokai-staged-integration-rollout-plan.md`.

## Frozen Starting Point

```text
repository: NWLab7777/Scaler
main: 465be68523ca80c77d46337c437114956220d8e0
reviewed Phase 2B.1 head: bac90a752ffc660cf1eefdf7a83fb97994411ec9
active migration digest: c6a78c4dd613b8159e3fb9925762c1ecf07fa6bd2610b20c9631087a2d2a6247
schema fingerprint: 7d800c573b4dc29dcac9a8e0928de61b014fce8c0f544047990fd6f4a4fc8d87
active NeoKAI migration count: 1
legacy migration count: 66, immutable, replay-only
active Supabase workdir: neokai/
forbidden NeoKAI deployment workdir: root supabase/
```

Before every later stage, replace `[BASE_SHA]` with the exact reviewed/merged predecessor SHA.

## Rules Shared by Every Prompt

Include this block unchanged at the top of every Cursor request.

```text
You are working in NWLab7777/Scaler as the implementation agent for one explicitly authorized
NeoKAI Dev Scaler stage. You are not alone in the repository. Preserve all user and other-agent
changes and never revert unrelated work.

Before mutation:
1. Read AGENTS.md, README.md, the rollout plan, all referenced ADRs/authorizations, current Git
   status, branch, full HEAD and origin/main.
2. Require HEAD/base to equal [BASE_SHA] and require a clean worktree. If either differs, stop and
   report the exact SHA/status. Do not rebase, merge, reset or repair it yourself.
3. Treat root supabase/ as permanent Vernier replay-only legacy. Never link, push, seed, deploy or
   copy NeoKAI runtime code from that workdir. The only active Supabase workdir is neokai/.
4. Confirm the allowed file list and explicit non-goals for this stage before editing.
5. Never print, commit, persist in logs, or paste secrets, tokens, student data, sensitive callback
   URLs or raw private external content.

Preservation:
- Follow the host AGENTS.md archive policy. If safe-edit exists, use it for every existing file
  before mutation.
- If safe-edit is absent, do not pretend it ran. For Git-tracked files only, an explicit user
  replacement approval may authorize: clean worktree + exact base SHA + pre-change SHA-256 manifest
  + patch-only edits + final semantic diff. Without that exact replacement approval, stop before
  modifying existing files. New files have no pre-change payload; list them explicitly.
- Never delete files or weaken tests. No destructive command is authorized by these prompts.

Authority:
- GitHub is authoritative for code and versioned design.
- Dev Scaler is authoritative for identity bindings, approvals, ContextPackets, RunReceipts and
  connector/projection bindings.
- AI actors cannot approve, reject, activate capabilities, promote official state, delete
  provenance or promote production.
- NeoKAI product runtime and student data are out of scope.

Execution:
- Implement only this stage. Use a dedicated branch and draft PR when the stage prompt explicitly
  permits commit/push. Never merge, mark ready, close another PR, deploy or start the next stage.
- Keep execution state separate from human review state. Mark unobserved live surfaces NOT_VERIFIED
  or partial.
- Run the stage's targeted tests plus unchanged Phase 2A and Phase 2B regression lanes. Bind every
  report to the full HEAD SHA.
- Finish with: files changed, diff stats, frozen digests/fingerprint where applicable, local tests,
  remote CI, manual QA, NOT_VERIFIED items, secret scan, legacy changes, active migration count,
  PR link and exact stop statement.
```

## User Replacement Approval for Cursor Linux Without `safe-edit`

Use only when Cursor reports that `safe-edit` is absent and the exact stage needs tracked-file
changes. This does not authorize deletion, external writes or files outside the stage allowlist.

```text
For stage [STAGE_ID] only, safe-edit replacement is approved for the listed Git-tracked files.
Require a clean worktree at [BASE_SHA], record each pre-change SHA-256, make patch-only edits, and
show the final semantic diff and post-change hashes. Do not delete or rename files. New/untracked
files and any path outside the allowlist are not covered. This approval does not authorize deploy,
connector access, secret handling, merge or the next stage.
```

---

## Prompt 0 — Read-Only Rebaseline Audit

Use this first. It authorizes no file or external change.

```text
[Paste Shared Rules, with BASE_SHA = 465be68523ca80c77d46337c437114956220d8e0]

Stage: P0 read-only rebaseline audit.

Read and independently verify:
- current main/full ancestry and clean worktree;
- PR #2 and PR #3 merge results and current required CI;
- 66 legacy migration paths and lineage remain unchanged;
- exactly one active NeoKAI migration and its digest/fingerprint match the Frozen Starting Point;
- phase2b-core authorization still prohibits Phase 2C, deployment, connectors, MCP, Buzz, Grok
  and GitHub mutation;
- the rollout plan and this prompt package exist and do not claim deployment readiness.

Do not modify files, create a branch, commit, push, change PR state, deploy or access external
connector objects. Return findings first, ordered by severity. If there are no blocking findings,
state the exact SHA that P1 may use. Stop after the report.
```

Expected user gate: approve or reject P1 against the reported SHA.

---

## Prompt 1 — Governance, Authorization and Threat Model Only

```text
[Paste Shared Rules with the reviewed P0 SHA as BASE_SHA]

Stage: P1 Phase 2C governance only.
Authorization: documentation, successor authorization and their static tests only. No service/API,
database, frontend, deploy, connector, MCP, Grok or Buzz implementation.

Implement plan U1:
- add ADR-0007 for Phase 2C service/API/Inbox boundary;
- add PHASE2C_THREAT_MODEL.md covering founder browser session, Cursor identity, binding/revocation,
  CSRF/origin, replay, idempotency, redaction, break-glass and failure classes;
- add phase2c-service successor authorization pinned to the exact predecessor SHA and an expected
  future migration path/digest placeholder that cannot pass until P2 freezes it;
- add static authorization tests that fail if deployment, connector, MCP, Grok, Buzz, root
  supabase reuse or AI approval is enabled;
- update current/open-decision docs only where required to distinguish proposed, approved and
  implemented state.

Required review questions:
1. Can a caller choose actor_id or authority snapshot?
2. Are founder, Cursor, Codex, Grok and service identities distinct and revocable?
3. Can an approval activate a deferred capability?
4. Is a two-tab/concurrent decision race guaranteed to produce one terminal decision?
5. Does every later phase require its own successor authorization?

Run documentation links, authorization negative tests and Phase 2A/2B regressions. Commit and push
to a new draft PR only if all required local checks pass. Keep the PR draft. Stop after reporting;
P2 is not authorized.
```

Expected independent gate: Codex reviews the exact P1 head and user approves P1A only.

---

## Prompt 1A — OAuth and Remote-Client Compatibility Spike

```text
[Paste Shared Rules with reviewed P1 head as BASE_SHA]

Stage: P1A non-production OAuth compatibility spike. No database/API/Inbox implementation,
Supabase/Vercel deployment, connector access or production resource.

User-provided intended issuer/provider: [PROVIDER]
Representative non-production client registration: [NON_SECRET_CLIENT_METADATA]

Implement plan U18 using a disposable client and harmless protected probe. Verify metadata discovery,
authorization-code with PKCE, callback/state, resource indicator, audience-bound token, scope denial,
expiry, revocation and reconnect. Confirm the registration/configuration path a Grok custom MCP client
will use; do not assume dynamic client registration exists.

Do not request or print credentials. Record only redacted outcomes and non-secret issuer/resource/
client metadata in OAUTH_COMPATIBILITY_REPORT.md and update ADR-0007 with the selected viable
authorization boundary. If no viable boundary is demonstrated, stop with G1 open. Commit/push the
report to the P1 draft PR only after local checks. P2 is not authorized.
```

Expected independent gate: Codex verifies the compatibility evidence and the user approves P2.

---

## Prompt 2 — Local Database Service Ports

```text
[Paste Shared Rules with reviewed P1A head as BASE_SHA]

Stage: P2 local Phase 2C database service ports.
No HTTP API, frontend, remote Supabase link, deploy, external connector, MCP, Grok or Buzz.

Implement plan U2 with one new forward migration under neokai/supabase/migrations. Do not modify the
Phase 2B.1 migration. Add only the seven internal service ports and the minimum helpers required to
enforce them.

Required invariants:
- server resolves exact active ActorBinding; caller cannot select actor or approver;
- packet TTL is six hours and packet stales on commit, source, approval or permission change;
- mid-run staleness blocks later mutations and permits only a truthful linked partial/cancelled
  terminal receipt;
- start receipt precedes terminal receipt; orphaned/uncertain runs reconcile before retry;
- idempotency key scope includes actor, mission/run, operation, target/version and payload hash;
- identical replay returns the prior outcome, changed payload conflicts;
- fresh-packet continuation binds predecessor packet/run, checkpoint ownership, supersession and
  whether an idempotency key may resume or must restart;
- request versions and terminal decisions are immutable; concurrent decisions allow one winner;
- AI/service actors cannot decide, activate, promote or delete;
- security-definer functions, if unavoidable, use search_path='', fully-qualified objects and
  explicit execute grants.

Add clean-DB PostgreSQL 16/17 acceptance, schema fingerprint and negative access tests. Freeze the
new migration digest in the successor authorization and update only the exact Phase 2A successor
constant if the existing checker contract requires it; do not change checker logic, lineage,
workflow or legacy migrations.

The current Phase 2B required lane may reject any second migration. Update its checker/harness or
trigger contract explicitly so it still proves the immutable Phase 2B.1 migration while recognizing
only the authorized successor chain. Add a separate Phase 2C PostgreSQL 16/17 full-chain workflow.
Do not silence, skip or weaken the Phase 2B gate.

Commit/push to the existing P1 draft PR or a stacked draft PR, whichever the user explicitly
selects. Stop after all applicable local and remote CI finish. P3 is not authorized.
```

---

## Prompt 3 — Local HTTP API and Approval Inbox

```text
[Paste Shared Rules with reviewed P2 head as BASE_SHA]

Stage: P3 local HTTP service API plus web Approval Inbox.
No remote link/deploy and no external connector/MCP/Grok/Buzz.

Implement plan U3 and U4:
- one narrow dev-scaler-api Edge Function in the neokai workdir;
- shared auth, stable error and redaction boundaries;
- one new apps/neokai-approval-inbox Vite app using only public URL/publishable browser key and
  the founder session JWT;
- render exact target/version/before-after/diff/source/risk/rollback/expiry/binding/authority data;
- re-read before decision; drift or expiry disables the action and requires a new request;
- server-side CSRF/origin/session/binding checks; HTML/script content remains inert;
- agent session never sees or invokes human decision controls.
- request/tool body-size and principal/client rate limits fail before expensive processing.

The Inbox must include a bounded queue/list with pending/expired/deferred/decided filters,
loading/empty/error states, refresh and exact detail navigation. Define confirm/submitting/success/
error behavior for approve/reject/defer, required rationale and defer follow-up/expiry, and one-winner
two-tab concurrency. Specify semantic labels, keyboard/focus order, live announcements and narrow-
viewport before/after overflow.

Add API contract tests, browser tests and a bundle/secret scan. Manually run the real browser
surface locally: founder signs in, reviews and decides one synthetic request; an agent is denied;
two concurrent tabs race and exactly one terminal decision succeeds.

Commit/push to a draft PR only after local tests pass. Remote provider deployment remains
NOT_VERIFIED. Stop; P4 is not authorized.
```

---

## Prompt 4 — Local Vertical Slice, Independent Review and Freeze

```text
[Paste Shared Rules with reviewed P3 head as BASE_SHA]

Stage: P4 local vertical slice and freeze. No remote project or connector access.

Implement plan U5. Use synthetic/non-sensitive fixtures and one GitHub full commit reference that
does not require mutation. Observe the real local flow:
Mission -> ContextPacket -> start receipt -> bounded candidate work -> terminal receipt -> exact
ApprovalRequest -> founder Inbox decision -> task status.

Also observe:
- commit/source/approval/permission changes stale the packet mid-run;
- missing verification produces partial, never completed;
- AI decision/promotion is denied;
- duplicate receipt and crashed/orphaned run recovery is truthful;
- hostile imported instructions are inert;
- no secret or legacy identifier is present.

Freeze exact migration/function/frontend artifact hashes, schema fingerprint and full HEAD in a
redacted evidence bundle. Run the entire Phase 2A, Phase 2B and Phase 2C CI set. Request independent
Codex review; do not claim it passed until the user supplies that review result. Keep PR draft and
Measure the founder's current/manual versus Scaler-assisted elapsed time, missing context/rework,
stale-state detection, explicit human actions and approval understandability. Ask the user to accept,
reduce or stop the remaining rollout based on that evidence. Stop. P5 is not authorized.
```

---

## Prompt 5 — Staging Package Only, No Deployment

```text
[Paste Shared Rules with reviewed/merged P4 SHA as BASE_SHA]

Stage: P5 isolated staging deployment package. This prompt does not authorize an external write.

Implement plan U6:
- ADR-0008 separate Supabase/Vercel/Auth/secret/domain/audit resources for staging and production;
- phase2c-staging authorization that remains deployment_authorized=false until exact user approval;
- environment inventory template containing non-secret IDs only;
- preflight, verification and rollback scripts that hard-reject root supabase/, legacy identifiers,
  production endpoints, unexpected migration inventory and missing environment tags;
- staging bootstrap runbook for secret names, founder Auth callback, backup, restore/compensation,
  immutable deployment evidence, credential rotation and teardown;
- provisional retention/redaction policy for staging logs/receipts, with remote MCP blocked until a
  user-approved final policy exists.

Scripts must support dry-run/preflight without linking or writing. Do not run login, link, db push,
function deploy, Vercel deploy, OAuth app creation or backup mutation. Commit/push a draft PR after
static/sandbox tests only. Report the exact non-secret inputs the user must create/provide. Stop;
P6 is not authorized.
```

User inputs after P5:

```text
- new Supabase staging project ref and region (not keys)
- new Vercel staging project name/domain (not tokens)
- chosen founder Auth provider and approved callback domains
- confirmation that secrets were stored directly in provider secret stores
- backup/restore or compensation choice
- explicit P6 deployment ApprovalRequest ID and exact reviewed SHA
```

---

## Prompt 6 — Execute the First Staging Deployment

```text
[Paste Shared Rules with reviewed P5 head as BASE_SHA]

Stage: P6 external staging deployment.
External-write approval: [APPROVAL_REQUEST_ID]
Allowed Supabase project ref: [STAGING_PROJECT_REF]
Allowed Vercel project/domain: [STAGING_PROJECT] / [STAGING_DOMAIN]

If any placeholder is unresolved, if the ApprovalRequest is expired/mismatched, or if current
remote inventory differs from its evidence, stop without writing.

Execute plan U7 only:
1. Run read-only preflight and display a redacted diff of intended remote changes.
2. Verify the CLI workdir is neokai/ and remote migration inventory has no legacy inputs.
3. Capture backup/compensation evidence required by the approved risk tier.
4. Link/push/deploy only the exact database/API/Inbox artifacts bound to the approval.
5. Re-read remote schema, functions and immutable Vercel deployment metadata before any retry.
6. Bootstrap founder Auth through the documented human flow; create a separate minimum Cursor
   binding.
7. Run live founder approval, agent denial, direct-browser privilege denial and rollback smoke.
8. Because this is the first deployment, begin disabled/maintenance-only. If smoke fails, disable the
   surface and execute the approved forward compensation; do not claim a prior release exists. Only
   later deployments may restore a known-good immutable predecessor.

Do not create connector credentials, MCP, Grok, Buzz or production resources. Do not merge the PR.
Record redacted live evidence and stop. P7 is not authorized.
```

---

## Prompt 7 — Read-Only Connector Foundation and GitHub App

```text
[Paste Shared Rules with reviewed P6 head as BASE_SHA]

Stage: P7 connector foundation plus one GitHub App read-only binding.
Authorized repository: [OWNER/REPO]
GitHub App installation ID: [NON_SECRET_ID]
External-read approval: [APPROVAL_REQUEST_ID]

Implement plan U8 and U9. Add the minimum connector read foundation, successor authorization, new
forward migration and GitHub adapter. The GitHub App must be installed only on the named repository
and have only the approved read permissions. Tokens remain provider/server secrets.

Define complete snapshot semantics: capability/schema probe, pagination checkpoint, revision/hash,
cursor/high-water mark, duplicate delivery, interrupted read, removed/moved source, tombstone or
unavailable state, dependent packet staleness, rate/backoff and partial outcome. An incomplete read
never becomes current.

For webhook ingress, verify provider signature, timestamp and delivery/replay ID against the binding
before scheduling an invalidation re-read. Forged/replayed deliveries must not consume connector
work or create revisions.

Run local contract tests first, then one approved staging read and commit/branch movement stale test.
No GitHub mutation permission or call. Commit/push a draft PR, record exact scopes/resource and stop.
P8A is not authorized.
```

The connector prompts below are independently gated after P7. The displayed A/B/C order is
recommended, but one unavailable provider does not authorize skipping its gate and does not have to
block an explicitly reauthorized unrelated connector or the minimum GitHub-backed MCP/Grok scenario.

---

## Prompt 8A — Airtable Read-Only

```text
[Paste Shared Rules with reviewed P7 head as BASE_SHA]

Stage: P8A Airtable read-only connector.
Account/workspace: [NON_SECRET_ACCOUNT_OR_WORKSPACE_ID]
Base: [BASE_ID]
Tables/fields/content classes: [EXACT_ALLOWLIST]
External-read approval: [APPROVAL_REQUEST_ID]

Implement plan U10 only. Use a resource-scoped PAT/OAuth credential with read-only schema/data
scopes stored outside Git. Cache/probe base schema, paginate, respect 5 requests/second per base and
429 wait/backoff, normalize hashes and create no duplicate revisions.

Fail closed for empty allowlist, another base/table/field, schema/record/comment writes, changed
account or credential scope drift. Run contract tests and one staging read. Record exact non-secret
scope, revision/hash and rate-limit evidence. Commit/push draft PR and stop. P8B is not authorized.
```

---

## Prompt 8B — Notion Read-Only

```text
[Paste Shared Rules with reviewed P8A head as BASE_SHA]

Stage: P8B Notion read-only connector.
Workspace: [NON_SECRET_WORKSPACE_ID]
Selected pages/data sources: [EXACT_ALLOWLIST]
External-read approval: [APPROVAL_REQUEST_ID]

Implement plan U11 only. Use selected-page access and read capability only. Pin the current official
Notion API version after re-checking official docs, paginate blocks/data sources, observe Retry-After,
normalize hashes and treat webhook events only as invalidation followed by re-read.

Fail closed for another workspace, unshared page, empty allowlist, search-as-whole-workspace-sync,
update/insert/comment capability or version drift not reviewed. Run local tests and one staging read.
Commit/push draft PR, report exact scope/version and stop. P8C is not authorized.
```

---

## Prompt 8C — Miro Read-Only

```text
[Paste Shared Rules with reviewed P8B head as BASE_SHA]

Stage: P8C Miro read-only connector.
Team/account: [NON_SECRET_ID]
Board: [BOARD_ID]
Frames/item classes: [EXACT_ALLOWLIST]
External-read approval: [APPROVAL_REQUEST_ID]

Implement plan U12 only. Use server-side OAuth authorization-code flow with minimum read scope.
Probe tenant capabilities/quotas, then import only supported allowlisted items under the exact board
and frames, preserving IDs, parent relation, modified version and normalized hash.

Fail closed for another board/frame, empty allowlist, unsupported write scopes, browser client-secret,
or tenant capability drift. Unsupported item types produce partial evidence, not silent omission.
Run local tests and one staging read. Commit/push draft PR and stop. P9 is not authorized.
```

---

## Prompt 9 — Buzz Boundary and Read-Only Adapter

```text
[Paste Shared Rules with reviewed P8C head as BASE_SHA]

Stage: P9 Buzz boundary ADR and read-only signed-event adapter.
Reviewed Buzz base: block/buzz@[REFRESH_OR_PIN_SHA]
Relay/community: [EXACT_ALLOWLIST]
Channels/event kinds/content classes: [EXACT_ALLOWLIST]
External-read approval: [APPROVAL_REQUEST_ID]

Before implementation, refresh block/buzz main and report whether it differs from the plan's
reviewed a2d8be5efa126221c7676f7797555dfb2bf5b0e0. Read the pinned VISION, AGENTS, remote-agent
and buzz-agent docs. If protocol or authority assumptions changed materially, stop for ADR review.

Implement plan U13:
- ADR fixes dependency direction: Scaler is authority; Buzz is collaboration/event adapter;
- dedicated Nostr key, exact relay/community/channel/kind allowlist;
- signature/auth validation, normalized envelope version, ordering, event-ID dedupe, replay cursor,
  high-water mark, reconnect, bounded backlog/dead-letter and backpressure behavior;
- Buzz event maps only to source/candidate evidence; never ApprovalDecision or capability activation;
- never access Buzz Postgres/Redis directly.

Run invalid signature, wrong scope, duplicate/replay, disconnect/resume and backlog tests plus one
approved staging read. No Buzz write. Commit/push draft PR and stop. P10 is not authorized.
```

---

## Prompt 10 — Authenticated Remote MCP, No Grok Yet

```text
[Paste Shared Rules with reviewed P9 head as BASE_SHA]

Stage: P10 remote MCP gateway in staging. No Grok connector creation in this prompt.
Public HTTPS origin/resource: [MCP_CANONICAL_URL]
Approved origins/clients: [EXACT_ALLOWLIST]
Remote-access approval: [APPROVAL_REQUEST_ID]
Approved retention/redaction policy: [POLICY_ID]

Implement plan U14. The BASE_SHA may be the reviewed P9 head or another explicitly approved
U8-plus-minimum-source head; an unrelated blocked connector is not an implicit waiver. Use
Streamable HTTP and MCP lifecycle/capability negotiation. Implement OAuth
2.1 authorization-code with PKCE, protected-resource metadata, authorization metadata, resource
indicators, audience validation, short-lived tokens, exact Origin checks, scope-to-tool checks,
revocation and reconnect flow.

Serve protected-resource discovery from the exact canonical MCP resource origin or an explicitly
configured same-boundary gateway proxy. Test that resource URI, issuer metadata and audience agree.
Enforce request/tool-input size and client/principal/network rate limits before expensive parsing.

Expose only whoami/list_capabilities/refresh_context/get_context_packet/create_candidate/
append_run_receipt/get_task_status/complete_task as individually justified. Do not expose approve,
reject, capability activation, official promotion, raw SQL, generic HTTP/shell/browser, connector
write, provenance delete or admin tools. Tool annotations are untrusted.

Run protocol, wrong-origin/audience/resource/state/PKCE/expiry/revocation/excess-scope, retry and
redaction tests. Deploy to the exact staging resource only after preview and approval revalidation.
Smoke with one non-Grok test client, rotate/revoke it, and record evidence. Stop. P11 is not authorized.
```

---

## Prompt 11 — Grok Bot Custom MCP Live Connection

This stage contains user UI actions. Cursor prepares and observes; it must not ask for or receive
the user's Grok password, 2FA, captcha or connector secret in chat.

```text
[Paste Shared Rules with reviewed P10 head as BASE_SHA]

Stage: P11 one Grok Bot read-only custom MCP connection.
Grok actor/binding: [NON_SECRET_ACTOR_AND_BINDING_ID]
Assigned synthetic Mission/packet: [MISSION_AND_PACKET_ID]
Connection approval: [APPROVAL_REQUEST_ID]

Implement the Grok profile/manual QA/evidence harness in plan U15. The user creates the Custom MCP
connector in Grok and completes any password/2FA/captcha/auth UI by human takeover. Do not collect
those values.

Assume all Grok Bots share one cloud computer/files/browser sessions/credentials and connectors are
account-wide. Bot name is not authorization. The server checks exact ActorBinding, Mission and packet
on every request. Test from the assigned Bot and from an unassigned Bot/account surface. The assigned
Bot may read only its current packet and append its own candidate/receipt. Both surfaces must be denied
approval, other Missions, connector writes and admin tools.

Also test packet expiry mid-task and disconnect/revoke/credential-rotation procedures. Capture only
redacted tool-call IDs, outcomes and source references. Do not commit private Grok conversation text.
Stop after G6 report. P12 is not authorized.
```

---

## Prompt 12A — Design One External Projection, Dry Run Only

```text
[Paste Shared Rules with reviewed P11 head as BASE_SHA]

Stage: P12A first projection design and dry run only.
Provider and exact sandbox target: [PROVIDER] / [TARGET_OBJECT_ID]
Allowed mutation shape: [ONE_EXACT_OPERATION]

Implement only the ADR, successor authorization draft, schema/adapter dry-run path, preview format,
tests and runbook from plan U16. Keep provider write credential absent and deployment/write flags false.

The preview must bind provider/account/object, expected version, before/after, diff hash, source
revisions, idempotency key, expiry, scope drift check and compensation/supersede plan. Test target
drift, lost response, duplicate retry, payload mismatch, conflict preservation and compensation using
fixtures/mocks. Commit/push draft PR and stop. No external write is authorized.
```

## Prompt 12B — Execute One Approved Projection

```text
[Paste Shared Rules with reviewed P12A head as BASE_SHA]

Stage: P12B one external guarded write.
Provider/account/target: [EXACT_VALUES]
Expected remote version: [VERSION]
Diff hash: [SHA256]
Idempotency key: [KEY]
ApprovalRequest/Decision/ExecutionAuthorization: [EXACT_IDS]

Re-read all bound values immediately before mutation. If any value, scope, approval, credential or
remote target drifted, stop and require a new request. Execute exactly one write through the dedicated
provider adapter, then re-read remote state and compare the canonical hash. If the response is lost,
re-read before retry. On conflict, preserve both revisions and stop automatic propagation. Exercise
the approved compensation/supersede path if acceptance fails.

Record the exact lineage and redacted provider evidence. Do not enable any other writer or production
target. Stop. P13 is not authorized.
```

---

## Prompt 13 — Production Package Only, No Production Write

```text
[Paste Shared Rules with the reviewed P11-or-later head selected for production as BASE_SHA]

Stage: P13 production readiness package. No production project creation, link, deploy, connector
activation or data write.

Implement plan U17 documentation, ADR, authorization draft, preflight/verify/rollback scripts and
evidence schema. Require separate Supabase/Vercel/Auth/secrets/domains/connector credentials, exact
artifact digests, staging evidence, backup and restore/compensation drill, canary/smoke, rollback
owner/triggers, cost/retention decision and founder single_human_exception.

P12 staging projection evidence is not required for a read-only production core. Name exactly which
read connectors passed G4 and are included in this production scope. Every other connector and all
projection writers remain disabled.

The authorization must remain deployment_authorized=false until the user supplies an exact critical
ApprovalRequest. Run dry-run and hostile-environment tests only. Commit/push draft PR and return a
production prerequisite checklist. Stop. P14 is not authorized.
```

---

## Prompt 14 — Exact Production Promotion

```text
[Paste Shared Rules with reviewed P13 head as BASE_SHA]

Stage: P14 exact production promotion.
Production Supabase project ref: [PROJECT_REF]
Production Vercel project/domain: [PROJECT_AND_DOMAIN]
Release Git SHA and artifact digests: [EXACT_VALUES]
Critical ApprovalRequest/Decision/ExecutionAuthorization: [EXACT_IDS]
Backup/restore evidence: [EVIDENCE_IDS]
Independent Codex gate verdict bound to SHA: [VERDICT_ID]

If any placeholder is missing, any evidence is NOT_VERIFIED, or remote inventory differs, stop.
The user must initiate the final promotion or explicitly authorize Cursor to execute this one exact
promotion; approval is not reusable.

Execute plan U17 in the documented order: preflight, remote inventory, backup, exact migration/API/
Inbox promotion, live synthetic founder vertical slice, agent denial, rollback/canary checks. Do not
clone staging users/tokens/source content. Enable read connectors one at a time only if their
production credentials and scopes have separate exact approvals. Keep the projection writer disabled
unless it has its own production ApprovalRequest.

On any failed acceptance, roll back/disable the new surface and record partial/failed truthfully.
Finish with exact production scope verified, unresolved risks and next disabled capabilities. Never
claim blanket production readiness. Do not merge or start follow-up work.
```

---

## Review Report Template for Every Stage

```text
Stage:
Base SHA:
Final HEAD:
Authorization ID:
Changed existing files and pre-change hashes:
New files:
Deleted/renamed files: must be 0 unless a separate destructive approval exists
Diff stats:
Active NeoKAI migrations and SHA-256:
Legacy migration changes: must be 0
Schema fingerprint:
Local automated checks:
Remote CI checks:
Manual surface QA:
External reads/writes performed:
Secrets/student data observed: must be 0; never include values
NOT_VERIFIED or partial:
Rollback/cleanup result:
Draft PR:
Stop statement: next stage not authorized
```

## Stop Conditions Across the Package

Cursor must stop immediately when any of these occurs:

- current SHA/worktree does not match the prompt;
- `safe-edit` is absent and no exact replacement approval was provided for tracked files;
- a required object/project/account allowlist is empty or ambiguous;
- a credential would need to be pasted into chat, Git or a log;
- root `supabase/` appears in an active link/deploy path;
- a legacy identifier, seed or migration appears in NeoKAI inputs;
- AI can decide, activate, promote or delete provenance;
- packet, binding, target or approval drift is detected;
- provider response is uncertain and remote state has not been re-read;
- a live surface cannot be observed or a required check is `NOT_VERIFIED`;
- the requested action belongs to the next stage.

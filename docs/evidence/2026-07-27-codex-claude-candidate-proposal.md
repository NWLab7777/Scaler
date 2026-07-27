# Codex and Claude candidate proposal runtime evidence

Observed on 2026-07-27 against Supabase project `hdqqfodlmiratsgohaft` and the
`ai-development` worktree. This record is operational evidence for the MCP
candidate path only. It is not official-knowledge approval, a production
shared-judgment claim, backup evidence, recovery evidence, or Dreaming evidence.

## Deployed boundary

- Remote migration `20260727022339_external_capture_and_proposal_consent` applied
  successfully.
- `scaler-mcp` Edge Function version 8 was observed `ACTIVE` with deployed digest
  `481705ddb4472de642157761a4b9b72cc93dd01a4b5e78dd938166587c25b480`.
- The three new private tables had RLS enabled.
- `scaler_review_knowledge_proposal` and
  `scaler_consent_knowledge_proposal` were executable by `authenticated` only.
  `anon` and `service_role` could not execute them, and the internal review helper
  was not executable by `PUBLIC`.
- The exact CTO candidate-only grant request
  `3855abac-6c00-44d8-8190-88b9832c76f6` was reviewed and approved by the CEO.
  The observed request payload hash was
  `87050bd24b48621e9a5e818ad18da5d114b8cdd21f7e1375017d3f03486e14aa`.

## Manual Codex acceptance

Codex observed eleven Scaler tools, including the new exact-review and
item-consent tools. `list_my_knowledge_proposals(limit=5)` initially returned an
empty `my_candidate_and_proposed_knowledge` scope.

The first live upload exposed a real interoperability defect: Supabase Storage
rejected `application/json; charset=utf-8`. The Edge Function was changed to the
supported `application/json` media type and deployed as version 8. Two
prepared-only intents from the failed version 7 attempts remain append-only with
no Storage object and no finalized proposal. They are not candidates and were not
rewritten or presented as successful evidence.

Version 8 then created and reviewed exactly one low-risk candidate:

- Proposal: `1115207a-f275-478e-a661-160bfdc02062`
- Title: `Scaler MCP candidate-to-proposed governance path is operational in Codex`
- Kind/section: `claim` / `technology`
- Importance: 40
- Epistemic/governance status: `observed` / `candidate`
- Source revision: `0b1f4f92-338f-4f63-b1a6-e651c8296fa1`
- Source span: `ae656a02-e209-44bb-b6a1-872eb2564bab`
- Proposal payload hash:
  `ecfe9ea3ce192b955ae682e784ab79615550198ea698713056a1cd30c3cf5b3b`
- Review snapshot hash:
  `aabef5cb13960909b71a51d8e6129642b3f74dadd6ed41a2b07547998a4f8253`
- Confidentiality, legal-risk, edit-restriction, finance, and security flags:
  all false
- `consent_required=true`; `official_knowledge_changed=false`

## Manual Claude acceptance

Claude initially retained the version 6 tool cache: four read tools and five
write tools. Toggling the connector inside a chat did not refresh the schema.
Using the Scaler connector detail action `Refresh tool list` updated Claude to
five read tools and six write tools without disconnecting OAuth.

In a fresh conversation, Claude selected `Review an exact candidate before
consent`. The user-authorized browser flow allowed that read once. Claude
returned the same proposal title, content, actor, importance, source lineage,
payload hash, review hash, and all five false risk flags. It did not call the
grant-review tool or the consent tool.

## Observed counts and remaining human gate

After Codex creation and Claude review, the remote counts were:

- prepared intents: 3, including two failed-version prepared-only intents
- private proposal Storage objects: 1
- finalized proposals: 1
- candidates: 1
- item consents / proposed items: 0 / 0
- approved official claims, relationships, and plan revisions: 0

The exact item remains `candidate`. Advancing it to `proposed` requires a new,
item-specific human consent to the payload and review hashes above. A general
architecture approval is intentionally insufficient. Official promotion remains
unimplemented in MCP and human-governed.

No Notion read or write was performed during this acceptance.

## Validation boundary

- `python3 scripts/check_runtime_api_contract.py`: PASS
- `deno check supabase/functions/scaler-mcp/index.ts`: PASS
- `git diff --check`: PASS
- The remote migration transaction compiled and applied successfully.
- The full isolated SQL acceptance requires `DATABASE_URL` plus `psql`, or a
  running Docker daemon. Neither runtime was available for this evidence run, so
  the live Codex/Claude surface and remote ACL/RLS checks were used instead.

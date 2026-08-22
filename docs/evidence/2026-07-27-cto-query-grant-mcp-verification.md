# CTO temporary query grant and MCP verification

Observed against Supabase project `hdqqfodlmiratsgohaft` on
`2026-07-27T01:10:17.835246Z`.

## Reviewed deployment

- grant workflow implementation: `2a18130665b2ed75c4d11ea8adc6faf6457f3370`
- remote migration-history and index alignment:
  `d0c7a598b6be1a2597fc0179243b252f77fec655`
- deployed MCP behavior: `49b7ae1c7f9ebaa3e3249f435697e776abd97162`
- evidence branch before this record: `4d333430ef5bd081d748b688279073ae69296c3d`
- deployed `scaler-mcp`: version `5`, status `ACTIVE`

The deployed Edge Function source was previously compared byte-for-byte with
`scaler-mcp/index.ts` at `49b7ae1c7f9ebaa3e3249f435697e776abd97162`.

## Governed request

- request ID: `92f175cc-de69-4de4-ba20-e6eee8e03225`
- request payload SHA-256:
  `e8bd08796ee7e0b9ea58e2bd29a3053f13ef6519de6bd7d38cd264744639c30c`
- capability: `query`
- resource scope: `{"scope":"approved_current"}`
- governance scope: `approved_current_only`
- subject: CTO
- valid from: `2026-07-27T01:05:09.571443Z`
- valid to: `2026-07-28T01:05:09.571443Z`
- approval deadline: `2026-07-27T02:05:09.571443Z`

The CEO and CTO each explicitly approved the exact request from their own
active, bound OAuth session. The production ledger verified:

- confirmations: `2`
- distinct human actors: `2`
- distinct Auth subjects: `2`
- distinct Auth sessions: `2`
- approved roles: `ceo`, `cto`
- materialized `ApprovalVote` rows: `2`
- confirmation-to-vote lineage rows: `2`
- finalizations: `1`
- active capability grants: `1`
- capability grant ID: `101c48c8-debe-4f09-8ed7-aa262d73f414`
- finalization SHA-256:
  `54823a0767e370c0b3d6fcfbb6b99fa0b3ebb9dba3dc7cfdd53957141ef763fc`

No Auth subject UUID, session UUID, bearer token, password, or callback URL is
stored in this evidence document.

## Observed MCP use

The CTO OAuth client called `search_approved_knowledge` once with an empty query
and limit `20`. The MCP response was successful rather than an authorization
error:

- query request ID: `8920311b-4ecb-4b28-87cd-fa6d462d5905`
- returned scope: `approved_current`
- returned row count: `0`
- current claims: `0`
- current relationships: `0`
- current plans: `0`
- matching append-only query audit rows: `1`

This proves the temporary, human-approved query path works even while the
official knowledge projection is intentionally empty. It does not prove or
grant proposal, candidate edit, approval, official promotion, restore,
Dreaming, Notion ingestion, backup, or recovery authority.

No Notion read or write and no official-knowledge mutation occurred during this
verification. The grant expires automatically at its recorded `valid_to` time.

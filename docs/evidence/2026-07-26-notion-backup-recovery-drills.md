# Runtime ingestion, backup, and isolated recovery evidence

## Classification

- Supabase project: `hdqqfodlmiratsgohaft`
- Runtime source commits: `91ec0d13abdb1db729948b0c86c84175b25f5c1e`,
  `31dfc15d6e87b8c723306896bc50b61ad01c624b`
- Applied runtime migration observed remotely: `20260726102931`
- Recovery validation date: `2026-07-26` (Asia/Seoul)
- Evidence class: observed isolated execution
- Governance eligibility: **not yet eligible for U02 or U03 closure**

This record separates deployed behavior from governance closure. It proves the
read-only Notion import, one local backup package, and two isolated restore
executions described below. It does not prove encrypted off-site retention, an
approved recovery objective, two distinct production recovery points, real team
Auth bindings, or four weeks of Dreaming Shadow operation.

## Deployed runtime boundary

The linked database reported the runtime migration as up to date. The deployed
surface includes the governed `scaler-mcp` and fixed-scope `notion-collector`
Edge Functions. An unauthenticated request to each function returned HTTP 401.
No authenticated MCP query was performed because the production project has no
verified human `actor_auth_bindings` or governed query grant yet.

## Read-only Notion ingestion

The collector read only the approved AI Security root and its three data
sources. It did not search the workspace and did not write to Notion.

| Scope | Identifier | Captured pages |
| --- | --- | ---: |
| AI Security Database root | `3768d020-f54e-8067-940a-c6a23ea933a1` | parent boundary |
| Documents | `3768d020-f54e-80b2-bb6d-000bcf0ec06f` | 13 |
| Tasks | `3778d020-f54e-8011-a224-000be7c7d4db` | 9 |
| Team | `3a28d020-f54e-8038-8a44-000b7d4758e8` | 3 |

All 25 page snapshots returned HTTP 200 and created 25 immutable source
revisions, 25 ingestion runs, 25 artifact objects, and 25 read-only access
decisions. Duplicate count was zero. The snapshot preserves page properties,
enhanced Markdown, body content, and file references. It does not yet copy the
binary bytes of Notion attachments.

## Recovery point A

The backup was captured after the 25-page import. The database and Storage
objects were exported independently.

| Artifact | Captured at | SHA-256 or count |
| --- | --- | --- |
| schema dump | `2026-07-26T20:04:13+0900` | `cad790f8af8c8422961292b6fb997559c0f48ad61d7ef1becf4b64c9b8c01016` |
| data dump | `2026-07-26T20:04:18+0900` | `3d99e1663254d1ada3ef9731521a0f89502d85afc4185a9400859453b2f37d8b` |
| Storage manifest | `2026-07-26T20:05:49+0900` | `db6d19ed1c4dbe49a7a050b2ebed0348cd0474da666236d6791a66587f20a6d7` |
| Storage objects | same package | 25 objects, 187,780 bytes |

Every Storage object was downloaded independently and its content SHA-256
matched the content-addressed filename. This package is local staging evidence
under `/private/tmp`; it is not encrypted off-site backup evidence and therefore
cannot close U02.

## Failures found before the final drills

The first schema load failed because a vanilla PostgreSQL target did not have
the `btree_gist` extension required by UUID exclusion constraints. The next load
failed because the Supabase-only `auth.users` relation was absent. Both are now
explicit isolated-environment prerequisites in the recovery runbook.

The next validation found one unvalidated check constraint,
`production_restore_requests_target_project_ref_check`. Migration
`20260726201158_validate_restore_target_project_constraint.sql` validates it.
The final drills loaded the recovery point and then applied that forward
migration before validation. The migration was later deployed and remotely
verified; see `2026-07-26-runtime-rpc-acl-deploy.md` for the post-deployment
constraint and restore-gate observation.

## Final isolated restore executions

Two fresh PostgreSQL 17.9 containers were used and removed after each database
validation. Storage was restored into two separate local directories. Both
executions produced the same canonical results:

| Check | Drill A | Drill B |
| --- | --- | --- |
| canonical ledger hash | `a04d668b7290de9fa1fcfa76c918a1a112f4920956b9bae8667821682201a2bf` | same |
| canonical manifest hash | `d3ad58efe2583d0c47e81fe540a6efcca451e40dcd9debd7ae13ea02ebcf5c12` | same |
| source / ingestion / artifact / access rows | 25 / 25 / 25 / 25 | 25 / 25 / 25 / 25 |
| RLS-enabled tables | 140 / 140 | 140 / 140 |
| enabled user triggers | 230 / 230 | 230 / 230 |
| unvalidated constraints | 0 | 0 |
| `auth.users` foreign key | validated | validated |
| rolled-back Auth binding path | PASS | PASS |
| append-only source mutation rejection | PASS | PASS |
| restored Storage objects | 25 | 25 |
| restored Storage bytes | 187,780 | 187,780 |
| restored Storage manifest SHA-256 | `db6d19ed1c4dbe49a7a050b2ebed0348cd0474da666236d6791a66587f20a6d7` | same |
| per-object Storage SHA-256 | PASS | PASS |
| production restore gate | BLOCK | BLOCK |
| observed restore duration | 4 seconds | 3 seconds database plus separate Storage verification |

The Auth check created an isolated synthetic `auth.users` row and matching
binding inside a transaction, observed the binding, and rolled the transaction
back. It validates the restored Auth boundary but is not a production identity
binding.

## Why U03 remains open

The two executions used distinct isolated environments but the same recovery
point. U03 requires an approved CTO-owned recovery objective, CEO cross-
approval, measured RPO/RTO, two distinct recovery points, a human initiator,
and ledger rows that bind the external evidence artifacts. None of those facts
is inferred or backfilled from this pre-approval exercise. The production
restore gate correctly remained `BLOCK` in both restored environments.

The next qualifying sequence is:

1. deploy the constraint-validation migration;
2. create and approve the real recovery objective after production Auth
   identities are verified;
3. capture two encrypted off-site database plus Storage backups at different
   recovery points;
4. repeat these isolated checks against each backup and record the two human-
   initiated `recovery_drill_runs`;
5. have the CEO or CTO evaluate the U03 closure evidence.

## Remaining operational gates

- U02: no approved retention/Storage policy and no encrypted off-site backup.
- Auth/MCP: no verified CEO, CTO, or security-lead production Auth binding and
  no governed query grant.
- U03: no approved objective and no two distinct recovery points.
- U04/D1: no approved Dreaming policy and no four-week Shadow metric window.
- Official knowledge remains human-approved; imported Notion records are source
  evidence and candidates only.

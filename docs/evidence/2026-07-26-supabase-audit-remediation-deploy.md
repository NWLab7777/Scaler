# Supabase audit-remediation deployment evidence

## Scope

- Project: `Scaler` (`hdqqfodlmiratsgohaft`, Seoul)
- Reviewed source commit: `1d842f8db42ef638618715acefe5212438ccf433`
- Applied migration: `20260726092240_audit_remediation_deploy.sql`
- Remote observation time: `2026-07-26T10:18:34.951428+00:00`
- Remote PostgreSQL version: `17.6`

This record proves that the reviewed forward migration was applied and that the
post-deployment database checks below were observed. It is not U02 backup
evidence, U03 recovery-drill evidence, U04 Dreaming shadow evidence, or proof of
a running application, MCP server, Notion connector, Discord connector, or
Storage transfer client.

## Migration history

- All 53 local migration versions matched the linked project's remote history
  after deployment.
- The remote migration row reported name `audit_remediation_deploy` and
  statement MD5 `4e2597ec51c4231c2d86f585d6d0e273`.
- The checked-in file byte MD5 is `434ede32651276dc985d36aa04d96d77`.
  Supabase stores normalized statement text, so these MD5 values are retained
  independently and are not treated as byte-equality evidence.
- No seed was included in `db push`.

## Post-deployment schema evidence

The remote `scripts/schema_fingerprint.sql` result was:

| Category | Count | MD5 fingerprint |
| --- | ---: | --- |
| columns | 1,431 | `7120f73b7a93368875f39e73f690ea5f` |
| constraints | 1,283 | `5a03ed6299a39a18745211cbc627043b` |
| functions | 172 | `43549629ff8a7740b2ab1fc475ddf655` |
| indexes | 430 | `40ed11a365fefda66d4c5b40aaa410a3` |
| relations | 149 | `6c66d83948d66ead158abefce9111591` |
| triggers | 227 | `782c73b078f8ba13388fe7a32004b26c` |
| types | 35 | `06a90a18c4acc3ce1573f73e55e1c5d2` |

The relation registry validated 149 relations: 92 authoritative, 15
projection, 1 runtime metadata, and 41 acceptance fixture relations.

The remote environment has one expected Supabase-only constraint,
`actor_auth_bindings_auth_user_fk`, because `auth.users` exists there. Its
`canonical_export_sha256` function and the OKF hash check also retain the
remote pgcrypto function qualification created by the original deployment.
These environment differences were observed before this migration and do not
change the audit-remediation behavior.

## Security and data-state evidence

- Scaler base tables: 138
- Scaler views: 11
- Base tables without RLS: 0
- Views without `security_invoker=true`: 0
- `PUBLIC`, `anon`, `authenticated`, or `service_role` table grants: 0
- Publicly executable `SECURITY DEFINER` functions in `scaler`: 0
- New authoritative boundary tables present: 2 of 2
- New approved-current views present: 3 of 3
- Approval actor-kind snapshot column present: 1 of 1
- Official-knowledge approval-transition columns present: 3 of 3
- Confirmed role actors: 3
- Approval votes: 0
- Approved claim, relationship, and plan-option revisions: 0

Supabase Security Advisor reported no WARN or ERROR findings. Its INFO output
lists RLS-enabled tables without policies; this is expected while Scaler keeps
all application roles fail-closed with zero direct table grants. Supabase
Performance Advisor reported no issues.

## Remaining production gates

- U02 remains open until approved retention policies and real database plus
  Storage backup evidence exist.
- U03 remains open until two qualifying isolated recovery drills succeed.
- U04 remains open until four weeks of observed Dreaming shadow metrics meet
  every D1 threshold and receive human approval.
- The deployed schema is not yet an end-user service. Auth bindings, controlled
  backend functions, MCP/API clients, source ingestion, UI, notifications, and
  operational monitoring remain separate implementation work.

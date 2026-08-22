# Security-lead Auth binding evidence

## Scope and classification

- Supabase project: `hdqqfodlmiratsgohaft`
- actor: appointed security lead (`00000000-0000-0000-0000-000000000003`)
- identity source: `supabase_auth`
- CTO witness: `00000000-0000-0000-0000-000000000002`
- completed observation: `2026-07-26T14:24:56.669344Z`
- evidence class: observed hosted Auth and authoritative binding state
- governance eligibility: identity binding only; not a capability grant or approval

The account email, real name, Auth user UUID, session identifiers, tokens, and
password are intentionally absent. The Auth subject is represented only by its
SHA-256 digest:
`7511a7a81b0225df1860bf2faed244b595e5ab53e87c1afa3723d88927b42056`.

## Witness evidence

The immutable verification receipt is
`identity-verification/2026-07-26-security-lead-auth-binding.json`. Its exact
SHA-256 is
`4a014c448e53b46cf998fc050f4b9d0420135cacd3e089d47898c9701608fc0f`,
which is the value stored in `verification_evidence_hash` on the production
binding. The receipt records the security lead's completion confirmation, the
CTO's direct witness, the completed password-update and logout responses, and
the zero-session preconditions without storing credentials or PII.

## Binding result

- binding ID SHA-256: `9989c60dc139c462f958ad58093ebab723638a24e6c0e7c853ce86e76e00df42`
- valid from: `2026-07-26T14:23:08Z`
- valid until: `2027-01-22T14:23:08Z`
- verifier actor: security lead (`00000000-0000-0000-0000-000000000003`)
- binding row count after commit: 1
- binding current after commit: true

The first transaction attempt failed before insertion because PostgreSQL does
not define `min(uuid)`. The transaction rolled back. The corrected transaction
separated cardinality validation from UUID selection, repeated every Auth,
session, duplicate-binding, and capability precondition, and then committed the
single append-only row.

## Post-commit verification

The post-commit query observed:

- exactly one matching Auth subject;
- exactly one current binding;
- zero `auth.sessions` rows for the subject;
- zero unrevoked refresh tokens for the subject;
- zero current capability grants for the security-lead actor;
- zero rows from `current_bound_actor()` without a real request session;
- the stored evidence hash exactly matches the immutable receipt file.

This binding proves only that the appointed human security-lead actor maps to
the observed Supabase Auth subject during the stated validity window. It does
not grant MCP query, proposal, mutation, approval, restore, or Dreaming
authority. Every such capability remains subject to its separate governed human
approval path. The identity must be re-witnessed before the binding expires.

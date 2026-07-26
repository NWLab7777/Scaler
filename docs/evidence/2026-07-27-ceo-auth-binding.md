# CEO Auth binding evidence

## Scope and classification

- Supabase project: `hdqqfodlmiratsgohaft`
- governed actor: Vernier CEO (`00000000-0000-0000-0000-000000000001`)
- identity source: `supabase_auth`
- verifier actor: Vernier security lead (`00000000-0000-0000-0000-000000000003`)
- CTO witness: `00000000-0000-0000-0000-000000000002`
- binding valid from: `2026-07-26T16:25:31Z`
- binding valid until: `2027-01-22T16:25:31Z`
- evidence class: reported security-lead confirmation plus observed hosted Auth and authoritative binding state
- governance eligibility: identity binding only; not a capability grant, approval, or official-knowledge promotion

The account email, human name, Auth user UUID, session identifiers, invitation
token, callback URL, password, and refresh token are intentionally absent. The
Auth subject is represented only by its SHA-256 digest:
`be7aba427594e8c3b8d6d175aa979cba4b29bf51e99eb9ee08062f25203272e4`.

## Hosted Auth observation

Immediately before binding, production checks observed:

- exactly one Auth subject matching the previously observed digest and expected account;
- invitation recorded, email confirmed, password present, and a completed sign-in;
- zero current Auth sessions;
- zero unrevoked refresh tokens;
- exactly one current security-lead identity binding;
- zero prior current CEO Actor bindings;
- zero prior current bindings for the Auth subject; and
- zero active CEO capability grants.

The immutable role Actor retains its `Vernier CEO` label. An attempted direct
display-name update was rejected by the database's append-only guard and made
no remote change. The human name supplied during onboarding remains part of the
out-of-band identity verification rather than authorization metadata.

## Verification receipt

The immutable receipt is
`identity-verification/2026-07-27-ceo-auth-binding.json`. Its exact SHA-256 is
`cde5a5603bd1ceeb025395d3d36543549c8af7050b3ffb00db822def655e4369`,
which is also stored in the production binding's
`verification_evidence_hash`. The receipt identifies the security lead as
verifier and records the CTO's direct report of that completed verification.
It contains no credentials or raw Auth identifier.

## Atomic binding result

The database-owner transaction repeated every Auth-activation, session-cleanup,
actor-role, verifier-binding, overlap, and capability-isolation precondition
immediately before inserting one append-only binding. The transaction resolved
the Auth subject by its recorded digest instead of hardcoding the Auth UUID.

Post-commit verification observed:

- matching Auth subjects: 1;
- current target bindings: 1;
- current bindings for the CEO Actor: 1;
- current bindings for the Auth subject: 1;
- verifier, evidence hash, and validity window match: true;
- binding ID SHA-256: `28721025f37f53a8d8685bffcd8224e87e4e97557d39e0f5d64e86ced6cdd6aa`;
- active CEO capability grants: 0;
- current bindings across the CEO, CTO, and security-lead Actors: 3.

The identity must be re-verified before the 180-day binding window expires.
No knowledge-query, proposal, mutation, approval, restore, Dreaming, or
official-promotion capability was created. A CEO cross-approval still requires
an authenticated CEO session and an exact governed transition.

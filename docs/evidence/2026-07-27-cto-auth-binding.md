# CTO Auth binding evidence

## Scope and classification

- Supabase project: `hdqqfodlmiratsgohaft`
- governed actor: Vernier CTO (`00000000-0000-0000-0000-000000000002`)
- identity source: `supabase_auth`
- verifier actor: Vernier security lead (`00000000-0000-0000-0000-000000000003`)
- binding valid from: `2026-07-26T16:06:04Z`
- binding valid until: `2027-01-22T16:06:04Z`
- evidence class: reported security-lead confirmation plus observed hosted Auth, authoritative binding state, and production MCP behavior
- governance eligibility: identity binding only; not a capability grant, approval, or official-knowledge promotion

The account email, Auth user UUID, session identifiers, OAuth client identifiers,
callback URLs, tokens, and password are intentionally absent. The Auth subject is
represented only by its SHA-256 digest:
`7b3b996df299c3712deb4ec373a9e8c5405a6b3396c94a307ade5640c891cd4c`.

## Verification receipt

The immutable receipt is
`identity-verification/2026-07-27-cto-auth-binding.json`. Its exact SHA-256 is
`287a0c91c2c8188e2da29bcdbfb43ecc30ee35436de677f85278bcfed2594cbf`,
which is also stored in the production binding's
`verification_evidence_hash`. The receipt records:

- the security lead's confirmation as reported directly by the CTO;
- exactly one confirmed hosted Auth subject matching the prior onboarding digest;
- exactly one current security-lead identity binding;
- zero prior current CTO Actor bindings;
- zero prior current bindings for the Auth subject;
- zero active CTO capability grants; and
- the previously observed OAuth-to-MCP transport result.

## Atomic binding result

The database-owner transaction repeated every cardinality, actor-role,
verifier-binding, overlap, and capability-isolation precondition immediately
before inserting one append-only binding. No Auth UUID was hardcoded: the
transaction resolved the subject by the previously recorded SHA-256 digest.

Post-commit verification observed:

- matching Auth subjects: 1;
- current target bindings: 1;
- current bindings for the CTO Actor: 1;
- current bindings for the Auth subject: 1;
- verifier, evidence hash, and validity window match: true;
- binding ID SHA-256: `24439dd3a2f06ea8f0b8743505cf6ec4f988dac5c590c7929ac69079cc4f3249`;
- active CTO capability grants: 0.

The binding row is immutable. The identity must be re-verified before the
180-day window expires.

## Production MCP boundary

Before this binding, the authenticated production MCP call failed with:

```text
HTTP 403: authenticated Supabase user is not bound to a Scaler human actor
```

After the binding, an ephemeral Codex client discovered
`search_approved_knowledge` and called it exactly once with a one-result limit.
The same production path then failed at the next authorization boundary:

```text
HTTP 403: no active governed query grant for approved-current knowledge
```

No knowledge rows were returned and the client did not retry. This is an
observed PASS for the CTO Auth-to-Actor binding and an observed PASS for the
separate fail-closed capability gate. It is intentionally not a successful
knowledge-query claim. A CTO-owned query grant still requires the governed CEO
cross-approval path. Official-knowledge promotion remains human-approved only.

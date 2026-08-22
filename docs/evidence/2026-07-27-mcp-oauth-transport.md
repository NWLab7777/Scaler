# MCP OAuth transport and fail-closed runtime evidence

## Scope and classification

- Observed: `2026-07-27` (`Asia/Seoul`)
- Supabase project: `hdqqfodlmiratsgohaft`
- Auth recovery verification commit: `48db02fb21ef1b48be6df854a036ac451f7f5dc7`
- MCP read-only annotation commit: `ce81a94eea9e4f4074da5981c72db9e6b73739da`
- Vercel production deployment: `scaler-auth-onboarding-71moy3n3j-donkims-projects.vercel.app`
- Vercel production alias: `scaler-auth-onboarding.vercel.app`
- Supabase Edge Function: `scaler-mcp` version `3`, status `ACTIVE`
- Edge Function SHA-256: `82413c0b5d1c494206aacd4f5663646f78928c67d8d9ff072994dec091ae031b`
- Evidence class: observed hosted Auth, OAuth, MCP-client, and fail-closed runtime behavior
- Governance eligibility: connection evidence only; not an actor binding, capability grant, approval, or official-knowledge promotion

Passwords, account email, Auth and session UUIDs, OAuth client IDs, callback
ports, access and refresh tokens, and authorization URLs are intentionally
absent. The observed Auth subject remains represented by the redacted digest in
the earlier CTO onboarding evidence.

## Observed Auth recovery result

The original hosted callback accepted a successful password-update response but
did not prove the resulting password could complete a password grant. Hosted
Auth logs showed the update and logout succeeded while subsequent password
grants failed. Commit `48db02fb21ef1b48be6df854a036ac451f7f5dc7`
changed the callback to:

1. resolve the recovery subject in memory;
2. update the password;
3. immediately authenticate with that exact in-memory password;
4. require a valid verification access token; and
5. sign out both the verification and recovery sessions before reporting success.

The production rerun recorded one account read `200`, one user modification
`200`, one password grant `200`, and two local logout responses `204`. This is
observed credential verification, not a retained password or token artifact.

## Observed OAuth and MCP result

The Supabase OAuth authorization-server discovery endpoint returned `200` and
advertised authorization-code, refresh-token, dynamic client registration, and
PKCE `S256` support. Codex completed `mcp login` against the production
`scaler-mcp` resource using only the `email` scope and reported a successful
login.

An ephemeral read-only Codex process then loaded the production MCP server. The
presence of `search_approved_knowledge` proves the client completed the
protocol initialization and tool-list exchange. Before the tool carried MCP
safety annotations, non-interactive Codex cancelled the call locally rather
than transmitting an unclassified operation. Commit
`ce81a94eea9e4f4074da5981c72db9e6b73739da` added the truthful
`readOnlyHint`, `destructiveHint`, `idempotentHint`, and `openWorldHint` values;
these remain client hints and do not replace server authorization.

After Edge Function version `3` was deployed, the same client called
`search_approved_knowledge` once with a one-result limit. The request reached
the production function and returned:

```text
HTTP 403: authenticated Supabase user is not bound to a Scaler human actor
```

The client observed the tool, attempted the call, received no knowledge rows,
and did not retry. This is a PASS for OAuth transport, MCP tool discovery, and
the unbound-subject fail-closed boundary. It is intentionally not a successful
knowledge-query claim.

## Remaining authority gates

- The CTO Auth subject now has one current, security-lead-verified production
  `actor_auth_bindings` row. See `2026-07-27-cto-auth-binding.md`.
- The CEO Auth subject now also has one current, security-lead-verified
  production binding. See `2026-07-27-ceo-auth-binding.md`.
- No governed production `approved_current` query capability grant was added.
- A post-binding production call now reaches and is denied by the separate
  `no active governed query grant` boundary instead of the identity boundary.
- A CTO-owned query grant requires CEO cross-approval. The CEO identity is now
  bound, but the CEO must still authenticate and approve the exact governed
  grant transition before an authenticated knowledge query can succeed.
- Official-knowledge promotion remains human-approved only. This work added no
  approval, mutation, restore, Dreaming, or Notion-ingestion authority.

CLI skill-context and local model-cache warnings appeared during the isolated
probe but did not prevent MCP initialization, tool discovery, transmission, or
the observed HTTP `403` response.

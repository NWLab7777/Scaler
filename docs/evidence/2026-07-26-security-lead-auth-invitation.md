# Security-lead Auth invitation evidence

## Scope and classification

- Supabase project: `hdqqfodlmiratsgohaft`
- Scaler actor: appointed security lead (`00000000-0000-0000-0000-000000000003`)
- Observation completed: `2026-07-26T23:01:32+0900`
- Auth user ID SHA-256: `7511a7a81b0225df1860bf2faed244b595e5ab53e87c1afa3723d88927b42056`
- Evidence class: observed hosted Auth state and deployment state
- Governance eligibility: not an actor binding, approval, or capability grant

The account email, real name, Auth user UUID, invitation token, callback URL,
password, and session identifiers are intentionally absent from this repository.
The digest identifies the observed Auth subject without making it a Scaler
identity binding.

## Observed Auth state

A first invitation created the hosted Auth user. A database observation after
the invitation found:

- invitation recorded: true;
- email confirmed: false;
- password set: false;
- active Auth sessions: 0;
- `actor_auth_bindings` rows for the Auth user: 0.

The first invitation was generated while the Auth Site URL still pointed at the
loopback callback. It is not the approved onboarding message and the recipient
must not use it. After the hosted Site URL was saved, one invitation resend was
attempted and Supabase rejected it with `email rate limit exceeded`. No repeated
retry or user deletion was performed. A single new resend remains pending until
the SMTP rate limit resets; only that newest email may be used.

## Hosted callback deployment

- source commit: `676b1351d044b46ee3596dc150cc7d6e8c52b11f`
- Vercel project: `scaler-auth-onboarding`
- Vercel project ID: `prj_uETIlz4kIOmL6bZs8cLQXHPpUOqn`
- deployment ID: `dpl_Cd3XLVRrBygD9tgCv1AAg14q63ND`
- production alias: `https://scaler-auth-onboarding.vercel.app`
- deployment state: `READY`
- deployment target: production

Vercel reported the exact source commit in the deployment metadata. Live GETs
of `/` and `/app.js` returned HTTP 200 with the expected HTML and JavaScript
content types, and both response bodies matched the committed files byte for
byte. Observed response controls included `Cache-Control: no-store`, the
configured restrictive Content Security Policy, `Referrer-Policy: no-referrer`,
`X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, a restrictive
Permissions Policy, and HSTS.

A browser check used only a synthetic non-secret token. The callback displayed
the invitation password form and removed the fragment from `window.location`
before the observation. No real invitation link or password was used in this
check.

Supabase Auth now uses the production alias as the Site URL. The explicit
redirect allowlist retains only the two loopback patterns needed for the
documented emergency fallback. The unsuccessful Supabase Edge Function version
of the callback was deleted after the platform gateway forced a sandboxed plain-
text response that could not run the page. A post-deletion function inventory
showed only `scaler-mcp` and `notion-collector` active.

## Remaining authority boundary

This evidence must not be used to bind the security-lead actor automatically.
After the newest invitation is delivered, the recipient must set a password and
report completion without sharing the link or password. A fresh database check
must then confirm email confirmation, password presence, zero callback sessions,
and zero existing bindings. Because the security lead is also the schema-required
binding verifier, a CEO or CTO must witness the real-person-to-Auth-subject match
before a database owner appends the binding with a separate evidence digest and
validity window.

Only after that binding exists may the security lead verify other human Auth
subjects. Query, proposal, mutation, and approval capabilities remain separate,
human-governed grants; this invitation creates none of them.

## Subsequent state

The remaining identity boundary in this invitation-time record was later closed
by the separately witnessed and hashed procedure in
`2026-07-26-security-lead-auth-binding.md`. This record remains the evidence of
the earlier pre-binding state and must not be read as a capability grant.

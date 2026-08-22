# CTO Auth onboarding evidence

## Scope and classification

- Supabase project: `hdqqfodlmiratsgohaft`
- Callback implementation commit: `d215f10210f98d6ce5b5a576505382ff6f5e32b6`
- Observation completed: `2026-07-26T21:21:36+0900`
- Auth user ID SHA-256: `7b3b996df299c3712deb4ec373a9e8c5405a6b3396c94a307ade5640c891cd4c`
- Evidence class: observed hosted Auth state
- Governance eligibility: not an actor binding or capability grant

The account email, Auth user UUID, callback tokens, refresh token, password,
and session UUID are intentionally absent from this repository. This evidence
proves only the redacted state transitions below.

## Observed result

- the hosted Auth user exists;
- email confirmation is complete;
- a password hash is present without reading or exporting the hash;
- the password-recovery flow recorded a successful sign-in and user update;
- active Auth sessions after the callback: 0;
- remaining refresh tokens after the callback: 0;
- `actor_auth_bindings` rows for the Auth user: 0;
- the loopback callback listener was stopped after verification.

## Exposed callback incident

The first invite redirected to an unserved `http://localhost:3000` URL. The
entire callback URL was then pasted into chat, exposing one access token and one
refresh token. The exposed server-side session was deleted before any Scaler
actor binding or capability grant existed. A separate post-transaction query
observed zero remaining sessions and zero remaining refresh tokens. The access
token could not be revoked cryptographically before its one-hour expiry, so no
binding was created during that interval.

The replacement flow used the loopback-only callback added in `d215f10`. It
cleared the URL fragment immediately, retained the recovery access token only
in browser memory, updated the password, signed out the recovery session, and
never sent token fragments to the local HTTP server. The callback health check
passed on the user's macOS host before the replacement recovery email was sent.

## Remaining authority boundary

This record must not be used as security-lead verification. The production CTO
binding remains absent until the appointed security lead verifies the real Auth
identity and a database owner appends the exact binding with non-secret evidence
hash and validity window. A governed `query` grant still requires the CEO's
cross-approval before an authenticated MCP query can succeed.

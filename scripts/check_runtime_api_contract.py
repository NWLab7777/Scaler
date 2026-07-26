#!/usr/bin/env python3
from __future__ import annotations

import pathlib
import sys


ROOT = pathlib.Path(__file__).resolve().parents[1]
MIGRATION = ROOT / "supabase/migrations/20260726102931_runtime_api_and_notion_ingestion.sql"
ACL_MIGRATION = ROOT / "supabase/migrations/20260726113750_restrict_runtime_rpc_acl.sql"
SESSION_MIGRATION = ROOT / "supabase/migrations/20260726123455_enforce_runtime_session_presence.sql"
GRANT_APPROVAL_MIGRATION = (
    ROOT / "supabase/migrations/20260726164920_runtime_query_grant_approval.sql"
)
GRANT_INDEX_MIGRATION = (
    ROOT / "supabase/migrations/20260726165138_runtime_query_grant_indexes.sql"
)
MCP = ROOT / "supabase/functions/scaler-mcp/index.ts"
COLLECTOR = ROOT / "supabase/functions/notion-collector/index.ts"
ONBOARDING_HTML = ROOT / "apps/scaler-auth-onboarding/index.html"
ONBOARDING_JS = ROOT / "apps/scaler-auth-onboarding/app.js"
OAUTH_CONSENT_HTML = ROOT / "apps/scaler-auth-onboarding/oauth/consent/index.html"
OAUTH_CONSENT_JS = ROOT / "apps/scaler-auth-onboarding/oauth/consent/app.js"
OAUTH_RESOURCE = (
    ROOT
    / "apps/scaler-auth-onboarding/public/.well-known/oauth-protected-resource"
)
ONBOARDING_PACKAGE = ROOT / "apps/scaler-auth-onboarding/package.json"
ONBOARDING_LOCK = ROOT / "apps/scaler-auth-onboarding/package-lock.json"
ONBOARDING_VITE = ROOT / "apps/scaler-auth-onboarding/vite.config.js"
ONBOARDING_VERCEL = ROOT / "apps/scaler-auth-onboarding/vercel.json"
CONFIG = ROOT / "supabase/config.toml"


def require(text: str, token: str, source: pathlib.Path) -> None:
    if token.lower() not in text.lower():
        raise AssertionError(f"{source.relative_to(ROOT)} is missing {token!r}")


def main() -> int:
    files = {
        path: path.read_text(encoding="utf-8")
        for path in (
            MIGRATION,
            ACL_MIGRATION,
            SESSION_MIGRATION,
            GRANT_APPROVAL_MIGRATION,
            GRANT_INDEX_MIGRATION,
            MCP,
            COLLECTOR,
            ONBOARDING_HTML,
            ONBOARDING_JS,
            OAUTH_CONSENT_HTML,
            OAUTH_CONSENT_JS,
            OAUTH_RESOURCE,
            ONBOARDING_PACKAGE,
            ONBOARDING_LOCK,
            ONBOARDING_VITE,
            ONBOARDING_VERCEL,
            CONFIG,
        )
    }
    if files[MIGRATION].count("$$") % 2:
        raise AssertionError("runtime API migration has unbalanced dollar quotes")
    if files[GRANT_APPROVAL_MIGRATION].count("$$") % 2:
        raise AssertionError("query-grant approval migration has unbalanced dollar quotes")

    for token in (
        "runtime_query_grant_requests_actor_idx",
        "runtime_query_grant_requests_requester_idx",
        "runtime_query_grant_requests_owner_idx",
        "runtime_query_grant_confirmations_actor_idx",
        "runtime_query_grant_finalizations_actor_idx",
    ):
        require(files[GRANT_INDEX_MIGRATION], token, GRANT_INDEX_MIGRATION)

    for token in (
        "create table scaler.notion_ingestion_access_decisions",
        "create table scaler.runtime_query_executions",
        "create function scaler.current_bound_actor",
        "create function scaler.runtime_capability_grant",
        "create function public.scaler_query_approved",
        "create function public.scaler_ingest_notion_page",
        "authenticated Supabase user is not bound",
        "no active governed query grant",
        "p_data_source_id <> all(allowed_data_source_ids)",
        "Notion ingestion requires the controlled service role",
        "immutable Notion payload must exist in private Storage",
        "grant execute on function public.scaler_query_approved(text, integer) to authenticated",
        "grant execute on function public.scaler_ingest_notion_page",
        "to service_role",
    ):
        require(files[MIGRATION], token, MIGRATION)

    for token in (
        "revoke all on function public.scaler_whoami() from anon",
        "revoke all on function public.scaler_ingest_notion_page(uuid, uuid, text, bigint, text, timestamptz, timestamptz) from authenticated",
        "grant execute on function public.scaler_query_approved(text, integer) to authenticated",
        "grant execute on function public.scaler_ingest_notion_page(uuid, uuid, text, bigint, text, timestamptz, timestamptz) to service_role",
        "revoke all on function public.scaler_query_approved(text, integer) from service_role",
    ):
        require(files[ACL_MIGRATION], token, ACL_MIGRATION)

    for token in (
        "create function scaler.current_request_auth_session_id",
        "create function scaler.current_request_session_is_active",
        "to_regclass('auth.sessions') is null",
        "select 1 from auth.sessions where id = $1 and user_id = $2",
        "not scaler.current_request_session_is_active()",
        "revoke all on function scaler.current_request_session_is_active() from public",
    ):
        require(files[SESSION_MIGRATION], token, SESSION_MIGRATION)

    for token in (
        "create table scaler.runtime_query_grant_requests",
        "create table scaler.runtime_query_grant_confirmations",
        "create table scaler.runtime_query_grant_vote_links",
        "create table scaler.runtime_query_grant_finalizations",
        "constraint runtime_query_grant_vote_links_vote_fk",
        "runtime_query_grant_vote_links_reject_mutation",
        "pg_catalog.pg_advisory_xact_lock",
        "for update",
        "runtime query grant does not have two timely representative approvals",
        "create function public.scaler_request_query_grant",
        "create function public.scaler_review_query_grant",
        "create function public.scaler_confirm_query_grant",
        "grant execute on function public.scaler_request_query_grant(text) to authenticated",
        "revoke all on function public.scaler_request_query_grant(text) from service_role",
        "alter table scaler.runtime_query_grant_requests enable row level security",
    ):
        require(files[GRANT_APPROVAL_MIGRATION], token, GRANT_APPROVAL_MIGRATION)

    for token in (
        'const MCP_PROTOCOL_VERSION = "2025-11-25"',
        'name: "search_approved_knowledge"',
        'name: "request_query_grant"',
        'name: "review_query_grant"',
        'name: "confirm_query_grant"',
        "originAllowed(request)",
        "RESOURCE_METADATA_URL",
        '"WWW-Authenticate": bearerChallenge',
        "/auth/v1/user",
        "validateAccessToken(request)",
        "/rest/v1/rpc/${functionName}",
        '"scaler_query_approved"',
        '"scaler_request_query_grant"',
        '"scaler_review_query_grant"',
        '"scaler_confirm_query_grant"',
        "readOnlyHint: true",
        "destructiveHint: false",
        "idempotentHint: true",
        "openWorldHint: false",
        "additionalProperties: false",
    ):
        require(files[MCP], token, MCP)

    for token in (
        'const ROOT_DATABASE_ID = "3768d020-f54e-8067-940a-c6a23ea933a1"',
        'const DATA_SOURCE_IDS = new Set([',
        'const NOTION_VERSION = "2026-03-11"',
        'mode === "ingest_payloads"',
        "/auth/v1/admin/users?page=1&per_page=1",
        "/storage/v1/object/knowledge-artifacts-private/",
        "/rest/v1/rpc/scaler_ingest_notion_page",
    ):
        require(files[COLLECTOR], token, COLLECTOR)

    for token in (
        'const flowType = fragment.get("type")',
        'flowType === "invite"',
        'window.history.replaceState(',
        '"/auth/v1/user"',
        '"/auth/v1/token?grant_type=password"',
        "const accountEmail = currentUser.email",
        "const verifiedAccessToken = verification.access_token",
        "Promise.all([logout(verifiedAccessToken), logout(accessToken)])",
        '"/auth/v1/logout?scope=local"',
    ):
        require(files[ONBOARDING_JS], token, ONBOARDING_JS)
    for forbidden in ("localStorage", "sessionStorage", "console.log"):
        if forbidden in files[ONBOARDING_JS]:
            raise AssertionError(
                f"{ONBOARDING_JS.relative_to(ROOT)} must not use {forbidden}"
            )
    for token in (
        '<script src="/app.js" type="module"></script>',
        'autocomplete="new-password"',
        'minlength="14"',
        "토큰은 서버로 전송하거나 브라우저 저장소에 보관하지 않으며",
    ):
        require(files[ONBOARDING_HTML], token, ONBOARDING_HTML)
    for token in (
        "Scaler MCP 연결 승인",
        'id="login-form"',
        'id="consent"',
        'id="approve"',
        'id="deny"',
    ):
        require(files[OAUTH_CONSENT_HTML], token, OAUTH_CONSENT_HTML)
    for token in (
        'from "@supabase/supabase-js"',
        "persistSession: false",
        'allowedScopes: new Set(["email"])',
        "getAuthorizationDetails",
        "approveAuthorization",
        "denyAuthorization",
        "signInWithPassword",
        "skipBrowserRedirect: true",
    ):
        require(files[OAUTH_CONSENT_JS], token, OAUTH_CONSENT_JS)
    for forbidden in ("localStorage", "sessionStorage", "console.log", "innerHTML"):
        if forbidden in files[OAUTH_CONSENT_JS]:
            raise AssertionError(
                f"{OAUTH_CONSENT_JS.relative_to(ROOT)} must not use {forbidden}"
            )
    for token in (
        '"resource": "https://hdqqfodlmiratsgohaft.supabase.co/functions/v1/scaler-mcp"',
        '"https://hdqqfodlmiratsgohaft.supabase.co/auth/v1"',
        '"scopes_supported"',
        '"email"',
    ):
        require(files[OAUTH_RESOURCE], token, OAUTH_RESOURCE)
    for token in (
        '"@supabase/supabase-js": "2.110.8"',
        '"vite": "8.1.5"',
    ):
        require(files[ONBOARDING_PACKAGE], token, ONBOARDING_PACKAGE)
        require(files[ONBOARDING_LOCK], token, ONBOARDING_LOCK)
    for token in (
        'onboarding: resolve(import.meta.dirname, "index.html")',
        'consent: resolve(import.meta.dirname, "oauth/consent/index.html")',
    ):
        require(files[ONBOARDING_VITE], token, ONBOARDING_VITE)
    for token in (
        '"buildCommand": "npm run build"',
        '"outputDirectory": "dist"',
        '"source": "/.well-known/oauth-protected-resource"',
        '"value": "application/json; charset=utf-8"',
        '"source": "/(.*)"',
        '"value": "no-store, max-age=0"',
        "script-src 'self';",
        '"value": "no-referrer"',
        '"value": "nosniff"',
        '"value": "DENY"',
    ):
        require(files[ONBOARDING_VERCEL], token, ONBOARDING_VERCEL)

    require(files[CONFIG], "[functions.scaler-mcp]\nverify_jwt = false", CONFIG)
    require(files[CONFIG], "[functions.notion-collector]", CONFIG)

    print(
        "Runtime API contract preflight PASS: auth=bound-human query=approved-current "
        "mcp=2025-11-25 approvals=ceo-cto-session-bound-24h "
        "notion=three-source-read-only storage=private"
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (AssertionError, OSError) as error:
        print(f"Runtime API contract preflight FAIL: {error}", file=sys.stderr)
        raise SystemExit(1)

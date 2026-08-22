# U02 Auth approval path deployment

## Scope

- Observed date: 2026-07-28 KST
- Supabase project: `Scaler`
- Project ref: `hdqqfodlmiratsgohaft`
- Region: `ap-northeast-2`
- Observed project state: `ACTIVE_HEALTHY`
- PostgreSQL: `17.6.1.147`
- Source branch: `ai-development`
- Source HEAD at deployment: `2021ca4db6b61be85a12c0a565d1b9567229f128`
- Implementation commit: `f0fa5f5707d9f2bc7aa717a4394abbfbc8d06751`

No Notion read or write was performed during this deployment.

## Deployed artifacts

The linked Supabase CLI applied exactly this forward migration:

- version: `20260728034020`
- name: `u02_authenticated_policy_approval`
- local file SHA-256: `09924ecf42232bc2dc3e005b9bad8e6812cc831b13b590185c9717b05aaf962d`

The Supabase deployment API then activated:

- function: `scaler-mcp`
- deployed version: `10`
- status: `ACTIVE`
- source version advertised by the function: `0.4.0`
- local `index.ts` SHA-256: `d4be35adde448b221a3572da51293d38b4149221d3397e14ed0fc0c545e98458`
- `verify_jwt`: `false`, preserved from the existing deployment because the
  function performs its own OAuth bearer validation and live Supabase Auth
  session check before dispatch

The retrieved deployed source contained all four new tools:

1. `review_u02_policy_candidate`
2. `request_u02_policy_approval`
3. `review_u02_policy_approval`
4. `confirm_u02_policy_approval`

## Post-deployment database observation

One read-only verification query observed:

| Check | Observed value |
| --- | ---: |
| registered U02 candidates | 1 |
| candidate payload hash | `d2312ea16570b38204e31daf60ab86b9e7702300f6851e5f029e8290d63c57e1` |
| approval requests | 0 |
| approval confirmations | 0 |
| approval finalizations | 0 |
| official retention policy v1 rows | 0 |
| official Storage backup policy v1 rows | 0 |
| U02 closure rows for this candidate | 0 |
| new tables with RLS enabled | 5/5 |
| new RPCs executable by `authenticated` | 4/4 |
| new RPCs executable by `anon` | 0/4 |
| new RPCs executable by `service_role` | 0/4 |

This proves deployment and candidate registration only. It is not CEO approval,
CTO approval, an official policy, a backup run, or U02 closure evidence.

## Authenticated MCP observation

After deployment, existing CTO and CEO OAuth connections both completed a
read-only `list_my_knowledge_proposals(limit=1)` call through the deployed MCP
server. The CTO-bound session returned one owned proposal and the CEO-bound
session returned zero, which confirms that both sessions remained live and
actor-scoped after version 10 was activated.

The Codex task that performed the deployment retained its startup-time tool
cache, so its callable tool list still showed the pre-v0.4.0 surface. A new
Codex task or MCP tool-list refresh is required before the four U02 tool names
become callable from that client. This cache limitation is not represented as
an approval or a failed server deployment.

## Advisor observation

The post-deployment Supabase advisors returned no automatic schema mutation.
For the new U02 objects they reported:

- five `INFO` notices for RLS-enabled internal tables without policies; direct
  table privileges remain revoked and access is intentionally only through the
  checked RPC boundary;
- three `WARN` notices for authenticated `SECURITY DEFINER` U02 RPCs; these
  functions intentionally perform active-session, bound-Actor, role, deadline,
  and exact-hash checks before using private ledger tables;
- two `INFO` notices for unindexed fixed representative foreign keys and three
  new-index-unused notices immediately after deployment.

These are recorded as observed advisor output, not silently treated as either
new vulnerabilities or resolved findings. The runtime remains fail-closed and
no approval request exists yet.

## Remaining human actions

1. Refresh the MCP tool list in a new Codex task or client session.
2. CEO reviews candidate `e16ae96c-a53b-4fdf-9846-af726aa3528c` and opens the
   one-hour request using the returned payload hash.
3. CEO confirms from the CEO Auth session.
4. CTO independently reviews and confirms the same hash from the CTO Auth
   session.
5. Only after both confirmations, verify that both policy versions and six
   retention rules exist while backup and U02 closure evidence remain absent.

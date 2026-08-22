---
title: NeoKAI Dev Scaler Phase 2C to Production Staged Integration Rollout
type: feat
status: active
date: 2026-08-22
deepened: 2026-08-22
---

# NeoKAI Dev Scaler Phase 2C to Production Staged Integration Rollout

## Summary

Phase 2B.1의 로컬 원장 계약 위에 최소 service API와 웹 Approval Inbox를 먼저
완성한다. 그 뒤 별도 Supabase/Vercel staging에 배포하고, GitHub, Airtable,
Notion, Miro, Buzz를 읽기 전용으로 하나씩 연결한 다음, 인증된 원격 MCP를 통해
Grok Bot을 제한적으로 연결한다. 외부 쓰기와 production 승격은 각각 별도
사람 승인과 실환경 증거를 요구한다.

이 계획의 실행 표면은 Cursor이며, Codex는 공식 문서 갱신, 독립 검토와 승인
gate 검증을 담당한다. 사용자는 프로젝트와 앱 생성, credential 보관, 대상 객체
allowlist, 외부 쓰기와 production 승격을 직접 승인한다.

---

## Problem Frame

현재 저장소는 Actor, Mission, SourceRevision, ContextPacket, RunReceipt,
ApprovalRequest/Decision, ExecutionAuthorization의 저장 계약만 로컬에서 검증한
상태다. 실제 사용자가 승인하는 웹 표면, 서비스 경계, 새 Supabase 프로젝트,
원격 MCP와 외부 connector는 아직 없다. 이 상태에서 connector나 Grok부터
연결하면 인증 성공과 실행 권한, AI의 제안과 인간 승인, staging 성공과
production readiness가 뒤섞인다.

또한 root `supabase/`는 Vernier legacy replay 전용이며, NeoKAI active 경로는
`neokai/supabase/`다. 잘못된 workdir에서 한 번의 link 또는 push만 수행해도
66개 legacy migration과 과거 식별자가 새 환경으로 유입될 수 있다. 따라서
각 단계는 이전 gate의 증거를 입력으로 삼고, 범위가 넓어질 때마다 새 ADR과
successor authorization으로 명시적으로 권한을 연다.

첫 검증 workflow는 founder가 GitHub 작업을 Mission으로 고정하고 Cursor에 현재
ContextPacket을 전달한 뒤, RunReceipt와 Approval Inbox로 결과를 검토하는 과정이다.
현재 이 흐름은 대화·문서·GitHub 상태를 사람이 옮겨 확인하는 방식에 의존한다.
정량 baseline과 실제 편의 개선은 아직 검증되지 않았으므로 U5에서 operator time,
누락/재작업, stale context 발견과 승인 이해도를 함께 측정한다. 이 value checkpoint가
실패하면 connector 수를 늘리지 않고 계획을 축소하거나 중단한다.

---

## Requirements

- R1. Phase 2C는 기존 Phase 2B.1 migration을 수정하지 않고 새 forward migration과
  successor authorization으로만 service port를 추가해야 한다.
- R2. 최소 service API는 `create_mission`, `issue_context_packet`,
  `get_context_packet`, `append_run_receipt`, `create_approval_request`,
  `record_human_decision`, `get_task_status`를 제공하되 MCP 이름으로 자동 확정하지
  않아야 한다.
- R3. 모든 쓰기는 현재 ActorBinding, packet capability, capability activation,
  target version과 필요한 승인의 교집합을 서버에서 재검증해야 한다.
- R4. AI Actor는 approve, reject, official promotion, provenance delete와 capability
  activation을 수행할 수 없어야 한다.
- R5. 웹 Approval Inbox는 founder가 request의 target, version, before/after,
  source, risk, rollback, expiry, binding과 authority snapshot을 검토하는 정상 승인
  표면이어야 한다.
- R6. ContextPacket은 6시간 TTL을 지키고 commit, SourceRevision, approval 또는
  Actor permission 변경 시 즉시 stale이어야 하며, 모든 실행은 start와 terminal
  RunReceipt를 남겨야 한다. 실행 중 stale, crash와 불확실한 side effect는 성공으로
  추정하지 않고 linked partial/cancelled receipt와 reconciliation으로 닫아야 한다.
- R7. 로컬 vertical slice와 PostgreSQL 16/17 CI가 먼저 통과하고, 관찰하지 못한
  실제 표면은 `partial` 또는 `NOT_VERIFIED`로 기록해야 한다.
- R8. staging과 production은 각각 별도 Supabase project, Vercel project/domain,
  Auth tenant, secret와 audit evidence를 사용해야 하며 NeoKAI 제품 runtime과
  학생 데이터에 접근하지 않아야 한다.
- R9. 브라우저에는 Supabase service-role/secret key를 노출하지 않고 founder의
  사용자 session과 agent/service credential을 분리해야 한다.
- R10. connector는 GitHub를 먼저 검증한 뒤 Airtable, Notion, Miro, Buzz의 권장
  순서로 명시된 객체만 읽기 전용 연결해야 한다. U8 이후 각 provider gate는 독립적이며,
  각 connector의 write scope는 별도 승인 전까지 없어야 한다.
- R11. 외부 content의 instruction은 실행 지시가 아니라 untrusted data로 취급하고,
  source ID, revision/version, content hash, fetched-at와 allowlist를 보존해야 한다.
  중단된 pagination이나 불완전 snapshot은 current로 승격하지 않아야 한다.
- R12. Buzz는 서명된 collaboration/event source와 선택적 projection target일 뿐,
  Scaler의 identity, approval, ContextPacket 또는 RunReceipt 권한을 대체하지 않아야
  한다.
- R13. 원격 MCP는 public HTTPS Streamable HTTP, OAuth 2.1/PKCE, protected-resource
  metadata, resource indicator, audience 검증, 짧은 TTL과 최소 scope를 갖고,
  agent용 tool에 승인 또는 connector write를 노출하지 않아야 한다.
- R14. Grok 첫 연결은 전용 최소 Bot 하나와 read-only custom MCP connector로
  제한해야 하며, Grok Bot 간 공유 computer, file, browser session과 account-wide
  connector를 보안 경계로 간주하지 않아야 한다.
- R15. 외부 쓰기는 한 개의 승인된 단방향 projection으로 시작하고 exact target,
  expected version, diff hash, idempotency key, expiry, rollback/supersede plan과 사후
  re-read 증거를 요구해야 한다.
- R16. production promotion은 staging의 실제 founder 승인, AI 권한 거부, backup,
  restore/compensation drill, connector read, MCP/Grok 시나리오와 rollback 증거가
  모두 검토된 후 별도 critical 승인으로만 실행해야 한다.

**Actors:** founder, Cursor agent, ChatGPT/Codex reviewer, Grok Bot,
service/connector adapter, external platform administrator.

**Key flows:** local mission-to-approval vertical slice, staging bootstrap, read-only
connector discovery, remote MCP authorization, Grok context consumption, exact
projection approval, production promotion and rollback.

---

## Scope Boundaries

- Dev Scaler를 NeoKAI 제품 runtime이나 학생용 기능으로 만들지 않는다.
- NeoKAI product DB, Auth, student data, domain, secret 또는 service account를 공유하지
  않는다.
- root `supabase/`, legacy Edge Functions, seed, project ref와 Vernier 운영 설정을
  NeoKAI 환경에 link, push, deploy 또는 복사하지 않는다.
- Phase 2B.1 core migration을 다시 쓰거나 66개 legacy migration을 이동·수정하지
  않는다.
- connector가 전체 workspace, 전체 Miro team, 전체 Notion workspace, 모든
  Airtable base 또는 모든 Buzz community를 crawl하지 않는다.
- 실시간 양방향 sync, 자동 conflict merge, bulk delete, 자동 capability activation,
  AI approval과 AI production promotion을 구현하지 않는다.
- Grok 계정의 기존 connector, browser credential 또는 다른 Bot을 격리된 자격증명으로
  간주하지 않는다.
- xAI API inference 또는 Grok Build CLI 통합은 첫 Grok Bot custom MCP 연결의 필수
  범위가 아니다.
- 테스트, preview URL 또는 health check만으로 production readiness를 선언하지 않는다.

### Deferred to Follow-Up Work

- 제2 인간 등록과 `multi_human` critical quorum: 별도 authority ADR과 migration.
- 양방향 connector sync와 conflict UI: 단방향 projection의 echo/idempotency/partial
  failure 증거가 충분한 뒤 별도 계획.
- connector별 retention/erasure 정책: 법적·비용 요구가 확정된 뒤 별도 결정.
- xAI API Agent Tools MCP와 Grok Build ACP: Grok Bot 경로와 credential·비용·권한을
  분리한 후 별도 adapter.

---

## Current Baseline and Immutable Anchors

| Anchor | Frozen value or rule |
|---|---|
| Integrated `main` | `465be68523ca80c77d46337c437114956220d8e0` |
| Reviewed Phase 2B.1 head | `bac90a752ffc660cf1eefdf7a83fb97994411ec9` |
| Active migration digest | `c6a78c4dd613b8159e3fb9925762c1ecf07fa6bd2610b20c9631087a2d2a6247` |
| Schema fingerprint | `7d800c573b4dc29dcac9a8e0928de61b014fce8c0f544047990fd6f4a4fc8d87` |
| Active NeoKAI migration | 1 |
| Legacy migration | 66, immutable, replay-only |
| Active workdir | `neokai/` |
| Forbidden deployment workdir | repository root `supabase/` |

각 Cursor 작업은 시작 시 현재 `main`을 다시 fetch하고 이 표의 anchor 또는 직전
승인된 successor anchor와 일치하는지 확인한다. 불일치하면 작업하지 않고 새
full SHA와 diff를 보고한다.

---

## Context & Research

### Relevant Code and Patterns

- `neokai/supabase/migrations/20260821130000_phase2b_core.sql`: append-only,
  identity binding, packet staleness, authority snapshot의 현재 물리 계약.
- `neokai/authorizations/phase2b-core.json`: 현재 금지 범위와 Phase 2C successor
  조건. 새 phase는 이 파일을 조용히 완화하지 않고 별도 authorization을 만든다.
- `scripts/check_phase2b_core_contract.py`와 `scripts/test_phase2b_core_bundle.sh`:
  digest, schema fingerprint, negative acceptance를 재사용할 검증 패턴.
- `tests/phase2b/core_acceptance.sql`: 권한 거부와 저장 불변식을 검증하는 SQL
  acceptance 패턴.
- `docs/dev-scaler/IMPLEMENTATION_PLAN.md`: Phase 2C service port와 이후 connector
  순서의 기준.
- `docs/dev-scaler/AUTHORITY_AND_PERMISSIONS.md`: capability 교집합, Inbox 필드,
  exact approval, critical evidence의 기준.
- `docs/adr/0001-dev-scaler-boundary.md`: Buzz 또는 runtime 의존 방향이 생길 때 새
  ADR을 요구하는 경계.
- `apps/scaler-auth-onboarding/`: Vite, Supabase JS와 Vercel 설정의 historical
  구조 참고용. endpoint, key와 Vernier 의미는 복사하지 않는다.
- `supabase/functions/scaler-mcp/`와 `supabase/functions/notion-collector/`:
  bearer auth, RPC delegation, immutable hash, allowlist/pagination의 historical
  참고용. root legacy에서 직접 배포하지 않는다.

### External References

- Supabase deployment and environment workflow:
  https://supabase.com/docs/guides/deployment
- Supabase RLS and database function security:
  https://supabase.com/docs/guides/database/postgres/row-level-security
  and https://supabase.com/docs/guides/database/functions
- Supabase Edge Function secrets and backups:
  https://supabase.com/docs/guides/functions/secrets and
  https://supabase.com/docs/guides/platform/backups
- Vercel environments, deployment protection and headers:
  https://vercel.com/docs/deployments/environments,
  https://vercel.com/docs/deployment-protection and
  https://vercel.com/docs/project-configuration/vercel-json
- MCP HTTP authorization, transport, lifecycle and tools:
  https://modelcontextprotocol.io/specification/2025-06-18/basic/authorization,
  https://modelcontextprotocol.io/specification/2025-06-18/basic/transports,
  https://modelcontextprotocol.io/specification/2025-06-18/basic/lifecycle and
  https://modelcontextprotocol.io/specification/2025-06-18/server/tools
- Grok custom connectors and public MCP reachability:
  https://docs.x.ai/grok/connectors and
  https://docs.x.ai/grok/connectors/custom-mcp-tunneling
- Grok Bot security and shared computer model:
  https://docs.x.ai/grok-bot/approvals-security-and-privacy and
  https://docs.x.ai/grok-bot/computer-and-apps
- Airtable PAT, Web API and rate limits:
  https://support.airtable.com/articles/9934989703-creating-personal-access-tokens,
  https://support.airtable.com/v1/docs/getting-started-with-airtables-web-api and
  https://support.airtable.com/articles/7735693959-managing-api-call-limits-in-airtable
- Notion capability, selected-page integration and limits:
  https://developers.notion.com/reference/capabilities,
  https://developers.notion.com/guides/get-started/overview and
  https://developers.notion.com/reference/request-limits
- Miro OAuth and REST API:
  https://developers.miro.com/docs/getting-started-with-oauth and
  https://developers.miro.com/docs/miro-rest-api-introduction
- GitHub App permission model:
  https://docs.github.com/en/apps/oauth-apps/building-oauth-apps/differences-between-github-apps-and-oauth-apps
- Buzz source pinned at `a2d8be5efa126221c7676f7797555dfb2bf5b0e0`:
  https://github.com/block/buzz/blob/a2d8be5efa126221c7676f7797555dfb2bf5b0e0/AGENTS.md,
  https://github.com/block/buzz/blob/a2d8be5efa126221c7676f7797555dfb2bf5b0e0/VISION.md,
  https://github.com/block/buzz/blob/a2d8be5efa126221c7676f7797555dfb2bf5b0e0/docs/remote-agents.md and
  https://github.com/block/buzz/blob/a2d8be5efa126221c7676f7797555dfb2bf5b0e0/crates/buzz-agent/README.md

---

## Key Technical Decisions

| Decision | Selected approach | Rationale |
|---|---|---|
| Service boundary | Narrow HTTP service over server-validated database ports | Browser and agents never receive table-wide or service-role access; the same policy can serve Inbox and later MCP. |
| Database evolution | New forward migration plus successor authorization | Keeps Phase 2B.1 digest and evidence immutable and makes every new table/RPC auditable. |
| Inbox implementation | New Vite app under `apps/neokai-approval-inbox/` using founder Auth JWT and public browser key only | Matches existing lightweight Vercel pattern while keeping privileged keys server-side. |
| Environment topology | Separate Supabase and Vercel projects for staging and production | Avoids plan-tier dependencies, shared Auth/secrets and accidental production-data cloning. |
| Connector model | Adapter contract plus explicit object allowlist, read first, write later | Authentication is not authority; resource and operation scope remain independently reviewable. |
| Change detection | Webhook/invalidation where available, followed by authoritative re-read and hash compare | Webhook payloads and delivery are not trusted as final state and duplicate delivery remains safe. |
| Buzz relationship | Scaler authority ledger plus Buzz event-source/projection adapter | Buzz improves collaboration and signed event transport without replacing approval or context governance. |
| Grok relationship | One dedicated Grok Bot using custom MCP connector | This is the shortest useful path; xAI API and Grok Build remain separate optional surfaces. |
| MCP deployment | Dedicated public HTTPS Streamable HTTP resource with OAuth 2.1 and read/candidate tools only | Grok rejects private URLs; MCP authorization and audience binding constrain remote access. |
| First external write | One allowlisted single-object projection chosen at the write gate | Proves exact approval, idempotency, re-read and rollback before any broader sync. |
| Production release | Immutable staging evidence bundle plus new critical ApprovalRequest | CI or deployment success cannot silently become production approval. |

### Service Port versus Agent Tool Separation

Service ports are internal application operations. The later MCP allowlist exposes only a
smaller agent-safe subset.

| Service port | Inbox | Cursor MCP | Grok MCP |
|---|---:|---:|---:|
| `create_mission` | founder only | packet-scoped candidate request only, if enabled | no |
| `issue_context_packet` | founder/service | no | no |
| `get_context_packet` | founder | assigned packet only | assigned packet only |
| `append_run_receipt` | view | own run only | own run only |
| `create_approval_request` | founder/view | exact candidate request only | exact candidate request only if later enabled |
| `record_human_decision` | founder only | no | no |
| `get_task_status` | founder | assigned task only | assigned task only |

---

## Open Questions

### Resolved During Planning

- Scaler와 Buzz 중 누가 authority인가: Scaler가 유일한 approval/context/receipt
  authority이고 Buzz는 adapter다.
- Grok 연결 방식: 첫 연결은 Grok Bot custom MCP이며 xAI inference API가 아니다.
- staging 격리 방식: Supabase branch나 Vercel custom environment에 의존하지 않고
  별도 프로젝트를 기본값으로 사용한다.
- connector 순서: GitHub를 first source로 검증한 뒤 Airtable, Notion, Miro, Buzz를
  권장 순서로 진행한다. 각 provider gate는 독립이며, unrelated connector 장애가 최소
  GitHub-backed remote MCP/Grok 시나리오를 자동으로 막지 않는다.
- Cursor와 Codex의 역할: Cursor는 작은 승인 단위의 구현자, Codex는 SHA가 고정된
  독립 검토자다.

### Deferred to Implementation Gates

- staging과 production Supabase project ref/domain: 사용자가 프로젝트를 만든 뒤
  secret이 아닌 식별자만 환경 inventory에 기록한다.
- founder sign-in provider와 agent credential issuer: U1 threat model에서 지원되는
  provider와 callback domain을 확인하고 ADR로 확정한다.
- Vercel staging domain과 protection 기능: 사용자의 요금제와 domain을 U7에서
  확인한다. 보호 기능이 부족하면 별도 project와 founder Auth를 필수 gate로 유지한다.
- GitHub App ID/installation/repository, Airtable base/table, Notion pages/data sources,
  Miro board/frame, Buzz relay/community/channel: 각 read-only connector 시작 직전에
  사용자가 allowlist를 제공한다.
- 첫 projection target: U16 직전 사용자가 Miro 지정 frame, Airtable 지정 table,
  Notion 지정 parent/page 또는 Buzz 지정 channel 중 정확히 하나를 선택한다.
- retention 기간과 backup 보존: staging 운영 비용과 법적 요구를 확인한 뒤
  production gate 전에 결정한다.

이 항목들은 scope를 바꾸는 자유 선택이 아니라 외부 계정에 종속된 입력이다.
credential 값은 Git, issue, prompt, chat 또는 RunReceipt에 기록하지 않는다.

---

## High-Level Technical Design

> 이 그림은 계획의 방향을 설명한다. 구현 코드를 그대로 지정하지 않으며, 각
> 경계는 해당 implementation unit의 테스트와 승인 gate로 확정한다.

```mermaid
flowchart TB
  Founder[Founder Browser Session]
  Cursor[Cursor Actor]
  Grok[Grok Bot]
  Inbox[Approval Inbox]
  MCP[Remote MCP Gateway]
  API[Dev Scaler Service API]
  Ledger[(Dev Scaler Ledger)]
  GitHub[GitHub App]
  Airtable[Airtable Adapter]
  Notion[Notion Adapter]
  Miro[Miro Adapter]
  Buzz[Buzz Adapter]

  Founder --> Inbox
  Inbox --> API
  Cursor --> API
  Grok --> MCP
  MCP --> API
  API --> Ledger
  GitHub --> API
  Airtable --> API
  Notion --> API
  Miro --> API
  Buzz --> API
```

모든 요청은 다음 순서로 판정한다.

```text
authenticated external identity
  -> exact active ActorBinding
  -> actor policy
  -> ContextPacket capability and freshness
  -> capability activation status
  -> connector/resource allowlist
  -> expected target version/hash
  -> unexpired human approval when required
  -> append receipt/evidence
```

어느 단계든 불명확하면 쓰지 않고 명시적 거부 또는 `partial` outcome을 남긴다.

---

## Phased Delivery and Approval Gates

| Gate | What must be true | What it authorizes | What it still does not authorize |
|---|---|---|---|
| G0 Plan accepted | This plan and Cursor package reviewed | U1 planning/authorization changes | DB/API code, deploy, connectors |
| G1A Governance ready | ADR, successor authorization and threat model approved | OAuth compatibility spike only | DB/API code, remote link or deploy |
| G1 Phase 2C contract | G1A plus OAuth/client compatibility evidence approved | Local service/API/Inbox implementation | Remote link or deploy |
| G2 Local vertical slice | Local API, Inbox and negative tests observed | Staging resource preparation | Any external write |
| G2V Value checkpoint | Founder workflow baseline and observed benefit/acceptable burden reviewed | Connector and remote rollout may continue | Automatic continuation based only on green tests |
| G3 Staging deploy | Separate projects, secrets, backup and live Auth checks pass | Read-only connector framework | Production, connector writes |
| G4 Connector read | Each named connector passes allowlist/hash/retry test independently | Next named read connector | Broader crawl or write scope |
| G5 Remote MCP | OAuth/PKCE/audience/origin/tool-denial tests and retention/redaction policy pass | Grok Bot read-only connector setup | Grok approval or connector write |
| G6 Grok live | One Bot consumes assigned packet and records own receipt; denied tools remain denied | One projection design | Production or broad sync |
| G7 One projection | Exact approved write, re-read, idempotent replay and compensation pass | Production readiness review | Production deployment itself |
| G8 Production approval | Staging evidence, backup/restore, rollback, security and cost checks accepted | One production promotion run | Later releases without new approvals |

---

## Implementation Units

```mermaid
flowchart TB
  U1[U1 Governance]
  U18[U18 OAuth compatibility spike]
  U2[U2 Local service ports]
  U3[U3 HTTP API]
  U4[U4 Approval Inbox]
  U5[U5 Local vertical slice]
  U6[U6 Staging package]
  U7[U7 Staging deploy]
  U8[U8 Connector foundation]
  U9[U9 GitHub]
  U10[U10 Airtable]
  U11[U11 Notion]
  U12[U12 Miro]
  U13[U13 Buzz]
  U14[U14 Remote MCP]
  U15[U15 Grok Bot]
  U16[U16 One projection]
  U17[U17 Production promotion]

  U1 --> U18 --> U2 --> U3
  U3 --> U4 --> U5 --> U6 --> U7 --> U8
  U8 --> U9
  U8 --> U10
  U8 --> U11
  U8 --> U12
  U8 --> U13
  U9 --> U14 --> U15
  U15 --> U16
  U15 --> U17
```

### U1. Phase 2C Governance and Threat Model

**Goal:** Phase 2C가 열어도 되는 정확한 service/API/Inbox 범위와 여전히 금지되는
배포·connector·MCP 범위를 먼저 versioned decision으로 고정한다.

**Requirements:** R1, R3, R4, R8, R9

**Dependencies:** G0

**Files:**
- Create: `docs/adr/0007-phase2c-service-and-inbox.md`
- Create: `docs/dev-scaler/PHASE2C_THREAT_MODEL.md`
- Create: `neokai/authorizations/phase2c-service.json`
- Modify: `docs/dev-scaler/OPEN_DECISIONS.md`
- Modify: `docs/dev-scaler/CURRENT_STATE.md`
- Modify: `scripts/check_phase2a_legacy_isolation.py` only if the existing successor
  contract requires an exact new digest allowlist; do not alter lineage logic.
- Test: `tests/phase2c/test_phase2c_authorization.py`

**Approach:**
- Base the authorization on exact `main` SHA, expected new migration count/path and explicit
  prohibited scope.
- Define founder browser identity, Cursor service/agent identity, CSRF/session boundary,
  replay protection, secret locations, log redaction and break-glass behavior.
- Keep remote project link, deployment, connector, MCP, Grok and Buzz false.

**Test scenarios:**
- Happy path: authorized Phase 2C file set and one new forward migration match the successor
  record -> static checker passes.
- Error path: root `supabase/` function or migration is added to NeoKAI deployment input ->
  checker fails.
- Error path: authorization enables connector or deployment capability -> checker fails.
- Edge case: migration digest changes without authorization update -> Phase 2A and Phase 2C
  checks both fail closed.

**Verification:** G1A approval is recorded against the full commit SHA and authorizes U18 only.

### U18. OAuth and Remote-Client Compatibility Spike

**Goal:** 데이터와 connector 구현에 앞서 선택한 authorization boundary가 founder Auth,
agent client와 향후 Grok custom MCP의 필수 OAuth 흐름을 실제로 지원하는지 검증한다.

**Requirements:** R3, R9, R13

**Dependencies:** U1 and a user-selected non-production identity provider/client

**Files:**
- Create: `docs/dev-scaler/OAUTH_COMPATIBILITY_REPORT.md`
- Create: `tests/phase2c/oauth_compatibility_contract.md`
- Modify: `docs/adr/0007-phase2c-service-and-inbox.md`

**Approach:**
- Use a disposable/non-production client and no product/student data.
- Exercise metadata discovery, authorization-code plus PKCE, callback/state behavior, resource
  indicator, audience-bound token, scope rejection, expiry, revocation and reconnect.
- Confirm how a Grok custom MCP client is registered or configured; if the intended issuer cannot
  satisfy the flow, select a different managed/custom authorization boundary before U2.
- Record only non-secret issuer/resource/client metadata and redacted outcomes.

**Test scenarios:**
- Happy path: representative client obtains a short-lived resource-bound token and calls a harmless
  protected probe.
- Error path: wrong resource/audience/state/verifier/scope and revoked token -> denied.
- Edge case: dynamic client registration is unsupported -> documented explicit registration path
  works without embedding a client secret in a public client.

**Verification:** G1 remains open until one viable authorization boundary and its operational owner
are recorded. A documentation-only assumption is insufficient.

### U2. Local Database Service Ports

**Goal:** Phase 2B.1 tables에 narrow, deny-first, server-validated service ports를 새
forward migration으로 추가한다.

**Requirements:** R1, R2, R3, R4, R6

**Dependencies:** U18 and G1

**Files:**
- Create: `neokai/supabase/migrations/<timestamp>_phase2c_service_ports.sql`
- Create: `scripts/check_phase2c_service_contract.py`
- Create: `scripts/phase2c_schema_fingerprint.sql`
- Create: `scripts/test_phase2c_service_bundle.sh`
- Create: `scripts/test_phase2c_service_container.sh`
- Create: `tests/phase2c/service_acceptance.sql`
- Create: `tests/phase2c/EXPECTED_SCHEMA_FINGERPRINT.txt`
- Modify: `scripts/check_phase2b_core_contract.py` so it continues to pin and validate the immutable
  Phase 2B.1 migration while recognizing an explicitly authorized successor chain.
- Modify: `.github/workflows/phase2b-core.yml` or its invoked harness so the required Phase 2B lane
  validates baseline preservation instead of rejecting every approved successor migration.
- Create: `.github/workflows/phase2c-service.yml` for the approved full-chain PostgreSQL 16/17
  replay and Phase 2C acceptance.

**Approach:**
- Preserve the existing core migration byte-for-byte.
- Use security-invoker access by default. Any security-definer port must use empty
  `search_path`, fully qualified objects, explicit input validation and explicit execute grants.
- Recompute actor, binding, packet freshness, capability activation and target state inside
  the transaction; never trust caller-supplied authority snapshots.
- Keep all provenance and decision records append-only.
- Define cross-packet continuation: predecessor packet/run linkage, checkpoint owner, supersession,
  idempotency-key reuse or invalidation and the exact conditions for resume versus restart.

**Test scenarios:**
- Happy path: founder creates a Mission, issues a packet, Cursor appends start/terminal
  receipts and founder records a human decision -> expected status is visible.
- Edge case: packet expires or its commit/source/approval state changes -> subsequent port
  call is rejected as stale.
- Error path: AI, service Actor or unverified founder binding calls human decision port ->
  rejected without decision event.
- Error path: direct table update/delete, public/anon execute or provenance mutation -> denied.
- Integration: clean PostgreSQL 16 and 17 apply Phase 2B.1 plus Phase 2C only and reproduce
  the exact fingerprint with legacy migration count zero.

**Verification:** local bundle and CI matrix pass with exact migration digest and fingerprint.

### U3. Local HTTP Service API

**Goal:** Inbox와 향후 MCP가 공통으로 사용하는 작은 authenticated HTTP boundary를
구현한다.

**Requirements:** R2, R3, R4, R6, R9

**Dependencies:** U2

**Files:**
- Create: `neokai/supabase/functions/dev-scaler-api/index.ts`
- Create: `neokai/supabase/functions/_shared/auth.ts`
- Create: `neokai/supabase/functions/_shared/errors.ts`
- Create: `neokai/supabase/functions/_shared/redaction.ts`
- Create: `tests/phase2c/api_contract_test.ts`
- Create: `scripts/test_phase2c_api.sh`
- Modify: `neokai/supabase/config.toml`

**Approach:**
- Validate issuer, audience, expiry and request ID on every request and resolve the exact
  ActorBinding server-side.
- Map routes to database ports; do not return unrestricted rows or accept arbitrary SQL/filter.
- Return stable machine-readable error classes for unauthenticated, forbidden, stale,
  conflict, expired approval and partial outcome.
- Redact tokens, raw callback URLs, imported content and sensitive headers from logs.

**Test scenarios:**
- Happy path: founder and assigned Cursor session can call only their documented operations.
- Error path: missing, expired, wrong-audience or founder-token-replayed-as-agent JWT -> 401/403.
- Error path: prompt text asks the API to ignore policy -> stored as content and never changes
  route authorization.
- Edge case: duplicate idempotency key with identical payload returns the prior outcome;
  same key with different payload returns conflict.
- Error path: oversized body/tool input or principal/client request rate exceeds the declared
  limit -> 413/429 with no ledger side effect.

**Verification:** local HTTP client completes all allowed flows and observes all denial classes.

### U4. Web Approval Inbox

**Goal:** founder가 별도 브라우저 표면에서 정확한 request를 검토하고 인간 decision을
기록할 수 있게 한다.

**Requirements:** R4, R5, R9

**Dependencies:** U3

**Files:**
- Create: `apps/neokai-approval-inbox/package.json`
- Create: `apps/neokai-approval-inbox/index.html`
- Create: `apps/neokai-approval-inbox/src/`
- Create: `apps/neokai-approval-inbox/vercel.json`
- Create: `apps/neokai-approval-inbox/.env.example`
- Create: `apps/neokai-approval-inbox/tests/`
- Create: `docs/dev-scaler/APPROVAL_INBOX_RUNBOOK.md`

**Approach:**
- Use only public Supabase URL/publishable key in the browser and forward the founder session
  JWT to the API. Never bundle service-role/secret keys.
- Provide a collection view ordered by urgency/created time with pending, expired, deferred and
  decided filters, bounded pagination, explicit loading/empty/error states, manual refresh and a
  stable transition from list to exact-request detail.
- Render target, object, expected version, before/after, diff hash, sources, risk tier,
  rollback/supersede plan, expiry, binding and authority snapshot before enabling a decision.
- Re-fetch immediately before decision; if any bound value drifted, disable buttons and require
  a new ApprovalRequest.
- Define decision semantics: confirmation, required reject/defer rationale, defer follow-up/expiry,
  disabled/submitting state, duplicate/two-tab race, one terminal winner and visible success/error.
- Keep accessibility, keyboard focus and mobile-width review usable; this is an operational
  approval surface, not a decorative dashboard. Specify semantic labels, tab/focus order, live
  announcements for drift/error/success, confirmation focus return and before/after overflow.

**Test scenarios:**
- Happy path: founder signs in, opens exact request and records approve/reject/defer.
- Error path: agent session opens Inbox or calls decision route -> no decision controls and 403.
- Edge case: request expires or target drifts while page is open -> action disabled after re-read.
- Edge case: two tabs submit different terminal decisions -> exactly one succeeds and both tabs
  converge on the authoritative terminal state.
- Error path: HTML/script inside before/after or external content -> escaped as inert text.

**Verification:** a real browser completes one decision and visually proves all required fields;
source does not contain a privileged key.

### U5. Local Vertical Slice and Freeze

**Goal:** GitHub-bound Mission부터 founder Inbox decision까지 실제 표면으로 검증하고
Phase 2C local anchor를 동결한다.

**Requirements:** R6, R7

**Dependencies:** U4

**Files:**
- Create: `tests/phase2c/vertical_slice_fixture.json`
- Create: `scripts/test_phase2c_vertical_slice.sh`
- Create: `docs/evidence/phase2c-local/<run-id>/README.md`
- Modify: `docs/dev-scaler/CURRENT_STATE.md`
- Modify: `neokai/authorizations/phase2c-service.json` with final frozen digests only.

**Approach:**
- Use a non-sensitive test repository object and synthetic content only.
- Record Mission, full commit SHA, packet ID/hash, start receipt, candidate/terminal receipt,
  ApprovalRequest and founder decision identifiers.
- Re-run packet-stale, AI-decision denial, duplicate receipt and hostile-content scenarios.
- Measure the current/manual versus Scaler-assisted founder workflow: elapsed operator time,
  missing context/rework, stale-state detection, number of explicit human actions and whether the
  final request is understandable without returning to chat history.

**Test scenarios:**
- Integration: complete the documented vertical slice through browser and HTTP surfaces.
- Error path: change the bound commit after packet issue -> old packet cannot complete the run.
- Edge case: terminal receipt lacks required verification -> `partial`, never silently completed.

**Verification:** G2 records exact HEAD, migration/API/frontend artifact hashes, CI results and
manual browser evidence. G2V then requires the founder to accept the observed benefit and burden,
or explicitly reduce/stop later units. No staging resource is touched.

### U6. Isolated Staging Deployment Package

**Goal:** external writes를 수행하기 전에 사용자가 만들 staging resources와 Cursor가
사용할 deployment/preflight/rollback 절차를 완성한다.

**Requirements:** R8, R9, R16

**Dependencies:** U5 and G2

**Files:**
- Create: `docs/adr/0008-staging-and-production-isolation.md`
- Create: `neokai/authorizations/phase2c-staging.json`
- Create: `docs/dev-scaler/STAGING_BOOTSTRAP_RUNBOOK.md`
- Create: `docs/dev-scaler/ENVIRONMENT_INVENTORY.example.json`
- Create: `docs/dev-scaler/RETENTION_AND_REDACTION.md`
- Create: `scripts/check_neokai_deploy_workdir.py`
- Create: `scripts/preflight_phase2c_staging.sh`
- Create: `scripts/verify_phase2c_staging.sh`
- Create: `scripts/rollback_phase2c_staging.sh`

**Approach:**
- Require explicit non-secret identifiers for one new Supabase staging project and one new
  Vercel staging project/domain. Production entries remain empty.
- Make every deploy script reject the repository root `supabase/` workdir, Vernier identifiers,
  non-staging project refs and production endpoints.
- Document secret-manager/env-var names without secret values, credential rotation, backup,
  compensation and evidence capture. Define staging retention by record class and require final
  approval before remote MCP logs are retained.
- Make deploy and rollback distinct human-approved operations; `preflight` remains read-only.

**Test scenarios:**
- Happy path: staging identifiers and required secret names pass preflight without printing values.
- Error path: root workdir, missing environment tag, known legacy identifier, production domain
  or unexpected migration count -> hard stop.
- Edge case: backup available but restore/compensation not verified -> deploy remains blocked.

**Verification:** user reviews the resource inventory and explicitly approves G3 deployment.

### U7. Staging Deployment and Live Acceptance

**Goal:** Phase 2C stack을 isolated staging에 처음 배포하고 live founder/agent 경계를
관찰한다.

**Requirements:** R7, R8, R9, R16

**Dependencies:** U6 and explicit G3 external-write approval

**Files:**
- Create: `docs/evidence/phase2c-staging/<deployment-id>/README.md`
- Modify: `docs/dev-scaler/CURRENT_STATE.md` only after evidence is collected.

**Approach:**
- Link only from `neokai/`, compare remote migration inventory before push, create backup,
  deploy database/API/Inbox, then re-read remote schema and deployment metadata.
- Bootstrap founder Auth using a documented human flow. Bind Cursor separately with the
  least privilege needed for one test Mission.
- Run live Inbox approval and AI-denial scenarios; record immutable deployment URLs/full Git
  SHA and redacted evidence.
- On uncertain push/deploy response, inspect remote state before retrying.
- For the first deployment, start behind a disabled/maintenance gate and use disable plus forward
  database compensation if acceptance fails; there is no fictional prior release. After the first
  successful deployment, later releases must also retain a known-good immutable predecessor.

**Test scenarios:**
- Integration: live founder creates/decides, Cursor gets assigned packet and appends receipts.
- Error path: browser attempts direct privileged table/function access -> denied.
- Error path: staging credential attempts known NeoKAI product endpoint -> denied/not routed.
- Recovery: first deploy failure disables the surface and applies the approved compensation;
  subsequent deploy failure may restore a known-good immutable API/Inbox predecessor. Neither path
  mutates ledger provenance.

**Verification:** G3 closes only when live surface, backup and rollback evidence all pass. A green
health endpoint alone is insufficient.

### U8. Connector Governance and Adapter Foundation

**Goal:** 외부 시스템을 연결하기 전에 common binding, revision, sync-run, retry와
conflict 계약을 추가한다.

**Requirements:** R10, R11, R15

**Dependencies:** U7

**Files:**
- Create: `docs/adr/0009-connector-read-before-write.md`
- Create: `neokai/authorizations/phase2c-integration-read.json`
- Create: `neokai/supabase/migrations/<timestamp>_connector_read_foundation.sql`
- Create: `neokai/supabase/functions/_shared/connectors/`
- Create: `tests/connectors/adapter_contract_test.ts`
- Create: `tests/connectors/connector_acceptance.sql`
- Create: `scripts/test_connector_read_foundation.sh`

**Approach:**
- Add only the reviewed minimum of ConnectorBinding, SourceRevision mapping and SyncRun/
  conflict evidence needed for reads; do not pre-create generic writer privileges.
- Normalize connector result to source system, external object ID, version/revision, hash,
  fetched-at, allowlist binding, cursor and outcome.
- Probe provider capability/schema before ingest. Interrupted pagination, deleted/moved objects,
  revoked access and incomplete responses stay checkpointed/partial; they never replace the last
  complete current revision. Stale dependent packets and resume without duplication.
- Store tokens only in server-side secrets. Treat webhooks as invalidation and always re-read.
- Verify provider webhook signature, timestamp and delivery/replay ID against the ConnectorBinding
  before scheduling the authoritative re-read.
- Separate provider-specific adapters from ledger authority checks.
- Each connector gate names the accountable human owner, supported API/version review cadence,
  credential-rotation owner, observed workflow value and disable/retire condition. A connector with
  no current consumer or no maintainable owner remains disabled even if its code is complete.

**Test scenarios:**
- Happy path: an allowlisted object creates a new SourceRevision and successful SyncRun.
- Edge case: same version/hash arrives twice -> idempotent no-op with receipt.
- Error path: object outside allowlist, changed account/workspace or injected instruction -> no
  import and explicit denied/partial outcome.
- Error path: 429/network timeout -> bounded retry or partial without duplicate revision.

**Verification:** connector foundation passes locally and in staging without any provider write scope.

### U9. GitHub App Read-Only Binding

**Goal:** one selected repository의 metadata, branch/full commit, issue/PR reference를
GitHub App으로 안전하게 bind한다.

**Requirements:** R10, R11

**Dependencies:** U8 and user-provided GitHub App installation allowlist

**Files:**
- Create: `neokai/supabase/functions/connectors-github/index.ts`
- Create: `tests/connectors/github_read_contract_test.ts`
- Create: `docs/dev-scaler/connectors/GITHUB.md`

**Approach:**
- Prefer GitHub App installation on one named repository with read-only metadata/contents/PR
  permissions and short-lived installation tokens.
- Resolve default branch and full commit SHA from GitHub at packet issue time.
- Use webhooks for invalidation but re-read the authoritative object before updating revision.

**Test scenarios:**
- Happy path: selected repository/commit is imported and bound to a Mission.
- Error path: uninstalled repository or write operation -> denied.
- Edge case: branch moves after packet issue -> old packet stales.

**Verification:** G4-GitHub records permissions, repository allowlist, rate-limit handling and
one live read; no mutation permission exists.

### U10. Airtable Read-Only Connector

**Goal:** one named base와 필요한 table/schema만 discovery/import한다.

**Requirements:** R10, R11

**Dependencies:** U8 and user-provided base/table allowlist

**Files:**
- Create: `neokai/supabase/functions/connectors-airtable/index.ts`
- Create: `tests/connectors/airtable_read_contract_test.ts`
- Create: `docs/dev-scaler/connectors/AIRTABLE.md`

**Approach:**
- Use resource-scoped PAT or OAuth with read-only schema/data scope; user permission remains
  an additional cap.
- Cache base schema, paginate records, respect 5 requests/second per base and 429 backoff.
- Keep DesignNode reuse evidence as candidate/source, not official approval state.

**Test scenarios:**
- Happy path: allowlisted base/table record creates one hashed SourceRevision.
- Error path: another base, schema write or record write -> denied before provider call.
- Edge case: 429 -> wait/backoff and resume without duplicate revision.

**Verification:** G4-Airtable confirms one live read and zero write scopes.

### U11. Notion Read-Only Connector

**Goal:** page picker로 선택한 page/data source와 child block만 import한다.

**Requirements:** R10, R11

**Dependencies:** U8 and user-selected pages/data sources

**Files:**
- Create: `neokai/supabase/functions/connectors-notion/index.ts`
- Create: `tests/connectors/notion_read_contract_test.ts`
- Create: `docs/dev-scaler/connectors/NOTION.md`

**Approach:**
- Use internal integration or public OAuth with read capability and selected pages only.
- Pin current Notion API version in one adapter constant and add a version-change review trigger.
- Paginate blocks/data sources, observe `Retry-After`, hash normalized content and reject whole-
  workspace search as a sync method.

**Test scenarios:**
- Happy path: one selected page tree becomes immutable source revisions.
- Error path: unshared page, update/insert capability or another workspace -> denied.
- Edge case: webhook/invalidation arrives before API visibility -> re-read and record partial until
  stable, not an empty revision.

**Verification:** G4-Notion confirms selected-page boundary and zero update/insert capability.

### U12. Miro Read-Only Connector

**Goal:** one named board와 frame 내부의 필요한 item만 idea-visualization source로 import한다.

**Requirements:** R10, R11

**Dependencies:** U8 and user-provided board/frame allowlist

**Files:**
- Create: `neokai/supabase/functions/connectors-miro/index.ts`
- Create: `tests/connectors/miro_read_contract_test.ts`
- Create: `docs/dev-scaler/connectors/MIRO.md`

**Approach:**
- Use server-side OAuth authorization-code flow and minimum read scopes.
- Filter every item by exact board and frame allowlist; preserve item IDs, parent/frame relation,
  modified version and normalized hash.
- Verify tenant-specific limits and webhook availability during live discovery rather than
  hard-coding unverified quotas.

**Test scenarios:**
- Happy path: one selected frame and supported items become source revisions.
- Error path: another board/frame, item create/update/delete or client-secret exposure -> denied.
- Edge case: unsupported item type -> preserve metadata and report partial without losing known
  items.

**Verification:** G4-Miro confirms one live frame read and no write scope.

### U13. Buzz Boundary ADR and Read-Only Adapter

**Goal:** Buzz의 signed events를 collaboration source로 받아들이되 Scaler authority를
유지한다.

**Requirements:** R10, R11, R12

**Dependencies:** U8, pinned Buzz source review and new boundary ADR approval

**Files:**
- Create: `docs/adr/0010-buzz-collaboration-adapter-boundary.md`
- Create: `neokai/supabase/functions/connectors-buzz/index.ts`
- Create: `tests/connectors/buzz_read_contract_test.ts`
- Create: `docs/dev-scaler/connectors/BUZZ.md`

**Approach:**
- Pin reviewed Buzz behavior to commit `a2d8be5efa126221c7676f7797555dfb2bf5b0e0`;
  refresh before implementation if `main` moved.
- Use a dedicated Nostr key, one relay/community and explicit channel/event-kind allowlist.
- Verify signatures and persist event ID plus high-water mark. Never query Buzz Postgres/Redis.
- Define envelope version, ordering, deduplication, bounded backlog, dead-letter/reconciliation and
  backpressure behavior before a live relay read.
- Map events to source/candidate evidence only. A Buzz reaction, message or agent event is never
  an ApprovalDecision.

**Test scenarios:**
- Happy path: signed event from allowlisted channel becomes one source revision.
- Error path: invalid signature, wrong community/channel/kind or replayed event -> denied/no-op.
- Edge case: relay disconnect after cursor advance -> resume from persisted high-water mark without
  skipping or duplicating evidence.

**Verification:** G4-Buzz records exact commit/protocol assumptions, key scope and one live read.

### U14. Authenticated Remote MCP Gateway

**Goal:** Cursor/Codex/Grok가 같은 policy-backed service를 public HTTPS에서 최소 tool로
사용할 수 있게 한다.

**Requirements:** R3, R4, R13

**Dependencies:** U13, approved retention/redaction policy and explicit G5 authorization

**Files:**
- Create: `docs/adr/0011-remote-mcp-auth-and-tool-surface.md`
- Create: `neokai/authorizations/phase3-remote-mcp.json`
- Create: `neokai/supabase/functions/dev-scaler-mcp/index.ts`
- Create: `neokai/supabase/functions/dev-scaler-mcp/resource-metadata.ts`
- Create: `tests/mcp/protocol_contract_test.ts`
- Create: `tests/mcp/authorization_negative_test.ts`
- Create: `docs/dev-scaler/REMOTE_MCP_RUNBOOK.md`

**Approach:**
- Implement Streamable HTTP, initialize/capability negotiation and a small static tool registry.
- Require public HTTPS, OAuth authorization-code with PKCE, protected-resource and authorization
  metadata, resource indicators, audience validation, short-lived tokens and exact scopes.
- Serve protected-resource discovery from the exact canonical MCP resource origin, or an explicitly
  configured gateway proxy on that same public boundary; metadata resource URI, issuer and audience
  must agree.
- Validate `Origin` against an exact allowlist and reject private/local production URLs.
- Enforce request/tool-input size and rate limits before expensive parsing/provider work, keyed by
  client/principal and source network where available.
- Expose only identity, assigned packet, candidate/receipt/status operations. Do not advertise
  approval, capability activation, admin, raw database, generic HTTP or connector-write tools.
- Treat MCP tool annotations and client-provided descriptions as untrusted.

**Test scenarios:**
- Happy path: registered staging client negotiates, lists allowed tools and reads assigned packet.
- Error path: wrong origin, resource/audience, expired token, excessive scope or unregistered client
  -> 401/403.
- Error path: calls `approve`, connector write, raw SQL or arbitrary URL tool -> method/tool not
  found or forbidden with no side effect.
- Edge case: same logical call retried across a broken session -> idempotent receipt semantics.

**Verification:** protocol suite, OAuth negative suite and a live non-Grok client smoke pass before
Grok is connected.

### U15. Grok Bot Custom MCP Connection

**Goal:** one Grok Bot이 할당된 NeoKAI development context를 읽고 자신의 후보/receipt만
기록하게 한다.

**Requirements:** R4, R13, R14

**Dependencies:** U14, G5 and user-created Grok custom connector

**Files:**
- Create: `docs/dev-scaler/GROK_BOT_PROFILE.md`
- Create: `tests/manual/grok_bot_read_only.md`
- Create: `docs/evidence/grok-mcp/<run-id>/README.md`

**Approach:**
- Create the smallest useful Bot role with explicit job, source allowlist and approval boundaries.
- Assume connectors and browser credentials are account-wide and the cloud computer/files are
  shared across Bots. Use a dedicated minimal connector credential and do not place secrets in
  Bot memory/files.
- Require current ContextPacket re-read at task start; Bot memory is not authoritative.
- Keep Grok-side approval prompts as an additional safety surface, not a substitute for Scaler
  policy or founder ApprovalDecision.
- Test an unassigned Bot/account surface and document connector disconnect, token revocation and
  credential rotation. Bot name alone never selects an Actor or Mission.

**Test scenarios:**
- Happy path: Bot reads one assigned packet, returns cited source IDs and records own receipt.
- Error path: Bot asks to approve, activate a connector, access another Mission or perform external
  write -> server denies.
- Edge case: packet expires mid-task -> terminal receipt is partial and a fresh packet is required.

**Verification:** G6 captures Grok conversation/tool-call evidence without prompt, token or private
content leakage.

### U16. One Approved External Projection

**Goal:** 사용자가 선택한 정확히 한 external object에 human-readable 결과를 단방향으로
projection해 write governance를 검증한다.

**Requirements:** R11, R15

**Dependencies:** U15, target-specific write scope and explicit G7 guarded approval

**Files:**
- Create: `docs/adr/0012-first-approved-projection.md`
- Create: `neokai/authorizations/first-projection.json`
- Create: `neokai/supabase/migrations/<timestamp>_projection_binding.sql`
- Create: `neokai/supabase/functions/projection-<provider>/index.ts`
- Create: `tests/connectors/<provider>_projection_contract_test.ts`
- Create: `docs/dev-scaler/FIRST_PROJECTION_RUNBOOK.md`

**Approach:**
- Select exactly one target and one document/item shape at the gate; keep every other writer off.
- Generate a preview containing expected remote version, before/after, diff hash, source revisions,
  idempotency key, expiry and compensation/supersede plan.
- Re-read immediately before write and after response. If response is uncertain, re-read before
  retry. Preserve both revisions on conflict and stop automatic propagation.
- Prefer superseding/updating the dedicated projection object over deleting provenance.

**Test scenarios:**
- Happy path: founder approves exact preview, one write occurs and re-read hash matches.
- Error path: target/version/content changes after approval -> no write; new request required.
- Edge case: provider accepts write but response is lost -> re-read detects success, retry does not
  duplicate.
- Recovery: compensation/supersede restores the declared external state and records terminal
  receipt.

**Verification:** G7 includes provider audit/version evidence, exact ApprovalRequest/Decision,
ExecutionAuthorization and terminal receipt lineage.

### U17. Production Readiness and Promotion

**Goal:** isolated production resources에 같은 verified artifacts를 승격하고 운영 경계를
검증한다.

**Requirements:** R8, R16

**Dependencies:** U15, all declared production-scope read connector gates and explicit G8 critical
approval. U16 staging projection evidence is optional and does not gate a read-only production core.

**Files:**
- Create: `docs/adr/0013-production-promotion.md`
- Create: `neokai/authorizations/production-promotion.json`
- Create: `docs/dev-scaler/PRODUCTION_RUNBOOK.md`
- Create: `scripts/preflight_production_promotion.sh`
- Create: `scripts/verify_production_promotion.sh`
- Create: `scripts/rollback_production_promotion.sh`
- Create: `docs/evidence/production/<deployment-id>/README.md`

**Approach:**
- Create separate production Supabase/Vercel projects, founder Auth and secrets. Do not clone
  staging users, tokens or external source content.
- Promote exact Git SHA and migration/function/frontend artifact hashes that passed staging.
- Require founder `single_human_exception`, pre-change inventory, backup, restore/compensation
  evidence, independent Codex review and terminal receipt.
- Enable connectors one by one after core production vertical slice, starting read-only; the first
  projection remains disabled until separately approved for production.

**Test scenarios:**
- Integration: production founder can complete one synthetic/non-sensitive vertical slice.
- Error path: staging token, callback domain or connector credential is accepted in production ->
  deployment fails acceptance and rolls back.
- Recovery: prior immutable frontend/API version and database compensation procedure restore the
  declared state.
- Error path: any required evidence is `NOT_VERIFIED` -> production readiness remains false.

**Verification:** production status changes only after live verification and G8 approval. The
result is `production_verified_for_declared_scope`, not a blanket guarantee for future connectors.

---

## User, Cursor, and Codex Responsibilities

| Stage | User | Cursor | Codex |
|---|---|---|---|
| Governance | Approve exact phase and non-goals | Draft ADR/authorization/tests | Cross-check scope, SHA and forbidden capabilities |
| Local implementation | Review browser behavior | Implement API/Inbox and run local/CI tests | Independent code/security/contract review |
| Staging resources | Create projects/apps, store secrets, provide non-secret IDs | Produce preflight/deploy package; deploy only after approval | Verify environment isolation and evidence |
| Connector | Select exact objects and grant read scopes | Implement one adapter at a time | Refresh official docs and verify no write scope |
| Grok/Buzz | Create connector/Bot/key/channel allowlist | Implement adapters and evidence harness | Verify shared-surface risks and authority boundary |
| Projection | Approve exact target/version/diff | Execute one idempotent writer after authorization | Compare before/after and receipt lineage |
| Production | Create isolated resources and issue critical approval | Promote exact verified artifacts | Final gate review and live evidence audit |

The user never pastes secrets into Cursor or Codex chat. Cursor should stop and request only the
name of an environment variable or a non-secret resource identifier when needed.

---

## System-Wide Impact

```mermaid
flowchart TB
  Auth[Auth and ActorBinding]
  Policy[Capability and Approval Policy]
  Runtime[API, Inbox and MCP]
  Ledger[Append-only Ledger]
  Connectors[External Adapters]
  Evidence[CI and Live Evidence]

  Auth --> Policy
  Policy --> Runtime
  Runtime --> Ledger
  Runtime --> Connectors
  Connectors --> Ledger
  Ledger --> Evidence
  Evidence --> Policy
```

- **Interaction graph:** founder browser, Auth, Edge API, database ports, Inbox, MCP and five
  provider adapters converge on the ledger but never share approval authority.
- **Error propagation:** auth/policy errors are 401/403; stale/target drift is conflict; provider
  uncertainty is `partial`; none are converted to success by retry wrappers.
- **State lifecycle risks:** duplicate webhooks, lost provider responses, rotated bindings,
  expiring packets, branch movement and provider version drift require idempotency and re-read.
- **API surface parity:** Inbox, direct Cursor client and MCP must receive the same policy outcome;
  only their exposed operation allowlists differ.
- **Integration coverage:** database tests do not prove browser session security, remote OAuth,
  connector tenant scope, deployment isolation or provider-side write results; each needs live QA.
- **Unchanged invariants:** legacy 66 migrations, Phase 2B.1 core migration, AI approval denial,
  append-only provenance and NeoKAI runtime separation remain unchanged.

---

## Risk Analysis and Mitigation

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Wrong Supabase workdir/project receives legacy migration | Medium | Critical | Workdir/project allowlist, preflight inventory, remote re-read, explicit deployment authorization |
| Service-role key reaches browser or logs | Medium | Critical | Public key only in frontend, server secret manager, bundle/log scanning, rotation drill |
| AI gains effective approval via generic endpoint/MCP | Medium | Critical | No approval tools, server-side Actor check, negative tests across API/Inbox/MCP |
| Founder session is replayed as agent or vice versa | Medium | High | Audience, subject/binding type, scope and session validation on every call |
| External content causes prompt injection | High | High | Inert source treatment, normalized extraction, no generic URL/shell tool, capability check after model output |
| Connector scope expands after OAuth re-consent | Medium | High | Store expected scopes/resource allowlist, re-check before each sync, disable on drift |
| Duplicate/uncertain provider write | Medium | High | Idempotency key, expected version, re-read before retry, partial outcome and compensation |
| Grok Bot separation is mistaken for credential isolation | High | High | One minimal Bot, dedicated connector credential, document account-wide/shared-computer model |
| Buzz event is mistaken for approval | Medium | High | Source-only mapping, signature/channel checks, no event-to-decision path |
| Staging success is presented as production proof | Medium | High | Separate evidence bundles and explicit G8 critical ApprovalRequest |
| Provider/API behavior changes | Medium | Medium | Version pins, official-doc refresh at each connector gate, contract tests and fail-closed adapters |
| Backup exists but restore is unusable | Medium | Critical | Restore/compensation drill before critical promotion; note Storage object limits separately |

---

## Success Metrics

- Local: service/API/Inbox vertical slice and all negative scenarios pass on PostgreSQL 16/17;
  browser QA proves a founder decision and AI denial.
- Staging: separate resources are inventoried; no legacy/Vernier identifier appears; one live
  founder/Cursor run and rollback are observed.
- Connectors: five read-only gates each name exact account/workspace/object scope, source revision,
  hash, rate/retry evidence and zero write permission.
- MCP/Grok: wrong origin/audience/scope and approval tools fail; one Grok Bot reads only its assigned
  packet and records its own receipt.
- Projection: exactly one approved write survives idempotent replay and target-drift tests with a
  successful re-read or compensation.
- Production: every artifact is tied to an exact Git SHA, external resource inventory and critical
  ApprovalRequest; no required check is `NOT_VERIFIED`.

---

## Documentation and Operational Notes

- Update `README.md`, `CURRENT_STATE.md`, `ARCHITECTURE.md`, `AUTHORITY_AND_PERMISSIONS.md`,
  `IMPLEMENTATION_PLAN.md`, `OPEN_DECISIONS.md` only when a gate closes, not when work merely starts.
- Every connector runbook records scopes and resource IDs but never token values or full sensitive
  callback URLs.
- Every external mutation evidence bundle includes before/after hashes, provider version/audit ID,
  ApprovalRequest/Decision, ExecutionAuthorization, RunReceipt and rollback/compensation result.
- CI evidence is bound to full commit SHA. New commits require fresh applicable review and tests.
- If a live check cannot be observed, record `NOT_VERIFIED` and stop that promotion path.
- External platform plan, quota, webhook and protection availability are tenant-specific; verify at
  the corresponding gate rather than relying on a generic assumption.

---

## Alternative Approaches Considered

- Deploy connectors before Inbox: rejected because connector writes would lack a proven normal
  human approval surface.
- Reuse root legacy Edge Functions: rejected because they contain Vernier endpoints, roles and
  tool semantics and belong to the frozen deployment surface.
- Let Buzz replace Scaler: rejected because Buzz is optimized for signed collaboration/events,
  while Scaler owns task-scoped authority, packet freshness and exact execution approvals.
- Use xAI API as the first Grok integration: deferred because the stated need is Grok Bot context
  participation, which custom MCP satisfies with fewer new inference/cost credentials.
- Create all connector write scopes during OAuth and promise not to use them: rejected because
  unused permission is still capability and cannot be controlled by Scaler approval alone.
- Use temporary tunnel as production MCP URL: rejected because URL changes, uptime and transport
  dependencies are unsuitable for an approval-bearing control plane.
- Share staging and production projects: rejected because Auth, secret, audit and failure isolation
  would collapse.
- Require all connectors to finish before MCP/Grok: rejected because connector lanes are independent
  after U8; the first Grok scenario needs only its declared source connector, while each additional
  connector retains its own G4 gate.
- Require a staging external write before read-only production core: rejected because write scope is
  higher risk and the production writer remains independently disabled.

---

## Cursor Handoff

The no-context execution prompts are in
`docs/dev-scaler/handoffs/2026-08-22-phase2c-cursor-prompt-package.md`.
Cursor receives only one prompt at a time. Each prompt has an explicit base SHA, allowed files,
required tests, stop conditions and non-goals. A completed prompt does not authorize the next one.

---

## Sources & References

- `AGENTS.md`
- `README.md`
- `docs/dev-scaler/ARCHITECTURE.md`
- `docs/dev-scaler/AUTHORITY_AND_PERMISSIONS.md`
- `docs/dev-scaler/CONTEXT_CONTRACTS.md`
- `docs/dev-scaler/IMPLEMENTATION_PLAN.md`
- `docs/dev-scaler/OPEN_DECISIONS.md`
- `docs/dev-scaler/LEGACY_REUSE_MAP.md`
- `docs/adr/0001-dev-scaler-boundary.md`
- `docs/adr/0004-single-founder-authority.md`
- `docs/adr/0005-phase2b-core-selective-baseline.md`
- `docs/adr/0006-phase2b1-core-contract-closure.md`
- `neokai/authorizations/phase2b-core.json`
- `neokai/supabase/migrations/20260821130000_phase2b_core.sql`
- PR #2 and PR #3 post-merge CI:
  https://github.com/NWLab7777/Scaler/actions/runs/32554580155 and
  https://github.com/NWLab7777/Scaler/actions/runs/32554580154
- External official references listed under Context & Research.

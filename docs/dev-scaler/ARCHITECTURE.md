# NeoKAI Dev Scaler 아키텍처

## 상태

- 핵심 경계: `approved`
- 구현 상태: Phase 2A legacy 격리 `implemented`; Phase 2B.1 core `implemented_locally_not_deployed`
- 외부 connector와 원격 MCP 배포: `deferred`
- 기준 ADR: [0001](../adr/0001-dev-scaler-boundary.md), [0002](../adr/0002-implementation-baseline.md), [0003](../adr/0003-ledger-and-status-model.md), [0004](../adr/0004-single-founder-authority.md), [0005](../adr/0005-phase2b-core-selective-baseline.md), [0006](../adr/0006-phase2b1-core-contract-closure.md)

## 시스템 경계

```mermaid
flowchart LR
  H[Founder] -->|review / approval| I[Web Approval Inbox]
  C[Cursor] <-->|ContextPacket / Candidate / RunReceipt| G[MCP Gateway]
  X[Grok Bot] -. future HTTPS MCP .-> G
  O[ChatGPT / Codex] -. future MCP .-> G
  I --> A[Dev Scaler API]
  G --> A
  A --> L[(Dev Scaler Ledger)]
  A --> S[(Private artifact storage)]
  A <-->|commit / issue / PR binding| GH[GitHub]
  A -. approved adapters .-> E[Notion / Miro / Airtable]
  N[NeoKAI Runtime + Student Data]:::blocked
  N -. no runtime dependency or shared credentials .- A

  classDef blocked fill:#fee,stroke:#b00,stroke-width:2px
```

Dev Scaler는 NeoKAI 제품의 control plane이 아니다. NeoKAI 제품은 Dev Scaler 장애와 무관하게 동작해야 하며 DB, Auth, secret, domain과 service account를 공유하지 않는다.

## 컴포넌트

### Ledger

새 NeoKAI Supabase/PostgreSQL 프로젝트의 기준 원장이다. 현재 단일 core migration은 Actor/ActorBinding, Mission, Source/SourceRevision, ContextPacket, RunReceipt, ApprovalRequest/ApprovalDecision과 ExecutionAuthorization만 포함한다. ConnectorBinding, ProjectionBinding과 SyncRun은 Phase 2B-Integration으로 연기됐다.

### Context Builder

Mission, Actor, full commit SHA와 승인된 SourceRevision을 입력으로 6시간 TTL의 불변 ContextPacket을 만든다. 후보는 요청 시 `candidate_context`에만 포함한다.

### Run Recorder

모든 실행의 시작·종료 receipt와 중요한 checkpoint를 append한다. 실행 완료와 산출물 승인 상태를 분리한다.

### Approval Service와 Inbox

요청의 정확한 대상/version/diff, 근거, 위험 등급과 rollback을 고정한다. 웹 Inbox가 기본 표면이며 CLI는 복구·break-glass에만 사용한다.

Capability는 `disabled | deferred | enabled` 상태를 갖는다. Inbox 승인은 이미 `enabled`인 capability의 한 요청만 허가하며 deployment, restore, connector write나 remote MCP 같은 deferred capability를 활성화하지 않는다.

### MCP Gateway

Actor binding과 packet capability를 모두 확인하는 작은 agent 표면이다. AI에게 승인·거절·공식 승격·provenance 삭제 도구를 제공하지 않는다. 도구 이름과 원격 hosting은 Phase 3 전 별도 승인한다.

### Connector Adapter

외부 API/MCP의 객체를 SourceRevision, binding과 SyncRun으로 변환한다. GitHub 이외의 Airtable, Notion, Miro와 Grok 연결은 현재 구현 범위 밖이다.

## 첫 수직 슬라이스

```mermaid
sequenceDiagram
  participant H as Founder
  participant D as Dev Scaler
  participant A as Cursor
  participant G as GitHub

  H->>D: Mission과 범위 승인
  D->>G: branch / full commit 조회
  D->>D: approved-current context 고정
  D-->>A: ContextPacket (TTL 6h)
  A->>D: RunReceipt(started)
  A->>G: 범위 내 변경과 검증
  A->>D: RunReceipt(completed)
  D-->>H: candidate/awaiting review
  H->>D: 별도 승인·거절·defer
```

## 데이터와 배포 경계

| 영역 | 기준 시스템 | 금지 |
|---|---|---|
| 코드·migration·ADR | GitHub | 외부 문서를 자동으로 코드에 덮어쓰기 |
| 상태·승인·packet·receipt | Dev Scaler Ledger | GitHub 댓글을 승인 원장으로 사용 |
| artifact bytes | Dev Scaler private Storage | token·학생 데이터 저장 |
| NeoKAI 제품·학생 데이터 | NeoKAI 제품 시스템 | Dev Scaler로 복제 |
| 외부 기획 원문 | 지정된 외부 객체 | allowlist 없는 workspace crawl |

## migration 경계

현재 root `supabase/`는 Vernier legacy 구현이다. 새 NeoKAI 프로젝트에 연결하거나 실행하지 않는다. Phase 2A에서:

1. legacy migration hash manifest를 만들었다.
2. legacy 경로를 NeoKAI 배포 discovery에서 격리했다.
3. PostgreSQL 16/17에서 legacy 66개를 seeds 없이 재생했다.

깨끗한 NeoKAI Phase 2B.1 core baseline은 단일 active migration으로 로컬
구현됐다. root legacy 66개는 계속 replay-only이며 원격 project link·배포,
Phase 2C service/API와 외부 connector는 승인되지 않았다.

## 장애 원칙

- packet stale, identity 불일치와 권한 불명은 fail closed한다.
- 외부 쓰기 응답을 잃으면 재시도 전 원격 상태를 재조회한다.
- 부분 성공은 `SyncRun`과 receipt에서 `partial`로 남긴다.
- 충돌은 자동 병합하지 않고 양쪽 revision을 보존한다.
- 테스트 통과는 배포 또는 운영 관측 증거로 승격되지 않는다.

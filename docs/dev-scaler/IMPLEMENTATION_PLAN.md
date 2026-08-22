# NeoKAI Dev Scaler 구현 계획

## 상태

- Phase 0 discovery: `completed`
- Phase 1 architecture decisions: `architecture_approved`
- Phase 2A legacy isolation: `completed`
- Phase 2B.1 core baseline: `implemented_locally_not_deployed`
- NeoKAI 배포: `not_authorized`
- runtime 구현: `not_started`
- 다음 gate: Phase 2B.1 독립 검토, PostgreSQL 16/17 replay와 schema fingerprint 확정
- Git 기준: `origin/ai-development@5a4a630043213b114be50d4153038799edaa9529`
- 통합 브랜치: `cursor/neokai-phase2b-core-6e38`

## 목표 수직 슬라이스

```text
GitHub 작업 1개
  -> Mission + 고정된 branch/full commit SHA
  -> Cursor Actor용 ContextPacket
  -> start RunReceipt
  -> 범위 내 변경과 검증
  -> completed RunReceipt
  -> candidate/awaiting_human_review
  -> founder의 별도 검토
```

외부 Airtable, Notion, Miro 쓰기와 Grok 원격 연결은 포함하지 않는다.

## 구현 원칙

1. Git ancestry는 계승하지만 Vernier DB 배포 이력은 계승하지 않는다.
2. root `supabase/` legacy migration을 새 프로젝트에 실행하지 않는다.
3. 재사용할 계약은 새 baseline DDL과 NeoKAI fixture로 다시 표현한다.
4. 상태 축, 실행 상태와 승인 상태를 분리한다.
5. AI는 승인·거절·공식 승격·provenance 삭제를 할 수 없다.
6. connector와 remote MCP는 사용자가 연기한 결정을 재개하기 전까지 구현하지 않는다.

## Phase 0 — 발견과 정정

완료 산출물:

- `DISCOVERY_REPORT.md`
- `CURRENT_STATE.md`
- `SOURCE_OF_TRUTH_MAP.md`
- `CONNECTOR_CAPABILITY_MATRIX.md`
- `OPEN_DECISIONS.md`
- `IMPLEMENTATION_PLAN.md`

초기 greenfield 판단을 정정하고 `ai-development`를 brownfield 구현 기준으로 확인했다.

## Phase 1 — 기준선과 권한 계약

산출물:

- `README.md`
- `AGENTS.md`
- `.cursor/rules/neokai-dev-scaler.mdc`
- `docs/dev-scaler/ARCHITECTURE.md`
- `docs/dev-scaler/AUTHORITY_AND_PERMISSIONS.md`
- `docs/dev-scaler/CONTEXT_CONTRACTS.md`
- `docs/dev-scaler/LEGACY_REUSE_MAP.md`
- `docs/adr/0001-dev-scaler-boundary.md`
- `docs/adr/0002-implementation-baseline.md`
- `docs/adr/0003-ledger-and-status-model.md`
- `docs/adr/0004-single-founder-authority.md`

검증:

- 문서 링크와 상태 표현
- `approved`, `deferred`, `observed`의 혼용 여부
- AI 승인 금지와 solo-founder critical 증거 규칙
- legacy migration과 새 baseline의 분리
- secret·credential·학생 데이터 노출 여부

## Phase 2A — Legacy 격리와 lineage manifest

상태: `completed`

runtime DDL 전에 수행했으며, 검증 기준은
`59dfce1d2c3fdaf95bc73f15df2d4d3a1600e32e`이다.

1. 66개 legacy migration의 경로, 순서와 SHA-256 manifest를 생성한다.
2. `ai-development@5a4a630...`의 source tree hash를 기록한다.
3. 기존 root `supabase/`, Edge Functions, seed와 ops를 legacy deployment surface로 표시한다.
4. NeoKAI migration runner가 legacy 파일을 발견하지 못하도록 경로를 분리한다.
5. 기존 Vernier project ref, endpoint, actor UUID, Notion allowlist와 seed를 금지 목록으로 만든다.
6. pinned legacy ref에서만 전체 replay하는 독립 CI lane을 유지한다.

완료 조건:

- 새 Supabase CLI 경로에서 legacy migration 수가 0이다. `validated`
- legacy hash manifest가 pinned ref와 일치한다. `validated`
- 기존 acceptance는 historical lane으로만 실행된다. `validated`
- PostgreSQL 16/17 격리 replay에서 66 migrations, seeds 0이다. `validated`

Phase 2A 완료는 Phase 2B, 원격 Supabase 연결 또는 배포를 승인하지 않는다.

## Phase 2B — 깨끗한 NeoKAI baseline

Phase 2B.1에서 구현된 core 엔터티:

- Actor와 ActorBinding
- Mission
- Source와 SourceRevision
- ContextPacket
- RunReceipt
- ApprovalRequest와 ApprovalDecision
- ExecutionAuthorization

ConnectorBinding, ProjectionBinding, SyncRun과 SyncConflict는 Phase 2B-Integration으로 연기됐다.

DDL 세부 이름은 구현 시 결정하지만 다음 계약은 고정한다.

- append-only provenance와 decision event
- deny-first grant/RLS
- Actor/client/run identity 분리
- 6시간 packet TTL과 commit/source/approval 무효화
- candidate context의 opt-in 분리
- 모든 실행의 start/end receipt
- 실행 완료와 governance 상태 분리
- idempotency key, expected version과 content hash
- `founder` 단독 approver set, quorum 1과 불변 authority snapshot hash
- 검증된 exact ActorBinding과 binding evidence lineage

제외:

- Claim/temporal graph
- 평가·session·holdout·calibration
- maintenance·repair·rollback
- canonical export/restore와 backup governance
- runtime query/proposal grant
- U02/U03/U04와 Dreaming

제외 모듈은 `LEGACY_REUSE_MAP.md`의 `deferred` 후보로 유지하고 필요 시 새 forward migration으로 추가한다.

## Phase 2C — 최소 service와 수용 테스트

제안 구현 표면:

```text
create_mission
issue_context_packet
get_context_packet
append_run_receipt
create_approval_request
record_human_decision
get_task_status
```

이는 내부 service port 후보이며 MCP 도구 이름으로 자동 확정되지 않는다.

필수 테스트:

### Baseline

- 빈 PostgreSQL/Supabase 호환 DB에 새 migration만 적용
- 승인된 schema fingerprint 재현
- legacy identifier, endpoint, seed와 고정 역할 부재

### Actor와 authority

- founder와 client Actor binding
- 같은 외부 identity의 기간 중첩 거부
- AI approve/reject 거부
- critical 사전 증거 누락 거부

### ContextPacket

- approved-current 기본값
- candidate opt-in 분리
- packet Actor 불일치 거부
- TTL, commit, source와 approval 변경 시 stale

### RunReceipt

- start/end 필수
- checkpoint 선택적
- idempotency 중복 거부
- `completed + candidate` 허용
- 검증 부족 시 `partial`

### Approval

- exact target/version/hash binding
- 승인 후 target drift 시 무효
- founder single-human exception의 증거 완전성
- AI decision 거부

### 공격·장애

- external prompt instruction을 데이터로 취급
- token·secret 저장 거부
- NeoKAI production·학생 데이터 read/query/process/import 시도 거부
- 부분 실패와 재처리 상태
- provenance update/delete 거부

## Phase 3 — 로컬 agent 표면

Phase 2 수직 슬라이스가 실제 사용 표면에서 검증된 뒤 작은 MCP adapter를 설계한다.

후보 capability:

```text
whoami
list_capabilities
refresh_context
get_context_packet
create_candidate
append_run_receipt
get_task_status
complete_task
```

`approve`, `reject`, official promotion, provenance delete와 무제한 외부 쓰기는 agent MCP에 노출하지 않는다. 기존 `scaler-mcp`를 새 endpoint로 직접 재배포하지 않는다.

## Phase 4 이후 — 연기된 연결

사용자가 연결 결정을 재개한 뒤 다음 순서로 진행한다.

1. 선택된 GitHub 작업 binding
2. Airtable DesignNode read-only reuse check
3. 지정 Notion page read-only import
4. 지정 Miro frame read-only import
5. Grok Bot용 인증된 HTTPS MCP
6. 승인 기반 단방향 projection 한 개

실시간 양방향 동기화는 echo, idempotency, conflict와 부분 실패 검증 전에는 진행하지 않는다.

## 수동 QA

1. 테스트 Mission을 GitHub branch/full commit에 연결한다.
2. Cursor Actor용 packet을 발급하고 6시간 만료를 확인한다.
3. start receipt를 기록한다.
4. 범위 내 문서 변경과 검증을 수행한다.
5. completed receipt와 candidate review 상태를 함께 기록한다.
6. commit을 바꾼 뒤 기존 packet mutation이 거절되는지 확인한다.
7. Cursor Actor의 approve가 거절되는지 확인한다.
8. founder가 웹 Inbox에서 exact request를 검토한다.

실제 사용자 표면에서 관찰하지 못한 단계는 `BLOCKED` 또는 `partial`로 기록한다.

## 중단 조건

- root legacy migration이 새 프로젝트의 active path에 남아 있음
- Vernier environment identifier 또는 credential이 bootstrap에 포함됨
- AI가 승인 event를 만들 수 있음
- packet stale 검사가 없음
- 실행 완료와 승인 완료가 한 상태로 결합됨
- critical action의 backup/rollback evidence가 없음
- NeoKAI 제품·학생 데이터와 Dev Scaler 경계가 불명확함
- legacy test 성공을 NeoKAI 배포 증거로 표시함

## 완료 정의

첫 수직 슬라이스는 다음이 모두 있어야 완료다.

- 새 baseline migration과 schema fingerprint
- legacy 격리·negative test
- ContextPacket ID/hash와 고정 commit
- start/end RunReceipt
- 변경 artifact와 검증 evidence
- stale packet, unauthorized approval와 idempotency 실패 시나리오
- 구현되고 실제 표면에서 검증된 웹 Approval Inbox
- 인간 검토 결과와 남은 질문

Approval Inbox가 `BLOCKED`이면 수직 슬라이스는 완료가 아니라 `partial`이다.

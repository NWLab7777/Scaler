# NeoKAI Dev Scaler 구현 계획

## 문서 상태

- epistemic status: `proposed`
- governance status: `candidate`
- 현재 허용 단계: `PHASE_0_DISCOVERY_ONLY`
- 구현 시작 조건: Phase 0 문서 검토와 다음 단계에 대한 명시적 인간 승인
- 구현 기준 후보: `origin/ai-development@5a4a630043213b114be50d4153038799edaa9529`

## 목표

첫 번째 검증 가능한 수직 슬라이스는 다음 한 흐름으로 제한한다.

```text
GitHub의 작업 1개
  -> Mission + 고정된 SourceRevision
  -> actor별 ContextPacket 생성·조회
  -> Cursor가 범위 내 문서 변경과 검증 수행
  -> append-only RunReceipt 기록
  -> 인간 검토
```

외부 Airtable, Notion, Miro 쓰기와 Grok 원격 연결은 포함하지 않는다.

이 흐름은 새 원장을 처음부터 만드는 계획이 아니다. `ai-development`의 Actor/Auth binding, SourceRevision, Claim, governance transition, candidate proposal과 원격 MCP를 최대한 재사용하고 Mission, ContextPacket, 통합 RunReceipt를 얇은 수직 슬라이스로 추가하는 계획이다.

## 단계와 승인 게이트

### Phase 0 — 발견과 계획

현재 단계의 산출물:

```text
docs/dev-scaler/
  DISCOVERY_REPORT.md
  CURRENT_STATE.md
  SOURCE_OF_TRUTH_MAP.md
  CONNECTOR_CAPABILITY_MATRIX.md
  OPEN_DECISIONS.md
  IMPLEMENTATION_PLAN.md
```

완료 조건:

- 저장소와 패키지 관찰에 근거가 연결되어 있다.
- `main`과 `ai-development`의 분기 및 기존 구현이 기록돼 있다.
- 기존 Scaler의 재사용·특수화·신규 구현 영역이 분리되어 있다.
- 연결 기능의 확인·미확인이 구분되어 있다.
- 외부 connector 레코드·페이지·보드·이슈 변경이 없다.
- 구현되지 않은 기능을 완료로 표시하지 않는다.

### Phase 1 — 아키텍처 결정 기록

Phase 0 검토 승인 후 문서만 변경한다.

| 파일 | 내용 |
|---|---|
| `README.md` | Vernier용 Scaler 설명을 NeoKAI Dev Scaler 정체성, 범위, 개발 상태와 문서 진입점으로 교체 |
| `AGENTS.md` | 패키지의 템플릿을 현재 저장소 결정에 맞게 적용 |
| `.cursor/rules/neokai-dev-scaler.mdc` | 상태·권한·connector 안전 규칙 설치 |
| `docs/dev-scaler/ARCHITECTURE.md` | runtime 분리, 컴포넌트, 배포 경계 |
| `docs/dev-scaler/AUTHORITY_AND_PERMISSIONS.md` | 기준 시스템, actor와 승인 정책 |
| `docs/dev-scaler/CONTEXT_CONTRACTS.md` | ContextPacket, RunReceipt, binding, approval 논리 계약 |
| `docs/dev-scaler/LEGACY_REUSE_MAP.md` | `ai-development` 엔터티·RPC·테스트와 NeoKAI 계약의 매핑 |
| `docs/adr/0001-dev-scaler-boundary.md` | 현재 저장소를 Dev Scaler 전용으로 전환하고 NeoKAI runtime과 분리하는 결정 |
| `docs/adr/0002-implementation-baseline.md` | `ai-development` 통합 방식과 불변 migration 기준점 |
| `docs/adr/0003-ledger-and-status-model.md` | 기존 원장 재사용, 두 상태 축 확장, append-only 전환 |
| `docs/adr/0004-single-founder-authority.md` | 3인 교차승인에서 단일 인간+에이전트 권한 모델로 전환 |

검증:

- 문서 내부 링크와 Mermaid/JSON 예시 확인
- `UNKNOWN`과 `deferred` 값이 임의 확정되지 않았는지 확인
- AI 승인 금지와 외부 쓰기 사전 승인 규칙이 모든 문서에서 일치하는지 확인
- 기존 적용 migration을 수정하지 않고 forward migration만 허용하는지 확인
- historical evidence를 현재 배포 사실 또는 NeoKAI 승인으로 승격하지 않는지 확인

중단 조건:

- 인간 승인 표면과 actor identity 경계를 문서로 설명할 수 없음
- NeoKAI 제품 runtime과의 저장소·DB·배포 분리가 불명확함
- `ai-development` 통합 방식과 기존 production 분리 전략이 미결정
- Airtable을 원장 또는 제품 DB로 오해하는 구조

## 기존 Scaler 재사용 계획

### 1. 기준점 보존

- `ai-development@5a4a630...`을 재사용 분석 기준으로 고정한다.
- 적용 이력이 있는 기존 migration 파일은 수정·retimestamp·삭제하지 않는다.
- `docs/evidence/*`와 Vernier 운영 문서는 historical evidence로 보존한다.
- 최종 기준 브랜치 채택 전에는 merge, cherry-pick, rebase 또는 기존 production 배포를 수행하지 않는다.

### 2. 그대로 재사용할 계약

| 자산 | 기존 경로 | 재사용 방식 |
|---|---|---|
| SourceRevision과 content hash | AC01 migration, `source_revisions`, `artifact_objects` | 기존 ID·hash·append-only 계약 유지 |
| Actor/Auth binding | authenticated identity migrations | 고정 Vernier actor를 제거한 새 bootstrap과 scope 추가 |
| Claim revision·approved-current | AC04/audit migrations와 views | 목표 상태 enum과 NeoKAI source type을 forward migration으로 확장 |
| Governance transition·votes | AC02와 production approval migrations | 공통 전환 증거를 유지하고 1인 운영 policy를 별도화 |
| Candidate proposal | runtime proposal migrations와 MCP | exact-hash, owner consent, official 변경 없음 규칙 유지 |
| Query execution·evidence | runtime API와 evidence lineage | RunReceipt가 참조할 기존 evidence로 사용 |
| Contract/acceptance harness | `scripts/check_*`, `scripts/test_*`, `tests/*.sql` | NeoKAI 전용 checker와 acceptance runner 추가 |

### 3. adapter 또는 일반화

| 기존 구조 | 문제 | 계획 |
|---|---|---|
| CEO/CTO/Security Lead 승인 | 3인 조직·고정 UUID 전제 | 인간 창업자 1명, AI agent deny, break-glass/recovery policy를 ADR로 분리 |
| domain별 request/grant | query, proposal, U02 등에 분산 | 공통 ApprovalRequest envelope를 추가하거나 명시적 mapping layer 제공 |
| 실행 evidence 분산 | query, ingestion, evaluation, dreaming마다 다름 | 기존 row를 참조하는 통합 RunReceipt 추가 |
| Notion 중심 Source | GitHub/Miro/Airtable binding 부족 | 범용 ConnectorBinding을 추가하고 기존 Notion source를 매핑 |
| 내부 projection | 외부 sync hash·generation 부족 | ProjectionBinding·SyncRun과 echo/conflict 필드 추가 |
| 기존 MCP 15도구 | Vernier workflow·대표 역할 중심 | 기존 RPC를 port로 감싸고 NeoKAI용 작은 MCP 표면을 별도 제공 |

### 4. 신규 구현

- `Mission`
- `ContextPacket`
- 통합 `RunReceipt`
- `ConnectorBinding`
- `ProjectionBinding`
- `SyncRun` / `SyncConflict`
- Airtable `DesignNode` adapter
- 필요가 실제 수직 슬라이스에서 확인될 때 `Hypothesis`, `Experiment`, `Skill`

### 5. archive·격리

삭제하지 않고 historical namespace 또는 문서 archive 대상으로 분류한다.

- U02/U03/U04 Vernier 운영 폐쇄 절차
- Dreaming production/shadow 정책
- Vernier Notion root·allowlist
- `com.vernier.scaler.*` launchd와 Mac Studio 운영팩
- 기존 Supabase project ref, Vercel endpoint, publishable key와 actor UUID
- acceptance fixture의 가상 CEO/CTO 판단 데이터

archive는 코드와 증거를 보존하되 NeoKAI runtime에서 import·seed·deploy되지 않게 하는 뜻이다.

### Phase 2 — 핵심 원장 수직 슬라이스

DS-D004와 구현 기준 ADR이 승인된 후에만 시작한다. 아래 파일은 기존 Supabase 스택을 유지할 경우의 구체적 계획이며, 스택 변경 시 동등 경로로 다시 승인한다.

| 제안 파일 | 책임 |
|---|---|
| `supabase/migrations/<timestamp>_dev_scaler_status_extensions.sql` | `proposed`, `validated`, `retracted` 도입과 기존 row 호환 |
| `supabase/migrations/<timestamp>_dev_scaler_missions_context_packets.sql` | Mission, packet hash, audience, commit, source revisions, TTL |
| `supabase/migrations/<timestamp>_dev_scaler_run_receipts.sql` | 통합 receipt, 상태, artifact/evidence refs와 idempotency |
| `supabase/migrations/<timestamp>_dev_scaler_connector_bindings.sql` | origin ID, import/export hash, generation과 conflict |
| `supabase/seed_dev_scaler_acceptance.sql` | production bootstrap과 분리된 NeoKAI fixture |
| `supabase/functions/dev-scaler-mcp/index.ts` | 기존 Vernier MCP와 자격증명을 공유하지 않는 NeoKAI MCP adapter |
| `tests/dev_scaler_context_packet_acceptance.sql` | approved-current, candidate 분리, stale packet |
| `tests/dev_scaler_run_receipt_acceptance.sql` | append-only, idempotency, completion contract |
| `tests/dev_scaler_authority_acceptance.sql` | AI approve/reject 거부와 인간 actor 검증 |
| `scripts/check_dev_scaler_contract.py` | migration/RPC/MCP 정적 계약 |
| `scripts/test_dev_scaler.sh` | 격리 PostgreSQL 수직 슬라이스 runner |

새 migration 이름의 timestamp는 구현 시 생성하며 여기서 임의 확정하지 않는다. 기존 `supabase/migrations/2026*.sql`은 수정하지 않는다.

최소 구현 엔터티:

- 기존 `Actor` 재사용
- `Mission`
- 기존 `Source`, `SourceRevision`, `Claim` 재사용
- `ContextPacket`
- `RunReceipt`
- 기존 Approval request/grant mapping
- 최소 `ConnectorBinding`

`Decision`, `Artifact`, `Review`는 기존 분산 구조를 먼저 매핑하고 새 테이블을 자동 추가하지 않는다. 나머지 엔터티도 실제 수직 슬라이스에서 필요할 때만 추가한다.

필수 변경 명령 계약:

```text
actor
mission_id
source_refs
idempotency_key
expected_version
reason
```

필수 안전 동작:

- 기본 context 검색은 `approved + current`만 포함
- candidate는 별도 구역에 명시
- packet 만료, branch/commit 또는 승인 상태 변경 시 refresh 요구
- AI actor의 approve/reject 거부
- receipt와 candidate의 중복 요청 멱등 처리
- 물리 삭제 대신 retract/supersede/tombstone
- completion contract 미충족 시 `partial` 또는 `awaiting_approval`

### Phase 3 — 조합 가능한 MCP 표면

Phase 2 서비스가 로컬 표면에서 검증된 뒤 기존 `scaler-mcp`를 직접 재브랜드하지 않고 NeoKAI adapter에서 다음 작은 MCP 도구로 노출한다.

```text
whoami
list_capabilities
refresh_context
get_context_packet
search_approved_context
preserve_source_revision
create_candidate
update_candidate
retract_candidate
append_run_receipt
get_task_status
complete_task
```

approve, reject, 공식 삭제와 무제한 외부 쓰기 도구는 agent MCP에 노출하지 않는다.

기존 MCP의 query/proposal grant와 exact-hash consent는 내부 port로 재사용할 수 있다. U02 policy와 Vernier 대표 전용 도구는 NeoKAI agent 표면에 노출하지 않는다.

### Phase 4 이후 — 연기된 connector

DS-D003과 DS-D005가 재개된 후 순서대로 진행한다.

1. Airtable DesignNode read-only reuse check
2. 지정 Notion page read-only import
3. 지정 Miro frame read-only import/visualization
4. Grok Bot용 인증된 공개 HTTPS MCP
5. 승인 기반 단방향 projection 한 개

실시간 양방향 동기화는 idempotency, echo, conflict와 부분 실패 검증 전에는 검토하지 않는다.

## 자동 테스트 계획

### Domain

- 인식 상태와 거버넌스 상태가 독립적으로 저장된다.
- 기존 enum row와 새 상태가 호환된다.
- 허용되지 않은 상태 전환이 거절된다.
- AI actor는 `approved` 또는 `rejected`를 만들 수 없다.
- retract/supersede 후 이전 provenance가 남는다.

### ContextPacket

- actor와 mission에 필요한 최소 context만 포함한다.
- approved-current와 candidate가 섞이지 않는다.
- full commit SHA와 source revision이 고정된다.
- 만료·commit·approval 변경이 refresh를 요구한다.
- packet audience와 호출 actor 불일치가 거절된다.

### RunReceipt

- receipt는 append-only다.
- 같은 idempotency key는 중복 receipt를 만들지 않는다.
- 검증 증거가 부족하면 `completed`가 거절된다.
- 부분 실패와 외부 변경 상태가 보존된다.

### 공격·장애

- 외부 문서의 프롬프트 지시문을 데이터로 취급하고 실행하지 않는다.
- credential과 민감 원문이 로그·도구 결과에 나오지 않는다.
- Vernier project ref·actor UUID·Notion allowlist가 NeoKAI bootstrap에 포함되지 않는다.
- acceptance fixture가 production seed 경로에 포함되지 않는다.
- OAuth 만료는 `auth_required`와 변경 0건으로 종료한다.
- version mismatch와 반복 webhook이 자동 덮어쓰기·중복 생성을 일으키지 않는다.

## 최소 수동 QA

1. 테스트용 GitHub 작업 또는 로컬 fixture를 Mission에 연결한다.
2. 현재 branch와 full commit SHA로 Cursor actor의 ContextPacket을 발급한다.
3. Cursor가 packet의 범위·금지 동작을 확인한다.
4. 허용된 문서 변경 한 건을 수행하고 저장소 검증 명령을 실행한다.
5. packet hash, artifact commit, 검증, 실패와 다음 상태가 포함된 RunReceipt를 append한다.
6. 인간이 receipt와 변경을 검토한다.
7. branch HEAD를 변경한 뒤 오래된 packet으로 변경을 시도해 refresh 요구를 확인한다.
8. Cursor actor의 승인 시도가 거절되는지 확인한다.

실제 사용자 표면에서 관찰하지 못한 단계는 `BLOCKED` 또는 `partial`로 기록한다.

## 중단과 롤백

- Phase 1: 문서 커밋을 revert해 이전 문서 상태로 돌아갈 수 있다.
- 기준 브랜치 통합: `ai-development@5a4a630...`을 보존하고 merge 전후 tree를 검증한다.
- Phase 2: feature flag 또는 로컬 전용 구성으로 외부 접근을 차단한다.
- migration: 기존 적용 migration은 수정하지 않고 forward migration과 보상 migration을 검토한다.
- connector: 기본 비활성화하고 connector별 credential과 scope를 독립적으로 폐기할 수 있어야 한다.
- projection: 물리 삭제보다 superseding projection 또는 archive를 사용한다.
- 부분 실패: 성공으로 표시하지 않고 재처리 가능한 `SyncRun`/receipt 상태를 남긴다.

## 완료 정의

테스트 통과만으로 완료하지 않는다. 다음이 모두 있어야 첫 수직 슬라이스를 완료로 기록한다.

- 변경 산출물과 commit
- ContextPacket ID/hash와 고정된 commit
- 실제 로컬 CLI/API/MCP 표면의 조회 결과
- RunReceipt와 검증 증거
- 권한 없는 승인·stale packet·중복 요청 실패 시나리오
- 인간 검토 결과
- 미완료와 남은 질문

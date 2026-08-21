# NeoKAI Dev Scaler 구현 계획

## 문서 상태

- epistemic status: `proposed`
- governance status: `candidate`
- 현재 허용 단계: `PHASE_0_DISCOVERY_ONLY`
- 구현 시작 조건: Phase 0 문서 검토와 다음 단계에 대한 명시적 인간 승인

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
- 기존 Scaler 재사용 가능성과 불가능성이 분리되어 있다.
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
| `docs/adr/0001-dev-scaler-boundary.md` | 현재 저장소를 Dev Scaler 전용으로 전환하고 NeoKAI runtime과 분리하는 결정 |
| `docs/adr/0002-ledger-and-status-model.md` | 원장 책임, 두 상태 축, append-only 전환 |

검증:

- 문서 내부 링크와 Mermaid/JSON 예시 확인
- `UNKNOWN`과 `deferred` 값이 임의 확정되지 않았는지 확인
- AI 승인 금지와 외부 쓰기 사전 승인 규칙이 모든 문서에서 일치하는지 확인

중단 조건:

- 인간 승인 표면과 actor identity 경계를 문서로 설명할 수 없음
- NeoKAI 제품 runtime과의 저장소·DB·배포 분리가 불명확함
- Airtable을 원장 또는 제품 DB로 오해하는 구조

### Phase 2 — 핵심 원장 수직 슬라이스

DS-D004 구현 스택과 Phase 1 ADR이 승인된 후에만 시작한다.

스택이 미결정이므로 아래 `<service-root>`와 확장자는 논리 경로다. 실제 파일명은 승인된 언어·프레임워크 규약으로 치환하고 ADR에 기록한다.

| 논리 경로 | 책임 |
|---|---|
| `<service-root>/domain/actor` | 인간·에이전트·서비스 actor와 capability |
| `<service-root>/domain/mission` | 목표, 범위, 성공 조건 |
| `<service-root>/domain/source_revision` | 외부 source의 불변 revision과 content hash |
| `<service-root>/domain/context_packet` | commit·revision·actor·TTL에 고정된 최소 맥락 |
| `<service-root>/domain/run_receipt` | started/checkpoint/completed/partial/failed append |
| `<service-root>/domain/governance` | epistemic/governance 상태와 허용 전환 |
| `<service-root>/application/create_context_packet` | approved-current 기본 packet 생성 |
| `<service-root>/application/append_run_receipt` | receipt 검증, idempotency와 append |
| `<service-root>/application/refresh_context` | expiry, commit과 approval 변경 처리 |
| `<service-root>/ports/ledger_repository` | 저장소 독립적인 원장 인터페이스 |
| `<service-root>/adapters/ledger/<selected-db>` | 승인된 DB 구현과 migration |
| `<service-root>/adapters/github/read_only` | repository, branch, full commit SHA 최소 조회 |
| `<service-root>/interfaces/local` | 수동 QA용 최소 CLI/API 표면 |
| `<test-root>/domain` | 상태 전환, TTL, 권한 단위 테스트 |
| `<test-root>/integration` | 원장·GitHub read adapter 통합 테스트 |
| `<test-root>/security` | 권한 없는 승인, injection, stale packet 테스트 |

최소 구현 엔터티:

- `Actor`
- `Mission`
- `Source`
- `SourceRevision`
- `Decision`
- `Artifact`
- `ContextPacket`
- `RunReceipt`
- `ApprovalRequest`

나머지 엔터티는 수직 슬라이스에서 실제로 필요할 때 추가한다. 업로드 패키지의 전체 목록을 한 번에 구현하지 않는다.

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

Phase 2 서비스가 로컬 표면에서 검증된 뒤 같은 application service를 다음 작은 MCP 도구로 노출한다.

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
- Phase 2: feature flag 또는 로컬 전용 구성으로 외부 접근을 차단한다.
- migration: forward migration과 별도 rollback 또는 보상 migration을 사전에 검토한다.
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

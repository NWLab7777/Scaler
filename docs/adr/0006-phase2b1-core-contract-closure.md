# ADR-0006: Phase 2B.1 Core contract closure

- Status: approved
- Date: 2026-08-21
- Successor scope: ADR-0005의 저장 계약 보완
- Authorization record: `neokai/authorizations/phase2b-core.json`

## Context

ADR-0005의 단일 baseline migration은 core entity 경계를 만들었지만,
ContextPacket의 저장 hash가 현재 authoritative state와 달라졌는지 다시
검증하는 계약, approved/candidate revision의 물리적 분리, Mission·Source
상태 이력, 구조화된 RunReceipt 증거를 더 명시해야 했다.

## Decision

active migration은 추가하지 않고 기존 Phase 2B-Core migration 하나를
배포 전 successor digest로 다시 고정한다.

- ContextPacket은 mission에 속한 현재 Source head와 최신 approval state를
  서버에서 계산한다. 저장 hash와 현재 hash가 다르면 과거 hash를 다시
  제출해도 사용할 수 없다.
- approved revision ID와 candidate revision ID 및 각 state hash를 별도
  column으로 저장한다. candidate context는 명시적 opt-in이 필요하다.
- SourceRevision은 생성 Actor를 기록하며 successor가 추가되면 이전 packet은
  stale이 된다.
- Mission과 Source의 identity 및 초기 status column은 같은 row에서 바꿀 수
  없다. 상태 전이는 append-only `mission_state_events`와
  `source_state_events`로 기록한다. 두 event table은 core entity의 상태 이력
  보조 계약이며 Phase 2B-Integration entity가 아니다.
- RunReceipt는 actions, artifacts, verification, external changes, failures,
  next state와 authority context를 구조화해 저장한다. start, checkpoint,
  terminal receipt는 동일한 run binding을 유지한다.
- ApprovalDecision이 authoritative approval state를 바꾸면 기존 packet은
  stale이 된다. 실행 권한은 해당 decision을 포함해 재발급된 현재 packet에
  결합할 수 있다.
- approved ActorBinding은 verifier Actor ID, verification evidence SHA-256과
  method를 보존한다. ApprovalDecision은 submitted binding ID를 exact match로
  검증하며 다른 최신 binding으로 바꾸지 않는다.
- solo bootstrap request는 approved founder ID 하나, quorum 1, 실행 전 독립
  검토 false, 위험별 review timing과 exception 요구를 결정적 authority snapshot
  hash로 고정한다. 같은 lineage가 authorization과 receipt에 이어져야 한다.

## Consequences

- Phase 2B active migration 수는 계속 1개다.
- root `supabase/`와 66개 Vernier legacy migration은 입력 또는 변경 대상이
  아니다.
- 실제 Supabase, 외부 DB, connector, MCP, Buzz 또는 Grok 연결은 포함하지
  않는다.
- Phase 2C 서비스 API와 권한 port는 별도 승인 전까지 구현하지 않는다.
- ADR-0005와 이 ADR은 ADR-0004를 폐기하지 않으며 founder authority와 critical
  evidence 규칙을 더 엄격한 저장 계약으로 닫는다.

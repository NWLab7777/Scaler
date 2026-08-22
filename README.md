# NeoKAI Dev Scaler

NeoKAI Dev Scaler는 한 명의 창업자와 AI agent 팀이 개발 맥락, 출처, 승인과 실행 증거를 공유하기 위한 내부 control plane입니다. NeoKAI 제품 runtime이 아니며 학생 데이터나 제품 운영 데이터에 접근하지 않습니다.

## 현재 상태

- Phase 0 discovery: 완료
- Phase 1 architecture/ADR: `architecture_approved`
- Phase 2A legacy 격리: `completed`
- Phase 2B.1 core baseline: `implemented_locally_not_deployed`
- NeoKAI 배포: `not_authorized`
- NeoKAI core schema: 로컬 구현, 미배포; service runtime: 미구현
- 외부 Airtable·Notion·Miro connector 및 Grok 원격 MCP: 연기
- 기존 Vernier 환경: 동결, NeoKAI용 재사용 금지

이 브랜치는 `ai-development@5a4a630...`을 Git 조상으로 사용해 기존 Scaler의 코드와 이력을 보존합니다. 그러나 root `supabase/`, 기존 Edge Functions, seed와 운영 문서는 아직 **Vernier legacy 구현**입니다. 새 NeoKAI Supabase 프로젝트에 연결하거나 migration을 실행하지 마세요.

## 확정된 방향

- 새 NeoKAI Supabase/PostgreSQL 환경을 별도로 만든다.
- legacy migration은 불변 evidence로 보존하고 active migration path에서 격리한다.
- 검토된 계약만 새 selective baseline으로 다시 구현한다.
- 첫 core baseline은 Actor/ActorBinding, Mission, Source/SourceRevision, ContextPacket, RunReceipt, ApprovalRequest/ApprovalDecision과 ExecutionAuthorization으로 제한한다.
- ConnectorBinding, ProjectionBinding, SyncRun/SyncConflict는 Phase 2B-Integration으로 연기하며 현재 migration에 포함하지 않는다.
- 평가·holdout·복구·Dreaming 등 넓은 governance 기능은 `deferred` 확장 후보로 남긴다.
- 내부 Actor ID가 기준이며 Supabase, GitHub와 agent identity는 교체 가능한 binding이다.
- AI는 승인·거절·공식 승격·provenance 삭제를 수행할 수 없다.
- 실행 완료와 산출물 승인 상태를 분리한다.

## 문서 시작점

- [발견 보고서](docs/dev-scaler/DISCOVERY_REPORT.md)
- [현재 상태](docs/dev-scaler/CURRENT_STATE.md)
- [아키텍처](docs/dev-scaler/ARCHITECTURE.md)
- [권한 계약](docs/dev-scaler/AUTHORITY_AND_PERMISSIONS.md)
- [Context와 데이터 계약](docs/dev-scaler/CONTEXT_CONTRACTS.md)
- [Legacy 재사용 지도](docs/dev-scaler/LEGACY_REUSE_MAP.md)
- [구현 계획](docs/dev-scaler/IMPLEMENTATION_PLAN.md)
- [결정 목록](docs/dev-scaler/OPEN_DECISIONS.md)
- [ADR 목록](docs/adr/)

## Phase 2 다음 승인 gate

Phase 2A legacy 격리와 lineage manifest는 완료됐습니다. 다음 단계는 서로
독립적으로 승인해야 합니다.

1. Phase 2B.1 core baseline의 독립 검토와 schema fingerprint 확정
2. 새 Supabase 프로젝트 생성·연결 시점
3. 외부 connector와 remote MCP를 계속 제외한다는 경계

## NeoKAI 배포 승인 gate

Phase 2를 수행하더라도 다음 결과가 검토되기 전에는 배포할 수 없습니다.

1. legacy migration SHA-256 lineage manifest
2. legacy migration의 NeoKAI 배포 경로 격리
3. 깨끗한 baseline DDL과 schema fingerprint
4. legacy replay와 NeoKAI bootstrap의 독립 테스트 lane
5. Vernier identifier·endpoint·seed가 없다는 negative test

기존 Scaler의 과거 acceptance 또는 deployment evidence는 NeoKAI 구현·배포·운영 완료를 의미하지 않습니다.

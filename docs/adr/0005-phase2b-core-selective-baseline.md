# ADR-0005: Phase 2B-Core selective baseline

- Status: approved
- Date: 2026-08-21
- Successor scope: ADR-0002의 첫 baseline 구현 순서
- Authorization record: `neokai/authorizations/phase2b-core.json`

## Context

ADR-0002는 NeoKAI Dev Scaler가 Vernier schema를 복제하지 않고 선택적
baseline을 만든다고 결정했다. 그 문서의 최초 baseline 목록은 core ledger와
외부 integration 상태를 함께 열거했지만, 둘을 같은 migration과 승인 단위로
구현해야 한다는 뜻은 아니었다.

Phase 2A는 root `supabase/`와 66개 migration을 Vernier legacy로 동결하고
`neokai/supabase/migrations/`를 별도 active 경로로 만들었다. Phase 2B의
첫 migration은 이 경계를 유지한 채 빈 PostgreSQL/Supabase 호환 DB에
독립적으로 적용되어야 한다.

## Decision

Phase 2B를 다음 두 승인 단위로 분리한다.

### Phase 2B-Core

이번 승인으로 정확히 하나의 migration에 다음 계약만 구현한다.

1. Actor
2. ActorBinding
3. Mission
4. Source
5. SourceRevision
6. ContextPacket
7. RunReceipt
8. ApprovalRequest
9. ApprovalDecision
10. 최소 ExecutionAuthorization

ExecutionAuthorization은 ADR-0004의 승인 후 실행 경계를 물리적으로
표현하는 최소 append-only 계약이다. HTTP API나 실행기는 포함하지 않는다.

### Phase 2B-Integration

다음 항목은 별도의 미래 승인으로 연기한다.

- ConnectorBinding
- ProjectionBinding
- SyncRun
- SyncConflict
- 외부 connector 인증, 동기화, projection 및 conflict 처리

Phase 2B-Core migration에 위 항목의 빈 placeholder table도 만들지 않는다.

## Physical baseline

- active schema: `neokai`
- active migration root: `neokai/supabase/migrations/`
- authorized migration count: 1
- legacy migration input: 0
- seed input: 0
- remote project link: false
- deployment: false

Phase 2A의 `neokai/orchestrator-paths.json`은 역사적 격리 계약으로 유지한다.
successor authorization은 이를 수정하지 않고 승인된 migration 경로와
SHA-256을 별도 Git record로 고정한다.

## Core invariants

- 내부 Actor ID와 외부 identity hash binding을 분리한다.
- Actor kind는 human, AI agent, service를 구분한다.
- 같은 provider와 외부 identity hash의 유효 기간 중첩을 거부한다.
- epistemic status와 governance status는 독립된 enum과 column이다.
- SourceRevision, ContextPacket, RunReceipt, ApprovalRequest,
  ApprovalDecision, ExecutionAuthorization은 append-only다.
- mutable aggregate의 물리 삭제를 거부하고 successor 및
  superseded/retracted 상태를 사용한다.
- ContextPacket 기본 TTL은 6시간이며 commit, source revision state,
  approval state, candidate opt-in 및 canonical hash를 고정한다.
- ContextPacket은 권한이 아니다. 실행 권한은 승인 decision과 현재 target
  version을 다시 검증한 ExecutionAuthorization으로만 표현한다.
- terminal RunReceipt는 start receipt 뒤에만 생성할 수 있다.
- run completion과 산출물 governance status는 별도 column이다.
- ApprovalDecision은 human Actor만 만들 수 있다.
- disabled/deferred capability는 승인 또는 실행 권한을 만들 수 없다.
- solo_bootstrap의 critical 승인은 `single_human_exception` 증거를 요구한다.
- `founder`만 sole solo-bootstrap approver이며 submitted exact approved binding과 verification provenance를 검증한다.
- request authority snapshot의 founder set, quorum, independent-review, timing, exception과 hash를 decision, authorization, receipt까지 보존한다.

## Access boundary

모든 core table은 RLS를 enable한다. 일반 owner에서도 security-definer
검증 함수가 동작하도록 `FORCE ROW LEVEL SECURITY`는 사용하지 않는다.
public에는 schema, table, function 실행 권한을 부여하지 않는다.
anon, authenticated, service 역할을
migration에서 만들거나 광범위하게 우회시키지 않는다. Phase 2C가 승인되면
필요한 security-definer port를 별도 검토한다.

## Consequences

- NeoKAI baseline은 root legacy migration 없이 재생할 수 있다.
- Integration entity가 필요해지면 새 ADR, successor authorization 및
  추가 migration 승인이 필요하다.
- 이번 baseline은 실제 Supabase project 연결이나 배포 준비 완료를
의미하지 않는다.
- ADR-0004가 normative authority policy다. 이 ADR은 그 정책을 Phase 2B-Core
  물리 범위에 적용하며 ADR-0004를 폐기하지 않는다.

# NeoKAI Dev Scaler 논리 계약

## 상태

- governance status: `approved`
- 구현 상태: Phase 2B.1 core `implemented_locally_not_deployed`; integration `deferred`
- schema version: `phase2b-core-v1`
- 기준 ADR: [0002](../adr/0002-implementation-baseline.md), [0003](../adr/0003-ledger-and-status-model.md), [0004](../adr/0004-single-founder-authority.md), [0005](../adr/0005-phase2b-core-selective-baseline.md), [0006](../adr/0006-phase2b1-core-contract-closure.md)

이 문서는 Phase 2B.1 core migration의 저장 계약과 이후 연기된 integration 계약을 함께 설명한다.

## 상태

```text
epistemic_status:
  unknown | observed | inferred | proposed | validated | disputed

governance_status:
  candidate | proposed | approved | rejected | deferred | superseded | retracted
```

두 축은 독립적이다. 실행 상태도 별도다.

```text
run_status:
  started | checkpoint | completed | partial | failed | cancelled
```

## 첫 baseline 엔터티

| 엔터티 | 책임 |
|---|---|
| Actor / ActorBinding | 내부 주체와 교체 가능한 외부 identity |
| Mission | 목표, 성공 조건, 범위와 금지 경계 |
| Source / SourceRevision | 외부 또는 Git 원천과 불변 개정판 |
| ContextPacket | Actor와 작업별 최소 context snapshot |
| RunReceipt | 한 실행의 시작·checkpoint·종료 증거 |
| ApprovalRequest / ApprovalDecision | exact target/version에 대한 인간 판단 |
| ConnectorBinding | `deferred` Phase 2B-Integration 외부 객체 연결 |
| ProjectionBinding | `deferred` Phase 2B-Integration 외부 표현 |
| SyncRun / SyncConflict | `deferred` Phase 2B-Integration 동기화 결과 |

`Claim`, 평가·holdout·calibration, graph evolution, restore governance와 Dreaming은 `deferred`다.

## Actor

```json
{
  "actor_id": "actor_internal_id",
  "actor_key": "agent_cursor",
  "kind": "agent",
  "display_name": "Cursor",
  "sponsor_actor_id": "founder_actor_id",
  "status": "active"
}
```

외부 identity는 Actor row에 직접 넣지 않고 유효 기간과 검증 증거를 가진 binding으로 연결한다.

approved ActorBinding은 verifier Actor ID, verification evidence SHA-256과
verification method를 고정한다. founder는 solo bootstrap에서 evidence를 가진
self-verification을 사용할 수 있고, 다른 binding은 approved founder verifier가
필요하다.

## Mission

```json
{
  "mission_id": "mission_id",
  "objective": "관찰 가능한 한 문장 목표",
  "success_conditions": ["검증 가능한 조건"],
  "in_scope_paths": ["docs/dev-scaler"],
  "out_of_scope": ["NeoKAI runtime", "student data"],
  "repo_url": "https://github.com/NWLab7777/Scaler",
  "branch": "feature-branch",
  "governance_status": "approved"
}
```

## ContextPacket

```json
{
  "schema_version": "0.1",
  "packet_id": "packet_id",
  "packet_hash": "sha256:...",
  "mission_id": "mission_id",
  "issued_for_actor_id": "actor_id_cursor_uuid",
  "issued_at": "2026-08-21T00:00:00Z",
  "expires_at": "2026-08-21T06:00:00Z",
  "repo": {
    "url": "https://github.com/NWLab7777/Scaler",
    "branch": "cursor/example",
    "commit": "FULL_COMMIT_SHA"
  },
  "source_revision_ids": ["source_revision_id"],
  "approved_context": [],
  "candidate_context": [],
  "capabilities": {
    "activation_status": "enabled",
    "allowed_actions": ["read_repo", "edit_in_scope", "run_tests"],
    "forbidden_actions": ["approve", "external_write", "read_student_data"]
  },
  "completion_contract": {
    "required_artifacts": [],
    "required_verification": [],
    "receipt_required": true
  }
}
```

규칙:

- 기본 TTL은 6시간이다.
- full commit SHA, 포함 source revision 또는 승인 상태가 바뀌면 즉시 stale이다.
- `candidate_context`는 요청하지 않으면 비어 있어야 한다.
- 후보 항목에는 출처와 두 상태 축을 모두 표시한다.
- packet은 권한을 확대하지 않는다.
- capability의 `activation_status`는 `disabled | deferred | enabled` 중 하나다. 인간 승인도 `disabled` 또는 `deferred` capability를 활성화하지 않는다.

## RunReceipt

```json
{
  "schema_version": "0.1",
  "receipt_id": "receipt_id",
  "run_id": "run_id",
  "idempotency_key": "client-generated-key",
  "event": "completed",
  "actor_id": "actor_id_cursor_uuid",
  "mission_id": "mission_id",
  "packet_id": "packet_id",
  "packet_hash": "sha256:...",
  "recorded_at": "2026-08-21T00:20:00Z",
  "actions": [],
  "artifacts": [],
  "verification": [],
  "external_changes": [],
  "failures": [],
  "execution_status": "completed",
  "output_governance_status": "candidate",
  "next_state": "awaiting_human_review",
  "authority_context": {
    "mode": "solo_bootstrap",
    "policy_version": "authority_policy_version",
    "independent_review": false,
    "review_timing": "none",
    "single_human_exception_event_id": null
  }
}
```

모든 실행은 `started`와 종료 event를 남긴다. 중요한 중간 단계에만 `checkpoint`를 추가한다. `completed`는 실행 계약의 충족만 뜻하며 산출물 승인과 무관하다.

## ApprovalRequest

```json
{
  "request_id": "approval_request_id",
  "request_version": 1,
  "risk_tier": "guarded",
  "capability": "repository_write",
  "capability_activation_status": "enabled",
  "requested_by_actor_id": "actor_id_cursor_uuid",
  "human_approver_actor_ids": ["actor_id_founder_uuid"],
  "authority": {
    "mode": "solo_bootstrap",
    "policy_version": "authority_policy_version",
    "required_quorum": 1,
    "independent_review_required_before_execution": false,
    "review_timing": "none",
    "single_human_exception_required": false
  },
  "authority_snapshot_hash": "sha256:...",
  "target": {
    "system": "github",
    "object_id": "file-or-pr",
    "expected_version": "FULL_COMMIT_SHA"
  },
  "before_summary": {},
  "after_summary": {},
  "diff_hash": "sha256:...",
  "source_revision_ids": [],
  "rollback_plan": "revert or supersede procedure",
  "precondition_evidence_refs": [],
  "expires_at": "2026-08-21T01:00:00Z",
  "status": "pending"
}
```

승인·거절·defer는 별도 `ApprovalDecision` event다. AI Actor가 decision을 만들 수 없다. critical 요청은 ADR-0004의 사전 증거가 모두 있어야 한다.

critical 요청은 `authority.mode`, 정책 version, 실행 전 quorum, `single_human_exception` event와 독립 검토의 유무·시점을 불변으로 고정한다. 미래 사후 검토는 실행 전 독립 승인이 있었던 것으로 다시 표기할 수 없다. `disabled` 또는 `deferred` capability에는 ApprovalRequest를 만들거나 실행 token을 발급할 수 없다.

ApprovalRequest에는 `single_human_exception_required`를 기록한다. 실제 founder 예외가 승인되면 ApprovalDecision이 `single_human_exception_event_id`를 생성하고, ExecutionAuthorization은 이를 참조·검증하며, 종료 RunReceipt는 같은 ID를 참조한다. 예외가 필요 없는 요청에서는 event ID를 만들지 않는다.

ApprovalDecision은 submitted `actor_binding_id`를 exact match로 검증하고 binding
verification evidence/method와 request version, approved human set, authority mode,
policy, quorum, 독립 검토, review timing, exception-required/event 및 `authority_snapshot_hash`를
ExecutionAuthorization과 RunReceipt `authority_context`까지 동일하게 전달한다.
어느 단계의 lineage mismatch도 fail closed한다.

## Binding과 Sync

```json
{
  "binding_id": "binding_id",
  "entity_id": "internal_entity_id",
  "origin_system": "notion",
  "origin_object_id": "external_object_id",
  "origin_url": "https://example.invalid/object",
  "source_revision_hash": "sha256:...",
  "last_export_hash": null,
  "sync_generation": 1,
  "direction": "import_only",
  "last_sync_run_id": "sync_run_id"
}
```

- `(origin_system, origin_object_id)`는 unique다.
- 같은 content hash는 중복 수신으로 처리한다.
- `last_export_hash`와 같은 수신은 echo다.
- 마지막 sync 이후 양쪽이 바뀌면 `SyncConflict`를 만들고 자동 덮어쓰지 않는다.
- 부분 실패는 성공으로 바꾸지 않고 재처리 가능 상태와 다음 행동을 기록한다.

## 공통 mutation 입력

```text
actor_id
run_id
mission_id
context_packet_id / context_packet_hash
idempotency_key
expected_version
reason
```

## 금지 계약

- AI approve/reject/official promotion
- provenance row의 update/delete
- candidate의 기본 approved context 혼입
- packet 만료·Actor 불일치를 무시한 mutation
- secret, token, 학생 데이터 또는 credential-bearing URL 저장
- 승인 없는 external write
- `disabled` 또는 `deferred` capability를 일반 승인으로 활성화

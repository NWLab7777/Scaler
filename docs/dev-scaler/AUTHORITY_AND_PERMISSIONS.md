# NeoKAI Dev Scaler 권한 계약

## 상태

- governance status: `approved`
- 구현 상태: Phase 2B.1 저장 계약 `implemented_locally_not_deployed`; Inbox/API `not_implemented`
- 기준 ADR: [0004-single-founder-authority](../adr/0004-single-founder-authority.md), [0005-phase2b-core-selective-baseline](../adr/0005-phase2b-core-selective-baseline.md), [0006-phase2b1-core-contract-closure](../adr/0006-phase2b1-core-contract-closure.md)

## 기준 identity

내부 Actor ID가 기준이다. 외부 계정은 교체 가능한 binding이며 Actor history를 대체하지 않는다.

| Actor | 종류 | 기본 권한 | 금지 |
|---|---|---|---|
| `founder` | human | Dev Scaler control-plane 전체 읽기, 후보, 인간 승인, 운영 관리 | NeoKAI production·학생 데이터 read/query/process/import, 증거 없는 critical 실행 |
| `agent_cursor` | agent | 할당 packet 읽기, 범위 내 후보·artifact·receipt | approve/reject, 공식 승격, provenance 삭제 |
| `agent_grok` | agent | 향후 할당 packet·후보·receipt | 기본 외부 쓰기, 승인, secret 접근 |
| `agent_chatgpt_codex` | agent | 향후 승인 context 읽기, 선택적 후보 | 승인, 기본 외부 쓰기 |
| service account | service | 단일 adapter 또는 backend scope | 인간 승인, interactive identity 대행 |

각 실행은 별도 Run ID를 사용한다. AI client별 안정적 Actor를 실행마다 새로 만들지 않는다.

## binding 규칙

- Supabase Auth subject, GitHub account와 agent credential을 Actor에 기간 제한 binding한다.
- 같은 외부 identity가 같은 기간 두 Actor에 binding될 수 없다.
- 인간과 AI identity type을 서로 binding할 수 없다.
- binding 생성·회전·철회는 검증자, 근거 hash, 유효 기간을 append-only로 남긴다.
- approved binding은 `verified_by_actor_id`, verification evidence SHA-256과 method가 모두 있어야 한다. `founder` binding은 solo bootstrap에서 근거를 가진 self-verification을 허용하고, 다른 Actor binding은 approved `founder`가 검증한다.
- 인증 성공은 capability 또는 승인 권한을 자동으로 부여하지 않는다.

## 권한 계산

실제 허용 동작은 다음 교집합이다.

```text
identity binding
∩ actor policy
∩ ContextPacket capabilities
∩ capability activation status
∩ resource/connector scope
∩ target version
∩ unexpired approval (필요한 경우)
```

하나라도 없거나 불명확하면 거절한다.

모든 capability는 `disabled | deferred | enabled` 상태를 갖는다. 인간 승인은 이미 `enabled`인 capability의 정확한 요청만 허가할 수 있으며, `disabled` 또는 `deferred` capability를 활성화하지 않는다. deployment, restore, connector write와 remote MCP는 별도 결정·구현·검증 전까지 `deferred`다.

## 위험 등급과 승인

| 등급 | 인간 승인 | 증거 |
|---|---|---|
| `routine` | founder Mission/packet 범위 또는 단독 승인 | 정상 start/end receipt |
| `guarded` | exact diff와 version에 대한 founder 승인 | dry-run, rollback, 재조회 |
| `critical` | `solo_bootstrap`에서는 founder의 명시적 `single_human_exception` | 변경 전 요약/hash, backup, restore/보상 검증, 사후 receipt |

critical에는 파괴적 migration, 대량 삭제, secret/IAM과 production restore가 포함된다. 제2의 인간이 등록된 `multi_human` 모드에서는 서로 다른 두 인간 Actor가 승인해야 한다.

## ApprovalRequest 필수값

```text
request_id
request_version
risk_tier
capability / capability_activation_status
requested_by_actor_id
human_approver_actor_ids
authority_mode / authority_policy_version
required_quorum
independent_review_required_before_execution
single_human_exception_required
target_system / target_object / expected_version
before_summary / after_summary / diff_hash
source_revision_refs
rollback_or_supersede_plan
precondition_evidence_refs
expires_at
status
```

결정은 원 요청을 수정하지 않고 별도 append-only event로 남긴다. target version이나 payload hash가 바뀌면 기존 승인은 무효다.

Phase 2B.1 `solo_bootstrap` request snapshot은 approved human set을 정확히
`founder` Actor ID 하나로, quorum을 1로, 실행 전 독립 검토를 false로 고정하고
결정적 `authority_snapshot_hash`를 저장한다. routine/guarded의 review timing은
`none`, critical은 `post_execution`이며 critical만 single-human exception을
요구한다. ApprovalDecision은 호출자가 제출한 exact active approved binding을
검증하고 최신 binding으로 대체하지 않는다.

critical 요청은 실행 당시 authority mode, 정책 version, quorum과 독립 검토 유무를 고정한다. 요청에는 `single_human_exception_required=true`를 기록한다. founder의 ApprovalDecision이 `single_human_exception_event_id`를 생성하고, ExecutionAuthorization은 이를 참조·검증하며, 종료 RunReceipt는 같은 ID를 참조해야 한다. `solo_bootstrap` 실행은 `independent_review=false`다. 미래의 사후 검토는 실행 전 독립 승인이 있었던 것으로 변경할 수 없다.

## Approval Inbox와 CLI

웹 Inbox가 정상 승인 표면이다. Inbox는 대상, 변경 전후, 출처, 위험, rollback, 만료와 Actor binding을 표시한다.

CLI는 다음으로 제한한다.

- Inbox 장애 시 복구
- 짧은 TTL의 break-glass
- approval 상태와 receipt 조회

CLI는 웹 정책을 우회하지 않는다. GitHub 댓글, 채팅 문구와 agent 자기 보고는 승인 이벤트가 아니다.

## break-glass

founder만 시작할 수 있으며 reason, target, scope, TTL과 실행 결과를 기록한다. 작업 뒤 credential/scope를 폐기하고 실제 상태를 재조회한다. 제2 인간이 생긴 뒤에는 독립 사후 검토 전까지 사건을 닫지 않는다.

break-glass로도 다음은 허용되지 않는다.

- AI에 승인 권한 부여
- provenance 물리 삭제
- NeoKAI 학생 데이터 반입
- Dev Scaler와 NeoKAI runtime의 credential/DB 통합

## 외부 쓰기

connector 쓰기는 해당 connector 결정이 `deferred`인 동안 전부 금지한다. 향후 활성화 시에도 정확한 target/version/diff, idempotency key와 승인 만료가 필요하다. 성공 응답을 받지 못하면 중복 호출 전에 외부 객체를 재조회한다.

## 필수 권한 테스트

- AI의 approve/reject/official promotion 거부
- packet Actor와 호출 Actor 불일치 거부
- 만료·철회된 binding 거부
- candidate binding, provenance 없는 binding과 제출 Actor가 다른 binding 거부
- founder가 아닌 human 및 approved set에 없는 human의 decision 거부
- approver set, quorum, 독립 검토, review timing 또는 authority snapshot drift 거부
- 승인 이후 target version 변경 시 거부
- 같은 외부 identity의 중첩 binding 거부
- founder credential로 NeoKAI production·학생 데이터 read/query 시도 거부
- 일반 승인으로 `disabled`/`deferred` capability 활성화 거부
- critical 사전 증거 누락 시 거부
- `multi_human`에서 같은 인간의 중복 승인 거부

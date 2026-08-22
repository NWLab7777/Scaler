# ADR-0004: 단일 창업자 권한을 위험 등급과 증거로 보강한다

- 상태: `accepted`
- epistemic status: `proposed`
- governance status: `approved`
- 결정일: 2026-08-21
- 승인자: NeoKAI 창업자

## 맥락

기존 Scaler는 CEO, CTO와 Security Lead의 고정 역할과 교차승인을 전제한다. NeoKAI는 현재 인간 창업자 한 명이 운영하므로 존재하지 않는 제2의 인간을 fixture나 AI로 대체할 수 없다. 반대로 모든 작업을 같은 단독 승인으로 처리하면 파괴적 migration, secret/IAM 변경과 production 복구에서 독립 검토가 사라진다.

## 결정

### Actor

- `founder`: 현재 유일한 인간 승인 Actor
- `agent_cursor`, `agent_grok`, `agent_chatgpt_codex`: 안정적인 client별 AI Actor
- `second_human_reviewer`: 미래 공동창업자 또는 별도로 지정된 적격 인간; 현재는 미등록

AI, service account와 founder의 두 번째 세션은 제2의 인간으로 계산하지 않는다.

### 운영 모드

초기 운영 모드는 `solo_bootstrap`이다.

- founder는 모든 인간 승인에 대해 단독 결정할 수 있다.
- 독립 검토가 없었다는 사실을 receipt에 명시한다.
- 미래에 공동창업자 또는 적격 검토자가 등록되면 `multi_human` 모드로 전환한다.
- `multi_human` 전환 후 critical 작업은 서로 다른 두 인간 Actor의 승인을 요구한다.

### 위험 등급

| 등급 | 예시 | `solo_bootstrap` 승인 | 추가 조건 |
|---|---|---|---|
| `routine` | 범위 내 문서·후보·테스트, 되돌릴 수 있는 개발 변경 | founder의 Mission/packet 범위 또는 단독 승인 | 정상 RunReceipt |
| `guarded` | 외부 projection, 권한 확대, 데이터 backfill, 배포 설정 변경 | exact diff에 대한 founder 승인 | dry-run, rollback 계획, expected version |
| `critical` | 파괴적 migration, 대량 삭제, secret/IAM, production restore·복구 | founder 단독의 `single_human_exception` | 아래 사전 증거와 사후 검토 queue 필수 |

### critical 사전 증거

실행 전에 Approval Inbox에 다음을 고정한다.

- 정확한 대상, 버전, diff와 예상 영향
- 삭제·변경 전 객체 목록 또는 요약과 content/schema hash
- 검증된 backup/snapshot 위치와 restore 또는 보상 절차
- dry-run 또는 격리 환경 검증 결과
- 실패 시 중단 조건
- 승인 만료와 일회성 request version

secret/IAM 작업은 비밀값 자체를 저장하지 않고 principal, scope, 정책 diff, credential 식별자와 rotation 결과만 기록한다.

critical 실행 뒤에는 종료 RunReceipt, 실제 변경 재조회, 잔여 위험과 복구 가능성을 남긴다. `single_human_exception` 항목은 미래의 `second_human_reviewer`가 등록되면 독립 사후 검토할 queue에 유지한다.

각 critical ApprovalRequest는 `authority_mode`, authority policy version, required quorum, `independent_review_required_before_execution`과 `single_human_exception_required`를 불변으로 고정한다. founder의 ApprovalDecision이 `single_human_exception` event ID를 생성하고, ExecutionAuthorization은 그 event를 참조·검증하며, 종료 RunReceipt는 같은 ID를 참조한다. `solo_bootstrap` 실행은 `independent_review=false`다. 미래의 사후 검토는 별도 event와 `review_timing=post_execution`으로 append하며 실행 전 독립 승인이 있었던 것으로 원 기록을 바꾸지 않는다.

### break-glass

- 정상 Approval Inbox를 사용할 수 없고 지연이 피해를 키우는 경우에만 founder가 사용한다.
- CLI는 복구와 break-glass 전용이며 일반 승인 표면이 아니다.
- reason, target, 시작 시각, 실행 명령/작업 요약과 결과 receipt를 필수 기록한다.
- 권한은 짧은 TTL과 최소 scope로 발급하고 작업 뒤 즉시 폐기한다.
- break-glass는 AI 승인 금지, 학생 데이터 금지 또는 Dev Scaler/runtime 분리 경계를 우회할 수 없다.
- 제2의 인간이 존재하는 시점에는 사후 독립 검토가 완료될 때까지 사건을 닫지 않는다.

### 승인 표면

- 기본 인간 표면은 작은 웹 Approval Inbox다.
- Inbox는 요청 전후, 출처, 위험 등급, rollback, 만료와 실제 Actor binding을 표시한다.
- GitHub 댓글, 채팅의 “승인”, agent 자기 보고는 승인 원장이 아니다.
- CLI가 쓰는 승인 함수도 웹과 같은 DB 정책을 통과하며 별도 우회 권한을 갖지 않는다.

## 결과와 한계

- 현재 조직 규모에서도 운영은 가능하지만 critical 작업에 독립적 예방 통제는 없다.
- snapshot과 receipt는 복구와 책임 추적을 개선하지만 제2의 인간 검토와 동등하지 않다.
- 제2의 인간이 생기면 새 계정만 추가하는 것이 아니라 critical policy와 미검토 queue를 활성화해야 한다.

## 검증 조건

Phase 2B.1 local core migration은 stable Actor key `founder`를 sole
`solo_bootstrap` approver로 구체화한다. submitted exact active approved
ActorBinding과 verifier/evidence/method를 검증하고, founder ID 단일 set,
quorum 1, 독립 검토 false, review timing과 exception 요구를 불변 authority
snapshot hash로 decision, authorization과 receipt까지 전달한다. ADR-0005와
ADR-0006은 이 결정을 구체화하며 ADR-0004를 폐기하거나 완화하지 않는다.

- AI Actor와 service account의 승인 시도가 거절된다.
- critical 요청은 사전 증거가 하나라도 없으면 실행 token을 만들 수 없다.
- 승인 뒤 target version이 바뀌면 요청이 무효화된다.
- break-glass 작업은 일반 승인으로 위장되지 않고 별도 상태와 receipt를 남긴다.
- `multi_human` 모드에서 같은 Actor 또는 같은 external identity의 중복 승인이 거절된다.

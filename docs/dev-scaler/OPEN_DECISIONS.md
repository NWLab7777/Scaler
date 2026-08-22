# NeoKAI Dev Scaler 결정 기록

## 상태

- 기준일: 2026-08-22 UTC
- P1 predecessor / review baseline: `2cacb79675fb0b85a702ff1d59bb38cce025c65c` (merged PR #4). 이 SHA를 병합 이후의 현재 `main`으로 고정하지 않는다.
- Phase 1 핵심 결정: `approved`
- Phase 2A/2B.1 로컬 기준선: `implemented_locally_not_deployed`
- Phase 2C P1 거버넌스: `proposed` ([ADR-0007](../adr/0007-phase2c-service-and-inbox.md))
- 다음 gate: P1 독립 검토, 그다음 P1A authorization
- 외부 connector·remote hosting 결정: `deferred`
- 원칙: 연기된 결정을 임의 기본값으로 구현하지 않는다.

## 확정된 결정

| ID | 결정 | 상태 | 상세 |
|---|---|---|---|
| DS-D001 | 현재 `NWLab7777/Scaler` 저장소를 NeoKAI Dev Scaler로 전환 | `approved` | [ADR-0001](../adr/0001-dev-scaler-boundary.md) |
| DS-D001A | 업로드 설계 패키지 `0.1.0`을 설계 입력으로 사용 | `approved` | 패키지 제안 전체의 자동 승인은 아님 |
| DS-D002 | feature branch와 PR을 사용하고 merge/release는 인간 동작으로 유지 | `approved` | 작업 브랜치 `cursor/neokai-dev-scaler-6e38` |
| DS-D002A | `ai-development@5a4a630...`을 Git 구현 기준으로 채택 | `approved` | Phase 0의 후보 상태를 종료 |
| DS-D004A | Supabase PostgreSQL/Auth/private Storage/Edge Function stack 유지 | `approved` | 새 NeoKAI 환경에서 재구성 |
| DS-D004B | 기존 Vernier Supabase/Vercel 환경 동결 | `approved` | code/history만 계승, data/credential 복제 금지 |
| DS-D006 | 작은 웹 Approval Inbox를 기본 표면으로 사용 | `approved` | CLI는 복구·break-glass 전용 |
| DS-D007 | 내부 Actor ID를 기준 identity로 사용 | `approved` | 외부 계정은 교체 가능한 binding |
| DS-D007A | client별 안정적 AI Actor + 실행별 Run ID | `approved` | Cursor, Grok, ChatGPT/Codex |
| DS-D010 | 위험 등급 기반 단일 창업자 권한 모델 | `approved` | [ADR-0004](../adr/0004-single-founder-authority.md) |
| DS-D011 | ContextPacket은 작업 실행 단위, 기본 TTL 6시간 | `approved` | commit·source·승인 변경 시 즉시 무효 |
| DS-D012 | candidate는 기본 packet에서 제외 | `approved` | 요청 시 상태·출처와 함께 별도 영역 |
| DS-D013 | 모든 실행에 start/end receipt | `approved` | 중요한 중간 단계만 checkpoint |
| DS-D014 | 실행 완료와 산출물 승인 상태 분리 | `approved` | `completed + candidate` 허용 |
| DS-D015 | `ai-development`에서 통합 브랜치를 만들고 Phase 0 문서만 이식 | `implemented` | Git ancestry 확인 |
| DS-D016 | legacy migration을 불변 보존하고 selective NeoKAI baseline 생성 | `approved` | 전체 replay는 격리 분석/CI만 |
| DS-D017 | 첫 baseline을 최소 control-plane 계약으로 제한 | `approved` | [ADR-0002](../adr/0002-implementation-baseline.md) |
| DS-D017A | 넓은 governance 모듈은 향후 확장 후보로 보존 | `deferred` | [LEGACY_REUSE_MAP](LEGACY_REUSE_MAP.md) |
| DS-D020 | founder/agent OAuth compatibility 경계 | `deferred` | P1A만 실행 가능한 호환성 결정. P1에서 provider를 고르지 않음 |

### DS-D001A 패키지 근거

```text
file: neokai-dev-scaler-cursor-prompt-package_ca07.zip
version: 0.1.0
sha256: 815be1ec52fbba1e6d850446011849b1411687c991a82f0f759d5f16170bf9cc
```

패키지는 목표 계약의 source이며 저장소 구현 또는 현재 배포 상태의 증거가 아니다.

### DS-D015 Git 기준선 결과

```text
parent baseline:
  origin/ai-development@5a4a630043213b114be50d4153038799edaa9529

integration branch:
  cursor/neokai-dev-scaler-6e38

cherry-picked Phase 0 commits:
  d6ef900 -> 36dce01
  27cec2a -> fbf1bb5
  b88189e -> 31c9c15
```

이 결과는 `main` merge, release 또는 production 배포 승인이 아니다.

### DS-D016/017 DB baseline

첫 baseline:

- Actor/ActorBinding
- Mission
- Source/SourceRevision
- ContextPacket
- RunReceipt
- ApprovalRequest/Decision
- ConnectorBinding
- ProjectionBinding
- SyncRun/SyncConflict

첫 baseline에서 제외:

- Claim/temporal graph
- 평가 version·session·holdout·calibration
- maintenance/repair/rollback
- canonical export/restore와 backup governance
- runtime query/proposal grant
- Dreaming과 U02/U03/U04

제외 기능은 코드 주석이나 빈 table로 미리 만들지 않는다. legacy migration과 채택 조건을 재사용 지도에 남기고, 실제 필요 시 새 forward migration으로 구현한다.

### DS-D010 단일 창업자 권한

현재 모드는 `solo_bootstrap`이다.

- routine: founder Mission/packet 범위 또는 단독 승인
- guarded: exact diff, dry-run과 rollback을 포함한 founder 승인
- critical: founder의 명시적 `single_human_exception`, 변경 전 요약/hash, backup·restore/보상 증거와 사후 receipt
- 미래 공동창업자 또는 적격 인간이 등록되면 `multi_human`으로 전환하고 critical 작업에 두 인간 승인을 요구
- AI와 founder의 두 번째 세션은 제2의 인간으로 인정하지 않음

## 제안된 결정

아래 행은 확정된 결정이 아니다. P1 governance 제안의 일부이며, 인간 승인 전까지 실행 권한으로 읽지 않는다.

| ID | 결정 | 상태 | 상세 |
|---|---|---|---|
| DS-D019 | Phase 2C service/API/Inbox 경계를 거버넌스 산출물로만 제안 | `proposed` | [ADR-0007](../adr/0007-phase2c-service-and-inbox.md), [threat model](PHASE2C_THREAT_MODEL.md). 정확히 7개 포트. 범용 MCP(`mcp`)와 `remote_mcp` 금지. 구현·배포·P1A·P2 미승인 |

## 연기된 결정

### DS-D003 — 외부 설계 도구

- governance status: `deferred`
- Airtable base/table 현재성 및 쓰기 승인자
- Notion parent/page allowlist와 projection 위치
- Miro team/board/frame과 시각화 규약
- 현재 동작: connector 구현·쓰기 없음
- 재개 조건: 사용자가 대상 ID와 연결 범위를 제공

### DS-D004C — 원격 MCP 배포

- governance status: `deferred`
- hosting provider, domain, OAuth provider, secret store, rate limit과 비용 경계
- 현재 동작: 기존 Vernier MCP를 NeoKAI endpoint로 사용하지 않음
- 재개 조건: 로컬 수직 슬라이스와 새 Auth 정책 검증

### DS-D005 — Grok Bot 참여

- governance status: `deferred`
- GitHub App/plugin 권한, HTTPS MCP transport, client credential과 branch/PR 범위
- 기본 deny: approve/reject, official promotion, provenance delete, 직접 connector write
- 재개 조건: 검증된 remote MCP와 최소 capability profile

### DS-D008 — 외부 원문 보존

- governance status: `deferred`
- 제안 기본값: 필요한 발췌, hash, 외부 ID/URL과 revision metadata
- connector 범위 결정 전 원문 전체 복제 금지

### DS-D009 — 보존 기간

- governance status: `deferred`
- provenance와 승인 event는 장기 append-only 제안
- 상세 실행 로그는 비밀 제거 후 기간 제한 제안
- 실제 기간은 비용·법적 요구와 backup 설계 후 결정

### DS-D018 — 제2 인간 등록

- governance status: `deferred`
- 후보: 미래 공동창업자 또는 별도 지정된 적격 검토자
- 결정 필요: identity 검증자, critical scope, quorum과 기존 `single_human_exception` 사후 검토 순서
- AI agent와 같은 사람의 보조 계정은 후보가 아님

## 현재 gate

- PR #2/#3/#4: `merged`
- P0/P0.5 재기준선과 local `main` 동기화: `completed`
- P1 Phase 2C governance: `proposed`, 독립 검토 전
- P1가 통과해도 P1A와 P2는 자동으로 열리지 않는다

## Phase 2 구현 전에 확인할 사항

다음은 아키텍처 재결정이 아니라 승인된 ADR의 구현 상세 검토다.

완료된 입력(재실행 대상 아님):

- legacy migration hash manifest와 격리 경로
- Phase 2B.1 schema fingerprint와 successor negative test

남아 있는 다음 확인:

- founder Auth/OAuth compatibility와 agent credential 방식 (P1A)
- 새 baseline service port의 실제 RPC 이름 (P2 이후)
- 새 Supabase project ref와 secret 주입 경로 (별도 배포 gate)

## 결정 기록 형식

```text
Decision ID:
Status: proposed | approved | rejected | deferred | superseded
Question:
Options considered:
Selected option:
Why:
Source revisions:
Approved by:
Approved at:
Review trigger:
Affected artifacts:
```

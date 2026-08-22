# ADR-0003: 상태 축, ContextPacket과 RunReceipt를 분리한다

- 상태: `accepted`
- epistemic status: `proposed`
- governance status: `approved`
- 결정일: 2026-08-21
- 승인자: NeoKAI 창업자

## 맥락

기존 Scaler는 provenance와 append-only 전환을 제공하지만 목표 상태 집합보다 enum이 좁고 실행 증거가 ingestion, query, evaluation과 proposal 구조에 분산돼 있다. AI 실행이 끝났다는 사실과 그 산출물이 인간에게 승인됐다는 사실을 한 상태로 표현하면 자동 승격 위험이 생긴다.

## 결정

### 독립 상태 축

정보의 근거 수준과 조직의 승인 상태를 별도 필드로 저장한다.

```text
epistemic_status:
  unknown | observed | inferred | proposed | validated | disputed

governance_status:
  candidate | proposed | approved | rejected | deferred | superseded | retracted
```

- `validated`는 `approved`를 의미하지 않는다.
- `approved` 항목에 반대 근거가 생기면 `disputed + approved`일 수 있다.
- 상태 변경은 기존 row overwrite가 아니라 append-only transition 또는 successor로 남긴다.
- 기존 enum 확장은 legacy migration 수정이 아니라 새 NeoKAI baseline에서 정의한다.

### Actor identity

- 내부 `Actor ID`가 기준 identity다.
- Supabase Auth subject, GitHub 계정과 agent credential은 기간과 검증 증거를 가진 교체 가능한 binding이다.
- 안정적인 client Actor를 `Cursor`, `Grok`, `ChatGPT/Codex` 단위로 구분한다.
- 매 실행은 별도 `Run ID`를 가지며 Actor를 새로 만들지 않는다.
- AI Actor는 인간 Actor binding을 사용할 수 없다.

### ContextPacket

- packet은 Mission과 한 작업 실행을 대상으로 한 불변 snapshot이다.
- 기본 TTL은 발급 후 6시간이다.
- 저장소 full commit SHA, 포함 SourceRevision 또는 승인 상태가 바뀌면 TTL과 무관하게 즉시 stale 처리한다.
- 기본 packet은 `approved + current` 정보만 포함한다.
- 후보는 요청한 경우에만 `candidate_context`에 출처, 두 상태 축과 경고를 붙여 별도 제공한다.
- packet은 권한을 부여하지 않는다. 실제 identity 권한과 packet capability의 교집합만 허용한다.

### RunReceipt

- 모든 실행은 시작 receipt와 종료 receipt를 남긴다.
- 중요한 중간 경계에만 checkpoint를 추가한다.
- receipt는 append-only이며 같은 idempotency key의 중복 append를 거부하거나 기존 결과를 반환한다.
- receipt에는 Actor, Run ID, packet hash, 행동, 산출물, 검증, 외부 변경, 실패와 다음 상태가 포함된다.

### 실행 상태와 승인 상태

실행 상태는 다음과 같이 독립 관리한다.

```text
started | checkpoint | completed | partial | failed | cancelled
```

검토 상태는 산출물의 `governance_status` 또는 별도 approval 상태로 관리한다. 따라서:

- agent 실행은 `completed`일 수 있다.
- 같은 실행의 산출물은 계속 `candidate` 또는 `awaiting_human_review`일 수 있다.
- `completed`가 공식 지식, merge, release 또는 외부 projection 승인을 뜻하지 않는다.
- completion contract를 충족하지 못한 실행은 `partial` 또는 `failed`다.

## 불변성과 무효화

- provenance와 승인 결정은 물리 삭제하지 않는다.
- 철회는 `retracted`, 대체는 `superseded`, 외부 삭제 관측은 tombstone/successor로 기록한다.
- packet hash는 canonical serialization으로 계산하며 volatile 필드를 제외하는 규칙을 versioning한다.
- packet 무효화 이벤트도 receipt 또는 audit event로 추적한다.

## 결과

- AI의 작업 완료와 인간의 공식 승격이 구조적으로 분리된다.
- client가 바뀌어도 내부 Actor history를 유지할 수 있다.
- stale context, 후보 혼입과 중복 receipt를 명시적으로 테스트해야 한다.
- 장기 실행은 6시간마다 packet을 자동 연장하지 않고 새 revision으로 발급받아야 한다.

## 검증 조건

- AI Actor의 approve/reject 호출은 권한 오류와 감사 기록을 남긴다.
- commit 또는 승인 상태 변경 뒤 기존 packet을 사용한 mutation은 거절된다.
- candidate를 요청하지 않은 packet에 candidate가 포함되지 않는다.
- `completed + candidate`와 `completed + awaiting_human_review` 조합이 유효하다.
- 같은 Run ID/idempotency key 재전송이 receipt를 중복 생성하지 않는다.

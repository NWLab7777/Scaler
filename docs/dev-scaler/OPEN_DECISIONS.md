# NeoKAI Dev Scaler 결정 대기 목록

## 문서 상태

- 기준 시각: 2026-08-21 UTC
- epistemic status: `observed` 또는 `proposed`
- governance status: 항목별 표기
- 원칙: 사용자가 미룬 결정을 임의 기본값으로 확정하지 않는다.

## 확정된 결정

### DS-D001 — 기존 Scaler 저장소 인플레이스 전환

- governance status: `approved`
- epistemic status: `observed`
- 질문: 기존 Scaler를 확장할지 별도 NeoKAI Dev Scaler 저장소를 만들지?
- 결정: 현재 `NWLab7777/Scaler` 저장소를 NeoKAI Dev Scaler로 전환한다.
- 근거: 2026-08-21 09:37 UTC 사용자 메시지 “전환 진행”
- 영향:
  - 기존 Git 이력을 보존한다.
  - 기준 커밋에서 재사용 가능한 구현 코드를 관찰하지 못했으므로 greenfield 서비스 구조가 필요하다고 추론한다.
  - 기존 Vernier 중심 README와 제품 정체성은 후속 단계에서 NeoKAI Dev Scaler로 교체한다.
- 제한: NeoKAI 제품 런타임을 이 저장소에 포함한다는 결정은 아니다.

### DS-D001A — 업로드 설계 패키지를 Phase 0 입력으로 사용

- governance status: `approved`
- epistemic status: `observed`
- 결정: 업로드된 `neokai-dev-scaler-cursor-prompt-package_ca07.zip`을 전환 설계 입력으로 사용한다.
- 패키지 버전: `0.1.0`
- SHA-256: `815be1ec52fbba1e6d850446011849b1411687c991a82f0f759d5f16170bf9cc`
- 근거: 2026-08-21 09:37 UTC 사용자 메시지의 패키지 지정
- 제한:
  - 패키지의 모든 설계 제안이 자동으로 승인된 것은 아니다.
  - 패키지 내용은 현재 저장소 구현 상태의 증거가 아니다.
  - Phase별 권한 게이트와 후속 인간 검토를 유지한다.

### DS-D002 — 대상 저장소와 기본 브랜치

- 대상 저장소:
  - governance status: `approved` — DS-D001의 전환 대상
  - epistemic status: `observed`
  - 값: `https://github.com/NWLab7777/Scaler`
- 기본 브랜치:
  - governance status: `candidate`
  - epistemic status: `observed`
  - 값: `main`
- 작업 정책:
  - governance status: `proposed`
  - feature branch와 PR을 사용하고 merge/release는 별도 인간 동작으로 남긴다.
- 근거: 현재 저장소 메타데이터와 DS-D001
- 미확인: branch protection, required checks, Grok Bot의 repository scope

## 사용자가 연기한 결정

### DS-D003 — 외부 설계 도구 대상 범위

- governance status: `deferred`
- 포함:
  - Airtable base/table 현재성 및 쓰기 승인자
  - Notion parent/page allowlist와 projection 위치
  - Miro team/board/frame과 시각화 규약
- 현재 기본 동작: connector 구현·쓰기 없음
- 재개 조건: 사용자가 연결과 대상 ID를 제공
- 권장 시작점: 각 서비스 read-only, 선택된 객체 한 개, 전체 workspace crawl 금지

### DS-D004 — 구현 스택과 배포 대상

- governance status: `deferred`
- 포함:
  - 언어·프레임워크·패키지 관리자
  - 원장 데이터베이스
  - 로컬 MCP transport
  - 원격 MCP hosting, domain, secret store, 비용 경계
- 현재 기본 동작: 런타임 파일과 의존성을 추가하지 않음
- 패키지 권장안: 원장에는 PostgreSQL을 우선 검토하되 기존 환경과 운영 제약 확인 후 결정
- 재개 조건: Phase 1 아키텍처 검토 또는 Phase 2 구현 전

### DS-D005 — Grok Bot 참여 방식

- governance status: `deferred`
- 포함:
  - GitHub App/plugin 권한
  - 원격 MCP transport와 인증 discovery
  - actor credential과 scope
  - 허용 branch/PR 작업
- 현재 기본 동작: Grok 연결·배포 없음
- 권장 권한:
  - allow: assigned approved context, candidate, artifact binding, RunReceipt
  - conditional: 지정 branch/PR 작업
  - deny: approve/reject, official promotion, provenance delete, 직접 외부 projection
- 재개 조건: 검증된 로컬 수직 슬라이스와 공개 HTTPS 배포 대상 확보 후

## Phase 1 전에 필요한 결정

### DS-D006 — 인간 승인 표면

- governance status: `proposed`
- 질문: 한 명 운영자가 승인 요청을 어디에서 검토하고 전환할 것인가?
- 선택지:
  1. CLI
  2. 작은 웹 approval inbox
  3. 기존 검증된 내부 승인 표면
- 권장 기본값: 단일 운영자용 최소 CLI 또는 웹 inbox. GitHub 댓글은 승인 원장으로 사용하지 않는다.
- 필요한 이유: AI actor와 인간 actor의 권한 경계를 ADR에 고정해야 한다.

### DS-D007 — Actor identity

- governance status: `proposed`
- 질문: 인간과 각 에이전트를 어떤 identity로 구분할 것인가?
- 권장 기본값: 인간은 GitHub OAuth를 우선 검토하고, 각 에이전트는 별도 client identity와 최소 scope를 사용한다.
- 필요한 이유: 승인, 감사 로그, packet audience와 receipt actor 검증에 필요하다.

### DS-D008 — 원문 보존 범위

- governance status: `proposed`
- 질문: Notion, Miro, Airtable 원문을 원장에 어느 정도 저장할 것인가?
- 권장 기본값: 필요한 발췌, hash, 외부 ID/URL, revision metadata만 저장한다.
- 필요한 이유: 민감정보·대용량 원문·프롬프트 인젝션 노출을 줄인다.

### DS-D009 — 보존·감사 정책

- governance status: `proposed`
- 질문: SourceRevision, 승인 전환, RunReceipt와 상세 실행 로그를 얼마나 보존할 것인가?
- 권장 기본값: provenance와 승인 이벤트는 장기 append-only로 유지하고, 상세 로그는 비밀·민감정보 제거 후 기간을 제한한다.

## 결정하지 않은 설계

다음은 업로드 패키지에 제안되어 있으나 아직 인간 승인된 ADR이 아니다.

- 전체 핵심 엔터티 집합
- PostgreSQL 채택
- MCP 도구 이름과 입력 스키마
- ContextPacket TTL 정책
- 승인 token 형식
- conflict resolution UI
- remote MCP 인증 공급자
- connector별 projection 정책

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
Review trigger/date:
Affected artifacts/design nodes:
```

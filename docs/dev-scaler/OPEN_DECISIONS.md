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
  - `ai-development`의 기존 원장·MCP·Auth·테스트 구현을 재사용 후보로 평가한다.
  - 기존 Vernier 중심 제품 정체성은 NeoKAI Dev Scaler에 맞게 특수화한다.
  - 기존 production 환경과 evidence는 이름만 바꿔 재사용하지 않는다.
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

### DS-D002A — `ai-development`를 구현 기준 후보로 사용

- governance status: `approved`
- epistemic status: `observed`
- 결정: `origin/ai-development@5a4a630043213b114be50d4153038799edaa9529`을 Phase 0 재조사와 재사용 계획의 구현 기준 후보로 사용한다.
- 근거: 2026-08-21 10:05 UTC 사용자 메시지
- 의미:
  - 기존 구현이 없다는 전제를 철회한다.
  - 원장·Auth·승인·MCP·테스트의 재사용 가능성을 파일과 계약 단위로 평가한다.
  - `main`과 기존 Phase 0 문서를 이 기준에 맞춰 정정한다.
- 제한:
  - `ai-development`를 최종 기준 브랜치로 승인한 것은 아니다.
  - `main` 병합, checkout, 배포 또는 기존 production 재사용을 승인한 것은 아니다.
  - 기존 Vernier 의사결정과 배포 evidence가 NeoKAI 공식 결정으로 승격되는 것은 아니다.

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
- 관찰된 기존 스택:
  - Supabase PostgreSQL 17
  - Supabase Auth, private Storage, Edge Functions
  - TypeScript와 Vite Auth onboarding
  - SQL/Python/Shell acceptance suite
- 포함:
  - 기존 스택 유지·축소·교체 여부
  - 새 NeoKAI Dev Scaler Supabase project와 migration 전략
  - 로컬 MCP transport
  - 원격 MCP hosting, domain, secret store, 비용 경계
- 현재 기본 동작: 런타임 파일과 의존성을 추가하지 않음
- 권장 기본값: 기존 schema-first PostgreSQL 계약을 우선 재사용하되 Vernier project·credential·actor UUID·allowlist는 분리한다.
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
  1. 기존 Supabase Auth onboarding과 domain RPC를 단일 운영자용으로 특수화
  2. CLI
  3. 작은 웹 approval inbox
- 기존 자산: Auth onboarding, actor binding, grant request/review/confirm과 exact-hash consent
- 권장 기본값: 기존 Auth·actor binding을 보안 자산으로 재사용하고, 3인 교차승인 규칙은 단일 창업자+break-glass 정책으로 새 ADR을 만든다. GitHub 댓글은 승인 원장으로 사용하지 않는다.
- 필요한 이유: AI actor와 인간 actor의 권한 경계를 ADR에 고정해야 한다.

### DS-D007 — Actor identity

- governance status: `proposed`
- 질문: 인간과 각 에이전트를 어떤 identity로 구분할 것인가?
- 기존 자산: Supabase Auth `sub`와 append-only `actor_auth_bindings`, active session 확인
- 권장 기본값: 기존 Auth binding 패턴을 재사용하되 Vernier 고정 UUID를 제거한다. 인간 창업자와 각 에이전트는 별도 identity와 최소 scope를 사용한다.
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
- 기존 Supabase/PostgreSQL 스택의 최종 채택과 migration 전략
- `ai-development`를 `main`에 통합하는 방법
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

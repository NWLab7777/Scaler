# NeoKAI Dev Scaler 발견 보고서

## 문서 상태

- 최초 조사: 2026-08-21 UTC
- `ai-development` 추가 조사: 2026-08-21 UTC
- 허용 단계: `PHASE_0_DISCOVERY_ONLY`
- epistemic status: `observed`와 `inferred`를 항목별 표기
- governance status: `candidate`
- 기본 브랜치 기준 커밋: `e7ebbec7430cd2bc10154d9b09fc21a289637d85`
- 기존 구현 기준 후보: `origin/ai-development@5a4a630043213b114be50d4153038799edaa9529`
- 작업 브랜치: `cursor/phase0-dev-scaler-6e38`

> 후속 결정: 이 문서는 Phase 0 시점의 역사적 조사 기록이다. 2026-08-21 Phase 1에서 `ai-development@5a4a630...`을 Git ancestry 기준으로 채택하고 selective DB baseline을 승인했다. 현재 결정은 [ADR-0002](../adr/0002-implementation-baseline.md)를 따른다.

## 정정 요약

최초 조사는 기본 브랜치 `main`만 기준으로 수행해 기존 구현이 없다고 잘못 추론했다. 이후 사용자가 알려준 `ai-development`를 조사한 결과, 이 브랜치에는 Supabase/PostgreSQL 지식 원장, 원격 MCP, Auth onboarding, Notion 수집, 운영·복구 스크립트와 대규모 수용 테스트가 존재한다.

따라서 NeoKAI Dev Scaler는 greenfield로 시작하는 것이 아니라, `ai-development`의 Vernier Scaler 구현을 **구현 기준 후보**로 놓고 재사용·특수화·격리 범위를 결정해야 한다. 이 브랜치를 최종 구현 기준으로 채택하거나 `main`에 병합한다는 결정은 아직 별도 승인이 필요하다.

## 조사한 저장소와 브랜치

### Git 관찰

- 저장소: `https://github.com/NWLab7777/Scaler`
- 가시성: private
- 기본 브랜치: `main`
- `main` tip: `e7ebbec7430cd2bc10154d9b09fc21a289637d85`
- `ai-development` tip: `5a4a630043213b114be50d4153038799edaa9529`
- merge base: `6c4b81b045877ef8bba4b989d92865d2552bb6f6`
- `main...ai-development`: `main`이 1커밋 앞서고 `ai-development`가 73커밋 앞선 분기 이력
- `ai-development` 규모: 334개 변경 파일, `main` 기준 약 48,540줄 추가
- 현재 checkout은 변경하지 않고 `git fetch`, `git show`, `git ls-tree`, `git log`로 읽었다.

`main`에는 README만 보였지만 이는 저장소 전체에 구현이 없다는 뜻이 아니다. 기존 제작본이 기본 브랜치에 병합되지 않은 채 `ai-development`에 유지된 상태다.

### 직접 읽은 기존 구현 경로

| 브랜치 경로 | 관찰 결과 |
|---|---|
| `origin/ai-development:README.md` | Vernier 공통 지식·거버넌스 원장과 운영 경계 설명 |
| `origin/ai-development:AGENTS.md` | 비자명한 커밋에 결정 맥락을 남기는 Lore 규칙 |
| `origin/ai-development:supabase/config.toml` | PostgreSQL 17, private Storage, `scaler-mcp`·`notion-collector` Edge Function |
| `origin/ai-development:supabase/functions/scaler-mcp/index.ts` | 원격 MCP 서버와 15개 도구, Auth·grant·후보 제출 경계 |
| `origin/ai-development:supabase/functions/notion-collector/index.ts` | allowlist 기반 Notion 읽기 수집 |
| `origin/ai-development:supabase/migrations/*.sql` | 지식 원장, 승인, 평가, 유지보수, runtime API와 Auth binding |
| `origin/ai-development:supabase/seed*.sql` | production bootstrap과 분리된 acceptance fixture |
| `origin/ai-development:tests/*.sql` | 데이터베이스 수용 계약 |
| `origin/ai-development:scripts/check_*.py` | 정적 계약 검사 |
| `origin/ai-development:scripts/test_*.sh` | 격리 PostgreSQL 실행기 |
| `origin/ai-development:docs/runtime-governance.md` | 구현된 게이트와 production evidence의 분리 |
| `origin/ai-development:docs/team-mcp-guide.md` | Codex/Claude MCP 연결, query/proposal grant와 exact-hash consent |
| `origin/ai-development:docs/evidence/*` | 과거 배포·Auth·복구·MCP 관측 기록 |
| `origin/ai-development:apps/scaler-auth-onboarding/*` | Vite/Supabase Auth onboarding과 OAuth consent |
| `origin/ai-development:ops/mac-studio/*` | Vernier Mac Studio 백업·복구·Dreaming shadow 운영팩 |

### 관찰된 기존 기술 구성

- Supabase PostgreSQL 17
- Supabase Auth, private Storage, Edge Functions
- TypeScript Edge Function
- Vite 기반 정적 Auth onboarding 앱
- SQL migration/seed/acceptance 중심의 schema-first 구조
- Python 정적 계약 검사와 Shell test runner
- macOS launchd, Docker, age, rclone을 전제한 운영팩

이 구성은 기존 구현 사실이다. NeoKAI Dev Scaler의 최종 스택으로 채택됐다는 뜻은 아니다.

## 조사한 입력 패키지

```text
neokai-dev-scaler-cursor-prompt-package_ca07.zip
sha256:815be1ec52fbba1e6d850446011849b1411687c991a82f0f759d5f16170bf9cc
version: 0.1.0
```

패키지의 핵심 제안:

1. Dev Scaler를 NeoKAI 제품 런타임과 코드·DB·비밀·배포·권한에서 분리한다.
2. `epistemic_status`와 `governance_status`를 독립적으로 보존한다.
3. 외부 정보와 AI 산출물은 `source` 또는 `candidate`로 시작한다.
4. AI actor는 승인, 거절, 공식 승격 또는 provenance의 물리 삭제를 할 수 없다.
5. `ContextPacket`과 `RunReceipt`로 최소 맥락과 실행 증거를 전달한다.
6. 첫 수직 슬라이스는 GitHub 한 작업을 `Mission -> ContextPacket -> RunReceipt`로 연결한다.

이 계약은 `proposed + candidate`다. 기존 구현과 이름이 같거나 비슷하더라도 자동으로 구현 완료 또는 승인 상태가 되지 않는다.

## 기존 Scaler 구현 관찰

### 강한 재사용 후보

| NeoKAI 요구 | 기존 구현 근거 | 판단 |
|---|---|---|
| Actor와 인증 identity | `actors`, `actor_auth_bindings`, Auth session 검증 | 특수화하여 재사용 |
| Source와 불변 revision | `sources`, `source_revisions`, `artifact_objects`, hash·span 검증 | 재사용 |
| Claim과 승인된 현재 조회 | `claims`, `claim_revisions`, `approved_current_*`, `scaler_query_approved` | 상태 확장 후 재사용 |
| 승인·거버넌스 전환 | `governance_transitions`, `approval_votes`, domain별 grant/request | 단일 운영자 모델로 재설계하여 재사용 |
| 후보 제출과 exact-hash 동의 | proposal intent/finalize/list/review/consent RPC와 MCP 도구 | 재사용 |
| append-only와 증거 분리 | mutation 차단 trigger, evidence lineage, canonical hash | 재사용 |
| 원격 MCP와 OAuth 경계 | `scaler-mcp`, Auth onboarding, actor binding | 새 환경·scope로 재구성 |
| 계약 테스트 방식 | SQL acceptance + Python checker + Shell runner | 재사용 |

### 매핑·특수화가 필요한 영역

- 기존 `Decision`은 decision set/plan option/selection으로 분산돼 있다.
- 기존 `Artifact`는 코드·PR 메타데이터가 아니라 불변 바이트 객체 중심이다.
- 기존 `Review`와 실행 receipt는 여러 도메인 테이블에 흩어져 있다.
- connector/projection 구조는 Notion과 내부 projection 중심이며 sync generation·echo·conflict 계약이 부족하다.
- 기존 epistemic enum에는 `proposed`, `validated`가 없고 governance enum에는 `retracted`가 없다.
- 기존 역할과 승인 규칙은 Vernier CEO·CTO·Security Lead 3인 구조와 고정 actor UUID에 결합돼 있다.

### 신규 구현 후보

- `Mission`
- `Hypothesis`
- `Experiment`
- 범용 `Skill`
- Airtable `DesignNode`
- `ContextPacket`
- 통합 `RunReceipt`
- NeoKAI형 `ConnectorBinding`, `ProjectionBinding`
- echo·conflict·부분 실패를 포함한 `SyncRun`

## MCP와 connector 관찰

`ai-development`의 `scaler-mcp`는 15개 도구를 구현한다.

- 승인된 지식 검색
- query grant request/review/confirm
- U02 policy review/request/confirm
- proposal grant request/review/confirm
- candidate 제출·목록·검토·consent

후보를 `proposed`로 전환하는 consent는 존재하지만 공식 지식 승격 도구는 없다. 이는 AI가 공식 승인을 수행하지 못하게 하는 NeoKAI 원칙과 구조적으로 호환된다.

Notion 수집기는 구현 및 과거 배포 관측 기록이 있다. Discord, Figma, GitHub connector는 데이터 계약 또는 문서 수준이며 배포된 수집기로 확인되지 않았다.

현재 Cursor 세션에는 기존 Scaler MCP가 연결돼 있지 않다. 이는 **구현이 없음**이 아니라 **현재 클라이언트에서 연결을 사용할 수 없음**을 뜻한다.

## 연결 도구 발견 결과

| 시스템 | 현재 세션 | 저장소 구현 | 판단 |
|---|---|---|---|
| GitHub | `confirmed_read`; MCP server는 오류 | Git 이력과 작업 표면 존재 | CLI/Git 읽기만 확인 |
| Notion hosted MCP | `confirmed_read` | 별도 `notion-collector` 존재 | 두 연결을 동일시하지 않음 |
| Airtable | `unavailable` | adapter 없음 | 이후 read-only discovery 필요 |
| Miro | `unavailable` | adapter 없음 | 이후 지정 board discovery 필요 |
| 기존 Scaler MCP | 현재 세션 `unavailable` | `ai-development`에 원격 MCP 구현과 배포 evidence 존재 | 연결·현재 운영 상태 재검증 필요 |

## 설계 노드 재사용 점검

```text
[설계 노드 재사용 점검]
- 제안 대상: 기존 Scaler 원장·MCP를 NeoKAI Dev Scaler로 특수화
- Nodes 검색 결과: unavailable — 현재 Airtable MCP 연결 없음
- 관련 Node Usages / Edges: unavailable
- 판단: Airtable 기준 동일 재사용/특수화/신규 노드 판정 보류
- 영향 범위: Actor, SourceRevision, Claim, 승인, MCP, ContextPacket, RunReceipt, connector binding
- Airtable 변경 제안: 없음
- 사용자 승인: 미요청
```

## 위험

1. Vernier Supabase 프로젝트 ref, 공개 endpoint, Notion allowlist와 publishable key가 코드·문서에 결합돼 있다.
2. CEO·CTO·Security Lead와 고정 actor UUID 전제를 그대로 가져오면 1인 운영 권한 모델과 충돌한다.
3. 두 Edge Function은 `verify_jwt=false`이고 애플리케이션 코드의 token 검증에 의존한다.
4. MCP의 service-role Storage 사용은 침해 시 권한 범위를 키운다.
5. acceptance fixture와 production bootstrap을 혼용하면 승인·증거 원장을 오염시킬 수 있다.
6. 기존 배포 evidence는 특정 시점의 관측이며 현재 production 상태 전체를 증명하지 않는다.
7. PostgreSQL owner는 trigger·RLS를 우회할 수 있으므로 외부 witness 없는 append-only는 애플리케이션 경계다.
8. `ai-development`를 병합·삭제·재배포하기 전에 이력 보존과 기존 production 분리 계획이 필요하다.
9. Airtable DesignNode와 NeoKAI 제품 경계를 아직 확인하지 못했다.

## 정정된 결론

`ai-development`는 폐기할 실험 브랜치가 아니라 NeoKAI Dev Scaler 전환의 핵심 재사용 후보다. 다만 기존 Vernier production을 그대로 이름만 바꾸는 방식은 안전하지 않다.

권장 방향은 다음과 같다.

1. `ai-development@5a4a630`을 불변에 가까운 구현 기준점으로 기록한다.
2. 원장·provenance·승인·MCP·테스트 패턴을 재사용한다.
3. Vernier 환경·역할·Notion·운영 정책을 분리하거나 archive한다.
4. Mission, ContextPacket, RunReceipt와 connector sync 계약을 추가한다.
5. 별도 NeoKAI Dev Scaler DB·Auth·secret·deployment를 사용한다.

## Phase 0에서 수행하지 않은 작업

- `ai-development` checkout, merge, cherry-pick 또는 삭제
- 런타임 코드·데이터베이스 변경
- 기존 Supabase/Vercel 환경 재사용 또는 배포
- 마이그레이션·수용 테스트 실행
- Airtable, Miro, Notion, GitHub 외부 객체 변경
- AI에 의한 승인 또는 공식 상태 승격

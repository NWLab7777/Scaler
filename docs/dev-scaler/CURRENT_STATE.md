# NeoKAI Dev Scaler 현재 상태

## 문서 상태

- 관찰 기준: 2026-08-22 UTC
- P1 predecessor / review baseline: `2cacb79675fb0b85a702ff1d59bb38cce025c65c` (merged PR #4). 이 SHA를 병합 이후의 현재 `main`으로 고정하지 않는다.
- 완료 단계: `PHASE_2B1_CORE_LOCAL_IMPLEMENTATION`
- governance status: `approved` (ADR-0001~0006 핵심 경계)
- Phase 2A 실행: `completed`
- Phase 2B.1 실행: `implemented_locally_not_deployed`
- Phase 2C 구현: `not_started`
- Phase 2C P1 거버넌스: `proposed` ([ADR-0007](../adr/0007-phase2c-service-and-inbox.md), 독립 검토 전)
- P0/P0.5 재기준선과 local `main` 동기화: `completed`
- 다음 gate: P1 독립 검토, 그다음 P1A authorization
- NeoKAI 배포: `not_authorized`
- PR #2 merge: `bee882c3722b3640370cb7293d772f72bd1c9223`
- PR #3 merge: `465be68523ca80c77d46337c437114956220d8e0`
- PR #4 merge: `2cacb79675fb0b85a702ff1d59bb38cce025c65c`
- Phase 2A 검증 기준: `59dfce1d2c3fdaf95bc73f15df2d4d3a1600e32e`
- 기존 구현 기준: `origin/ai-development@5a4a630043213b114be50d4153038799edaa9529`
- Phase 2B.1 검토 브랜치(historical): `cursor/neokai-phase2b-core-6e38`

## 확인된 구성값

```yaml
target_repo_url: "https://github.com/NWLab7777/Scaler"
target_default_branch: "main"
existing_scaler_repo_or_path: "/workspace"
existing_scaler_implementation_ref: "origin/ai-development@5a4a630043213b114be50d4153038799edaa9529"
implementation_baseline_status: "APPROVED_GIT_ANCESTRY"
database_baseline_strategy: "SELECTIVE_CLEAN_BASELINE"
github_org_or_owner: "NWLab7777"
miro_team_or_board: "UNKNOWN"
notion_workspace_or_parent_page: "UNKNOWN"
airtable_base_id: "appkA64PyfxOezcNe" # 과거 관찰값, 현재성 미확인
airtable_registry_tables:
  nodes: "tblqZ2aT7vkR7DGyE" # 과거 관찰값, 현재성 미확인
  design_artifacts: "tblOnj6hSMGkyUigA"
  node_usages: "tbl2HACnX64fVzU4K"
  edges: "tbl8WeiwbhStpXTDi"
  shared_names: "tblWd8n41Ef5iCPjS"
deployment_target_for_remote_mcp: "UNKNOWN"
completed_phase: "PHASE_2B1_CORE_LOCAL_IMPLEMENTATION"
p1_predecessor_review_baseline: "2cacb79675fb0b85a702ff1d59bb38cce025c65c"
p1_predecessor_source: "merged PR #4 (feat(neokai): version P0 Phase 2C planning documents)"
current_main_note: "do not treat 2cacb79675fb0b85a702ff1d59bb38cce025c65c as a post-merge current-main claim"
phase2a_execution_status: "COMPLETED"
phase2a_validated_ref: "59dfce1d2c3fdaf95bc73f15df2d4d3a1600e32e"
p0_rebaseline_status: "COMPLETED"
phase2b_execution_status: "IMPLEMENTED_LOCALLY_NOT_DEPLOYED"
phase2c_implementation_status: "NOT_STARTED"
phase2c_governance_status: "PROPOSED_AWAITING_REVIEW"
next_phase_requires_approval: "INDEPENDENT_P1_REVIEW_THEN_P1A_AUTHORIZATION"
neokai_deployment_status: "NOT_AUTHORIZED"
connector_mcp_buzz_grok_status: "NOT_AUTHORIZED"
```

## Observed

| 주장 | 상태 | 근거 |
|---|---|---|
| 현재 대상은 private `NWLab7777/Scaler` 저장소다 | `observed` | `gh repo view`, Git remote |
| 기본 브랜치는 `main`이다 | `observed` | GitHub 저장소 메타데이터 |
| Phase 0 조사 당시 `main@e7ebbec...`에는 README만 있었다 | `historical_observation` | 당시 `git ls-tree origin/main` |
| 기존 Scaler 제작본은 `ai-development@5a4a630...`에 있다 | `observed` | 사용자 제공 branch와 `git fetch`/`git ls-tree` |
| `main`과 `ai-development`는 `6c4b81b...`에서 분기했다 | `observed` | `git merge-base` |
| `ai-development`는 `main` 대비 73커밋 앞서고 1커밋 뒤처져 있다 | `observed` | `git rev-list --left-right --count` |
| 기존 구현은 Supabase PostgreSQL 17, Edge Functions와 Vite Auth 앱을 사용한다 | `observed` | `supabase/config.toml`, `supabase/functions/*`, onboarding `package.json` |
| 기존 원장에는 Actor, SourceRevision, Claim, 승인·후보·증거 계약이 구현돼 있다 | `observed` | migrations, seeds, acceptance tests |
| 기존 MCP는 승인 검색, query/proposal grant와 후보 제출·consent 도구 15개를 구현한다 | `observed` | `supabase/functions/scaler-mcp/index.ts` |
| 기존 Notion read-only collector와 과거 배포 evidence가 존재한다 | `observed` | `notion-collector`, `docs/evidence/*` |
| Mission, ContextPacket과 통합 RunReceipt는 동등한 계약으로 존재하지 않는다 | `observed` | branch code/schema 검색 |
| 사용자는 현재 저장소의 NeoKAI Dev Scaler 전환을 지시했다 | `observed` | 2026-08-21 09:37 UTC 사용자 메시지 |
| 사용자는 `ai-development`를 구현 기준 후보로 삼도록 지시했다 | `observed` | 2026-08-21 10:05 UTC 사용자 메시지 |
| 사용자는 `ai-development`에서 통합 브랜치를 만들고 Phase 0 문서만 이식하도록 결정했다 | `observed` | 2026-08-21 설계 인터뷰 |
| Phase 0 통합 브랜치는 `ai-development@5a4a630...`을 merge base로 가지며 문서 3개 커밋이 뒤따랐다 | `historical_observation` | 당시 `git merge-base`, `git log` |
| 새 DB는 legacy migration replay 대신 최소 selective baseline을 사용한다 | `observed` | 2026-08-21 사용자 결정, ADR-0002 |
| Supabase/PostgreSQL/Auth/Storage/Edge Function stack을 새 환경에서 유지한다 | `observed` | 2026-08-21 사용자 결정 |
| 설계 입력 패키지 버전은 `0.1.0`이다 | `observed` | 업로드 ZIP의 `package-manifest.json` |
| 현재 Cursor 세션은 GitHub 저장소와 Notion을 읽을 수 있다 | `observed` | Git/CLI와 Notion MCP 최소 읽기 probe |
| Airtable, Miro, 기존 Scaler MCP는 현재 Cursor 세션에서 연결돼 있지 않다 | `observed` | MCP tool discovery 결과 |
| connector 레코드·페이지·보드·런타임에는 쓰지 않았다 | `observed` | Phase 0 실행 기록 |
| Phase 2A에서 66개 legacy migration의 SHA-256 lineage와 격리 경로를 고정했다 | `validated` | lineage manifest, static/negative 검사 |
| 격리 replay는 PostgreSQL 16과 17에서 66 migrations, seeds 0으로 통과했다 | `validated` | GitHub Actions run `32480285584` |
| NeoKAI active migration은 Phase 2B.1 core SQL 정확히 1개이며 root legacy 66개는 변경하지 않았다 | `observed` | local worktree와 successor authorization |
| `founder`만 solo bootstrap 승인자이며 request snapshot과 binding provenance가 decision, authorization, receipt까지 이어진다 | `implemented_locally` | Phase 2B.1 migration과 acceptance SQL |
| 이 baseline은 원격 Supabase에 연결·배포되지 않았다 | `observed` | authorization flags와 실행 범위 |
| PR #2/#3/#4는 `main`에 merge됐다 | `observed` | merge commits `bee882c3…`, `465be685…`, `2cacb796…` |
| `2cacb79675fb0b85a702ff1d59bb38cce025c65c`는 merged PR #4의 merge commit이며 이 P1 제안의 predecessor / review baseline이다 | `observed` | PR #4 merge record; 병합 후 현재 `main` 단정이 아님 |
| P0/P0.5 재기준선과 계획 문서 versioning이 완료됐다 | `observed` | rollout plan과 prompt package, PR #4 |
| Phase 2C P1 거버넌스는 제안 상태이며 구현이 아니다 | `proposed` | ADR-0007, threat model, `phase2c-service.json` |

## Inferred

| 주장 | 상태 | 근거와 제한 |
|---|---|---|
| 전환은 기존 원장·승인·MCP를 특수화하는 brownfield 작업이다 | `inferred` | `ai-development`의 구현 범위와 사용자의 재사용 의도 |
| 기존 DB 구조 전체를 그대로 NeoKAI로 재배포하는 것은 위험하다 | `inferred` | Vernier 역할·UUID·환경·Notion allowlist 결합 |
| 원장·SourceRevision·candidate/grant·테스트 패턴은 재사용 가치가 높다 | `inferred` | 패키지 요구와 기존 계약의 직접 대응 |
| Mission, ContextPacket, 통합 RunReceipt와 connector sync는 신규 vertical slice가 필요하다 | `inferred` | 동등 계약 부재 |
| 외부 connector보다 GitHub + ContextPacket + RunReceipt 수직 슬라이스를 먼저 구현해야 한다 | `inferred` | 업로드 제품 브리프와 연결 우선순위 |
| 기존 Vernier 운영 문서는 삭제보다 archive·매핑이 안전하다 | `inferred` | 배포·승인 evidence와 재사용 근거 보존 필요 |

## Proposed

다음 핵심 경계는 Phase 1 ADR로 승인됐다. 외부 connector의 실제 대상과 배포는 계속 연기돼 있다.

- GitHub: 코드와 버전 관리 설계 산출물의 기준점
- Dev Scaler Ledger: provenance, 상태 전환, 승인, ContextPacket, RunReceipt, binding의 기준점
- Airtable: NeoKAI 메타 설계 레지스트리
- Notion: 선택된 장문 기획·리서치 문서의 source/projection
- Miro: 선택된 아이디어·관계 시각화 source/projection
- NeoKAI Runtime: Dev Scaler와 코드·DB·비밀값·배포·권한이 분리된 별도 시스템

`ai-development@5a4a630...`은 Git ancestry 기준으로 채택됐다. 새 NeoKAI
Supabase 프로젝트는 기존 66개 migration을 replay하지 않고 검토된 최소 계약의
새 migration chain을 사용한다. root `supabase/`는 영구 Vernier replay-only
legacy 경로이며 Phase 2A 격리 완료 뒤에도 NeoKAI link, `db push`, seed 실행,
Edge Function 배포 또는 runtime 재사용을 금지한다.

### 기존 구현과 목표 계약의 현재 매핑

| 목표 | 현재 관찰 | 상태 |
|---|---|---|
| Actor | `actors`, `actor_auth_bindings` | `reuse_with_specialization` |
| Source / SourceRevision | `sources`, `source_revisions`, artifact hash | `reuse` |
| Claim | claim revision과 approved-current view | `deferred_governance_module` |
| Decision | decision set/plan option/selection에 분산 | `map_or_specialize` |
| ApprovalRequest | query/proposal/U02 등 도메인별 request | `new_common_contract_with_legacy_patterns` |
| ContextPacket | 동등 계약 없음 | `new` |
| RunReceipt | 실행·query·evidence 테이블에 분산 | `consolidate` |
| ConnectorBinding / SyncRun | Notion source와 capture 계약 일부 | `new_minimal_contract` |
| DesignNode | Airtable adapter 없음 | `new_after_discovery` |

## Unknown / Deferred

| 항목 | 상태 | 다음 확인 시점 |
|---|---|---|
| 새 NeoKAI Dev Scaler Supabase project ref | `unknown` | Phase 2 환경 생성 시 |
| 원격 MCP 배포 대상과 도메인 | `deferred` | Phase 5 이전 |
| Grok Bot 인증·transport·GitHub 권한 | `deferred` | Grok 연결 결정 재개 시 |
| Airtable base/table의 현재 스키마 | `deferred` | Airtable read-only 연결 후 |
| Notion parent/page allowlist | `deferred` | Notion connector 단계 전 |
| Miro team/board/frame | `deferred` | Miro connector 단계 전 |
| founder Auth provider의 실제 project 설정 | `unknown` | Phase 2 Auth bootstrap |
| 웹 Approval Inbox framework/hosting | `unknown` | Inbox 구현 전 |
| 제2 인간의 실제 identity | `deferred` | 공동창업자 또는 적격 검토자 지정 시 |
| provenance·감사 로그 보존 기간 | `unknown` | 운영 정책 결정 시 |
| NeoKAI 제품 저장소와 실제 배포 경계 | `unknown` | NeoKAI 대상 정보가 제공될 때 |
| 기존 production endpoint와 DB의 현재 상태 | `unknown` | 별도 승인된 운영 점검 시 |

## 구현 상태

```text
제품 브리프/논리 계약 입력       observed
main 브랜치 발견                completed
ai-development 기존 구현 발견   completed
Phase 0 문서                    completed
Phase 1 아키텍처 ADR             approved
Git 기준선 통합                 completed
Phase 2A legacy 격리             completed
Selective DB baseline           implemented_locally_not_deployed
기존 Vernier 원장                implemented_on_ai_development
기존 원격 MCP                   implemented_on_ai_development
기존 Notion collector           implemented_on_ai_development
NeoKAI 권한 저장 계약            implemented_locally_not_deployed
Mission                        implemented_locally
ContextPacket                   implemented_locally
통합 RunReceipt                 implemented_locally
NeoKAI MCP 도구 계약            not_started
외부 connector adapter          not_started
NeoKAI 전용 원격 배포           not_started
Grok Bot 실제 연결              not_started
승인 기반 projection            not_started
Phase 2C P1 거버넌스            proposed_awaiting_review
Phase 2C service/API/Inbox      not_started
P1A OAuth compatibility         not_authorized
```

기존 구현·과거 evidence와 NeoKAI Dev Scaler 완료 상태를 혼동하지 않는다. `implemented_on_ai_development`는 해당 브랜치에서 코드가 관찰됐다는 뜻이며 현재 배포·테스트·NeoKAI 적합성을 증명하지 않는다.

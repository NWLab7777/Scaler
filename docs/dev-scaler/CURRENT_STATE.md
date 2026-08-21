# NeoKAI Dev Scaler 현재 상태

## 문서 상태

- 관찰 기준: 2026-08-21 UTC
- 허용 단계: `PHASE_0_DISCOVERY_ONLY`
- governance status: `candidate`
- 기본 브랜치 기준 커밋: `e7ebbec7430cd2bc10154d9b09fc21a289637d85`
- 기존 구현 기준 후보: `origin/ai-development@5a4a630043213b114be50d4153038799edaa9529`

## 확인된 구성값

```yaml
target_repo_url: "https://github.com/NWLab7777/Scaler"
target_default_branch: "main"
existing_scaler_repo_or_path: "/workspace"
existing_scaler_implementation_ref: "origin/ai-development@5a4a630043213b114be50d4153038799edaa9529"
implementation_baseline_status: "CANDIDATE"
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
allowed_phase: "PHASE_0_DISCOVERY_ONLY"
```

## Observed

| 주장 | 상태 | 근거 |
|---|---|---|
| 현재 대상은 private `NWLab7777/Scaler` 저장소다 | `observed` | `gh repo view`, Git remote |
| 기본 브랜치는 `main`이다 | `observed` | GitHub 저장소 메타데이터 |
| `main` tip은 `e7ebbec7430cd2bc10154d9b09fc21a289637d85`이며 README만 있다 | `observed` | `git ls-tree origin/main` |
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
| 설계 입력 패키지 버전은 `0.1.0`이다 | `observed` | 업로드 ZIP의 `package-manifest.json` |
| 현재 Cursor 세션은 GitHub 저장소와 Notion을 읽을 수 있다 | `observed` | Git/CLI와 Notion MCP 최소 읽기 probe |
| Airtable, Miro, 기존 Scaler MCP는 현재 Cursor 세션에서 연결돼 있지 않다 | `observed` | MCP tool discovery 결과 |
| connector 레코드·페이지·보드·런타임에는 쓰지 않았다 | `observed` | Phase 0 실행 기록 |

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

다음은 기존 구현 위에 적용할 검토 대상 설계다.

- GitHub: 코드와 버전 관리 설계 산출물의 기준점
- Dev Scaler Ledger: provenance, 상태 전환, 승인, ContextPacket, RunReceipt, binding의 기준점
- Airtable: NeoKAI 메타 설계 레지스트리
- Notion: 선택된 장문 기획·리서치 문서의 source/projection
- Miro: 선택된 아이디어·관계 시각화 source/projection
- NeoKAI Runtime: Dev Scaler와 코드·DB·비밀값·배포·권한이 분리된 별도 시스템

`ai-development`는 구현 기준 **후보**다. 최종 기준 브랜치, 스키마 재사용 범위, 별도 Supabase project와 migration strategy는 Phase 1 ADR 검토 전에는 승인된 아키텍처로 해석하지 않는다.

### 기존 구현과 목표 계약의 현재 매핑

| 목표 | 현재 관찰 | 상태 |
|---|---|---|
| Actor | `actors`, `actor_auth_bindings` | `reuse_with_specialization` |
| Source / SourceRevision | `sources`, `source_revisions`, artifact hash | `reuse` |
| Claim | claim revision과 approved-current view | `reuse_with_status_extension` |
| Decision | decision set/plan option/selection에 분산 | `map_or_specialize` |
| ApprovalRequest | query/proposal/U02 등 도메인별 request | `generalize_or_map` |
| ContextPacket | 동등 계약 없음 | `new` |
| RunReceipt | 실행·query·evidence 테이블에 분산 | `consolidate` |
| ConnectorBinding / SyncRun | Notion source와 capture 계약 일부 | `extend` |
| DesignNode | Airtable adapter 없음 | `new_after_discovery` |

## Unknown / Deferred

| 항목 | 상태 | 다음 확인 시점 |
|---|---|---|
| `ai-development`를 최종 구현 기준 브랜치로 채택할지 | `proposed` | Phase 1 ADR |
| 기존 Supabase/PostgreSQL/TypeScript/Vite 스택을 유지할지 | `deferred` | 사용자가 스택 결정을 재개할 때 |
| 기존 migration을 가져오는 방식 | `unknown` | branch/baseline ADR |
| 새 NeoKAI Dev Scaler Supabase project | `unknown` | 배포 경계 결정 시 |
| 원격 MCP 배포 대상과 도메인 | `deferred` | Phase 5 이전 |
| Grok Bot 인증·transport·GitHub 권한 | `deferred` | Grok 연결 결정 재개 시 |
| Airtable base/table의 현재 스키마 | `deferred` | Airtable read-only 연결 후 |
| Notion parent/page allowlist | `deferred` | Notion connector 단계 전 |
| Miro team/board/frame | `deferred` | Miro connector 단계 전 |
| actor identity 공급자 | `unknown` | Phase 1 권한 ADR 전 |
| 인간 승인 표면 | `unknown` | Phase 1 권한 ADR 전 |
| 1인 운영에서 복구·break-glass 승인 방식 | `unknown` | Phase 1 권한 ADR 전 |
| provenance·감사 로그 보존 기간 | `unknown` | 운영 정책 결정 시 |
| NeoKAI 제품 저장소와 실제 배포 경계 | `unknown` | NeoKAI 대상 정보가 제공될 때 |
| 기존 production endpoint와 DB의 현재 상태 | `unknown` | 별도 승인된 운영 점검 시 |

## 구현 상태

```text
제품 브리프/논리 계약 입력       observed
main 브랜치 발견                completed
ai-development 기존 구현 발견   completed
Phase 0 문서                    candidate
Phase 1 아키텍처 ADR             not_started
기존 Vernier 원장                implemented_on_ai_development
기존 원격 MCP                   implemented_on_ai_development
기존 Notion collector           implemented_on_ai_development
NeoKAI 권한 특수화              not_started
Mission                        not_started
ContextPacket                   not_started
통합 RunReceipt                 not_started
NeoKAI MCP 도구 계약            not_started
외부 connector adapter          not_started
NeoKAI 전용 원격 배포           not_started
Grok Bot 실제 연결              not_started
승인 기반 projection            not_started
```

기존 구현·과거 evidence와 NeoKAI Dev Scaler 완료 상태를 혼동하지 않는다. `implemented_on_ai_development`는 해당 브랜치에서 코드가 관찰됐다는 뜻이며 현재 배포·테스트·NeoKAI 적합성을 증명하지 않는다.

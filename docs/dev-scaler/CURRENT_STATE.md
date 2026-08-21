# NeoKAI Dev Scaler 현재 상태

## 문서 상태

- 관찰 기준: 2026-08-21 UTC
- 허용 단계: `PHASE_0_DISCOVERY_ONLY`
- governance status: `candidate`
- 기준 커밋: `e7ebbec7430cd2bc10154d9b09fc21a289637d85`

## 확인된 구성값

```yaml
target_repo_url: "https://github.com/NWLab7777/Scaler"
target_default_branch: "main"
existing_scaler_repo_or_path: "/workspace"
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
| 발견 기준 커밋은 `e7ebbec7430cd2bc10154d9b09fc21a289637d85`다 | `observed` | `git rev-parse HEAD` |
| 발견 시작 시 저장소 트리에는 `README.md`만 있었다 | `observed` | `git ls-tree -r --name-only HEAD` |
| 기존 README는 Scaler를 Vernier용 공통 지식 그래프로 설명한다 | `observed` | `/workspace/README.md` |
| 기존 구현·스키마·테스트·MCP 설정·배포 구성은 없다 | `observed` | 저장소 파일 탐색 |
| 사용자는 현재 저장소의 NeoKAI Dev Scaler 전환을 지시했다 | `observed` | 2026-08-21 09:37 UTC 사용자 메시지 |
| 설계 입력 패키지 버전은 `0.1.0`이다 | `observed` | 업로드 ZIP의 `package-manifest.json` |
| 현재 Cursor 세션은 GitHub 저장소와 Notion을 읽을 수 있다 | `observed` | Git/CLI와 Notion MCP 최소 읽기 probe |
| Airtable, Miro, 기존 Scaler MCP는 현재 세션에서 사용할 수 없다 | `observed` | MCP tool discovery 결과 |
| 이번 단계의 외부 쓰기는 0건이다 | `observed` | Phase 0 실행 기록 |

## Inferred

| 주장 | 상태 | 근거와 제한 |
|---|---|---|
| 전환은 기존 코드 확장이 아니라 greenfield 구현에 가깝다 | `inferred` | 재사용할 코드나 데이터 모델이 없음 |
| 현재 저장소 안에서 별도 Dev Scaler 서비스로 구축할 수 있다 | `inferred` | 사용자의 인플레이스 전환 결정; 실제 workspace 구조는 스택 결정 후 확정 |
| 외부 connector보다 GitHub + ContextPacket + RunReceipt 수직 슬라이스를 먼저 구현해야 한다 | `inferred` | 업로드 제품 브리프와 연결 우선순위 |
| 기존 README의 Vernier 설명은 전환 과정에서 교체되어야 한다 | `inferred` | 사용자 전환 결정과 현재 README의 제품 정체성이 불일치 |

## Proposed

다음은 현재 구현이 아니라 검토 대상 설계다.

- GitHub: 코드와 버전 관리 설계 산출물의 기준점
- Dev Scaler Ledger: provenance, 상태 전환, 승인, ContextPacket, RunReceipt, binding의 기준점
- Airtable: NeoKAI 메타 설계 레지스트리
- Notion: 선택된 장문 기획·리서치 문서의 source/projection
- Miro: 선택된 아이디어·관계 시각화 source/projection
- NeoKAI Runtime: Dev Scaler와 코드·DB·비밀값·배포·권한이 분리된 별도 시스템

핵심 엔터티, 상태 모델 및 MCP 도구 목록은 업로드 패키지에서 가져온 `proposed + candidate` 계약이다. Phase 1 ADR 검토 전에는 승인된 아키텍처로 해석하지 않는다.

## Unknown / Deferred

| 항목 | 상태 | 다음 확인 시점 |
|---|---|---|
| 구현 언어와 프레임워크 | `deferred` | 사용자가 스택 결정을 재개할 때 |
| 원장 데이터베이스와 로컬 개발 방식 | `deferred` | 구현 스택 결정 시 |
| 원격 MCP 배포 대상과 도메인 | `deferred` | Phase 5 이전 |
| Grok Bot 인증·transport·GitHub 권한 | `deferred` | Grok 연결 결정 재개 시 |
| Airtable base/table의 현재 스키마 | `deferred` | Airtable read-only 연결 후 |
| Notion parent/page allowlist | `deferred` | Notion connector 단계 전 |
| Miro team/board/frame | `deferred` | Miro connector 단계 전 |
| actor identity 공급자 | `unknown` | Phase 1 권한 ADR 전 |
| 인간 승인 표면 | `unknown` | Phase 1 권한 ADR 전 |
| provenance·감사 로그 보존 기간 | `unknown` | 운영 정책 결정 시 |
| NeoKAI 제품 저장소와 실제 배포 경계 | `unknown` | NeoKAI 대상 정보가 제공될 때 |

## 구현 상태

```text
제품 브리프/논리 계약 입력       observed
Phase 0 저장소 발견             completed
Phase 0 문서                    candidate
Phase 1 아키텍처 ADR             not_started
핵심 원장                       not_started
ContextPacket                   not_started
RunReceipt                      not_started
MCP 서버                        not_started
외부 connector adapter          not_started
원격 배포                       not_started
Grok Bot 실제 연결              not_started
승인 기반 projection            not_started
```

문서 작성이나 테스트 계획이 존재한다는 이유만으로 구현·배포·효과 검증을 완료 상태로 표시하지 않는다.

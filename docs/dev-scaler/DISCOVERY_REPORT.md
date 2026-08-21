# NeoKAI Dev Scaler 발견 보고서

## 문서 상태

- 조사 시각: 2026-08-21 UTC
- 허용 단계: `PHASE_0_DISCOVERY_ONLY`
- epistemic status: `observed`와 `inferred`를 항목별 표기
- governance status: `candidate`
- 기준 커밋: `e7ebbec7430cd2bc10154d9b09fc21a289637d85`
- 작업 브랜치: `cursor/phase0-dev-scaler-6e38`

## 요약

현재 `NWLab7777/Scaler` 저장소의 기준 커밋에서는 README 한 개만 관찰했다. 기존 원장, 상태 모델, MCP 서버, 데이터베이스, 테스트 또는 배포 구성에 해당하는 파일은 관찰하지 못했다. 따라서 현재 증거만으로 재사용 가능한 구현 코드가 없으며 greenfield 구현에 가깝다는 판단은 `inferred`다. 사용자는 2026-08-21 대화에서 이 저장소를 별도 저장소로 분기하지 않고 **NeoKAI Dev Scaler로 전환**하도록 지시했다.

업로드된 설계 패키지는 Dev Scaler를 NeoKAI 제품 런타임과 분리된 내부 개발 제어면으로 정의한다. 이 패키지의 논리 계약과 권한 경계는 재사용 후보지만, 아직 구현되었거나 인간이 개별 아키텍처 결정으로 승인한 상태는 아니다.

## 조사한 저장소

### 직접 읽은 경로

| 경로 | 관찰 결과 |
|---|---|
| `/workspace/README.md` | Vernier 내부 직원을 위한 공통 지식 그래프 서비스라는 기존 Scaler 설명만 존재 |
| `/workspace/AGENTS.md` | 없음 |
| 상위 경로의 `AGENTS.md` | 없음 |
| `CONTRIBUTING*`, `SECURITY*` | 없음 |
| 패키지·워크스페이스 매니페스트와 잠금 파일 | 없음 |
| `.env*`, `.cursor/rules`, MCP 설정 | 없음 |
| `docs`, ADR, 스키마, 마이그레이션, API/MCP 코드, 테스트 | 조사 시작 시점에는 없음 |

### Git 관찰

- 저장소: `https://github.com/NWLab7777/Scaler`
- 가시성: private
- 기본 브랜치: `main`
- 기준 커밋: `e7ebbec7430cd2bc10154d9b09fc21a289637d85`
- 기준 트리: `README.md` 한 개
- 최근 이력: `2d8ca32`, `6c4b81b`, `e7ebbec`; 모두 README 이력
- 발견 시작 시 작업 트리: clean
- 근거: 로컬 `git status`, `git log`, `git ls-tree`, `gh repo view` 읽기 결과

## 조사한 입력 패키지

업로드 파일:

```text
neokai-dev-scaler-cursor-prompt-package_ca07.zip
sha256:815be1ec52fbba1e6d850446011849b1411687c991a82f0f759d5f16170bf9cc
```

패키지 매니페스트 버전은 `0.1.0`이며 다음 구성원을 읽었다.

- `README.md`
- `00_MASTER_CURSOR_PROMPT.md`
- `01_PRODUCT_BRIEF.md`
- `02_ARCHITECTURE_AND_AUTHORITY.md`
- `03_CONTEXT_AND_DATA_CONTRACTS.md`
- `04_CONNECTOR_PLAYBOOK.md`
- `05_PHASE_PROMPTS.md`
- `06_ACCEPTANCE_AND_MANUAL_QA.md`
- `07_OPEN_DECISIONS.md`
- `08_CURRENT_CONNECTIVITY_FINDINGS.md`
- `.cursor/rules/neokai-dev-scaler.mdc`
- `AGENTS.md.template`
- `package-manifest.json`

패키지에서 관찰한 핵심 계약:

1. Dev Scaler는 NeoKAI 제품 런타임과 코드, 데이터베이스, 비밀값, 배포 및 권한을 분리한다.
2. `epistemic_status`와 `governance_status`를 독립적으로 보존한다.
3. 외부 정보와 AI 산출물은 `source` 또는 `candidate`로 시작한다.
4. AI actor는 승인, 거절, 공식 승격 또는 provenance의 물리 삭제를 할 수 없다.
5. `ContextPacket`은 임무별 최소 맥락, 저장소 커밋, 만료, 허용·금지 동작을 고정한다.
6. `RunReceipt`는 입력 패킷, 행동, 산출물, 검증, 실패와 다음 상태를 append-only로 남긴다.
7. 첫 수직 슬라이스는 GitHub 한 작업을 `Mission -> ContextPacket -> RunReceipt`로 연결하고 외부 표면에는 쓰지 않는다.

이 계약들은 업로드 패키지에서 관찰한 `proposed` 설계이며 현재 구현 사실이 아니다.

## 연결 도구 발견 결과

| 시스템 | 상태 | 관찰 근거 |
|---|---|---|
| GitHub | `confirmed_read` / MCP는 `unavailable` | 로컬 Git과 `gh repo view`로 현재 저장소 메타데이터를 읽음. GitHub MCP live discovery는 오류. 인증 actor의 사용자 API 조회는 403이라 실제 사용자 권한 범위는 미확인 |
| Notion | `confirmed_read` | hosted MCP에서 workspace와 현재 actor를 확인하고 `NeoKAI Dev Scaler` 최소 검색 1회를 수행 |
| Airtable | `unavailable` | 현재 세션의 MCP 도구 검색 결과 없음 |
| Miro | `unavailable` | 현재 세션의 MCP 도구 검색 결과 없음 |
| 기존 Scaler MCP | `unavailable` | 현재 세션의 MCP 도구 검색 결과 없음; 저장소에도 구현 없음 |

Notion 검색은 NeoKAI 제품 설명을 담은 `새 페이지` 한 건을 반환했다. Dev Scaler 명세라는 증거가 없으므로 원장 또는 승인된 설계로 채택하지 않았다.

외부 쓰기 도구는 호출하지 않았다. 도구 목록에 쓰기 기능이 보이더라도 실제 권한, 안전성 또는 공식성의 증거로 간주하지 않는다.

## 기존 Scaler 재사용 평가

### 관찰된 재사용 후보

- `Scaler`라는 공동 지식 체계의 제품 의도
- 업로드 패키지의 출처·상태·권한·컨텍스트·실행 증거에 관한 논리 계약
- 기존 저장소와 Git 이력

### 기준 커밋에서 구현 재사용 대상을 관찰하지 못한 영역

- 애플리케이션 코드
- 데이터 모델과 마이그레이션
- MCP 도구 또는 connector adapter
- 인증·승인 표면
- 테스트·CI·배포 구성

위 목록은 과거 어느 시점에도 구현이 존재하지 않았다는 증거가 아니다. 현재 기준 커밋과 관찰 가능한 Git 이력에서 재사용 구현을 찾지 못했다는 뜻이다. 이 근거에 따라 전환은 기존 구현의 리팩터링보다, 현재 저장소 안에서 provenance를 보존하며 시작하는 greenfield 구현에 가깝다고 `inferred`한다.

## 설계 노드 재사용 점검

```text
[설계 노드 재사용 점검]
- 제안 대상: ContextPacket, RunReceipt, 인간 승인 경계를 포함한 Dev Scaler 최소 원장
- Nodes 검색 결과: unavailable — 현재 Airtable MCP 연결 없음
- 관련 Node Usages / Edges: unavailable
- 판단: 동일 재사용/특수화/신규 노드 판정 보류
- 영향 범위: 핵심 도메인 모델, MCP 계약, 승인 정책, 향후 connector binding
- Airtable 변경 제안: 없음
- 사용자 승인: 미요청
```

## 위험

1. 구현 스택과 배포 대상이 연기되어 Phase 2의 실제 소스 경로와 운영 모델을 확정할 수 없다.
2. 승인 UI/CLI와 actor identity 공급자가 정해지지 않아 인간 승인 경계를 구현할 수 없다.
3. Airtable 스키마를 재검증하지 못해 DesignNode 중복 여부를 판단할 수 없다.
4. Miro와 Notion의 allowlist가 없어 전체 workspace 탐색을 기본값으로 삼아서는 안 된다.
5. Grok Bot 원격 MCP의 현재 인증·transport 기능은 실제 probe 전까지 미확인이다.
6. 저장소에 보안 정책, CI, 의존성 관리 또는 비밀값 관례가 없다.
7. NeoKAI 제품 저장소·데이터와의 분리 경계가 문서 제안일 뿐 배포 수준에서 검증되지 않았다.

## Phase 0에서 수행하지 않은 작업

- 런타임 코드 또는 데이터베이스 구현
- 패키지·의존성 선택
- 마이그레이션과 배포
- Airtable, Miro, Notion, GitHub 원격 객체의 생성·수정·삭제
- AI에 의한 승인 또는 공식 상태 승격

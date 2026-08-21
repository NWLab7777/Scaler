# NeoKAI Dev Scaler 커넥터 기능 행렬

## 문서 상태

- 조사 시각: 2026-08-21 UTC
- epistemic status: 항목별 `observed` 또는 `unknown`
- governance status: `candidate`
- 원칙: 도구 노출, 인증 성공, 권한 보유와 공식 승인 권한을 서로 구분한다.

> 이 행렬은 Phase 0 연결 관찰의 역사적 snapshot이다. Phase 1 이후 connector write, deployment, restore와 remote MCP capability는 `deferred`이며, 일반 인간 승인은 이를 활성화하지 않는다. 별도 결정·구현·검증으로 `enabled`가 되기 전까지 모두 거절한다.

## 상태 정의

| 상태 | 의미 |
|---|---|
| `confirmed_read` | 현재 세션에서 최소 읽기 호출을 실제 수행 |
| `implementation_observed` | 저장소 브랜치에서 코드·계약·테스트를 직접 확인 |
| `historical_evidence` | 과거 배포·실행 관측 문서가 있으나 현재 상태를 재검증하지 않음 |
| `advertised_unverified` | 도구 목록에는 있으나 실제 호출 또는 권한을 확인하지 않음 |
| `unavailable` | 현재 세션에서 사용할 수 있는 도구가 없음 |
| `auth_required` | 도구는 있으나 인증이 필요함 |
| `deferred` | 사용자가 이후 단계로 결정을 연기함 |
| `forbidden_phase_0` | Phase 0 권한 계약상 호출하지 않음 |

## 현재 Cursor 세션의 커넥터

| 시스템 | Tool discovery | Actor/권한 확인 | 최소 읽기 | 후보 쓰기 | 외부 쓰기 | 승인 |
|---|---|---|---|---|---|---|
| GitHub MCP | `unavailable` — live discovery 오류 | MCP 기준 미확인 | 미수행 | 미확인 | `forbidden_phase_0` | 해당 없음 |
| 로컬 Git/GitHub CLI | 사용 가능 | CLI account label은 확인했으나 authenticated-user API는 403; 상세 repository permission 미확인 | `confirmed_read`: private 저장소, `main`과 `ai-development` 조회 | 저장소 branch 작업은 별도 작업 계약 | connector 쓰기 `forbidden_phase_0` | AI 승인 금지 |
| Notion hosted MCP | 사용 가능 | workspace와 현재 person actor 확인 | `confirmed_read`: `NeoKAI Dev Scaler` workspace 검색 1회 | 도구는 노출되나 호출하지 않음 | `forbidden_phase_0` | 승인 원장 아님 |
| Airtable MCP | `unavailable` | 미확인 | 미수행 | 미확인 | `forbidden_phase_0` | 승인 원장 아님 |
| Miro MCP | `unavailable` | 미확인 | 미수행 | 미확인 | `forbidden_phase_0` | 승인 원장 아님 |
| 기존 Scaler MCP | 현재 세션 `unavailable` | `ai-development`에 Auth/Actor binding 구현 | 현재 세션 미수행 | candidate-only proposal 구현 | 공식 승격 도구 없음 | CEO/CTO 등 Vernier 인간 역할 전용 경로 구현 |

### GitHub 읽기 근거

- 로컬 저장소 URL, branch, commit과 파일 트리를 읽었다.
- `gh repo view`로 저장소 이름, private 가시성과 default branch를 확인했다.
- GitHub MCP 자체는 서버 오류 상태였으므로 MCP 기능을 CLI 기능과 동일시하지 않는다.
- open issue/PR, branch protection, required checks와 actor의 세부 permission은 확인하지 않았다.

### Notion 읽기 근거

- Notion MCP는 ready 상태였다.
- workspace와 person actor identity를 확인했다.
- workspace 범위 검색 1회에서 NeoKAI 제품 설명 페이지 한 건을 관찰했다.
- 해당 페이지가 Dev Scaler 기준 문서라는 증거가 없어 source 또는 approved context로 등록하지 않았다.
- create/update 도구가 노출되어 있지만 쓰기 권한과 안전성은 실제로 검증하지 않았다.

### 기존 Scaler MCP 구현

`origin/ai-development:supabase/functions/scaler-mcp/index.ts`에서 원격 MCP 구현을 확인했다. 서버는 다음 15개 도구를 노출한다.

| 영역 | 도구 |
|---|---|
| 승인 지식 조회 | `search_approved_knowledge` |
| Query grant | `request_query_grant`, `review_query_grant`, `confirm_query_grant` |
| U02 policy | `review_u02_policy_candidate`, `request_u02_policy_approval`, `review_u02_policy_approval`, `confirm_u02_policy_approval` |
| Proposal grant | `request_proposal_grant`, `review_proposal_grant`, `confirm_proposal_grant` |
| 후보 지식 | `submit_knowledge_proposal`, `list_my_knowledge_proposals`, `review_knowledge_proposal`, `consent_knowledge_proposal` |

관찰한 경계:

- Bearer token을 Supabase Auth에 재검증하고 `actor_auth_bindings`로 Scaler Actor에 연결한다.
- OAuth 성공만으로 query/proposal 권한이 생기지 않는다.
- proposal grant는 `candidate_only`이고 self-approval을 거부한다.
- consent는 exact payload hash를 요구하며 `candidate -> proposed`만 수행한다.
- 공식 지식 승인·승격 도구는 MCP에 없다.
- `verify_jwt=false`이므로 Edge Function 자체 token 검증이 중요한 보안 경계다.
- candidate 원문 저장에 service-role private Storage 쓰기를 사용한다.

`docs/evidence/*`에는 Supabase/Vercel 배포 관측이 있지만 이번 Cursor 세션에서 실제 MCP login이나 도구 호출을 수행하지 않았다. 따라서 현재 연결 상태는 `historical_evidence`, 코드 상태는 `implementation_observed`로 분리한다.

### 기존 Notion collector

`ai-development`에는 allowlist 기반 read-only `notion-collector`가 있다. 이는 현재 연결된 Notion hosted MCP와 별개 구성이다. 과거 25페이지 ingest evidence가 있으나 현재 allowlist·배포·데이터 상태는 재검증하지 않았다.

### Airtable, Miro

현재 MCP catalog 검색에서 도구를 찾지 못했고 `ai-development`에도 adapter 구현을 확인하지 못했다. 이를 서비스 자체의 실패로 단정하지 않고 `unavailable`로 기록한다. 패키지에 기재된 Airtable base/table ID는 과거 관찰값이며 재연결 후 스키마를 다시 읽어야 한다.

## 클라이언트별 현재 확인 수준

| 클라이언트 | Dev Scaler 읽기 | 후보 쓰기 | RunReceipt | 외부 쓰기 | 승인·공식 승격 | 현재 근거 |
|---|---|---|---|---|---|---|
| Cursor | 기존 Scaler MCP는 현재 미연결 | 기존 MCP candidate 경로는 구현됐으나 미검증 | 통합 receipt 미구현 | Phase 0 금지 | 금지 | 현재 작업 클라이언트와 branch code |
| Grok Bot | `deferred` | `deferred` | `deferred` | 기본 금지 제안 | 금지 | 실제 연결 probe 없음 |
| ChatGPT Desktop | 미확인 | 미확인 | 미확인 | 기본 금지 제안 | 금지 | NeoKAI 패키지 조사 스냅샷만 존재 |
| Codex CLI | 기존 Scaler MCP 연결 가이드와 historical evidence 존재 | candidate/proposed 경로 구현 | 통합 receipt 미구현 | 기본 금지 | 공식 승격 도구 없음 | `docs/team-mcp-guide.md`, `docs/evidence/*` |
| Claude Max | 기존 Scaler custom connector 가이드와 historical evidence 존재 | candidate/proposed 경로 구현 | 통합 receipt 미구현 | 기본 금지 | 공식 승격 도구 없음 | `docs/team-mcp-guide.md`, `docs/evidence/*` |
| Human approval UI/CLI | Vernier Auth onboarding과 domain별 승인 RPC 구현 | 구현 | domain별 evidence 존재 | NeoKAI용 미구현 | Vernier CEO/CTO 경로만 구현 | branch code와 evidence |

## 목표 capability profile

다음은 구현 후 검증할 제안이며 현재 기능이 아니다.

| 클라이언트 | Allow | Conditional | Deny |
|---|---|---|---|
| Cursor | approved context read, candidate, artifact binding, receipt | 사용자가 지정한 Git branch/PR 작업과 승인된 projection | approve, reject, provenance delete |
| Grok Bot | assigned context read, candidate, artifact binding, receipt | 지정 branch/PR 작업 | approve, reject, direct Airtable/Notion/Miro write |
| ChatGPT/Codex | approved context read | 명시적으로 열린 candidate 생성 | approve, external write, provenance delete |
| Human actor | read, candidate, approval request 처리 | exact target/version에 대한 외부 쓰기 승인 | 정책상 금지된 데이터 접근 |

## 이후 최소 probe

사용자가 연기한 연결 결정을 재개할 때 각 클라이언트·커넥터마다 다음 순서를 별도로 수행한다.

1. 도구 목록과 transport 확인
2. `whoami`와 실제 scope 확인
3. 가장 작은 읽기 호출 1회
4. confirmed/unconfirmed 기능 기록
5. sandbox 대상과 정확한 diff를 제시
6. 사용자 승인 후에만 작은 쓰기 1회
7. 재조회와 RunReceipt 기록

클라이언트 하나의 MCP 설정이 다른 클라이언트에 자동으로 공유된다고 가정하지 않는다.

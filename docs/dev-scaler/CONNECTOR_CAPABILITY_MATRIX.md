# NeoKAI Dev Scaler 커넥터 기능 행렬

## 문서 상태

- 조사 시각: 2026-08-21 UTC
- epistemic status: 항목별 `observed` 또는 `unknown`
- governance status: `candidate`
- 원칙: 도구 노출, 인증 성공, 권한 보유와 공식 승인 권한을 서로 구분한다.

## 상태 정의

| 상태 | 의미 |
|---|---|
| `confirmed_read` | 현재 세션에서 최소 읽기 호출을 실제 수행 |
| `advertised_unverified` | 도구 목록에는 있으나 실제 호출 또는 권한을 확인하지 않음 |
| `unavailable` | 현재 세션에서 사용할 수 있는 도구가 없음 |
| `auth_required` | 도구는 있으나 인증이 필요함 |
| `deferred` | 사용자가 이후 단계로 결정을 연기함 |
| `forbidden_phase_0` | Phase 0 권한 계약상 호출하지 않음 |

## 현재 Cursor 세션의 커넥터

| 시스템 | Tool discovery | Actor/권한 확인 | 최소 읽기 | 후보 쓰기 | 외부 쓰기 | 승인 |
|---|---|---|---|---|---|---|
| GitHub MCP | `unavailable` — live discovery 오류 | MCP 기준 미확인 | 미수행 | 미확인 | `forbidden_phase_0` | 해당 없음 |
| 로컬 Git/GitHub CLI | 사용 가능 | CLI account label은 확인했으나 authenticated-user API는 403; 상세 repository permission 미확인 | `confirmed_read`: private `NWLab7777/Scaler`, default `main`, HEAD/tree 조회 | Dev Scaler 후보 저장소가 아직 없음 | `forbidden_phase_0` | AI 승인 금지 |
| Notion hosted MCP | 사용 가능 | workspace와 현재 person actor 확인 | `confirmed_read`: `NeoKAI Dev Scaler` workspace 검색 1회 | 도구는 노출되나 호출하지 않음 | `forbidden_phase_0` | 승인 원장 아님 |
| Airtable MCP | `unavailable` | 미확인 | 미수행 | 미확인 | `forbidden_phase_0` | 승인 원장 아님 |
| Miro MCP | `unavailable` | 미확인 | 미수행 | 미확인 | `forbidden_phase_0` | 승인 원장 아님 |
| 기존 Scaler MCP | `unavailable` | 구현과 연결 모두 없음 | 미수행 | 불가능 | 불가능 | 불가능 |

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

### Airtable, Miro, Scaler

현재 MCP catalog 검색에서 도구를 찾지 못했다. 이를 서비스 자체의 실패로 단정하지 않고 `unavailable`로 기록한다. 패키지에 기재된 Airtable base/table ID는 과거 관찰값이며 재연결 후 스키마를 다시 읽어야 한다.

## 클라이언트별 현재 확인 수준

| 클라이언트 | Dev Scaler 읽기 | 후보 쓰기 | RunReceipt | 외부 쓰기 | 승인·공식 승격 | 현재 근거 |
|---|---|---|---|---|---|---|
| Cursor | 미구현 | 미구현 | 미구현 | Phase 0 금지 | 금지 | 현재 작업 클라이언트만 관찰 |
| Grok Bot | `deferred` | `deferred` | `deferred` | 기본 금지 제안 | 금지 | 실제 연결 probe 없음 |
| ChatGPT Desktop | 미확인 | 미확인 | 미확인 | 기본 금지 제안 | 금지 | 패키지의 공식 문서 조사 스냅샷만 존재 |
| Codex Desktop/CLI | 미확인 | 미확인 | 미확인 | 기본 금지 제안 | 금지 | 패키지의 공식 문서 조사 스냅샷만 존재 |
| Human approval UI/CLI | 미구현 | 미구현 | 해당 가능 | 미구현 | 미구현 | 승인 표면 미결정 |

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

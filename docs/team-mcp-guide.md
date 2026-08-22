# Scaler MCP 팀 사용 설명서

> **VERNIER LEGACY — NeoKAI 연결 금지.** 이 문서는 `ai-development@5a4a630...`의 역사적 사용 자료다. 아래 endpoint, account, grant와 approval workflow는 NeoKAI에 승인되지 않았으며 호출하거나 재사용하면 안 된다. NeoKAI remote MCP와 connector는 `deferred`다.

## 1. 무엇이 연결되는가

Scaler의 운영 MCP 주소는 다음 하나입니다.

```text
https://hdqqfodlmiratsgohaft.supabase.co/functions/v1/scaler-mcp
```

Codex와 Claude는 같은 서버와 같은 PostgreSQL 권한 체계를 사용합니다. 클라이언트가
달라도 제출자, Supabase Auth 사용자, Auth 세션, 권한 grant, 원문 해시,
`SourceRevision`, `SourceSpan`이 함께 기록됩니다.

- Codex 에이전트: ChatGPT Business 없이 원격 MCP의 조회·제안 도구를 호출할 수 있습니다.
- Claude Max: 개인 계정의 custom connector로 같은 원격 MCP를 연결할 수 있습니다.
- ChatGPT 일반 대화의 custom MCP 쓰기는 이 운영 경로의 전제 조건이 아닙니다.

각 구성원은 반드시 자신의 Supabase Auth 계정과 자신의 OAuth 세션을 사용합니다.
비밀번호, callback URL, access token, refresh token을 다른 구성원에게 전달하거나 문서,
이슈, 채팅에 붙여 넣지 않습니다.

## 2. 최초 준비

다음 조건이 모두 충족되어야 합니다.

1. Supabase Auth 초대를 수락하고 비밀번호 설정을 완료합니다.
2. 보안 담당자가 해당 Auth 사용자를 실제 팀원의 Scaler `Actor`에 연결했는지 확인합니다.
3. 대표 역할은 CEO 또는 CTO, 도메인 역할은 현재 보안 담당자로 구분합니다.
4. OAuth 로그인 화면의 앱 이름이 `Scaler`, 돌아갈 주소가 사용 중인 MCP 클라이언트인지 확인합니다.

OAuth 연결 성공은 로그인과 전송 성공만 의미합니다. 조회 또는 제안 권한이 자동으로
생기지는 않습니다.

## 3. Codex에 연결

각 팀원이 자기 Mac의 터미널에서 한 번씩 실행합니다.

```sh
codex mcp add scaler --url https://hdqqfodlmiratsgohaft.supabase.co/functions/v1/scaler-mcp
codex mcp login scaler --scopes email
codex mcp get scaler
```

브라우저에서 본인의 Vernier 팀 Auth 계정으로 로그인하고 연결 요청을 승인합니다.
Codex를 새로 시작한 다음 다음과 같이 확인합니다.

```text
Scaler의 list_my_knowledge_proposals를 limit 1로 호출하고 결과를 보여줘.
```

`my_candidate_and_proposed_knowledge` 응답이 나오면 연결, OAuth, Actor binding이 모두 동작한 것입니다.
다른 사람의 계정으로 로그인했거나 `authenticated Supabase user is not bound`가 나오면
제안 권한을 요청하지 말고 보안 담당자에게 Actor binding부터 확인받습니다.

## 4. Claude Max에 연결

Anthropic의 현재 custom connector 절차를 사용합니다.

1. Claude에서 `Customize` → `Connectors`로 이동합니다.
2. `+` → `Add custom connector`를 선택합니다.
3. 이름은 `Scaler`, Remote MCP URL은 이 문서의 운영 주소를 입력합니다.
4. 별도의 Client ID와 Client Secret은 입력하지 않고 `Add`를 누릅니다.
5. 본인의 Vernier 팀 Auth 계정으로 로그인하고 OAuth 요청을 승인합니다.
6. 새 대화의 왼쪽 아래 `+` → `Connectors`에서 `Scaler`를 켭니다.
7. `list_my_knowledge_proposals(limit=1)` 호출을 요청해 연결을 확인합니다.

Scaler 서버가 업데이트된 뒤 Claude가 예전 도구 이름만 보이면 연결을 삭제하지 않습니다.
`Settings` → `Connectors` → `Scaler` → `…` → `Refresh tool list`를 누른 뒤 새
대화를 시작합니다. U02 Auth 경로 배포 후 정상 목록은 읽기 전용 7개와 쓰기 8개이며,
`Review an exact candidate before consent`와 `Consent one exact candidate to proposed`가
포함되어야 합니다. 대표 계정에는 `Review the exact U02 policy candidate`도 보여야
합니다. 항목이 없으면 서버 연결이 아니라 Claude의 도구 캐시가 오래된
상태입니다.

Claude의 도구 권한은 기본 `승인 필요`로 유지합니다. 특히 후보 제출과 항목별 동의를
`항상 허용`으로 바꾸지 않습니다. 검증이나 실제 작업 때 필요한 정확한 도구만
`한 번만 허용`합니다.

Claude의 connector는 Anthropic의 클라우드에서 Scaler로 접속합니다. 로컬 서버 주소나
`localhost`를 등록하면 안 됩니다. connector를 제거한 뒤 다시 추가하면 OAuth도 다시
확인합니다.

## 5. U02 보존·백업 정책 승인

이 경로는 일반 지식 후보나 제안 권한과 분리된 대표 전용 경로입니다. 후보 ID는
`e16ae96c-a53b-4fdf-9846-af726aa3528c`입니다.

1. CEO가 `review_u02_policy_candidate(candidate_id)`를 호출해 전체 정책,
   `candidate_payload_hash`, 보존 문서 SHA-256, 백업 문서 SHA-256을 확인합니다.
2. CEO가 자신의 세션에서 `request_u02_policy_approval`을 호출합니다. 반드시 직전
   검토 응답의 `candidate_payload_hash`를 입력합니다.
3. CEO가 `review_u02_policy_approval(request_id)`을 다시 호출하고 같은 해시로
   `confirm_u02_policy_approval(..., decision=approve, ...)`을 호출합니다.
4. CTO가 자신의 별도 계정·OAuth 세션에서 같은 `request_id`를 검토하고 같은 해시로
   승인합니다.
5. 응답에서 `approvals_received=2`, `finalized=true`,
   `official_policy_created=true`,
   `u02_closure_evidence_created_by_this_workflow=false`,
   `u02_closure_evidence_exists=false`인지 확인합니다.

첫 승인, 채팅으로 전달한 “승인” 문구, 관리자 SQL, 같은 계정의 두 번째 호출은 대체
증거가 아닙니다. 거절이나 1시간 만료 뒤에는 새 요청부터 시작해야 합니다. 두 번째
승인이 성공해도 실제 DB·Storage 백업, 오프사이트 readback, U02 폐쇄는 아직 남습니다.

## 6. 제안 권한 받기

지식 제안은 2단계입니다. 요청만으로는 아무것도 쓸 수 없습니다.

### 6.1 요청자

Codex 또는 Claude에 다음과 같이 요청합니다.

```text
Scaler의 request_proposal_grant를 사용해 7일짜리 candidate-only 제안 권한을 요청해줘.
사유는 이번 주 회의와 검증 결과를 원문 출처와 함께 후보 지식으로 제출하기 위해서야.
```

반환된 `request_id`, `request_payload_hash`, `approval_deadline`, `valid_to`를 승인자에게
전달합니다. 기본 기간은 7일이며 허용 범위는 1~30일입니다. 승인 요청은 24시간 안에
처리해야 합니다.

### 6.2 승인자

승인자는 자신의 OAuth 세션에서 먼저 `review_proposal_grant(request_id)`를 호출합니다.
다음 범위가 정확한지 확인한 뒤에만 `confirm_proposal_grant`를 호출합니다.

```json
{
  "scope": "candidate_only",
  "importance_min": 30,
  "importance_max": 69,
  "confidentiality_active": false,
  "legal_risk_active": false,
  "edit_restriction_active": false,
  "finance_scope": false,
  "security_scope": false
}
```

- CTO가 요청하면 CEO가 승인합니다.
- CEO가 요청하면 CTO가 승인합니다.
- 그 밖의 팀원이 요청하면 CEO 또는 CTO 한 사람이 승인합니다.
- 누구도 자신의 요청을 스스로 승인할 수 없습니다.
- 승인자는 payload hash와 기간이 요청자가 전달한 값과 같은지 확인합니다.

승인 예시는 다음과 같습니다.

```text
review_proposal_grant로 요청 ID를 먼저 확인해줘. 범위가 candidate_only이고 중요도 30~69,
모든 위험 플래그가 false이며 기간이 맞으면 confirm_proposal_grant로 approve해줘.
사유는 "이번 운영 주기의 저위험 후보 제출 범위를 검토함"으로 기록해줘.
```

## 7. 후보 지식 제출

`submit_knowledge_proposal`은 private Storage에 정확한 원문 JSON을 먼저 저장한 뒤,
동일 해시의 `SourceRevision`과 `SourceSpan`을 만들고 `candidate`를 생성합니다. 성공
응답의 `official_knowledge_changed`는 항상 `false`여야 합니다.

필드:

| 필드 | 규칙 |
| --- | --- |
| `proposal_kind` | `claim`, `relationship`, `plan`, `meeting`, `activity`, `external_signal`, `structure_proposal`, `other` |
| `section_slug` | 소문자 영문으로 시작하는 확장 가능한 분류 키 |
| `title` | 1~300자 |
| `content` | 1~30,000자, 판단 근거와 맥락을 포함 |
| `epistemic_status` | `unknown`, `observed`, `inferred`, `disputed` |
| `importance` | 30~69 |
| `source_note` | 선택 사항, 회의·문서·사람·행사·GitHub 링크 등 원본 맥락 |

초기 Section 권장값은 `blueprint`, `bm`, `product`, `market`, `technology`,
`operations`, `meeting`, `team_activity`, `finance_reference`, `security_research`입니다.
새 분류가 필요하면 기존 값을 억지로 재사용하지 말고 `structure_proposal`로 먼저
제안합니다.

### 회의 기록 예시

```text
submit_knowledge_proposal로 다음 내용을 candidate로 제출해줘.
kind=meeting, section_slug=meeting, importance=55, epistemic_status=observed.
제목은 "7월 27일 AI 보안 제품 회의".
본문에는 시간, 참가자, 결정된 내용, 보류된 내용, 다음 행동과 담당자를 구분해 적고,
source_note에는 원본 회의록 위치를 적어줘.
```

### Plan A/B 예시

Plan A와 Plan B는 서로 덮어쓰지 않고 각각 별도 `plan` 후보로 제출합니다. 비교 실험이나
조합 판단은 별도 `relationship` 또는 `claim` 후보로 연결합니다.

```text
Plan A를 kind=plan, section_slug=blueprint로 제출해줘. 현재 검증 가설, 대상 고객,
기능·프로세스, 성공 지표, 중단 조건, 근거 출처를 본문에 포함하고 importance=60으로 해줘.
공식 청사진으로 승격하지는 마.
```

제출 후 `list_my_knowledge_proposals`로 ID, 제목, `candidate` 상태, 출처 revision을 다시
확인합니다. 이 단계는 사용자와 에이전트가 정리한 내용을 원문이 보존된 후보로 저장할
뿐이며, 제안 검토 또는 공식 승격을 뜻하지 않습니다.

## 8. 항목별 동의로 candidate를 proposed로 전환

에이전트는 후보를 만든 뒤 곧바로 전환하면 안 됩니다. 먼저
`review_knowledge_proposal(proposal_id)`를 호출하고 다음 내용을 사용자에게 그대로
요약해 확인받습니다.

- 제목과 본문 전체의 의미
- 원본 위치와 `SourceRevision`
- `epistemic_status`, 중요도, 모든 위험 플래그
- `proposal_payload_hash`와 `review_snapshot_hash`
- 현재 상태가 `candidate`이고 공식 지식은 바뀌지 않는다는 점

사용자가 **이 항목의 정확한 내용**에 동의한 경우에만 에이전트가
`consent_knowledge_proposal(proposal_id, expected_payload_hash, rationale)`를 호출합니다.
이 동의는 로그인한 소유자와 세션, 검토 스냅샷, 원문 해시를 하나로 묶고 상태를
`proposed`로만 바꿉니다. 포괄적인 “앞으로 알아서 올려” 동의, 다른 항목에 대한 동의,
해시가 바뀐 항목에는 재사용할 수 없습니다. 같은 해시의 중복 호출은 새 증거를 만들지
않습니다.

`proposed`도 공식 지식이 아닙니다. 공식 청사진으로 승격하려면 향후 별도의 인간 검토와
대표·도메인 승인 절차를 거쳐야 하며, 현재 MCP에는 그 도구가 없습니다.

## 9. 외부 앱에서 들어오는 정보

Notion, Discord, Figma, GitHub에서 팀원과 에이전트가 내용을 볼 수 있다는 사실만으로는
Scaler 수집을 승인한 것이 아닙니다. 각 연결은 다음 두 조건을 모두 충족해야 합니다.

1. 정확한 워크스페이스·데이터베이스·채널·프로젝트 범위가 사람의 승인을 받는다.
2. 그 범위 안에서도 `Scaler 수집=true`, 지정 채널 또는 봇 멘션, `[SCALER]` 같은
   명시적인 캡처 표식이 있는 항목만 읽는다.

수집 후 처리 규칙은 다음과 같습니다.

| 상태 | 처리 |
| --- | --- |
| 중요도 미평가 | 원문 `SourceRevision`만 보존하거나 격리, 후보 자동 생성 금지 |
| 사전 승인된 저위험 범위 | 중요도 30~49의 임시 `candidate`까지만 생성 가능 |
| 기밀·법무·개인정보·보안 비밀 의심 | 격리하고 담당자에게 알림, 지식 전환 금지 |

외부 앱 경로는 “승격”이 아니라 **수집과 후보 추출**입니다. MCP 대화 경로의 항목별
동의만 `candidate → proposed`를 만들며, 두 경로 모두 공식 지식 승격과 분리됩니다.
현재 코드는 이 경계를 강제하는 데이터 계약까지만 제공하며 Discord·Figma·GitHub
수집기는 아직 배포하지 않았습니다. Notion은 계속 읽기 전용이고 수정하지 않습니다.

## 10. 이 도구로 제출하면 안 되는 것

일반 후보 도구는 다음 데이터를 받을 수 없도록 제한되어 있습니다.

- 중요도 70~100의 핵심 청사진·경영 판단
- 기밀 자료와 개인정보
- 법적 위험이 있는 자료
- 수정 제한이 필요한 자료
- 회계 원장, 결산 수치, 지급·계약 원본
- 자격증명, 취약점 세부사항, 운영 보안 비밀

`AI 보안 시장 조사`처럼 주제가 보안인 공개·저위험 자료와 `운영 보안 비밀`은 다릅니다.
후자는 보안 담당자와 별도 승인 경로가 생기기 전까지 MCP로 제출하지 않습니다.

MCP에는 공식 지식 승인 도구가 없습니다. 후보를 공식 청사진, 공식 회계, 공식 법무,
공식 보안 지식으로 승격하는 작업은 계속 인간 검토와 별도 거버넌스 전환을 요구합니다.
Notion은 읽기 전용 원본이며 이 MCP는 Notion을 수정하지 않습니다.

## 11. 문제 발생 시

| 증상 | 확인할 것 |
| --- | --- |
| `Invalid login credentials` | Supabase Dashboard 비밀번호가 아니라 초대받은 Vernier Auth 계정의 비밀번호인지 확인 |
| Actor binding 오류 | 보안 담당자가 `auth.users.id`와 Scaler Actor를 연결했는지 확인 |
| `no active governed candidate proposal grant` | 권한 요청이 승인됐는지, 만료되지 않았는지 확인 |
| self-approval 오류 | CEO와 CTO의 교차승인 규칙에 맞는 다른 계정으로 승인 |
| 중요도 또는 범위 오류 | 30~69의 비기밀·비법적·비제한 후보인지 재분류 |
| Storage 오류 | 재시도하지 말고 운영 담당자에게 intent ID와 시간만 전달; 토큰이나 원문 비밀은 전달하지 않음 |
| Claude에서 도구가 안 보임 | 대화의 connector 목록에서 Scaler가 켜졌는지 확인하고 도구 목록을 새로 고침 |
| Claude가 구형 도구만 표시 | Scaler 커넥터 세부 화면의 `도구 목록 새로 고침` 후 새 대화 시작; 연결 해제는 불필요 |
| U02 candidate hash 오류 | 새로 검토한 응답의 `candidate_payload_hash`를 복사하고 기존 요청과 섞지 않음 |
| U02 승인 창 만료 | 기존 요청을 재사용하지 말고 CEO가 새 요청 생성 |

계정 또는 장치가 의심되면 즉시 Codex/Claude의 Scaler 연결을 제거하고 Supabase Auth
세션을 철회합니다. 현재 proposal grant 자체는 append-only이며 기간 만료 전 직접
변경하지 않습니다. 세션 철회가 즉시 사용을 차단합니다.

## 12. 운영 확인 체크리스트

- [ ] 내 Auth 계정으로 OAuth를 승인했다.
- [ ] `list_my_knowledge_proposals`가 내 Actor 기준으로 응답한다.
- [ ] 권한 요청과 승인에 서로 다른 사람이 참여했다.
- [ ] 승인 전에 exact scope와 payload hash를 검토했다.
- [ ] 제출 내용은 중요도 30~69의 저위험 후보이다.
- [ ] `source_note`에 원본 맥락을 남겼다.
- [ ] 결과가 `candidate`, `official_knowledge_changed=false`이다.
- [ ] 항목별 검토 전에는 `consent_knowledge_proposal`을 호출하지 않았다.
- [ ] 동의할 때 검토한 exact payload hash와 호출 인자가 일치한다.
- [ ] `proposed` 역시 공식 지식이 아님을 확인했다.
- [ ] 공식 지식 승격을 AI에게 요청하지 않았다.
- [ ] U02 승인 시 CEO와 CTO가 별도 Auth 세션에서 동일 candidate hash를 확인했다.
- [ ] U02 정책 생성과 실제 백업·폐쇄 증거를 혼동하지 않았다.
- [ ] Notion을 수정하지 않았다.

Anthropic의 custom connector 설정 기준은 [Get started with custom connectors using remote MCP](https://support.claude.com/en/articles/11175166-get-started-with-custom-connectors-using-remote-mcp),
Supabase Edge Function의 기본 secret 기준은 [Environment Variables](https://supabase.com/docs/guides/functions/secrets)를 참고합니다.

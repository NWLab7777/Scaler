# NeoKAI Dev Scaler 기준 정보 지도

## 문서 상태

- epistemic status: `proposed`
- governance status: `approved_core + deferred_connectors`
- 근거:
  - 업로드된 NeoKAI Dev Scaler 설계 패키지 `0.1.0`
  - `origin/ai-development@5a4a630043213b114be50d4153038799edaa9529`
- 주의: 핵심 기준 정보와 권한 경계는 Phase 1 ADR로 승인됐고 Phase 2A
  legacy 격리가 구현·검증됐다. Phase 2B.1 core ledger는 단일 local
  migration으로 구현됐지만 배포되지 않았다. 외부 connector 대상과
  projection은 아직 구현 또는 승인되지 않았다.

## 기본 원칙

1. 기준 시스템은 정보 종류별로 하나만 지정한다.
2. 다른 시스템의 표현은 source, snapshot 또는 projection으로 취급한다.
3. 외부 source와 AI 산출물은 자동으로 공식 결정이 되지 않는다.
4. `validated`와 `approved`를 별도 상태로 저장한다.
5. 불일치는 조용히 덮어쓰거나 최신 수정 시각만으로 승자를 정하지 않는다.
6. NeoKAI 제품 운영·학생 데이터는 Dev Scaler에 복제하지 않는다.

## 기존 구현 기준점

`ai-development`는 다음 항목의 구현 근거다.

| 정보 | 기존 기준 위치 | 상태 |
|---|---|---|
| 기존 Vernier Scaler 코드·migration·tests | Git `ai-development@5a4a630...` | `observed + adopted_as_git_ancestry` |
| 기존 지식 원장과 승인 전환 | 해당 브랜치의 Supabase migration | `observed` |
| 기존 MCP 도구 계약 | `supabase/functions/scaler-mcp/index.ts` | `observed` |
| 기존 runtime·배포 관측 | `docs/runtime-governance.md`, `docs/evidence/*` | 역사적 evidence |
| NeoKAI 목표 계약 | `docs/dev-scaler/*`와 ADR | 핵심 경계 `approved`, Phase 2A 격리 `implemented`, Phase 2B.1 core `implemented_locally_not_deployed` |

기존 구현은 NeoKAI의 공식 결정 원장이 아니다. Git ancestry와 계약 참고 자료로 채택했지만 DB migration은 historical implementation source다. 특히 `docs/evidence/*`는 특정 시점의 관측이며 현재 운영 상태의 자동 증명이 아니다.

## 기준 시스템

| 정보 종류 | 제안 기준 시스템 | 허용되는 복제·표현 | 충돌 처리 |
|---|---|---|---|
| 소스 코드, 테스트, 마이그레이션 | GitHub 저장소 | 로컬 checkout, ContextPacket의 commit·경로 참조 | 전체 commit SHA와 branch를 재조회 |
| 버전 관리 설계 문서와 ADR | GitHub 저장소 | Notion 요약, Miro 시각화, ContextPacket 발췌 | Git 변경 제안 후 인간 검토 |
| Mission과 개발 작업 범위 | Dev Scaler Ledger | GitHub issue/task binding | scope 차이를 conflict candidate로 표시 |
| Source와 SourceRevision | Dev Scaler Ledger | 외부 원문 링크, 해시, 제한된 발췌 | 새 revision을 append하고 기존 revision 보존 |
| Decision 상태와 전환 | Dev Scaler Ledger | GitHub ADR·Notion 요약의 링크 | 인간 승인 이벤트만 공식 전환으로 인정 |
| 승인·거절·철회 기록 | Dev Scaler Ledger | 외부 시스템의 읽기 전용 요약 | actor와 request version을 검증; 원 이벤트 변경 금지 |
| ContextPacket | Dev Scaler Ledger | 클라이언트별 직렬화 응답 | packet hash, 만료, commit 불일치 시 refresh |
| RunReceipt와 실행 증거 | Dev Scaler Ledger | GitHub check/PR의 링크 또는 요약 | append-only receipt; 실패를 성공으로 덮지 않음 |
| NeoKAI 메타 DesignNode | `deferred` — Airtable 대상 미승인 | 없음 | 대상·scope 승인 전 접근 금지 |
| 긴 기획·리서치·회의 원문 | `deferred` — Notion 대상 미승인 | 없음 | 대상·scope 승인 전 접근 금지 |
| 아이디어 지도·다이어그램 | `deferred` — Miro 대상 미승인 | 없음 | 대상·scope 승인 전 접근 금지 |
| 외부 객체 연결 | Dev Scaler Ledger | 외부 객체에 내부 ID 링크 | `(origin_system, origin_object_id)`와 hash 비교 |
| NeoKAI 제품 운영·학생 데이터 | NeoKAI 제품 시스템 | Dev Scaler로 복제 금지 | 범위 위반으로 차단 |

### Deferred 기준 정보 후보

`Claim`, `Hypothesis`, `Experiment`와 Airtable `DesignNode`는 첫 baseline의 active authority가 아니다. 해당 모듈과 connector가 별도 승인·구현된 뒤에만 Dev Scaler Ledger 또는 지정 외부 레지스트리를 기준 시스템으로 채택할 수 있다.

## 상태 축

### Epistemic status

```text
unknown | observed | inferred | proposed | validated | disputed
```

### Governance status

```text
candidate | proposed | approved | rejected | deferred | superseded | retracted
```

두 축은 독립적이다. 예를 들어 테스트를 통과한 설계는 `validated + proposed`일 수 있고, 과거 승인 결정에 반대 근거가 생기면 `disputed + approved`일 수 있다.

기존 Scaler enum은 목표 계약보다 좁다.

| 축 | 기존 `ai-development` | NeoKAI 목표 |
|---|---|---|
| epistemic | `unknown`, `observed`, `inferred`, `disputed` | 기존 값 + `proposed`, `validated` |
| governance | `candidate`, `proposed`, `approved`, `rejected`, `deferred`, `superseded` | 기존 값 + `retracted` |

목표 enum은 ADR-0003에서 승인됐다. 기존 migration을 수정하지 않고 새 NeoKAI baseline에서 정의하며 테스트로 검증한다.

## Source와 Projection의 최소 식별자

외부 객체 binding은 최소 다음 값을 보존한다.

```text
origin_system
origin_object_id
origin_url
source_revision_hash
last_export_hash
sync_generation
external_updated_at
direction
last_sync_run_id
```

원문 전체 저장은 기본값이 아니다. 필요한 발췌, content hash, 외부 ID/URL, 접근 범위와 revision metadata를 우선한다.

## 충돌 처리 절차

1. 외부 객체를 읽고 `source_revision_hash`와 수정 시각을 계산한다.
2. 같은 hash면 중복 수신으로 기록하고 새 엔터티를 만들지 않는다.
3. `last_export_hash`와 같은 내용이 되돌아오면 sync echo로 처리한다.
4. 마지막 동기화 이후 내부와 외부가 모두 바뀌었으면 `SyncConflict` 후보를 만든다.
5. 양쪽 revision, 출처, 영향 범위와 가능한 해결안을 인간에게 나란히 보여준다.
6. 인간 결정 전에는 어느 쪽도 덮어쓰지 않는다.
7. 삭제는 provenance를 물리 삭제하지 않고 external state와 tombstone 또는 retraction을 append한다.

## 권한 경계

| Actor | 읽기 | 후보 생성 | 외부 쓰기 | 승인·공식 승격 |
|---|---:|---:|---:|---:|
| Cursor agent | 제안상 허용 | 제안상 허용 | 정확한 diff에 대한 인간 승인 후에만 | 금지 |
| Grok Bot | 제안상 허용 | 제안상 허용 | 기본 금지 | 금지 |
| ChatGPT/Codex agent | 제안상 허용 | 선택적 허용 | 기본 금지 | 금지 |
| Human approval actor | 허용 | 허용 | 명시적 승인 범위에서 허용 | 허용 |

인증 성공은 이 표의 권한이 실제로 부여되었음을 증명하지 않는다. 실제 identity, connector scope와 정책을 교집합으로 적용한다.

모든 capability는 `disabled | deferred | enabled` 상태를 가진다. 일반 ApprovalRequest는 `disabled` 또는 `deferred` capability를 활성화할 수 없다. connector write, deployment, restore와 remote MCP는 별도 결정·구현·검증으로 `enabled`가 되기 전까지 거절한다.

## Conflict 예시

| 상황 | 처리 |
|---|---|
| Notion 기획과 Git ADR이 다름 | Notion 내용을 candidate revision으로 보존하고 ADR을 자동 변경하지 않음 |
| Airtable이 `사용 중`이고 코드가 없음 | 설계 채택만 관찰; 구현·배포 상태는 `unknown` |
| 테스트는 통과했지만 인간 검토 전 | `validated + proposed`, `approved` 아님 |
| Miro에서 승인된 Decision 도형이 이동됨 | 시각적 변경으로 기록할 수 있으나 공식 상태는 유지 |
| 외부 쓰기 응답을 잃음 | 재시도 전 외부 객체를 재조회하고 실제 반영 여부를 receipt로 기록 |

## 남은 승인 필요 사항

핵심 권한 계약은 ADR-0001~0004가 기준이다. 다음 외부 연결 세부사항은 아직 공식 계약이 아니다.

- Airtable/Notion/Miro의 대상 객체와 실제 쓰기 범위
- 외부 원문 보존·감사 기간
- 외부 projection과 conflict resolution UI
- remote MCP hosting과 Grok credential
- 미래 제2 인간 Actor의 실제 identity

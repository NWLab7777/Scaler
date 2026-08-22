# Vernier Scaler 재사용 지도

## 상태

- 기준 ref: `origin/ai-development@5a4a630043213b114be50d4153038799edaa9529`
- governance status: `approved`
- 목적: legacy를 실행 가능한 NeoKAI migration으로 오해하지 않고 계약·테스트 단위로 재사용
- 기준 ADR: [0002-implementation-baseline](../adr/0002-implementation-baseline.md)

## 분류

| 분류 | 의미 |
|---|---|
| `adopt_contract` | 의미와 안전 속성을 새 baseline에서 다시 구현 |
| `specialize` | 핵심 패턴은 유지하되 NeoKAI Actor·정책으로 재작성 |
| `new` | legacy에 동등 계약이 없어 신규 구현 |
| `deferred` | 첫 baseline에서 제외하지만 향후 모듈 후보로 보존 |
| `legacy_only` | Vernier 전용이므로 NeoKAI 배포·seed·import에서 제외 |

어떤 분류도 기존 migration 파일을 NeoKAI 프로젝트에 직접 실행한다는 뜻이 아니다.

## 첫 baseline 매핑

| NeoKAI 계약 | legacy 근거 | 분류 | 이식할 속성 | 제외·변경 |
|---|---|---|---|---|
| Actor | AC01 `scaler.actors` | `specialize` | 내부 ID, human/agent 구분, agent sponsor | CEO/CTO/Security Lead role과 고정 UUID |
| ActorBinding | `20260726064453_authenticated_approval_identities.sql` 등 | `specialize` | 기간 제한, 중첩 금지, 검증 증거, append-only | security-lead 고정 검증자, human-only binding 전제 |
| Source | AC01 `sources` | `adopt_contract` | origin 식별, authority, 방향 | Notion 전용 read-only check와 고정 locator |
| SourceRevision | AC01 `source_revisions`, `artifact_objects`, `source_spans` | `adopt_contract` | content hash, 불변 bytes/locator snapshot, bounded span | 고정 bucket명과 AC01 fixture 결합 |
| ApprovalRequest | AC02 transition/vote와 runtime domain request | `specialize` | exact payload hash, 만료, human-only 결정, append-only event | 도메인별 request 중복, 3인 역할과 fixed policy UUID |
| Mission | 동등 계약 없음 | `new` | objective, success conditions, 범위, repo binding | 해당 없음 |
| ContextPacket | 동등 계약 없음 | `new` | 6시간 TTL, commit/source/approval 무효화 | 전체 대화 동기화 금지 |
| RunReceipt | ingestion/query/evidence 테이블에 분산 | `new` | start/end, checkpoint, evidence refs, idempotency | domain별 실행 상태를 완료 승인으로 해석하지 않음 |
| ConnectorBinding | `sources`와 external capture의 일부 | `specialize` | origin ID, capture consent, content hash | Notion allowlist, connector visibility=consent 전제 |
| ProjectionBinding | 내부 projection/export metadata 일부 | `new` | last export hash, generation, target version | legacy export를 공식 외부 projection으로 승격하지 않음 |
| SyncRun/Conflict | ingestion run과 runtime intent 일부 | `new` | partial failure, retry, echo/conflict | 조용한 overwrite와 sync-everything |

## 공통 구현 패턴

| 패턴 | legacy 근거 | 처리 |
|---|---|---|
| append-only mutation rejection | `scaler.reject_mutation()`와 다수 trigger | 좁은 새 함수로 재구현하고 owner trust boundary 문서화 |
| human-only approval | `validate_human_approval_vote()` | 내부 Actor kind와 Auth binding을 함께 확인하도록 재구현 |
| exact payload hash | query/proposal/U02 request·consent | canonical serialization을 versioning해 재사용 |
| idempotent finalization | runtime grant/proposal finalization | request version과 unique key를 공통 Approval/Receipt에 적용 |
| deny-first grants/RLS | migration의 revoke/RLS와 RPC 경계 | 새 schema에서 최소 grant로 재작성하고 negative test 추가 |
| schema fingerprint | `scripts/schema_fingerprint.sql` | NeoKAI baseline용 별도 fingerprint 생성 |
| SQL + Python + Shell acceptance | `tests/*.sql`, `scripts/check_*.py`, `scripts/test_*.sh` | runner 패턴은 재사용하되 fixture와 기대값은 NeoKAI용으로 새로 작성 |

## 첫 baseline에서 제외한 확장 후보

다음은 사용자가 선택한 “넓은 governance baseline”의 여지를 보존하는 `deferred` 목록이다. 코드 주석이나 빈 테이블을 미리 만들지 않는다.

| 후보 모듈 | legacy migration 범위 | 채택 조건 |
|---|---|---|
| Claim/temporal graph/identity evolution | AC04 temporal·identity·structure migration | Source 중심 운영에서 명시적 Claim graph 요구가 확인됨 |
| 평가 version·session | AC03 governed versions, scenario sets, sessions | 반복 가능한 agent 품질 평가가 운영 요구가 됨 |
| holdout·calibration·verdict | AC03 holdout, metric, calibration, verdict | 평가 누출 방지와 수치 gate가 필요함 |
| risk inheritance·human-use gate | AC03 risk, AC04 structure human-use | 후보 승격에 사용량·위험 상속 policy가 필요함 |
| grounded retrieval/projection | AC05 query execution·grounded projection | Claim과 citation atom 계약이 채택됨 |
| maintenance·repair·rollback·notification | AC06 migrations | 자동 repair가 shadow mode에서 검증될 실제 요구가 생김 |
| canonical export·manifest hash | AC07 export·ledger hashing·OKF | 외부 witness 또는 portable export가 필요함 |
| backup·recovery·restore governance | retention, recovery, production restore migrations | 실제 NeoKAI Dev Scaler production 복구 목표가 확정됨 |
| runtime query/proposal grants | runtime API, query grant, candidate proposal migrations | 작은 공통 ApprovalRequest로 표현할 수 없는 domain 요구가 확인됨 |
| environment attestation | attestation migrations | 외부 환경 증거와 witness provider가 선택됨 |

후보를 채택할 때 legacy migration을 나중에 실행하지 않는다. 새 baseline 위의 forward migration, 권한 감사와 NeoKAI fixture로 다시 구현한다.

## `legacy_only`

다음은 historical evidence로 보존하지만 NeoKAI에 이식하지 않는다.

- U02/U03/U04 slot, closure와 고정 policy payload
- Dreaming runtime/shadow/candidate-write 정책
- CEO/CTO/Security Lead actor UUID와 cross-representative 함수
- Vernier Notion root, teamspace, data-source allowlist
- 기존 Supabase project ref, endpoint, bucket name과 Vercel callback
- `seed_production_bootstrap.sql`의 Vernier 역할
- acceptance fixture의 CEO/CTO 판단과 고정 UUID
- `ops/mac-studio`, launchd, Discord notification target과 Vernier 복구 운영팩
- 기존 `scaler-mcp`의 U02 도구와 Vernier 역할별 query/proposal grant

## MCP 매핑

| 기존 표면 | NeoKAI 처리 |
|---|---|
| `search_approved_knowledge` | 승인된 ContextPacket/search port의 참고 구현; 직접 배포하지 않음 |
| query grant 3개 도구 | 공통 capability/ApprovalRequest 설계 근거로만 사용 |
| U02 policy 4개 도구 | `legacy_only` |
| proposal grant 3개 도구 | candidate 권한 scope 설계 근거; 첫 baseline 도구 아님 |
| proposal submit/list/review/consent 4개 도구 | exact-hash와 candidate/proposed 분리 패턴을 향후 재사용 |

NeoKAI agent MCP 도구 이름과 transport는 Phase 3 ADR 전까지 `proposed`다.

## 두 테스트 lane

### Legacy replay lane

- pinned `5a4a630...` worktree 또는 archive에서만 실행
- 66개 migration의 hash와 순서를 검증
- 기존 acceptance가 역사적 기준점에서 재현되는지 확인
- NeoKAI 배포 artifact를 만들지 않음

### NeoKAI baseline lane

- 빈 PostgreSQL/Supabase 호환 환경에서 새 migration만 실행
- 금지된 Vernier identifier, endpoint, fixed UUID와 seed가 없는지 확인
- RLS, grant, `SECURITY DEFINER`, append-only와 Actor 권한을 negative test
- 별도 schema fingerprint를 승인 artifact로 기록

## Phase 2 전 체크리스트

- [ ] 모든 legacy migration의 SHA-256 manifest 생성
- [ ] legacy migration이 NeoKAI CLI discovery path에서 제외됨
- [ ] root `supabase/config.toml`의 Vernier project/bucket/function 설정이 active config가 아님
- [ ] 첫 baseline 객체별 source-to-target mapping 검토
- [ ] 새 Auth bootstrap에 founder와 client Actor 외 고정 identity가 없음
- [ ] 두 테스트 lane을 서로 다른 database에서 실행

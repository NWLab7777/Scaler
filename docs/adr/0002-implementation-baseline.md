# ADR-0002: `ai-development` 이력 위에 선택적 NeoKAI baseline을 만든다

- 상태: `accepted`
- epistemic status: `observed + validated`
- governance status: `approved`
- 결정일: 2026-08-21
- 승인자: NeoKAI 창업자

## 맥락

`origin/ai-development@5a4a630043213b114be50d4153038799edaa9529`에는 Supabase/PostgreSQL 원장, Auth binding, Edge Functions, 운영 문서와 수용 테스트가 있다. 동시에 66개의 migration은 Vernier CEO·CTO·Security Lead, U02/U03/U04, Dreaming, 고정 UUID와 특정 Notion·Supabase 환경에 결합돼 있다.

Git 이력의 계승과 새 Supabase 프로젝트의 migration replay는 같은 결정이 아니다. 기존 migration 전체를 새 환경에서 실행하면 나중에 정리하더라도 불필요한 권한, trigger, seed와 외부 참조가 먼저 만들어진다.

## 결정

### Git 기준선

- `ai-development@5a4a630...`에서 `cursor/neokai-dev-scaler-6e38` 통합 브랜치를 만들었다.
- 기존 Phase 0 문서 커밋만 이 통합 브랜치에 이식했다.
- 따라서 기존 Scaler 코드·migration·테스트의 Git ancestry를 유지한다.
- 기존 Vernier production 환경과 `ai-development` 기준 commit은 변경하지 않는다.

### 실행 가능한 DB 기준선

- NeoKAI Dev Scaler는 새 Supabase 프로젝트와 새 migration chain을 사용한다.
- 기존 migration은 내용과 순서를 바꾸지 않는 historical implementation evidence로 보존하되 NeoKAI 배포 discovery path에서 제외한다.
- 기존 DB나 Storage의 schema/data dump를 새 프로젝트에 restore하지 않는다.
- 재사용은 migration 파일을 골라 실행하는 방식이 아니라, 검토된 계약을 새 NeoKAI baseline DDL과 테스트로 다시 표현하는 방식이다.
- 기존 전체 migration replay는 격리된 일회성 CI/분석 DB에서만 허용한다.

### 최소 baseline 범위

첫 NeoKAI baseline은 다음 계약으로 제한한다.

1. `Actor`와 교체 가능한 identity binding
2. `Mission`
3. `Source`와 불변 `SourceRevision`
4. `ContextPacket`
5. `RunReceipt`
6. 범용 `ApprovalRequest`와 append-only 결정 이벤트
7. `ConnectorBinding`
8. `ProjectionBinding`
9. `SyncRun`과 충돌·부분 실패 상태

`Claim`, 평가·holdout·calibration, temporal graph, query/proposal grant, canonical export/restore, backup governance와 Dreaming은 첫 baseline에 포함하지 않는다.

## 확장 여지

기존의 범용 governance 기능은 폐기하지 않고 `deferred` 후보로 남긴다. 후보와 근거 migration은 `docs/dev-scaler/LEGACY_REUSE_MAP.md`에 기록한다.

향후 채택할 때는:

- 기존 migration을 뒤늦게 replay하거나 cherry-pick하지 않는다.
- 새 baseline의 Actor·Approval·Receipt 계약을 기준으로 새 forward migration을 작성한다.
- 기존 fixture의 의미를 검토해 NeoKAI 전용 contract test로 옮긴다.
- 의존성, RLS, `SECURITY DEFINER`, grant, seed와 고정 식별자를 다시 감사한다.

## 대안

### 기존 migration 전체 replay 후 정리

거절했다. 스키마 연속성은 높지만 Vernier 전용 권한과 운영 부채를 새 환경에 먼저 유입한다.

### legacy와 NeoKAI schema 병행

거절했다. PostgreSQL schema는 Supabase Auth, Storage, 역할, extension과 프로젝트 수명주기를 완전히 격리하지 못하며 1인 운영의 RLS·`search_path` 부담을 키운다.

### 넓은 governance baseline

지금은 채택하지 않고 `deferred`로 보존한다. 평가·복구·위험관리 요구가 실제 운영에서 확인되면 모듈별로 추가한다.

## 필수 산출물

NeoKAI runtime 구현 전에 다음이 있어야 한다.

- legacy commit과 migration SHA-256을 고정하는 lineage manifest
- 각 legacy 객체의 `adopt`, `reimplement`, `defer`, `reject` 분류
- legacy migration이 NeoKAI 배포 경로에 없다는 정적 검사
- 금지된 Vernier identifier, endpoint, seed와 policy가 없다는 negative test
- 깨끗한 NeoKAI bootstrap schema fingerprint
- 격리된 legacy replay와 NeoKAI baseline을 독립 검증하는 두 테스트 lane

## 결과

- Git provenance와 기존 테스트의 학습 가치는 유지한다.
- 새 환경은 Vernier 배포 이력을 상속하지 않는다.
- deferred 기능을 추가하려면 새 forward migration과 명시적 검토가 필요하다.
- root `supabase/`는 계속 Vernier historical legacy 구현 경로다. Phase 2A에서
  NeoKAI 배포 discovery 제외와 lineage 검증을 완료했지만, root 경로를 NeoKAI
  Supabase 프로젝트에 연결하거나 `db push`하는 것은 계속 금지한다. 향후 승인된
  NeoKAI baseline은 분리된 `neokai/` workdir만 사용한다.

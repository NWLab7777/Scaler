# Phase 2A — Vernier legacy 격리와 migration lineage

## 상태와 범위

- 승인 범위: Phase 2A만
- 구현 상태: `completed`
- 검증 기준: `59dfce1d2c3fdaf95bc73f15df2d4d3a1600e32e`
- 검증 결과: PostgreSQL 16/17 replay, 66 migrations, seeds 0
- root `supabase/`: 영구 Vernier replay-only legacy
- Phase 2B baseline DDL: `not_authorized`
- 원격 Supabase 연결·배포: `not_authorized`
- 외부 connector·OAuth·MCP 변경: `not_authorized`
- 승인 패키지 SHA-256:
  `815be1ec52fbba1e6d850446011849b1411687c991a82f0f759d5f16170bf9cc`
- legacy 기준 commit:
  `5a4a630043213b114be50d4153038799edaa9529`

이 상태 표시는 Phase 2A 완료 당시의 역사적 gate다. 후속 ADR-0005/0006에
따라 Phase 2B.1 core migration 정확히 1개가 현재 로컬 worktree에 구현됐지만,
root legacy 66개와 Phase 2A lineage는 그대로이며 원격 연결·배포는 여전히
승인되지 않았다.

머신에 `safe-edit` 실행 파일·함수·문서가 없음을 확인했다. 원본 보존 조건을
우회하지 않기 위해 이번 단계는 기존 파일을 수정하지 않고 신규 파일만 추가한다.

## 경로 소유권

| 경로 | 소유권 | 허용 동작 | 금지 동작 |
|---|---|---|---|
| `supabase/` (`--workdir .`) | Vernier legacy | pinned replay, hash 검증, 읽기 | 수정, 이동, NeoKAI 배포, seed 실행 |
| `supabase/migrations/` | Vernier legacy migration | 66개 파일의 byte 비교 | 추가, 삭제, rename, timestamp·순서·내용 변경 |
| `neokai/supabase/` (`--workdir neokai`) | NeoKAI active config | 로컬 구조·정적 검사 | 원격 link, deploy, Edge Function, OAuth |
| `neokai/supabase/migrations/` | NeoKAI active migration path | Phase 2A에서는 빈 경로 유지 | Phase 2B DDL 추가 |

오케스트레이터는 `neokai/orchestrator-paths.json`만 경로 계약으로 사용한다.
root `supabase/`를 NeoKAI active workdir로 추론해서는 안 된다.

이 격리로 ADR-0002의 배포 discovery 제외 조건은 충족됐다. 이는 root legacy
경로의 재사용이나 배포 허가가 아니며, NeoKAI 프로젝트의 link·`db push`는
분리된 baseline과 별도 승인이 생길 때까지 계속 금지한다.

## Lineage manifest

`LEGACY_MIGRATION_LINEAGE.json`은 pinned Git blob에서 생성한다. 현재 worktree
내용으로 manifest를 다시 승인할 수 없으므로 migration과 manifest를 함께
바꾸는 우회가 불가능하다.

각 entry는 다음을 포함한다.

- 1부터 시작하는 연속 `ordinal`
- repository-relative `path`
- 파일 bytes의 lowercase SHA-256
- 모든 파일에 공통인 `vernier_legacy_migration` classification
- 향후 재사용 판단인 `specialize | deferred | legacy_only`

재사용 판단은 migration 실행 허가가 아니다.

```bash
python3 scripts/generate_phase2a_legacy_lineage.py --check
python3 scripts/check_phase2a_legacy_isolation.py
```

manifest에는 생성 시각이나 머신 경로를 넣지 않는다. 같은 Git 입력은 항상
동일한 bytes를 생성한다.

## 정적 격리 gate

`check_phase2a_legacy_isolation.py`는 다음을 fail-closed로 검사한다.

1. pinned commit의 migration이 정확히 66개인지 확인
2. manifest ordinal, path, SHA-256, classification과 lineage hash 검증
3. 현재 root migration의 추가·삭제·rename·content drift 탐지
4. active migration SQL이 0개인지 확인
5. active config에서 seed가 비활성인지 확인
6. legacy project identifier, 고정 UUID, endpoint 또는 seed가 active path에
   유입되지 않았는지 확인
7. active path의 symlink와 legacy path alias 거부
8. 오케스트레이터 계약에서 원격 link·deploy와 Phase 2B migration 거부

금지 값과 seed fingerprint는 mutable worktree가 아니라 pinned commit의 Git
blob에서 실행 시 추출하며 새 문서나 manifest에 복제하지 않는다. 오류
메시지는 값 자체를 출력하지 않고 종류와 파일만 표시한다.

## 격리 replay

```bash
scripts/test_phase2a_legacy_replay_isolated.sh
```

replay runner는:

- `DATABASE_URL`, Supabase DB URL, `PGHOST`, `PGHOSTADDR`, `PGSERVICE`를
  거부한다.
- 네트워크 listener가 없는 임시 `initdb` cluster만 사용한다.
- 고정된 `/tmp` template을 사용하고 사용자 `TMPDIR`·psql startup file을
  신뢰하지 않는다.
- pinned commit의 blob을 manifest 순서로 추출한다.
- Supabase compatibility role prelude 뒤 66개 migration만 적용한다.
- production bootstrap을 포함한 모든 seed를 실행하지 않는다.
- 성공·실패와 관계없이 임시 DB와 socket을 제거한다.
- PostgreSQL 도구가 없으면 성공으로 표시하지 않고 `NOT_VERIFIED`, exit 2를
  반환한다.

이 replay의 PASS는 historical DDL 재현 증거일 뿐 NeoKAI 배포 가능성이나
Phase 2B 완료를 의미하지 않는다.

## Phase 2A 완료 후 경계

Phase 2A가 통과해도 다음은 계속 금지된다.

- 새 Supabase 프로젝트 생성·연결
- root legacy migration 또는 seed의 실행·배포
- Actor, Mission, SourceRevision, ContextPacket, RunReceipt, Approval DDL
- 원격 DB, Storage, Edge Function, OAuth와 MCP 변경
- Airtable, Notion, Miro, Buzz, Grok connector 작업

다음 작업은 별도의 Phase 2B 승인을 받은 뒤 시작한다.

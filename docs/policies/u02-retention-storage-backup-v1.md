# U02 보존 및 Storage 백업 정책 v1 승인안

> **VERNIER LEGACY — NeoKAI 정책 아님.** 이 문서와 아래 project, UUID, hash, 승인·실행 절차는 `ai-development@5a4a630...`의 역사적 후보 자료다. NeoKAI에서 검토·승인·호출하거나 bootstrap에 포함하지 않는다.

## 상태

- 상태: `candidate`
- 공식 정책: 아니오
- governance-eligible: 아니오
- Supabase 프로젝트: `hdqqfodlmiratsgohaft`
- bundle ID: `e16ae96c-a53b-4fdf-9846-af726aa3528c`
- 소유자: CEO (`00000000-0000-0000-0000-000000000001`)
- 필수 승인자: CEO와 CTO의 서로 다른 인증 세션

이 문서는 검토용 정책 후보이다. 두 대표의 승인이 원장에 기록되고 정책
행이 삽입되기 전까지 백업, U02 폐쇄 또는 운영 준비의 공식 증거가 아니다.

## 정책 식별자와 검토 해시

| 정책 | UUID | SHA-256 | 승인 대상 |
| --- | --- | --- | --- |
| 보존 정책 | `789522cd-ea1e-42e7-b510-88760111cb66` | `34f4fb07ea74d73bcb0148f2f86a36e378ffb35814888935733dd99ce39956fb` | `RetentionPolicy:789522cd-ea1e-42e7-b510-88760111cb66:sha256:34f4fb07ea74d73bcb0148f2f86a36e378ffb35814888935733dd99ce39956fb` |
| DB·Storage 백업 정책 | `d2eb83e2-be5f-42e7-87e2-7625f349247d` | `0cb48e1997e6624774fa78799c6559e4374673b382c0744fba17532781de5573` | `StorageBackupPolicy:d2eb83e2-be5f-42e7-87e2-7625f349247d:sha256:0cb48e1997e6624774fa78799c6559e4374673b382c0744fba17532781de5573` |

해시는 [canonical JSON](./u02-retention-storage-backup-v1.json)의 각
`document` 객체를 UTF-8, 정렬 키, 공백 없는 JSON으로 직렬화한 값이다.
승인은 UUID뿐 아니라 이 해시까지 동일할 때만 유효하다.

## 보존 정책

| 데이터 분류 | 보존 기간 | 삭제 방식 |
| --- | ---: | --- |
| 공식 지식 원장 | 무기한 | 계보 보존, 예외 시 아카이브 후 검증 삭제 |
| 감사 증거 | 7년 | 아카이브 후 검증 삭제 |
| 보안 기록 | 3년 | 검증 삭제 |
| 회계 기록 | 10년 | 아카이브 후 검증 삭제 |
| 원본 자료 | 3년 | 검증 삭제 |
| 런타임 텔레메트리 | 180일 | 검증 삭제 |

활성 legal hold는 모든 삭제보다 우선한다. 공식 지식에는 불필요한 개인정보
원문을 내장하지 않고 최소화·가명화된 주장과 원본 참조만 둔다. 개인정보
삭제 의무나 계약상 더 긴 보존 의무가 있으면 해당 의무가 기본 기간보다
우선한다.

상법 제33조의 상업장부·중요서류 10년, 국세기본법 제85조의3의 장부·증거
서류 5년 기본 보존을 함께 고려해 회계 기록은 보수적으로 10년을 채택한다.
전문 회계사·변호사가 참여하면 대상 문서별 보존 기간을 새 정책 버전으로
세분화한다.

## 백업 정책

- PostgreSQL 논리 백업: 최대 12시간 간격
- Supabase Storage 객체 백업: 최대 12시간 간격
- DB와 Storage는 독립적으로 추출하고 동일 실행 manifest로 결합
- age 암호화와 별도 장애 도메인의 오프사이트 복사 필수
- Supabase 원본은 RLS 범위의 읽기 전용 세션 토큰을 사용하고, 프로젝트 전체
  권한을 우회하는 정적 S3 access key는 사용하지 않음
- 오프사이트 자격증명은 목록·읽기·생성만 허용하고 삭제 권한은 부여하지
  않음. 업로드 후 readback 해시 검증에 읽기 권한이 필요함
- 최소 30일 불변 보존
- 모든 12시간 백업 14일, 주간 anchor 84일, 월간 anchor 365일 보존
- 30일마다 격리 복구 검증
- dump, manifest, 객체별 SHA-256, 객체 수·바이트 수 및 오프사이트 readback
  해시가 모두 맞아야 성공으로 판정

Supabase Database 백업은 Storage 객체가 아니라 메타데이터만 포함하고,
Supabase Storage는 S3 객체 버전 관리를 제공하지 않는다. 따라서 독립된
Storage 백업과 오프사이트 불변 사본은 선택 사항이 아니다.

## 승인 및 실행 순서

1. `python3 scripts/check_u02_policy_bundle.py`가 PASS인지 확인한다.
2. CEO가 자신의 MCP 세션에서 `review_u02_policy_candidate`를 호출하고 반환된
   전체 정책과 `candidate_payload_hash`, 두 문서 SHA-256, 두 승인 대상을 확인한다.
3. CEO가 그 `candidate_payload_hash`를 그대로 넣어
   `request_u02_policy_approval`을 호출한다. 요청 유효시간은 1시간이다.
4. CEO는 `review_u02_policy_approval`로 요청을 다시 확인한 뒤 자신의 실제 Auth
   세션에서 `confirm_u02_policy_approval(..., approve, candidate_payload_hash, ...)`을
   호출한다. 첫 승인만으로는 정책이 생성되지 않는다.
5. CTO가 별도의 실제 Auth 사용자·세션에서 같은 요청을 검토하고 같은
   `candidate_payload_hash`로 승인한다. 해시 불일치, 세션 만료, 같은 Actor의 중복
   승인은 실패한다.
6. 두 승인 뒤에만 `governance_transitions`, `approval_votes`, 정책 버전 및
   여섯 retention rule을 원장에 기록한다.
7. Mac Studio의 `./scripts/ops/preflight.sh backup`이 `ready`가 된 뒤에만
   첫 실제 백업을 실행한다.
8. 성공한 DB·Storage·오프사이트 readback 결과만 후보 증거로 기록하고,
   CEO 또는 CTO가 검토한 뒤 U02 폐쇄 여부를 판단한다.

정책 승인은 실제 백업 성공이나 U02 폐쇄를 뜻하지 않는다. 백업 실행 전
Notion을 읽거나 수정하지 않으며, 비밀값은 저장소에 기록하지 않는다.

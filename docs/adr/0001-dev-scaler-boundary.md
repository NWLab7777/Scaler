# ADR-0001: NeoKAI Dev Scaler를 제품 runtime과 분리한다

- 상태: `accepted`
- epistemic status: `observed + proposed`
- governance status: `approved`
- 결정일: 2026-08-21
- 승인자: NeoKAI 창업자

## 맥락

기존 `Scaler`는 Vernier 팀의 지식·거버넌스 원장으로 개발됐다. NeoKAI에는 한 명의 창업자와 여러 AI agent가 개발 맥락, 승인, 실행 증거를 공유할 별도 control plane이 필요하다. 이 시스템이 NeoKAI 제품 runtime이나 학생 데이터 처리 경로에 결합되면 제품 가용성, 개인정보, 비밀값과 개발 권한의 장애 범위가 하나로 합쳐진다.

## 결정

현재 저장소를 **NeoKAI Dev Scaler 전용 저장소**로 전환한다.

- Dev Scaler는 내부 개발 context·provenance·approval·execution-evidence control plane이다.
- NeoKAI 제품 runtime은 Dev Scaler 없이도 배포되고 동작해야 한다.
- 두 시스템은 DB, Auth tenant, secret, deployment, domain, service account와 감사 로그를 공유하지 않는다.
- NeoKAI 학생 데이터와 제품 운영 데이터는 Dev Scaler의 source 또는 context로 수집하지 않는다.
- GitHub는 코드와 버전 관리 설계 산출물의 기준 시스템이다.
- Dev Scaler Ledger는 SourceRevision, 상태 전환, 승인, ContextPacket, RunReceipt와 binding의 기준 시스템이다.
- Airtable, Notion과 Miro는 승인 원장이 아니며 연결 범위가 별도 승인되기 전에는 사용하지 않는다.

## 결과

- NeoKAI runtime 장애가 Dev Scaler 장애로 전파되지 않는다.
- Dev Scaler agent 권한으로 제품 데이터에 접근할 수 없도록 별도 자격증명과 네트워크 경계를 설계해야 한다.
- 외부 connector는 명시적으로 선택한 객체만 다루며 전체 workspace 또는 채팅 전문을 동기화하지 않는다.
- 기존 Vernier production 환경은 역사적 시스템으로 동결하고 NeoKAI용으로 이름만 바꿔 재사용하지 않는다.

## 검증 조건

- NeoKAI bootstrap에서 Vernier project ref, endpoint, Actor UUID와 allowlist가 검출되지 않는다.
- Dev Scaler 자격증명으로 NeoKAI 제품 DB 또는 학생 데이터 경로에 접근할 수 없다.
- 문서와 배포 설정이 각각의 DB·Auth·secret 경계를 명시한다.

## 재검토 조건

Buzz와의 통합을 설계하거나 NeoKAI runtime이 Dev Scaler API를 직접 호출해야 한다는 요구가 생기면, 의존 방향과 장애 격리를 새 ADR로 검토한다. 이 ADR을 조용히 완화하지 않는다.

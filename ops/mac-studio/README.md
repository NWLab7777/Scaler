# Scaler Mac Studio 운영팩

> **VERNIER LEGACY — NeoKAI 실행 금지.** 이 운영팩과 아래 setup, backup, restore, launchd, Dreaming command는 `ai-development@5a4a630...`의 역사적 자료다. NeoKAI 환경·credential로 실행하거나 새 운영 절차로 해석하지 않는다.

이 운영팩은 관리형 Supabase를 공식 원장으로 유지하면서 Mac Studio를 백업, 격리 복구 훈련, Dreaming Shadow 실행기로 사용한다. Mac Studio의 로컬 파일은 검토 전 후보 증거이며 자동으로 공식 지식이나 원장 행이 되지 않는다.

## 보안 및 승인 경계

- Notion은 읽거나 수정하지 않는다.
- 저장소와 `config.env`에는 비밀번호, 토큰, age 개인키, Discord Webhook을 넣지 않는다.
- 모든 비밀값은 macOS Keychain 또는 1Password CLI에서 실행 시점에만 주입한다.
- 승인된 보존·백업 정책이 없으면 백업은 `pending`으로 종료한다.
- 승인된 복구 목표가 없으면 복구 훈련은 `pending`으로 종료한다.
- 승인된 Dreaming 정책과 고정된 실행기 해시가 없으면 Dreaming은 `pending`으로 종료한다.
- Dreaming Shadow는 공식 지식과 candidate를 모두 쓰지 않는다. 중요도 70 이상 결함은 CriticalError 제안으로만 남긴다.
- 성공 후보 JSON은 데이터베이스 원장 증거가 아니다. 별도 인간 검토와 승인된 RPC가 있어야 공식 증거로 승격할 수 있다.

## 1. Mac Studio 준비

전용 macOS 사용자 `scalerops`로 운영한다. Docker Desktop을 설치하고 다음 도구를 준비한다.

```bash
brew install libpq@17 age rclone jq
echo 'export PATH="/opt/homebrew/opt/libpq@17/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"' >> ~/.zprofile
source ~/.zprofile
pg_dump --version
```

`config.env`에는 `/opt/homebrew/opt/libpq@17/bin`을 포함한 PATH가 있어야 한다. `pg_dump`의 주 버전은 17이어야 한다. 저장소는 다음 위치를 권장한다.

```bash
mkdir -p ~/Services
cd ~/Services
git clone --branch ai-development git@github.com:Vernier-AI/Scaler.git
cd Scaler
```

## 2. Storage와 오프사이트 원격 구성

Supabase Dashboard에서 Storage S3 접속을 활성화하고 최소 권한 자격증명을 만든다. `rclone config`로 다음 두 원격을 구성한다.

- `supabase-scaler`: Supabase Storage S3, `knowledge-artifacts-private` 읽기 전용.
  프로젝트 전체 권한과 RLS 우회 권한을 갖는 정적 S3 access key 대신 전용
  backup actor의 RLS 범위 세션 토큰을 사용한다.
- `scaler-offsite`: 별도 AWS S3 또는 Cloudflare R2 버킷. 목록·읽기·객체
  생성만 허용하고 삭제 권한은 금지하며 보존 잠금을 사용한다. 읽기 권한은
  업로드 후 readback 해시 검증에 필요하다.

Supabase 데이터베이스 백업은 Storage 객체를 포함하지 않으므로 DB와 Storage를 반드시 별도로 추출한다. Storage 메타데이터는 DB 덤프에, 실제 객체는 Storage 아카이브에 들어간다.

rclone 설정 파일 자체도 암호화한다.

```bash
rclone config encryption set
```

## 3. age와 Keychain 설정

age 키는 오프라인에서 한 번 생성한다. 공개 recipient만 `config.env`에 넣고 개인 identity는 Keychain 또는 1Password에 저장한다.

```bash
age-keygen
security add-generic-password -U -a scalerops -s com.vernier.scaler.db-password -w
security add-generic-password -U -a scalerops -s com.vernier.scaler.rclone-config-password -w
security add-generic-password -U -a scalerops -s com.vernier.scaler.age-identity -w
```

명령이 값을 요구하면 각 비밀값을 직접 붙여 넣는다. 셸 기록과 저장소에 비밀값을 남기지 않는다. Discord 알림을 활성화할 때만 `com.vernier.scaler.discord-webhook` 항목을 추가한다.

## 4. 런타임 설정

설정은 저장소 밖에 만들고 현재 배포된 정확한 전체 Git SHA를 기록한다.

```bash
mkdir -p "$HOME/Library/Application Support/Scaler"
cp ops/mac-studio/env.example "$HOME/Library/Application Support/Scaler/config.env"
chmod 600 "$HOME/Library/Application Support/Scaler/config.env"
git rev-parse HEAD
```

`config.env`의 경로, SHA, age recipient, rclone 원격을 실제 값으로 바꾼다. 비밀값은 이 파일에 쓰지 않는다.

## 5. 수동 검증과 실행

먼저 배포 SHA, 프로젝트 ref, Docker, 원격 정책을 검증한다.

```bash
./scripts/ops/preflight.sh base
./scripts/ops/preflight.sh backup
```

정책이 승인된 뒤에만 실제 백업을 실행한다.

```bash
./scripts/ops/run-backup.sh
```

복구 훈련은 서로 다른 두 백업 실행 ID로 각각 실행한다. 동일한 복구 시점은 두 번째 성공 증거로 인정하지 않는다.

```bash
./scripts/ops/recovery-drill.sh BACKUP_RUN_ID_1
./scripts/ops/recovery-drill.sh BACKUP_RUN_ID_2
```

Dreaming 정책, CTO가 후원하는 전용 agent actor, 실행기 바이너리·SHA-256이 승인되고 설정된 뒤에만 Shadow를 실행한다. Notion Collector actor를 Dreaming agent로 재사용하지 않는다.

```bash
./scripts/ops/dreaming-shadow.sh
```

## 6. launchd 활성화

백업 정책의 최대 간격이 12시간 이상이고 Dreaming 주기가 주 2회와 일치하는지 먼저 확인한다. 승인 정책이 없거나 더 짧은 백업 간격을 요구하면 launchd를 설치하지 말고 템플릿과 `SCALER_BACKUP_SCHEDULE_HOURS`부터 함께 수정·재승인한다.

```bash
./scripts/ops/install-launchd.sh
launchctl print "gui/$UID/com.vernier.scaler.health"
launchctl print "gui/$UID/com.vernier.scaler.backup"
launchctl print "gui/$UID/com.vernier.scaler.dreaming-shadow"
```

상태와 로그는 `SCALER_STATE_ROOT` 아래에 저장된다. 상태 점검은 15분마다 Docker, 디스크, 원격 연결, 마지막 검증 백업, Dreaming 상태를 확인한다. 치명 상태이고 Keychain에 Webhook이 설정된 경우에만 Discord에 짧은 알림을 보낸다.

## 아직 실행 증거가 아닌 것

이 운영팩의 테스트 성공은 운영 백업, 실제 복구 훈련, 4주 Dreaming Shadow 관측을 뜻하지 않는다. 해당 증거는 승인 정책이 존재하고 Mac Studio에서 실제 실행된 결과로만 생성한다. `ROLLBACK`으로 끝나는 기존 데이터베이스 수용 테스트 역시 운영 증거가 아니다.

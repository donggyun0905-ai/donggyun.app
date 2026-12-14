# infra — homelab 서버 관리

서버(미니 PC, Ubuntu · Docker)를 다루는 스크립트와 설정입니다. 이 폴더는 웹에 공개되지 않습니다 (nginx는 `site/`만 제공).

> **비밀값은 이 저장소에 올리지 않습니다.** 비밀번호·토큰·키·웹훅 주소는 서버의 `/etc/homelab/` 아래에만 두고(권한 600),
> 저장소에는 빈칸으로 된 `*.example` 파일만 둡니다.

| 경로 | 내용 |
|---|---|
| [`inspect.sh`](inspect.sh) | 서버 상태 점검 (읽기 전용, 비밀값 자동 가리기) |
| [`backup/`](backup/) | DB 백업 · 집 밖 암호화 사본 · 복구 시험 |

---

## 1. 서버 상태 점검 — `inspect.sh`

아무것도 바꾸지 않고 상태만 모읍니다. 계정·SSH·방화벽·열린 포트·자동 업데이트·Docker·nginx·Cloudflare Tunnel·Tailscale·자동 배포 상태를 한 파일로 정리합니다.

```bash
cd <저장소 경로>            # 예: /home/dg/hub/src
sudo bash infra/inspect.sh > ~/inspect.txt
less ~/inspect.txt          # 공유하기 전에 꼭 한 번 훑어보기
```

- IP 주소, 이메일, 비밀번호·토큰·키처럼 보이는 값, 디스코드 웹훅 주소, Tailscale 주소는 `***` 등으로 **자동으로 가립니다.**
- 일부러 읽지 않는 것: `.env` 파일, 셸 기록(`.bash_history`), SSH 키 내용, cloudflared 인증 파일.
- 자동 가리기는 완벽하지 않습니다. 공유 전에 직접 확인하세요.

---

## 2. 백업 — `backup/`

```
매일 03:30 (systemd 타이머)
  └─ 운영 중인 DB를 멈추지 않고 덤프 (MySQL --single-transaction · Oracle expdp flashback_time · mongodump)
       ├─ 서버 안:  /var/backups/homelab/dumps/   7일 보관
       └─ 집 밖:    restic → Cloudflare R2         올리기 전에 암호화, 일 7 · 주 4 · 월 6개 보관
  └─ 실패하면 디스코드 알림 · 일요일마다 사본 무결성 검사
```

| 대상 | 백업 | 이유 |
|---|---|---|
| 스펙 오디세이 DB (`spec_odyssey`, MySQL) | ✅ `DB_TARGETS` | 실제 가입자 데이터가 쌓임 |
| 제자리 Oracle (`JEJARI` 스키마) | ✅ `ORACLE_TARGETS` | 회원·예매. Data Pump(expdp), 일관된 스냅샷 |
| 제자리 MongoDB (`jejari`) | ✅ `MONGO_TARGETS` | 행동 로그·위험 점수 |

> **잠든 프로젝트**(깨우기 방식, [`deploy/wake`](../deploy/wake/README.md)): 컨테이너가 하나도 안 돌면 덤프하지 않고 `latest/`의 지난 덤프를 그대로 둔다 (잠든 동안 DB는 안 바뀜). 지난 덤프가 없으면 실패로 알린다.

| 라이프코치 PostgreSQL (`lifecoach`) | ✅ `POSTGRES_TARGETS` | 기기 등록·건강 기록·복약. pg_dump |
| Dativus PostgreSQL (`dativus_db`) | ✅ `POSTGRES_TARGETS` | 회원·대화 기록. pg_dump |
| Dativus Neo4j·Chroma·ClickHouse | ❌ (아직) | 지식 그래프·벡터 기억·창 기록. Neo4j 커뮤니티판은 켠 채로 덤프가 안 돼 방법을 정해야 함 |
| 라이프코치 알약 사진 | ❌ | 분석 결과는 DB에 있음. 사진은 다시 보여 주지 않음 |
| WMS 데모 DB | ❌ | 공개 데모라 매일 04:00 시드 상태로 초기화됨 (시드는 Project01 저장소에 있음) |
| 각 앱의 `.env` (선택) | ✅ `EXTRA_PATHS` | 서버를 새로 만들 때 필요. restic에서 암호화됨 |

### 설치 (처음 한 번)

**① 필요한 프로그램**

```bash
sudo apt-get install -y restic
```

**② 집 밖 저장소 만들기 (Cloudflare R2, 10GB까지 무료)**

1. Cloudflare 대시보드 → **R2** → 버킷 만들기 (예: `homelab-backup`)
2. R2 → **API 토큰 관리** → 토큰 만들기
   - 권한: **Object Read & Write**
   - 적용 범위: **방금 만든 버킷 하나만** (다른 버킷·계정 전체에 권한을 주지 않는다)
3. 화면에 나온 **Access Key ID**, **Secret Access Key**, **엔드포인트**(`https://<계정ID>.r2.cloudflarestorage.com`)를 적어 둔다

**③ 설치 스크립트 실행**

```bash
cd <저장소 경로>
sudo bash infra/backup/install.sh
```

스크립트를 `/usr/local/sbin/`(root 전용)으로 복사하고 타이머를 켭니다.
저장소 파일을 바로 실행하지 않는 이유: 저장소는 5분마다 자동으로 pull되므로, 그대로 실행하면 "main에 push할 수 있는 사람 = 서버 root"가 됩니다.
**스크립트를 고친 뒤에는 `install.sh`를 다시 실행해야 반영됩니다.**

**④ 백업 암호화 비밀번호 만들기**

```bash
sudo sh -c 'umask 077; openssl rand -base64 32 > /etc/homelab/restic-password'
sudo cat /etc/homelab/restic-password    # 이 값을 비밀번호 관리자에 저장
```

> ⚠️ 이 비밀번호를 잃어버리면 백업을 **영영 열 수 없습니다.** 서버가 고장 나면 서버 안의 파일도 같이 사라지므로, 반드시 서버 밖(비밀번호 관리자)에도 보관하세요.

**⑤ 설정 채우기**

```bash
sudo nano /etc/homelab/backup.env
```

`RESTIC_REPOSITORY`(`s3:https://<계정ID>.r2.cloudflarestorage.com/homelab-backup`), `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`를 채웁니다.
디스코드 알림을 받으려면 `DISCORD_WEBHOOK_URL`도 채웁니다. 항목 설명은 [`backup.env.example`](backup/backup.env.example)에 있습니다.

**⑥ restic 저장소 초기화 → 첫 백업 → 복구 시험**

```bash
sudo bash -c 'set -a; . /etc/homelab/backup.env; restic init'
sudo systemctl start homelab-backup
journalctl -u homelab-backup -n 30 --no-pager
sudo homelab-restore test
```

`homelab-restore test`가 `✅ 복구 시험 성공`과 표별 행 수를 보여주면 끝입니다.

### 평소에 쓰는 명령

| 하고 싶은 일 | 명령 |
|---|---|
| 지금 바로 백업 | `sudo systemctl start homelab-backup` |
| 최근 백업 기록 | `journalctl -u homelab-backup -n 50 --no-pager` |
| 다음 백업 시각 | `systemctl list-timers homelab-backup.timer` |
| 집 밖 사본 목록 | `sudo homelab-restore list` |
| 복구 시험 (운영 DB는 안 건드림) | `sudo homelab-restore test` |
| 사본 내려받기 | `sudo homelab-restore fetch [사본ID] [폴더]` |

복구 시험은 **외부와 연결되지 않은 임시 DB 컨테이너**(MySQL·Oracle·MongoDB)에 덤프를 넣어 보고, 끝나면 지웁니다. 한 달에 한 번쯤 돌려 보길 권합니다.
Oracle 시험은 임시 컨테이너가 잠깐 메모리를 약 2.5GB 씁니다 (몇 분).

### 제자리(Oracle·MongoDB) 되돌리기 (실제 장애 때만)

```bash
sudo homelab-restore fetch latest /tmp/restore
cd /home/dg/hub/jejari
docker compose stop app                         # 앱만 멈춤 (DB는 켜 둠)

# Oracle: 기존 스키마를 지우고 덤프로 다시 만든다 (비밀번호 없이 컨테이너 안 OS 인증)
sudo zcat /tmp/restore/var/backups/homelab/latest/jejari-oracle.dmp.gz \
  | docker compose exec -T oracle bash -c 'cat > "$(echo /opt/oracle/admin/*/dpdump/*/)restore.dmp"'
docker compose exec -T -e ORACLE_PDB_SID=FREEPDB1 oracle bash -c \
  'impdp "\"/ as sysdba\"" directory=DATA_PUMP_DIR dumpfile=restore.dmp schemas=JEJARI table_exists_action=replace'

# MongoDB: 덤프에 든 컬렉션은 지우고 다시 넣는다
sudo zcat /tmp/restore/var/backups/homelab/latest/jejari-mongo.archive.gz \
  | docker compose exec -T mongo sh -c 'mongorestore --drop --archive -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD" --authenticationDatabase admin'

docker compose start app
sudo rm -rf /tmp/restore
```

### 운영 DB 되돌리기 (실제 장애 때만)

실수를 막으려고 일부러 자동화하지 않았습니다. 순서대로 손으로 진행합니다.

```bash
# 0. 지금 상태도 혹시 모르니 한 번 더 백업
sudo systemctl start homelab-backup

# 1. 되돌릴 사본 내려받기 (사본 ID는 homelab-restore list 에서 확인, 최신이면 latest)
sudo homelab-restore fetch latest /tmp/restore

# 2. 앱만 멈추기 (DB는 켜 둔다)
cd <저장소 경로>/deploy/spec-odyssey
docker compose stop app

# 3. 덤프 넣기 — 덤프에 든 표는 지우고 다시 만든다
sudo zcat /tmp/restore/var/backups/homelab/latest/spec-odyssey.sql.gz \
  | docker compose exec -T db sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot'

# 4. 앱 다시 켜고, 내려받은 파일 지우기
docker compose start app
sudo rm -rf /tmp/restore
```

### 보안 메모

- 비밀번호는 명령줄에 나타나지 않습니다. 덤프할 때 DB 컨테이너 안의 환경 변수를 그대로 씁니다.
- 덤프 파일·설정 파일·캐시는 root만 읽을 수 있습니다 (`umask 077`, 폴더 700, 설정 600).
- restic은 올리기 전에 암호화하므로, R2 키가 새더라도 비밀번호 없이는 내용을 읽을 수 없습니다.
- R2 토큰은 백업 버킷 하나에만 권한을 줍니다.
- 타이머 서비스는 권한을 줄여서 돌립니다 (`NoNewPrivileges`, `ProtectSystem=full`, `ProtectHome=read-only`).

### 백업이 멈췄는지 알아채기 (선택)

`METRICS_DIR`에 node_exporter textfile 수집기 폴더를 지정하면 `homelab_backup_last_success_timestamp_seconds` 지표가 생깁니다.
Grafana 경보 조건 예: `time() - homelab_backup_last_success_timestamp_seconds > 26*3600`

## 3. zram — `zram/`

RAM 일부를 **압축 스왑**으로 쓴다 (2026-12-14 준비). RAM을 늘릴 수 없는 서버(온보드 14.5GB)라 메모리를 버는 가장 싼 방법.

| 파일 | 설치 위치 | 내용 |
|---|---|---|
| `zram-generator.conf` | `/etc/systemd/zram-generator.conf` | `zram0` 최대 4GB(압축 전), zstd, 우선순위 100 → 디스크 스왑(`/swap.img`, -1)보다 먼저 쓰임 |
| `99-zram.conf` | `/etc/sysctl.d/99-zram.conf` | `vm.swappiness=100`, `vm.page-cluster=0` (zram용 권장값) |

```bash
sudo bash infra/zram/install.sh     # systemd-zram-generator 설치 + 위 두 파일 + 바로 켜기. 컨테이너는 안 멈춤
swapon --show; zramctl              # zram0(우선순위 100)과 /swap.img(-1)가 함께 보이면 정상
```
되돌리기는 `install.sh` 맨 위 주석. 관리 화면의 스왑 타일은 zram+디스크 스왑 합계로 보인다.

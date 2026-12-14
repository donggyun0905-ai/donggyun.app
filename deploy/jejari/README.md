# 제자리 (Jejari) — homelab 배포

KTX 예매 대기열·매크로 방어 팀 프로젝트 ([BrainSaver/Jejari](https://github.com/BrainSaver/Jejari)).
팀 GCP 서버가 프로그램 종료와 함께 내려가서, 이 서버에 **별도 데모**로 올립니다. 팀 서버와 데이터·키를 잇지 않습니다.

```
방문자 ─HTTPS─▶ Cloudflare ─Tunnel─▶ cloudflared(호스트) ─▶ 127.0.0.1:8084 깨우기 입구 (deploy/wake)
                                                              └▶ 127.0.0.1:18084 caddy ─▶ app(Spring Boot, 힙 1GB)
                                                                           ├─ oracle (Oracle Free 23)
                                                                           ├─ mongo · redis
                                                                           └─ kafka (KRaft 1대)
```

| 파일 | 하는 일 |
|---|---|
| `compose.homelab.yaml` | 팀 `compose.yaml` 위에 겹쳐 씀: 앱·Caddy 추가, DB 포트 닫기, 모니터링 끄기, 메모리 상한 |
| `Dockerfile` | 앱 이미지: 화면(npm) → jar(gradle) → JRE. 화면이 jar에 없으면 빌드 실패 |
| `Caddyfile` | 내부 입구 (HTTPS 없음): 지표 숨기기, 보안 헤더, 앱 재시작 중 기다리기 |
| `make-env.sh` | 이 서버용 `.env` 새로 만들기 (값 출력 안 함) |
| `jejari-tago.{service,timer}` · `install.sh` | 실제 KTX 시간표 매일 04:30 갱신 (팀 `deploy/tago-refresh.sh`를 dg로 실행) |

## 깨우기 방식 (2026-12-14~)

메모리(약 3.5GB)를 Dativus에 주려고 **평소엔 꺼 둔다.** 자세한 구조는 [`deploy/wake/README.md`](../wake/README.md).
- `jejari.donggyun.app`을 열면 "깨우는 중" 화면 → 약 1분 30초~3분 뒤 자동으로 넘어감
- **2시간** 동안 쓰지 않으면 자동으로 끔 (`deploy/admin/runner.py`의 `WAKE`)
- 관리 화면 카드에 "☾ 잠듦"으로 보임. 켜기·끄기 버튼은 그대로
- 백업(03:30)은 잠들어 있으면 덤프를 건너뛰고 지난 덤프를 유지 (잠든 동안 DB가 안 바뀌므로)
- ⚠ 시간표 타이머(⑤)를 설치할 때는 잠든 상태를 고려해야 함 — 설치 전에 깨운 뒤 돌리거나, 타이머가 먼저 켜도록 고칠 것

## 팀 서버와 다른 점

| 팀 서버 (GCP) | 여기 | 이유 |
|---|---|---|
| 앱을 호스트 systemd + java로 | 앱도 컨테이너 | 서버에 JDK·Node를 깔지 않음 |
| Caddy가 HTTPS(Let's Encrypt), 80·443 엶 | Caddy는 내부 http만, `127.0.0.1:18084` (앞에 깨우기 입구 8084) | HTTPS는 Cloudflare가 끝냄. 공유기 포트 안 엶 |
| 자체 Prometheus·Grafana·Pushgateway | 안 띄움 | 서버에 이미 있음 (포트 3000·9090 겹침) |
| DB·Kafka 포트 `127.0.0.1`에 엶 | 안 엶 | 앱이 같은 Docker 네트워크에서 붙음 |
| 팀 공용 HMAC 키 | 새로 만듦 | 별도 데모. 팀 비밀값을 이 서버에 두지 않음 |
| 자동 배포·관리자 "배포" 버튼 | 없음 / 끔 | 팀 저장소를 **정한 커밋으로** 받아 두고 손으로 올림 |
| 위험 점수 모델(ML)·정합성 점검 타이머 | 아직 안 함 | 첫 배포는 예매·대기열·시간표까지. 필요하면 2단계 |
| 발표용 매크로 실행기 | 안 함 | 켜 두면 주소를 아는 누구나 봇 실행 |

## 메모리 (상한)

| 서비스 | 상한 | 참고 |
|---|---|---|
| oracle | 3GB | 팀 서버 실측 2.6GB (Oracle Free는 스스로 2GB SGA+PGA 안) |
| app | 1.5GB | 힙 1GB |
| mongo | 768MB | WiredTiger 캐시 256MB |
| kafka | 768MB | 힙 384MB |
| redis | 384MB | maxmemory 256MB |
| caddy | 128MB | |
| **합계** | **약 6.6GB** | 실제 사용은 4~5GB 예상. 첫 배포 뒤 `docker stats`로 확인해 조정 |

## 설치 (처음 한 번)

> sudo가 필요한 단계는 ⑤ 하나. 나머지는 dg로.

**① 팀 저장소를 정한 커밋으로 받기** — 자동 pull 하지 않는 별도 폴더
```bash
git clone https://github.com/BrainSaver/Jejari.git /home/dg/hub/jejari
git -C /home/dg/hub/jejari checkout --detach 58ba06a8ce476f209576a1ca2edb9ed45e0ab4d6   # 2026-12-09 main
```

**② `.env` 만들고 키 채우기**
```bash
bash /home/dg/hub/src/deploy/jejari/make-env.sh
nano /home/dg/hub/jejari/.env      # DATA_GO_KR_KEY_DEC (공공데이터포털 키), 원하면 GROQ_API_KEY
```

**③ DB·Kafka 먼저 띄우기** — Oracle 첫 기동은 스키마·시드를 넣느라 몇 분 걸림
```bash
cd /home/dg/hub/jejari
docker compose up -d oracle mongo redis kafka kafka-init
docker compose ps        # oracle·mongo·redis·kafka가 healthy, kafka-init이 Exited (0)
```

**④ 앱 빌드·실행** — 처음 빌드는 5~10분
```bash
docker compose up -d --build app caddy
docker compose logs -f app            # "Started ..." 나오면 Ctrl+C
curl -s 127.0.0.1:18084/actuator/health   # {"status":"UP"...}
curl -s -o /dev/null -w '%{http_code}\n' 127.0.0.1:18084/actuator/prometheus   # 404 (숨김 확인)
```

**⑤ 시간표 타이머 설치 + 첫 갱신** (sudo)
```bash
sudo bash /home/dg/hub/src/deploy/jejari/install.sh
sudo systemctl start jejari-tago          # 처음은 두 달 치라 오래 걸림
sudo journalctl -u jejari-tago -n 30 --no-pager   # "실제 시간표 반영 완료: 오늘 ~ 2개월 운행 N건"
```

**⑥ 공개** (Cloudflare 대시보드, 사람이)
Zero Trust → Networks → Tunnels → 이 서버 터널 → Public Hostname 추가:
`jejari.donggyun.app` → `HTTP` `localhost:8084` (깨우기 입구. 바꿀 필요 없음)

확인: 브라우저로 접속 → 회원가입·로그인 → 15분 넘게 로그인 유지(리프레시 쿠키) → 오늘 날짜로 열차 검색.

## 평소 명령 (`cd /home/dg/hub/jejari`에서)

| 하고 싶은 일 | 명령 |
|---|---|
| 상태 | `docker compose ps` · `docker stats --no-stream` |
| 앱 로그 | `docker compose logs --since 10m app` |
| 앱 재시작 | `docker compose restart app` |
| 시간표 지금 갱신 | `sudo systemctl start jejari-tago` |

## 팀 저장소 새 커밋 반영

```bash
cd /home/dg/hub/jejari
git fetch origin && git log --oneline HEAD..origin/main     # 무엇이 바뀌었나
git diff --stat HEAD origin/main -- docs/erd db/ docker/     # DB·인프라 변경이 있나
git checkout --detach <커밋>
docker compose up -d --build app
```
- `docs/erd`(스키마)나 `db/patch`가 바뀌었으면 앱만 다시 올리면 안 된다. 바뀐 패치를 Oracle에 먼저 넣는다
- 바꾼 커밋은 위 ①의 커밋 번호도 같이 고쳐 둔다

## 남은 일
- [ ] **백업**: `homelab-backup`은 지금 MySQL만 덤프함. 회원·예매 데이터(Oracle·Mongo)는 아직 백업 안 됨 → 백업 스크립트에 Oracle(Data Pump)·Mongo(mongodump) 추가
- [ ] Prometheus(서버 것)에 앱 지표 붙이기 (`/actuator/prometheus`는 컨테이너 안에서만)
- [ ] 위험 점수 모델 타이머 (`deploy/ml`), 예매 정합성 점검 타이머 — 필요하면

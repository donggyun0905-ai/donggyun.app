# 라이프코치 — https://lifecoach.donggyun.app

부모님 건강(걸음·수면·심박·산소포화도)과 복약을 가족이 함께 보는 앱. 소스: [donggyun0905-ai/Life-Coach](https://github.com/donggyun0905-ai/Life-Coach)

```
방문자 ─HTTPS─▶ Cloudflare ─Tunnel─▶ cloudflared(호스트) ─▶ 127.0.0.1:8085 ─▶ web(caddy) ─┬▶ 화면 (React 빌드)
                                                                                         └▶ /v1/*, /health ─▶ api(FastAPI) ─▶ db(PostgreSQL)
안드로이드 앱 ─(15분마다 건강 데이터)─▶ 같은 주소 /v1/ingest/*
```

| 서비스 | 이미지 | 메모리 한도 | 포트 |
|---|---|---|---|
| db | postgres:16-alpine | 256m | 없음 |
| api | life-coach-api (이 폴더 `Dockerfile.api`) | 384m | 없음 |
| web | life-coach-web (`Dockerfile.web`: React 빌드 + caddy) | 64m | `127.0.0.1:8085` |

- 소스는 서버의 `/home/dg/hub/life-coach` (환경 변수 `LIFECOACH_SRC`로 바꿀 수 있음). **빌드할 때의 그 폴더 상태**가 배포된다.
- 인증: 공용 토큰 없음. 앱이 처음 실행될 때 기기를 등록하고 기기 토큰·공유 코드를 받는다 (Life-Coach README "보안 메모").
- 알약 분석(Gemini)은 `GOOGLE_API_KEY`가 있어야 동작. 하루 한도 기기당 20회·전체 200회.
- 접속자 IP: caddy가 Cf-Connecting-Ip를 X-Forwarded-For 한 값으로 넘기고, api는 caddy(172.31.85.10)만 믿는다 (기기 등록 IP당 한도용).
- `/docs`는 꺼져 있다 (`ENABLE_DOCS=false`).

## 설치 (처음 한 번)

```bash
git clone https://github.com/donggyun0905-ai/Life-Coach /home/dg/hub/life-coach   # ① 소스
bash /home/dg/hub/src/deploy/life-coach/make-env.sh                                # ② .env (DB 비밀번호 자동, 600)
nano /home/dg/hub/src/deploy/life-coach/.env                                       # ③ (선택) GOOGLE_API_KEY
cd /home/dg/hub/src/deploy/life-coach && docker compose up -d --build              # ④ 빌드·실행
```
⑤ Cloudflare Zero Trust → Tunnels → 이 터널 → Public Hostname 추가: `lifecoach.donggyun.app` → `HTTP` `127.0.0.1:8085`
⑥ 백업: `/etc/homelab/backup.env`에 `POSTGRES_TARGETS="life-coach:lifecoach"` (그리고 `EXTRA_PATHS`에 이 폴더의 `.env`) 추가 후 `sudo bash /home/dg/hub/src/infra/backup/install.sh`

## 갱신

```bash
cd /home/dg/hub/life-coach && git fetch && git switch --detach origin/main     # 배포할 커밋으로
cd /home/dg/hub/src/deploy/life-coach && docker compose up -d --build
```

## 확인

```bash
curl -s http://127.0.0.1:8085/health                                  # {"ok":true}
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8085/v1/data/today-summary   # 401 (토큰 없음)
docker compose logs --since 10m api
```

## 안드로이드 앱

앱은 이 서버를 보도록 빌드해야 한다: `android/local.properties`에 `lifecoach.apiBaseUrl=https://lifecoach.donggyun.app/`
(예전 공용 토큰 `lifecoach.apiToken`은 없어졌다). 빌드는 PC의 Android Studio에서.

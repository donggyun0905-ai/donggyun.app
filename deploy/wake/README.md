# 깨우기 입구 (`deploy/wake`)

평소엔 꺼 두는 데모 앞에 늘 떠 있는 작은 Caddy (메모리 약 12MB). 2026-12-14 제자리부터 적용.
**목적:** 데모는 사용자 본인만 쓰므로 24시간 켤 필요가 없다 → 메모리를 계속 커지는 Dativus에 준다.

```
cloudflared ─▶ 127.0.0.1:8084 (wake 컨테이너, host 네트워크)
                ├─ 깨어 있음 → 127.0.0.1:18084 (제자리 caddy) → app
                ├─ 잠듦/준비 중(502·503·504) → pages/jejari.html "깨우는 중" (503, Cloudflare가 본문을 그대로 전달)
                ├─ POST /__wake        → 202. 접근 기록에 남는 것이 곧 "깨워 줘" 요청
                └─ GET  /__wake/status → runner.py가 쓰는 상태 {sleeping|waking|starting|awake}
```

| 누가 | 하는 일 |
|---|---|
| `Caddyfile` | 위 갈림길 + 접근 기록 `~/.local/state/homelab-admin/wake/jejari.access.log` (JSON, **머리말·IP 지움**) |
| `pages/jejari.html` | 열리면 JS로 `POST /__wake` → 3초마다 상태 확인 → `awake`면 새로고침. JS를 안 돌리는 봇은 깨우지 않음 |
| `deploy/admin/runner.py` (dg cron, 10초 간격) | 접근 기록을 이어 읽어 ① 잠든 프로젝트에 깨우기 요청이 있으면 `start` ② 마지막 정상 응답(500 미만)과 켜진 시각 중 늦은 것에서 **2시간** 지나면 `stop`. 켜기·끄기는 관리 화면 작업 기록에 "깨우기 화면" / "자동 (2시간 안 씀)"으로 남음 |
| 관리 화면 | 잠든 프로젝트는 "☾ 잠듦" (빨간 "꺼짐" 아님), 응답 확인은 생략 |
| 백업 `infra/backup/backup.sh` | 잠든 프로젝트는 덤프 대신 지난 덤프(`latest/`)를 유지 → restic 사본에서도 안 빠짐 |

- 이 컨테이너는 docker 권한이 없다 (켜고 끄는 건 runner.py). dg uid, 읽기 전용, `cap_drop: ALL` + `NET_BIND_SERVICE`(caddy 실행 파일에 붙은 권한 표시 때문에 없으면 실행 자체가 막힘).
- 대상 추가: `WAKE` 표(runner.py) + 이 Caddyfile에 사이트 블록 + 그 프로젝트의 포트를 옮기고 관리 화면 `PROJECTS`에 `"wake": True`.
- 띄우기: `cd /home/dg/hub/src/deploy/wake && docker compose up -d` (Caddyfile을 고치면 `docker compose restart`)

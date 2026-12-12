# WMS 데모 배포 — 인수인계 메모 (2026-12-12)

> 이 폴더(`deploy/wms`) 작업은 원래 다른 세션 담당이었는데, 서버 점검 세션에서 **먼저 실제 배포까지 진행해 버렸습니다.**
> 이어서 작업하는 세션은 아래 "지금 서버 상태"를 기준으로 진행해 주세요. 되돌리지 않고 그대로 두었습니다.

## 왜 진행됐나

서버 점검(`infra/inspect.sh`) 중 열린 포트에 `127.0.0.1:8083`이 없어서 확인해 보니 `deploy/wms/.env`가 없어 **한 번도 배포되지 않은 상태**였습니다.
사이트(donggyun.app)의 "물류 창고 재고 추적 → 데모 사이트" 버튼이 오류로 연결되던 상황이라 그 자리에서 배포했습니다.

## 지금 서버 상태 (2026-12-12 기준)

| 항목 | 상태 |
|---|---|
| `.env` | **생성됨** — `~/hub/src/deploy/wms/.env`, `.env.example` 복사 후 `MYSQL_ROOT_PASSWORD`·`DB_PASSWORD`를 `openssl rand -hex 16`으로 채움, 권한 600 |
| 이미지 | `wms-app`, `wms-db` 빌드됨 (`docker compose up -d --build`, Dockerfile의 `WMS_REF=0a996cf` 그대로) |
| 컨테이너 | `wms-db-1` (healthy), `wms-app-1` (Up) — 앱은 `127.0.0.1:8083`에서만 열림 |
| 볼륨 · 네트워크 | `wms_db-data`, `wms_default` 생성. DB는 시드 데이터로 처음 초기화된 상태 |
| 서버 안 응답 | `curl http://127.0.0.1:8083/dmart/html/login.html` → `200` |
| Cloudflare 터널 | **공개 경로 추가함**: `wms.donggyun.app` → `http://localhost:8083` (게시된 애플리케이션, 추가 설정은 기본값) |
| 밖에서 접속 | https://wms.donggyun.app 에서 **DOWN MART 로그인 화면이 뜨는 것까지 확인** |
| 데모 계정 로그인 | ❓ 아직 확인 안 함 (`admin` / `1234`) |
| 매일 04:00 초기화 cron | ❓ **등록 여부 확인 필요** — 등록 명령을 안내했다가 보류했음. `crontab -l`로 확인 |

## 2026-12-12 갱신 (WMS 담당 세션)

- 소스를 `web` 브랜치 `46d64a8`로 올림: Swing에만 있던 기능을 웹으로 옮김 (창고 배치도, 담당 창고 제한, 해결된 알림 삭제 등)
- Dockerfile: 글꼴을 클래스패스(`WEB-INF/classes/fonts`)에도 복사 (새 코드가 PDF 글꼴을 거기서 찾음)
- **서버 반영은 아직 안 함.** 자동 pull은 파일만 바꾸고 다시 빌드하지 않으므로 서버에서 한 번 실행해야 함:
  ```bash
  cd ~/hub/src/deploy/wms && docker compose up -d --build
  ```
  DB 볼륨과 `.env`는 그대로 쓴다 (`down -v` 필요 없음). 스키마는 바뀌지 않았다.
- 로컬에서 같은 설정으로 빌드해 확인함: admin·staff1 로그인, 전 화면 JS 오류 0, 배치도 이동·검색·바로 가기, 담당자 제한(다른 창고 입고·이동 403)

## 이어서 작업할 때 주의

1. **`.env`를 새로 만들거나 비밀번호를 바꾸지 마세요.**
   MySQL은 볼륨을 처음 만들 때의 비밀번호로 계정을 만듭니다. `.env`만 바꾸면 앱이 DB에 접속하지 못합니다.
   비밀번호를 꼭 바꿔야 하면 데이터를 버리고 새로 만드는 게 가장 간단합니다 (공개 데모라 잃을 데이터 없음):
   ```bash
   cd ~/hub/src/deploy/wms
   docker compose down -v        # .env가 있어야 동작하므로 .env를 지우기 전에 실행
   # .env 수정 후
   docker compose up -d --build
   ```
2. **초기화 cron**: 사이트 카드에는 "매일 새벽 4시 초기화"라고 적혀 있습니다. 등록돼 있지 않다면:
   ```bash
   (crontab -l; echo '0 4 * * * /home/dg/hub/src/deploy/wms/reset-demo.sh >/dev/null 2>&1') | awk '!seen[$0]++' | crontab -
   ```
   백업 타이머(`infra/backup`, 03:30)와 시간이 겹치지 않게 04:00으로 맞춰 둔 것입니다.
3. **WMS DB는 백업 대상이 아닙니다** (`infra/backup/backup.env.example`의 `DB_TARGETS`에서 일부러 뺌). 매일 시드로 되돌리는 공개 데모이기 때문입니다.
4. 화면 브랜드가 **DOWN MART**(Project01의 가상 마트 이름)라 처음 보는 사람이 헷갈릴 수 있습니다. 사이트 카드 문구에 한 줄 설명을 넣을지 검토해 주세요.

## 되돌려야 한다면

```bash
cd ~/hub/src/deploy/wms && docker compose down -v
docker image rm wms-app wms-db
rm ~/hub/src/deploy/wms/.env
crontab -l | grep -v reset-demo.sh | crontab -     # 등록했던 경우만
```
그리고 Cloudflare 터널에서 `wms.donggyun.app` 경로와 DNS의 `wms` CNAME 레코드를 지웁니다.

## 관련 파일

- 배포 설정: [`compose.yaml`](compose.yaml), [`Dockerfile`](Dockerfile), [`entrypoint.sh`](entrypoint.sh), [`reset-demo.sh`](reset-demo.sh)
- 서버 점검 · 백업: [`infra/README.md`](../../infra/README.md)

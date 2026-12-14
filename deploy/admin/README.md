# homelab 관리 화면 (`admin.donggyun.app`)

서버 상태, 그래프, 프로젝트별 컨테이너와 로그, 백업·cron 기록을 한 화면에서 본다.
2차(2026-12-13)부터 **업데이트·켜기·끄기·재시작 버튼**이 있다. 3차(같은 날)부터 **브라우저 터미널**(`/term`)이 있다.

| 구성 | 내용 |
|---|---|
| `admin` | FastAPI, `127.0.0.1:8087` (host 네트워크). 모든 요청에서 Cloudflare Access JWT를 검사하고, 설정이 비었거나 검사에 실패하면 403 |
| `dockerproxy` | docker API **GET만** 허용 (`127.0.0.1:2391`). 정지·실행·exec·이미지는 403 |
| `collect.py` | dg crontab 2분마다. 백업(systemd)·cron·밤 작업 로그·소스 커밋·업데이트 수 → `~/.local/state/homelab-admin/host.json` (가린 뒤 저장) |
| 그래프 | Prometheus(node_exporter) 서버 전체 지표. 컨테이너 메모리는 docker stats |
| `runner.py` | dg crontab 1분마다(안에서 10초 간격). 버튼 요청 파일을 읽어 **정해 둔 동작만** 실행 |
| `term.sh` | dg crontab 1분마다. ttyd(`~/.local/bin/ttyd`)가 꺼져 있으면 유닉스 소켓으로 다시 띄운다 |

## 경고 (위쪽 띠)

- 여유 메모리(`MemAvailable`) 2GB 아래 주의, 1GB 아래 위험. 지난 7일 최저가 2GB 아래면 안내 (Dativus 이사 시점 판단용)
- 스왑 85%↑, 디스크 85%↑, 재부팅 필요, apt 업데이트 대기, 백업 실패, 수집기 멈춤
- 화면을 열었을 때만 보인다 (디스코드로 보내지 않음)

## 버튼 (2차)

- **앱은 docker에 쓰지 못한다.** 버튼을 누르면 `~/.local/state/homelab-admin/actions/<id>.json`에 요청만 남긴다. 앱은 dg uid로 돌고 docker 그룹이 없다.
- `runner.py`가 그 요청을 처리한다.
  - `ACTIONS` 표에 있는 프로젝트·동작일 때만 실행하고, 실행하는 명령은 고정이다. 요청에 든 글자는 명령에 들어가지 않는다.
  - 표에 없는 요청은 `rejected`로 남긴다.
- 허용 표
  - 제자리, 스펙 오디세이, 라이프코치, Dativus: 업데이트·켜기·끄기·재시작
  - Dativus Brain: 켜기·끄기·재시작
  - 사이트·터널·모니터링·관리 화면·WMS(다른 세션 담당)는 버튼 없음
- 업데이트 방식
  - 제자리(팀 저장소): `lib.sh update_pinned`로 main 최신 커밋에 고정한다. `docs/erd`·`db`·`docker`가 바뀐 커밋이면 거부하니, README대로 손으로 한다.
  - 스펙 오디세이·라이프코치: 자동 반영을 지금 한 번 돌린다.
  - Dativus: Dativus 저장소의 `deploy/auto-update.sh`를 돌린다.
- 실패하면 이전 커밋으로 되돌린다. 빌드는 자동 반영과 같은 잠금으로 하나씩만 돈다.
- 끈 프로젝트는 자동 반영이 건너뛴다 (`lib.sh is_off`). 예외로 Dativus 타이머는 꺼 둔 상태를 모른다.
- CSRF 막기: POST는 `X-Admin-Request: 1` 머리말 + Origin 일치 + JSON일 때만 받는다.
- 새 커밋 감지: `collect.py`가 10분에 한 번 `git fetch`·`ls-remote`를 하고, 그 결과로 카드에 "새 커밋 N개"를 띄운다.

## 터미널 (3차)

관리 화면 위쪽 **터미널 ↗** → `admin.donggyun.app/term`. 서버 `dg` 계정 셸이다 (sudo는 비밀번호를 직접 입력).

```
브라우저 xterm.js ─wss─ Cloudflare Access ─ 앱 /api/term/ws (JWT·Origin 다시 검사)
                                             └─ 유닉스 소켓 ~/.local/state/homelab-admin/term/ttyd.sock (폴더 700)
                                                 └─ ttyd (dg) ─ tmux new -A -s web
```

- **포트가 없다.** ttyd는 TCP를 열지 않고 소켓만 쓴다. 그 소켓에 붙는 건 관리 화면 컨테이너뿐이다.
- 웹소켓은 http 미들웨어를 타지 않으므로 `term_ws`에서 같은 JWT 검사 + Origin이 `ADMIN_ORIGIN`과 같은지 본다 (다른 사이트가 쿠키를 실어 여는 것 차단).
- 동시 2창, 입력 없이 30분이면 연결만 끊는다. 셸은 tmux `web` 세션이라 창을 닫아도 남고 다시 열면 이어진다.
- 열고 닫을 때 컨테이너 로그에 남는다: `docker logs admin-admin-1 | grep term`.
- ttyd: 공식 릴리스 1.7.7 정적 바이너리(SHA256 확인). apt 패키지는 root `login` 서비스를 켜는 기본 설정이라 쓰지 않았다.
  다시 받기: `curl -LO https://github.com/tsl0922/ttyd/releases/download/1.7.7/ttyd.x86_64` → `SHA256SUMS`와 비교 → `install -m755 ttyd.x86_64 ~/.local/bin/ttyd`.
- xterm.js 6.0.0 + addon-fit 0.11.0은 `app/static/vendor/`에 넣어 둠(MIT, npm integrity 확인). 외부 CDN 없음.
  xterm이 `<style>`을 만들어서 `/term` 화면만 CSP `style-src 'unsafe-inline'`(스크립트는 그대로 `'self'`).
- 끄기: `bash term.sh stop` 후 crontab의 term.sh 줄을 주석 처리.

## 들어오는 길 (순서 중요)

1. **Access 먼저:** Cloudflare Zero Trust → Access → Applications → Add → Self-hosted
   - 도메인 `admin.donggyun.app`
   - 정책 Allow, Include → Emails = 본인 이메일
   - 로그인 방식: One-time PIN (기본값)
2. Access 앱의 **AUD 태그**와 팀 도메인(`<팀>.cloudflareaccess.com`)을 `.env`에 넣는다. 그 뒤 `docker compose up -d`.
3. **그다음에** Tunnel → Public Hostname에서 `admin.donggyun.app` → `http://127.0.0.1:8087`을 추가한다.

Access 없이 주소만 열려도 앱이 403을 준다 (열린 상태로 시작하지 않는다).

## 띄우기

```bash
cd /home/dg/hub/src/deploy/admin
cp .env.example .env && chmod 600 .env   # 값 채우기
docker compose up -d --build
```

## 보안 메모

- 화면에 넣는 모든 글(로그·커밋 메시지)은 `textContent`로만 넣는다. 로그는 `app/masking.py`로 가린다: 토큰, 비밀번호, 웹훅, 긴 16진수, 이메일, 방문자 IP 뒤 두 자리, Tailscale 주소.
- docker 프록시는 GET을 허용하므로 `inspect`(환경 변수)도 읽힌다. 그래서 서버 안(127.0.0.1)에만 열고, 앱은 inspect를 쓰지 않는다.
- 테스트: `docker run --rm -v "$PWD":/src:ro -w /src python:3.12-slim sh -c "pip install -q -r requirements.txt pytest && PYTHONPATH=app python -m pytest -q -p no:cacheprovider tests"`

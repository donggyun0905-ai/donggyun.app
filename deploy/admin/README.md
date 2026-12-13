# homelab 관리 화면 (`admin.donggyun.app`)

서버 상태, 그래프, 프로젝트별 컨테이너와 로그, 백업·cron 기록을 한 화면에서 본다.
**1차는 읽기 전용**이다. 업데이트 버튼, 켜기/끄기, OS 연결은 2차 이후에 넣는다.

| 구성 | 내용 |
|---|---|
| `admin` | FastAPI, `127.0.0.1:8087` (host 네트워크). 모든 요청에서 Cloudflare Access JWT를 검사하고, 설정이 비었거나 검사에 실패하면 403 |
| `dockerproxy` | docker API **GET만** 허용 (`127.0.0.1:2391`). 정지·실행·exec·이미지는 403 |
| `collect.py` | dg crontab 2분마다. 백업(systemd)·cron·밤 작업 로그·소스 커밋·업데이트 수 → `~/.local/state/homelab-admin/host.json` (가린 뒤 저장) |
| 그래프 | Prometheus(node_exporter) 서버 전체 지표. 컨테이너 메모리는 docker stats |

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

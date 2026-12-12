# donggyun.app

강동균의 프로젝트 모음 사이트입니다. → **https://donggyun.app**

집에 있는 미니 PC 한 대(homelab)에서 직접 서비스합니다.

## 구조

```
방문자 ─▶ donggyun.app (Cloudflare, HTTPS)
            ══ Cloudflare Tunnel ══▶ homelab (Ubuntu · Docker)
                                       └─ nginx ─▶ 이 저장소의 site/
```

- **공유기 포트를 열지 않습니다.** 서버가 Cloudflare 쪽으로 먼저 연결(Tunnel)을 맺고, 그 연결로만 요청이 들어옵니다. 집 IP도 드러나지 않습니다.
- nginx 컨테이너는 서버 안(`127.0.0.1`)에서만 열려 있고, 이 저장소의 `site/` 폴더만 공개합니다. `.git`이나 README는 공개되지 않습니다.
- 서버 관리 도구(SSH, code-server, Grafana)는 인터넷에 공개하지 않고 Tailscale 사설망 안에서만 씁니다.

## 배포 방식

```
main에 push ─▶ 서버가 5분마다 git pull (--ff-only) ─▶ nginx가 바로 새 파일을 제공
```

빌드 단계가 없는 정적 페이지라, 서버는 최신 커밋을 받기만 하면 됩니다.
`--ff-only`라서 서버 쪽 파일이 저장소와 달라지면 덮어쓰지 않고 멈춥니다.

## 폴더

| 경로 | 내용 |
|---|---|
| `site/index.html` | 페이지 전체 (HTML · CSS · JS 한 파일, 외부 스크립트 없음) |

## 디자인

- 카드·레이아웃: 글래스모피즘 (반투명 유리 + 배경 흐림)
- 버튼·토글·수치 위젯: 뉴모피즘
- 밝은/어두운 테마 (시스템 설정을 따르고, 오른쪽 위 토글로 바꿀 수 있음)
- 폭 390px 휴대폰 화면까지 대응

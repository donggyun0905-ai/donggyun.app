#!/usr/bin/env bash
# 서버 상태 점검 (읽기 전용). 아무것도 바꾸지 않고, 보기만 한다.
#
#   sudo bash infra/inspect.sh > ~/inspect.txt
#   less ~/inspect.txt        # 붙여 넣기 전에 꼭 한 번 훑어보기
#
# 출력에서 IP 주소, 이메일, 비밀번호·토큰·키처럼 보이는 값, 디스코드 웹훅 주소, Tailscale 주소는 자동으로 가린다.
# 자동 가리기는 완벽하지 않다 → 공유 전에 직접 확인할 것.
# 일부러 읽지 않는 것: .env 파일, 셸 기록(.bash_history), SSH 키 내용, cloudflared 인증 파일.
set -uo pipefail
export LC_ALL=C.UTF-8

if [[ $EUID -ne 0 ]]; then
  echo "root 권한이 있어야 전부 볼 수 있습니다:  sudo bash $0 > ~/inspect.txt" >&2
  exit 1
fi

# ── 가리기 필터 ──
mask() {
  perl -pe '
    s#https?://(?:canary\.|ptb\.)?discord(?:app)?\.com/api/webhooks/\S+#[웹훅 가림]#gi;
    s/(?<!no)((?:password|passwd|pwd|secret|token|api[_-]?key|access[_-]?key|private[_-]?key|webhook|credential|auth[_-]?key|authorization)\w*\s*[=:]\s*)(?:bearer\s+|basic\s+)?("[^"]*"|\x27[^\x27]*\x27|\S+)/$1***/gi;
    s/(--?(?:password|passwd|pass|token|secret|api-key|key)[ =])("[^"]*"|\x27[^\x27]*\x27|\S+)/$1***/gi;
    s/\b(bearer\s+)\S+/$1***/gi;
    s/\b[\w.+-]+@[\w-]+(?:\.[\w-]+)+\b/[이메일 가림]/g;
    s/\b[\w-]+(?:\.[\w-]+)*\.ts\.net\b/[tailnet 가림]/gi;
    s/\b(?!127\.)(?!0\.0\.0\.0\b)(?:\d{1,3}\.){3}\d{1,3}\b/x.x.x.x/g;
    s/\b(?:[0-9a-f]{1,4}:){3,}[0-9a-f:]*[0-9a-f]\b/[IPv6 가림]/gi;
    s/[A-Za-z0-9_+=-]{40,}/[긴 토큰 가림]/g;
  '
}

section() { printf '\n==================== %s ====================\n' "$1"; }
have()    { command -v "$1" >/dev/null 2>&1; }

{
echo "서버 점검 결과 — $(date '+%F %T %Z')"
echo "※ 붙여 넣기 전에 한 번 훑어보세요. 가려지지 않은 비밀값이 있으면 직접 지우세요."

section "시스템"
grep -E '^PRETTY_NAME' /etc/os-release
echo "커널: $(uname -r) · 아키텍처: $(uname -m)"
echo "가동: $(uptime -p) · 시간대: $(timedatectl show -p Timezone --value 2>/dev/null)"
echo "CPU: $(nproc)코어"
free -h | sed 's/^/  /'
df -h -x tmpfs -x devtmpfs -x overlay -x squashfs 2>/dev/null | sed 's/^/  /'
if [[ -r /sys/class/thermal/thermal_zone0/temp ]]; then
  echo "CPU 온도: $(( $(cat /sys/class/thermal/thermal_zone0/temp) / 1000 ))°C"
fi

section "계정 (로그인 가능한 사람 계정 + root)"
awk -F: '(($3>=1000 && $3<65534) || $3==0) && $7 !~ /(nologin|false)$/ {printf "  %-14s uid=%-6s shell=%s\n",$1,$3,$7}' /etc/passwd
echo "sudo 그룹: $(getent group sudo | cut -d: -f4)"
echo "비밀번호 없이 sudo (NOPASSWD) 설정:"
grep -rhsE '^[^#].*NOPASSWD' /etc/sudoers /etc/sudoers.d/ | sed 's/^/  /' || echo "  없음"
echo "SSH 공개키 개수 (내용은 출력하지 않음):"
for f in /root/.ssh/authorized_keys /home/*/.ssh/authorized_keys; do
  [[ -f $f ]] && printf '  %-40s %s개\n' "$f" "$(grep -cvE '^\s*(#|$)' "$f")"
done

section "SSH 설정 (실제 적용값)"
if have sshd; then
  sshd -T 2>/dev/null | grep -Ei '^(port|listenaddress|permitrootlogin|passwordauthentication|kbdinteractiveauthentication|pubkeyauthentication|authenticationmethods|allowusers|allowgroups|maxauthtries|x11forwarding|permitemptypasswords) ' | sed 's/^/  /'
else
  echo "  sshd 없음"
fi

section "방화벽"
if have ufw; then ufw status verbose | sed 's/^/  /'; else echo "  ufw 없음"; fi
echo "nftables 규칙 수: $(nft list ruleset 2>/dev/null | grep -c . || echo 0)"

section "열려 있는 포트 (밖에서 접속 가능한 것은 0.0.0.0·[::]·x.x.x.x)"
ss -tulpnH 2>/dev/null | awk '{printf "  %-5s %-28s %s\n",$1,$5,$7}' | sort -u

section "침입 차단 · 자동 업데이트"
if have fail2ban-client; then fail2ban-client status 2>/dev/null | sed 's/^/  /'; else echo "  fail2ban 없음"; fi
echo "unattended-upgrades: $(systemctl is-active unattended-upgrades 2>/dev/null)"
grep -hsE 'Unattended-Upgrade|Update-Package-Lists' /etc/apt/apt.conf.d/20auto-upgrades | sed 's/^/  /'
echo "적용 안 된 업데이트: $(apt list --upgradable 2>/dev/null | grep -c upgradable)개 (보안 $(apt list --upgradable 2>/dev/null | grep -c -- '-security'))"
[[ -f /var/run/reboot-required ]] && echo "※ 재부팅이 필요한 업데이트가 있습니다"

section "서비스 · 예약 작업"
echo "실패한 서비스:"; systemctl --failed --no-legend --plain 2>/dev/null | sed 's/^/  /'
echo "실행 중인 주요 서비스:"
for s in docker containerd tailscaled cloudflared nginx ssh fail2ban prometheus-node-exporter node_exporter; do
  st=$(systemctl is-active "$s" 2>/dev/null) && printf '  %-26s %s\n' "$s" "$st"
done
echo "systemd 타이머 (기본 타이머 제외):"
systemctl list-timers --all --no-legend --plain 2>/dev/null | grep -vE 'apt-daily|man-db|fstrim|logrotate|e2scrub|motd-news|dpkg-db|systemd-tmpfiles|update-notifier|fwupd|sysstat|ua-timer|snapd' | awk '{print "  " $(NF-1), "→", $NF}'
echo "crontab (주석·빈 줄 제외):"
for u in root $(awk -F: '$3>=1000 && $3<65534 {print $1}' /etc/passwd); do
  crontab -l -u "$u" 2>/dev/null | grep -vE '^\s*(#|$)' | sed "s/^/  [$u] /"
done
grep -hvsE '^\s*(#|$)|^(SHELL|PATH|MAILTO)=' /etc/cron.d/* | sed 's/^/  [cron.d] /'

section "Docker"
if have docker; then
  docker version --format '  엔진 {{.Server.Version}} · compose '"$(docker compose version --short 2>/dev/null)"
  echo "컨테이너:"
  docker ps -a --format '  {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}' | { if have column; then column -t -s $'\t'; else cat; fi; }
  echo "compose 프로젝트:"
  docker compose ls -a 2>/dev/null | sed 's/^/  /'
  echo "컨테이너별 메모리 한도 · 재시작 정책 · 로그 설정:"
  # shellcheck disable=SC2016  # Go 템플릿이라 일부러 작은따옴표
  docker ps -q | xargs -r docker inspect --format '  {{.Name}}  mem={{.HostConfig.Memory}}  restart={{.HostConfig.RestartPolicy.Name}}  log={{.HostConfig.LogConfig.Type}}{{range $k,$v := .HostConfig.LogConfig.Config}} {{$k}}={{$v}}{{end}}'
  echo "daemon.json:"; if [[ -f /etc/docker/daemon.json ]]; then sed 's/^/  /' /etc/docker/daemon.json; else echo "  없음 (로그 크기 제한 없음)"; fi
  echo "디스크 사용:"; docker system df 2>/dev/null | sed 's/^/  /'
  echo "가장 큰 컨테이너 로그 5개:"
  du -sh /var/lib/docker/containers/*/*-json.log 2>/dev/null | sort -rh | head -5 | sed 's/^/  /'
else
  echo "  docker 없음"
fi

section "nginx (사이트 경로·프록시 줄만)"
ng=$(docker ps --format '{{.Names}} {{.Image}}' 2>/dev/null | awk '$2 ~ /nginx/ {print $1; exit}')
if [[ -n $ng ]]; then
  echo "  컨테이너: $ng"
  docker inspect --format '{{range .Mounts}}  마운트 {{.Source}} → {{.Destination}} ({{if .RW}}쓰기{{else}}읽기 전용{{end}}){{"\n"}}{{end}}' "$ng"
  docker exec "$ng" nginx -T 2>/dev/null | grep -E '^\s*(server_name|listen|root|location|proxy_pass|add_header|autoindex|server_tokens|limit_req)' | sed 's/^\s*/  /'
elif have nginx; then
  nginx -T 2>/dev/null | grep -E '^\s*(server_name|listen|root|location|proxy_pass|add_header|autoindex|server_tokens|limit_req)' | sed 's/^\s*/  /'
else
  echo "  nginx를 찾지 못함"
fi

section "Cloudflare Tunnel (공개 주소 → 서버 안 주소, 인증 정보는 읽지 않음)"
for c in /etc/cloudflared/config.yml /root/.cloudflared/config.yml /home/*/.cloudflared/config.yml; do
  [[ -f $c ]] || continue
  echo "  설정 파일: $c"
  grep -E '^\s*-?\s*(hostname|service):' "$c" | sed 's/^\s*/    /'
done
docker ps --format '{{.Names}} {{.Image}}' 2>/dev/null | awk '$2 ~ /cloudflared/ {print "  컨테이너로 실행 중: " $1 " (토큰 방식이면 공개 주소 설정은 Cloudflare 대시보드에 있음)"}'
echo "  서비스 상태: $(systemctl is-active cloudflared 2>/dev/null)"

section "Tailscale"
if have tailscale; then
  echo "  버전: $(tailscale version | head -1) · 상태: $(tailscale status --json 2>/dev/null | grep -m1 -oE '"BackendState": *"[^"]+"' | cut -d'"' -f4)"
  echo "  연결된 기기 수: $(tailscale status 2>/dev/null | grep -cvE '^\s*(#|$)')"
else
  echo "  tailscale 없음"
fi

section "사이트 자동 배포 (git 저장소)"
find /home /opt /srv -maxdepth 5 -name .git -type d 2>/dev/null | while read -r g; do
  d=${g%/.git}
  url=$(git -C "$d" config --get remote.origin.url 2>/dev/null)
  echo "  $d"
  echo "    원격: $url · 브랜치: $(git -C "$d" branch --show-current 2>/dev/null)"
  echo "    최신: $(git -C "$d" log -1 --format='%h %cr — %s' 2>/dev/null)"
  echo "    로컬에서 바뀐 파일: $(git -C "$d" status --porcelain 2>/dev/null | wc -l)개"
done

section "로그 · 백업"
echo "journald 사용량: $(journalctl --disk-usage 2>/dev/null | grep -oE '[0-9.]+[KMGT]?B?' | head -1)"
if [[ -d /var/backups/homelab ]]; then
  echo "homelab 백업: 설치됨 · 마지막 성공 $(date -d "@$(cat /var/backups/homelab/last-success 2>/dev/null || echo 0)" '+%F %T' 2>/dev/null)"
else
  echo "homelab 백업: 아직 없음"
fi
echo "restic: $(have restic && restic version | cut -d' ' -f2 || echo 없음)"
echo
echo "점검 끝."
} 2>&1 | mask

#!/usr/bin/env bash
# 백업 설치 (서버에서 한 번, 스크립트를 고친 뒤에도 다시 실행):  sudo bash infra/backup/install.sh
#
# 스크립트를 저장소에서 바로 실행하지 않고 root 전용 위치(/usr/local/sbin)로 복사한다.
# 저장소는 5분마다 자동으로 pull되므로, 저장소 파일을 root 타이머가 그대로 실행하면
# "main에 push할 수 있는 사람 = 서버 root"가 되어 버리기 때문이다. 바뀐 내용은 이 설치를 다시 돌려야 반영된다.
set -Eeuo pipefail

[[ $EUID -eq 0 ]] || { echo "root로 실행하세요:  sudo bash $0" >&2; exit 1; }
here=$(cd "$(dirname "$0")" && pwd)

missing=()
for c in docker restic curl flock gzip; do command -v "$c" >/dev/null || missing+=("$c"); done
if (( ${#missing[@]} )); then
  echo "먼저 설치가 필요합니다: ${missing[*]}" >&2
  echo "  예) sudo apt-get install -y restic" >&2
  exit 1
fi

install -d -m 700 /etc/homelab
install -d -m 700 /var/backups/homelab /var/cache/restic

install -m 750 "$here/backup.sh"  /usr/local/sbin/homelab-backup
install -m 750 "$here/restore.sh" /usr/local/sbin/homelab-restore
install -m 644 "$here/homelab-backup.service" /etc/systemd/system/homelab-backup.service
install -m 644 "$here/homelab-backup.timer"   /etc/systemd/system/homelab-backup.timer

if [[ ! -e /etc/homelab/backup.env ]]; then
  install -m 600 "$here/backup.env.example" /etc/homelab/backup.env
  echo "설정 파일을 만들었습니다: /etc/homelab/backup.env  (값을 채우세요)"
fi
chmod 600 /etc/homelab/backup.env

systemctl daemon-reload
systemctl enable --now homelab-backup.timer >/dev/null
echo
echo "설치 완료. 다음 실행 예정:"
systemctl list-timers homelab-backup.timer --no-pager | sed -n '1,2p'
echo
echo "지금 한 번 실행해 보기:   sudo systemctl start homelab-backup && journalctl -u homelab-backup -n 30 --no-pager"
echo "복구 시험:                sudo homelab-restore test"

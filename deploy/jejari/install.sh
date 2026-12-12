#!/usr/bin/env bash
# 제자리 시간표 갱신 타이머 설치:  sudo bash /home/dg/hub/src/deploy/jejari/install.sh
# 유닛 파일만 /etc/systemd/system으로 복사한다 (서비스는 root가 아니라 dg로 돈다).
set -Eeuo pipefail
[[ $EUID -eq 0 ]] || { echo "root로 실행하세요:  sudo bash $0" >&2; exit 1; }
here=$(cd "$(dirname "$0")" && pwd)

[[ -f /home/dg/hub/jejari/deploy/tago-refresh.sh ]] || { echo "팀 저장소가 없습니다: /home/dg/hub/jejari" >&2; exit 1; }

install -m 644 "$here/jejari-tago.service" /etc/systemd/system/jejari-tago.service
install -m 644 "$here/jejari-tago.timer"   /etc/systemd/system/jejari-tago.timer
systemctl daemon-reload
systemctl enable --now jejari-tago.timer >/dev/null
echo "설치 완료. 다음 실행 예정:"
systemctl list-timers jejari-tago.timer --no-pager | sed -n '1,2p'
echo
echo "지금 한 번 (처음은 두 달 치라 오래 걸림):  sudo systemctl start jejari-tago"
echo "기록:                                     sudo journalctl -u jejari-tago -n 30 --no-pager"

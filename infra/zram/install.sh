#!/usr/bin/env bash
# zram 켜기 (서버에서 한 번):  sudo bash infra/zram/install.sh
#   되돌리기: sudo swapoff /dev/zram0; sudo rm /etc/systemd/zram-generator.conf /etc/sysctl.d/99-zram.conf;
#             sudo apt-get remove -y systemd-zram-generator; sudo sysctl vm.swappiness=60 vm.page-cluster=3
# 컨테이너는 멈추지 않는다. 디스크 스왑(/swap.img)은 그대로 두고, zram이 먼저 쓰인다.
set -Eeuo pipefail
[[ $EUID -eq 0 ]] || { echo "root로 실행하세요:  sudo bash $0" >&2; exit 1; }
here=$(cd "$(dirname "$0")" && pwd)

apt-get install -y systemd-zram-generator
install -m 644 "$here/zram-generator.conf" /etc/systemd/zram-generator.conf
install -m 644 "$here/99-zram.conf"        /etc/sysctl.d/99-zram.conf
sysctl -q --load /etc/sysctl.d/99-zram.conf

systemctl daemon-reload
systemctl restart systemd-zram-setup@zram0.service
systemctl start dev-zram0.swap   # 스왑 켜기까지 기다린 뒤 아래에 보여 준다

echo
swapon --show
echo "swappiness=$(cat /proc/sys/vm/swappiness) page-cluster=$(cat /proc/sys/vm/page-cluster)"
zramctl

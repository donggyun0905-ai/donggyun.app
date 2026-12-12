#!/bin/sh
# 공개 데모라 누구나 데이터를 바꿀 수 있으므로, 매일 DB를 시드 상태로 되돌린다.
# crontab 예:  0 4 * * * /home/dg/hub/src/deploy/wms/reset-demo.sh >/dev/null 2>&1
set -eu
cd "$(dirname "$0")"
docker compose down -v
docker compose up -d

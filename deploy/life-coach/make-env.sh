#!/usr/bin/env bash
# 라이프코치 homelab .env를 새로 만든다 (서버에서 dg로 한 번). 값은 화면에 출력하지 않는다.
#   bash /home/dg/hub/src/deploy/life-coach/make-env.sh
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
OUT="$HERE/.env"
[[ ! -e $OUT ]] || { echo "이미 있습니다: $OUT (덮어쓰지 않음)"; exit 1; }
umask 077
cat > "$OUT" <<ENV
# 라이프코치 homelab .env — $(date +%F) make-env.sh로 생성. 커밋·공유 금지 (권한 600)
POSTGRES_PASSWORD=$(openssl rand -hex 24)
ADMIN_TOKEN=
GOOGLE_API_KEY=
GOOGLE_APPLICATION_CREDENTIALS_JSON=
PILL_DAILY_PER_DEVICE=20
PILL_DAILY_TOTAL=200
ENV
echo "만들었습니다: $OUT (권한 $(stat -c %a "$OUT")). 알약 분석을 쓰려면 GOOGLE_API_KEY를 nano로 채우세요."

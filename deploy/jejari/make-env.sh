#!/usr/bin/env bash
# 제자리 homelab용 .env를 새로 만든다 (서버에서 dg로 한 번). 값은 화면에 출력하지 않는다.
#
#   bash /home/dg/hub/src/deploy/jejari/make-env.sh            → /home/dg/hub/jejari/.env
#
# 팀 deploy/make-server-env.sh를 바탕으로, 이 서버에 맞게 바꾼 점
#   - 팀 공용 키(JEJARI_HMAC_KEY)도 새로 만든다. 이 서버는 팀 서버와 데이터를 잇지 않는 별도 데모
#   - COMPOSE_FILE: compose.yaml + homelab 덧붙임 → 그 폴더에서 docker compose 만 치면 됨
#   - Redis 256mb, 관리자 화면 "배포" 버튼 끔, Grafana·Discord·도메인 칸 없음 (쓰지 않음)
#   - 공공데이터 키·Groq 키는 빈칸 → 사람이 nano로 채운다
set -euo pipefail
SRC=${JEJARI_SRC:-/home/dg/hub/jejari}
HERE=$(cd "$(dirname "$0")" && pwd)
OUT="$SRC/.env"

[[ -f $SRC/compose.yaml ]] || { echo "팀 저장소가 없습니다: $SRC (README 설치 1단계)"; exit 1; }
[[ ! -e $OUT ]] || { echo "이미 있습니다: $OUT (덮어쓰지 않음)"; exit 1; }
command -v openssl >/dev/null || { echo "openssl이 필요합니다"; exit 1; }

alnum() { openssl rand -base64 48 | tr -dc 'A-Za-z0-9' | cut -c1-"${1:-24}"; }   # URI·명령줄에 안전한 문자만
b64()   { openssl rand -base64 32; }

umask 077
cat > "$OUT" <<EOF
# 제자리 homelab .env — $(date +%F) make-env.sh로 생성. 커밋·공유 금지 (권한 600)
COMPOSE_FILE=compose.yaml:$HERE/compose.homelab.yaml
HOMELAB_JEJARI_DIR=$HERE

ORACLE_PASSWORD=$(alnum)
ORACLE_APP_USER=jejari
ORACLE_APP_PASSWORD=$(alnum)
ORACLE_SERVICE=FREEPDB1
MONGO_ROOT_USER=root
MONGO_ROOT_PASSWORD=$(alnum)
MONGO_APP_USER=jejari
MONGO_APP_PASSWORD=$(alnum)
REDIS_PASSWORD=$(alnum 32)
REDIS_MAXMEMORY=256mb

JWT_ACTIVE_KID=k1
JWT_SECRET_K1=$(b64)
JWT_REFRESH_COOKIE_SECURE=true
JEJARI_HMAC_KEY=$(b64)
JEJARI_ENC_KEYS=k1:$(b64)
JEJARI_ENC_ACTIVE=k1
JEJARI_PEPPER_KEYS=p1:$(b64)
JEJARI_PEPPER_ACTIVE=p1

# 처음 관리자 계정 (비밀번호는 이 파일에서 직접 확인)
JEJARI_ADMIN_BOOTSTRAP_ID=admin
JEJARI_ADMIN_BOOTSTRAP_PASSWORD=Adm!$(alnum 20)
# 관리자 화면 "배포" 버튼 — 이 서버에서는 끔 (서버 명령을 화면에서 실행하는 기능)
JEJARI_OPS_DEPLOY_ENABLED=false

# 팀 compose의 grafana(이 서버에서는 꺼 둠)가 값을 요구해서 넣어 둔 무작위 값. 쓰이지 않음
GRAFANA_ADMIN_PASSWORD=$(alnum)

# 공공데이터포털 서비스 키 (실제 KTX 시간표, jejari-tago.timer가 씀) — 채우기
DATA_GO_KR_KEY_DEC=
# 챗봇 (선택). 비우면 챗봇만 꺼짐
GROQ_API_KEY=
EOF
chmod 600 "$OUT"
echo "만들었습니다: $OUT (값은 출력하지 않음)"
echo "다음: nano $OUT 에서 DATA_GO_KR_KEY_DEC (와 원하면 GROQ_API_KEY) 채우기"

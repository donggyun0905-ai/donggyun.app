#!/usr/bin/env bash
# 관리 화면 3차 — 브라우저 터미널의 서버 쪽.
# ttyd를 dg 권한으로, 포트 없이 유닉스 소켓(700 폴더 안)으로만 띄운다.
# 그 소켓에 붙을 수 있는 건 관리 화면 컨테이너(Cloudflare Access JWT 검사 뒤)뿐이다.
# dg cron이 매분 이 스크립트를 불러 꺼져 있으면 다시 켠다. 셸은 tmux 'web' 세션이라 창을 닫아도 남는다.
#   끄기:  bash term.sh stop      (cron 줄도 주석 처리해야 다시 안 켜짐)
set -euo pipefail

DIR="$HOME/.local/state/homelab-admin/term"
SOCK="$DIR/ttyd.sock"
TTYD="$HOME/.local/bin/ttyd"
LOG="$HOME/homelab-admin-term.log"

running() { pgrep -u "$(id -u)" -f "^$TTYD -i $SOCK " >/dev/null; }

if [[ "${1:-}" == stop ]]; then
  pkill -u "$(id -u)" -f "^$TTYD -i $SOCK " || true
  rm -f "$SOCK"
  exit 0
fi

[[ -x "$TTYD" ]] || { echo "$(date '+%F %T') ttyd 없음: $TTYD" >>"$LOG"; exit 1; }
mkdir -p "$DIR"
chmod 700 "$DIR"
running && exit 0

rm -f "$SOCK"
cd "$HOME"
export LANG=en_US.UTF-8 TERM=xterm-256color
echo "$(date '+%F %T') ttyd 시작" >>"$LOG"
# -W 입력 허용 · -m 동시 접속 2 · -P 핑 간격 · 실행할 명령은 고정(tmux 세션에 붙기)
umask 077
nohup setsid "$TTYD" -i "$SOCK" -W -m 2 -P 20 \
  tmux new-session -A -s web >>"$LOG" 2>&1 </dev/null &

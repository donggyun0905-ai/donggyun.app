#!/usr/bin/env bash
# homelab 자동 반영 — 프로젝트의 새 커밋을 받아 다시 띄운다. dg crontab 5분마다 (root 아님, sudo 없음)
#   */5 * * * * /home/dg/hub/src/infra/auto-update/auto-update.sh >> $HOME/homelab-auto-update.log 2>&1
#
# - 프로젝트를 하나씩 차례로 처리한다. Dativus 타이머(dati-auto-update)와 같은 잠금을 써서 빌드가 겹치지 않는다
#   (메모리 14GB 서버에서 두 빌드가 겹치면 위험)
# - 다시 띄운 뒤 건강 확인(최대 5분)이 실패하면 이전 커밋으로 되돌리고, 그 커밋은 bad-commits에 적어 다시 받지 않는다
# - 대상과 방식은 아래 "대상" 부분. 팀 저장소(제자리)는 자동으로 하지 않는다 (관리 화면에서 버튼으로)
set -uo pipefail
STATE="$HOME/.local/state/homelab-auto-update"
LOCK="$HOME/.dati-auto-update/lock"           # Dativus deploy/auto-update.sh와 같은 파일
mkdir -p "$STATE" "$(dirname "$LOCK")"
exec 9>"$LOCK"
flock -n 9 || exit 0                           # 다른 반영이 도는 중이면 다음 차례에

log() { echo "[auto-update] $(date '+%F %T') $*"; }
# 같은 '건너뜀' 사유를 5분마다 되풀이해 쓰지 않는다
note() { local f="$STATE/$1.note"; [ "$(cat "$f" 2>/dev/null)" = "$2" ] || { log "$1: $2"; echo "$2" > "$f"; }; }
clear_note() { rm -f "$STATE/$1.note"; }
is_bad() { grep -qx "$2" "$STATE/$1.bad-commits" 2>/dev/null; }

healthy() {   # $1: 확인 주소. 최대 5분
  [ -z "$1" ] && return 0
  for _ in $(seq 1 30); do
    curl -fsS -m 5 -o /dev/null "$1" && return 0
    sleep 10
  done
  return 1
}

# 방식 1) 서버에 소스 폴더가 있는 프로젝트: 폴더를 브랜치 최신으로 당기고 띄운다
#   $1 이름  $2 소스 폴더  $3 따라갈 브랜치  $4 띄우는 명령  $5 확인 주소
update_checkout() {
  local name="$1" dir="$2" branch="$3" up="$4" health="$5" cur new
  cd "$dir" || { note "$name" "폴더 없음 $dir"; return 1; }
  if [ "$(git rev-parse --abbrev-ref HEAD)" != "$branch" ]; then
    note "$name" "지금 브랜치($(git rev-parse --abbrev-ref HEAD))가 따라갈 브랜치($branch)와 달라 건너뜀"; return 0
  fi
  git fetch -q origin "$branch" || { note "$name" "fetch 실패"; return 1; }
  cur="$(git rev-parse HEAD)"; new="$(git rev-parse "origin/$branch")"
  [ "$cur" = "$new" ] && { clear_note "$name"; return 0; }
  is_bad "$name" "$new" && return 0
  if ! git diff --quiet || ! git diff --cached --quiet; then
    note "$name" "서버에서 고친 파일이 있어 건너뜀 (git status 확인)"; return 1
  fi
  git merge -q --ff-only "origin/$branch" || { note "$name" "$branch로 바로 못 넘어감 (서버 쪽 커밋이 있음)"; return 1; }
  clear_note "$name"
  log "$name: ${cur:0:7} → ${new:0:7} 다시 띄우는 중"
  if bash -c "$up" && healthy "$health"; then log "$name: 완료 ${new:0:7}"; return 0; fi
  log "$name: 실패. ${cur:0:7}로 되돌림, ${new:0:7}은 다시 받지 않음"
  echo "$new" >> "$STATE/$name.bad-commits"
  git reset -q --hard "$cur"
  bash -c "$up" && healthy "$health" && log "$name: 되돌리기 완료" || log "$name: 되돌리기도 실패. 손으로 확인 필요"
  return 1
}

# 방식 2) 빌드할 때 GitHub에서 소스를 받는 프로젝트: 원격 브랜치의 커밋을 보고, 그 커밋 번호를 넘겨 빌드한다
#   $1 이름  $2 저장소 주소  $3 브랜치  $4 커밋을 넘길 변수 이름  $5 띄우는 명령  $6 확인 주소
update_remote() {
  local name="$1" repo="$2" branch="$3" var="$4" up="$5" health="$6" cur new
  new="$(git ls-remote "$repo" "refs/heads/$branch" | cut -f1)"
  [ -n "$new" ] || { note "$name" "원격 브랜치를 읽지 못함"; return 1; }
  cur="$(cat "$STATE/$name.deployed" 2>/dev/null || true)"
  [ "$cur" = "$new" ] && { clear_note "$name"; return 0; }
  is_bad "$name" "$new" && return 0
  clear_note "$name"
  log "$name: ${cur:0:7} → ${new:0:7} 다시 띄우는 중"
  if env "$var=$new" bash -c "$up" && healthy "$health"; then
    echo "$new" > "$STATE/$name.deployed"; log "$name: 완료 ${new:0:7}"; return 0
  fi
  echo "$new" >> "$STATE/$name.bad-commits"
  if [ -n "$cur" ]; then
    log "$name: 실패. ${cur:0:7}로 되돌림, ${new:0:7}은 다시 받지 않음"
    env "$var=$cur" bash -c "$up" && healthy "$health" && log "$name: 되돌리기 완료" || log "$name: 되돌리기도 실패. 손으로 확인 필요"
  else
    log "$name: 실패 (되돌릴 기록 없음). 손으로 확인 필요"
  fi
  return 1
}

# ── 대상 ──────────────────────────────────────────────────────────────
rc=0
# 스펙 오디세이: Dockerfile이 ADD 저장소#SPEC_REF로 소스를 받는다 → 커밋 번호를 SPEC_REF로 넘긴다
update_remote spec-odyssey https://github.com/donggyun0905-ai/donggyun0905-ai-project02.git main SPEC_REF \
  "cd /home/dg/hub/src/deploy/spec-odyssey && docker compose up -d --build" \
  http://127.0.0.1:8082/ || rc=1

# 라이프코치: 소스 /home/dg/hub/life-coach 의 main을 따라간다 (지금 브랜치가 main이 아니면 건너뜀)
update_checkout life-coach /home/dg/hub/life-coach main \
  "cd /home/dg/hub/src/deploy/life-coach && docker compose up -d --build" \
  http://127.0.0.1:8085/health || rc=1

# (Dativus·Brain_Data는 Dativus 저장소의 deploy/auto-update.sh + systemd 타이머가 맡는다)
# (제자리는 팀 저장소라 자동으로 하지 않는다. WMS는 다른 세션 담당)

docker image prune -f >/dev/null 2>&1 || true
exit $rc

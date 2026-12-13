# homelab 반영 공용 함수 — auto-update.sh(cron)와 deploy/admin/runner.sh(관리 화면 버튼)가 source 한다
# 규칙: 다시 띄운 뒤 건강 확인(최대 5분)이 실패하면 이전 커밋으로 되돌리고, 그 커밋은 bad-commits에 적어 다시 받지 않는다
STATE="$HOME/.local/state/homelab-auto-update"
BUILD_LOCK="$HOME/.dati-auto-update/lock"      # Dativus deploy/auto-update.sh와 같은 파일 → 빌드가 겹치지 않는다
mkdir -p "$STATE" "$(dirname "$BUILD_LOCK")"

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

# 관리 화면에서 꺼 둔 프로젝트인가 (컨테이너는 있는데 하나도 안 돌고 있음) → 자동 반영이 다시 켜지 않게
is_off() {
  local all running
  all="$(docker ps -aq --filter "label=com.docker.compose.project=$1" | wc -l)"
  running="$(docker ps -q --filter "label=com.docker.compose.project=$1" | wc -l)"
  [ "$all" -gt 0 ] && [ "$running" -eq 0 ]
}

# 방식 1) 서버에 소스 폴더가 있는 프로젝트: 브랜치 최신으로 당기고 띄운다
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

# 방식 2) 빌드할 때 GitHub에서 소스를 받는 프로젝트: 원격 브랜치의 커밋 번호를 넘겨 빌드한다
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

# 방식 3) 정한 커밋에 고정해 두는 프로젝트(팀 저장소): 사람이 버튼을 눌렀을 때만, 브랜치 최신 커밋으로 옮긴다
#   $1 이름  $2 소스 폴더  $3 브랜치  $4 띄우는 명령  $5 확인 주소  $6 바뀌면 손으로 해야 하는 경로들 (공백으로)
update_pinned() {
  local name="$1" dir="$2" branch="$3" up="$4" health="$5" risky="$6" cur new
  cd "$dir" || { log "$name: 폴더 없음 $dir"; return 1; }
  git fetch -q origin "$branch" || { log "$name: fetch 실패"; return 1; }
  cur="$(git rev-parse HEAD)"; new="$(git rev-parse "origin/$branch")"
  [ "$cur" = "$new" ] && { log "$name: 이미 최신 ${cur:0:7}"; return 0; }
  if ! git diff --quiet || ! git diff --cached --quiet; then
    log "$name: 서버에서 고친 파일이 있어 멈춤 (git status 확인)"; return 1
  fi
  # shellcheck disable=SC2086
  if [ -n "$risky" ] && ! git diff --quiet "$cur" "$new" -- $risky; then
    log "$name: DB·인프라 파일($risky)이 바뀐 커밋이라 버튼으로는 반영하지 않음. README대로 손으로"
    git diff --stat "$cur" "$new" -- $risky | tail -n 8
    return 1
  fi
  log "$name: ${cur:0:7} → ${new:0:7} 다시 띄우는 중"
  git checkout -q --detach "$new"
  if bash -c "$up" && healthy "$health"; then
    echo "$new" > "$STATE/$name.deployed"; log "$name: 완료 ${new:0:7}"; return 0
  fi
  log "$name: 실패. ${cur:0:7}로 되돌림"
  git checkout -q --detach "$cur"
  bash -c "$up" && healthy "$health" && log "$name: 되돌리기 완료" || log "$name: 되돌리기도 실패. 손으로 확인 필요"
  return 1
}

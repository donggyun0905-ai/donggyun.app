#!/usr/bin/env bash
# homelab 백업: DB 덤프 → 서버 안에 보관 → (설정돼 있으면) restic으로 집 밖에 암호화 보관
#
# 설정: /etc/homelab/backup.env  (backup.env.example 참고, 저장소에는 올리지 않는다)
# 실행: systemd 타이머(homelab-backup.timer)가 매일 새벽 3시 30분에 실행. 손으로는  sudo homelab-backup
#
# 운영 중인 DB는 멈추지 않는다: InnoDB 일관된 스냅샷(--single-transaction)으로 덤프한다.
set -Eeuo pipefail
umask 077

CONF=${BACKUP_CONF:-/etc/homelab/backup.env}
if [[ ! -r $CONF ]]; then
  echo "설정 파일이 없습니다: $CONF  (backup.env.example을 복사해 채우세요)" >&2
  exit 2
fi
set -a
# shellcheck source=/dev/null
. "$CONF"
set +a

: "${DB_TARGETS:?backup.env에 DB_TARGETS가 필요합니다}"
LOCAL_DIR=${LOCAL_DIR:-/var/backups/homelab}
LOCAL_KEEP_DAYS=${LOCAL_KEEP_DAYS:-7}
KEEP_DAILY=${KEEP_DAILY:-7}
KEEP_WEEKLY=${KEEP_WEEKLY:-4}
KEEP_MONTHLY=${KEEP_MONTHLY:-6}
HOST=$(hostname -s)
STAMP=$(date +%Y%m%d-%H%M%S)
DUMP_DIR=$LOCAL_DIR/dumps        # 날짜별 덤프 (서버 안, LOCAL_KEEP_DAYS일 보관)
LATEST_DIR=$LOCAL_DIR/latest     # 이번 덤프 (restic은 이 폴더를 올린다 → 복구 경로가 항상 같다)

log()    { printf '%s %s\n' "$(date '+%F %T')" "$*"; }
notify() {
  [[ -n ${DISCORD_WEBHOOK_URL:-} ]] || return 0
  curl -fsS -m 10 -H 'Content-Type: application/json' \
       -d "{\"content\":\"$1\"}" "$DISCORD_WEBHOOK_URL" >/dev/null || true
}
on_error() {
  local rc=$? line=$1
  log "실패: ${line}번째 줄 (종료 코드 $rc)"
  notify "⚠️ [$HOST] 백업 실패 — journalctl -u homelab-backup 으로 확인하세요"
  exit "$rc"
}
trap 'on_error $LINENO' ERR

mkdir -p "$DUMP_DIR" "$LATEST_DIR"

# 같은 백업이 겹쳐 돌지 않도록
exec 9>"$LOCAL_DIR/.lock"
flock -n 9 || { log "다른 백업이 이미 실행 중이라 건너뜁니다"; exit 0; }

# ── 1. DB 덤프 ──
# DB_TARGETS="compose프로젝트:DB이름 ..."  예) "spec-odyssey:spec_odyssey"
# 컨테이너는 compose가 붙이는 라벨로 찾는다 (컨테이너 이름이 바뀌어도 동작)
rm -f "$LATEST_DIR"/*.sql.gz
for target in $DB_TARGETS; do
  project=${target%%:*}
  db=${target#*:}
  cid=$(docker ps -q --filter "label=com.docker.compose.project=$project" \
                     --filter "label=com.docker.compose.service=db")
  if [[ -z $cid ]]; then
    log "DB 컨테이너를 찾지 못했습니다: 프로젝트 $project (서비스 이름 db)"
    false
  fi

  out=$DUMP_DIR/$project-$STAMP.sql.gz
  log "덤프 시작: $project / $db"
  # 비밀번호는 컨테이너 안의 환경 변수를 그대로 쓴다 → 서버의 명령줄·로그에 남지 않는다
  docker exec "$cid" sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysqldump -uroot \
      --single-transaction --quick --routines --triggers --events \
      --set-gtid-purged=OFF --no-tablespaces --databases "$1"' sh "$db" \
    | gzip -n -6 > "$out.part"

  # 덤프가 끝까지 써졌는지 확인 (mysqldump는 성공하면 마지막 줄에 "Dump completed"를 남긴다)
  gzip -t "$out.part"
  if ! zcat "$out.part" | tail -n 1 | grep -q 'Dump completed'; then
    log "덤프가 중간에 끊겼습니다: $out.part"
    false
  fi
  mv "$out.part" "$out"
  cp "$out" "$LATEST_DIR/$project.sql.gz"
  log "덤프 완료: $out ($(du -h "$out" | cut -f1))"
done

# 서버 안 보관 기간이 지난 덤프 정리
find "$DUMP_DIR" -name '*.sql.gz' -mtime +"$LOCAL_KEEP_DAYS" -print -delete | sed 's/^/정리: /'

# ── 2. 집 밖 사본 (restic: 올리기 전에 암호화, 바뀐 부분만 전송) ──
if [[ -n ${RESTIC_REPOSITORY:-} ]]; then
  export RESTIC_CACHE_DIR=${RESTIC_CACHE_DIR:-/var/cache/restic}
  extra=()
  # EXTRA_PATHS: 같이 보관할 파일·폴더 (예: 각 앱의 .env). 공백으로 구분
  if [[ -n ${EXTRA_PATHS:-} ]]; then read -r -a extra <<<"$EXTRA_PATHS"; fi

  log "restic 업로드 시작"
  restic backup --host "$HOST" --tag homelab --no-scan "$LATEST_DIR" "${extra[@]}"

  log "restic 오래된 사본 정리 (일 $KEEP_DAILY · 주 $KEEP_WEEKLY · 월 $KEEP_MONTHLY)"
  restic forget --host "$HOST" --tag homelab --prune \
    --keep-daily "$KEEP_DAILY" --keep-weekly "$KEEP_WEEKLY" --keep-monthly "$KEEP_MONTHLY"

  # 일요일마다 저장소 무결성 검사 (데이터 일부를 실제로 내려받아 확인)
  if [[ $(date +%u) == 7 ]]; then
    log "restic 무결성 검사"
    restic check --read-data-subset=10%
  fi
else
  log "RESTIC_REPOSITORY가 비어 있어 서버 안에만 보관합니다 (디스크가 고장 나면 함께 사라집니다)"
fi

# ── 3. 마지막 성공 시각 기록 (Prometheus node_exporter textfile 수집기용, 선택) ──
date +%s > "$LOCAL_DIR/last-success"
if [[ -n ${METRICS_DIR:-} && -d $METRICS_DIR ]]; then
  printf '# HELP homelab_backup_last_success_timestamp_seconds 마지막으로 성공한 백업 시각\n# TYPE homelab_backup_last_success_timestamp_seconds gauge\nhomelab_backup_last_success_timestamp_seconds %s\n' \
    "$(date +%s)" > "$METRICS_DIR/homelab_backup.prom.tmp"
  chmod 644 "$METRICS_DIR/homelab_backup.prom.tmp"
  mv "$METRICS_DIR/homelab_backup.prom.tmp" "$METRICS_DIR/homelab_backup.prom"
fi

log "백업 완료"
if [[ ${NOTIFY_SUCCESS:-0} == 1 ]]; then notify "✅ [$HOST] 백업 완료"; fi

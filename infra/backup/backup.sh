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

DB_TARGETS=${DB_TARGETS:-}          # MySQL     "compose프로젝트:DB이름 ..."
ORACLE_TARGETS=${ORACLE_TARGETS:-}  # Oracle    "compose프로젝트:스키마 ..."   (서비스 이름 oracle)
MONGO_TARGETS=${MONGO_TARGETS:-}    # MongoDB   "compose프로젝트:DB이름 ..."   (서비스 이름 mongo)
POSTGRES_TARGETS=${POSTGRES_TARGETS:-}  # PostgreSQL "compose프로젝트:DB이름 ..." (서비스 이름 db)
ORACLE_PDB=${ORACLE_PDB:-FREEPDB1}
[[ -n "$DB_TARGETS$ORACLE_TARGETS$MONGO_TARGETS$POSTGRES_TARGETS" ]] || { echo "backup.env에 DB_TARGETS·ORACLE_TARGETS·MONGO_TARGETS·POSTGRES_TARGETS 중 하나는 필요합니다" >&2; exit 2; }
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
# 컨테이너는 compose가 붙이는 라벨(프로젝트·서비스 이름)로 찾는다 (컨테이너 이름이 바뀌어도 동작)
find_cid() { # $1=프로젝트 $2=서비스
  local cid
  cid=$(docker ps -q --filter "label=com.docker.compose.project=$1" \
                     --filter "label=com.docker.compose.service=$2")
  if [[ -z $cid ]]; then
    log "DB 컨테이너를 찾지 못했습니다: 프로젝트 $1 (서비스 이름 $2)" >&2
    return 1
  fi
  echo "$cid"
}
# 다 쓴 .part를 날짜별 폴더와 latest/ 에 둔다
keep() { # $1=.part 없는 최종 경로  $2=latest 안 이름
  mv "$1.part" "$1"
  cp "$1" "$LATEST_DIR/$2"
  log "덤프 완료: $1 ($(du -h "$1" | cut -f1))"
}

# 잠든 프로젝트(깨우기 방식, 컨테이너는 있는데 하나도 안 돎): 덤프하지 않고 지난 덤프를 그대로 둔다.
#   잠든 동안 DB는 바뀌지 않으므로 지난 덤프가 곧 최신이다. latest/에 남겨 두어야 restic 사본에서도 안 빠진다.
asleep() { # $1=compose 프로젝트
  local all running
  all=$(docker ps -aq --filter "label=com.docker.compose.project=$1" | wc -l)
  running=$(docker ps -q --filter "label=com.docker.compose.project=$1" | wc -l)
  (( all > 0 && running == 0 ))
}
PREV_DIR=$LOCAL_DIR/latest.prev
mkdir -p "$PREV_DIR"
# 지난 실행이 중간에 실패했으면 그때 옮겨 둔 것부터 되돌린다
find "$PREV_DIR" -maxdepth 1 -name '*.gz' -exec mv -n -t "$LATEST_DIR" {} +
find "$LATEST_DIR" -maxdepth 1 -name '*.gz' -exec mv -t "$PREV_DIR" {} +
keep_prev() { # $1=latest 안 이름
  if [[ -f $PREV_DIR/$1 ]]; then
    mv "$PREV_DIR/$1" "$LATEST_DIR/$1"
    log "잠든 프로젝트라 덤프를 건너뛰고 지난 덤프를 유지: $1"
  else
    log "잠든 프로젝트인데 지난 덤프가 없습니다: $1 (한 번 깨운 뒤 sudo homelab-backup)"
    false
  fi
}

# MySQL — DB_TARGETS="compose프로젝트:DB이름 ..."  예) "spec-odyssey:spec_odyssey"  (서비스 이름 db)
for target in $DB_TARGETS; do
  project=${target%%:*}
  db=${target#*:}
  if asleep "$project"; then keep_prev "$project.sql.gz"; continue; fi
  cid=$(find_cid "$project" db)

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
  keep "$out" "$project.sql.gz"
done

# Oracle — ORACLE_TARGETS="compose프로젝트:스키마 ..."  예) "jejari:JEJARI"  (서비스 이름 oracle)
# Data Pump(expdp)로 스키마 하나를 덤프. 비밀번호 없이 컨테이너 안 OS 인증(/ as sysdba) + ORACLE_PDB_SID로 PDB에 붙는다
# flashback_time=systimestamp: 덤프 시작 시점의 일관된 스냅샷 (운영 중에도 표끼리 어긋나지 않게)
for target in $ORACLE_TARGETS; do
  project=${target%%:*}
  schema=${target#*:}
  if asleep "$project"; then keep_prev "$project-oracle.dmp.gz"; continue; fi
  cid=$(find_cid "$project" oracle)

  out=$DUMP_DIR/$project-oracle-$STAMP.dmp.gz
  log "덤프 시작: $project / Oracle $ORACLE_PDB.$schema"
  docker exec -e ORACLE_PDB_SID="$ORACLE_PDB" "$cid" bash -c '
      expdp "\"/ as sysdba\"" schemas="$1" directory=DATA_PUMP_DIR \
        dumpfile=homelab-backup.dmp logfile=homelab-backup.log reuse_dumpfiles=y flashback_time=systimestamp >/dev/null 2>&1
      d=$(dirname /opt/oracle/admin/*/dpdump/*/homelab-backup.log)
      grep -q "successfully completed" "$d/homelab-backup.log" || { tail -n 5 "$d/homelab-backup.log" >&2; exit 1; }' sh "$schema"
  # 덤프 파일을 꺼내 압축하고, 컨테이너 안 파일은 지운다
  docker exec "$cid" bash -c 'cat /opt/oracle/admin/*/dpdump/*/homelab-backup.dmp' | gzip -n -6 > "$out.part"
  docker exec "$cid" bash -c 'rm -f /opt/oracle/admin/*/dpdump/*/homelab-backup.dmp'
  gzip -t "$out.part"
  [[ $(zcat "$out.part" | wc -c) -gt 0 ]] || { log "Oracle 덤프가 비었습니다: $out.part"; false; }
  keep "$out" "$project-oracle.dmp.gz"
done

# MongoDB — MONGO_TARGETS="compose프로젝트:DB이름 ..."  예) "jejari:jejari"  (서비스 이름 mongo)
# 관리자 비밀번호는 컨테이너 환경 변수 → 컨테이너 안 임시 설정 파일로만 넘긴다 (명령줄에 안 남게)
for target in $MONGO_TARGETS; do
  project=${target%%:*}
  db=${target#*:}
  if asleep "$project"; then keep_prev "$project-mongo.archive.gz"; continue; fi
  cid=$(find_cid "$project" mongo)

  out=$DUMP_DIR/$project-mongo-$STAMP.archive.gz
  log "덤프 시작: $project / MongoDB $db"
  docker exec "$cid" sh -c '
      umask 077; c=$(mktemp)
      printf "password: \"%s\"\n" "$MONGO_INITDB_ROOT_PASSWORD" > "$c"
      mongodump --quiet --config "$c" --username "${MONGO_INITDB_ROOT_USERNAME:-root}" --authenticationDatabase admin \
        --db "$1" --archive
      rc=$?; rm -f "$c"; exit $rc' sh "$db" | gzip -n -6 > "$out.part"
  gzip -t "$out.part"
  [[ $(zcat "$out.part" | wc -c) -gt 0 ]] || { log "MongoDB 덤프가 비었습니다: $out.part"; false; }
  keep "$out" "$project-mongo.archive.gz"
done

# PostgreSQL — POSTGRES_TARGETS="compose프로젝트:DB이름 ..."  예) "life-coach:lifecoach"  (서비스 이름 db)
# 컨테이너 안에서는 로컬 소켓 접속이라 비밀번호가 필요 없다. 계정은 컨테이너의 POSTGRES_USER
for target in $POSTGRES_TARGETS; do
  project=${target%%:*}
  db=${target#*:}
  if asleep "$project"; then keep_prev "$project-postgres.sql.gz"; continue; fi
  cid=$(find_cid "$project" db)

  out=$DUMP_DIR/$project-postgres-$STAMP.sql.gz
  log "덤프 시작: $project / PostgreSQL $db"
  docker exec "$cid" sh -c 'exec pg_dump -U "$POSTGRES_USER" --no-owner --no-privileges "$1"' sh "$db" \
    | gzip -n -6 > "$out.part"
  gzip -t "$out.part"
  # pg_dump는 끝까지 쓰면 마지막에 "PostgreSQL database dump complete"를 남긴다
  if ! zcat "$out.part" | tail -n 5 | grep -q 'PostgreSQL database dump complete'; then
    log "덤프가 중간에 끊겼습니다: $out.part"
    false
  fi
  keep "$out" "$project-postgres.sql.gz"
done

# 이번에 다시 만들지 않은 지난 덤프(대상에서 빠진 것)는 버린다
rm -f "$PREV_DIR"/*.gz

# 서버 안 보관 기간이 지난 덤프 정리
find "$DUMP_DIR" -name '*.gz' -mtime +"$LOCAL_KEEP_DAYS" -print -delete | sed 's/^/정리: /'

# ── 2. 집 밖 사본 (restic: 올리기 전에 암호화, 바뀐 부분만 전송) ──
if [[ -n ${RESTIC_REPOSITORY:-} ]]; then
  export RESTIC_CACHE_DIR=${RESTIC_CACHE_DIR:-/var/cache/restic}
  extra=()
  # EXTRA_PATHS: 같이 보관할 파일·폴더 (예: 각 앱의 .env). 공백으로 구분
  if [[ -n ${EXTRA_PATHS:-} ]]; then read -r -a extra <<<"$EXTRA_PATHS"; fi

  log "restic 업로드 시작"
  restic backup --host "$HOST" --tag homelab --no-scan "$LATEST_DIR" "${extra[@]}"

  log "restic 오래된 사본 정리 (일 $KEEP_DAILY · 주 $KEEP_WEEKLY · 월 $KEEP_MONTHLY)"
  # --group-by host,tags: 백업 대상(경로)을 늘려도 한 묶음으로 보고 정리한다.
  #   (기본값은 경로까지 묶음 기준이라, 대상이 바뀔 때마다 예전 사본이 따로 남아 영영 안 지워진다)
  restic forget --host "$HOST" --tag homelab --group-by host,tags --prune \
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

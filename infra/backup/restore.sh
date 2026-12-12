#!/usr/bin/env bash
# 백업 확인·복구 도구. 운영 중인 DB는 건드리지 않는다.
#
#   sudo homelab-restore list                  restic에 있는 사본 목록
#   sudo homelab-restore fetch [사본] [폴더]    사본을 폴더로 내려받기 (기본: latest → /tmp/homelab-restore)
#   sudo homelab-restore test [덤프파일]        복구 시험: 임시 MySQL 컨테이너에 덤프를 넣어 보고 표마다 행 수를 출력
#                                               (파일을 안 주면 restic 최신 사본, restic이 없으면 서버 안 최신 덤프)
#
# 실제 운영 DB로 되돌리는 방법은 README의 "운영 DB 되돌리기"를 따른다 (실수를 막으려고 일부러 자동화하지 않았다).
set -Eeuo pipefail
umask 077

CONF=${BACKUP_CONF:-/etc/homelab/backup.env}
if [[ -r $CONF ]]; then
  set -a
  # shellcheck source=/dev/null
  . "$CONF"
  set +a
fi
LOCAL_DIR=${LOCAL_DIR:-/var/backups/homelab}
MYSQL_IMAGE=${RESTORE_TEST_IMAGE:-mysql:8.4}
export RESTIC_CACHE_DIR=${RESTIC_CACHE_DIR:-/var/cache/restic}

die() { echo "오류: $*" >&2; exit 1; }
need_restic() { [[ -n ${RESTIC_REPOSITORY:-} ]] || die "backup.env에 RESTIC_REPOSITORY가 없습니다"; }

cmd=${1:-}
case $cmd in
  list)
    need_restic
    restic snapshots --tag homelab
    ;;

  fetch)
    need_restic
    snap=${2:-latest}
    dest=${3:-/tmp/homelab-restore}
    mkdir -p "$dest"
    restic restore "$snap" --target "$dest"
    echo "내려받은 위치: $dest"
    find "$dest" -type f | sed 's/^/  /'
    ;;

  test)
    file=${2:-}
    tmpdir=$(mktemp -d)
    cid=""
    cleanup() {
      if [[ -n $cid ]]; then docker rm -f "$cid" >/dev/null 2>&1 || true; fi
      rm -rf "$tmpdir"
    }
    trap cleanup EXIT

    if [[ -z $file ]]; then
      if [[ -n ${RESTIC_REPOSITORY:-} ]]; then
        echo "▶ restic 최신 사본을 내려받습니다"
        restic restore latest --target "$tmpdir" --include "$LOCAL_DIR/latest" >/dev/null
        file=$(find "$tmpdir" -name '*.sql.gz' | head -n 1)
      else
        echo "▶ restic 설정이 없어 서버 안 최신 덤프로 시험합니다"
        file=$(find "$LOCAL_DIR/dumps" -name '*.sql.gz' -printf '%T@ %p\n' 2>/dev/null | sort -nr | head -n 1 | cut -d' ' -f2- || true)
      fi
    fi
    [[ -n $file && -r $file ]] || die "시험할 덤프 파일을 찾지 못했습니다"
    echo "▶ 덤프: $file ($(du -h "$file" | cut -f1))"
    gzip -t "$file"

    # shellcheck disable=SC2016  # 백틱은 SQL 문법이라 일부러 작은따옴표
    db=$(zcat "$file" | grep -m1 -oE '^USE `[^`]+`' | tr -d '`' | cut -d' ' -f2 || true)
    [[ -n $db ]] || die "덤프에서 DB 이름을 찾지 못했습니다 (--databases로 만든 덤프인지 확인)"

    # 외부와 연결되지 않은(--network none) 임시 MySQL. 비밀번호도 이번 한 번만 쓰고 버린다
    pw=$(head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n')
    echo "▶ 임시 MySQL 컨테이너 시작 ($MYSQL_IMAGE)"
    cid=$(docker run -d --rm --network none -e MYSQL_ROOT_PASSWORD="$pw" "$MYSQL_IMAGE" \
            --character-set-server=utf8mb4 --collation-server=utf8mb4_unicode_ci --lower-case-table-names=1)

    # 초기화가 끝나고 실제 서버(포트 3306)가 뜰 때까지 기다린다 (초기화용 임시 서버는 포트 0)
    for _ in $(seq 1 120); do
      if docker logs "$cid" 2>&1 | grep -q 'ready for connections.*port: 3306'; then break; fi
      sleep 1
    done
    docker logs "$cid" 2>&1 | grep -q 'ready for connections.*port: 3306' || die "임시 MySQL이 2분 안에 뜨지 않았습니다"

    echo "▶ 덤프 불러오는 중"
    start=$(date +%s)
    zcat "$file" | docker exec -i -e MYSQL_PWD="$pw" "$cid" mysql -uroot
    echo "  $(( $(date +%s) - start ))초 걸림"

    echo "▶ 결과: $db"
    tables=$(docker exec -e MYSQL_PWD="$pw" "$cid" mysql -uroot -N -B -e \
      "SELECT table_name FROM information_schema.tables WHERE table_schema='$db' AND table_type='BASE TABLE' ORDER BY table_name")
    [[ -n $tables ]] || die "표가 하나도 없습니다"
    total=0 n=0
    while read -r t; do
      c=$(docker exec -e MYSQL_PWD="$pw" "$cid" mysql -uroot -N -B -e "SELECT COUNT(*) FROM \`$db\`.\`$t\`")
      printf '  %-40s %8s행\n' "$t" "$c"
      total=$((total + c)); n=$((n + 1))
    done <<<"$tables"
    echo "  ── 표 ${n}개, 합계 ${total}행"
    echo "✅ 복구 시험 성공 (임시 컨테이너는 지웁니다)"
    ;;

  *)
    sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'
    exit 1
    ;;
esac

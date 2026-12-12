#!/usr/bin/env bash
# 백업 확인·복구 도구. 운영 중인 DB는 건드리지 않는다.
#
#   sudo homelab-restore list                  restic에 있는 사본 목록
#   sudo homelab-restore fetch [사본] [폴더]    사본을 폴더로 내려받기 (기본: latest → /tmp/homelab-restore)
#   sudo homelab-restore test [덤프파일]        복구 시험: 외부와 끊긴 임시 DB 컨테이너(MySQL·Oracle·MongoDB·PostgreSQL)에 덤프를 넣고
#                                               표·컬렉션마다 개수를 출력 (파일을 안 주면 restic 최신 사본의 덤프 전부,
#                                               restic이 없으면 서버 안 최신 덤프). Oracle은 잠깐 메모리 약 2.5GB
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
ORACLE_IMAGE=${RESTORE_TEST_ORACLE_IMAGE:-gvenzl/oracle-free:23-slim-faststart}
MONGO_IMAGE=${RESTORE_TEST_MONGO_IMAGE:-mongo:8.0}
POSTGRES_IMAGE=${RESTORE_TEST_POSTGRES_IMAGE:-postgres:16-alpine}
ORACLE_PDB=${ORACLE_PDB:-FREEPDB1}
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
    # 파일을 주면 그 하나만, 안 주면 최신 사본의 덤프 전부
    # (MySQL *.sql.gz · Oracle *-oracle.dmp.gz · MongoDB *-mongo.archive.gz · PostgreSQL *-postgres.sql.gz)
    tmpdir=$(mktemp -d)
    cid=""
    net=""
    cleanup() {
      if [[ -n $cid ]]; then docker rm -f "$cid" >/dev/null 2>&1 || true; fi
      if [[ -n $net ]]; then docker network rm "$net" >/dev/null 2>&1 || true; fi
      rm -rf "$tmpdir"
    }
    trap cleanup EXIT
    # 임시 컨테이너 비밀번호: 이번 한 번만 쓰고 버린다
    newpw() { head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n'; }
    wait_log() { # $1=찾을 로그 $2=초 $3=이름
      for _ in $(seq 1 "$2"); do
        if docker logs "$cid" 2>&1 | grep -q "$1"; then return 0; fi
        if [[ $(docker inspect -f '{{.State.Running}}' "$cid" 2>/dev/null) != true ]]; then
          docker logs "$cid" 2>&1 | tail -n 5 >&2
          die "임시 $3이(가) 기동 중에 멈췄습니다"
        fi
        sleep 1
      done
      docker logs "$cid" 2>&1 | tail -n 5 >&2
      die "임시 $3이(가) ${2}초 안에 뜨지 않았습니다"
    }
    stop_tmp() { docker rm -f "$cid" >/dev/null 2>&1 || true; cid=""; }

    test_mysql() {
      local file=$1 db pw tables total=0 n=0 t c start
      # shellcheck disable=SC2016  # 백틱은 SQL 문법이라 일부러 작은따옴표
      db=$(zcat "$file" | grep -m1 -oE '^USE `[^`]+`' | tr -d '`' | cut -d' ' -f2 || true)
      [[ -n $db ]] || die "덤프에서 DB 이름을 찾지 못했습니다 (--databases로 만든 덤프인지 확인)"
      # 외부와 연결되지 않은(--network none) 임시 MySQL
      pw=$(newpw)
      echo "▶ 임시 MySQL 컨테이너 시작 ($MYSQL_IMAGE)"
      cid=$(docker run -d --network none -e MYSQL_ROOT_PASSWORD="$pw" "$MYSQL_IMAGE" \
              --character-set-server=utf8mb4 --collation-server=utf8mb4_unicode_ci --lower-case-table-names=1)
      # 초기화가 끝나고 실제 서버(포트 3306)가 뜰 때까지 (초기화용 임시 서버는 포트 0)
      wait_log 'ready for connections.*port: 3306' 120 MySQL
      echo "▶ 덤프 불러오는 중"
      start=$(date +%s)
      zcat "$file" | docker exec -i -e MYSQL_PWD="$pw" "$cid" mysql -uroot
      echo "  $(( $(date +%s) - start ))초 걸림"
      echo "▶ 결과: MySQL $db"
      tables=$(docker exec -e MYSQL_PWD="$pw" "$cid" mysql -uroot -N -B -e \
        "SELECT table_name FROM information_schema.tables WHERE table_schema='$db' AND table_type='BASE TABLE' ORDER BY table_name")
      [[ -n $tables ]] || die "표가 하나도 없습니다"
      while read -r t; do
        c=$(docker exec -e MYSQL_PWD="$pw" "$cid" mysql -uroot -N -B -e "SELECT COUNT(*) FROM \`$db\`.\`$t\`")
        printf '  %-40s %8s행\n' "$t" "$c"
        total=$((total + c)); n=$((n + 1))
      done <<<"$tables"
      echo "  ── 표 ${n}개, 합계 ${total}행"
      stop_tmp
    }

    test_oracle() {
      local file=$1 out start
      echo "▶ 임시 Oracle 컨테이너 시작 ($ORACLE_IMAGE, 잠깐 메모리 약 2.5GB)"
      # Oracle은 네트워크가 아예 없으면(--network none) 사설 IP가 없어 뜨지 못한다 (ORA-00600 ksipc).
      # 그래서 밖으로 나가는 길이 없는 임시 내부망(--internal)에 띄운다
      net=homelab-restore-$$
      docker network create --internal "$net" >/dev/null
      # 비밀번호: Oracle 규칙(30자 이하, 영문자로 시작)
      cid=$(docker run -d --network "$net" -e ORACLE_PASSWORD="R$(newpw | cut -c1-20)" "$ORACLE_IMAGE")
      wait_log 'DATABASE IS READY TO USE' 300 Oracle
      echo "▶ 덤프 불러오는 중 (impdp)"
      start=$(date +%s)
      # DATA_PUMP_DIR 경로를 DB에 묻고, 새 DB라 폴더가 아직 없으면 만든다
      local dpdir
      dpdir=$(docker exec -i -e ORACLE_PDB_SID="$ORACLE_PDB" "$cid" bash -c 'sqlplus -s / as sysdba' <<'SQL' | tr -d ' \r' | grep -m1 '^/'
SET HEADING OFF FEEDBACK OFF PAGESIZE 0
SELECT directory_path FROM dba_directories WHERE directory_name = 'DATA_PUMP_DIR';
SQL
      ) || die "임시 Oracle에서 DATA_PUMP_DIR을 찾지 못했습니다"
      docker exec "$cid" mkdir -p "$dpdir"
      zcat "$file" | docker exec -i "$cid" bash -c 'cat > "$1/restore-test.dmp"' sh "$dpdir"
      # 덤프에 든 스키마(계정)를 그대로 만든다. 비밀번호 없이 OS 인증 + ORACLE_PDB_SID
      out=$(docker exec -e ORACLE_PDB_SID="$ORACLE_PDB" "$cid" bash -c \
            'impdp "\"/ as sysdba\"" directory=DATA_PUMP_DIR dumpfile=restore-test.dmp logfile=restore-test.log 2>&1' || true)
      grep -qE 'successfully completed|completed with [0-9]+ error' <<<"$out" || { tail -n 8 <<<"$out" >&2; die "impdp 실패"; }
      if grep -q 'completed with' <<<"$out"; then
        echo "  ⚠ impdp 경고 (덤프 밖 계정에 준 권한 등, 데이터와는 무관한 경우가 많음):"
        grep -E '^ORA-' <<<"$out" | sort | uniq -c | head -5 | sed 's/^/    /'
      fi
      echo "  $(( $(date +%s) - start ))초 걸림"
      echo "▶ 결과: Oracle $ORACLE_PDB"
      # 불러온 스키마의 표마다 실제 행 수 (통계가 아니라 COUNT)
      docker exec -i -e ORACLE_PDB_SID="$ORACLE_PDB" "$cid" bash -c 'sqlplus -s / as sysdba' <<'SQL'
SET SERVEROUTPUT ON FEEDBACK OFF HEADING OFF PAGESIZE 0 LINESIZE 200
DECLARE
  c NUMBER; total NUMBER := 0; n NUMBER := 0;
BEGIN
  FOR t IN (SELECT owner, table_name FROM dba_tables
            WHERE owner IN (SELECT username FROM dba_users WHERE oracle_maintained = 'N')
              AND nested = 'NO' AND secondary = 'N' AND table_name NOT LIKE 'SYS\_%' ESCAPE '\'
            ORDER BY owner, table_name) LOOP
    EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM "' || t.owner || '"."' || t.table_name || '"' INTO c;
    DBMS_OUTPUT.PUT_LINE('  ' || RPAD(t.owner || '.' || t.table_name, 40) || LPAD(c, 8) || '행');
    total := total + c; n := n + 1;
  END LOOP;
  IF n = 0 THEN RAISE_APPLICATION_ERROR(-20001, '표가 하나도 없습니다'); END IF;
  DBMS_OUTPUT.PUT_LINE('  ── 표 ' || n || '개, 합계 ' || total || '행');
END;
/
EXIT
SQL
      stop_tmp
      docker network rm "$net" >/dev/null 2>&1 || true; net=""
    }

    test_mongo() {
      local file=$1 start
      echo "▶ 임시 MongoDB 컨테이너 시작 ($MONGO_IMAGE)"
      cid=$(docker run -d --network none "$MONGO_IMAGE")
      wait_log 'Waiting for connections' 120 MongoDB
      echo "▶ 덤프 불러오는 중 (mongorestore)"
      start=$(date +%s)
      zcat "$file" | docker exec -i "$cid" mongorestore --quiet --archive
      echo "  $(( $(date +%s) - start ))초 걸림"
      echo "▶ 결과: MongoDB"
      docker exec "$cid" mongosh --quiet --eval '
        let total = 0, n = 0;
        db.adminCommand({ listDatabases: 1 }).databases
          .filter(d => !["admin", "local", "config"].includes(d.name))
          .forEach(d => {
            const x = db.getSiblingDB(d.name);
            x.getCollectionNames().sort().forEach(c => {
              const k = x.getCollection(c).countDocuments();
              print("  " + (d.name + "." + c).padEnd(40) + String(k).padStart(8) + "건");
              total += k; n++;
            });
          });
        if (n === 0) { print("컬렉션이 하나도 없습니다"); quit(1); }
        print("  ── 컬렉션 " + n + "개, 합계 " + total + "건");'
      stop_tmp
    }

    test_postgres() {
      local file=$1 start
      echo "▶ 임시 PostgreSQL 컨테이너 시작 ($POSTGRES_IMAGE)"
      cid=$(docker run -d --network none -e POSTGRES_PASSWORD="$(newpw)" "$POSTGRES_IMAGE")
      # 초기화용 임시 서버가 한 번 떴다 내려간 뒤 실제 서버가 뜬다 → 두 번째 "ready"를 기다린다
      for _ in $(seq 1 120); do
        [[ $(docker logs "$cid" 2>&1 | grep -c 'database system is ready to accept connections') -ge 2 ]] && break
        sleep 1
      done
      docker exec "$cid" pg_isready -U postgres -q || { docker logs "$cid" 2>&1 | tail -n 5 >&2; die "임시 PostgreSQL이 뜨지 않았습니다"; }
      echo "▶ 덤프 불러오는 중 (psql)"
      start=$(date +%s)
      zcat "$file" | docker exec -i "$cid" psql -q -v ON_ERROR_STOP=1 -U postgres -d postgres >/dev/null
      echo "  $(( $(date +%s) - start ))초 걸림"
      echo "▶ 결과: PostgreSQL"
      docker exec -i "$cid" psql -q -U postgres -d postgres -At 2>&1 <<'SQL' | sed 's/^NOTICE:  //'
DO $$
DECLARE t record; c bigint; total bigint := 0; n int := 0;
BEGIN
  FOR t IN SELECT schemaname, tablename FROM pg_tables
           WHERE schemaname NOT IN ('pg_catalog', 'information_schema') ORDER BY 1, 2 LOOP
    EXECUTE format('SELECT count(*) FROM %I.%I', t.schemaname, t.tablename) INTO c;
    RAISE NOTICE '  %', rpad(t.schemaname || '.' || t.tablename, 40) || lpad(c::text, 8) || '행';
    total := total + c; n := n + 1;
  END LOOP;
  IF n = 0 THEN RAISE EXCEPTION '표가 하나도 없습니다'; END IF;
  RAISE NOTICE '  ── 표 %개, 합계 %행', n, total;
END $$;
SQL
      stop_tmp
    }

    files=()
    if [[ -n ${2:-} ]]; then
      files=("$2")
    else
      if [[ -n ${RESTIC_REPOSITORY:-} ]]; then
        echo "▶ restic 최신 사본을 내려받습니다"
        restic restore latest --target "$tmpdir" --include "$LOCAL_DIR/latest" >/dev/null
        src=$tmpdir
      else
        echo "▶ restic 설정이 없어 서버 안 최신 덤프($LOCAL_DIR/latest)로 시험합니다"
        src=$LOCAL_DIR/latest
      fi
      mapfile -t files < <(find "$src" -type f -name '*.gz' | sort)
    fi
    (( ${#files[@]} )) || die "시험할 덤프 파일을 찾지 못했습니다"

    for file in "${files[@]}"; do
      [[ -r $file ]] || die "읽을 수 없습니다: $file"
      echo
      echo "━━ $(basename "$file") ($(du -h "$file" | cut -f1))"
      gzip -t "$file"
      case $file in
        *-oracle.dmp.gz)     test_oracle "$file" ;;
        *-mongo.archive.gz)  test_mongo  "$file" ;;
        *-postgres.sql.gz)   test_postgres "$file" ;;
        *.sql.gz)            test_mysql  "$file" ;;
        *) echo "  (모르는 형식이라 건너뜀)" ;;
      esac
    done
    echo
    echo "✅ 복구 시험 성공 — 덤프 ${#files[@]}개 (임시 컨테이너는 지웁니다)"
    ;;

  *)
    sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'
    exit 1
    ;;
esac

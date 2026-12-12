# MySQL 공식 이미지가 "빈 볼륨으로 처음 띄울 때 한 번만" 읽는다.
# 실행 권한 없이 두어야 엔트리포인트가 이 파일을 source해서 docker_process_sql 함수를 쓸 수 있다 (Dockerfile에서 --chmod=644).
# 실행할 SQL 목록은 원본 저장소의 scripts/init-db.sh(files=(...))를 그대로 읽어서, 저장소와 순서가 어긋나지 않게 한다.
eval "$(sed -n '/^files=(/,/^)/p' /sql/init-db.sh)"
for f in "${files[@]}"; do
  echo "[init-db] $f"
  docker_process_sql --default-character-set=utf8mb4 < "/sql/$f.sql"
done
echo "[init-db] 완료: ${#files[@]}개 파일"

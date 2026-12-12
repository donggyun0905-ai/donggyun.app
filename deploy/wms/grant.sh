# MYSQL_DATABASE(dmart)는 schema.sql이 직접 만들기 때문에, 앱 계정 권한을 여기서 다시 준다.
# 실행 권한 없이(644) 두어야 entrypoint가 source 해서 docker_process_sql을 쓸 수 있다.
docker_process_sql --database=mysql <<<"GRANT ALL PRIVILEGES ON dmart.* TO '${MYSQL_USER}'@'%'; FLUSH PRIVILEGES;"

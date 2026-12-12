#!/bin/sh
# 컨테이너 환경변수로 db.properties를 만든 뒤 톰캣을 띄운다 (비밀번호를 이미지에 굽지 않음).
set -eu
umask 077
cat > /usr/local/tomcat/webapps/dmart/WEB-INF/classes/db.properties <<PROPS
db.url=jdbc:mysql://db:3306/dmart?useSSL=false&allowPublicKeyRetrieval=true&serverTimezone=Asia/Seoul&characterEncoding=UTF-8
db.username=${DB_USER}
db.password=${DB_PASSWORD}
PROPS
exec catalina.sh run

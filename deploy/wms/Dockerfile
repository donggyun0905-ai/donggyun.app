# syntax=docker/dockerfile:1.7
# Project01(물류 창고 재고 추적) 웹 버전. 소스는 GitHub에서 직접 받는다 (서버에 소스 체크아웃 불필요).
# master는 Swing 데스크톱 앱이라 웹 버전은 `web` 브랜치에 있다. 정한 커밋으로 빌드한다 (브랜치 이름으로 두면 빌드할 때마다 결과가 바뀜).
# f1885e3 = 0a996cf(마지막 웹 커밋) + Swing에만 있던 기능 이식 (창고 배치도, 담당 창고 제한, 실시간 갱신 등)
ARG WMS_REPO=https://github.com/donggyun0905-ai/Project01.git
ARG WMS_REF=f1885e3ecdf6f4c60eb0b97d01c287488fa0f946

FROM scratch AS src
ARG WMS_REPO
ARG WMS_REF
ADD ${WMS_REPO}#${WMS_REF} /

# DB: 스키마 + 시드 4개를 FK 순서대로 (ITEM → WAREHOUSE/ZONE → PARTNER/USER → STOCK_LOT)
FROM mysql:8.4 AS db
# 시드 SQL을 넣는 mysql 클라이언트가 한글을 latin1로 읽지 않도록
RUN printf '[client]\ndefault-character-set=utf8mb4\n' > /etc/mysql/conf.d/client-utf8mb4.cnf
COPY --from=src /schema.sql               /docker-entrypoint-initdb.d/01_schema.sql
COPY --from=src /seed_item.sql            /docker-entrypoint-initdb.d/02_seed_item.sql
COPY --from=src /seed_warehouse_zone.sql  /docker-entrypoint-initdb.d/03_seed_warehouse_zone.sql
COPY --from=src /seed_partner_user.sql    /docker-entrypoint-initdb.d/04_seed_partner_user.sql
COPY --from=src /seed_stock_lot.sql       /docker-entrypoint-initdb.d/05_seed_stock_lot.sql
COPY --chmod=644 grant.sh                 /docker-entrypoint-initdb.d/06_grant.sh
# 공개 데모용 보정: 시드 날짜를 오늘 기준으로 옮기고, "데이터 초기화" 버튼의 기준점을 찍는다
COPY demo-data.sql                        /docker-entrypoint-initdb.d/07_demo_data.sql

# 앱: 톰캣 이미지 안의 JDK로 바로 컴파일하고, 예전 deploy-tomcat.ps1과 같은 배치로 /dmart 웹앱을 만든다.
FROM tomcat:10.1-jdk21-temurin AS app
ENV TZ=Asia/Seoul CATALINA_OPTS="-Duser.timezone=Asia/Seoul -Dfile.encoding=UTF-8 -Xms128m -Xmx384m"
WORKDIR /usr/local/tomcat
COPY --from=src /com /build/com
COPY --from=src /lib /build/lib
RUN set -e; W=webapps/dmart; mkdir -p $W/WEB-INF/classes $W/WEB-INF/lib; \
    javac -encoding UTF-8 -nowarn -cp "/build/lib/*" -d $W/WEB-INF/classes $(find /build/com -name '*.java'); \
    cp /build/lib/*.jar $W/WEB-INF/lib/ && rm -f $W/WEB-INF/lib/jakarta.servlet-api-*.jar; \
    rm -rf /build; \
    sed -i 's|</Host>|  <Valve className="org.apache.catalina.valves.RemoteIpValve" protocolHeader="X-Forwarded-Proto"/>\n      </Host>|' conf/server.xml; \
    grep -q RemoteIpValve conf/server.xml
COPY --from=src /WEB-INF/web.xml webapps/dmart/WEB-INF/web.xml
COPY --from=src /html   webapps/dmart/html
COPY --from=src /css    webapps/dmart/css
COPY --from=src /js     webapps/dmart/js
COPY --from=src /images webapps/dmart/images
# PDF 내보내기 글꼴: 예전 코드는 작업 디렉터리 기준 fonts/, 지금 코드는 클래스패스의 fonts/ 를 찾는다 (둘 다 둠)
COPY --from=src /fonts  fonts
COPY --from=src /fonts  webapps/dmart/WEB-INF/classes/fonts
# 주소 루트로 들어오면 로그인 화면으로
RUN mkdir -p webapps/ROOT && printf '<!doctype html><meta charset="utf-8"><meta http-equiv="refresh" content="0;url=/dmart/html/login.html"><a href="/dmart/html/login.html">로그인 화면으로</a>\n' > webapps/ROOT/index.html
COPY --chmod=755 entrypoint.sh /entrypoint.sh
ENTRYPOINT ["/entrypoint.sh"]

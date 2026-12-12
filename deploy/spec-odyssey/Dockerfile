# syntax=docker/dockerfile:1.7
# 스펙 오디세이 배포 이미지 — 소스는 GitHub에서 직접 받아 빌드한다 (서버에 소스 폴더가 필요 없음)
#   db  : MySQL 8.4 + 저장소의 sql/ (처음 띄울 때 한 번만 스키마·시드 적용)
#   app : Tomcat 10.1 + JDK 17, WAR를 ROOT로 배포 (주소 맨 앞 / 에서 열림)

ARG SPEC_REPO=https://github.com/donggyun0905-ai/donggyun0905-ai-project02.git
ARG SPEC_REF=main

# ── 소스 받기 ──
FROM scratch AS src
ARG SPEC_REPO
ARG SPEC_REF
ADD ${SPEC_REPO}#${SPEC_REF} /

# ── WAR 빌드 ──
FROM maven:3.9-eclipse-temurin-17 AS build
WORKDIR /app
COPY --from=src /pom.xml ./
COPY --from=src /src ./src
RUN --mount=type=cache,target=/root/.m2 mvn -B -ntp -q package -DskipTests

# ── DB ──
FROM mysql:8.4 AS db
COPY --from=src /sql /sql
COPY --from=src /scripts/init-db.sh /sql/init-db.sh
COPY --chmod=644 init-db.sh /docker-entrypoint-initdb.d/10-init-db.sh

# ── 앱 ──
FROM tomcat:10.1-jdk17-temurin AS app
ENV TZ=Asia/Seoul \
    CATALINA_OPTS="-Duser.timezone=Asia/Seoul -Xms256m -Xmx768m"
# Cloudflare Tunnel 뒤에서 X-Forwarded-Proto를 믿어 HTTPS로 인식 → 세션 쿠키에 Secure가 붙는다
RUN rm -rf /usr/local/tomcat/webapps/* \
 && sed -i 's|</Host>|  <Valve className="org.apache.catalina.valves.RemoteIpValve" protocolHeader="X-Forwarded-Proto"/>\n      </Host>|' /usr/local/tomcat/conf/server.xml \
 && grep -q RemoteIpValve /usr/local/tomcat/conf/server.xml
COPY --from=build /app/target/spec-odyssey.war /usr/local/tomcat/webapps/ROOT.war

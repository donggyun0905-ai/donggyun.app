# syntax=docker/dockerfile:1.7
# 제자리 앱 이미지 — 빌드 맥락은 팀 저장소 폴더(/home/dg/hub/jejari). compose.homelab.yaml이 이 파일을 씀
# 팀 서버의 deploy.sh와 같은 결과: 화면(frontend) 빌드 → jar의 static/에 넣기 → bootJar
# (bootJar만 하면 첫 화면이 JSON NOT_FOUND가 됨 — 팀 deploy/README "꼭 지킬 것")

# ── 화면 ──
FROM node:22-alpine AS front
WORKDIR /w/frontend
COPY frontend/package*.json ./
RUN --mount=type=cache,target=/root/.npm npm ci
COPY frontend/ ./
RUN npm run build

# ── jar ──
FROM eclipse-temurin:21-jdk AS build
WORKDIR /w
COPY gradle gradle
COPY gradlew build.gradle settings.gradle ./
RUN chmod +x gradlew
RUN --mount=type=cache,target=/root/.gradle ./gradlew dependencies --no-daemon -q > /dev/null
COPY src src
COPY --from=front /w/frontend/dist frontend/dist
RUN --mount=type=cache,target=/root/.gradle ./gradlew bootJar --no-daemon -x test -q
# 실행용 jar 하나만 (-plain.jar 제외)
RUN find build/libs -name '*.jar' ! -name '*-plain.jar' -exec cp {} /w/app.jar \; && test -s /w/app.jar
# 화면이 jar에 들어갔는지 확인 (없으면 빌드 실패)
RUN jar tf /w/app.jar | grep -q 'BOOT-INF/classes/static/index.html' \
 || { echo "jar에 화면(static/index.html)이 없습니다"; exit 1; }

# ── 실행 ──
FROM eclipse-temurin:21-jre
RUN useradd --system --create-home --uid 10001 jejari \
 && install -d -o jejari -g jejari /home/jejari/.jejari
# ↑ 행동 로그 디스크 버퍼(SpillBuffer, Kafka가 멈췄을 때 잠시 쌓아 둠)가 ~/.jejari에 씀. compose에서 볼륨으로 보존
WORKDIR /app
COPY --from=build /w/app.jar app.jar
USER jejari
ENV TZ=Asia/Seoul LANG=C.UTF-8
EXPOSE 8080
# 힙 1GB (팀 서버와 같음). compose의 command로 넘긴 인자가 뒤에 붙음
ENTRYPOINT ["java", "-Xms512m", "-Xmx1g", "-jar", "/app/app.jar", "--server.port=8080"]

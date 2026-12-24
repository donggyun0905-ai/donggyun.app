# Dativus (homelab 축소판)

Dativus 안내서(`docs/deploy-server.md`, `docs/server-deploy` 브랜치)는 오라클 ARM 24GB를 기준으로 쓰여 있다.
오라클 가입이 막혀서(2026-12-13) homelab(쓸 수 있는 메모리 약 14GB, 제자리 등과 함께 씀)에 **줄여서** 올렸다.
이 폴더에는 두 저장소 위에 겹치는 설정 파일만 둔다. 두 저장소는 공개이므로 **서버에서 커밋·push하지 않는다**.

| 파일 | 겹치는 곳 | 내용 |
|---|---|---|
| `compose.dativus.yaml` | `/home/dg/hub/dativus/docker-compose.yml` | 메모리 상한, 포트 정리, Ollama 컨테이너, Brain 네트워크 연결 |
| `Dockerfile.ai` | Dativus `Dativus_Ai/` | CPU용 torch로 fastapi 빌드 (CUDA 라이브러리를 받지 않음) |
| `night.sh` | — | 밤 작업 (dg crontab 04:20) |
| `brain-data.homelab.yaml` | `/home/dg/hub/brain_data/docker-compose.yml` | Kafka + ClickHouse만, ClickHouse 데이터 볼륨 |

## 구성

| 서비스 | 상한 | 실측 (2026-12-13) | 비고 |
|---|---|---|---|
| frontend (nginx) | 64m | 15MB | `127.0.0.1:8086` → `dativus.donggyun.app` |
| spring | 900m | 335MB | 힙 256~512MB |
| fastapi | 3500m | 2.2~2.9GB | bge-m3 임베딩 상주. 밤 작업용으로 `127.0.0.1:8000` |
| db (PostgreSQL) | 256m | 30MB | |
| neo4j | 1g | 550MB | |
| ollama | 4500m | 모델을 올렸을 때 2.0GB, 계속 쓰면 2.7GB (12-20, 3500m에서 한 번 메모리 부족으로 꺼짐) | `qwen2.5:3b`, 5분 동안 안 쓰면 내림. 처음 답하는 데 약 11초 |
| Brain kafka | 900m | 400MB | `127.0.0.1:29092` |
| Brain clickhouse | 1g | 440MB | `127.0.0.1:8123`, 볼륨 `data-brain_clickhouse-data` |

빠진 것: Flink·Grafana·Prometheus(Brain_Data), GPU. Flink가 없어도 창 기록과 밤 하루 요약은 동작한다. 빠지는 건 대화 기억의 실시간 처리뿐이다.

## 띄우기 · 다시 만들기

```bash
# 1) Brain_Data (먼저)
cd /home/dg/hub/brain_data
docker compose -f docker-compose.yml -f /home/dg/hub/src/deploy/dativus/brain-data.homelab.yaml \
  --profile core up -d kafka kafka-init clickhouse

# 2) Dativus
cd /home/dg/hub/dativus
docker compose -p dativus -f docker-compose.yml -f /home/dg/hub/src/deploy/dativus/compose.dativus.yaml up -d --build
docker compose -p dativus exec ollama ollama pull qwen2.5:3b     # 처음 한 번
```

`.env`
- Dativus 쪽 `/home/dg/hub/dativus/.env`, Brain_Data 쪽 `/home/dg/hub/brain_data/.env`, 둘 다 권한 600.
- 내용은 안내서 8장대로 만든다. 다른 점은 `LOCAL_LLM_MODEL=qwen2.5:3b`, `DOMAIN=dativus.donggyun.app`이다.
- `BRAIN_SERVICE_TOKEN`은 두 파일에 같은 값으로 넣는다.
- `GROQ_API_KEY`는 사람이 `nano`로 직접 넣는다.

## 확인

```bash
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8086/       # 200
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8086/ai/    # 200
docker stats --no-stream | grep -E 'dativus|data-brain'
```

## 밤 작업

- `night.sh`가 dg crontab에 등록돼 매일 04:20에 돈다. 로그는 `~/dativus-night.log`.
- 하는 일: 기억 통합 → 하루 활동 요약.
- 안내서의 `make memory-night`와 다른 점: Flink 단계를 건너뛰고, make·venv 없이 시스템 python3로 돌린다.
- 확인: 마지막 줄에 `[activity-night] 요약 N개, 보냄 N, 실패 0`이 나오면 정상.

## 백업

- `homelab-backup`이 PostgreSQL `dativus_db`를 백업한다 (`/etc/homelab/backup.env`의 `POSTGRES_TARGETS`에 `dativus:dativus_db`).
- 두 `.env`는 `EXTRA_PATHS`에 넣는다.
- Neo4j·Chroma·ClickHouse 볼륨은 아직 백업하지 않는다.

## 메모리가 모자라면

- `free -h`에서 스왑이 거의 다 찼거나 OOM이 나면 다음을 먼저 한다.
  - 제자리를 쓸 때만 켜는 방식으로 바꾼다. Oracle이 약 2GB를 쓴다.
  - Ollama `mem_limit`를 낮춘다.
- 업로드 사본이 얕은(shallow) 클론이라 자동으로 갱신되지 않는다. 새 버전은 `git fetch --depth 1 origin <브랜치>` 후 다시 빌드한다.

## 샌드박스 (2026-12-24)

`dativus-sandbox-1`: Dativus가 쓴 파이썬 코드를 돌려 보는 격리 컨테이너. 설정은 Dativus 저장소 `docker-compose.yml`의 `sandbox`에 있고 여기서 겹치는 설정은 없다.
격리 확인: `docker exec dativus-fastapi-1 python -m evalset.sandbox_check` (마지막 줄이 `모두 막힘`이어야 한다)

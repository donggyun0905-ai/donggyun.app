#!/usr/bin/env bash
# Dativus 밤 작업 (homelab 축소판) — dg crontab에서 매일 04:20에 실행
#
# 안내서 11장은 `make memory-night`를 쓰지만 homelab에서는 그대로 못 쓴다.
#   - Flink를 띄우지 않으므로 첫 단계(걸러진 대화 되살리기, Flink job)는 건너뛴다
#   - make·python3-venv가 없다. 두 작업은 표준 라이브러리만 쓰므로 시스템 python3 + PYTHONPATH=src로 돌린다
# 그래서 Makefile의 나머지 두 단계(기억 통합 → 하루 활동 요약)만 차례로 실행한다.
set -euo pipefail
cd /home/dg/hub/brain_data
set -a; . ./.env; set +a               # BRAIN_SERVICE_TOKEN (Dativus .env와 같은 값)
export PYTHONPATH=src
CH=http://127.0.0.1:8123 API=http://127.0.0.1:8000
echo "== $(date '+%F %T') 밤 작업 시작"
python3 -m databrain.memory.sleep_main --clickhouse "$CH" --dativus "$API"
python3 -m databrain.activity.night --clickhouse "$CH" --dativus "$API"
echo "== $(date '+%F %T') 끝"

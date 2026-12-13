#!/usr/bin/env bash
# homelab 자동 반영 — 프로젝트의 새 커밋을 받아 다시 띄운다. dg crontab 5분마다 (root 아님, sudo 없음)
#   2-59/5 * * * * /home/dg/hub/src/infra/auto-update/auto-update.sh >> $HOME/homelab-auto-update.log 2>&1
#
# - 프로젝트를 하나씩 차례로. Dativus 타이머(dati-auto-update)·관리 화면 버튼과 같은 잠금을 써서 빌드가 겹치지 않는다
# - 실패하면 되돌림 (lib.sh). 관리 화면에서 꺼 둔 프로젝트는 건너뛴다 (다시 켜지 않게)
# - 팀 저장소(제자리)는 자동으로 하지 않는다 (관리 화면 업데이트 버튼). WMS는 다른 세션 담당
set -uo pipefail
. "$(dirname "$(readlink -f "$0")")/lib.sh"
if [ -z "${HOMELAB_LOCK_HELD:-}" ]; then      # 관리 화면 실행기가 잠금을 쥐고 부를 때는 건너뜀
  exec 9>"$BUILD_LOCK"
  flock -n 9 || exit 0                         # 다른 반영이 도는 중이면 다음 차례에
fi

rc=0
# 스펙 오디세이: Dockerfile이 ADD 저장소#SPEC_REF로 소스를 받는다 → 커밋 번호를 SPEC_REF로 넘긴다
if is_off spec-odyssey; then note spec-odyssey "관리 화면에서 꺼 둬서 건너뜀"; else
update_remote spec-odyssey https://github.com/donggyun0905-ai/donggyun0905-ai-project02.git main SPEC_REF \
  "cd /home/dg/hub/src/deploy/spec-odyssey && docker compose up -d --build" \
  http://127.0.0.1:8082/ || rc=1
fi

# 라이프코치: 소스 /home/dg/hub/life-coach 의 main을 따라간다 (지금 브랜치가 main이 아니면 건너뜀)
if is_off life-coach; then note life-coach "관리 화면에서 꺼 둬서 건너뜀"; else
update_checkout life-coach /home/dg/hub/life-coach main \
  "cd /home/dg/hub/src/deploy/life-coach && docker compose up -d --build" \
  http://127.0.0.1:8085/health || rc=1
fi

# (Dativus·Brain_Data는 Dativus 저장소의 deploy/auto-update.sh + systemd 타이머가 맡는다)
docker image prune -f >/dev/null 2>&1 || true
exit $rc

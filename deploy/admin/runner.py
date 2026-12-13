#!/usr/bin/env python3
"""관리 화면 버튼 실행기 — dg crontab 1분마다, 안에서 10초 간격으로 6번 확인한다 (root 아님, 표준 라이브러리만).
    * * * * * /usr/bin/python3 /home/dg/hub/src/deploy/admin/runner.py >> $HOME/homelab-admin-runner.log 2>&1

관리 화면(컨테이너)은 docker에 쓰기 권한이 없다. 버튼을 누르면 ~/.local/state/homelab-admin/actions/<id>.json
요청 파일만 남기고, 이 실행기가 그것을 읽어 처리한다.
- 요청 파일은 '데이터'로만 다룬다: project·action이 아래 ACTIONS 표에 있을 때만, 표에 적힌 고정 명령을 실행한다.
  요청에 든 글자를 명령에 넣지 않는다.
- 빌드는 자동 반영(cron·Dativus 타이머)과 같은 잠금으로 하나씩만.
"""
from __future__ import annotations

import datetime as dt
import fcntl
import json
import os
import pathlib
import re
import subprocess
import sys
import time

sys.dont_write_bytecode = True
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent / "app"))
from masking import mask  # noqa: E402

HOME = pathlib.Path.home()
ACT_DIR = HOME / ".local/state/homelab-admin/actions"
LIB = "/home/dg/hub/src/infra/auto-update/lib.sh"
AUTO = "/home/dg/hub/src/infra/auto-update/auto-update.sh"
BUILD_LOCK = HOME / ".dati-auto-update/lock"
RUNNER_LOCK = HOME / ".local/state/homelab-admin/runner.lock"
ID_RE = re.compile(r"^[0-9a-f]{16}$")
KEEP = 40

POWER = {"start", "stop", "restart"}
# 프로젝트 → 허용 동작. 'update'의 실제 명령은 update_command()에 고정
ACTIONS: dict[str, set[str]] = {
    "jejari": {"update"} | POWER,
    "spec-odyssey": {"update"} | POWER,
    "life-coach": {"update"} | POWER,
    "dativus": {"update"} | POWER,
    "data-brain": POWER,
}


def update_command(project: str) -> tuple[list[str], bool]:
    """(명령, 잠금을 쥐고 실행하나). Dativus 스크립트는 스스로 같은 잠금을 잡으므로 쥐지 않는다."""
    if project == "jejari":
        script = (f'. {LIB}; update_pinned jejari /home/dg/hub/jejari main '
                  '"cd /home/dg/hub/jejari && docker compose up -d --build app" '
                  'http://127.0.0.1:8084/ "docs/erd db docker"')
        return ["bash", "-c", script], True
    if project in ("spec-odyssey", "life-coach"):
        return ["bash", AUTO], True             # 자동 반영을 지금 한 번 (둘 다 확인한다)
    if project == "dativus":
        return ["bash", "/home/dg/hub/dativus/deploy/auto-update.sh"], False
    raise ValueError(project)


def now() -> str:
    return dt.datetime.now().astimezone().isoformat(timespec="seconds")


def save(path: pathlib.Path, data: dict) -> None:
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(data, ensure_ascii=False))
    os.chmod(tmp, 0o600)
    tmp.replace(path)


def run(cmd: list[str], logf: pathlib.Path, timeout: int = 3600, env: dict | None = None) -> int:
    with logf.open("a") as out:
        try:
            p = subprocess.run(cmd, stdout=out, stderr=subprocess.STDOUT, timeout=timeout,
                               env={**os.environ, **(env or {})}, cwd=str(HOME))
            return p.returncode
        except subprocess.TimeoutExpired:
            out.write(f"\n시간 초과 ({timeout}초)\n")
            return 124


def handle(path: pathlib.Path, req: dict) -> None:
    project, action = req.get("project"), req.get("action")
    logf = path.with_suffix(".log")
    if project not in ACTIONS or action not in ACTIONS[project]:
        req.update(status="rejected", finished=now(), result="허용되지 않은 요청")
        save(path, req)
        return
    req.update(status="running", started=now())
    save(path, req)
    with logf.open("a") as out:
        out.write(f"== {now()} {project} {action} (요청: {mask(str(req.get('by', '')))})\n")

    if action in POWER:
        with BUILD_LOCK.open("w") as lk:
            fcntl.flock(lk, fcntl.LOCK_EX)       # 빌드 중이면 끝날 때까지 기다린다
            rc = run(["docker", "compose", "-p", project, action], logf, timeout=600)
    else:
        cmd, hold = update_command(project)
        if hold:
            with BUILD_LOCK.open("w") as lk:
                fcntl.flock(lk, fcntl.LOCK_EX)
                rc = run(cmd, logf, env={"HOMELAB_LOCK_HELD": "1"})
        else:
            with BUILD_LOCK.open("w") as lk:     # 비어 있을 때까지 기다렸다가 놓고 부른다
                fcntl.flock(lk, fcntl.LOCK_EX)
            rc = run(cmd, logf)

    # 로그는 가려서 다시 쓴다 (화면에 그대로 나간다)
    lines = logf.read_text(errors="replace").splitlines()[-400:]
    logf.write_text("\n".join(mask(l)[:2000] for l in lines) + "\n")
    os.chmod(logf, 0o600)
    req.update(status="done" if rc == 0 else "failed", finished=now(), exit_code=rc)
    save(path, req)


def prune() -> None:
    reqs = sorted(ACT_DIR.glob("*.json"), key=lambda p: p.stat().st_mtime)
    for p in reqs[:-KEEP]:
        p.unlink(missing_ok=True)
        p.with_suffix(".log").unlink(missing_ok=True)


def tick() -> None:
    for path in sorted(ACT_DIR.glob("*.json"), key=lambda p: p.stat().st_mtime):
        if not ID_RE.match(path.stem):
            continue
        try:
            req = json.loads(path.read_text())
        except (OSError, ValueError):
            continue
        if not isinstance(req, dict) or req.get("status") != "queued":
            continue
        handle(path, req)


def main() -> None:
    ACT_DIR.mkdir(parents=True, exist_ok=True)
    os.chmod(ACT_DIR, 0o700)
    with RUNNER_LOCK.open("w") as lk:
        try:
            fcntl.flock(lk, fcntl.LOCK_EX | fcntl.LOCK_NB)   # 앞의 실행기가 아직 일하는 중이면 끝
        except BlockingIOError:
            return
        for i in range(6):
            tick()
            if i < 5:
                time.sleep(10)
        prune()


if __name__ == "__main__":
    main()

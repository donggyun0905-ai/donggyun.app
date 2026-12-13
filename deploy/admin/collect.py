#!/usr/bin/env python3
"""homelab 관리 화면용 수집기 — 컨테이너 밖(호스트)에서만 볼 수 있는 기록을 모아 JSON으로 남긴다.

dg crontab에서 2분마다 실행한다 (root 아님, 표준 라이브러리만):
    */2 * * * * /usr/bin/python3 /home/dg/hub/src/deploy/admin/collect.py

모으는 것: 백업(systemd) 결과·다음 실행, cron 실행 시각, 밤 작업 로그, 소스 저장소 커밋, 대기 중인 업데이트.
결과: ~/.local/state/homelab-admin/host.json (관리 앱 컨테이너가 읽기 전용으로 읽는다)
로그 줄은 저장하기 전에 mask()로 비밀값·주소를 가린다.
"""
from __future__ import annotations

import datetime as dt
import json
import os
import pathlib
import re
import subprocess
import sys
sys.dont_write_bytecode = True   # 저장소 안에 __pycache__를 만들지 않는다

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent / "app"))
from masking import mask  # noqa: E402  (앱과 같은 가림 규칙)

HOME = pathlib.Path.home()
OUT_DIR = HOME / ".local/state/homelab-admin"
REPOS = {
    "hub": "/home/dg/hub/src",
    "jejari": "/home/dg/hub/jejari",
    "life-coach": "/home/dg/hub/life-coach",
    "dativus": "/home/dg/hub/dativus",
    "data-brain": "/home/dg/hub/brain_data",
}
# crontab 명령 → 화면에 보일 이름 (명령에 이 글자가 들어 있으면 그 작업)
CRON_JOBS = {
    "git -C /home/dg/hub/src pull": "사이트 자동 배포 (5분마다)",
    "deploy/wms/reset-demo.sh": "WMS 데모 초기화 (04:00)",
    "deploy/dativus/night.sh": "Dativus 밤 작업 (04:20)",
    "deploy/admin/collect.py": "관리 화면 수집 (2분마다)",
    "infra/auto-update/auto-update.sh": "자동 반영 — 스펙 오디세이·라이프코치 (5분마다)",
}


def run(*cmd: str, timeout: int = 20) -> str:
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


def systemd_props(unit: str, *props: str) -> dict:
    out = run("systemctl", "show", unit, *[f"-p{p}" for p in props])
    return dict(line.split("=", 1) for line in out.splitlines() if "=" in line)


def backup() -> dict:
    svc = systemd_props("homelab-backup.service", "Result", "ActiveState",
                        "ExecMainStartTimestamp", "ExecMainExitTimestamp", "ExecMainStatus")
    timer = systemd_props("homelab-backup.timer", "NextElapseUSecRealtime", "LastTriggerUSec", "ActiveState")
    lines = run("journalctl", "-u", "homelab-backup.service", "--since", "-3d", "-o", "short-iso",
                "--no-pager", "-n", "300").splitlines()
    # 마지막 실행 묶음만 (systemd "Starting" 줄부터)
    start = max((i for i, l in enumerate(lines) if "Starting homelab-backup" in l),
                default=max(0, len(lines) - 40))
    last = [mask(l) for l in lines[start:]][-60:]
    return {
        "installed": timer.get("ActiveState") == "active",
        "result": svc.get("Result", ""),
        "exit_status": svc.get("ExecMainStatus", ""),
        "started": svc.get("ExecMainStartTimestamp", ""),
        "finished": svc.get("ExecMainExitTimestamp", ""),
        "timer_active": timer.get("ActiveState", ""),
        "next_run": timer.get("NextElapseUSecRealtime", ""),
        "completed_ok": any("백업 완료" in l for l in last),
        "log": last,
    }


def cron_runs() -> list[dict]:
    lines = run("journalctl", "-t", "CRON", "--since", "-2d", "-o", "short-iso", "--no-pager").splitlines()
    last: dict[str, str] = {}
    for l in lines:
        if "(dg) CMD" not in l:
            continue
        for key in CRON_JOBS:
            if key in l:
                last[key] = l.split(" ", 1)[0]
    table = run("crontab", "-l")
    return [{"name": name, "registered": key in table, "last_run": last.get(key, "")}
            for key, name in CRON_JOBS.items()]


def night_log() -> dict:
    p = HOME / "dativus-night.log"
    if not p.exists():
        return {"exists": False, "log": []}
    lines = p.read_text(errors="replace").splitlines()
    start = max((i for i, l in enumerate(lines) if "밤 작업 시작" in l), default=max(0, len(lines) - 20))
    block = [mask(l) for l in lines[start:]][-30:]
    return {"exists": True, "log": block, "ok": any("끝" in l for l in block) and not any("Traceback" in l for l in block)}


def auto_update() -> dict:
    """자동 반영 기록: homelab 스크립트 로그 + Dativus systemd 타이머 기록 (반영·실패·건너뜀 줄만)"""
    out = []
    p = HOME / "homelab-auto-update.log"
    if p.exists():
        out += [l for l in p.read_text(errors="replace").splitlines() if l.startswith("[auto-update]")][-30:]
    out += [l.split(": ", 1)[-1] for l in run("journalctl", "-u", "dati-auto-update.service", "--since", "-7d",
                                               "-o", "short-iso", "--no-pager").splitlines() if "[auto-update]" in l][-30:]
    out = sorted({mask(l) for l in out}, key=lambda l: l[14:33])[-40:]
    timer = systemd_props("dati-auto-update.timer", "ActiveState", "NextElapseUSecRealtime")
    state = HOME / ".local/state/homelab-auto-update"
    deployed = {f.stem: f.read_text().strip()[:7] for f in state.glob("*.deployed")} if state.exists() else {}
    return {"log": out, "dativus_timer": timer.get("ActiveState", ""), "deployed": deployed,
            "failed": any("실패" in l for l in out[-5:])}


def repos() -> dict:
    out = {}
    for key, path in REPOS.items():
        if not pathlib.Path(path, ".git").exists():
            continue
        head = run("git", "-C", path, "log", "-1", "--format=%h%x1f%cI%x1f%s").strip().split("\x1f")
        branch = run("git", "-C", path, "rev-parse", "--abbrev-ref", "HEAD").strip()
        dirty = bool(run("git", "-C", path, "status", "--porcelain", "--untracked-files=no").strip())
        if len(head) == 3:
            out[key] = {"commit": head[0], "date": head[1], "subject": mask(head[2])[:120],
                        "branch": branch, "dirty": dirty}
    return out


def system() -> dict:
    updates = None
    p = pathlib.Path("/var/lib/update-notifier/updates-available")
    if p.exists():
        m = re.search(r"(\d+) updates? can be applied", p.read_text(errors="replace"))
        updates = int(m.group(1)) if m else 0
    security = None
    if p.exists():
        m = re.search(r"(\d+) of these updates? (?:is|are) (?:a )?(?:standard )?security", p.read_text(errors="replace"))
        security = int(m.group(1)) if m else 0
    return {"updates": updates, "security_updates": security,
            "reboot_required": pathlib.Path("/var/run/reboot-required").exists()}


def main() -> None:
    data = {
        "generated": dt.datetime.now().astimezone().isoformat(timespec="seconds"),
        "backup": backup(),
        "cron": cron_runs(),
        "night": night_log(),
        "auto_update": auto_update(),
        "repos": repos(),
        "system": system(),
    }
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    os.chmod(OUT_DIR, 0o755)
    tmp = OUT_DIR / "host.json.tmp"
    tmp.write_text(json.dumps(data, ensure_ascii=False, indent=1))
    os.chmod(tmp, 0o644)
    tmp.replace(OUT_DIR / "host.json")


if __name__ == "__main__":
    main()

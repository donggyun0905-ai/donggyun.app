"""homelab 관리 화면 (1차: 읽기 전용).

- 모든 요청은 Cloudflare Access가 붙여 주는 JWT(Cf-Access-Jwt-Assertion)를 검사한다.
  설정(CF_ACCESS_TEAM_DOMAIN·CF_ACCESS_AUD·ADMIN_EMAILS)이 비어 있거나 검사에 실패하면 403. 열린 상태로 시작하지 않는다.
- 서버 지표: Prometheus (127.0.0.1:9090, node_exporter)
- 컨테이너: 읽기 전용 docker socket proxy (GET만 허용)
- 백업·cron·커밋: 호스트 수집기(collect.py)가 남긴 JSON
"""
from __future__ import annotations

import asyncio
import json
import os
import pathlib
import re
import secrets
import time
from typing import Any, Callable

import httpx
import jwt
import websockets
from fastapi import Body, FastAPI, HTTPException, Request, WebSocket, WebSocketDisconnect
from fastapi.concurrency import run_in_threadpool
from fastapi.responses import FileResponse, JSONResponse, PlainTextResponse
from fastapi.staticfiles import StaticFiles

from masking import mask

TEAM = os.environ.get("CF_ACCESS_TEAM_DOMAIN", "").strip().removeprefix("https://").rstrip("/")
AUD = os.environ.get("CF_ACCESS_AUD", "").strip()
EMAILS = {e.strip().lower() for e in os.environ.get("ADMIN_EMAILS", "").split(",") if e.strip()}
PROM = os.environ.get("PROMETHEUS_URL", "http://127.0.0.1:9090")
DOCKER = os.environ.get("DOCKER_PROXY_URL", "http://127.0.0.1:2391")
HOST_JSON = pathlib.Path(os.environ.get("HOST_STATUS_FILE", "/state/host.json"))
ACT_DIR = pathlib.Path(os.environ.get("ACTIONS_DIR", "/actions"))
ORIGIN = os.environ.get("ADMIN_ORIGIN", "https://admin.donggyun.app")
TERM_SOCK = os.environ.get("TERM_SOCKET", "/term/ttyd.sock")   # term.sh가 띄운 ttyd (포트 없음)
TERM_MAX = 2                 # 동시에 열 수 있는 터미널 창
TERM_IDLE = 30 * 60          # 입력이 이만큼(초) 없으면 연결을 끊는다. tmux 세션은 남는다
# 버튼으로 할 수 있는 일 — 서버 쪽 실행기(runner.py)의 표와 같아야 한다. 실행기가 다시 검사한다
POWER = {"start", "stop", "restart"}
ACTIONS: dict[str, set[str]] = {
    "jejari": {"update"} | POWER,
    "spec-odyssey": {"update"} | POWER,
    "life-coach": {"update"} | POWER,
    "dativus": {"update"} | POWER,
    "data-brain": POWER,
}
STATIC = pathlib.Path(__file__).parent / "static"

# compose 프로젝트 → 화면에 보일 이름·공개 주소·응답 확인 주소 (비밀 아님)
PROJECTS: dict[str, dict[str, Any]] = {
    "hub":          {"name": "사이트", "url": "https://donggyun.app", "check": "http://127.0.0.1:8081/"},
    "spec-odyssey": {"name": "스펙 오디세이", "url": "https://spec.donggyun.app", "check": "http://127.0.0.1:8082/"},
    "wms":          {"name": "WMS 데모", "url": "https://wms.donggyun.app", "check": "http://127.0.0.1:8083/"},
    "jejari":       {"name": "제자리", "url": "https://jejari.donggyun.app", "check": "http://127.0.0.1:18084/",
                     "wake": True},   # 깨우기 방식 (deploy/wake): 8084는 입구, 제자리 caddy는 18084
    "life-coach":   {"name": "라이프코치", "url": "https://lifecoach.donggyun.app", "check": "http://127.0.0.1:8085/health"},
    "dativus":      {"name": "Dativus", "url": "https://dativus.donggyun.app", "check": "http://127.0.0.1:8086/"},
    "data-brain":   {"name": "Dativus Brain (Kafka·ClickHouse)", "check": "http://127.0.0.1:8123/ping"},
    "monitoring":   {"name": "모니터링 (Prometheus·Grafana)", "check": "http://127.0.0.1:9090/-/ready"},
    "wake":         {"name": "깨우기 입구 (제자리 앞)", "check": "http://127.0.0.1:8084/__wake/status"},
    "tunnel":       {"name": "Cloudflare Tunnel"},
    "admin":        {"name": "관리 화면"},
}

RANGES = {"1h": (3600, 30), "6h": (6 * 3600, 120), "24h": (86400, 300), "7d": (7 * 86400, 1800)}
NET_DEV = 'device=~"(en|eth|wl).*"'
SERIES = {
    "cpu":  {"unit": "%", "queries": {"CPU": '100 * (1 - avg(rate(node_cpu_seconds_total{mode="idle"}[2m])))'}},
    "mem":  {"unit": "GB", "queries": {"사용": "(node_memory_MemTotal_bytes - node_memory_MemAvailable_bytes) / 1e9"}},
    "swap": {"unit": "GB", "queries": {"스왑": "(node_memory_SwapTotal_bytes - node_memory_SwapFree_bytes) / 1e9"}},
    "net":  {"unit": "Mbps", "queries": {
        "받기": f"sum(rate(node_network_receive_bytes_total{{{NET_DEV}}}[2m])) * 8 / 1e6",
        "보내기": f"sum(rate(node_network_transmit_bytes_total{{{NET_DEV}}}[2m])) * 8 / 1e6"}},
}
INSTANT = {
    "cpu": SERIES["cpu"]["queries"]["CPU"],
    "mem_total": "node_memory_MemTotal_bytes",
    "mem_avail": "node_memory_MemAvailable_bytes",
    "mem_avail_min7d": "min_over_time(node_memory_MemAvailable_bytes[7d])",   # Dativus 이사 시점 판단용
    "swap_total": "node_memory_SwapTotal_bytes",
    "swap_free": "node_memory_SwapFree_bytes",
    "disk_size": 'node_filesystem_size_bytes{mountpoint="/"}',
    "disk_avail": 'node_filesystem_avail_bytes{mountpoint="/"}',
    "uptime": "time() - node_boot_time_seconds",
    "load1": "node_load1",
    "cpus": 'count(node_cpu_seconds_total{mode="idle"})',
}


# ── 인증 ──────────────────────────────────────────────────────────────
class AccessVerifier:
    def __init__(self, team: str, aud: str, emails: set[str]):
        self.team, self.aud, self.emails = team, aud, emails
        self.jwks = jwt.PyJWKClient(f"https://{team}/cdn-cgi/access/certs", cache_keys=True, lifespan=3600) if team else None

    @property
    def configured(self) -> bool:
        return bool(self.team and self.aud and self.emails)

    def __call__(self, token: str) -> str:
        if not self.configured or self.jwks is None:
            raise PermissionError("관리 화면 설정이 비어 있습니다 (.env)")
        key = self.jwks.get_signing_key_from_jwt(token).key
        claims = jwt.decode(token, key, algorithms=["RS256"], audience=self.aud,
                            issuer=f"https://{self.team}", options={"require": ["exp", "iat", "aud", "iss"]})
        email = str(claims.get("email", "")).lower()
        if email not in self.emails:
            raise PermissionError("허용되지 않은 계정입니다")
        return email


app = FastAPI(docs_url=None, redoc_url=None, openapi_url=None)
VERIFY: Callable[[str], str] = AccessVerifier(TEAM, AUD, EMAILS)   # 테스트에서 바꿔 끼운다


@app.middleware("http")
async def access_only(request: Request, call_next):
    token = request.headers.get("cf-access-jwt-assertion") or request.cookies.get("CF_Authorization", "")
    if not token or len(token) > 8192:
        return PlainTextResponse("Cloudflare Access 로그인이 필요합니다", status_code=403)
    try:
        request.state.email = await run_in_threadpool(VERIFY, token)
    except Exception:  # noqa: BLE001 — 이유는 밖으로 알리지 않는다
        return PlainTextResponse("접근할 수 없습니다", status_code=403)
    resp = await call_next(request)
    resp.headers["Cache-Control"] = "no-store"
    resp.headers["X-Content-Type-Options"] = "nosniff"
    resp.headers["X-Frame-Options"] = "DENY"
    resp.headers["Referrer-Policy"] = "no-referrer"
    # xterm.js는 글꼴 크기용 <style>을 스스로 만든다 → 터미널 화면만 인라인 스타일 허용 (스크립트는 그대로 'self')
    style = "'self' 'unsafe-inline'" if request.url.path == "/term" else "'self'"
    resp.headers["Content-Security-Policy"] = (
        f"default-src 'self'; img-src 'self' data:; style-src {style}; script-src 'self'; "
        "connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'")
    return resp


# ── 데이터 ────────────────────────────────────────────────────────────
_cache: dict[str, tuple[float, Any]] = {}


async def cached(key: str, ttl: float, fn):
    hit = _cache.get(key)
    if hit and time.monotonic() - hit[0] < ttl:
        return hit[1]
    val = await fn()
    _cache[key] = (time.monotonic(), val)
    return val


async def prom_instant(client: httpx.AsyncClient) -> dict[str, float | None]:
    async def one(q: str):
        try:
            r = await client.get(f"{PROM}/api/v1/query", params={"query": q}, timeout=5)
            res = r.json()["data"]["result"]
            return float(res[0]["value"][1]) if res else None
        except Exception:  # noqa: BLE001
            return None
    keys = list(INSTANT)
    vals = await asyncio.gather(*(one(INSTANT[k]) for k in keys))
    return dict(zip(keys, vals))


async def docker_containers(client: httpx.AsyncClient, with_mem: bool = True) -> list[dict]:
    r = await client.get(f"{DOCKER}/containers/json", params={"all": "1"}, timeout=5)
    r.raise_for_status()
    items = r.json()

    async def mem(c: dict) -> tuple[int | None, int | None]:
        if not with_mem or c.get("State") != "running":
            return None, None
        try:
            s = (await client.get(f"{DOCKER}/containers/{c['Id']}/stats",
                                  params={"stream": "false", "one-shot": "true"}, timeout=5)).json()
            m = s.get("memory_stats", {})
            used = m.get("usage", 0) - m.get("stats", {}).get("inactive_file", 0)
            return max(used, 0), m.get("limit")
        except Exception:  # noqa: BLE001
            return None, None

    mems = await asyncio.gather(*(mem(c) for c in items))
    out = []
    for c, (used, limit) in zip(items, mems):
        labels = c.get("Labels") or {}
        status = c.get("Status", "")
        out.append({
            "name": (c.get("Names") or ["?"])[0].lstrip("/"),
            "project": labels.get("com.docker.compose.project", ""),
            "service": labels.get("com.docker.compose.service", ""),
            "image": c.get("Image", "").split("@")[0],
            "state": c.get("State", ""),
            "status": status,
            "health": "healthy" if "(healthy)" in status else "unhealthy" if "(unhealthy)" in status
                      else "starting" if "health: starting" in status else "",
            "created": c.get("Created"),
            "mem": used,
            "mem_limit": limit if limit and limit < 1 << 50 else None,
        })
    return out


async def http_check(client: httpx.AsyncClient, url: str) -> dict:
    t = time.monotonic()
    try:
        r = await client.get(url, timeout=4, follow_redirects=False)
        return {"ok": r.status_code < 500, "code": r.status_code, "ms": round((time.monotonic() - t) * 1000)}
    except Exception as e:  # noqa: BLE001
        return {"ok": False, "code": None, "ms": None, "error": type(e).__name__}


def read_host() -> dict:
    try:
        return json.loads(HOST_JSON.read_text())
    except (OSError, ValueError):
        return {}


async def build_overview() -> dict:
    async with httpx.AsyncClient() as client:
        host, containers = await asyncio.gather(prom_instant(client), docker_containers(client))
        checks = {k: v["check"] for k, v in PROJECTS.items() if v.get("check")}
        results = await asyncio.gather(*(http_check(client, u) for u in checks.values()))
    check_by = dict(zip(checks, results))
    hostinfo = read_host()
    repos = hostinfo.get("repos", {})

    projects = []
    names = list(PROJECTS) + sorted({c["project"] for c in containers} - set(PROJECTS))
    for key in names:
        cs = [c for c in containers if (c["project"] or c["name"]) == key]
        meta = PROJECTS.get(key, {"name": key})
        if not cs and key not in PROJECTS:
            continue
        running = sum(c["state"] == "running" for c in cs)
        chk = check_by.get(key)
        bad = [c for c in cs if c["state"] != "running" and not (c["state"] == "exited" and c["service"].endswith("-init"))
               or c["health"] == "unhealthy"]
        if not cs:
            status = "absent"
        elif running == 0:
            status = "sleep" if meta.get("wake") else "down"
        elif bad or (chk and not chk["ok"]):
            status = "degraded"
        else:
            status = "ok"
        if status == "sleep":
            chk = None                  # 잠든 동안의 응답 실패는 정상
        projects.append({
            "key": key, "name": meta["name"], "url": meta.get("url"), "status": status, "check": chk,
            "wake": bool(meta.get("wake")),
            "containers": sorted(cs, key=lambda c: c["service"] or c["name"]),
            "mem": sum(c["mem"] or 0 for c in cs),
            "deployed": max((c["created"] or 0 for c in cs), default=None),
            "repo": repos.get(key),
        })
    return {"host": host, "projects": projects, "generated": time.time()}


# ── API ───────────────────────────────────────────────────────────────
@app.get("/api/me")
async def me(request: Request):
    return {"email": request.state.email}


@app.get("/api/overview")
async def overview():
    try:
        return await cached("overview", 10, build_overview)
    except httpx.HTTPError as e:
        raise HTTPException(502, f"docker 정보를 읽지 못했습니다 ({type(e).__name__})") from e


@app.get("/api/series/{metric}")
async def series(metric: str, range: str = "1h"):  # noqa: A002
    if metric not in SERIES or range not in RANGES:
        raise HTTPException(404)
    span, step = RANGES[range]

    async def fetch():
        end = time.time()
        async with httpx.AsyncClient() as client:
            async def one(q: str):
                r = await client.get(f"{PROM}/api/v1/query_range",
                                     params={"query": q, "start": end - span, "end": end, "step": step}, timeout=10)
                res = r.json()["data"]["result"]
                return [[float(t), round(float(v), 3)] for t, v in res[0]["values"]] if res else []
            spec = SERIES[metric]["queries"]
            vals = await asyncio.gather(*(one(q) for q in spec.values()))
        return {"unit": SERIES[metric]["unit"], "series": [{"name": n, "points": p} for n, p in zip(spec, vals)]}
    return await cached(f"series:{metric}:{range}", min(step, 60), fetch)


@app.get("/api/jobs")
async def jobs():
    return read_host()


def _demux(raw: bytes) -> list[str]:
    """docker 로그(tty 아님)는 8바이트 머리말 + 내용 묶음으로 온다."""
    out, i = [], 0
    if raw[:1] in (b"\x00", b"\x01", b"\x02") and len(raw) >= 8:
        chunks = []
        while i + 8 <= len(raw):
            n = int.from_bytes(raw[i + 4:i + 8], "big")
            chunks.append(raw[i + 8:i + 8 + n])
            i += 8 + n
        raw = b"".join(chunks)
    for line in raw.decode("utf-8", "replace").splitlines():
        out.append(line)
    return out


@app.get("/api/logs/{name}")
async def logs(name: str, lines: int = 200):
    lines = max(10, min(lines, 1000))
    async with httpx.AsyncClient() as client:
        known = {c["name"]: c for c in await docker_containers(client, with_mem=False)}
        if name not in known:
            raise HTTPException(404, "그런 컨테이너가 없습니다")
        r = await client.get(f"{DOCKER}/containers/{name}/logs",
                             params={"stdout": "1", "stderr": "1", "tail": str(lines), "timestamps": "1"}, timeout=10)
        r.raise_for_status()
    return {"name": name, "lines": [mask(l)[:2000] for l in _demux(r.content)]}


# ── 버튼 (요청 파일만 남긴다. 실행은 서버의 runner.py) ───────────────────
def _same_origin(request: Request) -> None:
    """CSRF 막기: 우리 화면의 fetch만 통과 (사용자 지정 머리말 + Origin 일치 + JSON)"""
    if request.headers.get("x-admin-request") != "1":
        raise HTTPException(403, "잘못된 요청")
    origin = request.headers.get("origin")
    if origin and origin != ORIGIN:
        raise HTTPException(403, "다른 사이트에서 온 요청")
    if not request.headers.get("content-type", "").startswith("application/json"):
        raise HTTPException(415, "JSON만 받습니다")


def _read_actions() -> list[dict]:
    out = []
    if not ACT_DIR.exists():
        return out
    for p in ACT_DIR.glob("*.json"):
        if not re.fullmatch(r"[0-9a-f]{16}", p.stem):
            continue
        try:
            d = json.loads(p.read_text())
            d["_mtime"] = p.stat().st_mtime
            out.append(d)
        except (OSError, ValueError):
            continue
    return sorted(out, key=lambda d: d["_mtime"], reverse=True)


@app.get("/api/actions")
async def list_actions():
    items = _read_actions()[:20]
    for d in items:
        log = ACT_DIR / f"{d.get('id', '')}.log"
        try:
            d["log"] = [mask(l)[:2000] for l in log.read_text(errors="replace").splitlines()[-200:]]
        except OSError:
            d["log"] = []
        d.pop("_mtime", None)
    return {"items": items, "allowed": {k: sorted(v) for k, v in ACTIONS.items()}}


@app.post("/api/actions")
async def create_action(request: Request, body: dict = Body(...)):
    _same_origin(request)
    project, action = body.get("project"), body.get("action")
    if not isinstance(project, str) or not isinstance(action, str) or action not in ACTIONS.get(project, set()):
        raise HTTPException(400, "허용되지 않은 동작입니다")
    pending = [d for d in _read_actions() if d.get("status") in ("queued", "running")]
    if any(d.get("project") == project for d in pending):
        raise HTTPException(409, "이 프로젝트에 진행 중인 작업이 있어요")
    if len(pending) >= 5:
        raise HTTPException(429, "대기 중인 작업이 너무 많아요")
    aid = secrets.token_hex(8)
    req = {"id": aid, "project": project, "action": action, "status": "queued",
           "by": request.state.email, "at": time.strftime("%Y-%m-%dT%H:%M:%S%z")}
    tmp = ACT_DIR / f"{aid}.tmp"
    tmp.write_text(json.dumps(req, ensure_ascii=False))
    tmp.replace(ACT_DIR / f"{aid}.json")
    return req


@app.get("/")
async def index():
    return FileResponse(STATIC / "index.html")


# ── 3차: 브라우저 터미널 ──────────────────────────────────────────────
# 브라우저(xterm.js) ⇄ 이 앱(/api/term/ws, JWT·Origin 검사) ⇄ 유닉스 소켓 ⇄ ttyd(dg) ⇄ tmux 'web'
# http 미들웨어는 웹소켓에 적용되지 않으므로 여기서 같은 검사를 직접 한다.
_term_open = 0


@app.get("/term")
async def term_page():
    return FileResponse(STATIC / "term.html")


def _ws_email(ws: WebSocket) -> str | None:
    if ws.headers.get("origin") != ORIGIN:          # 다른 사이트에서 쿠키를 실어 여는 것(CSWSH) 차단
        return None
    token = ws.headers.get("cf-access-jwt-assertion") or ws.cookies.get("CF_Authorization", "")
    if not token or len(token) > 8192:
        return None
    try:
        return VERIFY(token)
    except Exception:  # noqa: BLE001
        return None


def _term_log(email: str, what: str) -> None:
    print(f"{time.strftime('%Y-%m-%d %H:%M:%S')} term {what} by={mask(email)}", flush=True)


@app.websocket("/api/term/ws")
async def term_ws(ws: WebSocket):
    global _term_open
    email = await run_in_threadpool(_ws_email, ws)
    if not email:
        await ws.close(code=1008)                    # 수락 전 close → 403으로 거절됨
        return
    if _term_open >= TERM_MAX:
        await ws.close(code=1013)
        return
    try:
        up = await websockets.unix_connect(TERM_SOCK, "ws://localhost/ws", subprotocols=["tty"],
                                           open_timeout=5, max_size=None)
    except Exception:  # noqa: BLE001
        await ws.accept()
        await ws.close(code=1011, reason="터미널이 꺼져 있습니다 (term.sh)")
        return
    await ws.accept()
    _term_open += 1
    _term_log(email, "open")

    async def to_up():
        while True:
            msg = await asyncio.wait_for(ws.receive(), timeout=TERM_IDLE)
            if msg["type"] == "websocket.disconnect":
                return
            data = msg.get("bytes")
            if data is None:
                data = (msg.get("text") or "").encode()
            await up.send(data)

    async def to_client():
        async for m in up:
            if isinstance(m, str):
                await ws.send_text(m)
            else:
                await ws.send_bytes(m)

    tasks = [asyncio.create_task(to_up()), asyncio.create_task(to_client())]
    try:
        await asyncio.wait(tasks, return_when=asyncio.FIRST_COMPLETED)
    finally:
        for t in tasks:
            t.cancel()
        await asyncio.gather(*tasks, return_exceptions=True)
        await up.close()
        try:
            await ws.close()
        except (RuntimeError, WebSocketDisconnect):
            pass
        _term_open -= 1
        _term_log(email, "close")


app.mount("/static", StaticFiles(directory=STATIC), name="static")


@app.exception_handler(404)
async def not_found(_req: Request, exc: HTTPException):
    return JSONResponse({"detail": getattr(exc, "detail", "없음")}, status_code=404)

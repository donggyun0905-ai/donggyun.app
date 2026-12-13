import time
import types

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa
from fastapi.testclient import TestClient

import main
from masking import mask

TEAM, AUD, EMAIL = "example.cloudflareaccess.com", "aud123", "me@example.com"
KEY = rsa.generate_private_key(public_exponent=65537, key_size=2048)
OTHER = rsa.generate_private_key(public_exponent=65537, key_size=2048)


def token(key=KEY, **over):
    claims = {"aud": [AUD], "iss": f"https://{TEAM}", "email": EMAIL,
              "iat": int(time.time()), "exp": int(time.time()) + 600}
    claims.update(over)
    return jwt.encode(claims, key, algorithm="RS256", headers={"kid": "k1"})


@pytest.fixture
def client(monkeypatch):
    v = main.AccessVerifier(TEAM, AUD, {EMAIL})
    v.jwks = types.SimpleNamespace(get_signing_key_from_jwt=lambda _t: types.SimpleNamespace(key=KEY.public_key()))
    monkeypatch.setattr(main, "VERIFY", v)
    return TestClient(main.app)


def get(c, path, tok):
    return c.get(path, headers={"Cf-Access-Jwt-Assertion": tok} if tok else {})


def test_no_token_is_403(client):
    assert get(client, "/", None).status_code == 403
    assert get(client, "/api/me", None).status_code == 403
    assert get(client, "/static/app.js", None).status_code == 403


def test_good_token(client):
    r = get(client, "/api/me", token())
    assert r.status_code == 200 and r.json() == {"email": EMAIL}
    assert "frame-ancestors 'none'" in r.headers["content-security-policy"]
    assert get(client, "/", token()).status_code == 200


def test_cookie_token(client):
    client.cookies.set("CF_Authorization", token())
    assert client.get("/api/me").status_code == 200


@pytest.mark.parametrize("bad", [
    lambda: token(aud=["other"]),
    lambda: token(iss="https://evil.cloudflareaccess.com"),
    lambda: token(email="someone@else.com"),
    lambda: token(exp=int(time.time()) - 10),
    lambda: token(key=OTHER),
    lambda: jwt.encode({"aud": AUD, "email": EMAIL}, "secret", algorithm="HS256"),
    lambda: "garbage",
])
def test_bad_tokens(client, bad):
    assert get(client, "/api/me", bad()).status_code == 403


def test_unconfigured_denies_everything(monkeypatch):
    monkeypatch.setattr(main, "VERIFY", main.AccessVerifier("", "", set()))
    assert get(TestClient(main.app), "/api/me", token()).status_code == 403


def test_series_rejects_unknown(client):
    assert get(client, "/api/series/rm?range=1h", token()).status_code == 404
    assert get(client, "/api/series/cpu?range=99y", token()).status_code == 404


def test_logs_only_known_containers(client, monkeypatch):
    async def fake(_client, with_mem=True):
        return [{"name": "web-1"}]
    monkeypatch.setattr(main, "docker_containers", fake)
    assert get(client, "/api/logs/..%2F..%2Fetc", token()).status_code == 404
    assert get(client, "/api/logs/other", token()).status_code == 404


def test_demux():
    raw = b"\x01\x00\x00\x00\x00\x00\x00\x06hello\n" + b"\x02\x00\x00\x00\x00\x00\x00\x04err\n"
    assert main._demux(raw) == ["hello", "err"]
    assert main._demux(b"plain\nlines\n") == ["plain", "lines"]


@pytest.mark.parametrize("raw,leak", [
    ("Authorization: Bearer abcdefghijklmnop", "abcdefghijklmnop"),
    ("token lcd_AbCdEfGhIjKlMnOpQrStUvWxYz0123456789", "lcd_AbCd"),
    ("GROQ gsk_1234567890abcdefghij", "gsk_1234"),
    ("DB_PASSWORD=hunter2hunter2", "hunter2"),
    ('{"api_key": "xyz98765"}', "xyz98765"),
    ("postgres://user:pa55word@db:5432/x", "pa55word"),
    ("hook https://discord.com/api/webhooks/123/abc", "webhooks/123"),
    ("sha 0123456789abcdef0123456789abcdef01234567", "0123456789abcdef0123"),
    ("visitor 203.0.113.77 GET /", "113.77"),
    ("tailnet 100.101.102.103", "100.101"),
    ("mail me@example.com", "me@example.com"),
    ("jwt eyJhbGciOiJSUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.c2lnbmF0dXJlX2hlcmU", "eyJhbGci"),
])
def test_mask_hides(raw, leak):
    assert leak not in mask(raw)


def test_mask_keeps_versions():
    assert "Chrome/129.0.0.0" in mask("Chrome/129.0.0.0 Safari/537.36 \"192.255.1.2\"")
    assert "192.255.1.2" not in mask("Chrome/129.0.0.0 Safari/537.36 \"192.255.1.2\"")


def test_mask_keeps_useful():
    line = "2026-12-13 03:30:01 덤프 시작: dativus / PostgreSQL dativus_db from 172.31.85.10 v1.2.3.4 127.0.0.1"
    assert mask(line) == line


def post(c, body, tok, **headers):
    h = {"Cf-Access-Jwt-Assertion": tok, "X-Admin-Request": "1", "Origin": "https://admin.donggyun.app"}
    h.update(headers)
    return c.post("/api/actions", json=body, headers={k: v for k, v in h.items() if v is not None})


def test_actions_flow(client, monkeypatch, tmp_path):
    monkeypatch.setattr(main, "ACT_DIR", tmp_path)
    ok = {"project": "jejari", "action": "stop"}
    assert post(client, ok, token(), **{"X-Admin-Request": None}).status_code == 403      # 머리말 없음
    assert post(client, ok, token(), Origin="https://evil.example").status_code == 403   # 다른 사이트
    assert post(client, ok, None).status_code == 403                                       # 로그인 없음
    assert post(client, {"project": "hub", "action": "stop"}, token()).status_code == 400  # 사이트는 못 끔
    assert post(client, {"project": "jejari", "action": "rm -rf"}, token()).status_code == 400
    assert post(client, {"project": "data-brain", "action": "update"}, token()).status_code == 400
    r = post(client, ok, token())
    assert r.status_code == 200 and r.json()["status"] == "queued" and r.json()["by"] == EMAIL
    files = list(tmp_path.glob("*.json"))
    assert len(files) == 1 and len(files[0].stem) == 16
    assert post(client, {"project": "jejari", "action": "start"}, token()).status_code == 409  # 진행 중 있음
    lst = get(client, "/api/actions", token()).json()
    assert lst["items"][0]["project"] == "jejari" and "hub" not in lst["allowed"]


def test_actions_need_json(client, monkeypatch, tmp_path):
    monkeypatch.setattr(main, "ACT_DIR", tmp_path)
    r = client.post("/api/actions", content="project=jejari&action=stop",
                    headers={"Cf-Access-Jwt-Assertion": token(), "X-Admin-Request": "1",
                             "Content-Type": "application/x-www-form-urlencoded"})
    assert r.status_code in (415, 422) and not list(tmp_path.glob("*.json"))


# ── 3차: 터미널 웹소켓 ────────────────────────────────────────────────
from starlette.websockets import WebSocketDisconnect  # noqa: E402

WS_OK = {"origin": "https://admin.donggyun.app"}


def ws_reject(client, headers):
    with pytest.raises(WebSocketDisconnect) as e:
        with client.websocket_connect("/api/term/ws", headers=headers):
            pass
    return e.value.code


def test_term_ws_needs_token_and_origin(client):
    assert ws_reject(client, WS_OK) == 1008                                           # 토큰 없음
    assert ws_reject(client, {**WS_OK, "Cf-Access-Jwt-Assertion": token(OTHER)}) == 1008   # 가짜 토큰
    assert ws_reject(client, {"origin": "https://evil.example", "Cf-Access-Jwt-Assertion": token()}) == 1008
    assert ws_reject(client, {"Cf-Access-Jwt-Assertion": token()}) == 1008            # Origin 없음


def test_term_page_csp(client):
    r = get(client, "/term", token())
    assert r.status_code == 200 and "xterm.js" in r.text
    assert "style-src 'self' 'unsafe-inline'" in r.headers["content-security-policy"]
    assert "script-src 'self';" in r.headers["content-security-policy"]
    assert "unsafe-inline" not in get(client, "/", token()).headers["content-security-policy"]


def test_term_ws_relays(client, monkeypatch, tmp_path):
    import asyncio
    import threading

    import websockets

    sock = str(tmp_path / "t.sock")
    got = []
    ready = threading.Event()

    async def fake_ttyd(conn):                     # ttyd 흉내: 받은 걸 기록하고 '0'+출력으로 답한다
        async for m in conn:
            got.append(m)
            await conn.send(b"0hello")

    def run():
        async def main_():
            async with websockets.unix_serve(fake_ttyd, sock):
                ready.set()
                await asyncio.sleep(5)
        asyncio.run(main_())

    threading.Thread(target=run, daemon=True).start()
    ready.wait(3)
    monkeypatch.setattr(main, "TERM_SOCK", sock)
    with client.websocket_connect("/api/term/ws", headers={**WS_OK, "Cf-Access-Jwt-Assertion": token()}) as ws:
        ws.send_bytes(b'{"AuthToken":"","columns":80,"rows":24}')
        assert ws.receive_bytes() == b"0hello"
        ws.send_bytes(b"0ls\r")
        assert ws.receive_bytes() == b"0hello"
    assert got[1] == b"0ls\r"


def test_term_ws_when_ttyd_off(client, monkeypatch, tmp_path):
    monkeypatch.setattr(main, "TERM_SOCK", str(tmp_path / "none.sock"))
    with client.websocket_connect("/api/term/ws", headers={**WS_OK, "Cf-Access-Jwt-Assertion": token()}) as ws:
        with pytest.raises(WebSocketDisconnect) as e:
            ws.receive_bytes()
    assert e.value.code == 1011

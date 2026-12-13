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

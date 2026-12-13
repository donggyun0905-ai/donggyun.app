"""로그 줄에서 비밀값·개인 정보를 가린다. 관리 앱(로그 보기)과 수집기(collect.py)가 함께 쓴다.

로그는 공개 데모 방문자가 넣은 글도 섞이는 '데이터'다. 화면에는 textContent로만 넣는다.
"""
from __future__ import annotations

import re

_RULES: list[tuple[re.Pattern[str], str]] = [
    # 디스코드 웹훅 주소 통째로
    (re.compile(r"https://(?:ptb\.|canary\.)?discord(?:app)?\.com/api/webhooks/\S+"), "<webhook>"),
    # URL 안의 사용자:비밀번호@
    (re.compile(r"(\w+://)[^/\s:@]+:[^/\s@]+@"), r"\1***:***@"),
    # Authorization: Bearer …
    (re.compile(r"(?i)\b(bearer|basic)\s+[A-Za-z0-9._~+/=-]{8,}"), r"\1 ***"),
    # 접두어가 있는 토큰 (라이프코치·Groq·GitHub·Slack 등)
    (re.compile(r"\b(?:lcd|lcs|gsk|sk|pk|rk|ghp|gho|ghs|github_pat|xox[abpr])[-_][A-Za-z0-9_-]{8,}"), "<token>"),
    # JWT
    (re.compile(r"\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{4,}"), "<jwt>"),
    # key=value 꼴의 비밀값 (password=…, "api_key": "…")
    (re.compile(r"(?i)\b([\w.-]*(?:password|passwd|pwd|secret|token|api[_-]?key|access[_-]?key|private[_-]?key|credential)s?"
                r"[\"']?\s*[:=]\s*[\"']?)[^\s\"'&,;}]+"), r"\1***"),
    # 긴 16진수 (토큰·해시)
    (re.compile(r"\b[0-9a-fA-F]{32,}\b"), "<hex>"),
    # 긴 base64·url-safe 덩어리 (40자 이상, 숫자와 글자가 섞인 것만)
    (re.compile(r"\b(?=[A-Za-z0-9+/_-]*\d)(?=[A-Za-z0-9+/_-]*[A-Za-z])[A-Za-z0-9+/_-]{40,}={0,2}"), "<secret>"),
    # 이메일
    (re.compile(r"[\w.+-]+@[\w-]+(?:\.[\w-]+)+"), "<email>"),
]

_IPV4 = re.compile(r"(?<![\w./-])(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})(?!\w|\.\d)")   # Chrome/129.0.0.0 같은 버전은 제외


def _ip(m: re.Match[str]) -> str:
    a, b = int(m.group(1)), int(m.group(2))
    if any(int(g) > 255 for g in m.groups()):
        return m.group(0)                     # 버전 번호 같은 것
    if a == 127 or a == 0:
        return m.group(0)
    if a == 100 and 64 <= b <= 127:           # Tailscale (CGNAT) 주소는 통째로
        return "<tailnet>"
    if a == 10 or (a == 172 and 16 <= b <= 31) or (a == 192 and b == 168):
        return m.group(0)                     # 컨테이너·집 안 주소는 그대로 (진단에 필요)
    return f"{a}.{b}.x.x"                     # 방문자 주소는 앞 두 자리만


def mask(line: str) -> str:
    for pat, rep in _RULES:
        line = pat.sub(rep, line)
    return _IPV4.sub(_ip, line)

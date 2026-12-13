// 관리 화면 3차 — 브라우저 터미널. ttyd 웹소켓 규약을 그대로 쓴다.
//   보내기: 첫 메시지 JSON {AuthToken, columns, rows} · '0'+입력 · '1'+JSON{columns, rows}(크기)
//   받기:   '0'+출력 · '1'+창 제목 · '2'+설정(무시)
'use strict';
(() => {
  const enc = new TextEncoder();
  const dec = new TextDecoder();
  const stateEl = document.getElementById('term-state');
  const againBtn = document.getElementById('term-reconnect');
  const dark = matchMedia('(prefers-color-scheme: dark)').matches;

  const term = new Terminal({
    cursorBlink: true,
    fontSize: 14,
    fontFamily: 'ui-monospace, "D2Coding", "Cascadia Mono", Menlo, Consolas, monospace',
    scrollback: 5000,
    theme: dark ? { background: '#0d1014', foreground: '#e8eaee', cursor: '#7ea2ec', selectionBackground: '#2b3f66' }
                : { background: '#ffffff', foreground: '#1c2129', cursor: '#2f5bb7', selectionBackground: '#c9d8f5' },
  });
  const fit = new FitAddon.FitAddon();
  term.loadAddon(fit);
  term.open(document.getElementById('term'));
  fit.fit();

  let ws = null;

  function setState(text, kind) {
    stateEl.textContent = text;
    stateEl.className = 'pill ' + kind;
  }
  function send(cmd, payload) {
    if (ws && ws.readyState === WebSocket.OPEN) ws.send(enc.encode(cmd + payload));
  }
  function sendSize() {
    send('1', JSON.stringify({ columns: term.cols, rows: term.rows }));
  }

  function connect() {
    againBtn.hidden = true;
    setState('연결 중…', 'none');
    ws = new WebSocket(`wss://${location.host}/api/term/ws`);
    ws.binaryType = 'arraybuffer';
    ws.onopen = () => {
      ws.send(enc.encode(JSON.stringify({ AuthToken: '', columns: term.cols, rows: term.rows })));
      setState('연결됨', 'ok');
      term.focus();
    };
    ws.onmessage = (ev) => {
      const u8 = new Uint8Array(ev.data);
      if (!u8.length) return;
      const cmd = String.fromCharCode(u8[0]);
      if (cmd === '0') term.write(u8.subarray(1));
      else if (cmd === '1') document.title = dec.decode(u8.subarray(1)) + ' · homelab 터미널';
    };
    ws.onclose = (ev) => {
      const why = ev.code === 1013 ? '창이 너무 많이 열려 있습니다 (최대 2개)'
        : ev.code === 1011 ? '서버 쪽 터미널이 꺼져 있습니다 (1분 안에 다시 켜짐)'
        : ev.code === 1006 ? '연결 끊김 (로그인 만료일 수 있음 — 새로고침)'
        : '연결 끊김';
      setState(why, 'degraded');
      againBtn.hidden = false;
      term.write('\r\n\x1b[2m[연결이 끊겼습니다. tmux 세션은 서버에 남아 있습니다]\x1b[0m\r\n');
    };
  }

  term.onData((d) => send('0', d));
  term.onResize(() => sendSize());
  addEventListener('resize', () => fit.fit());
  againBtn.addEventListener('click', connect);
  connect();
})();

'use strict';
// homelab 관리 화면 — 데이터는 모두 textContent로만 넣는다 (로그·커밋 메시지에 남이 쓴 글이 섞일 수 있음)

const $ = (s, r = document) => r.querySelector(s);
const SVGNS = 'http://www.w3.org/2000/svg';

function el(tag, attrs = {}, ...kids) {
  const n = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (v == null || v === false) continue;
    if (k === 'class') n.className = v;
    else if (k === 'text') n.textContent = v;
    else if (k.startsWith('on')) n.addEventListener(k.slice(2), v);
    else n.setAttribute(k, v);
  }
  for (const k of kids.flat()) if (k != null) n.append(k instanceof Node ? k : String(k));
  return n;
}
function svg(tag, attrs = {}) {
  const n = document.createElementNS(SVGNS, tag);
  for (const [k, v] of Object.entries(attrs)) n.setAttribute(k, v);
  return n;
}

async function api(path) {
  const r = await fetch(path, { credentials: 'same-origin', cache: 'no-store' });
  if (!r.ok) throw new Error(`${path} → ${r.status}`);
  return r.json();
}

// ── 형식 ──
const nf1 = new Intl.NumberFormat('ko-KR', { maximumFractionDigits: 1 });
const gb = b => b == null ? '–' : `${nf1.format(b / 1e9)}GB`;
const mb = b => b == null ? '–' : b >= 1e9 ? `${nf1.format(b / 1e9)}GB` : `${Math.round(b / 1048576)}MB`;
const pct = (a, b) => (a == null || !b) ? null : (a / b) * 100;
function ago(sec) {
  if (sec == null) return '–';
  const d = Date.now() / 1000 - sec;
  if (d < 90) return '방금';
  if (d < 3600) return `${Math.round(d / 60)}분 전`;
  if (d < 86400 * 2) return `${Math.round(d / 3600)}시간 전`;
  return `${Math.round(d / 86400)}일 전`;
}
function dur(sec) {
  if (sec == null) return '–';
  const d = Math.floor(sec / 86400), h = Math.floor(sec % 86400 / 3600);
  return d ? `${d}일 ${h}시간` : `${h}시간 ${Math.floor(sec % 3600 / 60)}분`;
}
function parseTs(s) {   // "Sun 2026-12-13 03:31:43 KST" / ISO
  if (!s || s === 'n/a') return null;
  const m = s.match(/(\d{4}-\d{2}-\d{2})[ T](\d{2}:\d{2}:\d{2})/);
  if (!m) return null;
  const t = Date.parse(`${m[1]}T${m[2]}${s.includes('+') ? s.slice(s.lastIndexOf('+'), s.lastIndexOf('+') + 6) : '+09:00'}`);
  return isNaN(t) ? null : t / 1000;
}
const clock = t => t == null ? '–' : new Date(t * 1000).toLocaleString('ko-KR', { month: 'numeric', day: 'numeric', hour: '2-digit', minute: '2-digit' });

// ── 서버 타일 ──
function tile(label, value, sub, ratio) {
  const t = el('div', { class: 'tile' }, el('div', { class: 'label', text: label }), el('div', { class: 'value', text: value }));
  if (sub) t.append(el('div', { class: 'sub', text: sub }));
  if (ratio != null) {
    const i = el('i', { class: ratio >= 90 ? 'crit' : ratio >= 75 ? 'warn' : '' });
    i.style.width = `${Math.min(100, Math.max(0, ratio)).toFixed(1)}%`;
    t.append(el('div', { class: 'meter', role: 'meter', 'aria-valuemin': 0, 'aria-valuemax': 100, 'aria-valuenow': Math.round(ratio), 'aria-label': label }, i));
  }
  return t;
}
function renderHost(h, jobs) {
  const memUsed = h.mem_total != null && h.mem_avail != null ? h.mem_total - h.mem_avail : null;
  const swapUsed = h.swap_total != null && h.swap_free != null ? h.swap_total - h.swap_free : null;
  const diskUsed = h.disk_size != null && h.disk_avail != null ? h.disk_size - h.disk_avail : null;
  $('#tiles').replaceChildren(
    tile('CPU', h.cpu == null ? '–' : `${nf1.format(h.cpu)}%`, h.load1 == null ? null : `부하 ${nf1.format(h.load1)} · ${h.cpus ?? '?'}스레드`, h.cpu),
    tile('메모리', gb(memUsed), `전체 ${gb(h.mem_total)} · 여유 ${gb(h.mem_avail)}${h.mem_avail_min7d != null ? ` · 7일 최저 여유 ${gb(h.mem_avail_min7d)}` : ''}`, pct(memUsed, h.mem_total)),
    tile('스왑', gb(swapUsed), `전체 ${gb(h.swap_total)}`, pct(swapUsed, h.swap_total)),
    tile('디스크 (/)', gb(diskUsed), `전체 ${gb(h.disk_size)} · 남음 ${gb(h.disk_avail)}`, pct(diskUsed, h.disk_size)),
    tile('가동 시간', dur(h.uptime), null, null),
  );
  const alerts = [];
  const sys = jobs.system || {};
  // 여유 메모리(available): 2GB 아래면 주의, 1GB 아래면 위험 (2026-12-14 사용자와 정함)
  if (h.mem_avail != null && h.mem_avail < 1e9) alerts.push(['crit', `⚠ 여유 메모리가 1GB 아래예요 (${gb(h.mem_avail)}). 곧 프로그램이 강제 종료될 수 있어요 — 깨어 있는 데모를 끄거나 Dativus 작업을 잠시 멈추세요.`]);
  else if (h.mem_avail != null && h.mem_avail < 2e9) alerts.push(['', `! 여유 메모리가 2GB 아래예요 (${gb(h.mem_avail)}). 깨어 있는 데모(제자리 등)가 있으면 끄는 걸 검토하세요.`]);
  else if (h.mem_avail_min7d != null && h.mem_avail_min7d < 2e9) alerts.push(['', `ⓘ 지난 7일 중 여유 메모리가 ${gb(h.mem_avail_min7d)}까지 내려간 적이 있어요. 자주 보이면 Dativus 이사를 검토할 때예요.`]);
  if (pct(swapUsed, h.swap_total) >= 85) alerts.push(['crit', '⚠ 스왑이 거의 찼어요. 메모리 많이 쓰는 프로젝트를 잠시 끄는 걸 검토하세요.']);
  if (pct(diskUsed, h.disk_size) >= 85) alerts.push(['crit', '⚠ 디스크가 85% 넘게 찼어요.']);
  if (sys.reboot_required) alerts.push(['', '↻ 재부팅이 필요한 업데이트가 있어요 (사람이 직접: sudo reboot).']);
  if (sys.updates) alerts.push(['', `⬆ 설치할 업데이트 ${sys.updates}개${sys.security_updates ? ` (보안 ${sys.security_updates}개)` : ''} — 사람이 직접: sudo apt update && sudo apt upgrade -y`]);
  if (jobs.backup && jobs.backup.result && jobs.backup.result !== 'success') alerts.push(['crit', '⚠ 마지막 백업이 실패했어요. 작업 기록을 보세요.']);
  if (!jobs.generated) alerts.push(['', 'ⓘ 호스트 수집기(collect.py) 기록이 아직 없어요.']);
  else if (Date.now() / 1000 - parseTs(jobs.generated) > 600) alerts.push(['', `ⓘ 호스트 수집기 기록이 오래됐어요 (${ago(parseTs(jobs.generated))}).`]);
  $('#alerts').replaceChildren(...alerts.map(([c, t]) => el('div', { class: `alert ${c}`, role: c ? 'alert' : null, text: t })));
}

// ── 그래프 ──
let range = '1h';
const charts = {};
function fmtVal(v, unit) { return v == null ? '–' : `${nf1.format(v)}${unit === '%' ? '%' : ' ' + unit}`; }
function fmtTime(t) {
  const d = new Date(t * 1000);
  return range === '7d' ? d.toLocaleString('ko-KR', { month: 'numeric', day: 'numeric', hour: '2-digit' })
    : d.toLocaleTimeString('ko-KR', { hour: '2-digit', minute: '2-digit' });
}
function niceMax(v, unit) {
  if (unit === '%') return 100;
  if (!(v > 0)) return 1;
  const p = Math.pow(10, Math.floor(Math.log10(v)));
  for (const m of [1, 2, 2.5, 5, 10]) if (v <= m * p) return m * p;
  return 10 * p;
}
function drawChart(fig, data, extra) {
  const W = 560, H = 170, L = 44, R = 10, T = 10, B = 22;
  const series = data.series.filter(s => s.points.length);
  fig.querySelectorAll('svg,.legend,details,.empty,.tip').forEach(n => n.remove());
  const cap = fig.querySelector('figcaption');
  cap.querySelector('.now')?.remove();
  if (!series.length) { fig.append(el('div', { class: 'empty', text: '데이터 없음' })); return; }
  const now = series.map(s => `${series.length > 1 ? s.name + ' ' : ''}${fmtVal(s.points.at(-1)[1], data.unit)}`).join(' · ');
  cap.append(el('span', { class: 'now', text: `지금 ${now}` }));

  const xs = series[0].points.map(p => p[0]);
  const x0 = xs[0], x1 = xs.at(-1) || x0 + 1;
  const vmax = Math.max(...series.flatMap(s => s.points.map(p => p[1])), extra?.max ?? 0);
  const ymax = data.unit === '%' ? 100 : niceMax(extra?.max ?? vmax * 1.1, data.unit);
  const X = t => L + (t - x0) / (x1 - x0 || 1) * (W - L - R);
  const Y = v => T + (1 - v / ymax) * (H - T - B);
  const s = svg('svg', { viewBox: `0 0 ${W} ${H}`, preserveAspectRatio: 'none', role: 'img',
    'aria-label': `${cap.firstChild.textContent}, ${range}, ${now}` });
  for (let i = 0; i <= 4; i++) {
    const v = ymax * i / 4, y = Y(v);
    s.append(svg('line', { class: i ? 'grid' : 'base', x1: L, x2: W - R, y1: y, y2: y }));
    const t = svg('text', { class: 'axis', x: L - 6, y: y + 4, 'text-anchor': 'end' });
    t.textContent = data.unit === '%' ? `${Math.round(v)}%` : nf1.format(v);
    s.append(t);
  }
  for (const f of [0, .5, 1]) {
    const t = svg('text', { class: 'axis', x: L + f * (W - L - R), y: H - 6, 'text-anchor': f === 0 ? 'start' : f === 1 ? 'end' : 'middle' });
    t.textContent = fmtTime(x0 + f * (x1 - x0));
    s.append(t);
  }
  series.forEach((ser, i) => {
    const d = ser.points.map((p, j) => `${j ? 'L' : 'M'}${X(p[0]).toFixed(1)},${Y(p[1]).toFixed(1)}`).join('');
    if (series.length === 1) s.append(svg('path', { class: 'area', d: `${d}L${X(ser.points.at(-1)[0]).toFixed(1)},${Y(0)}L${X(ser.points[0][0]).toFixed(1)},${Y(0)}Z` }));
    s.append(svg('path', { class: `line s${i + 1}`, d }));
  });
  if (extra?.max) {   // 메모리 전체 등 기준선
    const y = Y(extra.max);
    s.append(svg('line', { class: 'cross', x1: L, x2: W - R, y1: y, y2: y }));
    const t = svg('text', { class: 'axis', x: W - R, y: y - 4, 'text-anchor': 'end' });
    t.textContent = extra.label;
    s.append(t);
  }
  // 호버: 십자선 + 툴팁
  const cross = svg('line', { class: 'cross', y1: T, y2: H - B, visibility: 'hidden' });
  const dots = series.map((_, i) => svg('circle', { class: `dot s${i + 1}`, r: 4.5, visibility: 'hidden' }));
  s.append(cross, ...dots);
  const tip = el('div', { class: 'tip', hidden: '' });
  const hit = svg('rect', { x: L, y: 0, width: W - L - R, height: H, fill: 'transparent' });
  s.append(hit);
  const move = ev => {
    const r = s.getBoundingClientRect();
    const t = x0 + ((ev.clientX - r.left) / r.width * W - L) / (W - L - R) * (x1 - x0);
    let j = 0, best = Infinity;
    xs.forEach((x, k) => { const dd = Math.abs(x - t); if (dd < best) { best = dd; j = k; } });
    const cx = X(xs[j]);
    cross.setAttribute('x1', cx); cross.setAttribute('x2', cx); cross.setAttribute('visibility', 'visible');
    tip.replaceChildren(el('div', { class: 'muted', text: fmtTime(xs[j]) }),
      ...series.map((ser, i) => {
        const p = ser.points[j];
        if (p) { dots[i].setAttribute('cx', cx); dots[i].setAttribute('cy', Y(p[1])); dots[i].setAttribute('visibility', 'visible'); }
        return el('div', {}, el('span', { class: `k s${i + 1}` }), `${ser.name} ${fmtVal(p?.[1], data.unit)}`);
      }));
    tip.hidden = false;
    const fr = fig.getBoundingClientRect();
    const px = r.left - fr.left + cx / W * r.width;
    tip.style.left = `${Math.min(px + 12, fr.width - tip.offsetWidth - 8)}px`;
    tip.style.top = `${r.top - fr.top + 8}px`;
  };
  const leave = () => { tip.hidden = true; cross.setAttribute('visibility', 'hidden'); dots.forEach(d => d.setAttribute('visibility', 'hidden')); };
  hit.addEventListener('pointermove', move);
  hit.addEventListener('pointerdown', move);
  hit.addEventListener('pointerleave', leave);
  fig.append(s, tip);
  if (series.length > 1) fig.append(el('div', { class: 'legend' }, series.map((ser, i) => el('span', {}, el('i', { class: `s${i + 1}` }), ser.name))));
  // 표로 보기 (최근 12개 지점)
  const idx = xs.map((_, k) => k).filter((k, _, a) => a.length <= 12 || k % Math.ceil(a.length / 12) === 0 || k === a.length - 1).slice(-12);
  fig.append(el('details', {}, el('summary', { text: '표로 보기' }),
    el('table', {}, el('thead', {}, el('tr', {}, el('th', { text: '시각' }), series.map(ser => el('th', { text: `${ser.name} (${data.unit})` })))),
      el('tbody', {}, idx.map(k => el('tr', {}, el('td', { text: fmtTime(xs[k]) }), series.map(ser => el('td', { text: nf1.format(ser.points[k]?.[1] ?? NaN) }))))))));
}
let lastHost = {};
async function loadCharts() {
  await Promise.all([...document.querySelectorAll('.chart')].map(async fig => {
    const m = fig.dataset.metric;
    try {
      const data = await api(`/api/series/${m}?range=${range}`);
      const extra = m === 'mem' && lastHost.mem_total ? { max: lastHost.mem_total / 1e9, label: `전체 ${gb(lastHost.mem_total)}` }
        : m === 'swap' && lastHost.swap_total ? { max: lastHost.swap_total / 1e9, label: `전체 ${gb(lastHost.swap_total)}` } : null;
      drawChart(fig, data, extra);
    } catch (e) {
      fig.querySelectorAll('svg,.legend,details,.empty').forEach(n => n.remove());
      fig.append(el('div', { class: 'empty', text: '불러오지 못했어요' }));
    }
  }));
}

// ── 프로젝트 ──
const STATUS = { ok: ['ok', '✓ 정상'], degraded: ['degraded', '! 점검 필요'], down: ['down', '✕ 꺼짐'], absent: ['absent', '– 없음'], sleep: ['none', '☾ 잠듦 (깨우기 방식)'] };
let updates = {}, actionState = { items: [], allowed: {} };
const ACTION_LABEL = { update: '업데이트', start: '켜기', stop: '끄기', restart: '재시작' };
function pendingFor(key) { return actionState.items.find(a => a.project === key && (a.status === 'queued' || a.status === 'running')); }
function projectActions(p) {
  const allowed = actionState.allowed[p.key] || [];
  if (!allowed.length) return null;
  const u = updates[p.key];
  const pend = pendingFor(p.key);
  const box = el('div', { class: 'proj-actions' });
  if (u) {
    let line;
    if (u.note) line = u.note;
    else if (u.behind) line = `새 커밋 ${u.behind}개 (${u.current} → ${u.latest})`;
    else line = `최신 (${u.current || '–'})`;
    box.append(el('div', { class: `upd ${u.behind ? 'new' : ''}`, text: `${line} · ${u.mode}` }));
    if (u.risky && u.risky.length) box.append(el('div', { class: 'upd warn', text: `⚠ DB·인프라 파일이 바뀜 (${u.risky.slice(0, 3).join(', ')}${u.risky.length > 3 ? ' …' : ''}) — 버튼으로는 반영하지 않아요. README대로 손으로.` }));
  }
  const row = el('div', { class: 'btns' });
  if (pend) row.append(el('span', { class: 'pill degraded', text: `${ACTION_LABEL[pend.action]} ${pend.status === 'queued' ? '대기 중' : '진행 중'}…` }));
  const running = p.containers.some(c => c.state === 'running');
  for (const a of ['update', running ? 'stop' : 'start', 'restart']) {
    if (!allowed.includes(a)) continue;
    if (a === 'restart' && !running) continue;
    const disabled = !!pend || (a === 'update' && (!u || !u.behind || !!u.note || !!(u.risky && u.risky.length)));
    row.append(el('button', { type: 'button', class: a === 'stop' ? 'danger' : a === 'update' && u && u.behind ? 'primary' : '',
      disabled: disabled ? '' : null, text: ACTION_LABEL[a], onclick: () => confirmAction(p, a) }));
  }
  box.append(row);
  return box;
}
function renderProjects(projects) {
  $('#projects').replaceChildren(...projects.map(p => {
    const [cls, label] = STATUS[p.status] || STATUS.absent;
    const facts = [];
    if (p.url) facts.push(el('a', { href: p.url, target: '_blank', rel: 'noopener noreferrer', text: p.url.replace('https://', '') }));
    if (p.check) facts.push(p.check.ok ? `응답 ${p.check.code} · ${p.check.ms}ms` : `응답 없음${p.check.code ? ` (${p.check.code})` : ''}`);
    if (p.containers.length) facts.push(`메모리 ${mb(p.mem)}`, `배포 ${ago(p.deployed)}`);
    const card = el('article', { class: 'proj' },
      el('div', { class: 'proj-head' }, el('h3', { text: p.name }), el('span', { class: `pill ${cls}`, text: label.slice(2) })),
      el('div', { class: 'facts' }, facts.flatMap((f, i) => i ? [' · ', f] : [f])));
    if (p.containers.length) {
      card.append(el('table', { class: 'ctrs' }, el('tbody', {}, p.containers.map(c => {
        const bad = c.state !== 'running' && !(c.state === 'exited' && c.service.endsWith('-init')) || c.health === 'unhealthy';
        const st = c.state === 'running' ? (c.health ? `${c.status.split(' (')[0]} · ${c.health}` : c.status) : c.status;
        return el('tr', {},
          el('td', {}, el('div', { text: c.service || c.name }), el('div', { class: `st ${bad ? 'bad' : ''}`, text: (bad ? '✕ ' : '') + st })),
          el('td', { class: 'mem', text: c.mem == null ? '' : c.mem_limit && !(lastHost.mem_total && c.mem_limit >= lastHost.mem_total * 0.95) ? `${mb(c.mem)} / ${mb(c.mem_limit)}` : mb(c.mem) }),
          el('td', { class: 'act' }, el('button', { type: 'button', text: '로그', 'aria-label': `${c.name} 로그`, onclick: () => openLogs(c.name) })));
      }))));
    }
    const acts = projectActions(p);
    if (acts) card.append(acts);
    if (p.repo) {
      card.append(el('div', { class: 'repo' }, '소스 ', el('code', { text: `${p.repo.branch} @ ${p.repo.commit}` }),
        ` · ${ago(parseTs(p.repo.date))} · ${p.repo.subject}${p.repo.dirty ? ' · 고친 파일 있음' : ''}`));
    }
    return card;
  }));
}

// ── 작업 기록 ──
function dl(rows) { return el('dl', {}, rows.flatMap(([k, v]) => [el('dt', { text: k }), el('dd', { text: v })])); }
function logBlock(title, lines) {
  return lines && lines.length ? el('details', {}, el('summary', { text: title }), el('pre', { text: lines.join('\n') })) : null;
}
function renderJobs(j) {
  const cards = [];
  const b = j.backup || {};
  const bOk = b.result === 'success' && b.completed_ok !== false;
  cards.push(el('div', { class: 'job' },
    el('h3', {}, '백업 (DB → R2)', el('span', { class: `pill ${!b.result ? 'none' : bOk ? 'ok' : 'down'}`, text: !b.result ? '기록 없음' : bOk ? '성공' : '실패' })),
    dl([['마지막 실행', clock(parseTs(b.started))], ['끝난 시각', clock(parseTs(b.finished))], ['다음 실행', clock(parseTs(b.next_run))], ['타이머', b.timer_active || '–']]),
    logBlock('마지막 실행 로그', b.log)));
  const n = j.night || {};
  cards.push(el('div', { class: 'job' },
    el('h3', {}, 'Dativus 밤 작업', el('span', { class: `pill ${!n.exists ? 'none' : n.ok ? 'ok' : 'down'}`, text: !n.exists ? '기록 없음' : n.ok ? '성공' : '확인 필요' })),
    logBlock('마지막 실행 로그', n.log) || el('div', { class: 'muted', text: '아직 실행 기록이 없어요.' })));
  const au = j.auto_update || {};
  cards.push(el('div', { class: 'job' },
    el('h3', {}, '자동 반영', el('span', { class: `pill ${au.failed ? 'down' : 'ok'}`, text: au.failed ? '최근 실패' : '정상' })),
    dl([['대상', '스펙 오디세이 · 라이프코치 (cron) · Dativus (타이머)'], ['Dativus 타이머', au.dativus_timer === 'active' ? '켜짐' : (au.dativus_timer || '설치 안 됨')],
        ...Object.entries(au.deployed || {}).map(([k, v]) => [`${k} 반영`, v])]),
    logBlock('반영 기록', au.log) || el('div', { class: 'muted', text: '아직 반영한 기록이 없어요.' })));
  cards.push(el('div', { class: 'job' }, el('h3', { text: '예약 작업 (cron)' }),
    el('table', { class: 'crons' }, el('tbody', {}, (j.cron || []).map(c => el('tr', {},
      el('td', { text: (c.registered ? '' : '✕ 미등록 · ') + c.name }),
      el('td', { text: c.last_run ? `마지막 ${clock(parseTs(c.last_run))}` : '2일 안 기록 없음' })))))));
  $('#jobs').replaceChildren(...cards);
}

// ── 버튼 확인 창 ──
const CONFIRM_TEXT = {
  update: '새 커밋을 받아 다시 빌드하고 띄워요. 확인(건강 검사)에 실패하면 이전 커밋으로 되돌려요.',
  stop: '이 프로젝트의 컨테이너를 모두 멈춰요. 공개 주소는 오류 페이지가 돼요. 자동 반영도 꺼 둔 동안은 건너뛰어요.',
  start: '멈춰 둔 컨테이너를 다시 켜요.',
  restart: '컨테이너를 모두 다시 시작해요. 잠깐 접속이 끊겨요.',
};
function confirmAction(p, action) {
  const dlg = $('#confirm');
  const u = updates[p.key];
  $('#confirm-title').textContent = `${p.name} — ${ACTION_LABEL[action]}`;
  const body = [el('p', { text: CONFIRM_TEXT[action] })];
  if (action === 'stop' && p.key === 'data-brain') body.push(el('p', { class: 'warn-text', text: '⚠ Dativus의 기록·밤 작업이 Brain을 써요. 끄면 Dativus 일부 기능이 멈춰요.' }));
  if (action === 'stop' && p.key === 'dativus') body.push(el('p', { class: 'muted', text: 'Dativus 자동 반영 타이머는 꺼 둔 상태를 모르기 때문에, main에 새 커밋이 오면 다시 켜질 수 있어요.' }));
  if (action === 'update' && u && u.commits && u.commits.length) {
    body.push(el('p', { class: 'muted', text: `받을 커밋 (${u.behind}개${u.behind > u.commits.length ? `, 최근 ${u.commits.length}개만` : ''})` }),
      el('ul', { class: 'commits' }, u.commits.map(c => el('li', {}, el('code', { text: c.h }), ` ${c.subject}`))));
  }
  $('#confirm-body').replaceChildren(...body);
  $('#confirm-msg').textContent = '';
  const ok = $('#confirm-ok');
  ok.textContent = ACTION_LABEL[action];
  ok.className = action === 'stop' ? 'danger' : 'primary';
  ok.disabled = false;
  ok.onclick = async () => {
    ok.disabled = true;
    try {
      const r = await fetch('/api/actions', { method: 'POST', credentials: 'same-origin',
        headers: { 'Content-Type': 'application/json', 'X-Admin-Request': '1' }, body: JSON.stringify({ project: p.key, action }) });
      if (!r.ok) throw new Error((await r.json().catch(() => ({}))).detail || r.status);
      dlg.close();
      await loadActions();
      loadAll();
    } catch (e) { $('#confirm-msg').textContent = `요청하지 못했어요: ${e.message}`; ok.disabled = false; }
  };
  dlg.showModal();
}

// ── 버튼 작업 기록 ──
const ASTATUS = { queued: ['degraded', '대기 중'], running: ['degraded', '진행 중'], done: ['ok', '완료'], failed: ['down', '실패'], rejected: ['down', '거부'] };
function renderActions() {
  const items = actionState.items;
  const box = $('#actions');
  if (!items.length) { box.replaceChildren(el('div', { class: 'muted', text: '아직 버튼으로 한 작업이 없어요.' })); return; }
  box.replaceChildren(el('table', { class: 'crons acts' }, el('tbody', {}, items.slice(0, 10).map(a => {
    const [cls, label] = ASTATUS[a.status] || ['none', a.status];
    const name = (updates[a.project] && a.project) || a.project;
    return el('tr', {},
      el('td', {}, el('span', { class: `pill ${cls}`, text: label })),
      el('td', { text: `${name} · ${ACTION_LABEL[a.action] || a.action}` }),
      el('td', { text: clock(parseTs(a.at)) }),
      el('td', {}, a.log && a.log.length ? el('button', { type: 'button', text: '기록', onclick: () => showText(`${name} ${ACTION_LABEL[a.action]} — ${label}`, a.log) }) : ''));
  }))));
}
let actionTimer = null;
async function loadActions() {
  try { actionState = await api('/api/actions'); } catch { return; }
  renderActions();
  const active = actionState.items.some(a => a.status === 'queued' || a.status === 'running');
  clearTimeout(actionTimer);
  if (active) actionTimer = setTimeout(async () => { await loadActions(); if (!actionState.items.some(a => a.status === 'queued' || a.status === 'running')) loadAll(); }, 5000);
}
function showText(title, lines) {
  $('#logs-title').textContent = title;
  $('#logs-body').textContent = lines.join('\n');
  $('#logs').showModal();
  $('#logs-body').scrollTop = $('#logs-body').scrollHeight;
}

// ── 로그 창 ──
async function openLogs(name) {
  const dlg = $('#logs');
  $('#logs-title').textContent = `${name} — 최근 300줄`;
  $('#logs-body').textContent = '불러오는 중…';
  dlg.showModal();
  try {
    const d = await api(`/api/logs/${encodeURIComponent(name)}?lines=300`);
    $('#logs-body').textContent = d.lines.join('\n') || '(로그 없음)';
    $('#logs-body').scrollTop = $('#logs-body').scrollHeight;
  } catch (e) { $('#logs-body').textContent = `불러오지 못했어요: ${e.message}`; }
}

// ── 시작 ──
async function loadAll() {
  $('#updated').textContent = '갱신 중…';
  try {
    const [ov, jobs, acts] = await Promise.all([api('/api/overview'), api('/api/jobs'), api('/api/actions').catch(() => actionState)]);
    lastHost = ov.host;
    updates = jobs.updates || {};
    actionState = acts;
    renderActions();
    renderHost(ov.host, jobs);
    renderProjects(ov.projects);
    renderJobs(jobs);
    $('#updated').textContent = `갱신 ${new Date().toLocaleTimeString('ko-KR', { hour: '2-digit', minute: '2-digit', second: '2-digit' })}`;
  } catch (e) {
    $('#updated').textContent = `불러오지 못했어요 (${e.message})`;
  }
  await loadCharts();
}
document.addEventListener('DOMContentLoaded', () => {
  api('/api/me').then(d => { $('#me').textContent = d.email; }).catch(() => {});
  $('#refresh').addEventListener('click', loadAll);
  $('#logs-close').addEventListener('click', () => $('#logs').close());
  $('#confirm-cancel').addEventListener('click', () => $('#confirm').close());
  document.querySelectorAll('.seg button').forEach(b => b.addEventListener('click', () => {
    range = b.dataset.range;
    document.querySelectorAll('.seg button').forEach(x => x.setAttribute('aria-pressed', String(x === b)));
    loadCharts();
  }));
  loadAll().then(loadActions);
  setInterval(() => { if (!document.hidden && !$('#logs').open && !$('#confirm').open) loadAll(); }, 30000);
});

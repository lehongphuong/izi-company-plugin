'use strict';
/* =====================================================================
   Trụ sở izi-company — core.js: hạ tầng chung của trang (không build, không thư viện ngoài).
   Nạp trước mọi file khác của hq-ui/ (hq.py chèn theo thứ tự core, home, ideas, dev, mkt, staff, history, settings, backup, trends).
   AN TOÀN: mọi chuỗi từ API vào DOM qua textContent / createTextNode
   (hàm h(), add(), md()). Không dùng innerHTML với dữ liệu.
   ===================================================================== */
const TOKEN = (document.querySelector('meta[name="hq-token"]') || {}).content || '';
/* email đã đăng nhập Cloudflare Access khi mở từ xa (rỗng = trên máy) */
const REMOTE = (function () { const c = ((document.querySelector('meta[name="hq-remote"]') || {}).content) || ''; return /^__HQ_/.test(c) ? '' : c; })();
if (REMOTE) { document.getElementById('remote').hidden = false; document.getElementById('remote-who').textContent = REMOTE; }
const $ = (sel, root) => (root || document).querySelector(sel);

/* ---------- tạo phần tử an toàn ---------- */
/* replaceChildren/append của DOM in chữ "null" khi gặp null: các tab hay viết `điều kiện ? phần tử : null`,
   nên bỏ qua null/undefined/false ở mọi chỗ (một lần cho cả trang). */
for (const P of [Element.prototype, DocumentFragment.prototype]) {
  for (const m of ['replaceChildren', 'append', 'prepend']) {
    const orig = P[m];
    if (typeof orig === 'function' && !orig.__hqSafe) {
      const safe = function (...kids) { return orig.apply(this, kids.filter((k) => k != null && k !== false)); };
      safe.__hqSafe = true;
      P[m] = safe;
    }
  }
}

function h(tag, props, ...kids) {
  const el = document.createElement(tag);
  if (props) {
    for (const k of Object.keys(props)) {
      const v = props[k];
      if (v == null || v === false) continue;
      if (k === 'class') el.className = v;
      else if (k === 'text') el.textContent = String(v);
      else if (k === 'value') el.value = v;
      else if (k === 'disabled' || k === 'checked' || k === 'hidden') el[k] = !!v;
      else if (k.startsWith('on') && typeof v === 'function') el.addEventListener(k.slice(2), v);
      else el.setAttribute(k, v === true ? '' : String(v));
    }
  }
  add(el, kids);
  return el;
}
function add(el, kids) {
  for (const c of [].concat(kids).flat(Infinity)) {
    if (c == null || c === false || c === '') continue;
    el.append(c instanceof Node ? c : document.createTextNode(String(c)));
  }
  return el;
}
const SVGNS = 'http://www.w3.org/2000/svg';
function icon(paths, size, stroke) {
  const s = document.createElementNS(SVGNS, 'svg');
  s.setAttribute('width', size || 14); s.setAttribute('height', size || 14);
  s.setAttribute('viewBox', '0 0 24 24'); s.setAttribute('fill', 'none');
  s.setAttribute('stroke', stroke || 'currentColor'); s.setAttribute('stroke-width', '2.2');
  s.setAttribute('stroke-linecap', 'round'); s.setAttribute('stroke-linejoin', 'round');
  s.setAttribute('aria-hidden', 'true');
  for (const d of [].concat(paths)) { const p = document.createElementNS(SVGNS, 'path'); p.setAttribute('d', d); s.append(p); }
  return s;
}
const IC = {
  pause: 'M8 5v14M16 5v14', play: 'M7 4v16l13-8z', kick: ['M21 12a9 9 0 1 1-3-6.7', 'M21 4v5h-5'],
  check: 'M20 6 9 17l-5-5', warn: ['M12 9v4', 'M12 17h.01', 'M10.3 3.9 1.8 18a2 2 0 0 0 1.7 3h17a2 2 0 0 0 1.7-3L13.7 3.9a2 2 0 0 0-3.4 0z'],
  bell: ['M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9', 'M10.3 21a1.94 1.94 0 0 0 3.4 0'],
};

/* ---------- vá DOM theo chữ ký, giữ con trỏ khi đang gõ ---------- */
function captureFocus(root) {
  const a = document.activeElement;
  if (!a || !root.contains(a)) return null;
  const k = a.getAttribute('data-fk');
  return k ? { k, s: a.selectionStart, e: a.selectionEnd } : null;
}
function restoreFocus(root, f) {
  if (!f) return;
  const n = root.querySelector('[data-fk="' + CSS.escape(f.k) + '"]');
  if (!n) return;
  n.focus({ preventScroll: true });
  try { if (f.s != null) n.setSelectionRange(f.s, f.e); } catch (e) { /* không phải ô chữ */ }
}
function patch(el, data, render) {
  const sig = JSON.stringify(data);
  if (el._sig === sig) return;
  el._sig = sig;
  const f = captureFocus(el);
  el.replaceChildren();
  add(el, render(data));
  restoreFocus(el, f);
}
function keyed(container, items, keyOf, render) {
  const old = new Map();
  for (const c of Array.from(container.children)) if (c._key != null) old.set(c._key, c);
  const want = items.map((it) => {
    const k = keyOf(it), sig = JSON.stringify(it);
    let el = old.get(k);
    if (!el || el._sig !== sig) {
      const f = el ? captureFocus(el) : null;
      const n = render(it); n._key = k; n._sig = sig;
      if (el) { el.replaceWith(n); restoreFocus(n, f); }
      el = n;
    }
    old.delete(k);
    return el;
  });
  for (const el of old.values()) el.remove();
  want.forEach((el, i) => { if (container.children[i] !== el) container.insertBefore(el, container.children[i] || null); });
}

/* ---------- định dạng ---------- */
const pad = (n) => String(n).padStart(2, '0');
function nowS() { return S.state ? S.state.now + Math.round((Date.now() - S.fetchedAt) / 1000) : Math.round(Date.now() / 1000); }
function hhmm(ts) { if (!ts) return '–'; const d = new Date(ts * 1000); return pad(d.getHours()) + ':' + pad(d.getMinutes()); }
function hhmmss(ts) { if (!ts) return '–'; const d = new Date(ts * 1000); return hhmm(ts) + ':' + pad(d.getSeconds()); }
function sameDay(ts) { const a = new Date(ts * 1000), b = new Date(nowS() * 1000); return a.toDateString() === b.toDateString(); }
function whenS(ts) { if (!ts) return '–'; const d = new Date(ts * 1000); return sameDay(ts) ? hhmm(ts) : pad(d.getDate()) + '/' + pad(d.getMonth() + 1) + ' ' + hhmm(ts); }
function dur(s) {
  s = Math.max(0, Math.round(+s || 0));
  if (s < 60) return s + ' giây';
  const m = Math.floor(s / 60); if (m < 60) return m + ' phút';
  const hh = Math.floor(m / 60), mm = m % 60; if (hh < 24) return hh + ' giờ' + (mm ? ' ' + mm + ' phút' : '');
  const d = Math.floor(hh / 24), r = hh % 24; return d + ' ngày' + (r ? ' ' + r + ' giờ' : '');
}
function fmtK(n) {
  n = +n || 0;
  const f = (x, u) => x.toFixed(1).replace('.', ',').replace(/,0$/, '') + u;
  if (n < 1000) return String(n);
  if (n < 1e6) return f(n / 1000, 'k');
  return f(n / 1e6, 'M');
}
function cut(s, n) { s = String(s == null ? '' : s); return s.length > n ? s.slice(0, n - 1).trimEnd() + '…' : s; }
function stripDash(s) { return String(s || '').replace(/^\s*-\s+/, ''); }
/* vai của izi-company (việc <app>.ops|infra|brand|hr): hq.py gửi role_label; tên team hiển thị kèm vai.
   Nhân viên do HR tuyển (việc <app>.<vai>, team izi-staff): role_label = cột Tên của company/STAFF.md */
const ROLE_LABEL = { ops: 'Platform Ops', infra: 'Hạ tầng', brand: 'Thương hiệu', hr: 'Nhân sự' };
function teamLabel(j) {
  const r = j && (j.role_label || ROLE_LABEL[j.role] || (j.team === 'izi-company' && ROLE_LABEL[j.kind]));
  return r ? ((j.team === 'izi-staff' ? 'izi-staff' : 'izi-company') + ' · ' + r) : (j && j.team) || '';
}
const WHO_COLORS = ['#F5C76A', '#9DBBFF', '#86EFAC', '#F0ABFC', '#FDBA74', '#67E8F9'];
function whoColor(who) {
  if (who === 'anh') return '#F5B544';
  let x = 0; for (const ch of String(who)) x = (x * 31 + ch.codePointAt(0)) >>> 0;
  return WHO_COLORS[x % WHO_COLORS.length];
}
function jobTone(j) {
  if (!j) return { cls: 't-idle', label: '—' };
  if (j.status === 'RUNNING') return { cls: 't-run', label: 'Đang chạy' };
  if (j.status === 'STALE') return { cls: 't-human', label: 'Quá hạn' };
  if (j.exit === 0) return { cls: 't-done', label: 'Xong' };
  if (j.exit == null) return { cls: 't-idle', label: 'Đã thoát' };
  if (j.exit === 143) return { cls: 't-idle', label: 'Đã dừng' };
  return { cls: 't-dead', label: 'Chết · mã ' + j.exit };
}
const alive = (j) => j && (j.status === 'RUNNING' || j.status === 'STALE');
// 143 = dừng bằng `company.sh stop` (anh bấm Dừng, hoặc điều phối dừng việc quá hạn): không phải việc chết
const dead = (j) => j && j.status === 'EXITED' && j.exit != null && j.exit !== 0 && j.exit !== 143;
function pill(cls, label, blink) { return h('span', { class: 'pill ' + cls }, h('span', { class: 'dot' + (blink ? ' blink' : '') }), label); }
function firstField(st) {
  const f = (st && st.fields) || {};
  const k = Object.keys(f)[0];
  return k ? { k, v: f[k] } : null;
}
function agentNames(agents) {
  const seen = {};
  return (agents || []).slice().sort((a, b) => (a.since || 0) - (b.since || 0)).map((a) => {
    const t = String(a.type || 'agent').replace(/^izi-[a-z]+:/, '');
    seen[t] = (seen[t] || 0) + 1;
    return Object.assign({}, a, { name: seen[t] > 1 ? t + '#' + seen[t] : t });
  });
}

/* ---------- markdown đơn giản → phần tử (chữ luôn qua text node) ---------- */
function inline(s) {
  const out = []; const re = /\*\*([^*]+)\*\*|`([^`]+)`|\[([^\]]+)\]\(([^)\s]*)\)/g;
  let i = 0, m;
  s = String(s || '');
  while ((m = re.exec(s))) {
    if (m.index > i) out.push(s.slice(i, m.index));
    if (m[1] != null) out.push(h('strong', { text: m[1] }));
    else if (m[2] != null) out.push(h('code', { text: m[2] }));
    else out.push(h('span', { class: 'md-link', text: m[3] }));
    i = re.lastIndex;
  }
  if (i < s.length) out.push(s.slice(i));
  return out;
}
function md(src) {
  const out = []; let list = null, para = null, table = null;
  const flush = () => { list = null; para = null; table = null; };
  for (const raw of String(src || '').replace(/\r/g, '').split('\n')) {
    const line = raw.replace(/\s+$/, '');
    let m;
    if (!line.trim()) { flush(); continue; }
    if ((m = line.match(/^(#{1,4})\s+(.*)$/))) { flush(); out.push(h('h3', { class: 'md-h' }, inline(m[2]))); continue; }
    if (/^\s*\|/.test(line)) {
      if (/^\s*\|[\s:|-]+\|?\s*$/.test(line)) continue;
      if (!table) { list = null; para = null; table = h('div', { class: 'md-table' }); out.push(h('div', { class: 'md-tw' }, table)); }
      const cells = line.trim().replace(/^\|/, '').replace(/\|$/, '').split('|');
      table.append(h('div', { class: 'md-tr' }, cells.map((c) => h('span', { class: 'md-td' }, inline(c.trim())))));
      continue;
    }
    if ((m = line.match(/^\s*[-*]\s+(.*)$/))) {
      para = null; table = null;
      if (!list) { list = h('ul'); out.push(list); }
      list.append(h('li', null, inline(m[1])));
      continue;
    }
    if ((m = line.match(/^\s*([a-h])\)\s+(.*)$/))) { flush(); out.push(h('p', { class: 'md-opt' }, h('b', { text: m[1] + ')' }), ' ', inline(m[2]))); continue; }
    if (para) add(para, [h('br'), inline(line.trim())]);
    else { list = null; table = null; para = h('p', null, inline(line.trim())); out.push(para); }
  }
  return out;
}

/* ---------- trạng thái chung ---------- */
const S = {
  state: null, fetchedAt: 0, conn: true, busy: new Set(),
  ui: { inbox: {}, drafts: {}, local: [], tickedAt: 0, focusMsg: null },
  seenInbox: null, prevJobs: null, view: null, favAlert: null, tab: 'home', started: false,
};
function localLog(text) { S.ui.local.unshift({ ts: nowS(), text, who: 'anh' }); S.ui.local.length = Math.min(S.ui.local.length, 20); }
function rerender() { if (S.view && S.view.update) S.view.update(S.state); }

async function getJSON(url) {
  const r = await fetch(url, { cache: 'no-store', headers: { Accept: 'application/json' } });
  if (!r.ok) { const e = new Error('HTTP ' + r.status); e.status = r.status; throw e; }
  return r.json();
}
let pollTimer = null, polling = false, pollAgain = false;
async function pollState() {
  if (polling) { pollAgain = true; return; }
  polling = true; clearTimeout(pollTimer);
  try {
    const st = await getJSON('/api/state');
    S.state = st; S.fetchedAt = Date.now();
    setConn(true);
    onState();
  } catch (e) {
    setConn(false);
  }
  polling = false;
  if (pollAgain) { pollAgain = false; return pollState(); }
  pollTimer = setTimeout(pollState, document.hidden ? 30000 : 3000);
}
function setConn(ok) { S.conn = ok; $('#conn').hidden = ok; }
document.addEventListener('visibilitychange', () => { if (!document.hidden) pollState(); });

function onState() {
  try { notifyOnState(); } catch (e) { /* thông báo không được làm hỏng trang */ }
  titleAndIcon();
  drawTabs();
  rerender();
  emit('state', S.state);
}

/* ---------- POST /api/action ---------- */
async function act(body, opt) {
  opt = opt || {};
  if (opt.key) { S.busy.add(opt.key); rerender(); }
  let res;
  try {
    const r = await fetch('/api/action', {
      method: 'POST', cache: 'no-store',
      headers: { 'Content-Type': 'application/json', 'X-HQ-Token': TOKEN },
      body: JSON.stringify(body),
    });
    try { res = await r.json(); } catch (e) { res = { ok: false, output: 'HTTP ' + r.status }; }
    if (typeof res.ok !== 'boolean') res.ok = r.ok;
  } catch (e) {
    res = { ok: false, output: 'Không gửi được: mất kết nối với Trụ sở.' };
  }
  if (opt.key) S.busy.delete(opt.key);
  if (opt.toast !== false) toast(res.ok, res.ok ? (opt.okMsg || 'Xong') : (opt.errMsg || 'Không làm được'), res.output || res.error || '');
  rerender();
  pollState();
  return res;
}

/* ---------- toast ---------- */
function toast(ok, title, detail) {
  const box = $('#toasts');
  const t = h('div', { class: 'toast ' + (ok === 'warn' ? 'warn' : ok ? 'ok' : 'err'), role: ok === true ? 'status' : 'alert' },
    icon(ok === true ? IC.check : IC.warn, 16),
    h('div', { class: 'tb' }, h('span', { class: 'tt', text: title }), detail ? h('pre', { text: cut(detail, 600) }) : null),
    h('button', { class: 'x', type: 'button', 'aria-label': 'Đóng thông báo', onclick: () => t.remove() }, '×'));
  box.append(t);
  while (box.children.length > 4) box.firstChild.remove();
  setTimeout(() => t.remove(), 5000);
}

/* ---------- hộp thoại xác nhận (không dùng window.confirm) ---------- */
function ask(o) {
  return new Promise((resolve) => {
    const d = $('#dlg');
    $('#dlg-title').textContent = o.title;
    $('#dlg-text').textContent = o.text || '';
    const ok = $('#dlg-ok');
    ok.textContent = o.ok || 'Đồng ý';
    ok.className = 'btn lg ' + (o.danger ? 'danger-solid' : 'primary');
    d.returnValue = '';
    d.addEventListener('close', () => resolve(d.returnValue === 'ok'), { once: true });
    d.showModal();
  });
}

/* ---------- khung chung ---------- */
function section(title, hint, extraCls) {
  const id = 'h-' + Math.random().toString(36).slice(2, 8);
  const head = h('div', { class: 'sec-h' + (extraCls ? ' ' + extraCls : '') }, h('h2', { id, text: title }), hint ? h('span', { class: 'hint', text: hint }) : null);
  return { el: h('section', { class: 'sec', 'aria-labelledby': id }, head), head };
}
function panel(title, hint, extraCls) {
  const s = section(title, hint);
  s.el.className = 'panel' + (extraCls ? ' ' + extraCls : '');
  return s;
}
function busyBtn(label, key, props) {
  const b = S.busy.has(key);
  props = Object.assign({ type: 'button' }, props || {});
  const ic = props.icon || null, bl = props.busyLabel || 'Đang gửi…';
  delete props.icon; delete props.busyLabel;
  props.class = (props.class || 'btn') + (b ? ' busy' : '');
  if (b) { props.disabled = true; props['aria-busy'] = 'true'; }
  return h('button', props, b ? h('span', { class: 'spin', 'aria-hidden': 'true' }) : ic, b ? bl : label);
}
function jobHref(name) { return '#/job/' + encodeURIComponent(name); }
function focusLater(sel) { setTimeout(() => { const n = document.querySelector(sel); if (n) n.focus(); }, 0); }

/* ---------- hành động dùng chung ---------- */
async function doPause() {
  const st = S.state; if (!st) return;
  if (st.company.status === 'PAUSED') {
    const r = await act({ action: 'resume' }, { key: 'pause', okMsg: 'Công ty chạy tiếp' });
    if (r.ok) localLog('Anh cho công ty chạy tiếp');
    return;
  }
  const yes = await ask({ title: 'Tạm dừng công ty?', text: 'Lượt điều phối tự động sẽ bỏ qua cho tới khi anh bấm Chạy tiếp. Các team đang chạy không bị dừng (muốn dừng việc nào thì bấm Dừng ở thẻ của việc đó).', ok: 'Tạm dừng', danger: true });
  if (!yes) return;
  const r = await act({ action: 'pause' }, { key: 'pause', okMsg: 'Đã tạm dừng công ty' });
  if (r.ok) localLog('Anh tạm dừng công ty');
}
async function doKick() {
  const r = await act({ action: 'kick' }, { key: 'kick', okMsg: 'Đã gọi lượt điều phối' });
  if (r.ok) { S.ui.tickedAt = Date.now(); localLog('Anh bấm Chạy lượt ngay'); rerender(); }
}
async function doStop(name) {
  const yes = await ask({ title: 'Dừng ' + name + '?', text: 'Tiến trình của team sẽ bị dừng ngay. Việc đang dở giữ trong STATE của team; mở lại được bằng nút Mở lại.', ok: 'Dừng việc này', danger: true });
  if (!yes) return;
  const r = await act({ action: 'stop', job: name }, { key: 'stop:' + name, okMsg: 'Đã dừng ' + name });
  if (r.ok) localLog('Anh dừng ' + name);
}
async function doRestart(name) {
  const yes = await ask({ title: 'Mở lại ' + name + '?', text: 'Mở lại việc với đúng thư mục và lệnh cũ. Team đọc STATE rồi làm tiếp.', ok: 'Mở lại ngay' });
  if (!yes) return;
  const r = await act({ action: 'restart', job: name }, { key: 'restart:' + name, okMsg: 'Đã mở lại ' + name });
  if (r.ok) localLog('Anh mở lại ' + name);
}
async function openOffice(slug) {
  if (REMOTE) { toast(false, 'Văn phòng pixel chỉ mở được trên máy Mac', 'Nó chạy ở localhost của máy — từ xa hãy xem thẻ việc ở Trụ sở.'); return; }
  let w = null;
  try { w = window.open('about:blank', '_blank'); } catch (e) { w = null; }
  const r = await act({ action: 'office', slug }, { key: 'office:' + slug, okMsg: 'Đã mở văn phòng pixel' });
  if (r.ok && typeof r.url === 'string' && /^https?:\/\//.test(r.url)) {
    if (w && !w.closed) { try { w.opener = null; } catch (e) { /* bỏ qua */ } w.location.href = r.url; }
    else window.open(r.url, '_blank', 'noopener');
  } else if (w) w.close();
}

/* ---------- log trượt ---------- */
let logTimer = null;
function openLog(name, path) {
  const d = $('#logdlg');
  $('#log-title').textContent = 'Log · ' + (name === 'tick' ? 'lượt điều phối' : name);
  $('#log-path').textContent = path || '';
  const pre = $('#log-text');
  pre.textContent = 'Đang tải…';
  const load = async () => {
    try {
      const r = await getJSON('/api/log?job=' + encodeURIComponent(name) + '&lines=80');
      const atBottom = pre.scrollHeight - pre.scrollTop - pre.clientHeight < 40;
      pre.textContent = r.text || '(log trống)';
      if (atBottom) pre.scrollTop = pre.scrollHeight;
    } catch (e) { pre.textContent = 'Không đọc được log (' + e.message + ').'; }
  };
  clearInterval(logTimer);
  load().then(() => { pre.scrollTop = pre.scrollHeight; });
  logTimer = setInterval(load, 3000);
  d.addEventListener('close', () => clearInterval(logTimer), { once: true });
  d.showModal();
}
$('#log-close').addEventListener('click', () => $('#logdlg').close());

/* =====================================================================
   THÔNG BÁO: tiêu đề tab, favicon, Notification API
   ===================================================================== */
function faviconURL(alert) {
  const svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">'
    + '<rect x="3" y="3" width="58" height="58" rx="14" fill="#1A1F2A" stroke="#343B4C" stroke-width="3"/>'
    + '<text x="30" y="42" font-family="Arial,Helvetica,sans-serif" font-size="25" font-weight="800" text-anchor="middle" fill="#E8ECF4">IZ</text>'
    + (alert ? '<circle cx="50" cy="14" r="12" fill="#F5B544" stroke="#0F1218" stroke-width="4"/>' : '')
    + '</svg>';
  return 'data:image/svg+xml,' + encodeURIComponent(svg);
}
function titleAndIcon() {
  const st = S.state; if (!st) return;
  const n = (st.inbox || []).length;
  const name = (st.company || {}).name || 'công ty';
  document.title = (n > 0 ? '(' + n + ') ' : '') + 'Trụ sở · ' + name;
  const alert = n > 0;
  if (S.favAlert !== alert) { S.favAlert = alert; $('#favicon').href = faviconURL(alert); }
}
function askNotif() {
  if (!('Notification' in window)) return;
  Notification.requestPermission().then((p) => {
    toast(p === 'granted', p === 'granted' ? 'Đã bật thông báo' : 'Chưa bật được thông báo',
      p === 'granted' ? 'Trụ sở báo khi có mục chờ mới hoặc có việc chết.' : 'Trình duyệt đã chặn; bật lại trong cài đặt trang.');
    rerender();
  });
}
function notify(title, body, hash) {
  if (!('Notification' in window) || Notification.permission !== 'granted') return;
  try {
    const n = new Notification(title, { body: cut(body, 180), tag: hash, icon: faviconURL(true) });
    n.onclick = () => { window.focus(); location.hash = hash; n.close(); };
  } catch (e) { /* một số trình duyệt chỉ cho thông báo qua service worker */ }
}
function notifyOnState() {
  const st = S.state;
  const ids = (st.inbox || []).map((i) => i.id);
  if (S.seenInbox) {
    const fresh = (st.inbox || []).filter((i) => !S.seenInbox.has(i.id));
    if (fresh.length) notify('Công ty chờ anh: ' + fresh.map((i) => i.id).join(', '), fresh.map((i) => i.title).join(' · '), '#/inbox/' + encodeURIComponent(fresh[0].id));
  }
  S.seenInbox = new Set(ids);
  const cur = {};
  for (const j of st.jobs || []) cur[j.name] = j.status;
  if (S.prevJobs) {
    for (const j of st.jobs || []) {
      if (dead(j) && S.prevJobs[j.name] && S.prevJobs[j.name] !== 'EXITED')
        notify('Việc chết: ' + j.name + ' (mã ' + j.exit + ')', stripDash(j.state && (j.state.reason || j.state.last_log)) || 'Xem log ở Trụ sở.', jobHref(j.name));
    }
  }
  S.prevJobs = cur;
}

/* =====================================================================
   window.HQ — API chung cho các tab / mảng (docs/hq/CONTROL-SPEC.md §2.3)
   File của mảng (hq-ui/<mảng>.js) bọc toàn bộ trong (function () { 'use strict'; … })();
   và chỉ dùng HQ.* — không khai báo biến toàn cục (trùng tên với core.js là lỗi cú pháp cả trang).
   ===================================================================== */
const TABS = [];       // {id, title, order, href, match, badge, view}
const ROUTES = [];     // route phụ thuộc một tab: {re, tab, view(params)} — chi tiết việc, mục chờ, báo cáo…
const PANELS = {};     // tabId → [{id, order, render(state, ctx)}]
const LISTENERS = {};  // tên sự kiện → [fn]
const noop = () => {};

function emit(ev, arg) {
  for (const fn of (LISTENERS[ev] || []).slice()) { try { fn(arg); } catch (e) { console.error(e); } }
}
function on(ev, fn) { if (typeof fn === 'function') (LISTENERS[ev] || (LISTENERS[ev] = [])).push(fn); }
function off(ev, fn) { const a = LISTENERS[ev]; if (!a) return; const i = a.indexOf(fn); if (i >= 0) a.splice(i, 1); }

/* HQ.tab({id, title, order, href, match, badge, view}) — khai báo (hoặc bổ sung) một tab. Gọi lại cùng id thì
   ghi đè các trường đưa vào. Tab không có trong state.tabs (mảng chưa nạp ở server) thì ẩn — trừ home. */
function tab(def) {
  if (!def || !def.id) return;
  let t = TABS.find((x) => x.id === def.id);
  if (!t) { t = { id: def.id, title: def.id, order: 999, href: '#/' + def.id, match: null, badge: null, view: null }; TABS.push(t); }
  for (const k of Object.keys(def)) if (def[k] !== undefined) t[k] = def[k];
  if (!t.match) t.match = new RegExp('^#/' + t.id.replace(/[^a-z0-9-]/gi, '') + '(?:/|$)');
  TABS.sort((a, b) => (a.order - b.order) || String(a.id).localeCompare(String(b.id)));
  if (S.started) { drawTabs(); if (S.tab === t.id && def.view) route(); }
}
/* HQ.route(RegExp, tabId, view(params)) — route phụ; params = các nhóm bắt được của RegExp (đã decodeURIComponent) */
function addRoute(re, tabId, view) { ROUTES.push({ re, tab: tabId, view }); }
/* HQ.panel(tabId, {id, order, render}) — chèn khối vào cuối một tab khác; HQ.panels(tabId, state, ctx) → [Element].
   render được gọi mỗi lần có state mới: trả về CÙNG một phần tử nếu muốn giữ nguyên (không vẽ lại), null để ẩn.
   (Gọi kiểu cũ HQ.panel(title, hint, cls) vẫn là khung panel của trang — xem box().) */
function panelApi(a, b, c) {
  if (typeof a === 'string' && b && typeof b === 'object' && typeof b.render === 'function') {
    const list = PANELS[a] || (PANELS[a] = []);
    const i = list.findIndex((p) => p.id === b.id);
    const p = { id: b.id || 'p' + list.length, order: b.order != null ? b.order : 100, render: b.render };
    if (i >= 0) list[i] = p; else list.push(p);
    list.sort((x, y) => x.order - y.order);
    rerender();
    return p;
  }
  return panel(a, b, c);
}
function panels(tabId, state, ctx) {
  const out = [];
  for (const p of PANELS[tabId] || []) {
    try { const el = p.render(state, ctx || {}); if (el) { el.dataset.panel = p.id; out.push(el); } }
    catch (e) { console.error('panel ' + p.id, e); }
  }
  return out;
}
/* mountPanels(container, tabId, state, ctx) — đặt các khối của tab vào container, chỉ thay phần tử đổi */
function mountPanels(box, tabId, state, ctx) {
  const els = panels(tabId, state, ctx);
  const cur = Array.from(box.children);
  if (cur.length === els.length && cur.every((x, i) => x === els[i])) return els.length;
  box.replaceChildren(...els);
  return els.length;
}

/* ---------- biểu đồ SVG tự vẽ ---------- */
function svgEl(tag, attrs) {
  const e = document.createElementNS(SVGNS, tag);
  for (const k of Object.keys(attrs || {})) if (attrs[k] != null) e.setAttribute(k, String(attrs[k]));
  return e;
}
/* HQ.spark(values, {w=120, h=28, color, label}) → <svg> đường + chấm cuối; giá trị null/không phải số bị bỏ qua */
function spark(values, o) {
  o = o || {};
  const w = o.w || 120, hh = o.h || 28, pad2 = 3;
  const vals = (values || []).map((v) => (v == null || v === '' || isNaN(+v) ? null : +v));
  const nums = vals.filter((v) => v != null);
  const last = nums.length ? nums[nums.length - 1] : null;
  const s = svgEl('svg', { width: w, height: hh, viewBox: '0 0 ' + w + ' ' + hh, role: 'img', class: 'spark',
    'aria-label': o.label || (last == null ? 'chưa có số liệu' : 'xu hướng, mới nhất ' + last) });
  if (!nums.length) {
    s.append(svgEl('line', { x1: 0, y1: hh - pad2, x2: w, y2: hh - pad2, stroke: 'var(--line)', 'stroke-width': 1, 'stroke-dasharray': '3 3' }));
    return s;
  }
  const min = Math.min(...nums), max = Math.max(...nums), span = max - min || 1;
  const n = vals.length, step = n > 1 ? (w - pad2 * 2) / (n - 1) : 0;
  const pts = [];
  vals.forEach((v, i) => { if (v != null) pts.push([pad2 + i * step, hh - pad2 - ((v - min) / span) * (hh - pad2 * 2)]); });
  if (pts.length === 1) pts[0][0] = w / 2;
  const color = o.color || 'var(--blue)';
  s.append(svgEl('polyline', { points: pts.map((p) => p[0].toFixed(1) + ',' + p[1].toFixed(1)).join(' '), fill: 'none', stroke: color,
    'stroke-width': 1.8, 'stroke-linejoin': 'round', 'stroke-linecap': 'round' }));
  const lp = pts[pts.length - 1];
  s.append(svgEl('circle', { cx: lp[0].toFixed(1), cy: lp[1].toFixed(1), r: 2.6, fill: color }));
  return s;
}
/* HQ.bars(pairs, {w=160, h=8}) → các thanh ngang nhỏ có nhãn: pairs = [[nhãn, giá trị, tối đa?]] hoặc
   [{label|name, value|score, max, color}]; không có tối đa thì so với giá trị lớn nhất */
function bars(pairs, o) {
  o = o || {};
  const rows = (pairs || []).map((p) => Array.isArray(p) ? { label: p[0], value: +p[1] || 0, max: p[2] != null ? +p[2] : null }
    : { label: p.label != null ? p.label : p.name, value: +(p.value != null ? p.value : p.score) || 0, max: p.max != null ? +p.max : null, color: p.color });
  const top = Math.max(1, ...rows.map((r) => r.max || r.value));
  return h('div', { class: 'hqbars', role: 'list' }, rows.map((r) => {
    const max = r.max || top, pct = Math.max(0, Math.min(100, (r.value / max) * 100));
    return h('div', { class: 'hqbar', role: 'listitem', 'aria-label': r.label + ': ' + r.value + (r.max ? '/' + r.max : '') },
      h('span', { class: 'l', text: r.label }),
      h('span', { class: 'tr', style: 'width:' + (o.w || 160) + 'px;height:' + (o.h || 8) + 'px' },
        h('span', { style: 'width:' + pct.toFixed(1) + '%;background:' + (r.color || o.color || (pct >= 70 ? 'var(--green)' : pct >= 50 ? 'var(--amber)' : 'var(--red)')) })),
      h('span', { class: 'v', text: r.max ? r.value + '/' + r.max : String(r.value) }));
  }));
}

/* ---------- HQ.table: bảng sắp được, dưới 640px thành danh sách thẻ ----------
   HQ.table({cols:[{key, title, w, cls, render(row), main, sort(row)}], rows, empty, onRow(row), sortKey: 'key'|'-key'})
   → phần tử; el.update(rows) vẽ lại giữ cách sắp. Cột main (mặc định cột đầu) đậm khi thành thẻ. */
function table(o) {
  const cols = o.cols || [];
  const mainKey = (cols.find((c) => c.main) || cols[0] || {}).key;
  let rows = o.rows || [], sk = o.sortKey || null, dir = 1;
  if (sk && sk[0] === '-') { sk = sk.slice(1); dir = -1; }
  const wrap = h('div', { class: 'hqt-wrap' });
  const val = (c, r) => (c.sort ? c.sort(r) : r[c.key]);
  function cmp(a, b) {
    const c = cols.find((x) => x.key === sk); if (!c) return 0;
    let x = val(c, a), y = val(c, b);
    if (x == null && y == null) return 0; if (x == null) return 1; if (y == null) return -1;
    if (typeof x === 'number' && typeof y === 'number') return (x - y) * dir;
    return String(x).localeCompare(String(y), 'vi', { numeric: true }) * dir;
  }
  function draw() {
    const list = sk ? rows.slice().sort(cmp) : rows;
    const head = h('tr', null, cols.map((c) => h('th', { scope: 'col', class: c.cls || null, style: c.w ? 'width:' + c.w : null,
      'aria-sort': sk === c.key ? (dir > 0 ? 'ascending' : 'descending') : null },
      c.nosort ? h('span', { class: 'th' }, c.title) : h('button', { type: 'button', class: 'th', onclick: () => { if (sk === c.key) dir = -dir; else { sk = c.key; dir = 1; } draw(); } },
        c.title, sk === c.key ? h('span', { class: 'ar', 'aria-hidden': 'true', text: dir > 0 ? '▲' : '▼' }) : null))));
    const body = list.length ? list.map((r) => {
      const tr = h('tr', { class: o.onRow ? 'click' : null, tabindex: o.onRow ? '0' : null },
        cols.map((c) => {
          const v = c.render ? c.render(r) : r[c.key];
          return h('td', { class: [c.cls, c.key === mainKey ? 'main' : ''].filter(Boolean).join(' ') || null, 'data-label': c.title },
            v == null || v === '' ? h('span', { class: 'muted', text: '–' }) : v);
        }));
      if (o.onRow) {
        tr.addEventListener('click', (e) => { if (!e.target.closest('a,button,input,select,textarea')) o.onRow(r); });
        tr.addEventListener('keydown', (e) => { if (e.key === 'Enter' && e.target === tr) o.onRow(r); });
      }
      return tr;
    }) : [h('tr', { class: 'empty-row' }, h('td', { colspan: String(cols.length || 1) }, h('p', { class: 'empty', text: o.empty || 'Không có gì.' })))];
    wrap.replaceChildren(h('table', { class: 'hqt' }, h('thead', null, head), h('tbody', null, body)));
  }
  draw();
  wrap.update = (r) => { rows = r || []; draw(); };
  return wrap;
}

/* ---------- HQ.drawer: khung trượt bên phải (toàn màn dưới 640px), Esc đóng, giữ focus trong khung ----------
   HQ.drawer({title, body: Node|[Node]|chuỗi markdown, actions: [Node], onClose}) → {el, body, close}; HQ.closeDrawer() */
let curDrawer = null;
function drawer(o) {
  o = o || {};
  closeDrawer();
  const tid = 'dw-' + Math.random().toString(36).slice(2, 8);
  const bodyEl = h('div', { class: 'db' }, typeof o.body === 'string' ? h('div', { class: 'md' }, md(o.body)) : o.body);
  const d = h('dialog', { class: 'drawer hqd', 'aria-labelledby': tid },
    h('div', { class: 'dh' }, h('h2', { id: tid, text: o.title || '' }), h('span', { class: 'spacer' }),
      h('button', { class: 'btn outline', type: 'button', onclick: () => d.close() }, 'Đóng')),
    bodyEl,
    o.actions && [].concat(o.actions).filter(Boolean).length ? h('div', { class: 'df' }, o.actions) : null);
  const api = { el: d, body: bodyEl, close: () => { if (d.open) d.close(); } };
  d.addEventListener('close', () => {
    d.remove();
    if (curDrawer === api) curDrawer = null;
    if (o.onClose) { try { o.onClose(); } catch (e) { console.error(e); } }
  });
  // bấm vào nền mờ ngoài khung cũng đóng
  d.addEventListener('click', (e) => { if (e.target === d) { const r = d.getBoundingClientRect(); if (e.clientX < r.left) d.close(); } });
  document.body.append(d);
  curDrawer = api;
  d.showModal();
  return api;
}
function closeDrawer() { if (curDrawer) curDrawer.close(); }

/* ---------- HQ.filters: thanh lọc chip + ô tìm, nhớ lựa chọn theo tab (localStorage, có thể hỏng → bỏ qua) ----------
   HQ.filters({key?, chips:[{key, label, options:[{v, label, n}]}], search:{placeholder}}, value, onChange(value))
   → phần tử; el.value() giá trị hiện tại (đã gộp lựa chọn nhớ được), el.update(chips) vẽ lại số đếm, el.set(value). */
function filters(def, value, onChange) {
  def = def || {};
  const store = 'hq.filters.' + (def.key || S.tab || 'x');
  let v = Object.assign({}, value || {});
  try { const saved = JSON.parse(localStorage.getItem(store) || 'null'); if (saved && typeof saved === 'object') v = Object.assign(v, saved); } catch (e) { /* bỏ qua */ }
  let chips = def.chips || [];
  const save = () => { try { localStorage.setItem(store, JSON.stringify(v)); } catch (e) { /* bỏ qua */ } };
  const fire = () => { save(); if (onChange) onChange(Object.assign({}, v)); };
  const chipBox = h('div', { class: 'hqf-chips' });
  let searchEl = null, tmr = null;
  if (def.search) {
    const sid = 'hqf-' + Math.random().toString(36).slice(2, 8);
    searchEl = h('input', { type: 'search', id: sid, class: 'hqf-q', placeholder: def.search.placeholder || 'Tìm…', value: v.q || '',
      'aria-label': def.search.label || def.search.placeholder || 'Tìm', oninput: (e) => { clearTimeout(tmr); tmr = setTimeout(() => { v.q = e.target.value; fire(); }, 200); } });
  }
  function draw() {
    chipBox.replaceChildren(...chips.map((c) => {
      const opts = c.options || [];
      const cur = v[c.key] == null ? '' : String(v[c.key]);
      const lbl = (o) => o.label + (o.n != null ? ' (' + o.n + ')' : '');
      if (opts.length <= 6) {
        return h('div', { class: 'hqf-g', role: 'group', 'aria-label': c.label },
          h('span', { class: 'lbl', text: c.label }),
          h('div', { class: 'seg' }, opts.map((o) => h('button', { type: 'button', 'aria-pressed': String(cur === String(o.v)),
            onclick: () => { v[c.key] = cur === String(o.v) ? '' : o.v; draw(); fire(); } }, lbl(o)))));
      }
      const sel = h('select', { class: 'hqf-s', 'aria-label': c.label, onchange: (e) => { v[c.key] = e.target.value; fire(); } },
        h('option', { value: '', text: c.label + ': tất cả' }), opts.map((o) => h('option', { value: String(o.v), text: lbl(o) })));
      sel.value = cur;
      return sel;
    }));
  }
  draw();
  const el = h('div', { class: 'hqf', role: 'search' }, chipBox, searchEl);
  el.value = () => Object.assign({}, v);
  el.update = (c) => { chips = c || chips; draw(); };
  el.set = (nv) => { v = Object.assign({}, nv || {}); if (searchEl) searchEl.value = v.q || ''; draw(); save(); };
  return el;
}

/* ---------- HQ.confirmAct: hộp xác nhận có ô nhập → act → toast ----------
   HQ.confirmAct({title, text, danger, ok, fields:[{name, label, type:'text|textarea|checkbox|radio|select', required,
   placeholder, value, options:[{v, label, hint}], hint}], body: (values) => actionBody|null, okMsg, warnRc:[3,4,5]})
   → Promise(kết quả act | null khi huỷ). Mã thoát thuộc warnRc → toast vàng kèm câu của CLI. Mọi hành động NẶNG dùng hàm này. */
function confirmAct(o) {
  o = o || {};
  return new Promise((resolve) => {
    const tid = 'cf-' + Math.random().toString(36).slice(2, 8);
    const inputs = {};
    const fieldEls = (o.fields || []).map((f) => {
      const id = tid + '-' + f.name;
      if (f.type === 'checkbox') {
        inputs[f.name] = h('input', { type: 'checkbox', id, checked: !!f.value });
        return h('label', { class: 'cf-check', for: id }, inputs[f.name], h('span', null, f.label, f.hint ? h('span', { class: 'ms', text: f.hint }) : null));
      }
      if (f.type === 'radio') {
        const fs = h('fieldset', { class: 'modes' }, h('legend', { text: f.label }));
        inputs[f.name] = (f.options || []).map((op, i) => {
          const r = h('input', { type: 'radio', name: id, value: String(op.v), checked: f.value != null ? String(f.value) === String(op.v) : i === 0 });
          fs.append(h('label', { class: 'mode' }, r, h('span', null, h('span', { class: 'ml', text: op.label }), op.hint ? h('span', { class: 'ms', text: op.hint }) : null)));
          return r;
        });
        return fs;
      }
      if (f.type === 'select') {
        inputs[f.name] = h('select', { id, class: 'hqf-s' }, (f.options || []).map((op) => h('option', { value: String(op.v), text: op.label })));
        if (f.value != null) inputs[f.name].value = String(f.value);
        return h('div', { class: 'free' }, h('label', { for: id, class: 'lbl', text: f.label }), inputs[f.name]);
      }
      const tag = f.type === 'textarea' ? 'textarea' : 'input';
      inputs[f.name] = h(tag, { id, class: tag === 'textarea' ? 'textarea' : 'textarea cf-in', rows: tag === 'textarea' ? '3' : null, type: tag === 'input' ? 'text' : null,
        placeholder: f.placeholder || null, maxlength: f.maxlength ? String(f.maxlength) : null, value: f.value || '' });
      return h('div', { class: 'free' }, h('label', { for: id, class: 'lbl', text: f.label + (f.required ? ' (bắt buộc)' : '') }), inputs[f.name],
        f.hint ? h('span', { class: 'lbl', text: f.hint }) : null);
    });
    const err = h('p', { class: 'cf-err', role: 'alert', hidden: true });
    const okBtn = h('button', { class: 'btn lg ' + (o.danger ? 'danger-solid' : 'primary'), type: 'submit' }, o.ok || 'Đồng ý');
    const cancel = h('button', { class: 'btn lg outline', type: 'button', onclick: () => d.close() }, 'Huỷ');
    const form = h('form', { method: 'dialog', class: 'cf-form' },
      h('h2', { id: tid, text: o.title || 'Xác nhận' }),
      o.text ? h('p', { text: o.text }) : null,
      fieldEls, err, h('div', { class: 'row' }, cancel, okBtn));
    const d = h('dialog', { class: 'dlg hq-cf', 'aria-labelledby': tid }, form);
    let result = null, sending = false;
    const values = () => {
      const out = {};
      for (const f of o.fields || []) {
        const x = inputs[f.name];
        if (f.type === 'checkbox') out[f.name] = !!x.checked;
        else if (f.type === 'radio') { const c = x.find((r) => r.checked); out[f.name] = c ? c.value : ''; }
        else out[f.name] = String(x.value || '').trim();
      }
      return out;
    };
    form.addEventListener('submit', async (e) => {
      e.preventDefault();
      if (sending) return;
      const vals = values();
      const miss = (o.fields || []).find((f) => f.required && (vals[f.name] === '' || vals[f.name] === false));
      if (miss) { err.textContent = 'Cần điền: ' + miss.label; err.hidden = false; const x = inputs[miss.name]; (Array.isArray(x) ? x[0] : x).focus(); return; }
      let body;
      try { body = o.body ? o.body(vals) : null; } catch (ex) { err.textContent = String(ex.message || ex); err.hidden = false; return; }
      if (!body) { d.close(); return; }
      sending = true; okBtn.disabled = true; cancel.disabled = true;
      okBtn.replaceChildren(h('span', { class: 'spin', 'aria-hidden': 'true' }), 'Đang gửi…');
      const res = await act(body, { toast: false });
      const warn = (o.warnRc || [3, 4, 5]).includes(res.rc);
      toast(res.ok ? true : warn ? 'warn' : false, res.ok ? (o.okMsg || 'Xong') : warn ? 'Chưa làm được lúc này' : 'Không làm được', res.output || res.error || '');
      result = res;
      d.close();
    });
    d.addEventListener('close', () => { d.remove(); resolve(result); });
    document.body.append(d);
    d.showModal();
    const first = fieldEls.length ? d.querySelector('input:not([type=radio]),textarea,select') : null;
    (first || okBtn).focus();
  });
}

/* ---------- thanh tab ---------- */
function tabEnabled(t) {
  if (t.id === 'home') return true;
  const st = S.state;
  return !!(st && (st.tabs || []).some((x) => x.id === t.id));
}
function drawTabs() {
  const nav = $('#tabs'); if (!nav) return;
  const st = S.state;
  const list = TABS.filter((t) => tabEnabled(t)).map((t) => {
    let b = null;
    if (st && typeof t.badge === 'function') { try { b = t.badge(st); } catch (e) { b = null; } }
    return [t.id, t.title, t.href, typeof b === 'number' && b > 0 ? b : null, S.tab === t.id];
  });
  nav.hidden = list.length < 2;
  patch(nav, list, (rows) => h('div', { class: 'tabs-in' }, rows.map(([id, title, href, b, cur]) =>
    h('a', { class: 'tab' + (cur ? ' on' : ''), href, 'aria-current': cur ? 'page' : null, 'data-tab': id },
      title, b != null ? h('span', { class: 'tbadge', 'aria-label': b + ' cần anh xem', text: String(b) }) : null))));
}
/* tab chưa có trang (file js của mảng chưa nạp) */
function MissingView(t) {
  return { el: h('div', { class: 'wrap' }, h('div', { class: 'band amber' }, icon(IC.warn, 18, 'var(--amber)'),
    h('strong', { text: 'Tab ' + (t ? t.title : '') + ' chưa có trang.' }), h('span', { class: 'sub', text: 'Chạy /company-setup check để chép bản mới của Trụ sở.' }),
    h('a', { href: '#/', text: 'Về Tổng quan →' }))), update: noop };
}
function ErrorView(e) {
  return { el: h('div', { class: 'wrap' }, h('div', { class: 'band red', role: 'alert' }, icon(IC.warn, 18, 'var(--red)'),
    h('strong', { text: 'Trang này lỗi.' }), h('span', { class: 'sub', text: String((e && e.message) || e) }), h('a', { href: '#/', text: 'Về Tổng quan →' }))), update: noop };
}

/* ---------- định tuyến (hash): route phụ → tab theo match → Tổng quan ---------- */
function decodeParam(s) { try { return decodeURIComponent(s); } catch (e) { return s; } }
function parseRoute() {
  const hash = location.hash || '#/';
  for (const r of ROUTES) {
    const m = hash.match(r.re);
    if (m) return { tab: r.tab, view: r.view, params: m.slice(1).map((x) => (x == null ? x : decodeParam(x))) };
  }
  for (const t of TABS) {
    if (t.id === 'home' || !t.match.test(hash)) continue;
    // params = phần sau #/<id>/ tách theo /, từng đoạn decodeURIComponent
    const rest = hash.replace(/^#\/?/, '').split('/').slice(1).filter((x) => x !== '');
    return { tab: t.id, view: t.view || (() => MissingView(t)), params: rest.map(decodeParam) };
  }
  const home = TABS.find((t) => t.id === 'home');
  return { tab: 'home', view: home && home.view ? home.view : () => MissingView(home), params: [] };
}
function route() {
  if (S.view) { try { (S.view.destroy || S.view.unmount || noop).call(S.view); } catch (e) { console.error(e); } }
  closeDrawer();
  const r = parseRoute();
  S.tab = r.tab;
  let v;
  try { v = r.view(r.params) || ErrorView('trang không trả về gì'); } catch (e) { console.error(e); v = ErrorView(e); }
  S.view = v;
  $('#view').replaceChildren(v.el);
  drawTabs();
  window.scrollTo(0, 0);
  if (S.state && v.update) v.update(S.state);
  if (v.mounted) v.mounted();
}

/* ---------- các tab chuẩn: thứ tự và tên; trang do file của mảng khai (HQ.tab cùng id) ---------- */
[['ideas', 'Ý tưởng', 10], ['dev', 'Dev', 20], ['mkt', 'Marketing', 30], ['staff', 'Nhân sự', 40], ['history', 'Nhật ký', 50], ['settings', 'Cài đặt', 60]]
  .forEach(([id, title, order]) => tab({ id, title, order }));

window.HQ = {
  // đã có, chỉ chuyển chỗ
  h, add, icon, IC, md, inline, cut, dur, fmtK, hhmm, hhmmss, whenS, nowS, pill, toast, ask, act, getJSON, busyBtn, section,
  box: panel, keyed, patch, jobHref, jobTone, teamLabel, alive, dead, stripDash, whoColor, agentNames, firstField, focusLater,
  openLog, openOffice, doStop, doRestart, localLog, rerender,
  // mới
  on, off, tab, route: addRoute, panel: panelApi, panels, mountPanels, spark, bars, table, drawer, closeDrawer, filters, confirmAct,
  get state() { return S.state; },
  get tabId() { return S.tab; },
};

function start() {
  S.started = true;
  window.addEventListener('hashchange', route);
  route();
  pollState();
}
/* các file trang khác (home.js, mảng) nạp sau core.js: đợi trang nạp xong mới định tuyến */
if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start);
else setTimeout(start, 0);

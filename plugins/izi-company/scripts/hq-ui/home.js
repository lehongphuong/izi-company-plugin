'use strict';
/* =====================================================================
   Trụ sở izi-company — home.js: tab Tổng quan (màn Trụ sở, chi tiết việc, chi tiết mục chờ, báo cáo ngày, xem file,
   khối Nhân sự / cổng G7 của HR). Dùng hạ tầng của core.js (nạp trước).
   ===================================================================== */
const KIND = { G1: 'Cổng G1 · chọn ý tưởng', G4: 'Cổng G4 · nộp store', G5: 'Cổng G5 · chi tiền', G6: 'Cổng G6 · ngày 30', G7: 'Cổng G7 · Tuyển nhân sự', H: 'Việc chỉ người làm được' };
/* G7 b) "tuyển nhưng sửa": bắt buộc ghi điều cần sửa → trả lời `b — <ghi chú>` */
function needsNote(it, key) { return !!it && it.kind === 'G7' && key === 'b'; }
function fileHref(path) { return '#/file/' + encodeURIComponent(path); }
/* trạng thái nhân viên → màu: thử việc vàng, chính thức xanh, tạm nghỉ/nghỉ xám */
function staffTone(st) { return st === 'chính thức' ? 't-run' : st === 'thử việc' ? 't-human' : 't-idle'; }
const REQ_ENDED = /^(đã tuyển\b|dùng\b|không tuyển)/;
function reqTone(st) {
  st = String(st || '');
  if (/^chờ G7/.test(st)) return 't-human';
  if (/^đã tuyển/.test(st)) return 't-run';
  if (/^duyệt/.test(st)) return 't-done';
  if (REQ_ENDED.test(st)) return 't-idle';
  return 't-done';
}
/* mục TAY có `Trong lúc chờ:` = CEO đã cho phương án dự phòng chạy, công ty không đứng chờ */
function nbChip(it) {
  return it && it.meanwhile ? h('span', { class: 'ic-nb', title: 'Trong lúc chờ: ' + it.meanwhile, text: 'không chặn' }) : null;
}
function uiI(id) { return S.ui.inbox[id] || (S.ui.inbox[id] = { expanded: false, confirm: null, free: false, note: null, sentAt: 0, sentAnswer: '' }); }
async function sendAnswer(id, answer) {
  const r = await act({ action: 'answer', id, answer }, { key: 'answer:' + id, okMsg: 'Đã gửi trả lời ' + id });
  const u = uiI(id);
  if (r.ok) {
    u.sentAt = Date.now(); u.sentAnswer = answer; u.confirm = null; u.free = false; u.note = null;
    S.ui.drafts['free:' + id] = ''; S.ui.drafts['note:' + id] = '';
    localLog('Anh trả lời ' + id + ': ' + answer);
  }
  rerender();
  return r;
}

/* =====================================================================
   GIAO VIỆC CHO CEO — mục ORDERS của việc `company` (company.sh ceo); gửi xong Trụ sở gọi lượt điều phối ngay,
   CEO làm ở Bước 2 rồi ghi `[XONG <ngày>: <trả lời>]` → hiện ngay dưới lời giao.
   ===================================================================== */
const CEO_ST = { open: ['Đang chờ CEO đọc ở lượt điều phối…', 'wait'], done: ['CEO', 'ok'], void: ['Hết hiệu lực', 'void'] };
function ceoBox() {
  const s = section('Giao việc cho CEO', 'gửi là CEO chạy lượt ngay · trả lời hiện ở dưới');
  s.el.id = 'giao-ceo';
  const ta = h('textarea', { class: 'textarea', id: 'ceo-text', rows: '3', maxlength: '2000', 'data-fk': 'ceo',
    placeholder: 'Ví dụ: tuần này dồn sức đưa vao-ca lên store, tạm dừng scout · hoặc hỏi: sao geomsu-jlpt chưa có video nào?',
    value: S.ui.drafts.ceo || '', oninput: (e) => { S.ui.drafts.ceo = e.target.value; },
    onkeydown: (e) => { if (e.key === 'Enter' && (e.metaKey || e.ctrlKey)) { e.preventDefault(); send(); } } });
  const btnBox = h('div', { class: 'ceo-act' });
  const list = h('div', { class: 'msgs' });
  add(s.el, [h('div', { class: 'panel ceo' },
    h('label', { for: 'ceo-text', class: 'lbl', text: 'Việc giao, câu hỏi hoặc định hướng cho cả công ty (tối đa 2000 ký tự · ⌘↵ để gửi)' }),
    ta, btnBox, list)]);
  async function send() {
    const text = (ta.value || '').trim();
    if (!text) { toast(false, 'Chưa có nội dung', 'Viết việc giao cho CEO vào ô trước khi gửi.'); ta.focus(); return; }
    if (S.busy.has('ceo')) return;
    const r = await act({ action: 'ceo', text }, { key: 'ceo', toast: false });
    if (r.ok) {
      ta.value = ''; S.ui.drafts.ceo = '';
      localLog('Anh giao CEO: ' + cut(text, 80));
      const k = r.kick_rc;
      if (k === 0) toast(true, 'Đã giao CEO', 'Lượt điều phối đang chạy — CEO trả lời ngay dưới ô này.');
      else if (k === 5) toast('warn', 'Đã ghi, nhưng công ty đang tạm dừng', 'Bấm Chạy tiếp thì CEO mới đọc.');
      else toast('warn', 'Đã ghi lời giao', 'CEO đang có lượt khác — lời giao được đọc ngay ở lượt kế.');
    } else toast(false, 'Không gửi được', r.output || r.error || '');
  }
  function update(st) {
    patch(btnBox, S.busy.has('ceo'), (b) => busyBtn('Gửi CEO', 'ceo', { class: 'btn lg primary', onclick: send }));
    const os = st.ceo || [];
    patch(list, os, (os) => {
      if (!os.length) return h('p', { class: 'empty', text: 'Chưa giao gì cho CEO.' });
      return os.map((o) => {
        const [lbl, cls] = CEO_ST[o.status] || CEO_ST.open;
        return h('div', { class: 'msg' },
          h('span', { class: 'lbl', text: o.id + ' · anh giao ' + (o.date || '') }),
          h('span', { class: 'x', text: o.text || '(trống)' }),
          o.status === 'open' ? h('span', { class: 'st wait', text: lbl })
            : h('div', { class: 'ceo-rep ' + cls }, h('span', { class: 'who', text: lbl + (o.result_date ? ' · ' + o.result_date : '') }),
              h('span', { class: 'x', text: o.result || (o.status === 'done' ? 'đã xong' : '') })));
      });
    });
  }
  return { el: s.el, update };
}

/* =====================================================================
   MÀN TRỤ SỞ (#/)
   ===================================================================== */
function HomeView() {
  const top = h('header', { class: 'top' });
  const bands = h('div', { class: 'sec' });
  const tiles = h('div', { class: 'tiles', 'aria-label': 'Số chính của các tab' });
  const extraBox = h('div', { class: 'sec hq-panels' });
  const inbox = section('Chờ anh', 'bấm là gửi, điều phối chạy lượt ngay, không chờ 30 phút', 'amber');
  const inboxGrid = h('div', { class: 'grid-inbox' });
  const inboxEmpty = h('p', { class: 'empty', text: 'Không có việc nào chờ anh.' });
  add(inbox.el, [inboxGrid, inboxEmpty]);
  const ceo = ceoBox();
  const flow = panel('Dòng chảy', 'mỗi app nằm ở cột giai đoạn của nó · đọc từ PORTFOLIO.md');
  const flowBox = h('div', { class: 'flow-scroll', tabindex: '0', role: 'region', 'aria-label': 'Bảng dòng chảy (cuộn ngang được)' });
  flow.el.append(flowBox);
  const run = section('Team đang chạy', 'sự kiện mới nhất từ transcript của từng phiên, cập nhật mỗi 5 giây');
  const jobsBox = h('div', { class: 'jobs' });
  const jobsEmpty = h('p', { class: 'empty', text: 'Không có team nào đang chạy.' });
  add(run.el, [jobsBox, jobsEmpty]);
  run.el.id = 'team-dang-chay';
  const logP = panel('Nhật ký điều phối');
  const logBox = h('ol', { class: 'loglist' }); logP.el.append(logBox);
  const doneP = panel('Vừa xong'); const doneBox = h('div', { class: 'sec', style: 'gap:10px' }); doneP.el.append(doneBox);
  const ordP = panel('Lời dặn cho lượt sau'); const ordBox = h('div', { class: 'sec', style: 'gap:8px' }); ordP.el.append(ordBox);
  const repP = panel('Báo cáo ngày'); const repBox = h('div', { class: 'rep' }); repP.el.append(repBox);
  const staffP = panel('Nhân sự', 'agent do HR tuyển · company/STAFF.md'); const staffBox = h('div', { class: 'sec', style: 'gap:10px' }); staffP.el.append(staffBox);
  const el = h('div', null, top,
    h('div', { class: 'wrap' }, bands, tiles,
      h('div', { class: 'cols' },
        h('main', { class: 'main', id: 'main' }, inbox.el, ceo.el, flow.el, run.el, extraBox),
        h('aside', { class: 'side', 'aria-label': 'Nhật ký và báo cáo' }, logP.el, doneP.el, staffP.el, ordP.el, repP.el))));

  /* 4 sự kiện mới nhất cho từng thẻ việc */
  const feeds = {};
  let feedsStarted = false;
  async function refreshFeeds() {
    if (document.hidden || !S.state) return;
    const names = shownJobs(S.state).map((j) => j.name);
    await Promise.all(names.map(async (n) => {
      try {
        const f = await getJSON('/api/feed?job=' + encodeURIComponent(n) + '&limit=4');
        feeds[n] = { events: (f.events || []).slice(-4).reverse(), tokens: f.tokens || null, agents: f.agents || null };
      } catch (e) { /* giữ cái cũ */ }
    }));
    update();
  }
  const feedTimer = setInterval(refreshFeeds, 5000);

  function update() {
    const st = S.state; if (!st) return;
    if (!feedsStarted) { feedsStarted = true; refreshFeeds(); }
    patch(top, topVM(st), renderTop);
    patch(bands, bandsVM(st), renderBands);
    const tv = tilesVM(st);
    patch(tiles, tv, renderTiles);
    tiles.hidden = !tv.length;
    extraBox.hidden = !mountPanels(extraBox, 'home', st, { tab: 'home' });
    const items = (st.inbox || []).map((it) => ({ it, ui: Object.assign({}, uiI(it.id)), busy: S.busy.has('answer:' + it.id) }));
    keyed(inboxGrid, items, (x) => x.it.id, renderInboxCard);
    inboxEmpty.hidden = items.length > 0;
    ceo.update(st);
    patch(flowBox, flowVM(st), renderFlow);
    const jobs = shownJobs(st).map((j) => jobVM(j, feeds[j.name]));
    keyed(jobsBox, jobs, (x) => x.name, renderJobCard);
    jobsEmpty.hidden = jobs.length > 0;
    patch(logBox, logVM(st), renderLog);
    const done = (st.jobs || []).filter((j) => j.status === 'EXITED' && j.exit === 0).slice(0, 4)
      .map((j) => ({ name: j.name, t: whenS(j.end), last: stripDash(j.state && j.state.last_log) }));
    doneP.el.hidden = !done.length;
    patch(doneBox, done, (d) => d.map((x) => h('div', { class: 'done-i' },
      h('div', { class: 'r1' }, h('a', { href: jobHref(x.name), text: x.name }), h('span', { class: 'lbl', text: x.t })),
      x.last ? h('span', { class: 'r2', text: x.last }) : null)));
    const ords = (st.orders || []).filter((o) => o.job !== 'company');
    ordP.el.hidden = !ords.length;
    patch(ordBox, ords, (os) => os.map((o) => h('div', { class: 'order' },
      h('div', { class: 'r1' }, h('span', { class: 'code', text: o.id }), h('span', { class: 'mono', text: o.job }), h('span', { text: o.date })),
      h('span', { class: 'x', text: o.text }))));
    patch(repBox, st.report || null, renderReportHead);
    const sv = staffVM(st);
    if (sv) sv.compact = (st.tabs || []).some((t) => t.id === 'staff');   // có tab Nhân sự → khối này chỉ còn một dòng
    staffP.el.hidden = !sv;
    patch(staffBox, sv, (x) => (x ? renderStaff(x) : null));
  }
  return { el, update, unmount() { clearInterval(feedTimer); } };
}

function topVM(st) {
  const now = nowS(), c = st.company || {}, sch = st.schedule || {}, tk = sch.tick || null, ch = st.chrome;
  let next;
  if (c.status === 'PAUSED') next = { t: 'Lịch: tạm dừng', c: 'warn' };
  else if (!sch.cron) next = { t: 'Lịch tự động: tắt', c: '' };
  else if (sch.next_eta) {
    const m = Math.round((sch.next_eta - now) / 60);
    next = { t: m > 0 ? 'Lượt kế ' + hhmm(sch.next_eta) + ' · còn ' + m + ' phút' : 'Lượt kế: sắp chạy', c: '' };
  } else next = { t: 'Lịch tự động: bật · chưa có lượt', c: '' };
  let tick = null;
  if (tk && tk.running) tick = { t: 'Điều phối đang chạy… ' + dur(now - (tk.start || now)), c: 'ok', blink: true };
  else if (tk && tk.rc != null && tk.rc !== 0) tick = { t: 'Lượt gần nhất lỗi · mã ' + tk.rc + ' · ' + whenS(tk.end || tk.start), c: 'bad' };
  else if (tk && tk.start) tick = { t: 'Lượt gần nhất ' + whenS(tk.start) + (tk.end ? ' · ' + dur(tk.end - tk.start) : '') + ' · ổn', c: '' };
  let chrome = null;
  if (ch) {
    if (!ch.paired) chrome = { t: 'Chrome ' + (ch.profile || '') + ' · chưa ghép', c: 'warn' };
    else if (!ch.running) chrome = { t: 'Chrome đang tắt', c: 'warn' };
    else chrome = { t: 'Chrome ' + (ch.profile || '') + ' · đã ghép · đang mở', c: '' };
  }
  return {
    name: c.name || 'Công ty', ws: (c.workspace || '') + ' · ' + location.host, status: c.status || '?',
    next, tick, chrome, notif: ('Notification' in window) && Notification.permission === 'default',
    bp: S.busy.has('pause'), bk: S.busy.has('kick'),
  };
}
function renderTop(v) {
  const paused = v.status === 'PAUSED';
  const chips = h('div', { class: 'chips' }, h('span', { class: 'chip ' + v.next.c, text: v.next.t }));
  if (v.tick) chips.append(h('a', { class: 'chip ' + v.tick.c, href: '#/job/tick', title: 'Xem lượt điều phối gần nhất' },
    v.tick.blink ? h('span', { class: 'dot blink', style: '--dot:var(--green)' }) : null, v.tick.t));
  if (v.chrome) chips.append(h('span', { class: 'chip ' + v.chrome.c, text: v.chrome.t }));
  return [
    h('div', { class: 'brand' }, h('div', { class: 'logo', 'aria-hidden': 'true', text: 'IZ' }),
      h('div', null, h('h1', { class: 'brand-t', text: v.name + ' · Trụ sở' }), h('div', { class: 'brand-s', text: v.ws }))),
    pill(v.status === 'RUNNING' ? 't-run' : paused ? 't-human' : 't-idle', v.status === 'RUNNING' ? 'ĐANG CHẠY' : paused ? 'TẠM DỪNG' : v.status),
    chips,
    h('div', { class: 'actions' },
      v.notif ? h('button', { class: 'btn outline', type: 'button', onclick: askNotif }, icon(IC.bell), 'Bật thông báo') : null,
      busyBtn(paused ? 'Chạy tiếp' : 'Tạm dừng', 'pause', { class: 'btn lg ghost', onclick: doPause, icon: icon(paused ? IC.play : IC.pause) }),
      busyBtn('Chạy lượt ngay', 'kick', { class: 'btn lg primary', onclick: doKick, icon: icon(IC.kick), busyLabel: 'Đang gọi…' })),
  ];
}
/* ---------- hàng ô số: state.summary của các mảng; ô của mảng chưa có thì ẩn ---------- */
function tilesVM(st) {
  const sm = st.summary || {}, out = [];
  const num = (x) => (typeof x === 'number' && isFinite(x) ? x : null);
  const tabOn = (id) => (st.tabs || []).some((t) => t.id === id);
  const I = sm.ideas || {}, D = sm.dev || {}, M = sm.mkt || {};
  if (num(I.worth) != null) out.push({ l: 'Ý tưởng đáng xem', v: String(I.worth), s: 'KEEP / đã kiểm chứng, chưa duyệt' + (num(I.total) != null ? ' · ' + I.total + ' thẻ' : ''), href: tabOn('ideas') ? '#/ideas' : null, warn: I.worth > 0 });
  if (num(D.bugs_open) != null) out.push({ l: 'Bug mở', v: (num(D.bugs_hot) || 0) + ' / ' + D.bugs_open, s: 'urgent + high / tổng', href: tabOn('dev') ? '#/dev' : null, warn: (D.bugs_hot || 0) > 0 });
  if (num(M.queue) != null) out.push({ l: 'Bài chờ duyệt', v: String(M.queue), s: 'marketing' + (num(M.channels_connected) != null ? ' · ' + M.channels_connected + ' kênh đã nối' : ''), href: tabOn('mkt') ? '#/mkt' : null, warn: M.queue > 0 });
  // chưa có mảng nào gửi số → không hiện hàng ô (Team đang chạy đã có ngay bên dưới)
  if (out.length) {
    const n = (st.jobs || []).filter(alive).length;
    out.push({ l: 'Việc đang chạy', v: String(n), s: n ? 'xem Team đang chạy ↓' : 'không có team nào chạy', scroll: 'team-dang-chay' });
  }
  return out;
}
function renderTiles(rows) {
  return rows.map((x) => {
    const inner = [h('span', { class: 'lbl', text: x.l }), h('span', { class: 'v', text: x.v }), x.s ? h('span', { class: 's', text: x.s }) : null];
    const cls = 'stat tile' + (x.warn ? ' warn' : '');
    if (x.scroll) return h('button', { class: cls, type: 'button', onclick: () => { const n = document.getElementById(x.scroll); if (n) n.scrollIntoView({ behavior: 'smooth', block: 'start' }); } }, inner);
    return x.href ? h('a', { class: cls, href: x.href }, inner) : h('div', { class: cls }, inner);
  });
}
function bandsVM(st) {
  const n = (st.inbox || []).length;
  const running = (st.jobs || []).some((j) => j.status === 'RUNNING');
  const tk = (st.schedule || {}).tick || {};
  const ticked = S.ui.tickedAt && Date.now() - S.ui.tickedAt < 120000 ? hhmm(Math.round(S.ui.tickedAt / 1000)) : null;
  return { n, running, paused: (st.company || {}).status === 'PAUSED', ticked, tickRunning: !!tk.running };
}
function renderBands(v) {
  const out = [];
  if (v.ticked) out.push(h('div', { class: 'band green', role: 'status' }, icon(IC.check, 18, 'var(--green)'),
    h('strong', { text: 'Đã gọi lượt điều phối lúc ' + v.ticked + '.' }),
    h('span', { class: 'sub', text: v.tickRunning ? 'Điều phối đang chạy, kết quả sẽ hiện ở Nhật ký bên phải.' : 'Kết quả hiện ở Nhật ký bên phải.' }),
    h('a', { href: '#/job/tick', text: 'Xem lượt này →' })));
  if (v.paused) out.push(h('div', { class: 'band amber' }, icon(IC.pause, 18, 'var(--amber)'),
    h('strong', { text: 'Công ty đang tạm dừng.' }), h('span', { class: 'sub', text: 'Lượt điều phối tự động không chạy cho tới khi anh bấm Chạy tiếp.' })));
  if (v.n) out.push(h('div', { class: 'band amber' }, icon(IC.warn, 18, 'var(--amber)'),
    h('strong', { text: 'Công ty đang chờ anh ' + v.n + ' việc.' }),
    h('span', { class: 'sub', text: v.running ? 'Các việc khác vẫn chạy.' : 'Cả công ty đang đứng yên chờ anh.' })));
  return out;
}

/* ---------- thẻ Chờ anh ---------- */
function optLabel(o) { return o.key + ') ' + cut(o.label, 60); }
function answerText(it, ans) {
  const o = (it.options || []).find((x) => x.key === ans);
  return o ? ans + ' — ' + cut(o.label, 80) : ans;
}
function renderInboxCard(x) {
  const it = x.it, u = x.ui, id = it.id;
  const sent = u.sentAt || it.answer != null;
  const card = h('article', { class: 'card icard' + (sent ? ' sent' : ''), 'aria-label': id + ': ' + it.title });
  const lines = String(it.body || '').split('\n').filter((l) => l.trim());
  const short = lines.length > 3;
  add(card, [
    h('div', { class: 'irow' }, h('span', { class: 'code', text: id }), h('span', { class: 'ikind', text: KIND[it.kind] || it.kind }),
      nbChip(it), h('span', { class: 'age', text: 'chờ ' + dur(it.age_s) })),
    h('h3', { class: 'ititle', text: it.title }),
    h('div', { class: 'ibody md' }, md(u.expanded || !short ? it.body : lines.slice(0, 3).join('\n'))),
    short ? h('button', { class: 'linkbtn', type: 'button', 'aria-expanded': String(!!u.expanded),
      onclick: () => { uiI(id).expanded = !u.expanded; rerender(); } }, u.expanded ? 'Thu gọn' : 'Xem hết (' + lines.length + ' dòng)') : null,
    h('div', { class: 'imeta', text: 'App: ' + (it.app || '–') + ' · Team: ' + (it.team || '–') }),
  ]);
  if (sent) {
    const ans = u.sentAt ? u.sentAnswer : it.answer;
    card.append(h('div', { class: 'sentline', role: 'status' }, icon(IC.check, 16, 'var(--green)'),
      h('span', { text: (u.sentAt ? 'Đã gửi: ' : 'Đã trả lời: ') + answerText(it, ans) + (u.sentAt ? ' · điều phối đang chạy lượt' : ' · chờ điều phối xử lý') })));
  } else if (u.confirm) {
    card.append(confirmBox(id, u.confirm, x.busy, () => { uiI(id).confirm = null; rerender(); }));
  } else if (u.free) {
    card.append(freeBox(id));
  } else if (u.note) {
    card.append(noteBox(id, u.note));
  } else {
    const opts = h('div', { class: 'opts', role: 'group', 'aria-label': 'Chọn trả lời cho ' + id });
    for (const o of it.options || []) {
      const rec = o.key === it.recommended;
      opts.append(h('button', { class: 'btn opt' + (rec ? ' primary' : ''), type: 'button', title: o.key + ') ' + o.label,
        onclick: needsNote(it, o.key)
          ? () => { uiI(id).note = { key: o.key, label: o.label }; rerender(); focusLater('[data-fk="note:' + id + '"]'); }
          : () => { uiI(id).confirm = { answer: o.key, label: o.label }; rerender(); focusLater('[data-fk="ok:' + id + '"]'); } },
        optLabel(o), rec ? h('span', { class: 'ic-rec', text: 'em khuyên' }) : null));
    }
    if (!(it.options || []).length) opts.append(h('button', { class: 'btn opt primary', type: 'button',
      onclick: () => { uiI(id).confirm = { answer: 'xong', label: 'đã làm xong' }; rerender(); focusLater('[data-fk="ok:' + id + '"]'); } }, 'Đã làm xong'));
    opts.append(h('button', { class: 'btn opt', type: 'button', 'aria-expanded': 'false',
      onclick: () => { uiI(id).free = true; rerender(); focusLater('[data-fk="free:' + id + '"]'); } }, 'Trả lời khác…'));
    card.append(opts);
  }
  if (it.detail) card.append(h('a', { class: 'more', href: fileHref(it.detail), title: it.detail }, it.kind === 'G7' ? 'Chi tiết hồ sơ tuyển (' + it.detail.replace(/^.*\//, '') + ') →' : 'Chi tiết →'));
  card.append(h('a', { class: 'more', href: '#/inbox/' + encodeURIComponent(id) }, it.kind === 'G1' && (it.ideas || []).length ? 'So sánh ' + it.ideas.length + ' thẻ ý tưởng →' : 'Xem chi tiết →'));
  return card;
}
/* ô ghi chú cho lựa chọn cần kèm lời (G7 b): gửi `b — <ghi chú>` sau bước xác nhận như mọi trả lời */
function noteBox(id, n) {
  const key = 'note:' + id, tid = 'note-' + id;
  const ta = h('textarea', { class: 'textarea', id: tid, rows: '3', maxlength: '990', 'data-fk': key,
    placeholder: 'Ví dụ: chỉ nhận lô ≤ 50 mục, thêm bước đối chiếu từ điển trước khi nộp', value: S.ui.drafts[key] || '',
    oninput: (e) => { S.ui.drafts[key] = e.target.value; } });
  return h('div', { class: 'free' },
    h('label', { for: tid, class: 'lbl', text: n.key + ') ' + cut(n.label, 80) + ' — ghi điều cần sửa (bắt buộc)' }), ta,
    h('div', { class: 'opts' },
      h('button', { class: 'btn lg primary', type: 'button', onclick: () => {
        const v = (S.ui.drafts[key] || '').replace(/\s+/g, ' ').trim();
        if (!v) { toast(false, 'Chưa ghi điều cần sửa', 'Lựa chọn ' + n.key + ') cần kèm ghi chú cho HR.'); ta.focus(); return; }
        const u = uiI(id); u.note = null; u.confirm = { answer: n.key + ' — ' + v, label: n.label }; rerender(); focusLater('[data-fk="ok:' + id + '"]');
      } }, 'Gửi…'),
      h('button', { class: 'btn lg outline', type: 'button', onclick: () => { uiI(id).note = null; rerender(); } }, 'Huỷ')));
}
function confirmBox(id, c, busy, onCancel) {
  return h('div', { class: 'confirm', role: 'group', 'aria-label': 'Xác nhận gửi trả lời' },
    h('div', { class: 'q' }, 'Gửi trả lời ', h('span', { class: 'code', text: cut(c.answer, 80) }), ' cho ' + id + '?'),
    c.label && c.label !== c.answer ? h('div', { class: 'full', text: c.label }) : null,
    h('div', { class: 'opts' },
      busyBtn('Gửi', 'answer:' + id, { class: 'btn lg primary', 'data-fk': 'ok:' + id, onclick: () => sendAnswer(id, c.answer) }),
      h('button', { class: 'btn lg outline', type: 'button', disabled: busy, onclick: onCancel }, 'Huỷ')));
}
function freeBox(id) {
  const key = 'free:' + id, tid = 'free-' + id;
  const ta = h('textarea', { class: 'textarea', id: tid, rows: '3', maxlength: '1000', 'data-fk': key,
    placeholder: 'Ví dụ: b — test 50 USD trong 7 ngày, dừng nếu CPI > 0,4 USD', value: S.ui.drafts[key] || '',
    oninput: (e) => { S.ui.drafts[key] = e.target.value; } });
  return h('div', { class: 'free' },
    h('label', { for: tid, class: 'lbl', text: 'Trả lời khác cho ' + id + ' (chữ tự do, tối đa 1000 ký tự)' }), ta,
    h('div', { class: 'opts' },
      h('button', { class: 'btn lg primary', type: 'button', onclick: () => {
        const v = (S.ui.drafts[key] || '').replace(/\s+/g, ' ').trim();
        if (!v) { toast(false, 'Chưa có nội dung trả lời'); ta.focus(); return; }
        const u = uiI(id); u.free = false; u.confirm = { answer: v, label: '' }; rerender(); focusLater('[data-fk="ok:' + id + '"]');
      } }, 'Gửi…'),
      h('button', { class: 'btn lg outline', type: 'button', onclick: () => { uiI(id).free = false; rerender(); } }, 'Huỷ')));
}

/* ---------- Dòng chảy ---------- */
const STAGES = ['Scout', 'Spec', 'Setup', 'Build', 'QA', 'Phát hành', 'Chờ store', 'Live', 'Kết thúc'];
const STAGE_OF = { spec: 1, t0: 1, setup: 2, build: 3, qa: 4, release: 5, 'store-wait': 6, live: 7 };
function toneFor(name, st, stateStatus) {
  const jobs = (st.jobs || []).filter((j) => j.app === name);
  if (jobs.some(alive)) return 't-run';
  if (stateStatus === 'NEED_HUMAN' || jobs.some((j) => j.state && j.state.status === 'NEED_HUMAN')) return 't-human';
  const last = jobs.filter((j) => j.status === 'EXITED').sort((a, b) => (b.end || 0) - (a.end || 0))[0];
  if (dead(last)) return 't-dead';
  return 't-idle';
}
function linkFor(name, st) {
  const jobs = (st.jobs || []).filter((j) => j.app === name);
  const j = jobs.find(alive) || jobs.slice().sort((a, b) => (b.end || b.start || 0) - (a.end || a.start || 0))[0];
  return j ? jobHref(j.name) : null;
}
function flowVM(st) {
  const cols = STAGES.map(() => []);
  for (const lab of st.labs || []) {
    const s = lab.state || {}, f = firstField(s);
    const step = f ? f.v : (s.status || '');
    cols[0].push({ n: lab.name, s: (lab.track ? lab.track + ' · ' : '') + (s.status === 'NEED_HUMAN' ? 'chờ anh · ' : '') + step,
      tone: toneFor(lab.name, st, s.status), href: linkFor(lab.name, st) });
  }
  for (const it of st.inbox || []) if (it.kind === 'G1') cols[1].push({ n: it.id, s: 'chờ anh chọn ý tưởng', tone: 't-human', href: '#/inbox/' + encodeURIComponent(it.id) });
  for (const ap of st.portfolio || []) {
    const i = STAGE_OF[ap.stage] != null ? STAGE_OF[ap.stage] : 8;
    let s = ap.next || '';
    if (ap.stage === 'build' || ap.stage === 'qa') {
      const f = ap.features || {}, b = ap.bugs || {};
      const total = (f.merged || 0) + (f.doing || 0) + (f.todo || 0);
      const parts = [];
      if (total) parts.push((f.merged || 0) + '/' + total + ' tính năng');
      const open = (b.urgent || 0) + (b.high || 0) + (b.medium || 0) + (b.low || 0);
      if (open || ap.stage === 'qa') parts.push('bug ' + (b.urgent || 0) + 'U ' + (b.high || 0) + 'H ' + (b.medium || 0) + 'M');
      if (parts.length) s = parts.join(' · ');
    } else if (ap.stage === 'live') s = 'phát hành ' + (ap.release && ap.release !== '-' ? ap.release : '?');
    else if (i === 8) s = ap.stage + (ap.next ? ' · ' + ap.next : '');
    cols[i].push({ n: ap.slug, s: cut(s, 70), tone: toneFor(ap.slug, st, null), href: linkFor(ap.slug, st) });
  }
  return cols;
}
function renderFlow(cols) {
  return h('div', { class: 'flow' }, cols.map((items, i) => h('div', { class: 'stage' + (items.length ? '' : ' empty-st') },
    h('div', { class: 'stage-h' }, h('span', { text: STAGES[i] }), h('span', { text: items.length ? String(items.length) : '–' })),
    items.map((c) => h(c.href ? 'a' : 'div', { class: 'fchip ' + c.tone, href: c.href || null },
      h('span', { class: 'n' }, h('span', { class: 'dot' }), c.n), h('span', { class: 's', text: c.s }))))));
}

/* ---------- thẻ Team đang chạy ---------- */
function shownJobs(st) {
  const now = nowS();
  return (st.jobs || []).filter((j) => alive(j) || (dead(j) && now - (j.end || j.start || 0) < 86400));
}
function jobVM(j, f) {
  const now = nowS();
  const fd = firstField(j.state);
  const agents = agentNames((f && f.agents) || j.agents);
  return {
    name: j.name, team: teamLabel(j), tone: jobTone(j), alive: alive(j), dead: dead(j), office: !!j.office, app: j.app,
    time: alive(j) ? 'đã chạy ' + dur(j.elapsed_s != null ? j.elapsed_s : now - j.start) : 'dừng lúc ' + whenS(j.end) + ' · chạy ' + dur((j.end || now) - (j.start || now)),
    prompt: j.prompt || '', step: fd ? (/^bước$/i.test(fd.k) ? '' : fd.k + ': ') + fd.v : (j.state && j.state.status) || '—',
    last: stripDash(j.state && (dead(j) && j.state.reason ? j.state.reason : j.state.last_log)),
    agents: agents.map((a) => ({ n: a.name, d: a.desc || '' })),
    feed: ((f && f.events) || []).map((e) => ({ t: hhmm(e.ts), w: e.who, x: e.what, k: e.kind })),
    tok: (f && f.tokens) || j.tokens || null, log: j.log,
    busy: ['stop', 'restart', 'office'].filter((a) => S.busy.has(a + ':' + (a === 'office' ? j.app : j.name))),
  };
}
function renderJobCard(v) {
  const card = h('article', { class: 'card jcard' + (v.dead ? ' dead' : v.tone.cls === 't-human' ? ' stale' : ''), 'aria-label': 'Việc ' + v.name });
  add(card, [
    h('div', { class: 'jhead' }, pill(v.tone.cls, v.tone.label, v.alive), h('a', { class: 'jname', href: jobHref(v.name), text: v.name }),
      h('span', { class: 'team', text: v.team }), h('span', { class: 'jtime', text: v.time })),
    v.prompt ? h('div', { class: 'prompt', title: v.prompt, text: v.prompt }) : null,
    h('div', { class: 'jgrid' },
      h('div', { class: 'jcol' }, h('span', { class: 'lbl', text: v.dead ? 'Dừng ở' : 'Bước' }), h('span', { class: 'jstep', text: v.step }),
        v.last ? h('span', { class: 'jlast', text: v.last }) : null),
      h('div', { class: 'jcol', style: 'flex-basis:220px' }, h('span', { class: 'lbl', text: 'Agent đang làm' }),
        v.agents.length ? v.agents.map((a) => h('div', { class: 'ag' }, h('b', { text: a.n }), h('span', { text: a.d })))
          : h('span', { class: 'muted', style: 'font-size:13px', text: v.alive ? '(chỉ phiên chính)' : '(không có)' })),
      h('div', { class: 'mini', 'aria-label': '4 sự kiện mới nhất' },
        v.feed.length ? v.feed.map((l) => h('div', { class: 'fl' }, h('span', { class: 't', text: l.t }),
          h('span', { class: 'w', style: 'color:' + (l.k === 'error' ? 'var(--red)' : whoColor(l.w)), text: l.w }),
          h('span', { class: 'x', title: l.x, text: l.x })))
          : h('span', { class: 'muted', text: 'chưa có sự kiện' }))),
    v.tok ? h('div', { class: 'tok', text: 'Token: ' + fmtK(v.tok.input) + ' vào · ' + fmtK(v.tok.output) + ' ra · ' + fmtK(v.tok.cache_read) + ' đọc cache' }) : null,
  ]);
  const btns = h('div', { class: 'opts' });
  if (v.alive) {
    btns.append(h('a', { class: 'btn', href: jobHref(v.name) }, 'Xem chi tiết'));
    if (v.office) btns.append(busyBtn('Văn phòng pixel', 'office:' + v.app, { class: 'btn', onclick: () => openOffice(v.app), busyLabel: 'Đang mở…' }));
    btns.append(h('a', { class: 'btn', href: jobHref(v.name), onclick: () => { S.ui.focusMsg = v.name; } }, 'Nhắn team'));
    btns.append(busyBtn('Dừng', 'stop:' + v.name, { class: 'btn danger', onclick: () => doStop(v.name), busyLabel: 'Đang dừng…' }));
  } else {
    btns.append(busyBtn('Mở lại ngay', 'restart:' + v.name, { class: 'btn primary', onclick: () => doRestart(v.name), busyLabel: 'Đang mở…' }));
    btns.append(h('button', { class: 'btn outline', type: 'button', onclick: () => openLog(v.name, v.log) }, 'Xem log'));
    btns.append(h('a', { class: 'btn outline', href: jobHref(v.name) }, 'Chi tiết'));
  }
  card.append(btns);
  return card;
}

/* ---------- Nhân sự (st.staff: nhân viên izi-staff + hồ sơ tuyển REQ) ---------- */
function staffVM(st) {
  const sf = st.staff || {};
  const members = Array.isArray(sf.members) ? sf.members : [], reqs = Array.isArray(sf.reqs) ? sf.reqs : [];
  if (!members.length && !reqs.length) return null;   // chưa có STAFF.md / company/hr: ẩn khối
  const open = new Set((st.inbox || []).map((i) => i.id));
  const order = { 'thử việc': 0, 'chính thức': 1, 'tạm nghỉ': 2, 'nghỉ': 3 };
  return {
    members: members.slice().sort((a, b) => ((order[a.status] != null ? order[a.status] : 2) - (order[b.status] != null ? order[b.status] : 2)) || String(a.id).localeCompare(String(b.id)))
      .map((m) => ({ id: m.id || '', role: m.role || '', name: m.name || m.role || '', status: m.status || '?', tone: staffTone(m.status),
        jobs: +m.jobs || 0, pass: +m.pass || 0, fail: +m.fail || 0, note: m.note || '', req: m.req || '', hired: m.hired || '' })),
    reqs: reqs.filter((r) => !REQ_ENDED.test(String(r.status || ''))).map((r) => ({ id: r.id || '', title: r.title || '', status: r.status || '?',
      tone: reqTone(r.status), app: r.app || '', g7: r.g7 || '', g7open: !!(r.g7 && open.has(r.g7)), conclusion: r.conclusion || '' })),
    ended: reqs.filter((r) => REQ_ENDED.test(String(r.status || ''))).length,
  };
}
function renderStaff(v) {
  if (v.compact) {
    const trial = v.members.filter((m) => m.status === 'thử việc').length, g7 = v.reqs.filter((r) => r.g7open).length;
    return [h('span', { class: 'r2', text: v.members.length + ' nhân viên' + (trial ? ' · ' + trial + ' thử việc' : '') + (v.reqs.length ? ' · ' + v.reqs.length + ' đang tuyển' : '') + (g7 ? ' · ' + g7 + ' G7 chờ anh' : '') }),
      h('a', { href: '#/staff', style: 'font-size:13px', text: 'Mở tab Nhân sự →' })];
  }
  const out = [];
  if (!v.members.length) out.push(h('p', { class: 'empty', text: 'Chưa có nhân viên.' }));
  for (const m of v.members) out.push(h('div', { class: 'staff-i' },
    h('div', { class: 'r1' }, h('span', { class: 'code', text: m.id }), h('span', { class: 'n', text: m.name }), pill(m.tone, m.status)),
    h('span', { class: 'r2' }, h('span', { class: 'mono', text: m.role }), ' · ' + m.jobs + ' việc · đạt ' + m.pass + ' / trượt ' + m.fail + (m.note ? ' · ' + m.note : ''))));
  if (v.reqs.length) {
    out.push(h('div', { class: 'staff-h', text: 'Đang tuyển' }));
    for (const r of v.reqs) out.push(h('div', { class: 'staff-i' },
      h('div', { class: 'r1' }, h('a', { class: 'mono', href: fileHref('company/hr/' + r.id + '.md'), text: r.id }), h('span', { class: 'n', text: r.title || r.id }), pill(r.tone, r.status)),
      h('span', { class: 'r2', text: [r.app ? 'App: ' + r.app : '', r.conclusion ? 'Kết luận: ' + r.conclusion : ''].filter(Boolean).join(' · ') || ' ' }),
      r.g7 ? (r.g7open ? h('a', { class: 'btn primary', style: 'align-self:flex-start', href: '#/inbox/' + encodeURIComponent(r.g7) }, 'Mở ' + r.g7 + ' →')
        : h('span', { class: 'lbl', text: r.g7 + ' không còn chờ anh' })) : null));
  }
  if (v.ended) out.push(h('span', { class: 'lbl', text: v.ended + ' hồ sơ tuyển đã kết thúc gần đây' }));
  out.push(h('a', { href: fileHref('company/STAFF.md'), style: 'font-size:13px', text: 'Mở STAFF.md →' }));
  return out;
}

/* ---------- Nhật ký điều phối ---------- */
function parseT(t) {
  const m = String(t || '').match(/^(?:(\d{4})-)?(\d{1,2})-(\d{1,2})(?:[ T](\d{1,2}):(\d{2}))?/);
  if (!m) return null;
  const y = m[1] ? +m[1] : new Date(nowS() * 1000).getFullYear();
  const d = new Date(y, +m[2] - 1, +m[3], m[4] ? +m[4] : 0, m[5] ? +m[5] : 0);
  return { ts: Math.round(d.getTime() / 1000), timed: !!m[4] };
}
const ANH_RE = /(^|[^\p{L}])anh(?=$|[^\p{L}])/iu;
function logTag(who, text) {
  if (who === 'anh' || ANH_RE.test(text)) return ['anh', 'anh'];
  if (who === 'CEO' || /^điều phối/.test(who || '')) return ['tự quyết', 'tq'];
  if (/EXITED\((?!0\))|lỗi|chết|LỖI/.test(text)) return ['lỗi', 'loi'];
  if (/(^|\s)mở\s/i.test(text)) return ['mở việc', 'mo'];
  return ['ghi chú', 'gc'];
}
function logVM(st) {
  const rows = [];
  for (const l of st.log || []) {
    const p = parseT(l.t); const text = String(l.text || '').replace(/^tick\s*[:·]\s*/i, '');
    rows.push({ ts: p ? p.ts : 0, t: p ? (p.timed ? whenS(p.ts) : l.t) : (l.t || ''), text, tag: logTag(null, text) });
  }
  for (const d of st.decisions || []) {
    const p = parseT(d.date); const text = (d.app && d.app !== '-' ? '[' + d.app + '] ' : '') + d.what;
    const dd = p ? new Date(p.ts * 1000) : null;
    // mã D-<n> (cột Mã của DECISIONS, quyết định của CEO / điều phối tự chọn): anh đảo lại bằng /company reject D-<n>
    const code = /^D-\d+$/.test(d.code || '') ? d.code : null;
    rows.push({ ts: p ? p.ts : 0, t: dd ? pad(dd.getDate()) + '/' + pad(dd.getMonth() + 1) : d.date, text, tag: logTag(d.who, text), why: d.why, code });
  }
  for (const l of S.ui.local) rows.push({ ts: l.ts, t: whenS(l.ts), text: l.text, tag: ['anh', 'anh'], local: true });
  rows.sort((a, b) => b.ts - a.ts);
  return rows.slice(0, 25).map((r) => ({ t: r.t, text: r.text, tag: r.tag, why: r.why || null, code: r.code || null }));
}
function renderLog(rows) {
  if (!rows.length) return h('li', { class: 'empty', text: 'Chưa có nhật ký.' });
  return rows.map((r) => h('li', null, h('span', { class: 't', text: r.t }),
    h('div', { class: 'b' }, h('span', { class: 'tag ' + r.tag[1], text: r.tag[0] }),
      r.code ? h('span', { class: 'code', text: r.code, title: 'Đảo lại: /company reject ' + r.code + ' "lý do"' }) : null,
      h('span', { class: 'x', text: r.text }),
      r.why ? h('span', { class: 'lbl', text: 'vì: ' + r.why }) : null,
      r.code ? h('span', { class: 'lbl mono', text: 'đảo lại: /company reject ' + r.code + ' "lý do"' }) : null)));
}
function renderReportHead(rep) {
  if (!rep) return h('p', { class: 'empty', text: 'Chưa có báo cáo ngày.' });
  const lines = String(rep.head || '').split('\n').filter((l) => l.trim() && !/^\s*\|/.test(l));
  const title = lines.length && /^#/.test(lines[0]) ? lines.shift().replace(/^#+\s*/, '') : 'Báo cáo ' + (rep.date || '');
  return [h('a', { class: 'rep-t', href: '#/report', text: title }),
    h('div', { class: 'md' }, md(lines.slice(0, 4).join('\n'))),
    h('a', { href: '#/report', style: 'font-size:13px', text: 'Đọc cả báo cáo →' })];
}

/* =====================================================================
   MÀN CHI TIẾT VIỆC (#/job/<tên>, #/job/tick)
   ===================================================================== */
const KIND_LABEL = { tool: 'công cụ', agent_start: 'giao việc', agent_end: 'nộp', text: 'lời', error: 'lỗi', msg: 'nhắn' };
const FILTERS = [['all', 'Tất cả'], ['agent', 'Giao việc'], ['err', 'Lỗi']];
const FILTER_FN = {
  all: () => true,
  agent: (e) => e.kind === 'agent_start' || e.kind === 'agent_end' || e.kind === 'msg',
  err: (e) => e.kind === 'error' || /failed|lỗi|Error/i.test(e.what || ''),
};
const MODES = [
  ['inject', 'Chèn vào phiên đang chạy', 'em khuyên · team đọc ở lần dùng công cụ kế tiếp, không phải dừng'],
  ['resume', 'Dừng rồi chạy tiếp kèm lời nhắn', 'khi muốn đổi hướng hẳn · giữ nguyên ngữ cảnh của phiên'],
  ['next', 'Để cho lượt sau', 'ghi vào ORDERS.md · việc đang chạy không bị ảnh hưởng'],
];
const MODE_SHORT = { inject: 'chèn', resume: 'dừng rồi chạy tiếp', next: 'lượt sau' };

function tickJob(st) {
  const t = (st.schedule || {}).tick;
  if (!t) return null;
  return { name: 'tick', team: 'điều phối', status: t.running ? 'RUNNING' : 'EXITED', exit: t.running ? null : t.rc,
    start: t.start, end: t.end, elapsed_s: t.running ? nowS() - t.start : (t.end || t.start) - t.start, log: t.log,
    reason: t.reason, sid: t.sid, state: null, agents: [], msgs: [], office: false, tick: true };
}

function JobView(name) {
  const isTick = name === 'tick';
  const top = h('header', { class: 'top' });
  const stats = h('section', { class: 'stats', 'aria-label': 'Tóm tắt' });
  const missing = h('div', { class: 'band amber', hidden: true });

  /* dòng sự kiện */
  const feedP = panel('Đang diễn ra');
  const liveDot = h('span', { class: 'live' });
  const seg = h('div', { class: 'seg', role: 'group', 'aria-label': 'Lọc dòng sự kiện' });
  let filter = 'all';
  const segBtns = FILTERS.map(([k, label]) => h('button', { type: 'button', 'aria-pressed': String(k === filter),
    onclick: () => { filter = k; segBtns.forEach((b, i) => b.setAttribute('aria-pressed', String(FILTERS[i][0] === k))); drawFeed(true); } }, label));
  add(seg, segBtns);
  add(feedP.head, [liveDot, h('span', { class: 'end' }, seg)]);
  const feedBox = h('div', { class: 'feedbox', tabindex: '0', role: 'region', 'aria-label': 'Dòng sự kiện, mới nhất ở trên' });
  const feedList = h('ol', { class: 'feed' });
  feedBox.append(feedList);
  add(feedP.el, [feedBox, h('p', { class: 'src', text: 'Nguồn: transcript Claude Code của phiên (mọi lệnh, mọi agent con) + lời nhắn của anh. Mới nhất ở trên, tự cuộn khi anh đang ở đầu danh sách.' })]);

  /* nhắn team */
  let msgP = null, msgTa = null, msgList = null, modeInputs = {}, sendBtnBox = null;
  if (!isTick) {
    msgP = panel('Nhắn team đang chạy', null, 'amber');
    msgP.head.className = 'sec-h amber';
    msgP.el.id = 'nhan-team';
    msgTa = h('textarea', { class: 'textarea', id: 'msg-text', rows: '4', maxlength: '2000', 'data-fk': 'msg',
      placeholder: 'Ví dụ: màn chủ dùng tông xanh lá, bỏ đăng nhập Google, ưu tiên làm xong FEAT-006 trước',
      value: S.ui.drafts['msg:' + name] || '', oninput: (e) => { S.ui.drafts['msg:' + name] = e.target.value; } });
    const fs = h('fieldset', { class: 'modes' }, h('legend', { text: 'Cách gửi' }));
    for (const [k, label, sub] of MODES) {
      const inp = h('input', { type: 'radio', name: 'mode', value: k });
      modeInputs[k] = inp;
      fs.append(h('label', { class: 'mode' }, inp, h('span', null, h('span', { class: 'ml', text: label }), h('span', { class: 'ms', text: sub }))));
    }
    sendBtnBox = h('div', { class: 'sec' });
    msgList = h('div', { class: 'msgs' });
    add(msgP.el, [
      h('p', { class: 'muted', style: 'font-size:13px;margin-top:-6px', text: 'Lời nhắn được ghi vào DECISIONS.md. Chèn vào phiên: team nhận ngay giữa chừng, không phải dừng.' }),
      h('label', { for: 'msg-text', class: 'lbl', text: 'Lời nhắn cho team (tối đa 2000 ký tự)' }), msgTa, fs, sendBtnBox, msgList]);
  }
  const whoP = panel('Ai đang làm gì'); const whoBox = h('div', { class: 'sec', style: 'gap:10px' }); whoP.el.append(whoBox);
  const stP = panel(isTick ? 'Lượt điều phối' : 'Trạng thái team'); const stBox = h('div', { class: 'sec', style: 'gap:10px' }); stP.el.append(stBox);

  const el = h('div', null, top, h('div', { class: 'wrap' }, missing, stats,
    h('div', { class: 'cols' }, h('main', { class: 'main', id: 'main' }, feedP.el),
      h('aside', { class: 'side wide' }, msgP && msgP.el, whoP.el, stP.el))));

  /* ---- đọc feed tăng dần ---- */
  let seq = null, events = [], meta = { agents: null, tokens: null }, drawnSig = '';
  async function pull() {
    try {
      const url = '/api/feed?job=' + encodeURIComponent(name) + (seq == null ? '&limit=200' : '&after=' + seq + '&limit=500');
      const f = await getJSON(url);
      if (seq != null && f.seq < seq) { seq = null; events = []; return pull(); } // server khởi động lại
      const fresh = (f.events || []).filter((e) => seq == null || e.seq > seq);
      if (fresh.length) { events = events.concat(fresh); if (events.length > 1500) events = events.slice(-1500); }
      seq = f.seq;
      meta = { agents: f.agents || null, tokens: f.tokens || null };
      drawFeed(false);
      update();
    } catch (e) { /* băng mất kết nối do pollState lo */ }
  }
  function drawFeed(force) {
    const list = events.filter(FILTER_FN[filter]);
    const sig = filter + ':' + list.length + ':' + (list.length ? list[list.length - 1].seq : 0);
    if (!force && sig === drawnSig) return;
    drawnSig = sig;
    const atTop = feedBox.scrollTop <= 4, oldH = feedBox.scrollHeight, oldTop = feedBox.scrollTop;
    feedList.replaceChildren();
    if (!list.length) feedList.append(h('li', { class: 'muted', text: events.length ? 'Không có sự kiện hợp bộ lọc.' : 'Chưa có sự kiện (đang chờ transcript…).' }));
    for (let i = list.length - 1; i >= 0; i--) {
      const e = list[i];
      feedList.append(h('li', { class: 'ev-' + e.kind },
        h('span', { class: 't', text: hhmmss(e.ts) }),
        h('span', { class: 'w', style: 'color:' + whoColor(e.who), text: e.who }),
        h('span', { class: 'k ' + e.kind, text: KIND_LABEL[e.kind] || e.kind }),
        h('span', { class: 'x', text: e.what })));
    }
    if (force || atTop) feedBox.scrollTop = 0;
    else feedBox.scrollTop = oldTop + (feedBox.scrollHeight - oldH);
  }
  pull();
  const feedTimer = setInterval(() => { if (!document.hidden) pull(); }, 2000);

  function findJob() {
    const st = S.state; if (!st) return null;
    return isTick ? tickJob(st) : (st.jobs || []).find((j) => j.name === name) || null;
  }

  async function send() {
    const j = findJob();
    const text = (msgTa.value || '').trim();
    const mode = (Object.keys(modeInputs).find((k) => modeInputs[k].checked)) || 'next';
    if (!text) { toast(false, 'Chưa có lời nhắn', 'Viết lời nhắn vào ô trước khi gửi.'); msgTa.focus(); return; }
    if (mode === 'resume') {
      const yes = await ask({ title: (alive(j) ? 'Dừng rồi chạy tiếp ' : 'Chạy tiếp ') + name + ' kèm lời nhắn?',
        text: (alive(j) ? 'Phiên đang chạy sẽ bị dừng, rồi mở lại bằng --resume (giữ nguyên ngữ cảnh) kèm lời nhắn:\n\n' : 'Mở lại phiên bằng --resume (giữ nguyên ngữ cảnh) kèm lời nhắn:\n\n') + cut(text, 300),
        ok: alive(j) ? 'Dừng và chạy tiếp' : 'Chạy tiếp', danger: alive(j) });
      if (!yes) return;
    }
    const okMsg = { inject: 'Đã gửi: chờ team dùng công cụ kế tiếp', resume: 'Đã dừng và chạy tiếp kèm lời nhắn', next: 'Đã ghi lời dặn cho lượt sau' }[mode];
    const r = await act({ action: 'msg', job: name, mode, text }, { key: 'msg:' + name, okMsg });
    if (r.ok) {
      msgTa.value = ''; S.ui.drafts['msg:' + name] = '';
      localLog('Anh nhắn ' + name + ' (' + MODE_SHORT[mode] + '): ' + cut(text, 80));
      seqBump();
    }
  }
  function seqBump() { setTimeout(pull, 300); }

  function update() {
    const st = S.state; if (!st) return;
    const j = findJob();
    missing.hidden = !!j;
    if (!j) patch(missing, name, (n) => [icon(IC.warn, 18, 'var(--amber)'), h('strong', { text: isTick ? 'Chưa có lượt điều phối nào được ghi.' : 'Không thấy việc ' + n + ' trong .jobs.' }),
      h('span', { class: 'sub', text: 'Có thể việc đã được dọn (reap). Dòng sự kiện bên dưới vẫn đọc từ transcript nếu còn.' })]);
    const tone = jobTone(j);
    const now = nowS();
    patch(top, {
      tone, name, isTick, office: j && j.office, app: j && j.app, running: alive(j), dead: j && !alive(j), log: j && j.log,
      meta: !j ? '' : isTick
        ? (alive(j) ? 'đang chạy ' + dur(now - j.start) : 'lúc ' + whenS(j.start) + (j.end ? ' · ' + dur(j.end - j.start) : '')) + (j.reason ? ' · lý do: ' + j.reason : '') + (j.exit != null ? ' · mã ' + j.exit : '')
        : teamLabel(j) + (j.pid ? ' · pid ' + j.pid : '') + (alive(j) ? ' · đã chạy ' + dur(j.elapsed_s != null ? j.elapsed_s : now - j.start) + ' · hạn ' + ((S.state && S.state.company && S.state.company.max_job_hours) || 12) + ' giờ'
          : ' · thoát lúc ' + whenS(j.end) + ' · chạy ' + dur((j.end || now) - (j.start || now))) + (j.resumed ? ' · đã chạy tiếp (--resume)' : ''),
      busy: [S.busy.has('office:' + (j && j.app)), S.busy.has('stop:' + name), S.busy.has('restart:' + name)],
    }, (v) => [
      h('a', { class: 'crumb', href: '#/' }, '← Trụ sở'), h('span', { class: 'sep', 'aria-hidden': 'true', text: '/' }),
      h('h1', { class: 'top-name', text: v.isTick ? 'Lượt điều phối gần nhất' : v.name }),
      pill(v.tone.cls, v.tone.label, v.running), v.meta ? h('span', { class: 'top-meta', text: v.meta }) : null,
      h('div', { class: 'spacer' }),
      h('div', { class: 'actions' },
        v.office ? busyBtn('Văn phòng pixel', 'office:' + v.app, { class: 'btn', onclick: () => openOffice(v.app), busyLabel: 'Đang mở…' }) : null,
        h('button', { class: 'btn', type: 'button', onclick: () => openLog(name, v.log) }, 'Log'),
        v.isTick ? null : v.running ? busyBtn('Dừng việc này', 'stop:' + name, { class: 'btn danger', onclick: () => doStop(name), busyLabel: 'Đang dừng…' })
          : v.dead ? busyBtn('Mở lại', 'restart:' + name, { class: 'btn primary', onclick: () => doRestart(name), busyLabel: 'Đang mở…' }) : null),
    ]);
    liveDot.className = 'live' + (alive(j) ? '' : ' off');
    liveDot.replaceChildren(h('span', { class: 'dot' + (alive(j) ? ' blink' : ''), style: '--dot:' + (alive(j) ? 'var(--green)' : 'var(--muted)') }), alive(j) ? 'trực tiếp · 2 giây' : 'đã dừng');

    const agents = agentNames(meta.agents || (j && j.agents) || []);
    const tok = meta.tokens || (j && j.tokens) || { input: 0, output: 0, cache_read: 0 };
    const msgs = (j && j.msgs) || [];
    const delivered = msgs.filter((m) => m.delivered_ts).length;
    const fd = firstField(j && j.state);
    const otherF = j && j.state && j.state.fields ? Object.keys(j.state.fields).slice(1, 2).map((k) => k + ' ' + j.state.fields[k]).join('') : '';
    const statsData = isTick
      ? [['Lý do', (j && j.reason) || '—', j && j.sid ? 'phiên ' + j.sid.slice(0, 8) : ''], ['Agent đang làm', String(agents.length), agents.map((a) => a.name).join(', ') || 'chỉ phiên chính'],
        ['Token', fmtK(tok.input) + ' vào · ' + fmtK(tok.output) + ' ra', fmtK(tok.cache_read) + ' đọc cache'],
        ['Mã thoát', j ? (j.exit == null ? (alive(j) ? 'đang chạy' : '—') : String(j.exit)) : '—', j && j.end ? 'xong ' + whenS(j.end) : '']]
      : [['Bước', fd ? fd.v : ((j && j.state && j.state.status) || '—'), fd ? fd.k + (otherF ? ' · ' + otherF : '') : ''],
        ['Agent đang làm', String(agents.length), agents.map((a) => a.name).join(', ') || 'chỉ phiên chính'],
        ['Token', fmtK(tok.input) + ' vào · ' + fmtK(tok.output) + ' ra', fmtK(tok.cache_read) + ' đọc cache'],
        ['Lời nhắn', delivered + ' / ' + msgs.length + ' đã giao', msgs.length - delivered ? (msgs.length - delivered) + ' đang chờ team' : 'không có lời chờ']];
    patch(stats, statsData, (d) => d.map(([l, v, s]) => h('div', { class: 'stat' }, h('span', { class: 'lbl', text: l }), h('span', { class: 'v', text: v }), s ? h('span', { class: 's', text: s }) : null)));

    if (msgP) {
      const run = j && j.status === 'RUNNING';
      modeInputs.inject.disabled = !run;
      const chosen = Object.keys(modeInputs).find((k) => modeInputs[k].checked);
      if (!chosen || modeInputs[chosen].disabled) modeInputs[run ? 'inject' : 'next'].checked = true;
      modeInputs.resume.disabled = !j;
      modeInputs.next.disabled = !j;
      patch(sendBtnBox, [S.busy.has('msg:' + name), !!j], ([b, has]) => busyBtn('Gửi cho team', 'msg:' + name, { class: 'btn lg primary', onclick: send, disabled: !has }));
      patch(msgList, msgs.map((m) => [m.id, m.mode, m.delivered_ts, m.delivered_to, m.text, m.ts]), () => {
        if (!msgs.length) return h('p', { class: 'empty', text: 'Chưa nhắn gì cho việc này.' });
        return [h('span', { class: 'lbl', text: 'Đã nhắn' })].concat(msgs.slice().reverse().map((m) => {
          let st, cls = 'ok';
          if (m.mode === 'next' || m.delivered_to === 'next') st = 'Đã ghi cho lượt sau';
          else if (!m.delivered_ts) { st = m.mode === 'inject' ? 'Chờ team dùng công cụ kế tiếp…' : 'Đang chờ…'; cls = 'wait'; }
          else if (m.delivered_to === 'resume') st = 'Đã giao ' + whenS(m.delivered_ts) + ' khi chạy tiếp phiên';
          else st = 'Đã giao ' + whenS(m.delivered_ts) + ' cho ' + (m.delivered_to || '?');
          return h('div', { class: 'msg' }, h('span', { class: 'x', text: m.text }),
            h('span', { class: 'lbl', text: whenS(m.ts) + ' · ' + (MODE_SHORT[m.mode] || m.mode) }), h('span', { class: 'st ' + cls, text: st }));
        }));
      });
    }

    patch(whoBox, agents.map((a) => [a.name, a.desc, a.since ? dur(now - a.since) : '']), (rows) => rows.length
      ? rows.map(([n, d, since]) => h('div', { class: 'who' }, h('span', { class: 'dot' }),
        h('div', { style: 'min-width:0' }, h('div', { class: 'n' }, n, since ? h('span', { text: ' · ' + since }) : null), d ? h('div', { class: 'd', text: d }) : null)))
      : h('p', { class: 'empty', text: alive(j) ? '(chỉ phiên chính)' : '(không có agent nào đang chạy)' }));

    const s = j && j.state;
    stP.el.classList.toggle('need', !!(s && s.status === 'NEED_HUMAN'));
    patch(stBox, isTick ? (j ? { reason: j.reason, rc: j.exit, start: j.start, end: j.end, log: j.log, sid: j.sid } : null) : (s || null), (d) => {
      if (!d) return h('p', { class: 'empty', text: 'Chưa đọc được STATE của team.' });
      if (isTick) return h('dl', { class: 'kv' }, kv('Lý do', d.reason), kv('Bắt đầu', whenS(d.start)), kv('Xong', d.end ? whenS(d.end) : 'đang chạy'),
        kv('Mã thoát', d.rc == null ? '—' : String(d.rc)), kv('Phiên', d.sid), kv('Log', d.log));
      const rows = [kv('STATUS', d.status)];
      for (const k of Object.keys(d.fields || {})) rows.push(kv(k, d.fields[k]));
      rows.push(kv('Lý do', d.reason), kv('Cần làm', d.todo), kv('Dòng cuối', stripDash(d.last_log)));
      return [d.status === 'NEED_HUMAN' ? h('strong', { style: 'color:var(--amber-ink)', text: 'Team đang chờ người — xem mục Chờ anh ở Trụ sở.' }) : null, h('dl', { class: 'kv' }, rows)];
    });
  }
  function kv(k, v) { return v == null || v === '' ? null : [h('dt', { text: k }), h('dd', { class: k === 'Log' || k === 'Phiên' ? 'mono' : null, style: k === 'Log' || k === 'Phiên' ? 'font-size:12px' : null, text: String(v) })]; }

  return {
    el, update,
    unmount() { clearInterval(feedTimer); },
    mounted() {
      if (S.ui.focusMsg === name && msgP) {
        S.ui.focusMsg = null;
        setTimeout(() => { msgP.el.scrollIntoView({ block: 'start', behavior: 'smooth' }); msgTa.focus({ preventScroll: true }); }, 50);
      }
    },
  };
}
/* =====================================================================
   MÀN CHI TIẾT MỤC CHỜ (#/inbox/<mã>)
   ===================================================================== */
function verdictCls(v) {
  v = String(v || '').toUpperCase();
  if (/KHÔNG ĐỦ/.test(v)) return 'v-bad';
  if (/ĐỦ ĐỂ BUILD/.test(v)) return 'v-ok';
  if (/TRẢ PHÍ/.test(v)) return 'v-warn';
  if (/CẦN TEST/.test(v)) return 'v-info';
  return 'v-none';
}
function criticCls(v) { v = String(v || '').toUpperCase(); return v === 'KEEP' ? 'v-ok' : v === 'KILL' ? 'v-bad' : v === 'PARK' ? 'v-warn' : 'v-none'; }

function InboxView(id) {
  const top = h('header', { class: 'top' });
  const body = h('div', { class: 'wrap' }, h('p', { class: 'empty', text: 'Đang tải ' + id + '…' }));
  const el = h('div', null, top, body);
  let data = null, gone = false, built = false, sel = null;
  const draftKey = 'reply:' + id;
  let bandBox, recBox, ideasBox, bodyBox, optsBox, ta, confirmSlot, sendSlot;

  async function load() {
    // state đã cho biết mục không còn mở → khỏi gọi (tránh 404 vô ích)
    if (S.state && !(S.state.inbox || []).some((i) => i.id === id)) { data = null; gone = true; update(); return; }
    try {
      const d = await getJSON('/api/inbox/' + encodeURIComponent(id));
      data = d; gone = false;
    } catch (e) {
      if (e.status === 404) { data = null; gone = true; }
    }
    update();
  }
  load();
  const timer = setInterval(() => { if (!document.hidden) load(); }, 5000);

  function build() {
    built = true;
    bandBox = h('div', { class: 'sec' });
    recBox = h('section', { class: 'rec', 'aria-labelledby': 'h-rec' });
    ideasBox = h('div', { class: 'ideas' });
    const bodyP = panel('Nội dung mục chờ');
    bodyBox = h('div', { class: 'md' }); bodyP.el.append(bodyBox);
    const rep = panel('Trả lời', null, 'amber'); rep.head.className = 'sec-h amber';
    optsBox = h('div', { class: 'opts', role: 'group', 'aria-label': 'Chọn một phương án (không bắt buộc nếu ghi chữ)' });
    ta = h('textarea', { class: 'textarea', id: 'reply-text', rows: '3', maxlength: '1000', 'data-fk': 'reply',
      placeholder: data && data.item && data.item.kind === 'G7' ? 'Chọn b) thì ghi điều cần sửa ở đây (bắt buộc), ví dụ: chỉ nhận lô ≤ 50 mục'
        : 'Ví dụ: b — test 50 USD trong 7 ngày, dừng nếu CPI > 0,4 USD', value: S.ui.drafts[draftKey] || '',
      oninput: (e) => { S.ui.drafts[draftKey] = e.target.value; } });
    confirmSlot = h('div');
    sendSlot = h('div', { class: 'opts' });
    add(rep.el, [
      h('p', { class: 'muted', style: 'font-size:13px;margin-top:-6px', text: 'Chọn một phương án, ghi thêm lý do hoặc số tiền nếu cần. Ghi vào INBOX dòng "→ Trả lời:" rồi điều phối chạy lượt ngay.' }),
      optsBox,
      h('label', { for: 'reply-text', class: 'lbl', text: 'Trả lời khác / lý do (tối đa 1000 ký tự)' }), ta, sendSlot, confirmSlot]);
    const hint = h('p', { class: 'src mono wrapany' });
    rep.el.append(hint);
    rep._hint = hint;
    body.replaceChildren(bandBox, recBox, ideasBox, h('div', { class: 'cols' },
      h('main', { class: 'main', id: 'main' }, bodyP.el), h('aside', { class: 'side wide' }, rep.el)));
    build.rep = rep;
  }

  function composed() {
    const t = (ta.value || '').replace(/\s+/g, ' ').trim();
    if (sel && !t && needsNote(data && data.item, sel)) return '';
    if (sel && t) return sel + ' — ' + t;
    return sel || t;
  }

  function update() {
    const it = data && data.item;
    const u = uiI(id);
    const now = nowS();
    patch(top, { it: it ? [it.id, it.kind, it.title, it.app, it.team, it.meanwhile, Math.floor((it.age_s || 0) / 60)] : null }, () => [
      h('a', { class: 'crumb', href: '#/' }, '← Trụ sở'), h('span', { class: 'sep', 'aria-hidden': 'true', text: '/' }),
      h('span', { class: 'code', style: 'font-size:13px', text: id }),
      it ? h('h1', { style: 'font-size:16px;font-weight:700;overflow-wrap:anywhere', text: it.title }) : null,
      it ? h('span', { class: 'top-meta', text: (KIND[it.kind] || it.kind) + ' · App: ' + (it.app || '–') + ' · Team: ' + (it.team || '–') + ' · chờ ' + dur(it.age_s) }) : null,
      nbChip(it),
    ]);
    if (!it) {
      if (gone) {
        body.replaceChildren(u.sentAt
          ? h('div', { class: 'band green', role: 'status' }, icon(IC.check, 18, 'var(--green)'), h('strong', { text: 'Đã gửi: ' + u.sentAnswer + '.' }),
            h('span', { class: 'sub', text: 'Điều phối đã xử lý xong mục ' + id + '.' }), h('a', { href: '#/', text: 'Về Trụ sở →' }))
          : h('div', { class: 'band amber' }, icon(IC.warn, 18, 'var(--amber)'), h('strong', { text: 'Mục ' + id + ' không còn chờ anh.' }),
            h('span', { class: 'sub', text: 'Đã xong, hoặc mã không có trong INBOX.' }), h('a', { href: '#/', text: 'Về Trụ sở →' })));
        built = false;
      }
      return;
    }
    if (!built) build();
    const sent = u.sentAt || it.answer != null;
    patch(bandBox, [sent, u.sentAt ? u.sentAnswer : it.answer], ([s, ans]) => s ? h('div', { class: 'band green', role: 'status' }, icon(IC.check, 18, 'var(--green)'),
      h('strong', { text: (u.sentAt ? 'Đã gửi: ' : 'Đã trả lời: ') + answerText(it, ans) }),
      h('span', { class: 'sub', text: u.sentAt ? 'Ghi vào INBOX, điều phối đang chạy lượt.' : 'Chờ điều phối xử lý ở lượt kế.' }),
      h('a', { href: '#/', text: 'Về Trụ sở →' })) : null);
    bandBox.hidden = !sent;
    patch(recBox, it.recommend_text || '', (t) => t ? [h('h2', { id: 'h-rec', text: 'Em khuyên' }), h('span', { class: 'rt' }, inline(t))] : null);
    recBox.hidden = !it.recommend_text;
    const recIds = String(it.recommend_text || '');
    patch(ideasBox, data.ideas || [], (ideas) => ideas.map((d) => {
      const rec = new RegExp('(^|[^A-Z0-9-])' + d.id.replace(/[-]/g, '\\-') + '(?![0-9])').test(recIds);
      const score = Math.max(0, Math.min(100, +d.score || 0));
      return h('article', { class: 'card idea' + (rec ? ' is-rec' : ''), 'aria-label': d.id + ' ' + (d.name || '') },
        h('div', { class: 'irow' }, h('span', { class: 'mono muted', style: 'font-size:12px', text: d.ref || d.id }),
          rec ? h('span', { class: 'tag rec', text: 'EM KHUYÊN' }) : null,
          h('span', { class: 'age', text: (d.status || '') + (d.round ? ' · vòng ' + d.round : '') })),
        h('div', null, h('h3', { class: 'iname', text: d.name || d.id }), d.pitch ? h('p', { class: 'ipitch', text: d.pitch }) : null),
        h('div', { class: 'score' },
          h('div', { class: 'sr1' }, h('span', { text: 'Điểm scout' }), h('b', { text: score + '/100' })),
          h('div', { class: 'bar', role: 'meter', 'aria-valuemin': '0', 'aria-valuemax': '100', 'aria-valuenow': String(score), 'aria-label': 'Điểm scout' },
            h('span', { style: 'width:' + score + '%;background:' + (rec ? 'var(--amber)' : '#7AA7FF') }))),
        h('dl', { class: 'kv idl' },
          h('dt', { text: 'Critic' }), h('dd', null, h('span', { class: 'vb ' + criticCls(d.verdict), text: d.verdict || '—' })),
          d.against ? [h('dt', { class: 'neg', text: 'Lý do KHÔNG làm' }), h('dd', { class: 'neg', text: d.against })] : null,
          h('dt', { text: 'Validator' }), h('dd', null, h('span', { class: 'vb ' + verdictCls(d.validation), text: d.validation || 'chưa kiểm chứng' }))),
        d.card ? h('p', { class: 'src' }, 'Thẻ đầy đủ: ', h('span', { class: 'mono wrapany', text: d.card })) : null);
    }));
    ideasBox.hidden = !(data.ideas || []).length;
    patch(bodyBox, [it.body || '', it.detail || ''], ([b, d]) => [b ? md(b) : h('p', { class: 'empty', text: '(không có nội dung)' }),
      d ? h('a', { class: 'more', href: fileHref(d) }, 'Chi tiết: ' + d + ' →') : null]);
    build.rep._hint.textContent = it.reply_hint ? 'Lệnh tương đương: ' + it.reply_hint : '';

    const busy = S.busy.has('answer:' + id);
    patch(optsBox, [(it.options || []).map((o) => [o.key, o.label]), it.recommended, sel, sent], () =>
      (it.options || []).map((o) => {
        const rec = o.key === it.recommended;
        return h('button', { class: 'btn opt' + (rec && sel !== o.key ? ' primary' : ''), type: 'button', 'aria-pressed': String(sel === o.key), title: o.label,
          onclick: () => { sel = sel === o.key ? null : o.key; uiI(id).confirm = null; update(); } },
          h('span', null, h('b', { text: o.key + ') ' }), o.label), rec ? h('span', { class: 'ic-rec', text: 'em khuyên' }) : null);
      }));
    patch(sendSlot, [busy, !!u.confirm, sent], () => u.confirm ? null : [
      h('button', { class: 'btn lg primary', type: 'button', onclick: () => {
        const a = composed();
        if (!a) {
          if (sel && needsNote(it, sel)) toast(false, 'Chưa ghi điều cần sửa', 'Lựa chọn ' + sel + ') cần kèm ghi chú cho HR trong ô bên dưới.');
          else toast(false, 'Chưa có trả lời', 'Chọn một phương án hoặc ghi chữ vào ô.');
          ta.focus(); return;
        }
        uiI(id).confirm = { answer: a, label: '' }; update(); focusLater('[data-fk="ok:' + id + '"]');
      } }, sent ? 'Gửi lại trả lời' : 'Gửi trả lời'),
      sel ? h('button', { class: 'btn lg outline', type: 'button', onclick: () => { sel = null; update(); } }, 'Bỏ chọn') : null]);
    patch(confirmSlot, [u.confirm, busy], ([c, b]) => c ? confirmBox(id, c, b, () => { uiI(id).confirm = null; update(); }) : null);
  }
  return {
    el,
    update() {
      const u = uiI(id);
      if (u.sentAt && ta && ta.value && !u._cleared) { ta.value = ''; S.ui.drafts[draftKey] = ''; sel = null; u._cleared = true; }
      if (data && S.state && !(S.state.inbox || []).some((i) => i.id === id)) { data = null; gone = true; }
      update();
    },
    unmount() { clearInterval(timer); },
  };
}

/* =====================================================================
   MÀN BÁO CÁO NGÀY (#/report)
   ===================================================================== */
function ReportView(date) {
  date = /^\d{4}-\d{2}-\d{2}$/.test(date || '') ? date : null;
  const top = h('header', { class: 'top' }, h('a', { class: 'crumb', href: '#/' }, '← Trụ sở'), h('span', { class: 'sep', 'aria-hidden': 'true', text: '/' }),
    h('h1', { style: 'font-size:16px;font-weight:700', text: 'Báo cáo ngày' + (date ? ' ' + date : '') }));
  const meta = h('span', { class: 'top-meta mono' }); top.append(meta);
  const box = h('div', { class: 'md report' }, h('p', { class: 'empty', text: 'Đang tải báo cáo…' }));
  const el = h('div', null, top, h('div', { class: 'wrap', style: 'max-width:960px' }, h('article', { class: 'panel' }, box)));
  (async () => {
    try {
      const r = await getJSON('/api/file?name=report' + (date ? '&date=' + encodeURIComponent(date) : ''));
      meta.textContent = r.path || '';
      box.replaceChildren(...md(r.text || '(trống)'));
    } catch (e) {
      box.replaceChildren(h('p', { class: 'empty', text: e.status === 404 ? (date ? 'Không có báo cáo ngày ' + date + '.' : 'Chưa có báo cáo ngày nào.') : 'Không đọc được báo cáo (' + e.message + ').' }));
    }
  })();
  return { el, update() {} };
}

/* =====================================================================
   MÀN XEM FILE (#/file/<đường dẫn>) — chỉ company/STAFF.md và company/hr/** (hq.py kiểm)
   ===================================================================== */
function FileView(path) {
  const top = h('header', { class: 'top' }, h('a', { class: 'crumb', href: '#/' }, '← Trụ sở'), h('span', { class: 'sep', 'aria-hidden': 'true', text: '/' }),
    h('h1', { class: 'mono', style: 'font-size:15px;font-weight:500;overflow-wrap:anywhere', text: path }));
  const box = h('div', { class: 'md report' }, h('p', { class: 'empty', text: 'Đang tải…' }));
  const el = h('div', null, top, h('div', { class: 'wrap', style: 'max-width:960px' }, h('article', { class: 'panel' }, box)));
  (async () => {
    try {
      const r = await getJSON('/api/file?path=' + encodeURIComponent(path));
      box.replaceChildren(...(/\.md$/i.test(path) ? md(r.text || '(trống)') : [h('pre', { class: 'mono', style: 'margin:0;white-space:pre-wrap;overflow-wrap:anywhere;font-size:12px', text: r.text || '(trống)' })]));
    } catch (e) {
      box.replaceChildren(h('p', { class: 'empty', text: e.status === 404 ? 'Không có file này, hoặc Trụ sở không cho xem (chỉ company/STAFF.md và company/hr/).' : 'Không đọc được file (' + e.message + ').' }));
    }
  })();
  return { el, update() {} };
}

/* =====================================================================
   ĐĂNG KÝ: tab Tổng quan + các màn phụ của nó
   ===================================================================== */
tab({ id: 'home', title: 'Tổng quan', order: 0, href: '#/', match: /^#?\/?$/, badge: (st) => (st.inbox || []).length, view: () => HomeView() });
addRoute(/^#\/?job\/(.+)$/, 'home', (p) => JobView(p[0]));
addRoute(/^#\/?inbox\/(.+)$/, 'home', (p) => InboxView(p[0]));
addRoute(/^#\/?report(?:\/([^/]*))?\/?$/, 'home', (p) => ReportView(p[0]));
addRoute(/^#\/?file\/(.+)$/, 'home', (p) => FileView(p[0]));
/* cho tab khác dùng lại (Nhân sự: thẻ G7 như ở Tổng quan) */
HQ.inboxCard = (it) => renderInboxCard({ it, ui: Object.assign({}, uiI(it.id)), busy: S.busy.has('answer:' + it.id) });
HQ.sendAnswer = sendAnswer;
HQ.kindLabel = (k) => KIND[k] || k;
HQ.logTag = logTag;   // nhãn màu của Nhật ký (tab Nhật ký dùng chung)

/* =====================================================================
   Trụ sở izi-company — dev.js: tab Dev (docs/hq/CONTROL-SPEC.md §4.4).
   #/dev (app đầu) · #/dev/<slug> · #/dev/<slug>/bug/<ID> · #/dev/<slug>/feat/<ID>
   Dữ liệu: GET /api/dev (+ chi tiết /api/dev/<slug>/bug|feat|file, ảnh /api/dev/<slug>/media?path=).
   Hành động: team (test/release/feedback/storecheck) và devnote → company.sh team … (cs-dev.sh).
   Chỉ dùng window.HQ; mọi chuỗi vào DOM qua h()/md() (text node), không innerHTML.
   ===================================================================== */
(function () {
  'use strict';
  const HQ = window.HQ;
  if (!HQ) return;
  const { h, md, pill, cut, toast, act, getJSON, whenS } = HQ;

  const PRIS = ['urgent', 'high', 'medium', 'low'];
  const HEAVY = ['qa', 'build', 'release', 'feedback'];
  const SUBS = [['feat', 'Tính năng'], ['bug', 'Bug'], ['store', 'Store'], ['blk', 'Chặn']];
  const FILE_LABEL = { STORE: 'STORE.md', RELEASE_NOTES: 'Release notes', STORE_REVIEW: 'STORE_REVIEW.md', FINAL_REPORT: 'FINAL_REPORT.md',
    OPS: 'handoff/OPS.md', INFRA: 'handoff/INFRA.md', BLOCKERS: 'BLOCKERS.md' };
  /* trạng thái chung của tab (giữ qua các lần vẽ lại / đổi route) */
  const D = { data: null, err: null, loading: null, sub: 'feat', allBlk: false };

  /* ---------- CSS riêng của tab (tiền tố dv-) ---------- */
  (function style() {
    if (document.getElementById('dv-style')) return;
    const css = [
      '.dv-chips{display:flex;flex-wrap:wrap;gap:8px}',
      '.dv-chips a{text-decoration:none}',
      '.dv-chips a[aria-current="page"]{border-color:var(--amber);color:#F5C76A}',
      '.dv-head{display:flex;flex-wrap:wrap;align-items:center;gap:8px 12px}',
      '.dv-head h2{font-size:18px;font-weight:700;overflow-wrap:anywhere}',
      '.dv-meta{display:flex;flex-wrap:wrap;gap:4px 18px;font-size:12.5px;color:var(--ink2)}',
      '.dv-meta b{color:var(--muted);font-weight:500;margin-right:4px}',
      '.dv-acts{display:flex;flex-wrap:wrap;gap:8px}',
      '.dv-why{font-size:12px;color:var(--muted)}',
      '.dv-pri{font-weight:700;font-size:12px;text-transform:uppercase;letter-spacing:.03em;white-space:nowrap}',
      '.dv-urgent{color:var(--red)}.dv-high{color:var(--amber)}.dv-medium{color:var(--blue)}.dv-low{color:var(--muted)}',
      '.dv-counts{display:flex;flex-wrap:wrap;gap:2px 10px;font-size:12px}',
      '.dv-tile-jobs{display:flex;flex-direction:column;gap:2px;font-size:12.5px;font-family:var(--mono);overflow-wrap:anywhere}',
      '.dv-wave{display:flex;flex-direction:column;gap:8px}',
      '.dv-wave-h{display:flex;flex-wrap:wrap;align-items:center;gap:6px 12px}',
      '.dv-wave-h h3{font-size:14px;font-weight:700}',
      '.dv-wave-h .bar{flex:1 1 120px;max-width:260px}',
      '.dv-imgs{display:grid;grid-template-columns:repeat(auto-fill,minmax(140px,1fr));gap:8px}',
      '.dv-img{padding:0;border:1px solid var(--line);border-radius:8px;background:var(--deep);overflow:hidden;cursor:zoom-in;display:flex;flex-direction:column;color:inherit}',
      '.dv-img img{width:100%;height:110px;object-fit:cover;display:block;background:#0B0E13}',
      '.dv-img span{font-size:11px;color:var(--muted);padding:4px 6px;text-align:left;overflow-wrap:anywhere}',
      '.dv-lb{max-width:96vw;max-height:94vh;padding:0;border:1px solid var(--line);background:#000;border-radius:8px}',
      '.dv-lb img{display:block;max-width:94vw;max-height:86vh;object-fit:contain}',
      '.dv-lb p{font-size:12px;color:var(--muted);padding:6px 10px;font-family:var(--mono);overflow-wrap:anywhere}',
      '.dv-lb::backdrop{background:rgba(0,0,0,.8)}',
      '.dv-box{display:flex;flex-direction:column;gap:8px;border:1px solid var(--line);border-radius:10px;padding:12px;background:var(--card)}',
      '.dv-row{display:flex;flex-wrap:wrap;gap:8px;align-items:center}',
      '.dv-list{display:flex;flex-direction:column;gap:8px;margin:0;padding:0;list-style:none}',
      '.dv-list li{border:1px solid var(--line);border-left:3px solid var(--amber);border-radius:8px;padding:8px 12px;background:var(--card);font-size:13px;overflow-wrap:anywhere}',
      '.dv-list li.done{border-left-color:var(--line);color:var(--muted)}',
      '.dv-list li b{font-family:var(--mono);margin-right:6px}',
      '.dv-files{display:flex;flex-wrap:wrap;gap:6px}',
    ].join('\n');
    document.head.append(h('style', { id: 'dv-style' }, css));
  })();

  /* ---------- dữ liệu ---------- */
  function load() {
    if (D.loading) return D.loading;
    D.loading = getJSON('/api/dev')
      .then((d) => { D.data = d; D.err = null; return d; })
      .catch((e) => { D.err = e; return D.data; })
      .finally(() => { D.loading = null; });
    return D.loading;
  }
  const runningJobs = (app) => (app.jobs || []).filter((j) => j.status !== 'EXITED');
  const busyJob = (app) => runningJobs(app).find((j) => HEAVY.includes(j.kind));
  const hotOf = (app) => { const o = (app.bugs || {}).open || {}; return (o.urgent || 0) + (o.high || 0); };
  function featCount(app) {
    let m = 0, t = 0;
    for (const w of Object.values((app.features || {}).by_wave || {})) { m += w.merged || 0; t += w.total || 0; }
    return { m, t };
  }

  /* ---------- phần tử nhỏ ---------- */
  function priEl(p) { return p ? h('span', { class: 'dv-pri dv-' + (PRIS.includes(p) ? p : 'low'), text: p }) : null; }
  function statusTone(s) {
    s = String(s || '');
    if (/^(done|merged|closed)$/.test(s)) return 't-run';
    if (/^(reopened|blocked)$/.test(s)) return 't-dead';
    if (/^(open)$/.test(s)) return 't-human';
    if (/^(in_progress|in_review|approved)$/.test(s)) return 't-done';
    return 't-idle';
  }
  function statusPill(s, raw) { return s ? h('span', { title: raw && raw !== s ? raw : null }, pill(statusTone(s), s)) : null; }
  function storeTone(s) {
    if (s === 'READY_FOR_SALE') return 't-run';
    if (s === 'REJECTED') return 't-dead';
    if (s === 'WAITING_FOR_REVIEW' || s === 'IN_REVIEW') return 't-human';
    return 't-done';
  }
  function meter(m, t) {
    const pct = t ? Math.round((m / t) * 100) : 0;
    return h('div', { class: 'bar', role: 'img', 'aria-label': m + '/' + t + ' xong' },
      h('span', { style: 'width:' + pct + '%;background:' + (pct >= 100 ? 'var(--green)' : 'var(--blue)') }));
  }
  function openCounts(o) {
    o = o || {};
    return h('span', { class: 'dv-counts' }, PRIS.map((p) => h('span', { class: 'dv-' + p, text: (o[p] || 0) + ' ' + p })));
  }
  function tile(label, value, sub, extra) {
    return h('div', { class: 'stat tile', style: 'cursor:default' }, h('span', { class: 'lbl', text: label }),
      typeof value === 'string' ? h('span', { class: 'v', text: value }) : value, sub ? (typeof sub === 'string' ? h('span', { class: 's', text: sub }) : sub) : null, extra || null);
  }
  function setHash(hash) {
    // đổi địa chỉ mà không vẽ lại cả trang (không phát hashchange)
    try { history.replaceState(null, '', hash); } catch (e) { /* bỏ qua */ }
  }
  /* đóng khung chi tiết: chỉ trả địa chỉ về #/dev/<slug> khi vẫn đang ở địa chỉ chi tiết (bấm sang tab khác thì để yên) */
  function backTo(app) {
    if (/^#\/dev\/[^/]+\/(bug|feat)\//.test(location.hash)) setHash('#/dev/' + encodeURIComponent(app.slug));
  }

  /* ---------- khung chi tiết: bug / tính năng / file ---------- */
  function lightbox(img) {
    const d = h('dialog', { class: 'dv-lb', 'aria-label': img.name },
      h('img', { src: img.url, alt: img.name }), h('p', { text: img.name + ' — bấm để đóng' }));
    d.addEventListener('click', () => d.close());
    d.addEventListener('close', () => d.remove());
    document.body.append(d);
    d.showModal();
  }
  function bugRow(app, id) { return ((app.bugs || {}).rows || []).find((r) => r.id === id) || null; }

  function openBug(app, id) {
    setHash('#/dev/' + encodeURIComponent(app.slug) + '/bug/' + encodeURIComponent(id));
    const row = bugRow(app, id);
    const body = h('div', { class: 'sec' }, h('p', { class: 'empty', text: 'Đang tải ' + id + '…' }));
    const ta = h('textarea', { class: 'textarea', rows: '3', maxlength: '2000', id: 'dv-note-' + id, placeholder: 'vd: làm bug này trước, khách đang phàn nàn' });
    const sel = h('select', { class: 'hqf-s', 'aria-label': 'Đổi ưu tiên' },
      h('option', { value: '', text: 'Giữ ưu tiên' + (row && row.pri ? ' (' + row.pri + ')' : '') }), PRIS.map((p) => h('option', { value: p, text: '→ ' + p })));
    const send = h('button', { class: 'btn primary', type: 'button' }, 'Gửi cho dev');
    send.addEventListener('click', async () => {
      const text = ta.value.trim();
      if (!text) { ta.focus(); toast(false, 'Cần viết lời nhắn', ''); return; }
      send.disabled = true;
      const r = await act({ action: 'devnote', slug: app.slug, text, bug: id, pri: sel.value || undefined }, { okMsg: 'Đã gửi lời nhắn về ' + id });
      send.disabled = false;
      if (r.ok) { ta.value = ''; sel.value = ''; HQ.localLog('Anh nhắn dev về ' + id); }
    });
    const msgBox = h('div', { class: 'dv-box' },
      h('label', { class: 'lbl', for: ta.id, text: 'Nhắn dev về bug này — đang có việc dev chạy thì chèn ngay, không thì để cho lượt sau. Không sửa BUGS.md.' }),
      ta, h('div', { class: 'dv-row' }, sel, send));
    HQ.drawer({
      title: id + (row && row.title ? ' · ' + cut(row.title, 80) : ''),
      body: [row ? h('div', { class: 'dv-row' }, priEl(row.pri), statusPill(row.status), row.type ? pill('t-idle', row.type) : null,
        row.comp ? pill('t-idle', row.comp) : null, row.assignee ? h('span', { class: 'dv-why', text: 'người làm: ' + row.assignee }) : null) : null,
      body, msgBox],
      onClose: () => backTo(app),
    });
    getJSON('/api/dev/' + encodeURIComponent(app.slug) + '/bug/' + encodeURIComponent(id)).then((d) => {
      const imgs = (d.images || []).map((im) => h('button', { type: 'button', class: 'dv-img', onclick: () => lightbox(im), 'aria-label': 'Phóng to ' + im.name },
        h('img', { src: im.url, alt: im.name, loading: 'lazy' }), h('span', { text: im.name })));
      body.replaceChildren(
        imgs.length ? h('div', { class: 'sec' }, h('span', { class: 'lbl', text: 'Bằng chứng (' + imgs.length + ' ảnh) — bấm để phóng to' }), h('div', { class: 'dv-imgs' }, imgs)) : null,
        h('span', { class: 'lbl mono', text: d.path || '' }),
        h('div', { class: 'md' }, md(d.md || '(trống)')));
    }).catch((e) => {
      body.replaceChildren(h('p', { class: 'empty', text: e.status === 404 ? 'Chưa có file qa/bugs/' + id + '*.md (chỉ có dòng trong BUGS.md).' : 'Không đọc được (' + e.message + ').' }));
    });
  }

  function openDoc(app, url, title, hash) {
    if (hash) setHash(hash);
    const box = h('div', { class: 'md' }, h('p', { class: 'empty', text: 'Đang tải…' }));
    HQ.drawer({ title, body: box, onClose: hash ? () => backTo(app) : null });
    getJSON(url).then((d) => {
      box.replaceChildren(h('span', { class: 'lbl mono', text: d.path || '' }), ...md(d.md || '(trống)'));
    }).catch((e) => {
      box.replaceChildren(h('p', { class: 'empty', text: e.status === 404 ? 'Chưa có file này.' : 'Không đọc được (' + e.message + ').' }));
    });
  }
  function openFeat(app, id) {
    const row = ((app.features || {}).rows || []).find((r) => r.id === id);
    openDoc(app, '/api/dev/' + encodeURIComponent(app.slug) + '/feat/' + encodeURIComponent(id), id + (row && row.title ? ' · ' + cut(row.title, 80) : ''),
      '#/dev/' + encodeURIComponent(app.slug) + '/feat/' + encodeURIComponent(id));
  }
  function openFile(app, name) {
    openDoc(app, '/api/dev/' + encodeURIComponent(app.slug) + '/file?name=' + encodeURIComponent(name), (FILE_LABEL[name] || name) + ' · ' + app.slug);
  }

  /* ---------- hành động ---------- */
  function doTest(app) {
    return HQ.confirmAct({
      title: 'Chạy test–fix · ' + app.name,
      text: 'Mở vòng /izi-team:team (không phát hành) trong ' + (app.dir || app.slug) + '. Việc nặng: chiếm một chỗ MAX_BUILDS tới khi xong.',
      ok: 'Chạy test–fix', okMsg: 'Đã mở test–fix ' + app.slug,
      fields: [
        { name: 'level', type: 'radio', label: 'Mức sửa', value: '', options: [
          { v: '', label: 'Mặc định', hint: 'sửa Urgent · High · Medium' }, { v: 'quick', label: 'Nhanh (quick)', hint: 'chỉ Urgent · High' },
          { v: 'all', label: 'Tất cả (all)', hint: 'cả Low' }] },
        { name: 'note', type: 'textarea', label: 'Yêu cầu thêm (tuỳ chọn)', maxlength: 1000,
          placeholder: 'vd: ưu tiên màn thanh toán; đổi chữ nút Đăng ký thành Bắt đầu', hint: 'ghi vào handoff/CHANGE-….md, team đọc trước khi làm' }],
      body: (v) => ({ action: 'team', slug: app.slug, op: 'test', level: v.level, note: v.note }),
    });
  }
  function doRelease(app) {
    const noFinal = !app.final_report;
    return HQ.confirmAct({
      title: 'Phát hành ' + app.name + '?', danger: true, ok: 'Phát hành', okMsg: 'Đã mở phát hành ' + app.slug,
      text: (noFinal ? 'Chưa có FINAL_REPORT — vòng QA chưa xong. ' : '') +
        'Mở /izi-team:team quick ở bước phát hành: build bản ký, nộp store theo cấu hình PHÁT HÀNH của app. Đây là cổng G4 — anh duyệt trực tiếp.',
      fields: [
        noFinal ? { name: 'sure', type: 'checkbox', label: 'Vẫn phát hành dù QA chưa có báo cáo cuối', required: true } : null,
        { name: 'note', type: 'textarea', label: 'Ghi chú cho release (tuỳ chọn)', maxlength: 1000, placeholder: 'vd: chỉ iOS, giữ Pending Developer Release' }].filter(Boolean),
      body: (v) => ({ action: 'team', slug: app.slug, op: 'release', note: v.note }),
    });
  }
  function doFeedback(app) {
    return HQ.confirmAct({
      title: 'Xử lý phản hồi người dùng · ' + app.name, ok: 'Mở việc', okMsg: 'Đã mở xử lý phản hồi ' + app.slug,
      text: 'Mở /izi-team:team feedback: đọc phản hồi từ marketing/store, chuyển thành bug hoặc tính năng rồi sửa. Việc nặng.',
      fields: [{ name: 'note', type: 'textarea', label: 'Ghi chú (tuỳ chọn)', maxlength: 1000 }],
      body: (v) => ({ action: 'team', slug: app.slug, op: 'feedback', note: v.note }),
    });
  }
  async function doStoreCheck(app, btn) {
    btn.disabled = true;
    const r = await act({ action: 'team', slug: app.slug, op: 'storecheck' }, { toast: false });
    btn.disabled = false;
    const warn = [3, 4].includes(r.rc);
    toast(r.ok ? true : warn ? 'warn' : false, r.ok ? 'Đã mở kiểm trạng thái store' : warn ? 'Chưa làm được lúc này' : 'Không làm được', r.output || r.error || '');
    if (r.ok) HQ.localLog('Anh mở kiểm store ' + app.slug);
  }
  function doNote(app) {
    const open = ((app.bugs || {}).rows || []).filter((b) => b.open);
    const job = busyJob(app);
    return HQ.confirmAct({
      title: 'Nhắn dev · ' + app.name, ok: 'Gửi', okMsg: 'Đã gửi lời nhắn',
      text: job ? job.name + ' đang chạy — lời nhắn được chèn vào phiên ở lần dùng công cụ kế tiếp.' : 'Không có việc dev nào đang chạy — lời nhắn thành lời dặn cho lượt sau (ORDERS).',
      fields: [
        { name: 'text', type: 'textarea', label: 'Lời nhắn', required: true, maxlength: 2000, placeholder: 'vd: màn đăng nhập phải có nút Quên mật khẩu' },
        { name: 'bug', type: 'select', label: 'Về bug (tuỳ chọn)', value: '', options: [{ v: '', label: '— không gắn bug —' }].concat(open.map((b) => ({ v: b.id, label: b.id + ' · ' + (b.pri || '?') + ' · ' + cut(b.title || '', 60) }))) },
        { name: 'pri', type: 'select', label: 'Đổi ưu tiên bug (tuỳ chọn)', value: '', options: [{ v: '', label: 'Giữ nguyên' }].concat(PRIS.map((p) => ({ v: p, label: '→ ' + p }))) }],
      body: (v) => {
        if (v.pri && !v.bug) throw new Error('Chọn bug để đổi ưu tiên.');
        return { action: 'devnote', slug: app.slug, text: v.text, bug: v.bug || undefined, pri: v.pri || undefined };
      },
    });
  }

  /* ---------- đầu trang app ---------- */
  function headPanel(app) {
    const st = app.state || {};
    const fc = featCount(app), b = app.bugs || {}, o = b.open || {};
    const openN = PRIS.reduce((s, p) => s + (o[p] || 0), 0);
    const store = app.store || null;
    const run = runningJobs(app);
    const busy = busyJob(app);
    const why = busy ? busy.name + ' đang chạy — đợi xong (hoặc Nhắn dev)' : null;
    const btn = (label, cls, fn, dis) => h('button', { class: 'btn ' + cls, type: 'button', disabled: !!dis, title: dis ? why : null, onclick: fn }, label);
    const storeBtn = h('button', { class: 'btn ghost', type: 'button', disabled: run.some((j) => j.kind === 'store'), title: 'Đọc trạng thái duyệt trên App Store Connect / Google Play (chỉ GET), ghi vào STORE.md' }, 'Kiểm trạng thái store');
    storeBtn.addEventListener('click', () => doStoreCheck(app, storeBtn));
    const meta = [
      ['Việc kế tiếp', app.next], ['Team', st.status ? st.status + (st.reason ? ' — ' + st.reason : '') : null], ['MỨC FIX', app['mức_fix']],
      ['ENV_MODE', app.env_mode], ['Nhật ký', st.last_log ? cut(st.last_log, 140) : null],
    ].filter((x) => x[1]);
    const p = HQ.box(app.name, app.dir || '');
    p.el.append(
      h('div', { class: 'dv-head' }, app.stage ? pill('t-done', app.stage) : null,
        st.status ? pill(st.status === 'RUNNING' ? 't-run' : st.status === 'NEED_HUMAN' ? 't-human' : 't-idle', 'team: ' + st.status) : null,
        app.final_report ? null : h('span', { class: 'dv-why', text: 'chưa có FINAL_REPORT' })),
      meta.length ? h('div', { class: 'dv-meta' }, meta.map(([k, v]) => h('span', null, h('b', { text: k }), v))) : null,
      h('div', { class: 'tiles' },
        tile('Tính năng', fc.t ? fc.m + '/' + fc.t : '–', fc.t ? 'merged / tổng (không tính dropped)' : 'chưa có FEATURES.md', fc.t ? meter(fc.m, fc.t) : null),
        tile('Bug mở', String(openN), openCounts(o)),
        tile('Store', store && store.status_guess ? pill(storeTone(store.status_guess), store.status_guess) : h('span', { class: 'v', text: '–' }),
          store ? (store.updated ? 'cập nhật ' + store.updated : 'STORE.md') : 'chưa có qa/STORE.md'),
        tile('Việc đang chạy', run.length ? h('span', { class: 'dv-tile-jobs' }, run.map((j) => h('a', { href: HQ.jobHref(j.name), text: j.name + ' · ' + j.status }))) : h('span', { class: 'v', text: '0' }),
          run.length ? null : (app.jobs || []).length ? 'gần nhất: ' + app.jobs[0].name + (app.jobs[0].end ? ' · ' + whenS(app.jobs[0].end) : '') : 'chưa mở việc nào')),
      h('div', { class: 'dv-acts' },
        btn('Chạy test–fix', 'primary', () => doTest(app), busy),
        btn('Phát hành', 'danger', () => doRelease(app), busy),
        btn('Xử lý phản hồi người dùng', 'ghost', () => doFeedback(app), busy),
        storeBtn,
        btn('Văn phòng pixel', 'outline', () => HQ.openOffice(app.slug)),
        btn('Nhắn dev', 'outline', () => doNote(app))),
      why ? h('span', { class: 'dv-why', text: why }) : null);
    return p.el;
  }

  /* ---------- tab con ---------- */
  function featPane(app) {
    const f = app.features || {}, rows = f.rows || [];
    if (!rows.length) return h('p', { class: 'empty', text: 'Chưa có qa/FEATURES.md (app không làm theo /team-build, hoặc BA chưa chia gói).' });
    const waves = [];
    for (const r of rows) { let w = waves.find((x) => x.id === r.wave); if (!w) { w = { id: r.wave, rows: [] }; waves.push(w); } w.rows.push(r); }
    const cols = [
      { key: 'id', title: 'ID', w: '96px', render: (r) => h('span', { class: 'mono', text: r.id }) },
      { key: 'pri', title: 'Ưu tiên', w: '84px' }, { key: 'comp', title: 'Thành phần' },
      { key: 'status', title: 'Trạng thái', render: (r) => statusPill(r.status, r.status_raw) },
      { key: 'title', title: 'Tên', main: true }, { key: 'assignee', title: 'Người làm' }];
    return h('div', { class: 'sec' }, waves.map((w) => {
      const bw = (f.by_wave || {})[w.id] || { merged: 0, total: 0 };
      return h('div', { class: 'dv-wave' },
        h('div', { class: 'dv-wave-h' }, h('h3', { text: 'Đợt ' + w.id }), h('span', { class: 'lbl', text: 'merged ' + bw.merged + '/' + bw.total }), meter(bw.merged, bw.total)),
        HQ.table({ cols, rows: w.rows, onRow: (r) => openFeat(app, r.id), empty: 'Không có tính năng.' }));
    }));
  }

  function bugPane(app) {
    const rows = (app.bugs || {}).rows || [];
    if (!rows.length) return h('p', { class: 'empty', text: 'Chưa có bug nào trong qa/BUGS.md.' });
    const count = (k) => { const m = {}; rows.forEach((r) => { const v = r[k] || '?'; m[v] = (m[v] || 0) + 1; }); return m; };
    const opts = (m, order) => Object.keys(m).sort((a, b) => (order ? order.indexOf(a) - order.indexOf(b) : a.localeCompare(b))).map((v) => ({ v, label: v, n: m[v] }));
    const nOpen = rows.filter((r) => r.open).length;
    const chips = [
      { key: 'st', label: 'Trạng thái', options: [{ v: 'open', label: 'Đang mở', n: nOpen }].concat(opts(count('status'))) },
      { key: 'pri', label: 'Ưu tiên', options: opts(count('pri'), PRIS.concat(['?'])) },
      { key: 'type', label: 'Loại', options: opts(count('type')) },
      { key: 'comp', label: 'Thành phần', options: opts(count('comp')) }];
    const cols = [
      { key: 'id', title: 'ID', w: '92px', render: (r) => h('span', { class: 'mono', text: r.id }) },
      { key: 'pri', title: 'Ưu tiên', w: '86px', render: (r) => priEl(r.pri), sort: (r) => { const i = PRIS.indexOf(r.pri); return i < 0 ? 9 : i; } },
      { key: 'type', title: 'Loại' }, { key: 'comp', title: 'Thành phần' },
      { key: 'status', title: 'Trạng thái', render: (r) => statusPill(r.status) },
      { key: 'title', title: 'Tên', main: true }, { key: 'assignee', title: 'Người làm', render: (r) => (r.assignee ? cut(r.assignee, 40) : null) }];
    const tbl = HQ.table({ cols, rows: [], sortKey: 'pri', onRow: (r) => openBug(app, r.id), empty: 'Không có bug khớp bộ lọc.' });
    const info = h('span', { class: 'lbl' });
    function apply(v) {
      const q = String(v.q || '').trim().toLowerCase();
      const list = rows.filter((r) => (v.st === 'open' ? r.open : !v.st || r.status === v.st) && (!v.pri || (r.pri || '?') === v.pri) &&
        (!v.type || (r.type || '?') === v.type) && (!v.comp || (r.comp || '?') === v.comp) &&
        (!q || (r.id + ' ' + (r.title || '') + ' ' + (r.assignee || '')).toLowerCase().includes(q)));
      tbl.update(list);
      info.textContent = list.length + ' / ' + rows.length + ' bug';
    }
    const bar = HQ.filters({ key: 'dev-bugs', chips, search: { placeholder: 'Tìm mã, tên, người làm…' } }, { st: 'open' }, apply);
    apply(bar.value());
    return h('div', { class: 'sec' }, bar, info, tbl);
  }

  function storePane(app) {
    const s = app.store, out = [];
    const files = [['STORE', !!s], ['RELEASE_NOTES', !!app.release_notes], ['STORE_REVIEW', !!app.store_review], ['FINAL_REPORT', !!app.final_report]]
      .concat((app.handoff || []).map((x) => [x.name.replace(/\.md$/, ''), true]));
    out.push(h('div', { class: 'dv-files' }, files.filter((x) => x[1]).map(([n]) => h('button', { class: 'btn outline', type: 'button', onclick: () => openFile(app, n) }, 'Mở ' + (FILE_LABEL[n] || n)))));
    if (s) {
      out.push(h('dl', { class: 'kv' },
        h('dt', { text: 'Nền tảng' }), h('dd', { text: s.platforms || '–' }),
        h('dt', { text: 'Trạng thái' }), h('dd', null, s.status_guess ? pill(storeTone(s.status_guess), s.status_guess) : '– (chưa thấy trong STORE.md — bấm Kiểm trạng thái store)'),
        h('dt', { text: 'Cập nhật' }), h('dd', { text: s.updated || '–' })));
      out.push(h('div', { class: 'md' }, md((s.lines || []).join('\n'))));
    } else out.push(h('p', { class: 'empty', text: 'Chưa có qa/STORE.md — release ghi khi chuẩn bị nộp store.' }));
    if (app.release_notes) {
      const p = HQ.box('Release notes', app.release_notes.path);
      p.el.append(h('div', { class: 'md' }, md(app.release_notes.head || '')));
      out.push(p.el);
    }
    for (const x of app.handoff || []) {
      const p = HQ.box(x.name, (x.open || []).length ? (x.open.length + ' việc còn vướng') : 'không còn vướng');
      if ((x.open || []).length) p.el.append(h('ul', { class: 'dv-list' }, x.open.map((t) => h('li', { text: t }))));
      out.push(p.el);
    }
    return h('div', { class: 'sec' }, out);
  }

  function blkPane(app, rerender) {
    const all = app.blockers || [], open = all.filter((b) => b.open);
    const list = D.allBlk ? all : open;
    const toggle = all.length > open.length ? h('button', { class: 'btn outline', type: 'button', onclick: () => { D.allBlk = !D.allBlk; rerender(); } },
      D.allBlk ? 'Chỉ hiện đang chặn' : 'Hiện cả đã xong (' + (all.length - open.length) + ')') : null;
    return h('div', { class: 'sec' },
      h('div', { class: 'dv-row' }, h('span', { class: 'lbl', text: open.length + ' đang chặn · ' + all.length + ' dòng trong qa/BLOCKERS.md' }), toggle,
        all.length ? h('button', { class: 'btn outline', type: 'button', onclick: () => openFile(app, 'BLOCKERS') }, 'Mở BLOCKERS.md') : null),
      list.length ? h('ul', { class: 'dv-list' }, list.map((b) => h('li', { class: b.open ? null : 'done' }, b.id ? h('b', { text: b.id }) : null, cut(String(b.text || '').replace(b.id || '\u0000', '').trim(), 600))))
        : h('p', { class: 'empty', text: all.length ? 'Không còn gì chặn.' : 'Chưa có qa/BLOCKERS.md.' }));
  }

  /* ---------- trang ---------- */
  function DevView(params) {
    const wantSlug = params[0] || null, kind = params[1] || null, wantId = params[2] || null;
    const chipBox = h('nav', { class: 'dv-chips', 'aria-label': 'Chọn app' });
    const top = h('header', { class: 'top' }, h('h1', { style: 'font-size:16px;font-weight:700', text: 'Dev' }), chipBox,
      h('span', { class: 'top-meta', text: 'qa/ của izi-team · nút → company.sh team …' }));
    const body = h('div', { class: 'wrap' }, h('p', { class: 'empty', text: 'Đang tải…' }));
    const el = h('div', null, top, body);
    let sig = '', opened = false, jobSig = '', timer = null;
    if (kind === 'bug' || kind === 'feat') D.sub = kind;

    function draw(force) {
      const apps = (D.data || {}).apps || [];
      if (!D.data) {
        if (D.err) body.replaceChildren(h('div', { class: 'band red', role: 'alert' }, h('strong', { text: 'Không đọc được /api/dev.' }), h('span', { class: 'sub', text: String(D.err.message || D.err) })));
        return;
      }
      if (!apps.length) {
        chipBox.replaceChildren();
        body.replaceChildren(h('p', { class: 'empty', text: 'Chưa có app nào có thư mục qa/ (izi-team chưa chạy). App vào giai đoạn build thì hiện ở đây.' }));
        return;
      }
      const app = apps.find((a) => a.slug === wantSlug) || apps[0];
      const s = JSON.stringify(app) + '|' + D.sub + '|' + D.allBlk + '|' + apps.map((a) => a.slug + hotOf(a)).join(',');
      if (s === sig && !force) return;
      sig = s;
      chipBox.replaceChildren(...(apps.length > 1 ? apps.map((a) => {
        const hot = hotOf(a);
        return h('a', { class: 'chip' + (hot ? ' warn' : ''), href: '#/dev/' + encodeURIComponent(a.slug), 'aria-current': a.slug === app.slug ? 'page' : null },
          a.name || a.slug, hot ? ' · ' + hot + ' gấp' : '');
      }) : []));
      const missing = wantSlug && wantSlug !== app.slug
        ? h('div', { class: 'band amber' }, h('strong', { text: 'Không có app ' + wantSlug + ' (hoặc app chưa có qa/).' }), h('span', { class: 'sub', text: 'Đang xem ' + app.slug + '.' })) : null;
      const counts = { feat: ((app.features || {}).rows || []).length, bug: PRIS.reduce((n, p) => n + (((app.bugs || {}).open || {})[p] || 0), 0),
        blk: (app.blockers || []).filter((b) => b.open).length };
      const seg = h('div', { class: 'seg', role: 'tablist', 'aria-label': 'Phần của app' }, SUBS.map(([id, label]) =>
        h('button', { type: 'button', role: 'tab', 'aria-selected': String(D.sub === id), 'aria-pressed': String(D.sub === id),
          onclick: () => { D.sub = id; draw(true); } }, label + (counts[id] != null ? ' (' + counts[id] + ')' : ''))));
      const pane = D.sub === 'bug' ? bugPane(app) : D.sub === 'store' ? storePane(app) : D.sub === 'blk' ? blkPane(app, () => draw(true)) : featPane(app);
      body.replaceChildren(...[missing, headPanel(app), h('section', { class: 'panel' }, seg, pane)].filter(Boolean));
      if (!opened && kind && wantId && app.slug === wantSlug) {
        opened = true;
        if (kind === 'bug') openBug(app, wantId); else if (kind === 'feat') openFeat(app, wantId);
      }
    }
    function refresh() { return load().then(() => draw()); }
    refresh();
    timer = setInterval(() => { if (!document.hidden) refresh(); }, 20000);
    return {
      el,
      update(st) {
        // việc của app mở/xong (thấy qua /api/state) → đọc lại /api/dev ngay
        const js = ((st && st.jobs) || []).filter((j) => /\.(qa|build|release|feedback|store)$/.test(j.name || '')).map((j) => j.name + ':' + j.status).join(',');
        if (js !== jobSig) { const first = !jobSig; jobSig = js; if (!first) refresh(); }
      },
      destroy() { clearInterval(timer); },
    };
  }

  HQ.tab({
    id: 'dev', title: 'Dev', order: 20,
    badge: (st) => { const d = (st.summary || {}).dev; return d && typeof d.bugs_hot === 'number' ? d.bugs_hot : null; },
    view: (params) => DevView(params || []),
  });
})();

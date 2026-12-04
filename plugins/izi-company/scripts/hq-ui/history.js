/* =====================================================================
   Trụ sở izi-company — history.js: tab Nhật ký (#/history) — docs/hq/CONTROL-SPEC.md §6.2.
   GET /api/history (DECISIONS.md + hq-actions.log + Nhật ký STATE.md, lọc ở server, 100 dòng một trang) vẽ thành dòng thời gian
   nhóm theo ngày, nhãn màu như cột Nhật ký ở Tổng quan; cột phải: báo cáo ngày (GET /api/reports) → #/report/<ngày>.
   Chỉ dùng HQ.*; không khai báo biến toàn cục.
   ===================================================================== */
(function () {
  'use strict';
  const HQ = window.HQ;
  if (!HQ) return;
  const h = HQ.h;
  const PAGE = 100;
  const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
  const SRC = [['decisions', 'Quyết định'], ['actions', 'Anh bấm ở Trụ sở'], ['log', 'Nhật ký điều phối']];
  const SRC_SHORT = { decisions: 'quyết định', actions: 'Trụ sở', log: 'điều phối' };
  const WHO = [['anh', 'Anh'], ['ceo', 'CEO'], ['dieuphoi', 'Điều phối'], ['team', 'Team']];
  const DOW = ['Chủ nhật', 'Thứ hai', 'Thứ ba', 'Thứ tư', 'Thứ năm', 'Thứ sáu', 'Thứ bảy'];

  /* nhãn như cột Nhật ký ở Tổng quan (home.js logTag) — cùng lớp màu .tag.anh/.tq/.loi/.mo/.gc */
  const ANH_RE = /(^|[^\p{L}])anh(?=$|[^\p{L}])/iu;
  function logTag(who, text) {
    if (/^anh\b/.test(who || '') || ANH_RE.test(text)) return ['anh', 'anh'];
    if (who === 'CEO' || /^điều phối/.test(who || '')) return ['tự quyết', 'tq'];
    if (/EXITED\((?!0\))|lỗi|chết|LỖI/.test(text)) return ['lỗi', 'loi'];
    if (/(^|\s)mở\s/i.test(text)) return ['mở việc', 'mo'];
    return ['ghi chú', 'gc'];
  }
  function tagOf(it) {
    const text = String(it.what || '');
    if (it.src === 'actions') return it.rc ? ['anh · lỗi', 'loi'] : ['anh', 'anh'];
    if (it.src === 'log') return logTag(it.who === 'anh' ? 'anh' : null, text);
    if (it.who && !/^(anh|CEO)$/.test(it.who) && !/^điều phối/.test(it.who)) return [it.who, 'gc'];
    return logTag(it.who, text);
  }
  const pad = (n) => String(n).padStart(2, '0');
  function dayTitle(d) {
    if (!d) return 'Không rõ ngày';
    const [y, m, dd] = d.split('-').map(Number);
    const t = new Date(y, m - 1, dd);
    const now = new Date(HQ.nowS() * 1000);
    const today = now.getFullYear() + '-' + pad(now.getMonth() + 1) + '-' + pad(now.getDate());
    const yd = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1);
    const yest = yd.getFullYear() + '-' + pad(yd.getMonth() + 1) + '-' + pad(yd.getDate());
    const rel = d === today ? 'Hôm nay · ' : d === yest ? 'Hôm qua · ' : '';
    return rel + DOW[t.getDay()] + ', ' + pad(dd) + '/' + pad(m) + '/' + y;
  }
  function load(key, def) { try { const v = JSON.parse(localStorage.getItem(key) || 'null'); return v && typeof v === 'object' ? v : def; } catch (e) { return def; } }
  function save(key, v) { try { localStorage.setItem(key, JSON.stringify(v)); } catch (e) { /* bỏ qua */ } }

  (function css() {
    if (document.getElementById('hh-css')) return;
    const s = document.createElement('style');
    s.id = 'hh-css';
    s.textContent = [
      '.hh-head{display:flex;flex-wrap:wrap;align-items:baseline;gap:6px 14px}',
      '.hh-head h1{font-size:18px;font-weight:700}',
      '.hh-dates{display:flex;flex-wrap:wrap;align-items:center;gap:8px;font-size:13px}',
      '.hh-dates input{background:var(--deep);border:1px solid #343B4C;border-radius:8px;padding:5px 8px;color:var(--ink);color-scheme:dark;max-width:100%}',
      '.hh-day{display:flex;flex-direction:column;gap:10px;min-width:0}',
      '.hh-day+.hh-day{border-top:1px solid var(--line2);padding-top:14px}',
      '.hh-dh{display:flex;align-items:baseline;gap:10px;font-weight:700;font-size:13px;color:var(--head)}',
      '.hh-dh .lbl{font-weight:400}',
      '.hh-meta{display:flex;flex-wrap:wrap;align-items:center;gap:4px 8px;min-width:0}',
      '.hh-src{font-size:11px;color:var(--muted);border:1px solid var(--line);border-radius:5px;padding:0 6px}',
      '.hh-app{font-size:11px;font-family:var(--mono);background:var(--chip);border:1px solid var(--line);border-radius:5px;padding:0 6px;color:var(--ink2);cursor:pointer}',
      '.hh-app:hover{border-color:#4D5B80}',
      '.hh-rc{font-size:11px;font-weight:600;color:var(--red)}',
      '.hh-reps{list-style:none;margin:0;padding:0;display:flex;flex-direction:column;gap:2px}',
      '.hh-reps a{display:flex;justify-content:space-between;gap:10px;padding:6px 8px;border-radius:6px;text-decoration:none;color:var(--ink2);font-size:13px}',
      '.hh-reps a:hover{background:var(--chip);color:var(--ink)}',
      '.hh-reps a .mono{font-size:12px;color:var(--muted)}',
    ].join('\n');
    document.head.append(s);
  })();

  /* =====================================================================
     MÀN NHẬT KÝ
     ===================================================================== */
  function HistoryView() {
    const STORE_DATES = 'hq.history.dates';
    let f = Object.assign({ src: '', who: '', app: '', q: '' }, {});
    const dates = Object.assign({ from: '', to: '' }, load(STORE_DATES, {}));
    let items = [], total = 0, facets = { src: {}, who: {}, app: {} }, offset = 0, seq = 0, loading = false, err = null;
    let sig = null, alive = true;

    const head = h('div', { class: 'hh-head' }, h('h1', { text: 'Nhật ký' }),
      h('span', { class: 'lbl', text: 'quyết định (DECISIONS.md) · nút anh bấm ở Trụ sở · nhật ký điều phối (STATE.md)' }));
    const filt = HQ.filters({ key: 'history', chips: chipsDef(), search: { placeholder: 'Tìm trong nhật ký (không cần dấu)…', label: 'Tìm trong nhật ký' } },
      { src: '', who: '', app: '', q: '' }, (v) => { f = v; fetchPage(true); });
    f = Object.assign(f, filt.value());
    const from = h('input', { type: 'date', value: dates.from || '', 'aria-label': 'Từ ngày', onchange: (e) => setDate('from', e.target.value) });
    const to = h('input', { type: 'date', value: dates.to || '', 'aria-label': 'Đến ngày', onchange: (e) => setDate('to', e.target.value) });
    const clearDates = h('button', { class: 'btn ghost', type: 'button', onclick: () => { from.value = ''; to.value = ''; setDate('from', ''); setDate('to', ''); } }, 'Bỏ lọc ngày');
    const dateRow = h('div', { class: 'hh-dates', role: 'group', 'aria-label': 'Khoảng ngày' }, h('span', { class: 'lbl', text: 'Khoảng ngày' }), from, h('span', { class: 'lbl', text: '→' }), to, clearDates);
    const countEl = h('span', { class: 'hint' });
    const listBox = h('div', { class: 'sec', 'aria-live': 'polite' }, h('p', { class: 'empty', text: 'Đang tải nhật ký…' }));
    const moreBtn = h('button', { class: 'btn outline', type: 'button', hidden: true, onclick: () => fetchPage(false) }, 'Xem thêm');
    const main = HQ.box('Dòng thời gian');
    main.head.append(countEl);
    main.el.append(filt, dateRow, listBox, moreBtn);
    const repP = HQ.box('Báo cáo ngày', 'bấm để đọc');
    const repBox = h('div', null, h('p', { class: 'empty', text: 'Đang tải…' }));
    repP.el.append(repBox);
    const el = h('div', { class: 'wrap' }, head,
      h('div', { class: 'cols' }, h('div', { class: 'main' }, main.el), h('aside', { class: 'side', 'aria-label': 'Báo cáo ngày' }, repP.el)));

    function chipsDef() {
      const n = (o, k) => (o && o[k] != null ? o[k] : null);
      const allN = Object.values(facets.src || {}).reduce((a, b) => a + b, 0);
      const apps = Object.keys(facets.app || {}).sort();
      if (f && f.app && !apps.includes(f.app)) apps.push(f.app);
      return [
        { key: 'src', label: 'Nguồn', options: [{ v: '', label: 'Tất cả', n: f && f.src ? null : allN || null }]
          .concat(SRC.map(([v, label]) => ({ v, label, n: n(facets.src, v) }))) },
        { key: 'who', label: 'Ai', options: WHO.map(([v, label]) => ({ v, label, n: n(facets.who, v) })) },
        { key: 'app', label: 'App', options: apps.map((a) => ({ v: a, label: a, n: n(facets.app, a) })) },
      ].filter((c) => c.key !== 'app' || c.options.length);
    }
    function setDate(k, v) {
      dates[k] = DATE_RE.test(v || '') ? v : '';
      save(STORE_DATES, dates);
      fetchPage(true);
    }
    function query(off) {
      const p = new URLSearchParams();
      p.set('src', f.src || 'all');
      if (f.who) p.set('who', f.who);
      if (f.app) p.set('app', f.app);
      if (f.q && f.q.trim()) p.set('q', f.q.trim());
      if (dates.from) p.set('from', dates.from);
      if (dates.to) p.set('to', dates.to);
      p.set('limit', String(PAGE)); p.set('offset', String(off));
      return '/api/history?' + p.toString();
    }
    async function fetchPage(reset) {
      const my = ++seq;
      const off = reset ? 0 : offset;
      loading = true; moreBtn.disabled = true;
      if (reset && !items.length) listBox.replaceChildren(h('p', { class: 'empty', text: 'Đang tải nhật ký…' }));
      try {
        const d = await HQ.getJSON(query(off));
        if (my !== seq || !alive) return;
        items = reset ? d.items || [] : items.concat(d.items || []);
        total = d.total || 0; facets = d.facets || facets; offset = off + (d.items || []).length; err = null;
      } catch (e) {
        if (my !== seq || !alive) return;
        err = e;
      }
      loading = false; moreBtn.disabled = false;
      draw();
    }
    function draw() {
      filt.update(chipsDef());
      countEl.textContent = err ? '' : total + ' dòng' + (items.length < total ? ' · đang xem ' + items.length : '');
      moreBtn.hidden = !!err || items.length >= total;
      moreBtn.textContent = 'Xem thêm ' + Math.min(PAGE, total - items.length) + ' dòng';
      if (err) {
        listBox.replaceChildren(h('div', { class: 'band red', role: 'alert' }, h('strong', { text: 'Không đọc được nhật ký.' }),
          h('span', { class: 'sub', text: err.status === 404 ? 'Trụ sở chưa có mảng Nhật ký (hq_settings.py) — chạy /company-setup check.' : String(err.message || err) })));
        return;
      }
      if (!items.length) {
        const filtered = f.src || f.who || f.app || (f.q || '').trim() || dates.from || dates.to;
        listBox.replaceChildren(h('p', { class: 'empty', text: filtered ? 'Không có dòng nào khớp bộ lọc.' : 'Chưa có nhật ký.' }),
          filtered ? h('button', { class: 'btn outline', type: 'button', style: 'align-self:flex-start', onclick: resetAll }, 'Bỏ mọi bộ lọc') : null);
        return;
      }
      const days = [];
      for (const it of items) {
        const d = it.date || '';
        if (!days.length || days[days.length - 1].d !== d) days.push({ d, rows: [] });
        days[days.length - 1].rows.push(it);
      }
      listBox.replaceChildren(...days.map((g) => h('section', { class: 'hh-day', 'aria-label': dayTitle(g.d) },
        h('h3', { class: 'hh-dh' }, dayTitle(g.d), h('span', { class: 'lbl', text: g.rows.length + ' dòng' })),
        h('ol', { class: 'loglist' }, g.rows.map(rowEl)))));
    }
    function rowEl(it) {
      const tag = tagOf(it);
      return h('li', null, h('span', { class: 't', text: it.time || '—' }),
        h('div', { class: 'b' },
          h('div', { class: 'hh-meta' }, h('span', { class: 'tag ' + tag[1], text: tag[0] }),
            h('span', { class: 'hh-src', text: SRC_SHORT[it.src] || it.src }),
            it.app ? h('button', { class: 'hh-app', type: 'button', title: 'Chỉ xem ' + it.app, onclick: () => { filt.set(Object.assign(filt.value(), { app: it.app })); f = filt.value(); fetchPage(true); } }, it.app) : null,
            it.code ? h('span', { class: 'code', text: it.code, title: 'Đảo lại: /company reject ' + it.code + ' "lý do"' }) : null,
            it.src === 'actions' && it.rc ? h('span', { class: 'hh-rc', text: 'mã ' + it.rc }) : null,
            it.heavy ? h('span', { class: 'lbl', text: 'nặng' }) : null),
          h('span', { class: 'x', text: it.what || '' }),
          it.why ? h('span', { class: 'lbl', text: 'vì: ' + it.why }) : null,
          it.who && it.src === 'decisions' && !/^(anh|CEO)$/.test(it.who) ? h('span', { class: 'lbl', text: 'ai: ' + it.who }) : null,
          it.remote ? h('span', { class: 'lbl', text: 'từ xa: ' + it.remote }) : null));
    }
    function resetAll() {
      filt.set({ src: '', who: '', app: '', q: '' }); f = filt.value();
      from.value = ''; to.value = ''; dates.from = ''; dates.to = ''; save(STORE_DATES, dates);
      fetchPage(true);
    }

    async function loadReports() {
      try {
        const d = await HQ.getJSON('/api/reports');
        if (!alive) return;
        const list = d.dates || [];
        if (!list.length) { repBox.replaceChildren(h('p', { class: 'empty', text: 'Chưa có báo cáo ngày nào.' })); return; }
        let all = false;
        const ul = h('ul', { class: 'hh-reps' });
        const more = h('button', { class: 'btn ghost', type: 'button', onclick: () => { all = !all; fill(); } });
        const fill = () => {
          ul.replaceChildren(...(all ? list : list.slice(0, 30)).map((dt) => h('li', null,
            h('a', { href: '#/report/' + encodeURIComponent(dt) }, h('span', { text: dayTitle(dt) }), h('span', { class: 'mono', text: dt })))));
          more.hidden = list.length <= 30;
          more.textContent = all ? 'Thu gọn' : 'Xem cả ' + list.length + ' báo cáo';
        };
        fill();
        repBox.replaceChildren(ul, more);
      } catch (e) {
        if (alive) repBox.replaceChildren(h('p', { class: 'empty', text: 'Không đọc được danh sách báo cáo (' + e.message + ').' }));
      }
    }

    return {
      el,
      update(st) {
        // có quyết định / nhật ký mới (state 3 giây một lần) mà anh đang xem trang đầu → tải lại trang đầu
        const s = JSON.stringify([(st.decisions || [])[0] || null, (st.log || [])[0] || null]);
        if (sig !== null && s !== sig && !loading && items.length <= PAGE) fetchPage(true);
        sig = s;
      },
      mounted() { fetchPage(true); loadReports(); },
      destroy() { alive = false; },
    };
  }

  HQ.tab({ id: 'history', title: 'Nhật ký', order: 50, href: '#/history', view: () => HistoryView() });
})();

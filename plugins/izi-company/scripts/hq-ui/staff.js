/* Tab Nhân sự (docs/hq/CONTROL-SPEC.md §8) — nhân viên izi-staff, hồ sơ tuyển REQ, cổng G7.
   Dữ liệu: GET /api/staff (hq_staff.py). Không có hành động riêng: G7 trả lời qua thẻ của Tổng quan (HQ.inboxCard). */
(function () {
  'use strict';
  const HQ = window.HQ;
  if (!HQ) return;
  const { h, pill, section, box, getJSON, md, whenS } = HQ;
  const REQ_ENDED = /^(đã tuyển\b|dùng\b|không tuyển)/;
  const fileHref = (p) => '#/file/' + encodeURIComponent(p);
  const staffTone = (s) => (s === 'chính thức' ? 't-run' : s === 'thử việc' ? 't-human' : 't-idle');
  const reqTone = (s) => { s = String(s || ''); return /^chờ G7/.test(s) ? 't-human' : REQ_ENDED.test(s) ? 't-done' : /^(duyệt|onboard)/.test(s) ? 't-run' : 't-idle'; };

  function memberCard(m) {
    const jobs = m.jobs_list || [];
    const running = jobs.filter((j) => j.status === 'RUNNING');
    return h('article', { class: 'card staff-card' },
      h('div', { class: 'r1' }, h('span', { class: 'code', text: m.id }), h('strong', { class: 'n', text: m.name || m.role }), pill(staffTone(m.status), m.status || '?')),
      h('div', { class: 'r2' }, h('span', { class: 'mono', text: m.role || '' }), ' · ' + (m.plugin || 'izi-staff') + (m.hired ? ' · tuyển ' + m.hired : '') + (m.req ? ' · ' + m.req : '')),
      h('div', { class: 'r2' }, (+m.jobs || 0) + ' việc · đạt ' + (+m.pass || 0) + ' / trượt ' + (+m.fail || 0) + (m.note ? ' · ' + m.note : '')),
      running.length ? h('div', { class: 'r2' }, 'Đang làm: ', ...running.map((j) => h('a', { class: 'mono', href: HQ.jobHref(j.name), text: j.name + ' ' }))) : null,
      jobs.length && !running.length ? h('div', { class: 'r2 muted' }, 'Gần nhất: ', h('a', { class: 'mono', href: HQ.jobHref(jobs[0].name), text: jobs[0].name }),
        ' · ' + (jobs[0].status === 'EXITED' ? 'thoát ' + (jobs[0].exit == null ? '?' : jobs[0].exit) : jobs[0].status) + (jobs[0].end ? ' · ' + whenS(jobs[0].end) : '')) : null);
  }

  function openReq(r) {
    const body = h('div', { class: 'sec' }, h('p', { class: 'empty', text: 'Đang tải…' }));
    const d = HQ.drawer({ title: r.id + (r.title ? ' · ' + r.title : ''), body,
      actions: [r.g7 ? h('a', { class: 'btn primary', href: '#/inbox/' + encodeURIComponent(r.g7), onclick: () => HQ.closeDrawer() }, 'Mở ' + r.g7 + ' →') : null,
        h('a', { class: 'btn outline', href: fileHref(r.path), onclick: () => HQ.closeDrawer() }, 'Mở toàn trang')] });
    getJSON('/api/file?path=' + encodeURIComponent(r.path)).then((x) => {
      const files = (r.files || []);
      body.replaceChildren(
        h('div', { class: 'r2' }, pill(reqTone(r.status), r.status || '?'), r.app ? ' App: ' + r.app : '', r.conclusion ? ' · Kết luận: ' + r.conclusion : ''),
        h('div', { class: 'md' }, md(x.text || '(trống)')),
        files.length ? h('div', { class: 'sec' }, h('h3', { text: 'Bản nháp và chạy thử' }),
          h('ul', { class: 'flist' }, files.map((f) => h('li', null, h('a', { class: 'mono', href: fileHref(f.path), onclick: () => d.close(), text: f.name }), f.trial ? ' ' : null, f.trial ? pill('t-human', 'chạy thử') : null)))) : null);
    }).catch((e) => body.replaceChildren(h('p', { class: 'empty', text: 'Không đọc được hồ sơ (' + e.message + ').' })));
  }

  function StaffView() {
    const g7 = section('Cổng G7 chờ anh', 'duyệt tuyển: a) tuyển · b) tuyển, sửa theo ghi chú · c) không tuyển', 'amber');
    const g7Grid = h('div', { class: 'grid-inbox' }); g7.el.append(g7Grid);
    const mem = section('Nhân viên', 'agent do HR tuyển · company/STAFF.md');
    const memGrid = h('div', { class: 'grid-staff' }); mem.el.append(memGrid);
    const reqP = section('Hồ sơ tuyển', 'company/hr/REQ-*.md · bấm để xem JD, phỏng vấn, kết quả chạy thử');
    const reqTable = HQ.table({
      cols: [
        { key: 'id', title: 'Mã', w: '90px', render: (r) => h('span', { class: 'mono', text: r.id }), sort: (r) => +String(r.id).split('-')[1] },
        { key: 'title', title: 'Nhu cầu', main: true },
        { key: 'app', title: 'App' },
        { key: 'status', title: 'Trạng thái', render: (r) => pill(reqTone(r.status), r.status || '?') },
        { key: 'g7', title: 'G7', render: (r) => (r.g7 ? h('span', { class: 'mono', text: r.g7 }) : null) },
        { key: 'conclusion', title: 'Kết luận' },
      ], rows: [], empty: 'Chưa có hồ sơ tuyển nào.', onRow: openReq, sortKey: '-id' });
    reqP.el.append(reqTable);
    const extra = h('div', { class: 'sec hq-panels' });
    const err = h('p', { class: 'empty', hidden: true });
    const el = h('div', null,
      h('header', { class: 'top' }, h('h1', { style: 'font-size:16px', text: 'Nhân sự' }), h('span', { class: 'sub muted', text: 'Thiếu người thì CEO mở HR; tuyển luôn qua cổng G7 của anh.' })),
      h('div', { class: 'wrap' }, err, g7.el, mem.el, reqP.el, h('a', { href: fileHref('company/STAFF.md'), style: 'font-size:13px', text: 'Mở STAFF.md →' }), extra));
    let last = 0, busy = false;
    async function load(force) {
      if (busy || (!force && Date.now() - last < 10000)) return;
      busy = true;
      try {
        const d = await getJSON('/api/staff');
        last = Date.now(); err.hidden = true;
        const order = { 'thử việc': 0, 'chính thức': 1, 'tạm nghỉ': 2, 'nghỉ': 3 };
        const ms = (d.members || []).slice().sort((a, b) => ((order[a.status] ?? 2) - (order[b.status] ?? 2)) || String(a.id).localeCompare(String(b.id)));
        memGrid.replaceChildren(...(ms.length ? ms.map(memberCard) : [h('p', { class: 'empty', text: 'Chưa có nhân viên. Khi một việc thiếu người làm, CEO mở HR để tuyển.' })]));
        reqTable.update(d.reqs || []);
      } catch (e) {
        err.hidden = false; err.textContent = 'Không tải được dữ liệu nhân sự (' + e.message + ').';
      } finally { busy = false; }
    }
    function update(st) {
      const items = (st.inbox || []).filter((i) => i.kind === 'G7');
      g7.el.hidden = !items.length;
      g7Grid.replaceChildren(...items.map((it) => (HQ.inboxCard ? HQ.inboxCard(it) : h('a', { href: '#/inbox/' + encodeURIComponent(it.id), text: it.id + ' ' + it.title }))));
      extra.replaceChildren(...HQ.panels('staff', st, {}));
      load(false);
    }
    load(true);
    return { el, update };
  }

  HQ.tab({
    id: 'staff', title: 'Nhân sự', order: 40, href: '#/staff',
    badge: (st) => { const s = (st.summary || {}).staff || {}; return typeof s.pending_g7 === 'number' ? s.pending_g7 : null; },
    view: () => StaffView(),
  });
})();

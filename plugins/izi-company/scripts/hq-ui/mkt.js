/* =====================================================================
   Trụ sở izi-company — mkt.js: tab Marketing (docs/hq/CONTROL-SPEC.md §5.4).
   #/mkt · #/mkt/<slug> · #/mkt/<slug>/post/<ID>. Dữ liệu: GET /api/mkt, /api/mkt/<slug>/post/<ID>, /api/mkt/<slug>/file?name=;
   hành động: POST /api/action {action:'mkt', slug, op, ids, value, text} → company.sh mkt … (cs-mkt.sh).
   Chỉ dùng window.HQ; mọi chuỗi vào DOM qua h()/md() (textContent). Không khai báo biến toàn cục.
   ===================================================================== */
(function () {
  'use strict';
  const HQ = window.HQ;
  if (!HQ) return;
  const { h, md, cut, pill, getJSON, confirmAct, table, drawer, filters, spark, patch, keyed, jobHref } = HQ;

  /* ---------- CSS riêng của tab (tiền tố mk-), chèn một lần ---------- */
  if (!document.getElementById('hq-mkt-css')) {
    const css = [
      '.mk-head{display:flex;flex-wrap:wrap;align-items:center;gap:10px 14px}',
      '.mk-head h1{font-size:20px;font-weight:800;margin:0}',
      '.mk-meta{display:flex;flex-wrap:wrap;gap:6px 8px;align-items:center}',
      '.mk-ctl{display:flex;flex-wrap:wrap;gap:10px 16px;align-items:flex-end}',
      '.mk-ctl .g{display:flex;flex-direction:column;gap:4px}',
      '.mk-wait{color:var(--amber-ink);font-size:13px}',
      '.mk-grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(min(300px,100%),1fr));gap:12px}',
      '.mk-chgrid{display:grid;grid-template-columns:repeat(auto-fill,minmax(min(230px,100%),1fr));gap:10px}',
      '.mk-q{border-color:#4A3D1C}',
      '.mk-q.sel{border-color:var(--amber);box-shadow:0 0 0 1px var(--amber) inset}',
      '.mk-q .r1{display:flex;flex-wrap:wrap;align-items:center;gap:6px 8px}',
      '.mk-q .why{font-size:13px;color:var(--amber-ink);overflow-wrap:anywhere}',
      '.mk-q .ex{font-size:13px;color:var(--ink2);overflow-wrap:anywhere;line-height:1.45}',
      '.mk-prev{display:block;width:100%;max-height:300px;object-fit:contain;background:var(--deep);border-radius:8px;border:1px solid var(--line)}',
      '.mk-media{display:grid;grid-template-columns:repeat(auto-fill,minmax(min(200px,100%),1fr));gap:10px}',
      '.mk-media figure{margin:0;display:flex;flex-direction:column;gap:4px;min-width:0}',
      '.mk-media figcaption{font-size:12px;color:var(--muted);overflow-wrap:anywhere}',
      '.mk-ch .st{font-size:12px;overflow-wrap:anywhere}',
      '.mk-ch.on{border-color:#2D5A3C}', '.mk-ch.off{border-color:#5C4A1E}',
      '.mk-ch .n{font-weight:700;overflow-wrap:anywhere}',
      '.mk-tl{list-style:none;margin:0;padding:0;display:flex;flex-direction:column;gap:6px}',
      '.mk-tl li{display:grid;grid-template-columns:minmax(110px,max-content) 1fr;gap:4px 12px;font-size:13px;padding:6px 10px;border-left:3px solid var(--line);background:var(--card);border-radius:0 6px 6px 0}',
      '.mk-tl li.past{opacity:.6}', '.mk-tl li.next{border-left-color:var(--amber)}',
      '.mk-tl .d{font-family:var(--mono);font-size:12px;color:var(--ink2)}',
      '.mk-wk{border:1px solid var(--line);border-radius:10px;background:var(--card)}',
      '.mk-wk>summary{cursor:pointer;padding:10px 14px;font-weight:600;font-size:13px;overflow-wrap:anywhere}',
      '.mk-wk>div{padding:0 14px 14px;display:flex;flex-direction:column;gap:10px;min-width:0}',
      '.mk-sp{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(200px,100%),1fr));gap:10px}',
      '.mk-sp .stat svg{margin-top:4px}',
      '.mk-list{margin:0;padding-left:18px;display:flex;flex-direction:column;gap:6px;font-size:13px;overflow-wrap:anywhere}',
      '.mk-files{display:flex;flex-wrap:wrap;gap:6px}',
      '.mk-sel{display:inline-flex;align-items:center;gap:6px;font-size:12px;min-height:32px;cursor:pointer}',
      '.mk-sel input{width:18px;height:18px;accent-color:var(--amber)}',
      '.mk-two{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(380px,100%),1fr));gap:20px;align-items:start}',
    ].join('\n');
    document.head.append(h('style', { id: 'hq-mkt-css', text: css }));
  }

  /* ---------- dữ liệu dùng chung giữa các lần mở tab (vẽ ngay từ bộ nhớ, rồi tải lại) ---------- */
  const D = { data: null, at: 0, loading: null, err: null, sig: null, sel: {} };
  const FINAL = ['rejected', 'published', 'measured', 'scheduled'];
  const FILES = [['STRATEGY', 'Chiến lược'], ['CALENDAR', 'Lịch'], ['CHANNELS', 'Kênh'], ['METRICS', 'Số liệu'],
    ['WEEKLY_REPORT', 'Báo cáo tuần'], ['PRODUCT_FEEDBACK', 'Phản hồi'], ['BLOCKERS', 'Chặn'], ['QUEUE', 'Hàng cộng đồng']];
  const PHASES = [['pre', 'pre · đang build'], ['launch', 'launch · ra mắt'], ['live', 'live · sau ra mắt']];
  const MARKETS = [['vn', 'vn'], ['global', 'global'], ['both', 'both']];
  const MODES = [['review-all', 'review-all · anh duyệt mọi bài'], ['auto', 'auto · reviewer duyệt']];

  function load(force) {
    if (D.loading) return D.loading;
    if (!force && D.data && Date.now() - D.at < 15000) return Promise.resolve(D.data);
    D.loading = getJSON('/api/mkt').then((d) => { D.data = d; D.at = Date.now(); D.err = null; return d; })
      .catch((e) => { D.err = e; return D.data; })
      .finally(() => { D.loading = null; });
    return D.loading;
  }
  /* chữ ký phần state liên quan tới marketing: đổi → tải lại /api/mkt ngay */
  function stateSig(st) {
    const jobs = (st.jobs || []).filter((j) => /\.(mkt|mkttick)$/.test(j.name)).map((j) => [j.name, j.status, j.exit, j.end]);
    return JSON.stringify([(st.summary || {}).mkt || null, jobs]);
  }
  const safeUrl = (u) => (typeof u === 'string' && /^\/api\/mkt\/[a-z0-9-]+\/media\?path=/.test(u) ? u : null);
  const extUrl = (u) => (typeof u === 'string' && /^https?:\/\/[^\s]+$/.test(u) ? u : null);
  const postHref = (slug, id) => '#/mkt/' + encodeURIComponent(slug) + '/post/' + encodeURIComponent(id);
  function statusTone(s) {
    if (s === 'published' || s === 'measured') return 't-run';
    if (s === 'approved' || s === 'scheduled') return 't-done';
    if (s === 'rejected' || s === 'failed') return 't-dead';
    if (s === 'held' || s === 'changes') return 't-human';
    return 't-idle';
  }
  const appStatusTone = (s) => (s === 'RUNNING' ? 't-run' : s === 'NEED_HUMAN' ? 't-human' : s === 'PAUSED' ? 't-idle' : s === 'DONE' ? 't-done' : 't-idle');
  function runningJob(a) { return (a.jobs || []).find((j) => j.status === 'RUNNING' || j.status === 'STALE') || null; }
  function runNote(a) {
    const j = runningJob(a);
    return j ? ' Team đang chạy (' + j.name + ') — lệnh sẽ được chèn vào phiên đó.' : ' Team chưa chạy — Trụ sở mở phiên ' + a.slug + '.mkt.';
  }

  /* ---------- hành động (mọi lệnh qua confirmAct → company.sh mkt …) ---------- */
  function mktAct(a, op, o) {
    o = o || {};
    return confirmAct({
      title: o.title, text: (o.text || '') + (op === 'tick' ? '' : runNote(a)), danger: !!o.danger, ok: o.ok, fields: o.fields || [],
      okMsg: o.okMsg || 'Đã gửi lệnh marketing',
      body: (v) => Object.assign({ action: 'mkt', slug: a.slug, op }, o.body ? o.body(v) : {}),
    }).then((r) => { if (r && r.ok) { D.at = 0; if (o.after) o.after(); load(true).then(rerender); } return r; });
  }
  const approve = (a, ids, after) => mktAct(a, 'approve', {
    title: ids.length > 1 ? 'Duyệt ' + ids.length + ' bài?' : 'Duyệt ' + ids[0] + '?',
    text: 'Bài được duyệt sẽ do publisher lên lịch đăng (kênh đã nối) — ' + ids.join(', ') + '.', ok: 'Duyệt',
    body: () => ({ ids }), okMsg: 'Đã gửi lệnh duyệt ' + ids.join(', '), after,
  });
  const reject = (a, id) => mktAct(a, 'reject', {
    title: 'Loại ' + id + '?', text: 'Bài chuyển sang rejected, lý do ghi vào POSTS.md để writer học.', danger: true, ok: 'Loại bài',
    fields: [{ name: 'text', label: 'Lý do', type: 'textarea', required: true, maxlength: 1000, placeholder: 'vd: sai giá gói Pro, nói quá về tính năng' }],
    body: (v) => ({ ids: [id], text: v.text }), okMsg: 'Đã gửi lệnh loại ' + id,
  });
  function changeSetting(a, op, value, cur) {
    const lbl = { phase: 'giai đoạn', market: 'thị trường', mode: 'chế độ duyệt' }[op];
    const order = ['t0', 'pre', 'launch', 'live'];
    const back = op === 'phase' && cur && order.indexOf(value) >= 0 && order.indexOf(value) < order.indexOf(cur);
    return mktAct(a, op, {
      title: 'Đổi ' + lbl + ': ' + (cur || '?') + ' → ' + value + '?',
      text: (back ? 'Đây là đổi LÙI giai đoạn — lịch và tỷ lệ bài sẽ theo ' + value + '. ' : '') +
        (op === 'phase' ? 'Strategist sẽ viết lại lịch 4 tuần tới.' : op === 'mode' ? (value === 'auto' ? 'Reviewer APPROVE là đăng, trừ bài needs_human.' : 'Mọi bài approved chờ anh duyệt.') : 'Bộ kênh và ngôn ngữ đổi theo thị trường.'),
      danger: back || op === 'phase', ok: 'Đổi', body: () => ({ value }), okMsg: 'Đã gửi lệnh đổi ' + lbl,
    });
  }
  function openFile(a, name, label) {
    const dw = drawer({ title: label + ' · ' + a.name, body: h('p', { class: 'empty', text: 'Đang tải…' }) });
    getJSON('/api/mkt/' + encodeURIComponent(a.slug) + '/file?name=' + encodeURIComponent(name))
      .then((d) => dw.body.replaceChildren(h('p', { class: 'lbl mono', text: d.path || '' }), h('div', { class: 'md' }, md(d.md || ''))))
      .catch((e) => dw.body.replaceChildren(h('p', { class: 'empty', text: e.status === 404 ? 'Chưa có file này.' : 'Không tải được (' + e.message + ').' })));
  }

  /* ---------- khung xem bài (drawer) ---------- */
  function mediaEl(m) {
    const u = safeUrl(m.url); if (!u) return null;
    if (m.kind === 'video') return h('figure', null, h('video', { class: 'mk-prev', src: u, controls: true, playsinline: true, preload: 'metadata' }), h('figcaption', { text: m.path || m.name }));
    if (m.kind === 'image') return h('figure', null, h('a', { href: u, target: '_blank', rel: 'noopener' }, h('img', { class: 'mk-prev', src: u, alt: m.name, loading: 'lazy' })), h('figcaption', { text: m.path || m.name }));
    return h('figure', null, h('a', { href: u, target: '_blank', rel: 'noopener', class: 'btn outline', text: 'Mở ' + m.name }));
  }
  function openPost(a, id, onClose) {
    const row = ((a.posts || {}).rows || []).find((r) => r.id === id) || null;
    const pend = (a.pending || []).find((p) => p.id === id) || null;
    const st = (row && row.status) || (pend && pend.status) || null;
    const canAct = !st || FINAL.indexOf(st) < 0;
    const acts = canAct ? [
      h('button', { class: 'btn primary', type: 'button', onclick: () => approve(a, [id], () => HQ.closeDrawer()) }, 'Duyệt'),
      h('button', { class: 'btn danger', type: 'button', onclick: () => reject(a, id) }, 'Loại…'),
    ] : [];
    const meta = h('div', { class: 'mk-meta' },
      st ? pill(statusTone(st), st) : null,
      row && row.channel ? h('span', { class: 'chip', text: row.channel }) : null,
      row && row.format ? h('span', { class: 'chip', text: row.format }) : null,
      row && row.week ? h('span', { class: 'chip', text: row.week }) : null,
      row && row.at && row.at !== '-' ? h('span', { class: 'chip', text: 'đăng: ' + row.at }) : null,
      row && extUrl(row.link) ? h('a', { class: 'chip ok', href: row.link, target: '_blank', rel: 'noopener', text: 'Mở bài đã đăng ↗' }) : null);
    const why = (row && row.needs_human) || pend ? h('div', { class: 'band amber' }, h('strong', { text: 'Cần anh xem:' }),
      h('span', { class: 'sub', text: (row && row.needs_reason) || (pend && pend.reason) || 'chờ duyệt' })) : null;
    const box = h('div', { class: 'sec' }, h('p', { class: 'empty', text: 'Đang tải…' }));
    const dw = drawer({ title: id + (row && row.topic ? ' · ' + cut(row.topic, 70) : ''), body: [meta, why, box], actions: acts, onClose });
    getJSON('/api/mkt/' + encodeURIComponent(a.slug) + '/post/' + encodeURIComponent(id)).then((d) => {
      const media = (d.media || []).map(mediaEl).filter(Boolean);
      box.replaceChildren(
        media.length ? h('div', { class: 'mk-media' }, media) : null,
        d.path ? h('p', { class: 'lbl mono', text: d.path }) : null,
        d.md ? h('div', { class: 'md' }, md(d.md)) : h('p', { class: 'empty', text: 'Không có file md cho ' + id + '.' }));
    }).catch((e) => box.replaceChildren(h('p', { class: 'empty', text: e.status === 404 ? 'Không tìm thấy ' + id + ' trong mkt/.' : 'Không tải được (' + e.message + ').' })));
    return dw;
  }

  /* ---------- các khối ---------- */
  function renderHead(v) {
    const a = v.a, s = a.state || {};
    const job = runningJob(a);
    const paused = s.status === 'PAUSED';
    const seg = (op, opts, cur) => h('div', { class: 'g' }, h('span', { class: 'lbl', text: { phase: 'Giai đoạn', market: 'Thị trường', mode: 'Chế độ duyệt' }[op] }),
      h('div', { class: 'seg', role: 'group' }, opts.map(([val, label]) => h('button', {
        type: 'button', 'aria-pressed': String(cur === val), title: label,
        onclick: () => { if (cur !== val) changeSetting(a, op, val, cur); },
      }, val))));
    return [
      v.apps.length > 1 ? h('div', { class: 'seg', role: 'tablist', 'aria-label': 'Chọn app' }, v.apps.map((x) =>
        h('a', { class: 'btn' + (x.slug === a.slug ? ' primary' : ' outline'), href: '#/mkt/' + encodeURIComponent(x.slug), role: 'tab',
          'aria-selected': String(x.slug === a.slug) }, x.name, x.q ? h('span', { class: 'tbadge', text: String(x.q) }) : null))) : null,
      h('div', { class: 'mk-head' }, h('h1', { text: a.name }), pill(appStatusTone(s.status), s.status || '?', s.status === 'RUNNING'),
        job ? h('a', { class: 'chip ok', href: jobHref(job.name) }, h('span', { class: 'dot blink', style: '--dot:var(--green)' }), job.name + ' đang chạy') : null),
      h('div', { class: 'mk-meta' },
        h('span', { class: 'chip', title: s.phase_raw || '', text: 'Giai đoạn: ' + (s.phase || '?') }),
        h('span', { class: 'chip', text: 'Thị trường: ' + (s.market || '?') + (s.country ? ' · nước ' + s.country + (s.lang ? ' (' + s.lang + ')' : '') : '') }),
        h('span', { class: 'chip', text: 'Duyệt: ' + (s.review_mode || '?') }),
        s.week || s.trip ? h('span', { class: 'chip', text: 'Tuần ' + (s.week || '?') + (s.trip ? ' · ' + s.trip : '') }) : null,
        s.launch_date ? h('span', { class: 'chip', text: 'Ra mắt: ' + s.launch_date }) : null,
        s.budget ? h('span', { class: 'chip', title: s.budget, text: 'Ngân sách: ' + cut(s.budget, 40) }) : null),
      s.wait ? h('p', { class: 'mk-wait', text: 'Chờ: ' + s.wait }) : null,
      s.status === 'NEED_HUMAN' && (s.reason || s.todo) ? h('div', { class: 'band amber' }, h('strong', { text: s.reason || 'Team cần anh' }), s.todo ? h('span', { class: 'sub', text: 'Cần làm: ' + s.todo }) : null) : null,
      s.last_log ? h('p', { class: 'lbl', text: 'Nhật ký mới nhất: ' + cut(s.last_log, 220) }) : null,
      h('div', { class: 'mk-ctl' },
        seg('phase', PHASES, s.phase), seg('market', MARKETS, s.market), seg('mode', MODES, s.review_mode),
        h('div', { class: 'actions' },
          h('button', { class: 'btn primary', type: 'button', onclick: () => mktAct(a, 'tick', { title: 'Chạy tick marketing ngay?', text: 'Một lượt ngắn: đăng bài đến hạn, engager, cập nhật số (việc ' + a.slug + '.mkttick).', ok: 'Chạy tick', okMsg: 'Đã mở ' + a.slug + '.mkttick' }) }, 'Chạy tick ngay'),
          h('button', { class: 'btn ghost', type: 'button', onclick: () => mktAct(a, 'week', { title: 'Đóng tuần ngay?', text: 'Analyst kéo số, viết WEEKLY_REPORT, sang tuần kế.', ok: 'Đóng tuần' }) }, 'Đóng tuần'),
          h('button', { class: 'btn ghost', type: 'button', onclick: () => mktAct(a, 'focus', {
            title: 'Ưu tiên chủ đề tuần này', text: 'Điều phối marketing lấy mô tả này làm chủ đề/chiến dịch ưu tiên.', ok: 'Gửi',
            fields: [{ name: 'text', label: 'Chủ đề / chiến dịch', type: 'textarea', required: true, maxlength: 1000, placeholder: 'vd: Tết — mẹo ghi chi tiêu mua sắm cuối năm' }],
            body: (x) => ({ text: x.text }) }) }, 'Ưu tiên chủ đề…'),
          paused
            ? h('button', { class: 'btn ghost', type: 'button', onclick: () => mktAct(a, 'resume', { title: 'Chạy tiếp marketing?', text: 'Mở lại vòng lặp marketing (STATUS đang PAUSED).', ok: 'Chạy tiếp' }) }, 'Chạy tiếp marketing')
            : h('button', { class: 'btn danger', type: 'button', onclick: () => mktAct(a, 'stop', { title: 'Dừng marketing?', text: 'Điều phối ghi STATUS: PAUSED và dừng; bài đã lên lịch vẫn đăng theo Post for Me.', danger: true, ok: 'Dừng marketing' }) }, 'Dừng marketing'))),
    ];
  }

  function renderQueueCard(x, a) {
    const p = x.p, pv = p.preview || {};
    const vid = safeUrl(pv.video), img = safeUrl(pv.image);
    const canAct = !p.status || FINAL.indexOf(p.status) < 0;
    const cb = h('input', { type: 'checkbox', checked: x.sel, disabled: !canAct, 'aria-label': 'Chọn ' + p.id,
      onchange: (e) => { const s = D.sel[a.slug] || (D.sel[a.slug] = {}); if (e.target.checked) s[p.id] = 1; else delete s[p.id]; rerender(); } });
    return h('div', { class: 'card mk-q' + (x.sel ? ' sel' : '') },
      h('div', { class: 'r1' }, h('label', { class: 'mk-sel' }, cb, h('span', { class: 'code', text: p.id })),
        h('span', { class: 'tag tq', text: { video: 'video', asset: 'ảnh', community: 'cộng đồng', post: 'bài' }[p.kind] || p.kind }),
        p.status ? pill(statusTone(p.status), p.status) : null,
        p.channel ? h('span', { class: 'chip', text: p.channel }) : null),
      p.topic ? h('strong', { text: p.topic }) : null,
      p.reason ? h('span', { class: 'why', text: (p.source || []).indexOf('needs_human') >= 0 ? 'Cần người: ' + p.reason : p.reason }) : null,
      vid ? h('video', { class: 'mk-prev', src: vid, poster: img || null, controls: true, playsinline: true, preload: 'metadata', 'aria-label': 'Xem trước ' + p.id })
        : img ? h('a', { href: postHref(a.slug, p.id), 'aria-label': 'Xem ' + p.id }, h('img', { class: 'mk-prev', src: img, alt: 'Xem trước ' + p.id, loading: 'lazy' })) : null,
      pv.excerpt ? h('p', { class: 'ex', text: cut(pv.excerpt, 260) }) : null,
      h('div', { class: 'actions' },
        canAct ? h('button', { class: 'btn primary', type: 'button', onclick: () => approve(a, [p.id]) }, 'Duyệt') : null,
        canAct ? h('button', { class: 'btn danger', type: 'button', onclick: () => reject(a, p.id) }, 'Loại…') : null,
        h('a', { class: 'btn outline', href: postHref(a.slug, p.id) }, 'Xem chi tiết')));
  }

  function renderChannels(v) {
    const a = v.a, ch = a.channels || [];
    if (!ch.length) return [h('p', { class: 'empty', text: 'CHANNELS.md chưa có bảng kênh (cột Kênh + Trạng thái).' })];
    const n = a.channels_connected || 0;
    const st = (c) => c.state || (c.connected ? 'on' : 'wait');
    const manual = ch.filter((c) => st(c) === 'manual').map((c) => c.name);
    const rel = (a.human || []).filter((x) => /kênh|nối|tài khoản|channel|post for me/i.test(x.text));
    const PILL = { on: ['t-run', 'đã nối'], manual: ['t-idle', 'người đăng'], wait: ['t-human', 'chờ tài khoản'], off: ['t-dead', 'tạm bỏ'] };
    return [
      n === 0 ? h('div', { class: 'band amber', role: 'status' }, HQ.icon(HQ.IC.warn, 18, 'var(--amber)'),
        h('strong', { text: 'Chưa kênh nào đăng tự động được — bài mạng xã hội dừng ở approved.' }),
        manual.length ? h('span', { class: 'sub', text: 'Vẫn chạy bằng tay/console: ' + manual.join(' · ') + '.' }) : null,
        rel.length ? h('ul', { class: 'mk-list' }, rel.map((x) => h('li', { text: x.text }))) : h('span', { class: 'sub', text: 'Anh đã tạo/đăng nhập tài khoản thì bấm Chạy tick ngay: marketing tự kiểm và nối.' })) : null,
      h('div', { class: 'mk-chgrid' }, ch.map((c) => h('div', { class: 'card mk-ch ' + (st(c) === 'on' || st(c) === 'manual' ? 'on' : 'off') },
        h('div', { class: 'r1 mk-meta' }, h('span', { class: 'n', text: c.name }), pill((PILL[st(c)] || PILL.wait)[0], (PILL[st(c)] || PILL.wait)[1])),
        h('span', { class: 'lbl', text: [c.role, c.lang, c.cadence].filter(Boolean).join(' · ') }),
        c.via ? h('span', { class: 'lbl', text: 'Đăng qua: ' + cut(c.via, 120) }) : null,
        c.status ? h('span', { class: 'st', text: cut(c.status, 200) }) : null))),
    ];
  }

  function calendarEls(v) {
    const c = v.a.calendar;
    if (!c) return [h('p', { class: 'empty', text: 'Chưa có CALENDAR.md.' })];
    const today = new Date().toISOString().slice(0, 10);
    let nextMarked = false;
    const tl = (c.milestones || []).map((m) => {
      const d = String(m.date || '');
      const iso = (d.match(/\d{4}-\d{2}-\d{2}/) || [])[0] || null;
      let cls = '';
      if (iso && iso < today) cls = 'past';
      else if (iso && !nextMarked) { cls = 'next'; nextMarked = true; }
      return h('li', { class: cls || null }, h('span', { class: 'd', text: d }), h('span', { text: m.what || '' }));
    });
    const wk = (title, rows, prose, open) => {
      const cols = rows.length ? Object.keys(rows[0]).map((k) => ({ key: k, title: k, render: (r) => r[k] == null ? null : cut(r[k], 300) })) : [];
      return h('details', { class: 'mk-wk', open: !!open }, h('summary', { text: title }),
        h('div', null, rows.length ? table({ cols, rows }) : null, prose ? h('div', { class: 'md' }, md(prose)) : null));
    };
    return [
      tl.length ? h('ol', { class: 'mk-tl', 'aria-label': 'Mốc' }, tl) : h('p', { class: 'empty', text: 'Chưa có mục Mốc.' }),
      c.overview ? wk(c.overview.title, c.overview.rows || [], '', false) : null,
      (c.weeks || []).map((w, i) => wk(w.title, w.rows || [], w.md || '', i === (c.weeks.length - 1) && c.weeks.length < 3)),
    ];
  }

  function metricsEls(v) {
    const a = v.a, mt = a.metrics;
    if (!mt) return [h('p', { class: 'empty', text: 'Chưa có METRICS.md.' })];
    const bw = mt.by_week || [];
    const tile = (label, key, color) => {
      const vals = bw.map((w) => w[key]);
      const last = vals.length ? vals[vals.length - 1] : null;
      return h('div', { class: 'stat' }, h('span', { class: 'lbl', text: label }), h('span', { class: 'v', text: last == null ? '–' : HQ.fmtK(last) }),
        spark(vals, { w: 160, h: 30, color, label: label + (last == null ? ': chưa có số' : ', tuần gần nhất ' + last) }),
        h('span', { class: 's', text: bw.length ? bw.length + ' tuần · ' + bw.map((w) => w.week).slice(-4).join(', ') : 'chưa có tuần nào' }));
    };
    const cols = (hd) => (hd || []).map((k) => ({ key: k, title: k, render: (r) => r[k] == null ? null : cut(r[k], 120) }));
    return [
      h('div', { class: 'mk-sp' }, tile('View / tuần', 'views', 'var(--blue)'), tile('Follow mới / tuần', 'follows', 'var(--green)'), tile('Click store / tuần', 'clicks', 'var(--amber)')),
      (mt.rows || []).length ? table({ cols: cols(mt.header), rows: mt.rows }) : h('p', { class: 'empty', text: 'Bảng METRICS chưa có dòng nào (analyst ghi khi đóng tuần).' }),
      mt.funnel && (mt.funnel.rows || []).length ? h('details', { class: 'mk-wk' }, h('summary', { text: mt.funnel.title || 'Phễu sản phẩm' }), h('div', null, table({ cols: cols(mt.funnel.header), rows: mt.funnel.rows }))) : null,
      a.weekly ? h('div', { class: 'card' }, h('div', { class: 'mk-meta' }, h('strong', { text: 'Báo cáo tuần mới nhất' }), h('span', { class: 'spacer' }),
        h('button', { class: 'btn outline', type: 'button', onclick: () => openFile(a, 'WEEKLY_REPORT', 'Báo cáo tuần') }, 'Mở cả file')),
      h('div', { class: 'md' }, md(a.weekly.head || ''))) : h('p', { class: 'empty', text: 'Chưa có WEEKLY_REPORT.md.' }),
    ];
  }

  function sideEls(v) {
    const a = v.a, fb = a.feedback;
    const fbCols = fb ? (fb.header || []).map((k) => ({ key: k, title: k, render: (r) => r[k] == null ? null : cut(r[k], 160) })) : [];
    const blk = a.blockers || [];
    return {
      fb: fb && (fb.rows || []).length ? [h('p', { class: 'lbl', text: fb.count + ' ý · izi-team nhận qua /team feedback' }), table({ cols: fbCols, rows: fb.rows })]
        : [h('p', { class: 'empty', text: 'Chưa có phản hồi người dùng.' })],
      human: (a.human || []).length ? [h('ul', { class: 'mk-list' }, a.human.map((x) => h('li', null, HQ.inline(x.text))))]
        : [h('p', { class: 'empty', text: 'Không có việc nào cần người thật.' })],
      blk: blk.length ? [h('ul', { class: 'mk-list' }, blk.map((b) => h('li', null, pill(b.open ? 't-human' : 't-idle', b.open ? 'mở' : 'xong'), ' ', b.text,
        b.status ? h('span', { class: 'lbl', text: ' — ' + cut(b.status, 160) }) : null)))]
        : [h('p', { class: 'empty', text: 'Không có gì chặn.' })],
    };
  }

  /* ---------- bộ lọc + bảng bài ---------- */
  function postFilterChips(rows) {
    const count = (k) => { const m = {}; rows.forEach((r) => { const x = r[k] || '?'; m[x] = (m[x] || 0) + 1; }); return Object.keys(m).sort().map((x) => ({ v: x, label: x, n: m[x] })); };
    return [{ key: 'status', label: 'Trạng thái', options: count('status') }, { key: 'channel', label: 'Kênh', options: count('channel') },
      { key: 'week', label: 'Tuần', options: count('week') }];
  }
  function filterPosts(rows, f) {
    const q = String(f.q || '').toLowerCase().trim();
    return rows.filter((r) => (!f.status || (r.status || '?') === f.status) && (!f.channel || (r.channel || '?') === f.channel) &&
      (!f.week || (r.week || '?') === f.week) && (!q || [r.id, r.topic, r.channel, r.format].join(' ').toLowerCase().indexOf(q) >= 0));
  }

  /* ---------- trang ---------- */
  function MktView(params) {
    const want = params[0] || null;
    const postId = params[1] === 'post' && params[2] ? params[2] : null;
    const top = h('div', { class: 'panel' });
    const qPanel = HQ.box('Hàng chờ duyệt', 'bài needs_human, trong Hàng đợi duyệt, hoặc approved khi chế độ review-all');
    const qBar = h('div', { class: 'actions' });
    const qGrid = h('div', { class: 'mk-grid' });
    const qEmpty = h('p', { class: 'empty', text: 'Không có bài nào chờ anh duyệt.' });
    const qNotes = h('div');
    qPanel.el.append(qBar, qGrid, qEmpty, qNotes);
    const chPanel = HQ.box('Kênh', 'CHANNELS.md'); const chBox = h('div', { class: 'sec' }); chPanel.el.append(chBox);
    const pPanel = HQ.box('Bài & video', 'POSTS.md · bấm hàng để xem trước');
    let fState = {};
    const fBar = filters({ key: 'mkt-posts', chips: [], search: { placeholder: 'Tìm ID, chủ đề…' } }, {}, (val) => { fState = val; drawPosts(); });
    fState = fBar.value();
    const pTable = table({ cols: [
      { key: 'id', title: 'ID', w: '84px', render: (r) => h('span', { class: 'code', text: r.id }) },
      { key: 'channel', title: 'Kênh' }, { key: 'format', title: 'Định dạng' },
      { key: 'topic', title: 'Chủ đề', main: true, render: (r) => [r.topic || '–', r.needs_human ? h('span', { class: 'tag anh', title: r.needs_reason || '', text: ' cần người' }) : null] },
      { key: 'status', title: 'Trạng thái', render: (r) => (r.status ? pill(statusTone(r.status), r.status) : null) },
      { key: 'at', title: 'Lúc đăng', render: (r) => (r.at && r.at !== '-' ? r.at : null) },
      { key: 'link', title: 'Link', nosort: true, render: (r) => (extUrl(r.link) ? h('a', { href: r.link, target: '_blank', rel: 'noopener', text: 'mở ↗' }) : null) },
    ], rows: [], empty: 'Chưa có bài nào trong POSTS.md.', onRow: (r) => { location.hash = postHref(cur.slug, r.id); } });
    const pCount = h('p', { class: 'lbl' });
    pPanel.el.append(fBar, pCount, pTable);
    const calPanel = HQ.box('Lịch', 'CALENDAR.md · mốc và từng tuần'); const calBox = h('div', { class: 'sec' }); calPanel.el.append(calBox);
    const metPanel = HQ.box('Số liệu', 'METRICS.md · WEEKLY_REPORT.md'); const metBox = h('div', { class: 'sec' }); metPanel.el.append(metBox);
    const fbPanel = HQ.box('Phản hồi người dùng', 'PRODUCT_FEEDBACK.md'); const fbBox = h('div', { class: 'sec' }); fbPanel.el.append(fbBox);
    const huPanel = HQ.box('Việc người thật', 'STATE.md · cộng đồng chờ đăng tay'); const huBox = h('div', { class: 'sec' }); huPanel.el.append(huBox);
    const blPanel = HQ.box('Chặn', 'BLOCKERS.md'); const blBox = h('div', { class: 'sec' }); blPanel.el.append(blBox);
    const filesBox = h('div', { class: 'mk-files' });
    const status = h('div');
    const extra = h('div', { class: 'sec' });
    const el = h('div', { class: 'wrap' }, status, top, qPanel.el, chPanel.el, pPanel.el,
      h('div', { class: 'mk-two' }, calPanel.el, metPanel.el),
      h('div', { class: 'mk-two' }, h('div', { class: 'sec' }, huPanel.el, blPanel.el), fbPanel.el),
      h('div', { class: 'panel' }, h('div', { class: 'sec-h' }, h('h2', { text: 'File marketing' }), h('span', { class: 'hint', text: 'mở toàn văn (đã che bí mật)' })), filesBox),
      extra);
    let cur = null, alive = true, postOpened = false;

    function pick(d) {
      const apps = (d && d.apps) || [];
      return apps.find((x) => x.slug === want) || (want ? null : apps[0]) || null;
    }
    function drawPosts() {
      if (!cur) return;
      const rows = (cur.posts || {}).rows || [];
      const list = filterPosts(rows, fState);
      pTable.update(list);
      pCount.textContent = list.length === rows.length ? rows.length + ' bài' : list.length + ' / ' + rows.length + ' bài (đang lọc)';
    }
    function draw() {
      if (!alive) return;
      const d = D.data;
      if (!d) {
        patch(status, D.err ? 'err:' + D.err.message : 'loading', (x) => x === 'loading' ? h('p', { class: 'empty', text: 'Đang tải marketing…' })
          : h('div', { class: 'band red', role: 'alert' }, h('strong', { text: 'Không tải được /api/mkt.' }), h('span', { class: 'sub', text: String(D.err && D.err.message) })));
        return;
      }
      cur = pick(d);
      const hide = !cur;
      [top, qPanel.el, chPanel.el, pPanel.el, calPanel.el.parentNode, huPanel.el.parentNode.parentNode, filesBox.parentNode].forEach((n) => { n.hidden = hide; });
      if (!cur) {
        patch(status, ['none', want, (d.apps || []).length], () => h('div', { class: 'band amber' }, HQ.icon(HQ.IC.warn, 18, 'var(--amber)'),
          h('strong', { text: want ? 'Không có app ' + want + ' có marketing.' : 'Chưa có app nào chạy marketing.' }),
          h('span', { class: 'sub', text: 'App cần dòng trong PORTFOLIO.md và mkt/STATE.md (chạy /izi-marketing:mkt-setup trong thư mục app).' }),
          want ? h('a', { href: '#/mkt', text: 'Về Marketing →' }) : null));
        return;
      }
      patch(status, D.err ? 'stale:' + D.err.message : '', (x) => x ? h('div', { class: 'band amber', role: 'status' }, h('strong', { text: 'Đang hiện số cũ — không tải lại được.' }), h('span', { class: 'sub', text: x.slice(6) })) : null);
      const a = cur;
      const apps = (d.apps || []).map((x) => ({ slug: x.slug, name: x.name, q: (x.pending || []).length }));
      const jobsVM = (a.jobs || []).map((j) => [j.name, j.status]);
      patch(top, { a: { slug: a.slug, name: a.name, state: a.state, jobs: jobsVM }, apps }, (vm) => renderHead(Object.assign({}, vm, { a })));
      // hàng chờ duyệt
      const sel = D.sel[a.slug] || (D.sel[a.slug] = {});
      const pend = a.pending || [];
      Object.keys(sel).forEach((k) => { if (!pend.some((p) => p.id === k)) delete sel[k]; });
      const selIds = pend.filter((p) => sel[p.id]).map((p) => p.id);
      const actable = pend.filter((p) => !p.status || FINAL.indexOf(p.status) < 0);
      qPanel.el.className = 'panel' + (pend.length ? ' amber' : '');
      // khoá theo ID, chữ ký chỉ gồm bài + ô chọn: thẻ không đổi thì giữ nguyên (video đang phát không bị nạp lại)
      keyed(qGrid, pend.map((p) => ({ p, sel: !!sel[p.id], k: p.id })), (x) => x.k, (x) => renderQueueCard(x, cur));
      qEmpty.hidden = pend.length > 0;
      patch(qBar, [selIds, actable.length, pend.length], () => (pend.length ? [
        h('span', { class: 'lbl', text: pend.length + ' bài chờ' + (selIds.length ? ' · đã chọn ' + selIds.length : '') }),
        actable.length > 1 ? h('button', { class: 'btn outline', type: 'button', onclick: () => {
          const all = selIds.length === actable.length;
          actable.forEach((p) => { if (all) delete sel[p.id]; else sel[p.id] = 1; });
          HQ.rerender();
        } }, selIds.length === actable.length ? 'Bỏ chọn' : 'Chọn tất cả') : null,
        selIds.length ? h('button', { class: 'btn primary', type: 'button', onclick: () => approve(a, selIds.slice(0, 30), () => { D.sel[a.slug] = {}; }) },
          'Duyệt ' + selIds.length + ' bài') : null,
      ] : null));
      const notes = (a.queue || []).filter((q) => !(q.ids || []).length);
      patch(qNotes, notes, (ns) => ns.length ? h('div', null, h('span', { class: 'lbl', text: 'Ghi chú trong Hàng đợi duyệt:' }),
        h('ul', { class: 'mk-list' }, ns.map((q) => h('li', { class: 'muted' }, HQ.inline(q.text))))) : null);
      patch(chBox, { ch: a.channels, n: a.channels_connected, hu: a.human, s: (a.channels || []).map((c) => c.state) }, () => renderChannels({ a }));
      const rows = (a.posts || {}).rows || [];
      if (fBar._sig !== JSON.stringify(rows.map((r) => [r.status, r.channel, r.week]))) {
        fBar._sig = JSON.stringify(rows.map((r) => [r.status, r.channel, r.week]));
        fBar.update(postFilterChips(rows));
      }
      if (pTable._sig !== JSON.stringify([rows, fState])) { pTable._sig = JSON.stringify([rows, fState]); drawPosts(); }
      patch(calBox, a.calendar || null, () => calendarEls({ a }));
      patch(metBox, [a.metrics, a.weekly], () => metricsEls({ a }));
      const side = sideEls({ a });
      patch(fbBox, a.feedback || null, () => side.fb);
      patch(huBox, a.human || [], () => side.human);
      patch(blBox, a.blockers || [], () => side.blk);
      patch(filesBox, a.slug, () => FILES.map(([n, l]) => h('button', { class: 'btn outline', type: 'button', onclick: () => openFile(cur, n, l) }, l)));
      extra.hidden = !HQ.mountPanels(extra, 'mkt', HQ.state, { tab: 'mkt', app: a });
      if (postId && !postOpened) {
        postOpened = true;
        const back = '#/mkt/' + encodeURIComponent(a.slug);
        openPost(a, postId, () => { if (alive && location.hash === postHref(a.slug, postId)) location.hash = back; });
      }
    }
    function update(st) {
      if (!alive) return;
      const sig = st ? stateSig(st) : null;
      const force = sig != null && D.sig != null && sig !== D.sig;
      if (sig != null) D.sig = sig;
      draw();
      if (force || !D.data || Date.now() - D.at >= 15000) load(force).then(() => draw());
    }
    function rerender() { draw(); }
    MktView.rerender = rerender;
    return { el, update, destroy() { alive = false; if (MktView.rerender === rerender) MktView.rerender = null; } };
  }
  function rerender() { if (MktView.rerender) MktView.rerender(); }

  HQ.tab({
    id: 'mkt', title: 'Marketing', order: 30, view: MktView,
    badge: (st) => { const m = (st.summary || {}).mkt; return m && typeof m.queue === 'number' ? m.queue : null; },
  });
})();

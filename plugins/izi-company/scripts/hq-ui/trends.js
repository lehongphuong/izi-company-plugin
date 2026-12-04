/* =====================================================================
   Trụ sở — trends.js: khối "Xu hướng 30 ngày" ở Tổng quan + HQ.trend() cho tab khác (CONTROL-SPEC §7.1).
   Số liệu: GET /api/trends (ảnh chụp mỗi ngày trong company/.jobs/hq-index.sqlite, hq_index.py).
   Mảng index chưa nạp ở server (state.summary.index không có) → khối ẩn.
   ===================================================================== */
(function () {
  'use strict';
  const HQ = window.HQ;
  if (!HQ) return;
  const h = HQ.h;
  const TTL = 5 * 60 * 1000;           // làm mới số liệu xu hướng mỗi 5 phút (chụp ở server mỗi 30 phút)
  const cache = {};                    // url → {t, p: Promise<series[]>}

  function fetchSeries(prefix, scope, days) {
    const url = '/api/trends?metric=' + encodeURIComponent(prefix || '') + (scope ? '&scope=' + encodeURIComponent(scope) : '') +
      '&days=' + (days || 90);
    const c = cache[url];
    if (c && Date.now() - c.t < TTL) return c.p;
    const p = HQ.getJSON(url).then((d) => (d && Array.isArray(d.series) ? d.series : []));
    cache[url] = { t: Date.now(), p };
    p.catch(() => { delete cache[url]; });
    return p;
  }

  /* cộng các chuỗi theo ngày → [[ngày, tổng]] tăng dần */
  function sumByDay(series) {
    const by = {};
    for (const s of series) for (const pt of s.points || []) {
      if (!Array.isArray(pt) || typeof pt[0] !== 'string') continue;
      const v = +pt[1];
      if (!isFinite(v)) continue;
      by[pt[0]] = (by[pt[0]] || 0) + v;
    }
    return Object.keys(by).sort().map((d) => [d, by[d]]);
  }

  /* HQ.trend(metric, scope, days=90) → Promise<[[ "YYYY-MM-DD", số ], …]>
     metric đúng tên (vd bugs.open.high) → chuỗi đó; không có metric nào trùng hẳn thì coi là tiền tố (vd bugs.open = mọi mức).
     Không truyền scope → cộng mọi scope (mọi app / lab). Lỗi mạng → []. */
  function trend(metric, scope, days) {
    metric = String(metric || '');
    return fetchSeries(metric, scope, days).then((series) => {
      const exact = series.filter((s) => s.metric === metric);
      return sumByDay(exact.length ? exact : series);
    }).catch(() => []);
  }
  HQ.trend = trend;

  /* 30 ngày gần nhất tính từ ngày có số cuối cùng (fixture cũ / máy tắt vài ngày vẫn có đường) */
  function last30(points) {
    if (!points.length) return [];
    const end = new Date(points[points.length - 1][0] + 'T00:00:00');
    const from = new Date(end.getTime() - 29 * 86400000);
    const pad = (n) => (n < 10 ? '0' : '') + n;
    const iso = (d) => d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate());
    const by = {};
    for (const p of points) by[p[0]] = p[1];
    const out = [];
    for (let d = from; d <= end; d = new Date(d.getTime() + 86400000)) {
      const k = iso(d);
      out.push([k, Object.prototype.hasOwnProperty.call(by, k) ? by[k] : null]);
    }
    return out;
  }

  /* 4 đường: metric/tiền tố → lọc metric cần cộng */
  const CARDS = [
    { key: 'bugs', label: 'Bug mở', sub: 'urgent + high', prefix: 'bugs.open.', pick: (m) => m === 'bugs.open.urgent' || m === 'bugs.open.high', color: 'var(--red)', bad: true },
    { key: 'ideas', label: 'Ý tưởng mới', sub: 'trong tuần', prefix: 'ideas.new', pick: (m) => m === 'ideas.new', color: 'var(--amber)' },
    { key: 'posts', label: 'Bài đã đăng', sub: 'mọi app', prefix: 'posts.', pick: (m) => m === 'posts.posted' || m === 'posts.published', color: 'var(--green)' },
    { key: 'failed', label: 'Việc lỗi', sub: 'trong 24 giờ', prefix: 'jobs.failed24h', pick: (m) => m === 'jobs.failed24h', color: 'var(--red)', bad: true },
  ];

  function cardVM(c, series) {
    const pts = last30(sumByDay(series.filter((s) => c.pick(s.metric))));
    const vals = pts.map((p) => p[1]);
    const nums = vals.filter((v) => v != null);
    const last = nums.length ? nums[nums.length - 1] : null;
    const first = nums.length ? nums[0] : null;
    return { c, vals, last, delta: nums.length > 1 ? last - first : null, from: pts.length ? pts[0][0] : null };
  }

  function renderCard(vm) {
    const c = vm.c;
    const fmt = (n) => (n == null ? '–' : (Math.round(n * 10) / 10).toLocaleString('vi-VN'));
    let deltaTxt = null, deltaCls = 'muted';
    if (vm.delta != null && vm.delta !== 0) {
      deltaTxt = (vm.delta > 0 ? '▲ ' : '▼ ') + fmt(Math.abs(vm.delta)) + ' so với 30 ngày trước';
      const worse = c.bad ? vm.delta > 0 : vm.delta < 0;
      deltaCls = worse ? 'tr-worse' : 'tr-better';
    } else if (vm.delta === 0) deltaTxt = 'không đổi trong 30 ngày';
    const sp = HQ.spark(vm.vals, { w: 160, h: 32, color: c.color,
      label: c.label + ' 30 ngày: ' + (vm.last == null ? 'chưa có số liệu' : 'mới nhất ' + fmt(vm.last)) });
    sp.style.maxWidth = '100%'; sp.style.height = 'auto';
    return h('div', { class: 'stat', 'data-trend': c.key },
      h('span', { class: 'lbl', text: c.label + ' · ' + c.sub }),
      h('span', { class: 'v', text: fmt(vm.last) }),
      sp,
      deltaTxt ? h('span', { class: 's ' + deltaCls, text: deltaTxt,
        style: deltaCls === 'tr-worse' ? 'color:var(--red)' : deltaCls === 'tr-better' ? 'color:var(--green)' : null }) : null);
  }

  /* ---------- khối ở Tổng quan ---------- */
  const sec = HQ.box('Xu hướng 30 ngày', 'ảnh chụp số liệu mỗi ngày · company/.jobs/hq-index.sqlite');
  sec.el.classList.add('hq-trends');
  const grid = h('div', { class: 'stats', role: 'list', 'aria-label': 'Xu hướng 30 ngày' });
  const note = h('p', { class: 'empty', hidden: true });
  sec.el.append(grid, note);
  let loadedAt = 0, loading = false, lastSnap = null;

  async function load() {
    if (loading) return;
    loading = true;
    try {
      const all = await Promise.all(CARDS.map((c) => fetchSeries(c.prefix, null, 30).catch(() => null)));
      if (all.every((x) => x == null)) {
        grid.replaceChildren();
        note.textContent = 'Không đọc được số liệu xu hướng lúc này.';
        note.hidden = false;
      } else {
        const vms = CARDS.map((c, i) => cardVM(c, all[i] || []));
        const any = vms.some((v) => v.last != null);
        HQ.patch(grid, vms.map((v) => [v.c.key, v.vals.join(','), v.last, v.delta]), () => vms.map((v) => {
          const el = renderCard(v); el.setAttribute('role', 'listitem'); return el;
        }));
        note.textContent = any ? '' : 'Chưa có số liệu — Trụ sở chụp số mỗi 30 phút, đường xu hướng hiện sau vài ngày.';
        note.hidden = any;
      }
      loadedAt = Date.now();
    } finally {
      loading = false;
    }
  }

  HQ.panel('home', {
    id: 'trends', order: 50,
    render(state) {
      const ix = state && state.summary && state.summary.index;
      if (!ix) return null;                        // mảng chỉ mục chưa nạp ở server
      const snap = ix.last_snap || ix.snapshots || null;
      if (snap !== lastSnap || Date.now() - loadedAt > TTL) {
        if (snap !== lastSnap) for (const k of Object.keys(cache)) delete cache[k];
        lastSnap = snap;
        load();
      }
      return sec.el;
    },
  });
})();

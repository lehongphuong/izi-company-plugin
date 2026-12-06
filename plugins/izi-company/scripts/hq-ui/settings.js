/* =====================================================================
   Trụ sở izi-company — settings.js: tab Cài đặt (#/settings) — docs/hq/CONTROL-SPEC.md §6.2.
   Đọc GET /api/config; mỗi khoá sửa được có ô theo kiểu (chip cho danh sách, nút đoạn cho chọn ≤4, ô số có min/max)
   và nút Lưu riêng, hỏi "Đổi X từ a thành b?" rồi gửi hành động `config` (nặng). Luật kiểm giá trị nằm ở cs-config.sh
   (server trả kiểu/miền trong /api/config) — trang chỉ kiểm sơ để tắt nút Lưu.
   Cuối trang: các khối mảng khác chèn qua HQ.panel('settings', …) (vd Sao lưu).
   Chỉ dùng HQ.*; không khai báo biến toàn cục.
   ===================================================================== */
(function () {
  'use strict';
  const HQ = window.HQ;
  if (!HQ) return;
  const h = HQ.h;

  /* nhóm hiển thị (chỉ là cách xếp — khoá nào sửa được do server quyết) */
  const GROUPS = [
    { id: 'dinh-huong', title: 'Định hướng', hint: 'tìm ý tưởng ở đâu, làm app cho ai',
      keys: ['TRACK', 'THỊ TRƯỜNG', 'NỀN TẢNG', 'MVP TỐI ĐA', 'MỨC FIX', 'T0', 'BRAND_MODE'] },
    { id: 'ngan-sach', title: 'Ngân sách', hint: 'USD/tháng · mọi khoản chi vẫn qua cổng G5', keys: ['NGÂN SÁCH UA', 'NGÂN SÁCH MARKETING'] },
    { id: 'nang-luc', title: 'Năng lực máy', hint: 'bao nhiêu việc chạy cùng lúc trên máy này', keys: ['MAX_APPS', 'MAX_BUILDS', 'MAX_JOB_HOURS'] },
    { id: 'tu-dong', title: 'Tự động', hint: 'CEO tự làm gì khi anh vắng', cron: true,
      keys: ['CEO', 'TỰ_CHỌN_SAU', 'TỰ_CHỌN_MỖI_NGÀY', 'KHI_RẢNH', 'TICK_KHI_VIỆC_XONG', 'TICK_GOM_PHÚT', 'TICK_MAX_GAP_HOURS', 'SCOUT_MỖI', 'SCOUT_TỰ_XOAY',
        'GIỜ_BÁO_CÁO', 'HR_TỐI_ĐA_TUẦN', 'BACKUP'] },
    { id: 'cong', title: 'Cổng duyệt', hint: 'việc nào phải chờ anh', keys: ['CỔNG', 'ĐIỂM TỰ DUYỆT'] },
  ];
  const LABEL = {
    TRACK: 'Track tìm ý tưởng', 'THỊ TRƯỜNG': 'Thị trường marketing', 'NỀN TẢNG': 'Nền tảng', 'MVP TỐI ĐA': 'MVP tối đa',
    'MỨC FIX': 'Mức sửa bug (test–fix)', T0: 'Bước T0 trước khi build', BRAND_MODE: 'Kênh thương hiệu',
    'NGÂN SÁCH UA': 'Quảng cáo kéo cài đặt (UA)', 'NGÂN SÁCH MARKETING': 'Marketing',
    MAX_APPS: 'Số app làm cùng lúc', MAX_BUILDS: 'Số việc nặng cùng lúc', MAX_JOB_HOURS: 'Giờ tối đa mỗi việc',
    CEO: 'CEO trả lời câu hỏi của team', 'TỰ_CHỌN_SAU': 'Tự chọn mục H sau (giờ)', 'TỰ_CHỌN_MỖI_NGÀY': 'Tự chọn tối đa mỗi ngày',
    'KHI_RẢNH': 'Máy rảnh thì CEO tự lấp việc', 'TICK_KHI_VIỆC_XONG': 'Việc xong là gọi lượt', 'TICK_GOM_PHÚT': 'Gom việc xong trước khi gọi lượt (phút)', TICK_MAX_GAP_HOURS: 'Lượt cách nhau tối đa (giờ)',
    'SCOUT_MỖI': 'Tìm ý tưởng mỗi (ngày)', 'SCOUT_TỰ_XOAY': 'Vòng 0 KEEP tự xoay ngách', 'GIỜ_BÁO_CÁO': 'Giờ viết báo cáo ngày',
    'HR_TỐI_ĐA_TUẦN': 'Hồ sơ tuyển tối đa mỗi tuần', BACKUP: 'Sao lưu hằng ngày',
    'CỔNG': 'Cổng chờ anh duyệt', 'ĐIỂM TỰ DUYỆT': 'Điểm tự duyệt ý tưởng (khi tắt G1)',
  };
  const OPT_LABEL = {
    'CỔNG': { G1: 'G1 · chọn ý tưởng', G4: 'G4 · nộp store', G5: 'G5 · chi tiền', G6: 'G6 · ngày 30' },
    TRACK: { sub: 'sub · thuê bao', ads: 'ads · quảng cáo', vn: 'vn · thị trường Việt' },
  };
  const UNIT = { 'NGÂN SÁCH UA': 'USD', 'NGÂN SÁCH MARKETING': 'USD', MAX_JOB_HOURS: 'giờ', 'TỰ_CHỌN_SAU': 'giờ', TICK_MAX_GAP_HOURS: 'giờ', 'TICK_GOM_PHÚT': 'phút', 'SCOUT_MỖI': 'ngày' };
  const NOTE = {
    'CỔNG': 'G5 (chi tiền) luôn bật — không tắt được từ đây.',
    MAX_BUILDS: 'Mỗi việc nặng có thể mở máy ảo (ăn RAM) — tăng khi máy đủ mạnh.',
    CEO: '"hỏi anh" = mọi câu hỏi QUYẾT của team thành mục H chờ anh.',
    TRACK: 'Lượt scout kế tiếp dùng track mới; lab đang chạy không bị dừng.',
  };

  /* chút CSS riêng của tab (tiền tố hs-) */
  (function css() {
    if (document.getElementById('hs-css')) return;
    const s = document.createElement('style');
    s.id = 'hs-css';
    s.textContent = [
      '.hs-head{display:flex;flex-wrap:wrap;align-items:baseline;gap:6px 14px}',
      '.hs-head h1{font-size:18px;font-weight:700}',
      '.hs-groups{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,460px),1fr));gap:20px;align-items:start}',
      '.hs-row{display:flex;flex-direction:column;gap:8px;padding:12px 0;border-top:1px solid var(--line2);min-width:0}',
      '.hs-row:first-of-type{border-top:0;padding-top:0}',
      '.hs-k{display:flex;flex-wrap:wrap;align-items:baseline;gap:4px 10px;min-width:0}',
      '.hs-k b{font-weight:600}',
      '.hs-k .mono{font-size:11px;color:var(--muted)}',
      '.hs-c{font-size:12px;color:var(--muted);overflow-wrap:anywhere}',
      '.hs-ctl{display:flex;flex-wrap:wrap;align-items:center;gap:8px;min-width:0}',
      '.hs-ctl .seg button{border:0;background:transparent;color:var(--ink2);padding:5px 10px;border-radius:6px;font-size:13px}',
      '.hs-ctl .seg button[aria-pressed="true"]{background:var(--btn);color:var(--ink);box-shadow:inset 0 0 0 1px #4D5B80}',
      '.hs-ctl .seg button[disabled]{opacity:.75;cursor:not-allowed}',
      '.hs-num{width:110px;background:var(--deep);border:1px solid #343B4C;border-radius:8px;padding:7px 10px;color:var(--ink)}',
      '.hs-num[aria-invalid="true"]{border-color:var(--red)}',
      '.hs-err{font-size:12px;color:var(--red)}',
      '.hs-cur{font-size:12px;color:var(--muted)}',
      '.hs-ro{display:grid;grid-template-columns:minmax(120px,max-content) 1fr;gap:6px 14px;font-size:13px;margin:0}',
      '.hs-ro dt{font-family:var(--mono);font-size:12px;color:var(--muted);overflow-wrap:anywhere}',
      '.hs-ro dd{margin:0;overflow-wrap:anywhere;min-width:0}',
      '.hs-ro dd .hs-c{display:block}',
      'details.hs-more>summary{cursor:pointer;font-weight:700;font-size:15px;text-transform:uppercase;letter-spacing:.02em;color:var(--head)}',
      '@media (max-width:640px){.hs-ro{grid-template-columns:1fr}.hs-ro dd{margin-bottom:8px}}',
    ].join('\n');
    document.head.append(s);
  })();

  /* ---------- giá trị: chuỗi trong CONFIG ↔ giá trị của ô ---------- */
  const isNum = (it) => it.type === 'number' || it.type === 'hour';
  function listOf(it, s) {
    const opts = it.options || [];
    const low = (x) => String(x).toLowerCase();
    const got = String(s || '').split(/[\s,;/|]+/).filter(Boolean)
      .map((x) => opts.find((o) => low(o) === low(x))).filter(Boolean);
    return opts.filter((o) => got.includes(o));
  }
  function withAlways(it, arr) {
    const want = arr.slice();
    for (const a of it.always || []) if (!want.includes(a)) want.push(a);
    return (it.options || []).filter((o) => want.includes(o));
  }
  function numOf(s) { const m = String(s == null ? '' : s).match(/^\s*(\d+)/); return m ? +m[1] : null; }
  /* giá trị hiện tại của ô (từ CONFIG) */
  function current(it) {
    if (it.type === 'list') return listOf(it, it.value);
    if (it.type === 'choice') { const v = String(it.value || '').toLowerCase(); return (it.options || []).find((o) => o.toLowerCase() === v) || null; }
    if (isNum(it)) return numOf(it.value);
    return it.value == null ? '' : String(it.value);
  }
  function show(it, v) {
    if (v == null || v === '' || (Array.isArray(v) && !v.length)) return '(trống)';
    if (Array.isArray(v)) return v.join(', ');
    if (it.type === 'hour') return String(v).padStart(2, '0');
    if (isNum(it)) return String(v) + (it.unit ? ' ' + it.unit : UNIT[it.key] ? ' ' + UNIT[it.key] : '');
    return String(v);
  }
  function same(it, a, b) {
    if (Array.isArray(a) || Array.isArray(b)) return JSON.stringify(a || []) === JSON.stringify(b || []);
    return String(a == null ? '' : a) === String(b == null ? '' : b);
  }
  /* lỗi sơ bộ của bản nháp (null = được) */
  function problem(it, v) {
    if (it.type === 'list') {
      if ((it.min_items || 0) > v.length) return 'Chọn ít nhất ' + it.min_items + '.';
      return null;
    }
    if (it.type === 'choice') return v ? null : 'Chọn một giá trị.';
    if (isNum(it)) {
      if (v === '' || v == null || !/^\d+$/.test(String(v))) return 'Nhập số nguyên.';
      if (it.min != null && +v < it.min) return 'Nhỏ nhất ' + it.min + '.';
      if (it.max != null && +v > it.max) return 'Lớn nhất ' + it.max + '.';
      return null;
    }
    return String(v).length > 200 ? 'Dài quá 200 ký tự.' : null;
  }
  function wire(it, v) {
    if (Array.isArray(v)) return v.join(', ');
    return String(v == null ? '' : v).trim();
  }

  /* =====================================================================
     MÀN CÀI ĐẶT
     ===================================================================== */
  function SettingsView() {
    let data = null, loadErr = null, loading = false, lastState = null, alive = true;
    const drafts = {};   // khoá → giá trị nháp (chưa lưu)
    const head = h('div', { class: 'hs-head' }, h('h1', { text: 'Cài đặt' }),
      h('span', { class: 'lbl', text: 'company/CONFIG.md · đổi từng khoá, mỗi lần đổi ghi vào Nhật ký quyết định' }));
    const reloadBtn = h('button', { class: 'btn outline', type: 'button', onclick: () => load() }, 'Tải lại');
    head.append(h('span', { class: 'spacer', style: 'flex:1' }), reloadBtn);
    const band = h('div');
    const groupsBox = h('div', { class: 'hs-groups' }, h('p', { class: 'empty', text: 'Đang tải cấu hình…' }));
    const otherBox = h('div');
    const panelsBox = h('div', { class: 'sec hq-panels' });
    const el = h('div', { class: 'wrap' }, head, band, groupsBox, otherBox, panelsBox);
    const rows = {};     // khoá → {el, refresh()}

    async function load() {
      if (loading) return;
      loading = true; reloadBtn.disabled = true;
      try {
        data = await HQ.getJSON('/api/config');
        loadErr = null;
      } catch (e) {
        loadErr = e;
      }
      loading = false; reloadBtn.disabled = false;
      if (alive) draw();
    }

    function draw() {
      band.replaceChildren();
      if (loadErr && !data) {
        band.append(h('div', { class: 'band red', role: 'alert' }, h('strong', { text: 'Không đọc được cấu hình.' }),
          h('span', { class: 'sub', text: loadErr.status === 404 ? 'Trụ sở chưa có mảng Cài đặt (hq_settings.py) — chạy /company-setup check.' : String(loadErr.message || loadErr) })));
        groupsBox.replaceChildren();
        return;
      }
      if (!data) return;
      if (data.schema_error) {
        band.append(h('div', { class: 'band amber', role: 'status' }, h('strong', { text: 'Chỉ xem được, chưa sửa được.' }),
          h('span', { class: 'sub', text: data.schema_error })));
      }
      const items = data.items || [];
      const byKey = {};
      for (const it of items) byKey[it.key] = it;
      const used = new Set();
      const groups = GROUPS.map((g) => {
        const list = g.keys.map((k) => byKey[k]).filter((it) => it && it.editable);
        list.forEach((it) => used.add(it.key));
        return { g, list };
      });
      // khoá sửa được mà chưa xếp nhóm (bảng khoá mới hơn trang) → nhóm cuối
      const extra = items.filter((it) => it.editable && !used.has(it.key));
      extra.forEach((it) => used.add(it.key));
      if (extra.length) groups.push({ g: { id: 'them', title: 'Khác (sửa được)', hint: '' }, list: extra });
      for (const k of Object.keys(rows)) delete rows[k];
      groupsBox.replaceChildren(...groups.filter((x) => x.list.length || x.g.cron).map(({ g, list }) => {
        const p = HQ.box(g.title, g.hint);
        p.el.id = 'cai-dat-' + g.id;
        for (const it of list) { const r = row(it); rows[it.key] = r; p.el.append(r.el); }
        if (g.cron) p.el.append(cronRow());
        return p.el;
      }));
      // chỉ đọc: gập lại
      const ro = items.filter((it) => !used.has(it.key));
      const det = h('details', { class: 'panel hs-more' },
        h('summary', null, 'Khác — chỉ xem (' + ro.length + ')'),
        h('p', { class: 'lbl', text: 'Sửa tay trong company/CONFIG.md hoặc chạy lại /company-setup. Khoá có KEY/TOKEN/SECRET/PASSWORD/AUD trong tên được che.' }),
        h('dl', { class: 'hs-ro' }, ro.map((it) => [h('dt', { text: it.key }),
          h('dd', null, h('span', { class: it.secret ? 'mono' : null, text: it.value === '' || it.value == null ? '(trống)' : it.value }),
            it.comment ? h('span', { class: 'hs-c', text: it.comment }) : null)])),
        h('dl', { class: 'hs-ro', style: 'margin-top:8px' },
          h('dt', { text: 'workspace' }), h('dd', { class: 'mono', text: data.root || data.workspace || '' }),
          h('dt', { text: 'file bí mật' }), h('dd', { class: 'mono', text: data.secrets_path || '' })));
      otherBox.replaceChildren(det);
      if (lastState) HQ.mountPanels(panelsBox, 'settings', lastState, { config: data, reload: load });
    }

    /* ---------- một khoá sửa được ---------- */
    function row(it) {
      const cur = current(it);
      const wrapEl = h('div', { class: 'hs-row', 'data-key': it.key });
      const r = { el: wrapEl };
      const get = () => (Object.prototype.hasOwnProperty.call(drafts, it.key) ? drafts[it.key] : (it.type === 'list' ? withAlways(it, cur) : cur));
      const set = (v) => { if (same(it, v, cur) && !(it.type === 'list' && (it.always || []).some((a) => !cur.includes(a)))) delete drafts[it.key]; else drafts[it.key] = v; };
      const errEl = h('span', { class: 'hs-err', role: 'alert', hidden: true });
      const saveBtn = h('button', { class: 'btn primary', type: 'button', onclick: () => save() }, 'Lưu');
      const undoBtn = h('button', { class: 'btn ghost', type: 'button', onclick: () => { delete drafts[it.key]; r.refresh(true); } }, 'Huỷ');
      const curEl = h('span', { class: 'hs-cur' });
      let ctl;

      function state() {
        const v = get();
        const changed = it.missing ? v != null && v !== '' && !(Array.isArray(v) && !v.length) : !same(it, v, cur) ||
          (it.type === 'list' && (it.always || []).some((a) => !cur.includes(a)));
        const err = changed ? problem(it, v) : null;
        errEl.hidden = !err; errEl.textContent = err || '';
        saveBtn.disabled = !changed || !!err;
        saveBtn.hidden = !changed; undoBtn.hidden = !changed;
        curEl.textContent = changed ? 'đang là: ' + show(it, it.missing ? null : cur) : '';
        if (ctl && ctl.tagName === 'INPUT') ctl.setAttribute('aria-invalid', err ? 'true' : 'false');
      }
      function control() {
        const v = get();
        const lblId = 'hs-l-' + it.key.replace(/[^A-Za-z0-9]/g, (c) => c.charCodeAt(0).toString(16));
        if (it.type === 'list') {
          const always = it.always || [];
          return h('div', { class: 'seg', role: 'group', 'aria-labelledby': lblId }, (it.options || []).map((o) => {
            const on = v.includes(o), locked = always.includes(o);
            return h('button', { type: 'button', 'aria-pressed': String(on), disabled: locked, title: locked ? 'luôn bật' : null,
              onclick: () => { const nv = on ? v.filter((x) => x !== o) : (it.options || []).filter((x) => x === o || v.includes(x)); set(nv); r.refresh(); } },
            (OPT_LABEL[it.key] || {})[o] || o, locked ? ' 🔒' : '');
          }));
        }
        if (it.type === 'choice' && (it.options || []).length <= 4) {
          return h('div', { class: 'seg', role: 'radiogroup', 'aria-labelledby': lblId }, it.options.map((o) =>
            h('button', { type: 'button', role: 'radio', 'aria-checked': String(v === o), 'aria-pressed': String(v === o),
              onclick: () => { set(o); r.refresh(); } }, o)));
        }
        if (it.type === 'choice') {
          const sel = h('select', { class: 'hqf-s', 'aria-labelledby': lblId, onchange: (e) => { set(e.target.value || null); state(); } },
            h('option', { value: '', text: '— chọn —' }), it.options.map((o) => h('option', { value: o, text: o })));
          sel.value = v || '';
          return sel;
        }
        if (isNum(it)) {
          const inp = h('input', { type: 'number', class: 'hs-num', inputmode: 'numeric', step: '1', 'aria-labelledby': lblId,
            min: it.min != null ? String(it.min) : null, max: it.max != null ? String(it.max) : null, value: v == null ? '' : String(v),
            'data-fk': 'hs:' + it.key,
            oninput: (e) => { const t = e.target.value.trim(); set(t === '' ? '' : (/^\d+$/.test(t) ? +t : t)); state(); },
            onkeydown: (e) => { if (e.key === 'Enter' && !saveBtn.disabled) save(); } });
          return inp;
        }
        return h('input', { type: 'text', class: 'textarea cf-in', 'aria-labelledby': lblId, value: v == null ? '' : String(v), maxlength: '200',
          'data-fk': 'hs:' + it.key, oninput: (e) => { set(e.target.value); state(); } });
      }
      r.refresh = (focusCtl) => {
        const lblId = 'hs-l-' + it.key.replace(/[^A-Za-z0-9]/g, (c) => c.charCodeAt(0).toString(16));
        const focused = wrapEl.contains(document.activeElement) ? document.activeElement : null;
        const fIdx = focused ? Array.from(wrapEl.querySelectorAll('button,input,select')).indexOf(focused) : -1;
        ctl = control();
        const unit = isNum(it) ? (it.unit || UNIT[it.key] || (it.type === 'hour' ? 'giờ' : '')) : '';
        const range = isNum(it) && it.min != null ? (it.type === 'hour' ? String(it.min).padStart(2, '0') + '–' + it.max : it.min + '–' + it.max) : '';
        wrapEl.replaceChildren(
          h('div', { class: 'hs-k' }, h('b', { id: lblId, text: LABEL[it.key] || it.key }), h('span', { class: 'mono', text: it.key }),
            it.missing ? h('span', { class: 'pill t-human', text: 'chưa có trong CONFIG' }) : null),
          it.comment ? h('span', { class: 'hs-c', text: it.comment }) : null,
          h('div', { class: 'hs-ctl' }, ctl, unit ? h('span', { class: 'lbl', text: unit + (range ? ' · ' + range : '') }) : (range ? h('span', { class: 'lbl', text: range }) : null),
            saveBtn, undoBtn, curEl),
          errEl);
        state();
        if (focusCtl === true) { /* sau Huỷ: không giành focus */ } else if (fIdx >= 0) {
          const n = wrapEl.querySelectorAll('button,input,select')[fIdx]; if (n) n.focus({ preventScroll: true });
        }
      };
      async function save() {
        const v = get();
        if (problem(it, v)) return;
        const from = it.missing ? '(trống)' : show(it, cur);
        const to = show(it, it.type === 'list' ? withAlways(it, v) : v);
        const res = await HQ.confirmAct({
          title: 'Đổi ' + it.key + ' từ ' + from + ' thành ' + to + '?',
          text: (NOTE[it.key] ? NOTE[it.key] + ' ' : '') + 'Ghi vào company/CONFIG.md (giữ chú thích) và Nhật ký quyết định. Lượt điều phối kế tiếp dùng giá trị mới.',
          ok: 'Lưu',
          body: () => ({ action: 'config', op: 'set', key: it.key, value: wire(it, v) }),
          okMsg: 'Đã lưu ' + it.key,
          warnRc: [3, 4, 5],
        });
        if (res && res.ok) { delete drafts[it.key]; await load(); }
      }
      r.refresh();
      return r;
    }

    /* ---------- lịch chạy tự động (install-cron) ---------- */
    function cronRow() {
      const c = (data && data.cron) || {};
      const cur = c.interval_min || null;
      const inp = h('input', { type: 'number', class: 'hs-num', min: '5', max: '240', step: '5', value: String(cur || 30), 'aria-labelledby': 'hs-cron-l', 'data-fk': 'hs:cron' });
      const btn = h('button', { class: 'btn primary', type: 'button' }, c.installed ? 'Đổi lịch' : 'Cài lịch');
      const err = h('span', { class: 'hs-err', role: 'alert', hidden: true });
      const check = () => {
        const n = inp.value.trim();
        const bad = !/^\d+$/.test(n) || +n < 5 || +n > 240;
        err.hidden = !bad; err.textContent = bad ? 'Từ 5 tới 240 phút.' : '';
        btn.disabled = bad || (c.installed && +n === cur);
        inp.setAttribute('aria-invalid', bad ? 'true' : 'false');
      };
      inp.addEventListener('input', check);
      btn.addEventListener('click', async () => {
        const n = +inp.value.trim();
        const res = await HQ.confirmAct({
          title: (c.installed ? 'Đổi lịch tick từ mỗi ' + cur + ' phút thành mỗi ' : 'Cài lịch tick mỗi ') + n + ' phút?',
          text: 'Cài lại agent launchd chạy company.sh tick theo lịch mới. Nếu Trụ sở chưa chạy qua launchd thì trang mất kết nối vài giây rồi tự nối lại.',
          ok: c.installed ? 'Đổi lịch' : 'Cài lịch',
          body: () => ({ action: 'config', op: 'cron', value: n }),
          okMsg: 'Đã đặt lịch mỗi ' + n + ' phút',
        });
        if (res && res.ok) load();
      });
      check();
      const st = c.installed
        ? HQ.pill('t-run', 'Đã cài' + (cur ? ' · mỗi ' + cur + ' phút' : ''))
        : HQ.pill('t-human', 'Chưa cài lịch — công ty chỉ chạy khi anh gõ /company');
      return h('div', { class: 'hs-row', 'data-key': 'cron' },
        h('div', { class: 'hs-k' }, h('b', { id: 'hs-cron-l', text: 'Lịch chạy tự động (tick)' }), h('span', { class: 'mono', text: 'install-cron' })),
        h('div', { class: 'hs-ctl' }, st, c.next_eta ? h('span', { class: 'lbl', text: 'lượt kế ~' + HQ.whenS(c.next_eta) }) : null),
        h('div', { class: 'hs-ctl' }, inp, h('span', { class: 'lbl', text: 'phút · 5–240' }), btn), err);
    }

    return {
      el,
      update(st) {
        lastState = st;
        if (data) HQ.mountPanels(panelsBox, 'settings', st, { config: data, reload: load });
      },
      mounted() { load(); },
      destroy() { alive = false; },
    };
  }

  HQ.tab({ id: 'settings', title: 'Cài đặt', order: 60, href: '#/settings', view: () => SettingsView() });
})();

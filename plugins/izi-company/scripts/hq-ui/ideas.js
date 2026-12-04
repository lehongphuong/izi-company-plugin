/* =====================================================================
   Trụ sở izi-company — ideas.js: tab Ý tưởng (#/ideas, #/ideas/<lab>/<IDEA-x>) — docs/hq/CONTROL-SPEC.md §3.4.
   Dải lab + nút chạy tìm ý tưởng, thanh lọc có số đếm, bảng thẻ, khung chi tiết với nút Duyệt / Gác / Loại / Hồi sinh.
   Chỉ dùng window.HQ (core.js); bọc IIFE, không khai báo biến toàn cục. Chữ từ API luôn qua text node (HQ.h, HQ.md).
   ===================================================================== */
(function () {
  'use strict';
  const HQ = window.HQ;
  if (!HQ) return;
  const { h, md, pill, toast, getJSON, confirmAct, ask, cut, bars } = HQ;

  /* ---------- kiểu riêng của tab (tiền tố ide-) ---------- */
  if (!document.getElementById('hq-ideas-css')) {
    const css = `
.ide-top{display:flex;flex-wrap:wrap;align-items:center;gap:10px 16px}
.ide-top h1{font-size:18px;font-weight:700;margin:0}
.ide-top .sub{color:var(--muted);font-size:13px}
.ide-top .spacer{flex:1}
.ide-labs{display:grid;grid-template-columns:repeat(auto-fill,minmax(min(300px,100%),1fr));gap:12px}
.ide-lab{gap:8px}
.ide-lab .r1{display:flex;flex-wrap:wrap;align-items:center;gap:6px 10px}
.ide-lab .nm{font-weight:700;font-size:15px;background:none;border:0;color:var(--ink);padding:0;font:inherit;font-weight:700;cursor:pointer;text-align:left}
.ide-lab .nm:hover{text-decoration:underline}
.ide-lab .r1 .pill{margin-left:auto}
.ide-lab .meta{font-size:12.5px;color:var(--ink2);display:flex;flex-wrap:wrap;gap:4px 12px}
.ide-lab .cfg{font-size:12px;color:var(--muted);overflow-wrap:anywhere;margin:0}
.ide-lab .cfg b{color:var(--ink2);font-weight:600}
.ide-ratio{display:flex;height:8px;border-radius:4px;overflow:hidden;background:var(--line)}
.ide-ratio span{display:block;height:100%}
.ide-leg{display:flex;flex-wrap:wrap;gap:4px 12px;font-size:11.5px;color:var(--muted)}
.ide-leg i{display:inline-block;width:8px;height:8px;border-radius:2px;margin-right:4px;vertical-align:0}
.ide-bar{display:flex;align-items:center;gap:8px;min-width:110px}
.ide-bar .bar{flex:1;min-width:50px}
.ide-bar b{font-family:var(--mono);font-size:12.5px;min-width:22px;text-align:right}
.ide-sm{display:block;font-size:12px;color:var(--muted);font-weight:400;margin-top:2px;overflow-wrap:anywhere}
.ide-flags{display:inline-flex;gap:6px;white-space:nowrap}
.ide-flags a{text-decoration:none}
.ide-bar2{display:flex;flex-wrap:wrap;align-items:center;gap:8px 12px}
.ide-bar2 .cnt{font-size:12.5px;color:var(--muted)}
.ide-d{display:flex;flex-direction:column;gap:14px;min-width:0}
.ide-d .hd{display:flex;flex-wrap:wrap;align-items:center;gap:6px 10px}
.ide-d .ref{font-family:var(--mono);font-size:12px;color:var(--muted)}
.ide-d .pitch{font-size:15px;line-height:1.55;color:var(--ink);margin:0}
.ide-d h3{font-size:13px;font-weight:700;color:var(--head);margin:0 0 6px}
.ide-d details{border:1px solid var(--line2);border-radius:8px;background:#10141B}
.ide-d details>summary{cursor:pointer;padding:8px 12px;font-size:13px;font-weight:600;color:var(--ink2);list-style-position:inside}
.ide-d details>summary .ms{font-weight:400;color:var(--muted);margin-left:6px}
.ide-d details>.md,.ide-d details>.in{padding:4px 12px 12px}
.ide-neg{background:#2A1515;border:1px solid #5A2A2A;border-radius:10px;padding:10px 14px;color:#FBC4C4;font-size:13.5px;line-height:1.5}
.ide-neg strong{display:block;font-size:12px;letter-spacing:.02em;margin-bottom:4px;color:#F8A5A5}
.ide-hist{margin:0;padding-left:18px;font-size:12.5px;display:flex;flex-direction:column;gap:4px;color:var(--ink2)}
.ide-hist .w{color:var(--muted)}
.ide-acts{display:flex;flex-wrap:wrap;gap:8px;align-items:center}
.ide-acts .why{font-size:12px;color:var(--muted);flex-basis:100%}
.ide-files{display:flex;flex-direction:column;gap:6px}
.ide-sig{margin:0;padding-left:18px;font-size:12.5px;display:flex;flex-direction:column;gap:6px}
.ide-sig .src{color:var(--muted);overflow-wrap:anywhere}
@media (max-width:639.98px){ .ide-top h1{font-size:16px} .ide-lab .r1 .pill{margin-left:0} }
`;
    document.head.append(h('style', { id: 'hq-ideas-css' }, css));
  }

  /* ---------- nhãn, màu ---------- */
  const TRACK_LABEL = { sub: 'sub · thuê bao', ads: 'ads · quảng cáo', vn: 'vn · Việt Nam' };
  const STATUS_LABEL = { draft: 'nháp', scored: 'đã chấm', validated: 'đã kiểm chứng', approved: 'đã duyệt', 'handed-off': 'đã bàn giao',
    building: 'đang build', live: 'đã lên store', scaled: 'mở rộng', iterating: 'đang sửa', parked: 'gác lại', killed: 'đã loại' };
  const statusTone = (s) => ({ approved: 't-run', 'handed-off': 't-run', building: 't-run', live: 't-run', scaled: 't-run', iterating: 't-run',
    validated: 't-done', parked: 't-human', killed: 't-dead' }[s] || 't-idle');
  const criticCls = (v) => (v === 'KEEP' ? 'v-ok' : v === 'KILL' ? 'v-bad' : v === 'PARK' ? 'v-warn' : 'v-none');
  function verdictCls(v) {
    v = String(v || '').toUpperCase();
    if (/KHÔNG ĐỦ/.test(v)) return 'v-bad';
    if (/ĐỦ ĐỂ BUILD/.test(v)) return 'v-ok';
    if (/TRẢ PHÍ/.test(v)) return 'v-warn';
    if (/CẦN TEST/.test(v)) return 'v-info';
    return 'v-none';
  }
  const scoreColor = (n) => (n >= 70 ? 'var(--green)' : n >= 50 ? 'var(--amber)' : 'var(--red)');
  const enc = encodeURIComponent;
  const lsGet = (k, d) => { try { const v = localStorage.getItem(k); return v == null ? d : v; } catch (e) { return d; } };
  const lsSet = (k, v) => { try { localStorage.setItem(k, v); } catch (e) { /* bỏ qua */ } };

  function scoreBar(n) {
    if (n == null) return null;
    const v = Math.max(0, Math.min(100, +n || 0));
    return h('span', { class: 'ide-bar', 'aria-label': 'điểm ' + v + '/100' },
      h('span', { class: 'bar', 'aria-hidden': 'true' }, h('span', { style: 'width:' + v + '%;background:' + scoreColor(v) })), h('b', { text: String(v) }));
  }
  function statusPill(s) { return s ? pill(statusTone(s), STATUS_LABEL[s] || s) : null; }
  function verdictTag(v) { return v ? h('span', { class: 'vb ' + criticCls(v), text: v }) : null; }

  /* lab_of_track của company.sh, phía trang: track → lab sẽ chạy (để ghi "→ chạy ở lab …") */
  function labForTrack(t, labs, enabled) {
    if (labs.some((l) => l.name === t)) return t;
    if (labs.some((l) => l.name === 'lab-' + t)) return 'lab-' + t;
    const m = labs.find((l) => (l.tracks || []).includes(t));
    if (m) return m.name;
    if (labs.some((l) => l.name === 'lab') && enabled.includes(t)) return 'lab';
    return null;
  }

  /* ---------- hành động ---------- */
  async function runScout(data, preset) {
    const labs = (data && data.labs) || [], enabled = (data && data.tracks_enabled) || [];
    const tracks = ['sub', 'ads', 'vn'];
    for (const l of labs) for (const t of l.tracks || []) if (!tracks.includes(t)) tracks.push(t);
    const opts = tracks.map((t) => {
      const lab = labForTrack(t, labs, enabled);
      return { v: t, label: TRACK_LABEL[t] || t,
        hint: (lab ? '→ chạy ở lab ' + lab : '→ chưa có lab cho track này (tạo lab-' + t + '/ bằng /company-setup check)') + (enabled.includes(t) ? '' : ' · đang tắt trong CONFIG') };
    });
    let value = preset && preset.track;
    if (!value || !tracks.includes(value)) value = enabled.find((t) => tracks.includes(t)) || tracks[0];
    const res = await confirmAct({
      title: 'Chạy tìm ý tưởng',
      text: 'Mở một vòng izi-scout chạy nền: quét thị trường → đào nỗi đau → tạo thẻ → chấm → kiểm chứng. Kết quả về tab này; thẻ đáng làm sẽ chờ anh duyệt.',
      ok: 'Chạy vòng tìm ý tưởng',
      fields: [
        { name: 'target', type: 'radio', label: 'Track', options: opts, value },
        { name: 'quick', type: 'checkbox', label: 'Vòng nhanh (bỏ kiểm chứng)' },
        { name: 'auto', type: 'checkbox', label: 'Tự chọn ý tưởng tốt nhất (auto)', hint: 'không dừng chờ anh duyệt ở bước 5' },
        { name: 'niche', type: 'text', label: 'Ngách (tuỳ chọn)', placeholder: 'vd: app chấm công cho tiệm nail ở Mỹ', maxlength: 200 },
      ],
      body: (v) => ({ action: 'scout', target: v.target, quick: !!v.quick, auto: !!v.auto, niche: v.niche || '' }),
      okMsg: 'Đã mở vòng tìm ý tưởng',
    });
    return res;
  }

  async function ideaAct(op, d) {
    const it = d.item, ref = it.ref;
    if (op === 'approve') {
      let force = false;
      if (it.status === 'killed') {
        const yes = await ask({ title: 'Thẻ đã bị loại. Vẫn duyệt?', text: ref + ' đang ở trạng thái killed (critic ' + (it.verdict || '?') + ' ' + (it.score != null ? it.score + 'đ' : '') + '). Duyệt sẽ ép đi tiếp spec → build.', ok: 'Vẫn duyệt', danger: true });
        if (!yes) return null;
        force = true;
      }
      return confirmAct({
        title: 'Duyệt ' + ref + ' — đi tiếp spec → build?',
        text: it.in_inbox && /^G1-/.test(it.in_inbox)
          ? 'Thẻ đang nằm trong ' + it.in_inbox + ': em ghi trả lời vào mục đó rồi gọi lượt điều phối ngay.'
          : 'Thẻ chuyển sang approved và mở việc bàn giao (' + it.lab + '.spec). Nếu lab đang chạy spec, em ghi lời dặn cho lượt sau.',
        ok: 'Duyệt (đi tiếp spec → build)',
        fields: [{ name: 'note', type: 'textarea', label: 'Ghi chú cho team (tuỳ chọn)', placeholder: 'vd: làm bản iOS trước, giữ giá 2,99 USD', maxlength: 500 }],
        body: (v) => ({ action: 'idea', op: 'approve', ref, note: v.note || '', force }),
        okMsg: 'Đã duyệt ' + ref,
      });
    }
    if (op === 'park') {
      return confirmAct({
        title: 'Gác lại ' + ref + '?', text: 'Thẻ chuyển sang parked; Verdict của critic giữ nguyên. Hồi sinh lại được bất cứ lúc nào.', ok: 'Gác lại',
        fields: [{ name: 'note', type: 'textarea', label: 'Lý do (tuỳ chọn)', maxlength: 500 }],
        body: (v) => ({ action: 'idea', op: 'park', ref, note: v.note || '' }), okMsg: 'Đã gác ' + ref,
      });
    }
    if (op === 'kill') {
      return confirmAct({
        title: 'Loại ' + ref + '?', text: 'Thẻ chuyển sang killed. Ghi lý do để các vòng sau không đi lại đường cũ.', ok: 'Loại thẻ', danger: true,
        fields: [{ name: 'note', type: 'textarea', label: 'Lý do', required: true, maxlength: 500 },
          { name: 'exclude_niche', type: 'checkbox', label: 'Loại cả ngách này cho các vòng sau', hint: it.niche ? '“' + cut(String(it.niche).replace(/\s*\([^()]*[PS]-\d[^()]*\)\s*$/, ''), 90) + '” vào LOẠI THÊM của ' + it.lab : null }],
        body: (v) => ({ action: 'idea', op: 'kill', ref, note: v.note, exclude_niche: !!v.exclude_niche }), okMsg: 'Đã loại ' + ref,
      });
    }
    if (op === 'revive') {
      return confirmAct({
        title: 'Hồi sinh ' + ref + '?', text: 'Thẻ về scored và em ghi lời dặn để vòng scout kế cho validator kiểm chứng lại thẻ này.', ok: 'Hồi sinh',
        fields: [{ name: 'note', type: 'textarea', label: 'Ghi chú cho vòng kế (tuỳ chọn)', placeholder: 'vd: thị trường đã đổi, kiểm lại doanh thu đối thủ', maxlength: 500 }],
        body: (v) => ({ action: 'idea', op: 'revive', ref, note: v.note || '' }), okMsg: 'Đã hồi sinh ' + ref,
      });
    }
    return null;
  }

  /* ---------- khung chi tiết ---------- */
  function fileBox(f) {
    const inner = h('div', { class: 'md' }, h('p', { class: 'empty', text: 'Đang tải…' }));
    const d = h('details', null, h('summary', null, f.name, h('span', { class: 'ms mono', text: f.path })), inner);
    let loaded = false;
    d.addEventListener('toggle', async () => {
      if (!d.open || loaded) return;
      loaded = true;
      try {
        const r = await getJSON('/api/idea-file?path=' + enc(f.path));
        inner.replaceChildren(...md(r.md || '(trống)'), r.truncated ? h('p', { class: 'muted', text: '(file dài — chỉ hiện 200 KB đầu)' }) : null);
      } catch (e) { loaded = false; inner.replaceChildren(h('p', { class: 'empty', text: 'Không đọc được file (' + e.message + ').' })); }
    });
    return d;
  }
  function sectionBox(title, body, open, hint) {
    return h('details', open ? { open: true } : null, h('summary', null, title, hint ? h('span', { class: 'ms', text: hint }) : null),
      typeof body === 'string' ? h('div', { class: 'md' }, md(body)) : h('div', { class: 'in' }, body));
  }
  function renderDetail(d, onAct) {
    const it = d.item || {}, a = d.actions || {};
    const out = [];
    out.push(h('div', { class: 'hd' }, h('span', { class: 'ref', text: it.ref }), verdictTag(it.verdict), statusPill(it.status),
      it.score != null ? h('span', { class: 'chip', text: it.score + '/100' }) : null,
      it.round ? h('span', { class: 'chip', text: 'vòng ' + it.round }) : null,
      it.track ? h('span', { class: 'chip', text: it.track }) : null,
      it.in_inbox ? h('a', { class: 'chip warn', href: '#/inbox/' + enc(it.in_inbox), text: '📥 ' + it.in_inbox }) : null));
    if (d.pitch) out.push(h('div', null, h('h3', { text: 'Một câu' }), h('p', { class: 'pitch', text: d.pitch })));
    if (it.niche) out.push(h('p', { class: 'muted', style: 'margin:0;font-size:12.5px', text: 'Ngách: ' + it.niche }));
    if ((d.score_parts || []).length) {
      const tot = d.score_parts.reduce((s, p) => s + (+p.score || 0), 0), max = d.score_parts.reduce((s, p) => s + (+p.max || 0), 0);
      out.push(h('div', null, h('h3', { text: 'Điểm từng phần · ' + tot + '/' + max }),
        bars(d.score_parts.map((p) => ({ label: p.name, value: p.score, max: p.max }))), null));
    }
    if (d.against) out.push(h('div', { class: 'ide-neg', role: 'note' }, h('strong', { text: 'LÝ DO MẠNH NHẤT ĐỂ KHÔNG LÀM' }), d.against));
    if (d.validation) {
      out.push(sectionBox(h('span', null, 'Kiểm chứng: ', h('span', { class: 'vb ' + verdictCls(d.validation.verdict), text: d.validation.verdict || 'chưa có kết luận' })),
        d.validation.md || '', false, d.validation.path));
    }
    if (d.card) {
      if (d.card.meta) out.push(h('p', { class: 'muted', style: 'margin:0;font-size:12px;white-space:pre-line;overflow-wrap:anywhere', text: d.card.meta }));
      const secs = (d.card.sections || []).filter((s) => !/^(một câu|nhật ký)/i.test(s.title || ''));
      if (secs.length) out.push(h('div', { class: 'ide-files' }, h('h3', { text: 'Thẻ ý tưởng' }), secs.map((s) => sectionBox(s.title, s.md))));
    } else {
      out.push(h('p', { class: 'empty', text: 'Chưa có file thẻ trong ideas/ — chỉ có hàng trong IDEAS.md.' }));
    }
    if ((d.pains || []).length) {
      out.push(h('div', { class: 'ide-files' }, h('h3', { text: 'Nỗi đau (' + d.pains.length + ')' }),
        d.pains.map((p) => sectionBox(p.id + (p.title ? ' · ' + p.title : ''), p.md))));
    }
    if ((d.signals || []).length) {
      out.push(h('div', null, h('h3', { text: 'Tín hiệu thị trường (' + d.signals.length + ')' }),
        h('ul', { class: 'ide-sig' }, d.signals.map((s) => {
          const r = s.row || null;
          if (!r) return h('li', null, h('b', { text: s.id + ' ' }), cut(s.line, 400));
          return h('li', null, h('b', { text: s.id + ' ' }), r['Tín hiệu'] || cut(s.line, 300),
            r['Số liệu'] ? h('span', { class: 'ide-sm', text: r['Số liệu'] }) : null,
            r['Nguồn'] ? h('span', { class: 'ide-sm src', text: 'Nguồn: ' + cut(r['Nguồn'], 240) }) : null);
        }))));
    }
    if ((d.handoff || []).length) out.push(h('div', { class: 'ide-files' }, h('h3', { text: 'File bàn giao' }), d.handoff.map(fileBox)));
    if ((d.history || []).length) {
      out.push(h('div', null, h('h3', { text: 'Lịch sử' }), h('ol', { class: 'ide-hist' }, d.history.map((x) =>
        h('li', null, h('span', { class: 'w', text: [x.date, x.who].filter(Boolean).join(' · ') + (x.date || x.who ? ': ' : '') }), x.what)))));
    }
    // nút
    const why = (k) => (a.busy && k !== 'approve' ? a.busy + ' — đợi xong mới đổi được' : a[k] ? null : {
      approve: 'Thẻ đã được duyệt (' + (STATUS_LABEL[it.status] || it.status) + ')', park: 'Chỉ gác được thẻ nháp / đã chấm / đã kiểm chứng',
      kill: 'Thẻ đã loại hoặc đã đi tiếp', revive: 'Chỉ hồi sinh thẻ gác lại / đã loại' }[k]);
    const btn = (k, label, cls) => {
      const w = why(k);
      return h('button', { type: 'button', class: 'btn ' + cls, disabled: !a[k], title: w || null, 'aria-describedby': null,
        onclick: () => onAct(k) }, label);
    };
    const acts = h('div', { class: 'ide-acts' },
      btn('approve', 'Duyệt (đi tiếp spec → build)', 'primary lg'), btn('park', 'Gác lại', 'ghost'), btn('kill', 'Loại', 'danger'), btn('revive', 'Hồi sinh', 'ghost'),
      a.busy ? h('span', { class: 'why', text: a.busy + ' — chỉ duyệt được; gác / loại / hồi sinh đợi vòng xong.' }) : null);
    return { body: out, acts };
  }

  /* ---------- màn #/ideas ---------- */
  function IdeasView(params) {
    let data = null, alive = true, seq = 0, lastSig = null, lastLoad = 0, detail = null, detailKey = null;
    let showKilled = lsGet('hq.ideas.killed', '0') === '1';
    const runBtn = h('button', { type: 'button', class: 'btn primary lg', onclick: () => runScout(data).then((r) => { if (r && r.ok) load(); }) }, 'Chạy tìm ý tưởng');
    const sub = h('span', { class: 'sub', text: 'Đang tải…' });
    const top = h('div', { class: 'ide-top' }, h('h1', { text: 'Ý tưởng' }), sub, h('span', { class: 'spacer' }), runBtn);
    const labsBox = h('div', { class: 'ide-labs', 'aria-label': 'Các lab tìm ý tưởng' });
    const errBox = h('div', { hidden: true });
    const cntEl = h('span', { class: 'cnt' });
    const killBtn = h('button', { type: 'button', class: 'btn outline', 'aria-pressed': String(showKilled),
      onclick: () => { showKilled = !showKilled; lsSet('hq.ideas.killed', showKilled ? '1' : '0'); load(); } });
    const fl = HQ.filters({ key: 'ideas', chips: [], search: { placeholder: 'Tìm tên, ngách, mã (không cần dấu)…' } }, {}, () => load());
    const tbl = HQ.table({
      cols: [
        { key: 'id', title: 'ID', w: '120px', sort: (r) => +(r.id.match(/\d+$/) || [0])[0], render: (r) => h('span', null, h('span', { class: 'mono', text: r.id }), h('span', { class: 'ide-sm', text: r.lab })) },
        { key: 'name', title: 'Tên', main: true, render: (r) => h('span', null, r.name || '—', r.niche ? h('span', { class: 'ide-sm', text: cut(r.niche, 140) }) : null) },
        { key: 'track', title: 'Track', w: '70px' },
        { key: 'score', title: 'Điểm', w: '140px', render: (r) => scoreBar(r.score) },
        { key: 'verdict', title: 'Verdict', w: '80px', render: (r) => verdictTag(r.verdict) },
        { key: 'status', title: 'Trạng thái', w: '130px', render: (r) => statusPill(r.status) },
        { key: 'round', title: 'Vòng', w: '100px', render: (r) => (r.round ? h('span', { class: 'mono', title: r.round_raw || null, text: r.round }) : null) },
        { key: 'flags', title: 'Cờ', w: '70px', nosort: true, render: (r) => (r.in_inbox || r.has_validation || r.has_handoff ? h('span', { class: 'ide-flags' },
          r.in_inbox ? h('a', { href: '#/inbox/' + enc(r.in_inbox), title: 'Đang chờ anh trong ' + r.in_inbox, 'aria-label': 'trong ' + r.in_inbox, text: '📥' }) : null,
          r.has_validation ? h('span', { title: 'Có kiểm chứng (VALIDATION.md)', 'aria-label': 'có kiểm chứng', text: '✔' }) : null,
          r.has_handoff ? h('span', { title: 'Có bàn giao (REQUIREMENTS / MARKETING_BRIEF)', 'aria-label': 'có bàn giao', text: '📦' }) : null) : null) },
      ],
      rows: [], sortKey: '-score', empty: 'Không có thẻ nào khớp bộ lọc.',
      onRow: (r) => openDetail(r.lab, r.id, true),
    });
    const el = h('div', { class: 'wrap' }, top, errBox, labsBox,
      h('section', { class: 'sec', 'aria-label': 'Danh sách thẻ ý tưởng' }, h('div', { class: 'ide-bar2' }, fl, killBtn, cntEl), tbl));

    function query() {
      const v = fl.value(), p = [];
      for (const k of ['lab', 'track', 'verdict', 'status', 'round', 'q']) if (v[k]) p.push(k + '=' + enc(v[k]));
      if (!showKilled && v.status !== 'killed') p.push('hide=killed');
      p.push('limit=1000');
      return '/api/ideas?' + p.join('&');
    }
    async function load() {
      const my = ++seq;
      lastLoad = Date.now();
      try {
        const r = await getJSON(query());
        if (!alive || my !== seq) return;
        data = r; errBox.hidden = true;
        draw();
      } catch (e) {
        if (!alive || my !== seq) return;
        errBox.hidden = false;
        errBox.replaceChildren(h('div', { class: 'band red', role: 'alert' }, h('strong', { text: 'Không tải được danh sách ý tưởng.' }), h('span', { class: 'sub', text: e.message })));
      }
    }
    function chipsFrom(f) {
      const cur = fl.value();
      const opt = (k, lab) => {
        const o = Object.keys((f && f[k]) || {}).filter((v) => v !== '—').map((v) => ({ v, label: lab ? lab(v) : v, n: f[k][v] }));
        // lựa chọn đang giữ (nhớ từ lần trước) mà không còn trong facets vẫn hiện, để bỏ chọn được
        if (cur[k] && !o.some((x) => String(x.v) === String(cur[k]))) o.push({ v: cur[k], label: lab ? lab(cur[k]) : cur[k], n: 0 });
        return o;
      };
      return [
        { key: 'lab', label: 'Lab', options: opt('lab') },
        { key: 'track', label: 'Track', options: opt('track') },
        { key: 'verdict', label: 'Verdict', options: opt('verdict') },
        { key: 'status', label: 'Trạng thái', options: opt('status', (v) => STATUS_LABEL[v] || v) },
        { key: 'round', label: 'Vòng', options: opt('round').sort((a, b) => String(b.v).localeCompare(String(a.v))) },
      ];
    }
    function labCard(l) {
      const c = l.counts || {}, tot = l.total || 0;
      const running = l.job && (l.job.status === 'RUNNING' || l.job.status === 'STALE');
      const st = running ? pill('t-run', 'ĐANG CHẠY', true) : /^NEED_HUMAN/.test(l.status || '') ? pill('t-human', 'CHỜ ANH') : pill('t-idle', l.status || 'chưa chạy');
      const killed = c.killed || 0, parked = c.parked || 0, live = Math.max(0, tot - killed - parked);
      const pct = (n) => (tot ? (n / tot) * 100 : 0).toFixed(1) + '%';
      const cfg = l.config || {};
      return h('article', { class: 'card ide-lab', 'aria-label': 'Lab ' + l.name },
        h('div', { class: 'r1' }, h('button', { type: 'button', class: 'nm', title: 'Chỉ xem thẻ của ' + l.name, onclick: () => { fl.set(Object.assign(fl.value(), { lab: l.name })); load(); } }, l.name),
          l.track ? h('span', { class: 'chip', text: (l.tracks || [l.track]).join(', ') }) : null, st),
        h('div', { class: 'meta' }, l.step ? h('span', { text: 'Bước ' + l.step }) : null,
          l.last_round ? h('span', { text: 'vòng gần nhất ' + l.last_round + ' · ' + l.rounds + ' vòng' }) : h('span', { text: 'chưa có vòng nào' }),
          running && l.job ? h('a', { href: HQ.jobHref(l.job.name), text: l.job.name + ' →' }) : null),
        /^NEED_HUMAN/.test(l.status || '') && l.reason ? h('p', { class: 'cfg', style: 'color:var(--amber-ink)', text: cut(l.reason, 160) }) : null,
        tot ? h('div', null, h('div', { class: 'ide-ratio', role: 'img', 'aria-label': tot + ' thẻ: ' + live + ' còn sống, ' + parked + ' gác, ' + killed + ' loại' },
          h('span', { style: 'width:' + pct(live) + ';background:var(--green)' }), h('span', { style: 'width:' + pct(parked) + ';background:var(--amber)' }),
          h('span', { style: 'width:' + pct(killed) + ';background:#5A2A2A' })),
        h('div', { class: 'ide-leg', 'aria-hidden': 'true' }, h('span', null, h('i', { style: 'background:var(--green)' }), live + ' còn sống'),
          h('span', null, h('i', { style: 'background:var(--amber)' }), parked + ' gác'), h('span', null, h('i', { style: 'background:#5A2A2A' }), killed + ' loại'))) : null,
        cfg['NGÁCH ƯU TIÊN'] ? h('p', { class: 'cfg', title: cfg['NGÁCH ƯU TIÊN'] }, h('b', { text: 'Ưu tiên: ' }), cut(cfg['NGÁCH ƯU TIÊN'], 120)) : null,
        cfg['LOẠI THÊM'] ? h('p', { class: 'cfg', title: cut(cfg['LOẠI THÊM'], 1500) }, h('b', { text: 'Loại thêm: ' }), cut(cfg['LOẠI THÊM'], 120)) : null,
        h('div', null, h('button', { type: 'button', class: 'btn ghost', disabled: running || null, title: running ? l.job.name + ' đang chạy' : null,
          onclick: () => runScout(data, { track: l.track || l.name }).then((r) => { if (r && r.ok) load(); }) }, running ? 'Đang chạy…' : 'Chạy tìm ý tưởng')));
    }
    function draw() {
      if (!data) return;
      const labs = data.labs || [];
      const all = labs.reduce((s, l) => s + (l.total || 0), 0);
      const sm = (HQ.state && HQ.state.summary && HQ.state.summary.ideas) || {};
      sub.textContent = all + ' thẻ · ' + labs.length + ' lab' + (sm.worth ? ' · ' + sm.worth + ' đáng xem' : '') + ((data.tracks_enabled || []).length ? ' · track bật: ' + data.tracks_enabled.join(', ') : '');
      HQ.patch(labsBox, labs, (ls) => ls.length ? ls.map(labCard) : [h('p', { class: 'empty', text: 'Chưa có lab nào (lab/ hoặc lab-<track>/ có scout/).' })]);
      fl.update(chipsFrom(data.facets));
      const nk = ((data.facets || {}).status || {}).killed || 0;
      killBtn.textContent = showKilled ? 'Ẩn thẻ đã loại' : 'Hiện thẻ đã loại (' + nk + ')';
      killBtn.setAttribute('aria-pressed', String(showKilled));
      cntEl.textContent = data.total + ' thẻ';
      tbl.update(data.items || []);
    }

    /* chi tiết: mở trong khung trượt; URL #/ideas/<lab>/<ID> (đổi URL không định tuyến lại) */
    async function openDetail(lab, id, push) {
      detailKey = lab + '/' + id;
      const href = '#/ideas/' + enc(lab) + '/' + enc(id);
      if (push && location.hash !== href) { try { history.pushState(null, '', href); } catch (e) { /* bỏ qua */ } }
      const actBox = h('div', { class: 'ide-acts' });
      const body = h('div', { class: 'ide-d' }, h('p', { class: 'empty', text: 'Đang tải ' + lab + ':' + id + '…' }));
      detail = HQ.drawer({ title: id, body, actions: [actBox], onClose: () => {
        if (detail && detail.inner === body) { detail = null; detailKey = null; }
        if (location.hash === href) { try { history.replaceState(null, '', '#/ideas'); } catch (e) { /* bỏ qua */ } }
      } });
      detail.actBox = actBox;
      detail.inner = body;
      detail.key = detailKey;
      await loadDetail();
    }
    async function loadDetail() {
      if (!detail) return;
      const dd = detail, [lab, id] = dd.key.split('/');
      try {
        const d = await getJSON('/api/idea/' + enc(lab) + '/' + enc(id));
        if (detail !== dd) return;
        const titleEl = dd.el.querySelector('.dh h2');
        if (titleEl) titleEl.textContent = id + ' · ' + (d.item.name || '');
        const r = renderDetail(d, async (op) => {
          const res = await ideaAct(op, d);
          if (res && res.ok) { load(); loadDetail(); }
        });
        dd.inner.replaceChildren(...r.body);
        dd.actBox.replaceChildren(...r.acts.childNodes);
      } catch (e) {
        if (detail !== dd) return;
        dd.inner.replaceChildren(h('p', { class: 'empty', text: e.status === 404 ? 'Không có thẻ ' + lab + ':' + id + '.' : 'Không tải được thẻ (' + e.message + ').' }));
        dd.actBox.replaceChildren();
      }
    }

    load();
    if (params && params.length >= 2 && /^lab(-[a-z0-9-]+)?$/.test(params[0]) && /^IDEA-\d+$/.test(params[1])) setTimeout(() => { if (alive) openDetail(params[0], params[1], false); }, 0);
    return {
      el,
      update(st) {
        // tải lại khi số thẻ / việc của lab đổi, hoặc mỗi 60 giây
        const s = st && st.summary && st.summary.ideas;
        const jobs = ((st && st.jobs) || []).filter((j) => /\.(scout|spec)$/.test(j.name)).map((j) => j.name + ':' + j.status);
        const sig = JSON.stringify([s || null, jobs]);
        if (lastSig !== null && (sig !== lastSig || Date.now() - lastLoad > 60000)) { load(); if (detail) loadDetail(); }
        lastSig = sig;
      },
      destroy() { alive = false; },
    };
  }

  HQ.tab({ id: 'ideas', title: 'Ý tưởng', order: 10, href: '#/ideas',
    badge: (st) => { const s = st && st.summary && st.summary.ideas; return s && typeof s.worth === 'number' ? s.worth : null; },
    view: (params) => IdeasView(params) });
})();

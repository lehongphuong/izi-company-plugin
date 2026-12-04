/* =====================================================================
   Trụ sở — backup.js: khối "Sao lưu" ở tab Cài đặt (CONTROL-SPEC §7.2).
   Tự vẽ độc lập (không cần settings.js): GET /api/backup, nút Bật sao lưu / Sao lưu ngay → hành động `backup` (nặng).
   ===================================================================== */
(function () {
  'use strict';
  const HQ = window.HQ;
  if (!HQ) return;
  const h = HQ.h;
  const TTL = 30 * 1000;

  const sec = HQ.box('Sao lưu', 'git riêng company/.backup.git → repo GitHub private, mỗi ngày sau giờ báo cáo');
  sec.el.classList.add('hq-backup');
  const body = h('div', { class: 'sec', style: 'gap:12px' });
  sec.el.append(body);
  let info = null, err = null, loadedAt = 0, loading = false;

  async function load(force) {
    if (loading || (!force && Date.now() - loadedAt < TTL)) return;
    loading = true;
    try { info = await HQ.getJSON('/api/backup'); err = null; } catch (e) { err = e; }
    loadedAt = Date.now(); loading = false;
    draw();
  }

  function ago(ts) {
    if (!ts) return null;
    const s = Math.max(0, HQ.nowS() - ts);
    return HQ.whenS(ts) + ' (' + (s < 60 ? 'vừa xong' : HQ.dur(s) + ' trước') + ')';
  }

  async function enable() {
    const res = await HQ.confirmAct({
      title: 'Bật sao lưu lên GitHub',
      text: 'Tạo repo PRIVATE (nếu chưa có), dựng git riêng company/.backup.git rồi đẩy bản sao lưu đầu tiên. ' +
        'Chỉ sao lưu file của công ty (company/, lab*/scout/, CLAUDE.md, handoff/, qa/*.md, bug/tính năng, mkt/); ' +
        'bỏ video, evidence, file > 5 MB và mọi file chứa giá trị bí mật. Repo public sẽ bị từ chối.',
      ok: 'Bật sao lưu',
      fields: [{ name: 'repo', label: 'Repo GitHub (owner/tên)', type: 'text', required: true, maxlength: 140,
        value: (info && (info.repo || info.default_repo)) || '', placeholder: 'vd: chu-cong-ty/izi-company1-data' }],
      body: (v) => {
        if (!/^[A-Za-z0-9][A-Za-z0-9-]{0,38}\/[A-Za-z0-9._-]{1,100}$/.test(v.repo)) throw new Error('Repo phải dạng owner/tên');
        return { action: 'backup', op: 'init', repo: v.repo };
      },
      okMsg: 'Đã bật sao lưu',
    });
    if (res) setTimeout(() => load(true), 1500);
  }

  async function runNow() {
    const res = await HQ.confirmAct({
      title: 'Sao lưu ngay?',
      text: 'Chụp lại dữ liệu công ty và đẩy lên ' + ((info && info.repo) || 'repo sao lưu') + '. Chạy nền, xong sau vài giây tới vài phút.',
      ok: 'Sao lưu ngay',
      body: () => ({ action: 'backup', op: 'run' }),
      okMsg: 'Đang sao lưu nền',
    });
    if (res) { setTimeout(() => load(true), 2000); setTimeout(() => load(true), 15000); }
  }

  /* vẽ lại chỉ khi dữ liệu đổi (hoặc mỗi phút cho dòng "… trước") — không mất focus nút mỗi lần có state */
  function draw() {
    HQ.patch(body, { info, e: err ? (err.status || 0) : null, m: Math.floor(HQ.nowS() / 60) }, renderBody);
  }
  function renderBody() {
    if (err && !info) {
      return h('p', { class: 'empty', text: 'Không đọc được trạng thái sao lưu (' + (err.status ? 'HTTP ' + err.status : 'mất kết nối') + ').' });
    }
    if (!info) return h('p', { class: 'empty', text: 'Đang tải…' });
    const L = info.last || null;
    const failed = L && L.rc != null && L.rc !== 0;
    const head = h('div', { style: 'display:flex;flex-wrap:wrap;align-items:center;gap:8px 12px' },
      info.enabled ? HQ.pill(failed ? 't-human' : 't-run', failed ? 'Bật · lần cuối lỗi' : 'Đang bật', !!info.busy)
        : HQ.pill('t-idle', 'Đang tắt'),
      info.busy ? h('span', { class: 'lbl', text: 'đang sao lưu…' }) : null,
      info.url ? h('a', { href: info.url, target: '_blank', rel: 'noopener noreferrer', text: info.repo + ' ↗' }) : null);
    const rows = [];
    if (L) {
      rows.push(['Lần cuối', ago(L.ts) || '–']);
      rows.push(['Số file đổi', L.files != null ? String(L.files) : '–']);
      rows.push(['Commit', L.commit || '–']);
      rows.push(['Đã đẩy lên GitHub', L.pushed ? 'có' : 'chưa — lần sau đẩy lại']);
    } else if (info.enabled) {
      rows.push(['Lần cuối', 'chưa sao lưu lần nào']);
    }
    const kv = rows.length ? h('dl', { class: 'kv' }, rows.map(([k, v]) => [h('dt', { text: k }), h('dd', { text: v })])) : null;
    const warn = failed ? h('div', { class: 'band amber', role: 'status' },
      HQ.icon(HQ.IC.warn, 18, 'var(--amber)'),
      h('strong', { text: L.pushed ? 'Lần sao lưu cuối bị lỗi.' : 'Lần sao lưu cuối chưa đẩy được lên GitHub.' }),
      h('span', { class: 'sub', text: 'Xem company/runs/backup.log hoặc chạy: company.sh backup status' })) : null;
    const off = !info.enabled ? h('p', { class: 'lbl', text: 'Mất máy là mất dữ liệu công ty (ý tưởng, bug, bài marketing, nhật ký). ' +
      'Bật để mỗi ngày đẩy một bản lên repo GitHub private' + (info.default_repo ? ' (mặc định ' + info.default_repo + ')' : '') + '.' }) : null;
    const btns = h('div', { style: 'display:flex;flex-wrap:wrap;gap:8px' },
      info.enabled
        ? h('button', { class: 'btn primary', type: 'button', disabled: !!info.busy, onclick: runNow }, 'Sao lưu ngay')
        : h('button', { class: 'btn primary', type: 'button', onclick: enable }, 'Bật sao lưu'),
      info.enabled ? h('button', { class: 'btn outline', type: 'button', onclick: () => load(true) }, 'Làm mới') : null);
    return [head, off, kv, warn, btns];
  }

  HQ.panel('settings', {
    id: 'backup', order: 90,
    render() {
      load(false);
      draw();
      return sec.el;
    },
  });
})();

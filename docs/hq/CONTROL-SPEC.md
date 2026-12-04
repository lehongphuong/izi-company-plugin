# Trụ sở điều khiển (HQ Control) — đặc tả

Phiên bản đích: izi-company **0.4.0** (sau HR 0.3.0). Nhánh: `claude/hq-control` (nền: `claude/hr-staff` sau khi HR xong).
Đặc tả gốc của Trụ sở: [SPEC.md](SPEC.md) (0.1.5–0.1.6). Tài liệu này **thêm** vào, không thay; chỗ nào không nói thì giữ như SPEC.md.

Mục tiêu: anh **xem và điều khiển hết** công ty từ một trang — không chỉ trả lời mục CEO hỏi mà chủ động ra lệnh: chạy tìm ý tưởng theo track, duyệt/loại/hồi sinh từng thẻ, can thiệp team marketing (duyệt bài, đổi giai đoạn), team dev (test–fix, phát hành, bug), sửa cấu hình, xem lịch sử và xu hướng, sao lưu dữ liệu.

Anh đã chọn (2026-12-05): một người dùng (chỉ anh, không phân quyền) · dữ liệu giữ ở file trên máy + chỉ mục SQLite dẫn xuất · sao lưu lên **repo GitHub private mới**.

---

## 0. Brainstorm — đã cân nhắc gì, chọn gì

| Ý | Quyết định | Vì sao |
|---|---|---|
| Đưa ý tưởng/marketing/bug lên database làm nguồn gốc | **Không.** File Markdown vẫn là nguồn gốc | ~25 agent của 4 plugin đọc/ghi thẳng `IDEAS.md`, `POSTS.md`, `BUGS.md` bằng Read/Edit; chuyển DB = viết lại hết, tốn token hơn. md diff được, git được. `evidence/` hàng trăm MB không hợp DB |
| Chỉ mục SQLite | **Có, dẫn xuất**: `company/.jobs/hq-index.sqlite`, chỉ lưu **ảnh chụp số liệu mỗi ngày** để vẽ xu hướng | md chỉ giữ hiện tại; xoá file DB là mất lịch sử biểu đồ nhưng không mất dữ liệu công ty |
| Tìm/lọc thẻ ý tưởng bằng SQLite | **Không**, lọc trong bộ nhớ | 160 thẻ, vài trăm bug/bài — đọc file + cache theo mtime đủ nhanh |
| Cloud DB / Firebase | **Không** (anh là người dùng duy nhất) | Xem từ xa đã có Cloudflare Tunnel; Mac tắt thì team cũng tắt |
| Sao lưu | `git` riêng (`company/.backup.git`) đẩy lên repo private `<GITHUB_OWNER>/izi-<workspace>-data` mỗi ngày | Mất máy không mất dữ liệu; không đụng git của app |
| Nút bấm sửa file thẳng | **Không.** Như cũ: mọi nút → `company.sh <lệnh>` | Một nguồn luật; skill `/company` dùng chung |
| Một `hq.html` 1.700 dòng, một `hq.py`, một `company.sh` | **Tách theo mảng**: `hq_<mảng>.py`, `cs-<mảng>.sh`, `hq-ui/<mảng>.js` | Nhiều subagent làm song song không đụng file nhau; về sau thêm tab không phải sửa lõi |
| Duyệt ý tưởng ở tab Ý tưởng có cần qua G1 | **Bấm duyệt = anh trả lời G1.** Có mục G1 đang mở nhắc thẻ đó → ghi vào mục đó (`answer`); không có → ghi DECISIONS rồi mở `<lab>.spec` | Anh chính là người duyệt G1 |
| Sửa `IDEAS.md`/`BUGS.md` khi team đang chạy | **Từ chối** (mã 3) với thẻ của lab đang chạy; bug: chỉ gửi lời nhắn, không sửa bảng | Tránh hai bên ghi đè nhau |
| Hồi sinh thẻ KILL/PARK | Đổi trạng thái `scored` + ghi lời dặn `ORDERS.md` cho lab đó (CEO thêm vào prompt vòng scout kế) | izi-scout không có lệnh "kiểm chứng lại một thẻ"; dùng cơ chế ORDERS đã có |
| Duyệt bài marketing khi mkt đang chạy | `msg <việc> inject` lời nhắn mang lệnh duyệt; không chạy → mở `<app>.mkt` với `/izi-marketing:mkt approve …` | mkt là chủ `POSTS.md` |
| Kiểm trạng thái store | Việc nhẹ mới loại `store` (`<app>.store`): prompt thường (không skill) bảo Claude đọc `qa/STORE.md`, gọi API ASC/Play chỉ đọc, ghi mục `## Trạng thái store` | Không phải build, không chiếm chỗ `MAX_BUILDS` |
| Sửa CONFIG từ web | Danh sách khoá cho phép + kiểu + miền giá trị; bí mật, đường dẫn, mã, `HQ_*`, `CHROME_*` **không** sửa được | Tránh tự khoá mình ngoài Trụ sở |
| Hành động từ xa (hq.izisoft.io) | Như máy: mọi hành động nặng có hộp xác nhận, log kèm email; giới hạn 30 POST/phút | Một chủ, đã có Access |
| Phân quyền theo vai | **Không làm** | Anh chọn một người dùng |
| Biểu đồ | SVG tự vẽ trong `core.js` (sparkline, cột nhỏ), không thư viện | Trang không build, chạy offline |

---

## 1. Kiến trúc sau khi tách

```
hq.html  (vỏ: <head>, thanh tab, <!--HQ_UI--> → hq.py chèn <link>/<script> cho file có trong hq-ui/)
hq-ui/   app.css · core.js · home.js · ideas.js · dev.js · mkt.js · staff.js · history.js · settings.js · backup.js · trends.js
hq.py    lõi: bảo vệ, /api/state, feed, inbox, file, action, tunnel/remote — + Registry nạp hq_<mảng>.py
hq_ideas.py · hq_dev.py · hq_mkt.py · hq_staff.py · hq_settings.py · hq_index.py      (mỗi file một mảng)
company.sh   lõi + `. cs-*.sh` + lệnh lạ → hàm ext_<lệnh>; cuối tick gọi mọi hàm ontick_*
cs-ideas.sh · cs-dev.sh · cs-mkt.sh · cs-config.sh · cs-backup.sh
```

`company.sh init` (và `/company-setup check`) chép thêm `hq_*.py` (trừ `hq_mock.py`), `cs-*.sh`, thư mục `hq-ui/` vào `company/bin/` (qua file tạm rồi `mv`, như hiện tại). Thiếu file mảng nào thì mảng đó không có — lõi vẫn chạy.

---

## 2. Lõi (task T0 — làm trước, một mình)

### 2.1 `company.sh`

1. **Nạp mảng**: ngay trước khối `case` điều phối lệnh: `for f in "$SELF_DIR"/cs-*.sh; do [ -f "$f" ] && . "$f"; done` (`SELF_DIR` = thư mục thật của script). File mảng chỉ định nghĩa hàm, không chạy gì khi nạp.
2. **Lệnh lạ**: nhánh `*)` của `case` → nếu `type "ext_${cmd//-/_}" >/dev/null 2>&1` thì gọi `ext_<lệnh> "$@"`, không thì usage như cũ. Usage in thêm dòng `mảng: <danh sách ext_ đang có>`.
3. **Móc tick**: cuối `cmd_tick` (cả khi "không có gì đổi", sau khi ghi `.tick-seen`, trước khi thoát; lỗi của móc không làm tick lỗi): với mỗi hàm tên `ontick_*` (`compgen -A function ontick_`) → gọi trong subshell, đầu ra nối vào log cron.
4. **Loại việc mới `store`** (nhẹ, thư mục state = `qa/`): thêm vào `JOB_KINDS` của company.sh và `JOB_RE` của hq.py.
5. **Hàm dùng chung cho mảng** (đặt trong lõi, mảng gọi, không định nghĩa lại):
   - `decision <ai> <app> <việc> <lý do>` → thêm một dòng bảng `| YYYY-MM-DD | <ai> | <app> | <việc ≤160, `|`→`/`> | <lý do> |` vào `DECISIONS.md`.
   - `order_add <việc> <lời nhắn>` → khối `### O-<n> [MỞ] <việc> — YYYY-MM-DD HH:MM` như `msg next` (tách từ `cmd_msg`, `cmd_msg` gọi lại nó); in `O-<n>`.
   - `state_log <dòng>` → thêm `- MM-DD HH:MM <dòng>` vào cuối `## Nhật ký` của `company/STATE.md`.
   - `md_cell_set <file> <ID> <tên cột> <giá trị>` → sửa đúng một ô của bảng md theo hàng tiêu đề (python3 nhỏ, tmp + `mv`); mã 1 không có ID/cột.
   - `md_cell_get <file> <ID> <tên cột>` → in ô (đã bỏ khoảng trắng).
   - `job_busy <việc…>` → mã 0 nếu một trong các việc đang chạy (dùng `job_alive`).
   - `lab_of_track <track|lab>` → in tên thư mục lab (mục 3.3), mã 1 không có.
   - `app_dir <slug>` → in thư mục app từ PORTFOLIO, mã 1 không có.
6. Lệnh `run` khi STATE `PAUSED`: giữ như cũ (anh chủ động thì được chạy); mảng in thêm dòng `(công ty đang tạm dừng — việc này vẫn chạy vì anh mở)`.

### 2.2 `hq.py`

1. **Registry** (lớp `Registry`, truyền vào `register(reg)` của từng mảng):
   ```python
   reg.get(path, fn)            # GET khớp đúng đường dẫn; fn(hq, q, path) -> (code, obj)  (obj thành JSON, đã che bí mật)
   reg.get_prefix(prefix, fn)   # GET bắt đầu bằng prefix
   reg.raw_prefix(prefix, fn)   # GET trả file: fn(hq, q, path, headers) -> (code, bytes|path, ctype, extra_headers)
   reg.action(name, validate, heavy=False)   # validate(body) -> (args cho company.sh, tóm tắt); ném ValueError → 400
   reg.summary(fn)              # fn(hq, now) -> dict, gộp vào state["summary"][<tên mảng>]
   reg.tab(id, title, order)    # khai báo tab để /api/state trả "tabs"
   ```
   Nạp theo danh sách cố định `EXT = ["hq_ideas","hq_dev","hq_mkt","hq_staff","hq_settings","hq_index"]` từ thư mục của `hq.py` (`sys.path.insert(0, HERE)`, vì `python3 -I` không thêm). Thiếu file → bỏ qua. Lỗi khi nạp/`register` → ghi stderr, thêm vào `state["ext_errors"]` (`[{"ext":…, "error": "<loại lỗi>"}]`), các mảng khác chạy tiếp. Lỗi trong handler → 500 như cũ.
   Thứ tự GET: route lõi → `get` → `get_prefix` (prefix dài trước) → `raw_prefix` → 404. Action: bảng lõi (SPEC §3.8) trước, rồi `reg.action`. `heavy=True` → `hq-actions.log` thêm ` nặng`.
2. **Tiện ích cho mảng** (phương thức của `HQ`, mảng chỉ dùng những cái này + stdlib):
   - `hq.md_table(path, cache=True)` → `{"header": [...], "rows": [dict theo tên cột]}`; bảng md **đầu tiên** trong file (hoặc `md_tables(path)` → mọi bảng kèm tiêu đề `##` gần nhất). Cache theo `(path, mtime, size)`.
   - `hq.status_word(cell)` → từ đầu tiên viết thường (`merged (758fc9e)` → `merged`). **Sửa luôn `count_col`** dùng nó (lỗi 0/0/0 tính năng của geomsu-jlpt).
   - `hq.md_sections(text)` → `[(tiêu đề, thân)]` theo `## `.
   - `hq.read_masked(path, limit)` · `hq.masker` · `hq.run_cs(args)` · `hq.log_action` · `hq.invalidate()` · `hq.cfg(key)` · `hq.labs()` · `hq.apps()` · `hq.job_info(name, now, maxh)` · `hq.team_state(path)` (đã có).
   - `hq.safe_path(base, rel, exts)` → đường dẫn tuyệt đối nếu `realpath` nằm trong `realpath(base)`, đuôi trong `exts`, không có thành phần bắt đầu bằng `.`; không thì `None`.
   - `hq.send_file` dùng cho `raw_prefix`: hỗ trợ `Range: bytes=a-b` một khoảng (206, `Content-Range`, `Accept-Ranges: bytes`) để video phát được trên Safari/iOS; `Cache-Control: private, max-age=300`; tối đa 200 MB.
   - `hq.now()`.
3. **Tài nguyên trang**: `GET /ui/<tên>` với tên khớp `^[a-z0-9-]+\.(js|css)$` → file trong `hq-ui/` (`Cache-Control: no-store`), không có → 404. `GET /` thay `<!--HQ_UI-->` bằng `<link rel="stylesheet" href="/ui/app.css">` + `<script src="/ui/<f>"></script>` cho từng file có thật theo thứ tự `core, home, ideas, dev, mkt, staff, history, settings, backup, trends` (+ mọi `*.js` khác xếp theo tên, sau cùng).
4. **`/api/state`** thêm: `"summary": {<mảng>: {...}}`, `"tabs": [{"id","title","order"}]`, `"ext_errors": []`, `"version": "0.4.0"`.
5. **Giới hạn POST**: 30 lần/phút mỗi nguồn (máy/email từ xa) → 429 `"bấm nhanh quá — đợi một phút"`.
6. Không đổi hợp đồng cũ (mọi test cũ phải qua).

### 2.3 Trang — `hq.html` + `hq-ui/core.js`, `home.js`, `app.css`

- `hq.html` còn: `<head>` (meta token, meta remote, font), khung `#app` (thanh trên + **thanh tab** + `<main id="view">` + toast + dialog), `<!--HQ_UI-->`. CSS hiện có chuyển sang `app.css` nguyên vẹn; JS chia: hạ tầng chung → `core.js`, màn Trụ sở/Chi tiết việc/Chi tiết mục chờ/Báo cáo/khối Nhân sự HR → `home.js`.
- **`core.js`** công khai `window.HQ`:
  - đã có, chỉ chuyển chỗ: `h, icon, md, inline, cut, dur, fmtK, hhmm, whenS, pill, toast, ask, act, getJSON, busyBtn, section, panel, keyed, patch`.
  - `HQ.state` (state mới nhất), `HQ.on('state', fn)` / `HQ.off`.
  - `HQ.tab({id, title, order, href, match: RegExp, badge: (state)=>số|null, view: (params)=>({el, update(state), destroy()})})`. Thanh tab vẽ theo `order`; tab không có trong `state.tabs` (mảng chưa nạp ở server) thì ẩn — trừ `home`. Badge vàng khi > 0.
  - `HQ.panel(tabId, {id, order, render: (state, ctx)=>Element|null})` — chèn khối vào cuối một tab khác (vd backup vào Cài đặt, xu hướng vào Tổng quan). Tab gọi `HQ.panels(tabId, state, ctx)` để lấy danh sách phần tử.
  - `HQ.spark(values, {w=120,h=28, color, label})` → `<svg>` đường + chấm cuối, `aria-label`; `HQ.bars(pairs, {w,h})` → cột nhỏ có nhãn.
  - `HQ.table({cols:[{key,title,w,cls,render}], rows, empty, onRow, sortKey})` → bảng có tiêu đề bấm để sắp; dưới 640px thành danh sách thẻ (mỗi hàng một thẻ, cột chính đậm).
  - `HQ.drawer({title, body, actions})` → khung trượt bên phải (toàn màn khi < 640px), Esc đóng, giữ focus; `HQ.closeDrawer()`.
  - `HQ.filters({chips:[{key, label, options:[{v,label,n}]}], search:{placeholder}}, value, onChange)` → thanh lọc; giữ lựa chọn trong `localStorage` (try/catch) theo tab.
  - `HQ.confirmAct({title, text, danger, fields:[{name,label,type:'text|textarea|checkbox',required}], body:(values)=>actionBody})` → hộp xác nhận có ô nhập, gửi `act`, toast kết quả. Mọi hành động **nặng** của các tab dùng hàm này.
  - Router: route của tab (`#/ideas…`, `#/dev…`) gọi `view(params)` với `params` là phần sau `#/<id>/` tách `/` và decodeURIComponent.
- **Thanh tab**: Tổng quan (`#/`) · Ý tưởng (`#/ideas`) · Dev (`#/dev`) · Marketing (`#/mkt`) · Nhân sự (`#/staff`) · Nhật ký (`#/history`) · Cài đặt (`#/settings`). Rộng < 640px: thanh tab cuộn ngang, không xuống dòng. Màn chi tiết việc/mục chờ/báo cáo vẫn thuộc Tổng quan.
- **Tổng quan** thêm hàng ô số (từ `state.summary`): `Ý tưởng đáng xem` (KEEP/validated chưa duyệt) · `Bug mở` (urgent+high / tổng) · `Bài chờ duyệt` · `Việc đang chạy`; bấm ô → tab tương ứng. Ô thiếu dữ liệu (mảng chưa có) thì ẩn.

### 2.4 Server giả `tests/hq_mock.py`

- `/ui/*` như hq.py; `/` chèn script như hq.py.
- `GET /api/<đường dẫn>` chưa có xử lý riêng → file `fixtures/hq_api/<đường dẫn bỏ "/api/", "/"→"__">.json` (vd `/api/idea/lab-ads/IDEA-007` → `idea__lab-ads__IDEA-007.json`); không có → 404. Raw (`/api/*/media`) → `fixtures/hq_api/media/<tên file>` nếu có.
- `POST /api/action` hành động không biết → `{"ok":true,"rc":0,"output":"(mock) <action> <tham số>"}`.
- `state.json` thêm `summary`, `tabs` đủ mọi tab.

### 2.5 Test lõi

- `tests/company.test.sh`: lệnh lạ không có `ext_` → usage, mã 1; có file `cs-zz.sh` giả định nghĩa `ext_zz` và `ontick_zz` → gọi được, tick gọi móc; `md_cell_set` sửa đúng ô (bảng có ô `merged (abc)`), `order_add` tăng số; `decision` thoát `|`; `init` chép `hq_*.py`, `cs-*.sh`, `hq-ui/`.
- `tests/hq.test.py`: mảng giả `hq_zz.py` (đặt tạm trong thư mục tạm + `IZI_HQ_EXT_DIR` cho test) có `get`, `action`, `summary` → hoạt động; mảng lỗi khi nạp → `ext_errors`, server vẫn trả state; `/ui/core.js` 200, `/ui/../hq.py` 404; `count_col` đếm `merged (abc)`; 429 khi quá 30 POST/phút; Range trả 206.
- `tests/run-all.sh`: chạy mọi `tests/*.test.sh` và `tests/*.test.py`, in tổng.

---

## 3. Tab Ý tưởng (T1)

### 3.1 Dữ liệu (`hq_ideas.py`)

- Mọi lab (`hq.labs()`): `<lab>/scout/IDEAS.md` (bảng theo tên cột `ID, Tên, Track, Ngách, Điểm, Verdict, Trạng thái, Vòng`; thiếu cột nào thì `null`), `<lab>/scout/STATE.md`, `<lab>/scout/CONFIG.md`.
- `ref` = `<lab>:<ID>`.

`GET /api/ideas?lab=&track=&verdict=&status=&round=&q=&sort=score|-score|id|round&limit=200&offset=0`
```json
{ "total": 162, "items": [ { "ref":"lab-ads:IDEA-007","lab":"lab-ads","id":"IDEA-007","name":"Sade İmsakiye 2027","track":"ads",
     "niche":"…","score":60,"verdict":"PARK","status":"parked","round":"2026-W49b","has_card":true,"has_validation":true,"has_handoff":false,
     "in_inbox":"G1-003" } ],
  "facets": { "lab":{"lab":72,"lab-ads":52}, "track":{…}, "verdict":{…}, "status":{…}, "round":{…} },
  "labs": [ { "name":"lab-ads","track":"ads","tracks":["ads"],"status":"NEED_HUMAN","step":"5 chờ duyệt","reason":"…",
              "last_round":"2026-W49j","rounds":11,"counts":{"killed":51,"parked":1,"scored":0,"validated":0,"approved":0,"handed-off":0},
              "job": {"name":"lab-ads.scout","status":"EXITED","exit":0,"end":1796228140} ,
              "config": {"NGÁCH ƯU TIÊN":"…","LOẠI THÊM":"…"} } ],
  "tracks_enabled": ["sub","ads"] }
```
- `q` tìm không phân biệt hoa thường, bỏ dấu tiếng Việt, trong tên + ngách + ID. Mặc định sắp `-score`. `facets` tính trên tập **sau** lọc trừ chính chiều đó.
- `in_inbox` = mã mục `[MỞ]` trong INBOX nhắc thẻ này (dùng `resolve_refs` có sẵn).
- `tracks_enabled` = `TRACK` của company CONFIG.

`GET /api/idea/<lab>/<IDEA-xxx>` (lab khớp `^lab(-[a-z0-9-]+)?$`, ID `^IDEA-\d+$`; không có → 404)
```json
{ "item": { …như hàng trên… },
  "card": { "path":"lab-ads/scout/ideas/IDEA-007-sade.md", "meta":"Track: ads · Nền tảng: … · Trạng thái: parked",
            "sections": [ {"title":"Một câu","md":"…"}, {"title":"Chấm điểm (critic ghi)","md":"…"}, … ] },
  "score_parts": [ {"name":"Nhu cầu","score":14,"max":20} ],
  "pains": [ {"id":"P-014","title":"…","md":"<khối P-014 của PAINS.md, ≤3000 ký tự>"} ],
  "signals": [ {"id":"S-031","line":"<dòng của SIGNALS.md>"} ],
  "validation": { "path":"…/VALIDATION.md","verdict":"CẦN TEST TRẢ PHÍ","md":"<toàn văn ≤20000>" } | null,
  "handoff": [ {"name":"REQUIREMENTS.md","path":"…"}, {"name":"MARKETING_BRIEF.md","path":"…"}, {"name":"REVIEW.md","path":"…"} ],
  "history": [ {"date":"2026-12-02","who":"anh","what":"…"} ],
  "actions": { "approve":true, "park":true, "kill":true, "revive":false, "busy": null | "lab-ads.scout đang chạy" } }
```
- `score_parts`: các dòng trong mục `Chấm điểm` khớp `^[-*]?\s*(.+?)\s*[:·]\s*(\d+)\s*/\s*(\d+)`.
- `pains`/`signals`: mọi `P-\d+`/`S-\d+` nhắc trong thẻ → khối `### P-xxx …` trong `PAINS.md` / dòng chứa `S-xxx` trong `SIGNALS.md`.
- `history`: dòng DECISIONS + Nhật ký của thẻ nhắc ID.
- `actions`: `approve` khi trạng thái ∉ {approved, handed-off, building, live, scaled, iterating}; `revive` khi ∈ {parked, killed}; `park`/`kill` khi ∈ {draft, scored, validated, parked(chỉ kill)}; `busy` khi `<lab>.scout`/`<lab>.spec` đang chạy (khi đó mọi nút trừ approve bị tắt; approve vẫn được — nếu spec đang chạy thì thành lời dặn).
- `GET /api/idea-file?path=<đường dẫn tương đối>` → `{"path","md"}` cho file trong `<lab>/scout/{ideas,handoff,reviews}/` đuôi `.md` (`safe_path`), ≤200 KB, đã che.
- `summary`: `{"worth": <số thẻ KEEP-verdict hoặc validated chưa approved>, "total": n, "running": ["lab.scout"]}`.

### 3.2 Hành động (`reg.action`)

| action | tham số | lệnh | nặng |
|---|---|---|---|
| `scout` | `target` (track `sub|ads|vn` hoặc tên lab), `quick` bool, `auto` bool, `niche` ≤200 | `scout <target> [quick] [auto] [-- <niche>]` | có |
| `idea` | `op` ∈ approve/park/kill/revive, `ref` `^lab(-[a-z0-9-]+)?:IDEA-\d+$`, `note` ≤500, `force` bool, `exclude_niche` bool | `idea <op> <ref> [--force] [--exclude-niche] [-- <note>]` | approve: có |

### 3.3 CLI (`cs-ideas.sh`)

`lab_of_track` (lõi): tham số là tên thư mục lab có `scout/` → nó. Là track `t` → `lab-<t>` nếu có; không thì lab đầu tiên mà `scout/CONFIG.md` có `TRACK` chứa `t`; không thì `lab` nếu tồn tại và CONFIG công ty có `t` trong TRACK; không thì mã 1 `không có lab cho track <t> — tạo lab-<t>/ bằng /company-setup check`.

**`scout <track|lab> [quick] [auto] [-- <ngách>]`**
1. Lab = `lab_of_track`. Track của vòng = tham số nếu là track, không thì `TRACK` của lab.
2. `<lab>.scout` hoặc `<lab>.spec` đang chạy → `ĐANG CHẠY: <việc> — đợi vòng này xong`, mã 3.
3. `<lab>/scout/STATE.md` `NEED_HUMAN` và `BƯỚC: 5` → `LAB ĐANG CHỜ ANH CHỌN Ý TƯỞNG — duyệt hoặc loại thẻ ở tab Ý tưởng trước`, mã 4.
4. Track không nằm trong `TRACK` công ty → vẫn chạy, in thêm `(track <t> đang tắt trong CONFIG — chỉ chạy vòng này)`.
5. Prompt: `/izi-scout:scout <track> [quick] [auto] ["<ngách>"]` (ngách bỏ `"` và ký tự điều khiển). Gọi `cmd_run <lab>.scout <lab> "<prompt>"` và in lại dòng của nó (`ĐÃ MỞ…`/`HẾT CHỖ…`), trả đúng mã.
6. Mở được → `decision anh <lab> "chạy scout <track> <cờ> <ngách>" "qua Trụ sở"`, `state_log "anh mở <lab>.scout (<track> …) qua Trụ sở"`.

**`idea approve <ref> [--force] [-- <ghi chú>]`**
1. Tìm hàng trong IDEAS; không có → mã 1. Trạng thái đã approved/handed-off/… → `ĐÃ DUYỆT RỒI (<trạng thái>)`, mã 0.
2. Trạng thái `killed` mà không `--force` → `THẺ ĐÃ BỊ LOẠI — bấm lại với "vẫn duyệt"`, mã 2.
3. Có mục G1 `[MỞ]` trong INBOX nhắc `<ID>` (với lab khớp hoặc không tiền tố) → `answer <G1> "<lab>:<ID> (anh duyệt ở tab Ý tưởng)<: ghi chú>"` rồi `kick`; in hai dòng đó; mã của `answer`.
4. Không có G1: `<lab>.spec` đang chạy → `order_add <lab>.spec "anh duyệt <ref> — bàn giao sau khi xong thẻ đang làm"`, in `ĐÃ GHI LỜI DẶN O-<n>: <ref> sẽ bàn giao ở lượt sau`, mã 0.
   `<lab>.scout` đang chạy → mã 3 như trên.
   Còn lại: `md_cell_set IDEAS <ID> "Trạng thái" approved`, thêm `- YYYY-MM-DD anh (Trụ sở): duyệt<: ghi chú>` vào `## Nhật ký` của thẻ (tạo mục nếu thiếu), prompt = STATE lab ở `BƯỚC: 5` → `/izi-scout:scout <ID>`; không → `/izi-scout:scout-spec <ID>`; `cmd_run <lab>.spec <lab> "<prompt>"`; `decision anh <lab> "G1 duyệt <ref> (trực tiếp)" "qua Trụ sở<: ghi chú>"`; `state_log`.
5. Mọi nhánh ghi DECISIONS đúng một lần.

**`idea park|kill <ref> [--exclude-niche] -- <lý do>`** (lý do bắt buộc với kill, tuỳ chọn với park)
- Lab đang chạy scout/spec → mã 3. Trạng thái không cho phép (3.1 `actions`) → mã 2.
- `md_cell_set` Trạng thái → `parked`/`killed`; Verdict giữ nguyên; Nhật ký thẻ `- YYYY-MM-DD anh (Trụ sở): → <trạng thái>: <lý do>`.
- `--exclude-niche` → nối `<Ngách của thẻ>` vào dòng `LOẠI THÊM:` của `<lab>/scout/CONFIG.md` (phân cách `; `, không trùng).
- Thẻ đang được nhắc trong G1 `[MỞ]` → **không** tự đóng G1; in thêm `(G1-xxx vẫn mở — trả lời ở Tổng quan nếu muốn bỏ cả mục)`.
- `decision`, in `ĐÃ ĐỔI: <ref> → <trạng thái>`.

**`idea revive <ref> [-- <ghi chú>]`**: chỉ từ parked/killed; lab đang chạy → mã 3. Trạng thái → `scored`, Nhật ký thẻ, `order_add <lab>.scout "anh hồi sinh <ref>: cho validator kiểm chứng lại thẻ này ở vòng kế<: ghi chú>"`, `decision`. In `ĐÃ HỒI SINH: <ref> · lời dặn O-<n> cho vòng scout kế`.

Tích hợp CEO (T7): `skills/company/SKILL.md` Bước 2 đọc ORDERS `[MỞ]` cho `<lab>.scout` → thêm vào prompt lần `run` kế: `/izi-scout:scout <track> "kiểm chứng lại <ID>: <ghi chú>"`, đổi `[XONG]`.

### 3.4 Trang (`hq-ui/ideas.js`)

`#/ideas` — `#/ideas/<lab>/<ID>` mở khung chi tiết.
1. **Dải lab**: mỗi lab một thẻ: tên, track, nhãn trạng thái (`ĐANG CHẠY` xanh nếu job chạy / `CHỜ ANH` vàng nếu NEED_HUMAN / xám), bước, vòng gần nhất + số vòng, thanh tỉ lệ killed/parked/còn sống, `NGÁCH ƯU TIÊN`/`LOẠI THÊM` rút gọn, nút **Chạy tìm ý tưởng** (điền sẵn lab đó). Nút lớn **Chạy tìm ý tưởng** trên cùng.
2. **Hộp chạy scout** (`confirmAct`): chọn track (radio sub/ads/vn; track đang tắt có chú thích "đang tắt trong CONFIG"), dòng "→ chạy ở lab `<lab>`", ô `Vòng nhanh (bỏ kiểm chứng)` và `Tự chọn ý tưởng tốt nhất (auto)`, ô ngách (tuỳ chọn, ví dụ placeholder "vd: app chấm công cho tiệm nail ở Mỹ"). Kết quả mã 3/4 → toast vàng kèm câu của CLI.
3. **Thanh lọc**: lab, track, verdict (KEEP/PARK/KILL), trạng thái, vòng, ô tìm; số đếm cạnh từng lựa chọn (facets); mặc định ẩn `killed` (chip "Hiện thẻ đã loại (N)").
4. **Danh sách**: `HQ.table` cột ID · Tên (+ ngách nhỏ dưới) · Track · Điểm (thanh 0–100, màu theo ngưỡng 70/50) · Verdict (pill) · Trạng thái · Vòng · cờ (📥 đang trong G1, ✔ có kiểm chứng). Bấm hàng → khung chi tiết.
5. **Khung chi tiết** (`drawer`): tên, ref, pill; **Một câu**; điểm từng phần (`HQ.bars`); khối đỏ nhạt "Lý do mạnh nhất để KHÔNG làm"; kết luận kiểm chứng có màu như SPEC §4.5; các mục thẻ gập/mở (md); nỗi đau kèm trích dẫn; tín hiệu; file bàn giao (mở bằng `/api/idea-file`); lịch sử. Nút: **Duyệt (đi tiếp spec → build)** (vàng, xác nhận, ô ghi chú; thẻ killed → hộp hai bước "Thẻ đã bị loại. Vẫn duyệt?") · **Gác lại** · **Loại** (bắt buộc lý do, ô "Loại cả ngách này cho các vòng sau") · **Hồi sinh**. Nút tắt kèm lý do khi `actions.busy`.
6. Badge tab = `summary.ideas.worth`.

### 3.5 Test

- `tests/ideas.test.sh` (dùng workspace + `claude` giả của company.test.sh — chép hàm dựng, không sửa company.test.sh): `scout ads` → `lab-ads.scout` với prompt đúng; `scout vn` khi vn tắt → chạy, có câu chú thích; track không có lab → mã 1; lab đang chạy → 3; lab chờ bước 5 → 4; `idea approve` có G1 mở → INBOX có `→ Trả lời:`; không G1 → IDEAS đổi `approved`, job `lab.spec` prompt `scout-spec`; killed không `--force` → 2; `park` ghi Nhật ký thẻ, `--exclude-niche` thêm LOẠI THÊM không trùng; `revive` → `scored` + ORDERS; mọi lệnh ghi DECISIONS đúng một dòng.
- `tests/hq_ideas.test.py`: lọc/facets/tìm bỏ dấu; chi tiết có sections, score_parts, pains, validation; đường dẫn thoát ra ngoài → 404; action `scout` sai target → 400; action hợp lệ gọi company.sh giả đúng đối số.
- Fixture: thêm thẻ/PAINS/SIGNALS vào `tests/fixtures/hq/workspace/lab*/` (chỉ thêm file hoặc thêm hàng, giữ hq.test.py cũ qua); `fixtures/hq_api/ideas.json`, `idea__lab-ads__IDEA-007.json`.

---

## 4. Tab Dev (T2)

### 4.1 Dữ liệu (`hq_dev.py`)

App = hàng PORTFOLIO có thư mục `<dir>/qa/`.

`GET /api/dev` → `{"apps":[ {
  "slug","name","stage","dir","release","next",
  "state": {"status","fields":{…},"reason","todo","last_log"},       // qa/STATE.md
  "features": {"rows":[{"id","pri","wave","comp","status","status_raw","title","assignee","depends"}], "by_status":{…}, "by_wave":{"B1":{"merged":7,"total":8}}},
  "bugs": {"rows":[{"id","pri","type","comp","status","title","assignee"}], "open": {"urgent":0,"high":1,"medium":2,"low":0}, "by_status":{…}},
  "blockers": [ {"id","text","open":true} ],          // qa/BLOCKERS.md: dòng `- `/hàng bảng, open = không chứa "đã xong|done|✅|resolved"
  "store": {"platforms":"…","lines":["≤40 dòng của mục '## Cập nhật …' cuối + '## Trạng thái store' nếu có"],"updated":"2026-12-05","status_guess":"WAITING_FOR_REVIEW|IN_REVIEW|READY_FOR_SALE|REJECTED|null"},
  "release_notes": {"path","head":"≤20 dòng"} | null,
  "handoff": [ {"name":"OPS.md","open":["asc.app vướng TAY …"]}, {"name":"INFRA.md","open":[…]} ],
  "final_report": "qa/FINAL_REPORT.md" | null,
  "jobs": [ {"name","status","exit","start","end"} ],     // việc của app (mọi loại)
  "mức_fix": "…", "env_mode": "…" } ] }`
- Pri chuẩn hoá: `P0|urgent`→urgent, `P1|high`→high, `P2|medium`→medium, `P3|low`→low. Bug mở = status ∉ {done, closed, wontfix, cannot_reproduce, duplicate}.
- `status_guess`: từ khoá cuối cùng xuất hiện trong `lines` thuộc tập trên.

`GET /api/dev/<slug>/bug/<BUG-\d+>` → `{"id","path","md","images":[{"name","url"}]}`; file `qa/bugs/<ID>*.md` (hoặc `<ID>.md`). Ảnh: mọi đường dẫn ảnh nhắc trong file (`![…](x)`, hoặc chữ kết thúc `.png|.jpg|.jpeg|.webp` nằm trong `qa/`) tồn tại → url `/api/dev/<slug>/media?path=<rel trong qa/>`.
`GET /api/dev/<slug>/feat/<FEAT-\d+>` → `{"id","path","md"}` từ `qa/features/<ID>*.md`.
`GET /api/dev/<slug>/file?name=<FINAL_REPORT|STORE|RELEASE_NOTES|BLOCKERS|OPS|INFRA|STORE_REVIEW>` → md.
`raw_prefix /api/dev/<slug>/media` → `safe_path(<dir>/qa, path, png/jpg/jpeg/webp/gif/mp4/webm/txt/log)`.
`summary`: `{"bugs_open": tổng, "bugs_hot": urgent+high, "apps":[{"slug","stage","features":"7/8","bugs_hot":n}]}`.

### 4.2 Hành động

| action | tham số | lệnh | nặng |
|---|---|---|---|
| `team` | `slug`, `op` ∈ test/release/feedback/storecheck, `level` ∈ ""/quick/all, `note` ≤1000 | `team <slug> <op> [quick|all] [-- <note>]` | có (trừ storecheck) |
| `devnote` | `slug`, `text` ≤2000, `bug` (tuỳ chọn `^BUG-\d+$`), `pri` (tuỳ chọn urgent/high/medium/low) | `team <slug> note [--bug BUG-x] [--pri p] -- <text>` | không |

### 4.3 CLI (`cs-dev.sh`)

`team <slug> <op> …`: `app_dir` không có → mã 1.
- `test` → `<slug>.qa`, prompt `/izi-team:team [quick|all] no-release`; có note → ghi `<dir>/handoff/CHANGE-YYYY-MM-DD-HHMM.md` (`# Yêu cầu của anh (Trụ sở)` + note) và thêm ` — đọc handoff/CHANGE-….md (yêu cầu của anh)` vào prompt. `<slug>.build|qa|release|feedback` đang chạy → `ĐANG CHẠY: <việc>`, mã 3.
- `release` → `<slug>.release`, `/izi-team:team quick` (+ note như trên). App chưa có `qa/FINAL_REPORT.md` → in cảnh báo `(chưa có FINAL_REPORT — vòng QA chưa xong)` nhưng vẫn chạy (anh bấm có xác nhận). Ghi `decision anh <slug> "phát hành (G4 trực tiếp)" "qua Trụ sở"`.
- `feedback` → `<slug>.feedback`, `/izi-team:team feedback`.
- `storecheck` → `<slug>.store` (loại nhẹ mới), prompt thường:
  `Chỉ KIỂM trạng thái store của app này, không build, không nộp, không sửa code. Đọc qa/STORE.md và CLAUDE.md (mục phát hành, team Apple) để biết bundle id, app id, file khoá API. Gọi App Store Connect API (chỉ GET: apps, appStoreVersions, reviewSubmissions, builds) và Google Play Developer API nếu có service account. Ghi kết quả vào mục "## Trạng thái store" ở CUỐI qa/STORE.md (thay mục cũ): ngày giờ, từng nền tảng: phiên bản, build, trạng thái, lý do từ chối nếu có. Không in hay ghi giá trị bí mật.`
- Mọi op: `decision anh <slug> "<op> [<level>]" "qua Trụ sở<: note ≤80>"`, in lại dòng của `cmd_run`, trả mã của nó.

`team <slug> note [--bug B] [--pri p] -- <text>`: văn bản gửi = `[BUG-x → <pri>] <text>`.
Việc chạy đầu tiên trong `<slug>.qa|build|release|feedback` → `cmd_msg <việc> inject "<văn bản>"`. Không có → `order_add <slug>.qa "<văn bản>"`. Không sửa BUGS.md. `decision`.

### 4.4 Trang (`hq-ui/dev.js`)

`#/dev` (app đầu) · `#/dev/<slug>` · `#/dev/<slug>/bug/<ID>` · `#/dev/<slug>/feat/<ID>`.
1. Chọn app (chip) khi > 1 app.
2. **Đầu trang app**: tên, giai đoạn (pill), `next`, `MỨC FIX`, `ENV_MODE`; ô số: Tính năng `merged/tổng` (thanh), Bug mở (urgent·high·medium·low màu), Store (`status_guess` pill), Việc đang chạy (link chi tiết việc). Nút: **Chạy test–fix** (hộp: mức quick/mặc định/all, ô yêu cầu thêm) · **Phát hành** (nguy hiểm, cảnh báo khi chưa FINAL_REPORT) · **Xử lý phản hồi người dùng** · **Kiểm trạng thái store** · **Văn phòng pixel** · **Nhắn dev**.
3. Tab con: **Tính năng** (nhóm theo đợt, mỗi đợt tiến độ, bảng ID/Ưu tiên/Thành phần/Trạng thái/Tên/Người làm) · **Bug** (lọc ưu tiên/trạng thái/loại/thành phần, mặc định chỉ bug mở; bấm → khung chi tiết: md + ảnh bằng chứng (thu nhỏ, bấm phóng to) + hộp "Nhắn dev về bug này" có chọn đổi ưu tiên) · **Store** (dòng STORE, release notes, OPS/INFRA còn vướng, STORE_REVIEW) · **Chặn** (BLOCKERS mở).
4. Badge tab = `summary.dev.bugs_hot`.

### 4.5 Test

`tests/dev.test.sh` (mọi op, mã 3 khi đang chạy, CHANGE file, note inject/ORDERS, `.store` là việc nhẹ không bị MAX_BUILDS chặn) · `tests/hq_dev.test.py` (bảng features `merged (hash)`, pri chuẩn hoá, bug mở, ảnh trong file bug có url, media đường dẫn thoát → 404, Range 206, status_guess) · fixture `tests/fixtures/hq/workspace/apps/demo/qa/{bugs,features,STORE.md,BLOCKERS.md,evidence/*.png}` (thêm file) · `fixtures/hq_api/dev.json`, `dev__demo__bug__BUG-001.json`.

---

## 5. Tab Marketing (T3)

### 5.1 Dữ liệu (`hq_mkt.py`)

App = hàng PORTFOLIO có `<dir>/mkt/STATE.md`.

`GET /api/mkt` → `{"apps":[ {
  "slug","name",
  "state": {"status","phase","market","review_mode","week","trip","wait","launch_date","budget","reason","todo","last_log"},   // GIAI ĐOẠN, THỊ TRƯỜNG, REVIEW_MODE, TUẦN, CHUYẾN, Chờ, NGÀY RA MẮT, NGÂN SÁCH
  "queue": [ {"text","ids":["V-002","A-001"]} ],          // dòng `- ` của mục `## Hàng đợi duyệt`
  "human": [ {"text"} ],                                   // mục `## Việc người thật`
  "posts": {"rows":[{"id","channel","format","topic","phase","week","status","at","link","utm","needs_human","needs_reason","has_file":true}], "by_status":{…}, "by_channel":{…}},
  "channels": [ {"name","role","lang","cadence","via","status","connected":false} ],   // bảng CHANNELS.md có cột Trạng thái
  "calendar": {"milestones":[{"date","what"}], "weeks":[{"title","rows":[…]}]},       // CALENDAR.md: bảng dưới `## Mốc`, mỗi `## Tuần …`
  "metrics": {"header":[…],"rows":[…],"by_week":[{"week","views","follows","clicks"}]},
  "weekly": {"path","head":"≤40 dòng"} | null,
  "feedback": {"rows":[…],"count":n},
  "blockers": [ {"text","open"} ],
  "community_queue": n,                                     // số mục trong community/QUEUE.md (dòng `### ` hoặc hàng bảng)
  "jobs": [ … ] } ] }`
- `needs_human` cột `yes (…)` → `needs_human: true`, `needs_reason` = phần trong ngoặc.
- `connected` = cột trạng thái chứa `connected|đã nối`.

`GET /api/mkt/<slug>/post/<ID>` (ID `^[A-Z]{1,3}-\d+$`) → `{"id","path","md","media":[{"name","url","kind":"image|video|text"}]}`: file `mkt/posts/<ID>.md` hoặc `mkt/videos/<ID>.md` hoặc `mkt/community/…` hàng có ID; media = file trong `mkt/videos/<ID>/` và ảnh nhắc trong md, đuôi png/jpg/jpeg/webp/mp4/webm/srt.
`raw_prefix /api/mkt/<slug>/media` → `safe_path(<dir>/mkt, …)`.
`GET /api/mkt/<slug>/file?name=<STRATEGY|CALENDAR|CHANNELS|METRICS|WEEKLY_REPORT|PRODUCT_FEEDBACK|BLOCKERS|QUEUE>` → md.
`summary`: `{"queue": tổng số ID chờ duyệt, "approved_unscheduled": n, "channels_connected": n, "apps":[…]}`.

### 5.2 Hành động

| action | tham số | lệnh | nặng |
|---|---|---|---|
| `mkt` | `slug`, `op` ∈ approve/reject/phase/market/mode/tick/week/stop/resume/focus, `ids` (≤30, mỗi cái `^[A-Z]{1,3}-\d+$`), `value`, `text` ≤1000 | `mkt <slug> <op> …` | phase/stop/resume: có |

### 5.3 CLI (`cs-mkt.sh`)

`mkt <slug> <op> …` (app không có `mkt/` → mã 1):
- `approve <ID…>` · `reject <ID> -- <lý do>` (lý do bắt buộc) · `phase pre|launch|live` · `market vn|global|both` · `mode review-all|auto` · `focus -- <chủ đề>` · `week` · `stop` → lệnh mkt tương ứng `/izi-marketing:mkt <op…>` (`focus` = mô tả tự do, `resume` = `/izi-marketing:mkt`).
- **Giao**: `<slug>.mkt` hoặc `<slug>.mkttick` đang chạy → `cmd_msg <việc> inject "Anh (Trụ sở) ra lệnh: xử lý như /izi-marketing:mkt <op…>"`, in `ĐÃ GỬI VÀO PHIÊN ĐANG CHẠY: <việc>`. Không chạy → `cmd_run <slug>.mkt <dir> "/izi-marketing:mkt <op…>"`.
- `tick` → `cmd_run <slug>.mkttick <dir> "/izi-marketing:mkt tick"` (đang chạy → mã 3).
- ID không có trong `POSTS.md` (cũng không trong `community/QUEUE.md`) → mã 1 `không có bài <ID>`.
- `phase` đi lùi (live→pre…) → vẫn chạy, in cảnh báo. Mọi op → `decision anh <slug> "mkt <op> <tham số>" "qua Trụ sở"`.

### 5.4 Trang (`hq-ui/mkt.js`)

`#/mkt` · `#/mkt/<slug>` · `#/mkt/<slug>/post/<ID>`.
1. Đầu trang: app, chip `STATUS`, giai đoạn, thị trường, chế độ duyệt, tuần/chuyến, ngày ra mắt, dòng `Chờ:`. Điều khiển: nhóm nút đổi **giai đoạn** (pre/launch/live), **thị trường**, **chế độ duyệt** (đổi có xác nhận) · **Chạy tick ngay** · **Đóng tuần** · **Dừng/Chạy tiếp marketing** · **Ưu tiên chủ đề…**.
2. **Hàng chờ duyệt** (trên cùng, vàng khi có): thẻ từng bài (`needs_human` hoặc trong queue): ID, kênh, chủ đề, lý do cần người, xem trước (ảnh/video/đoạn đầu md), nút **Duyệt** · **Loại…** (lý do) · chọn nhiều → **Duyệt N bài**.
3. **Kênh**: lưới kênh (tên, vai, nhịp, trạng thái — chưa nối vàng, đã nối xanh); khi 0 kênh nối: băng "Chưa nối kênh nào — bài dừng ở approved" + việc người thật liên quan.
4. **Bài & video**: lọc trạng thái/kênh/tuần; bảng ID · Kênh · Định dạng · Chủ đề · Trạng thái · Lúc đăng · Link; bấm → khung xem trước (md, ảnh, `<video controls playsinline>`).
5. **Lịch**: mốc (dòng thời gian) + tuần (gập/mở).
6. **Số liệu**: bảng METRICS + `HQ.spark` view/tuần, follow/tuần; báo cáo tuần mới nhất (đầu file).
7. **Phản hồi người dùng** (PRODUCT_FEEDBACK) và **Việc người thật**, **Chặn**.
8. Badge tab = `summary.mkt.queue`.

### 5.5 Test

`tests/mkt.test.sh` (approve khi không chạy → run prompt đúng; khi chạy → `.msgs` có lệnh; reject thiếu lý do → 1; ID lạ → 1; tick đang chạy → 3; DECISIONS) · `tests/hq_mkt.test.py` (POSTS needs_human tách lý do, queue ids, channels connected, calendar weeks, metrics by_week, post media + Range, đường dẫn thoát → 404) · fixture `tests/fixtures/hq/workspace/apps/demo/mkt/**` · `fixtures/hq_api/mkt.json`, `mkt__demo__post__V-001.json`.

---

## 6. Tab Cài đặt + Nhật ký (T4)

### 6.1 Cấu hình (`hq_settings.py`, `cs-config.sh`)

Bảng khoá cho phép (nguồn duy nhất: `cs-config.sh`; `config schema` in JSON để `hq_settings.py` đọc, không chép lại luật):

| Khoá | Kiểu | Miền |
|---|---|---|
| TRACK | danh sách | ⊆ {sub, ads, vn}, ≥1 |
| THỊ TRƯỜNG | chọn | vn, global, both |
| NỀN TẢNG | chọn | ios, android, cả hai |
| MVP TỐI ĐA | số + ` tuần` | 1–8 |
| NGÂN SÁCH UA, NGÂN SÁCH MARKETING | số | 0–100000 |
| MAX_APPS | số | 1–5 |
| MAX_BUILDS | số | 1–4 |
| MAX_JOB_HOURS | số | 1–48 |
| MỨC FIX | chọn | quick, mặc định, all |
| CỔNG | danh sách | ⊆ {G1, G4, G5, G6}; luôn giữ G5 (thiếu → tự thêm, in cảnh báo) |
| ĐIỂM TỰ DUYỆT | số | 50–100 |
| T0 | chọn | bỏ qua, chạy trước |
| SCOUT_MỖI | số | 1–60 |
| SCOUT_TỰ_XOAY | số | 0–50 |
| TỰ_CHỌN_SAU | số | 0–72 |
| TỰ_CHỌN_MỖI_NGÀY | số | 0–20 |
| GIỜ_BÁO_CÁO | số 2 chữ số | 00–23 |
| TICK_MAX_GAP_HOURS | số | 1–24 |
| TICK_KHI_VIỆC_XONG, KHI_RẢNH, BACKUP | chọn | bật, tắt |
| CEO | chọn | tự quyết, hỏi anh |
| BRAND_MODE | chọn | chung+riêng, chung, riêng |
| HR_TỐI_ĐA_TUẦN | số | 0–10 (chỉ khi khoá đã có) |

Mọi khoá khác: chỉ đọc (hiện giá trị, trừ khoá có tên chứa `KEY|TOKEN|SECRET|PASSWORD|AUD` → `•••`).

- `config get [KHOÁ]` → in `KHOÁ: giá trị` (bỏ chú thích). `config schema` → JSON `[{key,type,options|min|max,editable}]`.
- `config set <KHOÁ> <giá trị>` → kiểm theo bảng (sai → `giá trị không hợp lệ cho <KHOÁ>: <miền>`, mã 1; khoá không cho phép → mã 2); sửa đúng dòng `KHOÁ:` đầu tiên, **giữ nguyên** khoảng trắng và phần chú thích `(…)` cuối dòng; khoá chưa có (chỉ HR_…, BACKUP) → thêm cuối file; tmp + `mv`. Giá trị không đổi → `KHÔNG ĐỔI`, mã 0. `decision anh - "CONFIG <KHOÁ>: <cũ> → <mới>" "qua Trụ sở"`. In `ĐÃ ĐỔI: <KHOÁ> = <mới>`.
- `config cron <phút>` (5–240) → `cmd_install_cron <phút>` (in lại đầu ra).
- `GET /api/config` → `{"items":[{"key","value","comment","editable","type","options","min","max"}], "cron":{"installed","interval_min"}, "secrets_path", "workspace"}`.
- Hành động `config` (`op` set/cron, `key`, `value`) — nặng.

### 6.2 Nhật ký (`hq_settings.py` phục vụ, `hq-ui/history.js`)

`GET /api/history?src=decisions|actions|log|all&q=&who=&app=&from=&to=&limit=100&offset=0` → `{"total","items":[{"ts"|"date","src","who","app","what","why","rc"}]}`:
- `decisions`: mọi hàng DECISIONS.md (không chỉ 20); `actions`: `company/runs/hq-actions.log` (dòng mới nhất trước, có ` từ xa: email`); `log`: Nhật ký STATE.md. `all` trộn theo thời gian.
`GET /api/reports` → `{"dates":["2026-12-05",…]}`; báo cáo theo ngày dùng `/api/file?name=report&date=` có sẵn.

Trang `#/history`: thanh lọc (nguồn, ai: anh/CEO/điều phối/team, app, khoảng ngày, tìm), danh sách dạng dòng thời gian nhóm theo ngày, nhãn màu như cột Nhật ký ở Tổng quan; cột phải: danh sách báo cáo ngày (bấm → `#/report` với ngày đó; T0 cho `#/report/<ngày>`).

Trang `#/settings`: nhóm **Định hướng** (TRACK, THỊ TRƯỜNG, NỀN TẢNG, MVP), **Ngân sách**, **Năng lực máy** (MAX_*), **Tự động** (CEO, TỰ_CHỌN_*, KHI_RẢNH, TICK_*, lịch cron), **Cổng duyệt**, **Khác** (chỉ đọc, gập). Mỗi khoá: nhãn, chú thích (từ CONFIG), ô theo kiểu (chip cho danh sách, segmented cho chọn ≤4, số có min/max); nút **Lưu** từng khoá (xác nhận "Đổi X từ a thành b?"). + khối từ `HQ.panel('settings', …)` (sao lưu).

### 6.3 Test

`tests/config.test.sh` (giữ chú thích, khoá cấm → 2, miền sai → 1, CỔNG tự thêm G5, KHÔNG ĐỔI, schema là JSON hợp lệ, DECISIONS) · `tests/hq_settings.test.py` (config che khoá bí mật, history lọc/phân trang/trộn, reports).

---

## 7. Chỉ mục, xu hướng, sao lưu (T5)

### 7.1 Chỉ mục (`hq_index.py`)

- SQLite `company/.jobs/hq-index.sqlite` (`sqlite3` stdlib). Bảng `snap(day TEXT, metric TEXT, scope TEXT, value REAL, PRIMARY KEY(day,metric,scope))`, `meta(k PRIMARY KEY, v)`.
- **Chụp**: luồng nền trong server mỗi 30 phút (và lần đầu 60 giây sau khi chạy): ghi đè số liệu **hôm nay** (`INSERT OR REPLACE`). Không bao giờ chặn request; lỗi DB → bỏ qua, ghi stderr một lần.
- Số liệu (metric · scope):
  - `ideas.<status>` · `<lab>` (đếm theo trạng thái), `ideas.new` · `<lab>` (thẻ có Vòng thuộc tuần ISO hiện tại);
  - `bugs.open.<pri>` · `<slug>`, `bugs.done` · `<slug>`, `features.merged`/`features.total` · `<slug>`;
  - `posts.<status>` · `<slug>`, `mkt.views`/`mkt.follows`/`mkt.clicks` · `<slug>` (tuần mới nhất của METRICS);
  - `jobs.running` · `all`, `jobs.failed24h` · `all`, `tokens.out` · `all` (tổng output token của việc trong `/api/state`), `inbox.open` · `all`, `decisions.ceo`/`decisions.anh` · `all` (số dòng hôm nay).
  Đọc qua `hq.state()` và hàm công khai của các mảng nếu đã nạp (`hq.ext("ideas")`), không đọc file lần nữa nếu được.
- `GET /api/trends?metric=<tiền tố>&scope=&days=90` → `{"series":[{"metric","scope","points":[["2026-12-01",3],…]}]}` (`metric` khớp `^[a-z0-9_.]+$`, tiền tố → mọi metric bắt đầu bằng nó).
- `hq-ui/trends.js`: `HQ.panel('home', …)` khối **Xu hướng 30 ngày** — 4 sparkline: bug mở (urgent+high), ý tưởng mới/tuần, bài đã đăng, việc lỗi/ngày; và export `HQ.trend(metric, scope)` cho tab khác (Ý tưởng, Dev, Marketing gọi nếu có).

### 7.2 Sao lưu (`cs-backup.sh`, `hq-ui/backup.js`)

- CONFIG: `BACKUP: bật|tắt` (mặc định tắt đến khi `init`), `BACKUP_REPO: <owner>/<tên>`.
- `backup init [owner/tên]`: mặc định `<GITHUB_OWNER>/izi-<tên thư mục workspace>-data`.
  1. `gh auth status` lỗi → `chưa đăng nhập gh — chạy gh auth login`, mã 1.
  2. Repo chưa có → `gh repo create <repo> --private --description "Sao lưu dữ liệu izi-company (tự động)"`. Đã có mà **không private** → từ chối, mã 2.
  3. `git init --bare`-kiểu: `GIT_DIR=$C/.backup.git`, `core.worktree=$ROOT`, `user.name=izi-company backup`, remote `origin`, nhánh `main`.
  4. Ghi CONFIG `BACKUP: bật`, `BACKUP_REPO`; `decision`; rồi `backup run`.
- **Phạm vi** (chỉ những đường dẫn này, theo pathspec có loại trừ): `company/` (trừ `.jobs/`, `.backup.git/`, `bin/`, `runs/**/*.log` > 1 MB), `lab*/scout/` (trừ `evidence/`), `apps/*/CLAUDE.md`, `apps/*/handoff/`, `apps/*/qa/*.md`, `apps/*/qa/{bugs,features,release}/` (trừ `*.ipa`, `*.aab`, `*.apk`, `*.xcarchive`), `apps/*/mkt/` (trừ `videos/**/*.{mp4,mov,webm}`, `evidence/`, `runs/`). File > 5 MB bỏ qua (liệt kê trong đầu ra).
- **Chặn bí mật** trước commit: đọc file bí mật (như Masker), mọi giá trị ≥ 8 ký tự; `git diff --cached` có giá trị nào → bỏ file đó khỏi index (`git rm --cached`), in `BỎ (có bí mật): <file>`; thêm regex như Masker. Không bao giờ in giá trị.
- `backup run`: `BACKUP` khác `bật` → `SAO LƯU ĐANG TẮT`, mã 0. Khoá `$J/.backup.lock`. `git add -A -- <pathspec>` → chặn bí mật → không có gì đổi → `KHÔNG CÓ GÌ MỚI`; có → commit `sao lưu YYYY-MM-DD HH:MM (<n> file)` → `git push origin main` (lỗi → mã 1, giữ commit để lần sau đẩy). Ghi `$J/.backup-last` (`ts=`, `rc=`, `files=`, `commit=`, `pushed=`). In `ĐÃ SAO LƯU: <n> file · <commit ngắn> · đã đẩy`.
- `ontick_backup`: `BACKUP: bật` và `.backup-last` cũ hơn 20 giờ và giờ hiện tại ≥ `GIỜ_BÁO_CÁO` → `backup run`.
- `backup status` → `bật · <repo> · lần cuối <ago> · <files> file · <commit> · đẩy: có|không` hoặc `tắt`.
- Hành động `backup` (`op` init/run) — nặng. `GET /api/backup` (trong `hq_index.py`) → `{"enabled","repo","last":{…},"url":"https://github.com/<repo>"}`.
- `hq-ui/backup.js`: `HQ.panel('settings', …)` khối **Sao lưu**: trạng thái, link repo, lần cuối, nút **Bật sao lưu** (khi tắt, hộp nhập repo mặc định) / **Sao lưu ngay**.

### 7.3 Test

`tests/backup.test.sh` (`gh` giả + remote bare cục bộ: init tạo cấu hình, repo public → 2, run chỉ thêm đúng phạm vi, bỏ evidence/video/file > 5 MB, file chứa bí mật bị bỏ, lần hai không đổi → KHÔNG CÓ GÌ MỚI, ontick theo giờ) · `tests/hq_index.test.py` (chụp ghi hôm nay, ghi đè cùng ngày, trends theo tiền tố, DB hỏng → server vẫn chạy).

---

## 8. Tab Nhân sự (T6 — sau khi HR gộp)

HR (0.3.0) đã đưa vào Trụ sở: cổng G7, `staff` trong `/api/state`, `/api/file` cho `company/hr`, khối Nhân sự ở Tổng quan. T6 **chuyển** phần đó thành tab riêng, không đổi hợp đồng của HR:
- `hq_staff.py`: `GET /api/staff` → `{"staff":[{"id":"NV-001","role","name","status":"thử việc|chính thức|nghỉ","since","jobs":[…],"results":[…]}], "reqs":[{"id":"REQ-003","title","status","g7":"G7-002"|null,"trial":"company/hr/REQ-003/trial/…"}]}` (đọc `company/STAFF.md`, `company/hr/REQ-*.md` theo đúng định dạng FORMATS.md của HR); `summary`: `{"pending_g7": n, "trial": n}`.
- `hq-ui/staff.js`: danh sách nhân viên (thẻ), hồ sơ tuyển (bảng, bấm → md + kết quả chạy thử), mục G7 đang mở (nút như Tổng quan — dùng lại hàm của `home.js` qua `HQ.inboxCard`). Badge = `pending_g7`. Khối Nhân sự ở Tổng quan thu gọn còn một dòng + link tab.
- Không thêm lệnh CLI (HR đã có `staff`, `hire`).

---

## 9. Tích hợp (T7 — phiên chính)

- `skills/company/SKILL.md`: mục tham số thêm `hq` mở tab; Bước 2 đọc ORDERS cho `<lab>.scout` (hồi sinh), `<slug>.qa` (lời nhắn dev); DECISIONS `Ai = anh` từ Trụ sở là lệnh trực tiếp — CEO không đảo; việc `<slug>.store` là việc nhẹ.
- `company-playbook/FORMATS.md`: khoá `BACKUP`, `BACKUP_REPO`; `.jobs/hq-index.sqlite`, `.backup-last`, `company/.backup.git`; loại việc `store`.
- `company-playbook/PIPELINE.md`: đoạn "Anh điều khiển trực tiếp ở Trụ sở" (lệnh nào tương đương cổng nào).
- `company-setup/SKILL.md`: `check` chép `hq_*.py`, `cs-*.sh`, `hq-ui/`; bước chốt hỏi bật sao lưu (`company.sh backup init`).
- `README.md`: mục Trụ sở viết lại theo tab; bảng lệnh mới; "Kiểm thử" dùng `tests/run-all.sh`.
- Version 0.4.0 (`plugin.json`, `marketplace.json`).

## 10. Tiêu chí xong

1. `bash plugins/izi-company/scripts/tests/run-all.sh` qua hết (mọi test cũ + mới).
2. `hq_mock.py`: mọi tab hiện dữ liệu fixture; chụp màn 1440px và 390px từng tab bằng trình duyệt headless, không cuộn ngang trang ở 390px.
3. Workspace thật `company1`, **chỉ GET** (server từ worktree, `--root`, cổng khác 7710): tab Ý tưởng hiện ~160 thẻ đủ 3 lab, chi tiết thẻ có nỗi đau + kiểm chứng; tab Dev geomsu-jlpt hiện 8 tính năng `merged`, 60 bug done, store `WAITING_FOR_REVIEW`; tab Marketing hiện 8 bài, 0 kênh nối, hàng chờ V-002/A-001/A-002.
4. Không giá trị bí mật trong bất kỳ phản hồi nào (test tự động + grep trên workspace thật).
5. Không POST, không cài launchd, không `backup init` trên company1 trong lúc kiểm; `backup init` thật chỉ chạy sau khi push nhánh (anh đã duyệt repo private).

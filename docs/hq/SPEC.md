# Trụ sở (Company HQ) — đặc tả v0.1.7

Trang web chạy trên máy cho chủ công ty **nhìn thấy** mọi team con đang làm gì, **điều khiển** công ty và **nhắn** cho team đang chạy, không phải mở file hay gõ lệnh. Bản thiết kế giao diện: canvas "Trụ sở izi-company" (3 màn: Trụ sở, Chi tiết việc, Cổng G1).

Tài liệu này là hợp đồng chung của mọi phần: CLI (`company.sh`), server (`hq.py`), trang (`hq.html`), hook nhắn tin (`boss-msg.sh`). Phần nào cũng chỉ được dựa vào những gì ghi ở đây về phần khác.

---

## 0. Brainstorm — đã cân nhắc gì, chọn gì

| Ý | Quyết định | Vì sao |
|---|---|---|
| Đổi log team con sang `--output-format stream-json` | **Không.** Dùng transcript của Claude Code qua `--session-id` | Claude Code đã ghi đủ mọi tool call của phiên chính và agent con vào `~/.claude/projects/<dir>/<sid>.jsonl` + `<sid>/subagents/`. Văn phòng izi-team đang đọc đúng nguồn này. Log chữ giữ nguyên nên skill `/company` (đọc `tail -5 log`) không phải đổi |
| Trang bảng điều khiển hay văn phòng pixel | **Bảng điều khiển** là trang chính; văn phòng pixel của izi-team mở từ nút "Văn phòng pixel" | Đọc nhanh, bấm được; pixel để xem cho vui, đã có sẵn |
| Server riêng hay mở rộng hub team-office | **Server riêng** `hq.py` (Python stdlib) | Hai plugin cài độc lập; hub team-office chỉ biết `qa/` |
| Server tự sửa file khi bấm nút | **Không.** Mọi nút gọi `company.sh <lệnh>` | Một nguồn luật duy nhất; skill `/company` dùng chung lệnh |
| Trả lời INBOX | Ghi dòng `→ Trả lời:` dưới mục (định dạng skill đã hiểu) rồi gọi lượt điều phối ngay | Không đổi luật của skill |
| Nhắn team giữa chừng | Hook `PostToolUse` trả `additionalContext` | Cách duy nhất chen vào phiên `claude -p` đang chạy mà không dừng |
| Dừng rồi chạy tiếp kèm lời nhắn | `claude -p --resume <sid> "<lời nhắn>"` | Giữ toàn bộ ngữ cảnh của phiên |
| Dặn cho lượt sau | File mới `company/ORDERS.md`, điều phối đọc mỗi lượt | Chung cho lab và app |
| Đếm token mỗi việc | **Có**, từ `usage` trong transcript | Rẻ, giúp anh thấy việc nào tốn |
| Thông báo | Tiêu đề tab có số việc chờ + Notification API của trình duyệt | Lark/macOS đã có sẵn, giữ nguyên |
| Xem từ điện thoại | **Cloudflare Tunnel + Access** (0.1.6, mục 8) | Không cần mở cổng, có HTTPS, đăng nhập bằng mã email; Tailscale buộc mọi máy xem phải cài app; đồng bộ lên Firebase thì lộ transcript lên mây mà Mac tắt vẫn không bấm được gì |
| Hỏi điều phối bằng chat, trả lời trên Lark, tua lại lịch sử | **Để sau** | Ngoài phạm vi 0.1.5 |

---

## 1. Tổng quan kiến trúc

```
launchd ─ tick (30') ─▶ company.sh tick ──claude -p --session-id──▶ /company tick (điều phối)
                          │ run <app>.<việc> ──claude -p --session-id──▶ team con (scout/team/mkt)
                          │                                     │ PostToolUse ─▶ boss-msg.sh ─▶ đọc .jobs/<việc>.msgs
launchd ─ KeepAlive ─▶ company.sh hq serve ─▶ hq.py (127.0.0.1:7710)
                                                │ GET  đọc company/, .jobs/, STATE của team con, transcript ~/.claude/projects
                                                │ POST /api/action ─▶ company.sh pause|resume|kick|answer|stop|restart|msg|office
                                                ▼
                                             hq.html (trình duyệt của anh)
```

File mới trong plugin (`plugins/izi-company/`):

| File | Chủ | Vai trò |
|---|---|---|
| `scripts/company.sh` (sửa) | CLI | thêm lệnh mục 2 |
| `scripts/hq.py` (mới) | Server | mục 3 |
| `scripts/hq.html` (mới) | Trang | mục 4 |
| `scripts/boss-msg.sh` (mới) | Hook | mục 5 |
| `hooks/hooks.json` (sửa) | Hook | thêm PostToolUse → boss-msg.sh |
| `scripts/tests/company.test.sh` (sửa) | CLI | test lệnh mới |
| `scripts/tests/hq.test.py` + `scripts/tests/fixtures/hq/` (mới) | Server | test server |
| `scripts/tests/hq_mock.py` + `scripts/tests/fixtures/hq_api/` (mới) | Trang | server giả để làm trang |
| `scripts/tests/boss-msg.test.sh` (mới) | Hook | test hook |
| skill, FORMATS, PIPELINE, README, version | Tích hợp | mục 6 |

`company.sh init` chép `company.sh`, `hq.py`, `hq.html` vào `company/bin/` (cùng cách chép qua file tạm rồi `mv`). `boss-msg.sh` KHÔNG chép: hook chạy từ thư mục plugin (`${CLAUDE_PLUGIN_ROOT}`).

---

## 2. CLI — `company.sh` (bash 3.2, macOS)

Giữ nguyên mọi lệnh cũ và định dạng in của chúng (test cũ phải qua). Chú thích và thông báo bằng tiếng Việt như phần còn lại của script. Biến có sẵn: `ROOT`, `C=$ROOT/company`, `J=$C/.jobs`, `NOW`, `TODAY`, hàm `cfg`, `kv`, `job_field`, `job_alive`, `apps`, `labs`, `ago`.

### 2.1 `run` — thêm mã phiên

- Trước khi mở: `sid` = uuid chữ thường (`uuidgen | tr 'A-Z' 'a-z'`; không có `uuidgen` thì `python3 -c 'import uuid;print(uuid.uuid4())'`).
- Cờ thêm cho `claude`: `--session-id <sid>`. Biến môi trường thêm cho tiến trình con: `IZI_SID=<sid>` (đã có `IZI_J`, `IZI_NAME`: phải chắc chúng được **export** tới `claude`, hook dùng).
- File `.job` thêm dòng `sid=<sid>` (sau `prompt=` cũng được; `job_field` đọc theo tên).
- Dạng mới **`run --resume <sid> <app>.<việc> <thư mục> <prompt>`**: dùng `--resume <sid>` thay cho `--session-id`, ghi `sid=<sid>` và `resumed=1` vào `.job`. Mọi kiểm tra khác (tên việc, trùng, MAX_BUILDS) như `run` thường.
- Xoá `$J/<việc>.msgs*` cũ? **Không** khi `--resume` (lịch sử nhắn của việc giữ nguyên); `run` thường thì đổi tên `.msgs` cũ thành `.msgs.<start cũ>` để trang không hiện lời nhắn của lần chạy trước.

### 2.2 `tick` — mã phiên, ghi lượt, chạy ép

- Mỗi lần gọi (kể cả "không có gì đổi"): `date +%s > $J/.tick-seen`.
- Khi gọi Claude: thêm `--session-id <sid>`; trước khi gọi ghi `$J/.tick-last` (ghi đè) các dòng `pid=$$`, `sid=`, `start=`, `log=` (tương đối với ROOT), `reason=<need>`; sau khi xong thêm `end=<epoch>` và `rc=<mã>`.
- **`tick --force`**: bỏ qua phép so "có gì đổi" (`need="anh bấm chạy ngay"`), mọi thứ khác giữ nguyên (khoá, PAUSED thì bỏ qua, lỗi thì không ghi dấu).
- **`kick`** (lệnh mới): gọi `tick --force` chạy nền rồi trả ngay.
  - STATE `PAUSED` → in `CÔNG TY ĐANG TẠM DỪNG — bấm Chạy tiếp trước`, mã 5.
  - Khoá `$J/.tick.lock` đang có và chưa quá 5400 giây → in `ĐANG CÓ LƯỢT — đợi lượt này xong`, mã 3.
  - Còn lại: `nohup bash "<đường dẫn tuyệt đối của script này>" tick --force >> "$C/runs/cron.log" 2>&1 &`, in `ĐÃ GỌI LƯỢT ĐIỀU PHỐI`, mã 0.

### 2.3 `pause [ai]` · `resume [ai]`

- `ai` mặc định `anh`. Đổi dòng `STATUS:` đầu tiên của `company/STATE.md` thành `PAUSED` / `RUNNING` (ghi qua file tạm rồi `mv`).
- Thêm cuối `STATE.md` một dòng nhật ký: `- MM-DD HH:MM <ai> tạm dừng công ty (Trụ sở)` / `… cho công ty chạy tiếp (Trụ sở)`.
- Thêm một dòng bảng vào `DECISIONS.md`: `| YYYY-MM-DD | <ai> | - | tạm dừng công ty | qua Trụ sở |` (tương tự "chạy tiếp").
- Đã đúng trạng thái rồi → in `ĐÃ Ở TRẠNG THÁI <x>`, mã 0, không ghi gì.
- In `ĐÃ TẠM DỪNG` / `ĐÃ CHẠY TIẾP`.

### 2.4 `answer <mã> <trả lời…>`

- `<mã>` khớp `^(G1|G4|G5|G6|G7|H)-[0-9]+$`, trả lời không rỗng, ≤1000 ký tự, đổi xuống dòng thành dấu cách.
- Tìm khối bắt đầu bằng dòng `### <mã> ` trong `INBOX.md`. Không có → `không có mục <mã>`, mã 1. Dòng tiêu đề không chứa `[MỞ]` → `mục <mã> đã xong`, mã 2.
- Khối = từ dòng tiêu đề tới trước dòng `### ` kế tiếp (hoặc hết file). Trong khối đã có dòng bắt đầu `→ Trả lời:` → thay dòng đó. Chưa có → chèn `→ Trả lời: <trả lời>` ngay sau dòng không rỗng cuối cùng của khối.
- Ghi qua file tạm rồi `mv` (điều phối có thể đang sửa INBOX).
- In `ĐÃ GHI: <mã> → <trả lời>`. Lệnh không tự gọi lượt điều phối (server gọi `kick` sau).

### 2.5 `restart <việc> [--note "<lời nhắn>"]`

- Việc phải có `.job` (không có → mã 1).
- Đang chạy → `stop <việc>` trước.
- Không `--note` → `run <việc> <dir> <prompt>` với đúng `dir`, `prompt` trong `.job`.
- Có `--note`:
  - `.job` có `sid` → `run --resume <sid> <việc> <dir> "<P>"`, P = `Lời nhắn của chủ công ty (gửi qua Trụ sở lúc HH:MM): <lời nhắn>\nPhiên này vừa bị dừng để nhận lời nhắn. Đọc lại STATE của team rồi làm tiếp việc đang dở, áp dụng lời nhắn từ bây giờ.`
  - Không có `sid` (việc mở bằng bản cũ) → `run <việc> <dir> "<prompt cũ>\n\n<P>"`.
- In lại đúng dòng của `run` (`ĐÃ MỞ: …` / `HẾT CHỖ` / …) và trả đúng mã của nó.

### 2.6 `msg <việc> <inject|resume|next> <lời nhắn…>`

- Lời nhắn không rỗng, ≤2000 ký tự. `id` = `M-<epoch>-<4 số ngẫu nhiên>`.
- Mọi chế độ: thêm một dòng JSON vào `$J/<việc>.msgs`:
  `{"id":"M-…","ts":<epoch>,"mode":"inject|resume|next","text":"…"}` (tạo JSON bằng `python3 -c 'import json,sys…'`, không tự ghép chuỗi).
  Thêm một dòng `DECISIONS.md`: `| YYYY-MM-DD | anh | <app> | nhắn <việc> (<chế độ>): <≤120 ký tự đầu, thay `|` bằng `/`> | qua Trụ sở |` (`<app>` = phần trước dấu chấm của tên việc).
- `inject`: việc phải đang chạy (không → `việc không chạy — dùng resume hoặc next`, mã 2). In `ĐÃ GỬI: chờ team dùng công cụ kế tiếp`. Hook mục 5 giao.
- `resume`: gọi `restart <việc> --note "<lời nhắn>"`. Mở được (mã 0) → thêm vào `$J/<việc>.msgs.done` dòng `{"id":"…","ts":<epoch>,"agent":"resume","sid":"<sid>"}`. In dòng của `restart`.
- `next`: thêm khối vào `company/ORDERS.md` (tạo file với tiêu đề `# Lời dặn của anh cho lượt sau` nếu chưa có), mới nhất ở trên, ngay sau dòng tiêu đề và dòng hướng dẫn:
  ```
  ### O-<n> [MỞ] <việc> — YYYY-MM-DD HH:MM
  <lời nhắn>
  ```
  `n` = số lớn nhất đang có + 1. Ghi done ngay (`agent":"next"`). In `ĐÃ GHI LỜI DẶN O-<n> cho lượt sau`.

### 2.7 `hq <start|stop|status|open|url|serve>`

- Cổng: `cfg HQ_PORT 7710`. `start`: cổng bận → thử tăng dần (tối đa +20). Ghi `$J/hq.port`, `$J/hq.pid`.
- Token: `$J/hq.token`, tạo nếu chưa có (32 ký tự hex từ `/dev/urandom` hoặc python), quyền 600.
- `serve`: chạy tiền cảnh `exec python3 "$C/bin/hq.py" --root "$ROOT" --port <cổng>` (launchd dùng; ghi `hq.port`, `hq.pid` trước khi exec).
- `start`: đã chạy (pid sống và `curl -s -m 2 http://127.0.0.1:<cổng>/api/ping` có `"ok"`) → in link. Không thì `nohup … serve >> "$C/runs/hq.log" 2>&1 &`, chờ ping tối đa 5 giây.
- In `TRỤ SỞ: http://127.0.0.1:<cổng>/` (dòng này là hợp đồng: skill đọc nó). Không lên được → `TRỤ SỞ KHÔNG LÊN — xem company/runs/hq.log`, mã 1.
- `stop`: giết pid, xoá `hq.pid`. Nếu launchd agent của HQ đang cài thì nói thêm: `launchd sẽ bật lại; gỡ hẳn: company.sh uninstall-cron`.
- `status`: `đang chạy · http://…` hoặc `tắt`. `url`: chỉ in URL. `open`: `start` rồi `open <url>`.
- `hq.py` không có trong `company/bin/` → `thiếu company/bin/hq.py — chạy /company-setup check`, mã 1.

### 2.8 `install-cron` / `uninstall-cron`

- `install-cron` ghi `$J/.cron-interval` (số phút). Trên macOS cài thêm agent thứ hai `<label>.hq`: `ProgramArguments` = `/bin/bash <self> hq serve`, `KeepAlive` true, `RunAtLoad` true, log `$C/runs/hq.log`, cùng `EnvironmentVariables`. Bỏ qua khi CONFIG có `HQ: tắt`. In thêm `Trụ sở: http://127.0.0.1:<cổng>/ (luôn bật)`.
- `uninstall-cron` gỡ cả hai agent.

### 2.9 `office <slug>`

- Tìm app trong PORTFOLIO (`apps`); không có hoặc không có thư mục `qa/` → `app <slug> chưa có văn phòng (chưa có qa/)`, mã 1.
- Tìm `office.sh`: `ls -d "$HOME"/.claude/plugins/cache/*/izi-team/*/scripts/office.sh | sort -V | tail -1` (cho ghi đè bằng biến `IZI_TEAM_OFFICE`). Không có → `chưa cài izi-team`, mã 1.
- `(cd <dir app> && bash <office.sh> start)`, lấy URL `http://…` đầu tiên trong đầu ra, in `VĂN PHÒNG: <url>`.

### 2.10 Lệnh cũ chỉnh nhẹ

- `live`: thêm một dòng sau dòng lịch: `   trụ sở: http://127.0.0.1:<cổng>/` (đang chạy) hoặc `   trụ sở: tắt (bật: bash company/bin/company.sh hq start)`.
- `reap`: khi xoá `.job` thì xoá luôn `$J/<việc>.msgs*`.
- `init`: chép `hq.py`, `hq.html` nằm cạnh script nguồn (nếu có) vào `company/bin/`; thêm `company/ORDERS.md` rỗng (tiêu đề + dòng hướng dẫn `Anh dặn ở Trụ sở (Nhắn team → Để cho lượt sau). Điều phối đọc mục [MỞ] mỗi lượt.`) nếu chưa có.
- Dòng usage đầu file: thêm các lệnh mới.

### 2.11 Test (`scripts/tests/company.test.sh`)

Bổ sung, dùng `claude` giả có sẵn:
- `run` ghi `sid=` dạng uuid; log của claude giả chứa `--session-id <sid>`; `run --resume abc …` truyền `--resume abc`, `.job` có `sid=abc`, `resumed=1`.
- `tick` ghi `.tick-seen`, `.tick-last` có `sid`, `rc`; `tick --force` gọi Claude dù không có gì đổi; `kick` khi PAUSED trả 5; khi có khoá trả 3.
- `pause`/`resume` đổi STATUS, thêm nhật ký và DECISIONS; gọi lại không ghi trùng.
- `answer`: chèn dòng đúng chỗ (khối giữa và khối cuối file), thay dòng cũ, từ chối mục `[XONG …]`, từ chối mã sai.
- `restart` mở lại đúng prompt; `restart --note` với sid → `--resume`.
- `msg inject` việc không chạy → mã 2; việc đang chạy → có dòng trong `.msgs`; `msg next` tạo `ORDERS.md` với `O-1`, lần hai `O-2` đứng trên; DECISIONS có dòng.
- `hq`: khi không có `python3`/`hq.py` báo đúng lỗi; với `hq.py` giả (script python nhỏ trả `{"ok":true}` ở `/api/ping`, đặt trong thư mục tạm của test) thì `start` in `TRỤ SỞ: http://127.0.0.1:` và `stop` tắt được.
- `office` với `IZI_TEAM_OFFICE` trỏ tới script giả in `🏢 http://localhost:7777/office/`.
- `reap` xoá `.msgs`.

---

## 3. Server — `scripts/hq.py`

Python 3 stdlib, một file, chạy được bằng `python3 -I`. `ThreadingHTTPServer`. Không bao giờ in hay trả giá trị bí mật.

### 3.1 Khởi động

`hq.py --root <workspace> --port <n> [--claude-dir <dir>]`
- `--claude-dir` mặc định `$CLAUDE_CONFIG_DIR` hoặc `~/.claude` (test truyền thư mục giả).
- Chỉ nghe `127.0.0.1`.
- Token: đọc `<root>/company/.jobs/hq.token`; thiếu thì tạo (32 hex, quyền 600).
- Tìm `company.sh`: `<root>/company/bin/company.sh`; cho ghi đè bằng biến `IZI_COMPANY_SH` (test dùng script nguồn).
- `hq.html`: cùng thư mục với `hq.py`.

### 3.2 Bảo vệ

- Mọi yêu cầu: header `Host` phải là `127.0.0.1:<port>` hoặc `localhost:<port>`, không thì 403 (chặn DNS rebinding).
- `POST`: header `X-HQ-Token` đúng token; nếu có `Origin` thì phải là `http://127.0.0.1:<port>` hoặc `http://localhost:<port>`; `Content-Type` chứa `application/json`; thân ≤ 64 KB. Sai → 403 `{"ok":false,"error":"…"}`.
- Không bao giờ trả header CORS.
- **Che bí mật** (áp cho MỌI chuỗi trả ra từ transcript, log, file): đọc file bí mật (đường dẫn như `company.sh secrets-path`: dòng `SECRETS:` của CONFIG, mặc định `~/.izi-company/<tên thư mục root>/secrets.env`), lấy mọi giá trị dài ≥6 ký tự, thay bằng `•••`. Thêm regex che `([A-Z][A-Z0-9_]*(PASSWORD|SECRET|TOKEN|API_KEY|PRIVATE_KEY|WEBHOOK_URL)\s*[=:]\s*)\S{6,}` → `\1•••`. Nạp lại khi mtime file đổi.

### 3.3 `GET /` và tài nguyên

- `/` → `hq.html`, thay chuỗi `__HQ_TOKEN__` bằng token. `Cache-Control: no-store`.
- `/api/ping` → `{"ok":true,"version":"0.1.5","name":"<TÊN của CONFIG>"}`.

### 3.4 `GET /api/state`

Đọc lại tối đa mỗi 1 giây (cache). Mọi trường thiếu dữ liệu thì `null` hoặc `[]`, không ném lỗi. Thời gian là epoch giây (số nguyên).

```json
{
  "now": 1796229000,
  "version": "0.1.5",
  "company": { "name": "IZI Software", "status": "RUNNING", "root": "/Volumes/Code/izi-company/company1", "workspace": "company1",
               "last_turn": "2026-12-02 23:14 · mở 1 việc · inbox 1 mở (G1-003)", "last_report": "2026-12-02" },
  "schedule": { "cron": true, "interval_min": 30, "last_seen": 1796228900, "next_eta": 1796230700,
                "tick": { "running": false, "start": 1796228040, "end": 1796228140, "rc": 0, "reason": "trạng thái đổi", "sid": "…", "log": "company/runs/2026-12-02/tick-2314.log" } },
  "chrome": { "profile": "izi-company1", "paired": true, "running": true },
  "hq": { "port": 7710 },
  "inbox": [ {
      "id": "G1-003", "kind": "G1", "title": "Chọn ý tưởng ads sau kiểm chứng", "date": "2026-12-02",
      "app": "(chưa có)", "team": "scout (lab-ads/, track ads)",
      "body": "<toàn bộ markdown của khối, trừ dòng tiêu đề, dòng App/Team và dòng Trả lời:>",
      "options": [ {"key":"a","label":"đi tiếp ads:IDEA-007 → /scout-spec rồi build (bỏ qua test trả phí)"}, {"key":"b","label":"…"}, {"key":"c","label":"…"} ],
      "recommended": "c", "recommend_text": "c) hoặc b) — 007 chỉ ~$260–650 mỗi mùa…",
      "reply_hint": "/company approve G1-003 a|b|c   ·   /company reject G1-003 \"lý do\"",
      "answer": null, "ideas": ["lab-ads:IDEA-001", "lab-ads:IDEA-007"], "age_s": 7200 } ],
  "inbox_done": [ { "id": "H-002", "title": "…", "result": "a — vòng ads mới ở lab-ads …" } ],
  "orders": [ { "id": "O-1", "job": "sitestamp.build", "date": "2026-12-02 08:20", "text": "…" } ],
  "portfolio": [ { "slug": "sitestamp", "idea": "IDEA-007", "stage": "build", "marketing": "pre", "dir": "apps/sitestamp",
                   "release": "-", "next": "đợt B2 đang làm 3/9 tính năng", "updated": "2026-12-03",
                   "features": {"merged":3,"doing":2,"todo":4,"dropped":0}, "bugs": {"urgent":0,"high":1,"medium":2,"low":0,"done":5}, "office": true } ],
  "labs": [ { "name": "lab-ads", "track": "ads", "state": {"status":"NEED_HUMAN","fields":{"BƯỚC":"5 chờ duyệt"},"reason":"…","todo":"…","last_log":"…"},
              "ideas": {"validated":0,"approved":0,"parked":2,"killed":9}, "top": [ {"id":"IDEA-007","name":"Sade İmsakiye 2027","score":60,"verdict":"PARK","status":"parked","round":"W49b"} ] } ],
  "jobs": [ {
      "name": "lab-vn.scout", "app": "lab-vn", "kind": "scout", "team": "izi-scout",
      "status": "RUNNING", "exit": null, "start": 1796228055, "end": null, "elapsed_s": 900,
      "pid": 36100, "dir": "lab-vn", "log": "company/runs/2026-12-02/lab-vn.scout-2314.log", "prompt": "/izi-scout:scout vn",
      "sid": "…" , "resumed": false,
      "state": {"status":"RUNNING","fields":{"BƯỚC":"2 đào nỗi đau"},"reason":null,"todo":null,"last_log":"…"},
      "agents": [ {"id":"a65d…","type":"pain-miner","desc":"…","since":1796228500} ],
      "tokens": {"input": 120000, "output": 34000, "cache_read": 900000},
      "office": false,
      "msgs": [ {"id":"M-…","ts":1796228600,"mode":"inject","text":"…","delivered_ts":1796228640,"delivered_to":"chính"} ] } ],
  "next": [ "lab-vn.scout đang chạy …" ],
  "log": [ { "t": "12-02 23:14", "text": "…" } ],
  "decisions": [ { "date": "2026-12-02", "who": "điều phối", "app": "-", "what": "…", "why": "…" } ],
  "report": { "date": "2026-12-02", "path": "company/reports/2026-12-02.md", "head": "<≤12 dòng đầu>" }
}
```

Quy tắc đọc:
- **CONFIG**: như `cfg` (bỏ chú thích ngoặc cuối dòng, `(trống)` = rỗng).
- **STATE.md**: `STATUS`, `Lượt gần nhất`, `Báo cáo gần nhất` trong phần đầu; `## Việc kế tiếp` (dòng `- `); `## Nhật ký` → `log` 30 dòng cuối, mới nhất trước, tách giờ: `- 12-02 23:14 …` hoặc `- 2026-12-02 00:25 …` → `t` là phần ngày giờ, `text` phần sau (bỏ chữ `tick:`/`tick ·` ở đầu nếu có).
- **INBOX.md**: khối `### <ID> [<trạng thái>] <tiêu đề> — <ngày>`. `[MỞ]` vào `inbox` (mới nhất trước theo thứ tự file); `[XONG …]` vào `inbox_done` 5 mục đầu, `result` = phần sau `XONG <ngày>: `. Lựa chọn: dòng khớp `^\s*([a-h])\)\s+(.+)`. `recommended`: dòng `Em khuyên:` → chữ cái đầu tiên dạng `x)`; nếu dòng Em khuyên nêu một mã ý tưởng mà không có chữ cái thì `null`. `reply_hint`: dòng `Trả lời:`. `answer`: dòng `→ Trả lời:` nếu có. `ideas`: mọi tham chiếu `(\w+:)?IDEA-\d+` trong khối, đổi sang dạng `<lab>:IDEA-xxx` (mục 3.6). `age_s` = now − nửa đêm của `date` nếu không biết giờ (chấp nhận thô).
- **ORDERS.md**: khối `### O-<n> [MỞ] <việc> — <ngày giờ>` + thân.
- **PORTFOLIO.md**: như `apps` của company.sh (8 cột). `features`/`bugs`: đếm như `app_brief` (cột 5 của FEATURES, cột 2/5 của BUGS). `office` = có `<dir>/qa/`.
- **Lab**: như `labs` (thư mục `lab` và `lab-*` có `scout/`). `track` = `TRACK` trong `<lab>/scout/CONFIG.md`. `top` = 3 thẻ điểm cao nhất của `IDEAS.md` (cột 2 ID, 3 tên, 6 điểm, 7 verdict, 8 trạng thái, 9 vòng — đúng như awk trong `cmd_status`). `ideas` đếm theo cột 8 trạng thái (`validated`, `approved`, `parked`, `killed`).
- **State team con** (`state`): `STATUS` và các trường `BƯỚC Bước VÒNG Vòng Đợt GIAI ĐOẠN TUẦN CHUYẾN MỨC FIX PHÁT HÀNH NGÀY RA MẮT` trong phần đầu; `Lý do`, `Cần làm`; `last_log` = dòng `- ` cuối cùng của file.
- **Jobs**: mỗi `.jobs/*.job` (bỏ qua file bắt đầu bằng `.`). `status`: pid sống (`os.kill(pid,0)`) → `RUNNING`, quá `MAX_JOB_HOURS` (mặc định 12) → `STALE`; không sống → `EXITED`, `exit` = nội dung `.exit` (số) hoặc `null`, `end` = mtime file `.exit`. `team` theo đuôi: `scout|spec|review` → `izi-scout` (state ở `<dir>/scout/STATE.md`), `mkt|mkttick` → `izi-marketing` (`<dir>/mkt/STATE.md`), còn lại → `izi-team` (`<dir>/qa/STATE.md`). Thứ tự: RUNNING/STALE trước (mới nhất trước), rồi EXITED theo `end` giảm dần, tối đa 12 việc đã thoát.
- **agents**: từ transcript (mục 3.5) — agent con đã bắt đầu mà meta chưa `finished`. Không đọc được transcript thì dùng `<state dir>/.agents/*` (`agent_type=`, `started=`), `type` bỏ tiền tố `izi-xxx:`.
- **tokens**: tổng `message.usage.input_tokens`, `output_tokens`, `cache_read_input_tokens` của mọi dòng `assistant` trong transcript phiên chính và agent con (cộng dồn khi đọc tăng dần, mục 3.5).
- **msgs**: dòng của `.jobs/<việc>.msgs`, ghép với `.msgs.done` theo `id` → `delivered_ts`, `delivered_to` (`agent` của dòng done).
- **schedule**: `cron` = có file `~/Library/LaunchAgents/io.izisoft.company.<tên root đã chuẩn hoá như company.sh>.plist`; `interval_min` = `.jobs/.cron-interval`; `last_seen` = `.jobs/.tick-seen`; `next_eta` = `last_seen + interval*60` khi có cả hai; `tick` từ `.jobs/.tick-last`, `running` = có thư mục `.jobs/.tick.lock` và pid trong `.tick-last` còn sống.
- **chrome**: `CHROME_PROFILE_DIR`, `CHROME_DEVICE_ID` khác rỗng, `running` = `pgrep -x "Google Chrome"` thành công.
- **decisions**: 20 dòng bảng cuối của `DECISIONS.md` (bỏ hàng tiêu đề), mới nhất trước.
- **report**: file `company/reports/*.md` mới nhất theo tên.

### 3.5 Transcript và `GET /api/feed`

Vị trí: `<claude-dir>/projects/<mã hoá dir>/` với mã hoá = `re.sub(r"[^A-Za-z0-9]", "-", <đường dẫn tuyệt đối dir của việc>)`. Phiên chính: `<sid>.jsonl`. Agent con: `<sid>/subagents/agent-<aid>.jsonl` + `agent-<aid>.meta.json` (`agentType`, `description`, `toolUseId`, `finished`).
- Không thấy `<sid>.jsonl` (việc bản cũ không có sid, hoặc `--resume` sinh file mới): lấy file `.jsonl` có mtime mới nhất trong thư mục đó mà mtime ≥ `start` của việc − 60. Không có → feed rỗng (không lỗi).
- Lượt điều phối: việc tên `tick`, dir = root, sid từ `.tick-last`.

`GET /api/feed?job=<tên>&after=<seq>&limit=<n>` (limit mặc định 200, tối đa 500):
```json
{ "job": "sitestamp.build", "seq": 812, "events": [
   { "seq": 811, "ts": 1796228640, "who": "dev#2", "kind": "tool", "what": "Bash · flutter test test/stamp_test.dart" },
   { "seq": 812, "ts": 1796228650, "who": "reviewer", "kind": "agent_end", "what": "nộp báo cáo: FEAT-003 → APPROVE" } ],
  "agents": [ {"id":"…","type":"dev","desc":"…","since":1796228100} ],
  "tokens": {"input":0,"output":0,"cache_read":0} }
```
- Server giữ bộ nhớ đệm mỗi việc: offset từng file + danh sách sự kiện (giữ 3000 cái cuối), `seq` tăng dần. Mỗi yêu cầu đọc phần mới của các file rồi trả sự kiện có `seq > after`. Lần đầu (`after` thiếu) trả `limit` sự kiện cuối. Đọc tối đa 16 MB mỗi lần mỗi file; file to hơn lúc mở lần đầu thì nhảy tới 4 MB cuối, cắt tới dòng đầy đủ.
- **Loại sự kiện** (`kind`):
  - `tool`: mỗi khối `tool_use` trong dòng `assistant` (trừ Agent/Task). `what` = `<Tên tool> · <tóm tắt>`; tóm tắt: Bash → `command` dòng đầu; Read/Write/Edit/MultiEdit/NotebookEdit → đường dẫn rút gọn (bỏ phần root, giữ tối đa 3 đoạn cuối); Grep/Glob → `pattern`; WebFetch → URL; WebSearch → `query`; Skill → tên skill; công cụ MCP `mcp__<server>__<tool>` → `<tool>` + giá trị chuỗi đầu tiên của input; khác → khoá đầu tiên của input. Tối đa 160 ký tự.
  - `agent_start`: `tool_use` tên `Agent` hoặc `Task` → `what` = `giao <subagent_type bỏ tiền tố>: <description>`; `who` = người giao.
  - `agent_end`: `tool_result` khớp `tool_use_id` của một Agent/Task đã thấy → `who` = loại agent con, `what` = `nộp báo cáo: <≤160 ký tự đầu của nội dung chữ>`.
  - `text`: khối `text` của dòng `assistant` **ở phiên chính** dài ≥ 20 ký tự → ≤200 ký tự đầu.
  - `error`: `tool_result` có `is_error: true` → `<≤160 ký tự>`.
  - `msg`: lời nhắn của anh (từ `.msgs`) và lúc giao (từ `.msgs.done`), ghép theo thời gian: `who` = `anh`, `what` = `lời nhắn: …` / `đã giao cho <agent>`.
- Nội dung `tool_result` khác không bao giờ trả ra.
- `who`: phiên chính → `pm` (izi-team), `scout` (izi-scout), `mkt` (izi-marketing), `điều phối` (tick); agent con → `agentType` bỏ tiền tố `izi-…:`; cùng loại nhiều agent chạy chồng thì thêm `#2`, `#3` theo thứ tự bắt đầu.
- `ts`: trường `timestamp` ISO của dòng → epoch.

`GET /api/log?job=<tên>&lines=<n≤200>` → `{"text": "<n dòng cuối của file log, đã che>"}`. `job=tick` → log trong `.tick-last`.

### 3.6 `GET /api/inbox/<id>`

```json
{ "item": { …như trong state… },
  "ideas": [ { "ref": "lab-ads:IDEA-007", "lab": "lab-ads", "id": "IDEA-007", "name": "Sade İmsakiye 2027",
               "score": 60, "verdict": "PARK", "status": "parked", "round": "W49b",
               "pitch": "…", "against": "…", "validation": "CẦN TEST TRẢ PHÍ", "card": "lab-ads/scout/ideas/IDEA-007-sade.md" } ] }
```
- Đổi tham chiếu: `ads:IDEA-007` → lab tên `lab-ads` nếu có, không thì `lab` (lab đầu). `IDEA-007` không tiền tố → mọi lab có ID đó; nếu khối nhắc đường dẫn `lab-xxx/` thì chỉ lab đó.
- Từ `IDEAS.md` của lab: tên, điểm, verdict, trạng thái, vòng.
- Từ thẻ `<lab>/scout/ideas/<ID>-*.md`: `pitch` = giá trị dòng bắt đầu `Một câu:` hoặc dòng không rỗng đầu tiên sau tiêu đề `#`; `against` = dòng không rỗng đầu tiên dưới tiêu đề chứa `KHÔNG làm` hoặc `Lý do mạnh nhất` (không phân biệt hoa thường).
- `validation` = phần sau `Kết luận:` trong `<lab>/scout/handoff/<ID>/VALIDATION.md` (bỏ `**`).
- Mã không có hoặc không `[MỞ]` → 404.

### 3.7 `GET /api/file?name=<report|inbox|decisions|state|orders>[&date=YYYY-MM-DD]`

→ `{"name":…, "path":…, "text":…}` (đã che). `report` không `date` = báo cáo mới nhất. Tên khác → 404. Không đọc file nào ngoài danh sách này.

### 3.8 `POST /api/action`

Thân `{"action": "...", ...}`. Chạy `bash <company.sh> <args>` bằng `subprocess.run` (danh sách đối số, không shell), `cwd=root`, env thêm `IZI_COMPANY_ROOT=<root>`, timeout 60 giây.

| action | tham số | lệnh | ghi chú |
|---|---|---|---|
| `pause` | – | `pause anh` | |
| `resume` | – | `resume anh` | |
| `kick` | – | `kick` | |
| `answer` | `id`, `answer` | `answer <id> <answer>` rồi (nếu mã 0) `kick` | trả cả hai đầu ra |
| `stop` | `job` | `stop <job>` | |
| `restart` | `job` | `restart <job>` | |
| `msg` | `job`, `mode`, `text` | `msg <job> <mode> <text>` | |
| `office` | `slug` | `office <slug>` | thêm `"url"` lấy từ dòng `VĂN PHÒNG:` |

Kiểm đầu vào: `job` khớp `^[a-z0-9][a-z0-9-]*\.(scout|spec|review|setup|build|qa|release|feedback|mkt|mkttick|ops|infra|brand|hr|<vai trong company/STAFF.md>)$`; `id` khớp `^(G1|G4|G5|G6|G7|H)-[0-9]+$`; `slug` khớp `^[a-z0-9][a-z0-9-]*$`; `mode` ∈ inject/resume/next; `answer` ≤1000, `text` ≤2000 ký tự, bỏ ký tự điều khiển (giữ xuống dòng trong `text`, đổi thành dấu cách trong `answer`). Sai → 400.
Trả `{"ok": rc==0, "rc": rc, "output": "<stdout+stderr đã che, ≤4000 ký tự>"}`. Mỗi lần ghi một dòng vào `company/runs/hq-actions.log`: `YYYY-MM-DD HH:MM:SS <action> <tham số tóm tắt ≤120> rc=<rc>`. Xoá cache state ngay sau hành động.

### 3.9 Test (`scripts/tests/hq.test.py`, `unittest`)

Dựng workspace giả trong thư mục tạm (CONFIG, STATE có Nhật ký, INBOX giống INBOX thật ở mục 3.4 với `[MỞ]` và `[XONG …]`, PORTFOLIO, lab-ads có IDEAS + thẻ + VALIDATION, app có qa/STATE + FEATURES + BUGS, `.jobs` với một việc pid đang sống (dùng pid của chính tiến trình test) và một việc đã thoát), thư mục claude giả với transcript phiên chính + một agent con (fixture JSONL trong `scripts/tests/fixtures/hq/`), file bí mật giả có giá trị xuất hiện trong một lệnh Bash của transcript. Chạy server ở cổng ngẫu nhiên trong luồng nền. Kiểm:
- `/api/state` đúng các trường chính (status, inbox options/recommended, jobs RUNNING/EXITED, agents, tokens, labs top, portfolio đếm bug/tính năng, log tách giờ).
- `/api/feed` có tool/agent_start/agent_end/error, `who` đúng, gọi lại với `after` chỉ nhận cái mới sau khi nối thêm dòng vào transcript; không có nội dung tool_result thường.
- Giá trị bí mật không xuất hiện ở bất kỳ phản hồi nào (đã thay `•••`).
- `/api/inbox/G1-003` trả 2 ý tưởng với `validation`, `against`.
- POST thiếu token → 403; Host lạ → 403; Origin lạ → 403; `job` sai → 400; action hợp lệ gọi `company.sh` giả (biến `IZI_COMPANY_SH` trỏ tới script giả ghi lại đối số) đúng đối số và ghi `hq-actions.log`.

---

## 4. Trang — `scripts/hq.html`

Một file HTML + CSS + JS thuần, không build, không thư viện ngoài (font Be Vietnam Pro / JetBrains Mono qua Google Fonts, có font hệ thống dự phòng khi offline). Tiếng Việt toàn bộ. Đọc token từ `<meta name="hq-token" content="__HQ_TOKEN__">`, gửi trong `X-HQ-Token` khi POST. Bám bản thiết kế canvas (nền tối, vàng hổ phách = cần anh, xanh lá = đang chạy, đỏ = lỗi, xanh dương = link/xong).

### 4.1 Màu và chữ

`--bg #0F1218 · --bar #12161E · --panel #151922 · --card #171B24 · --deep #0D1016 · --line #262C3A · --ink #E8ECF4 · --ink2 #C3CAD7 · --muted #9AA3B5 · --amber #F5B544 · --amber-ink #FBE3B0 · --green #4ADE80 · --red #F87171 · --blue #9DBBFF`. Chữ 14px, tiêu đề mục 15px chữ hoa đậm. Nút cao ≥36px (nút chính ≥40px). Bo góc thẻ 12px.

### 4.2 Định tuyến (hash)

- `#/` Trụ sở · `#/job/<tên>` chi tiết việc (cả `#/job/tick` = lượt điều phối gần nhất) · `#/inbox/<mã>` chi tiết mục chờ · `#/report` báo cáo ngày (hiện text của `/api/file?name=report`).

### 4.3 Màn Trụ sở

1. **Thanh trên**: ô chữ "IZ" + `TÊN · Trụ sở` + workspace; nhãn trạng thái `ĐANG CHẠY`/`TẠM DỪNG`; chip `Lượt kế HH:MM · còn N phút` (từ `next_eta`; PAUSED → `Lịch: tạm dừng`; không cron → `Lịch tự động: tắt`); chip lượt gần nhất (`tick.running` → `Điều phối đang chạy…` có chấm nhấp nháy, link `#/job/tick`; `rc≠0` → đỏ `Lượt gần nhất lỗi`); chip Chrome (`chưa ghép`/`Chrome đang tắt` màu vàng). Nút **Tạm dừng/Chạy tiếp** và **Chạy lượt ngay**.
2. **Băng vàng** khi `inbox` khác rỗng: `Công ty đang chờ anh N việc.` + nếu không có job RUNNING: `Cả công ty đang đứng yên chờ anh.`
3. **Chờ anh**: lưới thẻ, mỗi thẻ: mã, loại (G1 chọn ý tưởng · G4 nộp store · G5 chi tiền · G6 ngày 30 · H việc người làm), tuổi, tiêu đề, 3 dòng đầu của `body` (gập/mở), nút cho từng `options` (nhãn `a) <≤60 ký tự>`, nút `recommended` tô vàng có chữ "em khuyên"), nút `Trả lời khác…` mở ô nhập tự do. Bấm → hộp xác nhận nhỏ ngay trong thẻ ("Gửi trả lời `a` cho G1-003?" Gửi/Huỷ) → POST `answer` với `answer` = chữ cái (hoặc text tự do) → thẻ chuyển trạng thái "Đã gửi · điều phối đang chạy lượt" cho tới khi mục biến khỏi `inbox`. Link `Xem chi tiết` → `#/inbox/<mã>`. Không có mục → "Không có việc nào chờ anh."
4. **Dòng chảy**: cột Scout · Spec · Setup · Build · QA · Phát hành · Chờ store · Live · Kết thúc (scaled/iterating/killed). Scout: mỗi lab một chip (tên lab, track, `state.status`/BƯỚC; NEED_HUMAN → vàng). Mục INBOX G1 mở → chip vàng ở cột Spec. App → chip ở cột theo `stage` (`spec`,`t0`→Spec; `setup`; `build`; `qa`; `release`; `store-wait`; `live`; còn lại → Kết thúc) với dòng phụ: build/qa → `x/y tính năng` hoặc bug mở; live → ngày phát hành. Màu chip: có job RUNNING của app/lab → xanh; NEED_HUMAN → vàng; job gần nhất EXITED≠0 → đỏ; còn lại xám. Bọc trong khung cuộn ngang khi hẹp.
5. **Team đang chạy**: thẻ cho mỗi job RUNNING/STALE, rồi job EXITED≠0 trong 24h (thẻ viền đỏ). Thẻ: nhãn trạng thái, tên việc (mono), team, thời gian chạy, prompt (mono, ≤1 dòng có dấu …); khối Bước (`state.fields` đầu tiên + `last_log`), Agent đang làm (`agents`), 4 sự kiện mới nhất (gọi `/api/feed?job=…&limit=4` mỗi 5 giây cho từng thẻ đang hiện), token (`12,3k vào · 3,4k ra`). Nút: Xem chi tiết · Văn phòng pixel (khi `office`) · Nhắn team (→ chi tiết, cuộn tới ô nhắn) · Dừng (xác nhận). Job chết: Mở lại ngay · Xem log. Không có → "Không có team nào đang chạy."
6. **Cột phải**: *Nhật ký điều phối* (ghép `log` + `decisions` + các mục anh vừa bấm trong phiên trang, sắp theo thời gian giảm dần, 25 mục; nhãn: `anh` nếu who=anh hoặc text có "anh", `tự quyết` nếu decisions who=điều phối, `lỗi` nếu text có EXITED|lỗi|chết|LỖI, `mở việc` nếu có "mở ", còn lại `ghi chú`); *Vừa xong* (job EXITED 0, 4 cái, kèm `last_log`); *Lời dặn cho lượt sau* (`orders`, nếu có); *Báo cáo ngày* (`report.head` 4 dòng + link `#/report`).

### 4.4 Màn Chi tiết việc

- Thanh trên: ← Trụ sở, tên việc, nhãn trạng thái, team, `pid · đã chạy … · hạn MAX_JOB_HOURS`; nút Văn phòng pixel (POST `office`, mở URL trả về trong tab mới) · Log (khung trượt hiện `/api/log` 80 dòng, tự làm mới) · Dừng / Mở lại.
- Ô số: Bước · Agent đang làm (số) · Token (vào/ra/cache) · Lời nhắn (đã giao/chờ).
- **Đang diễn ra**: dòng sự kiện đầy đủ, mới nhất trên, gọi `/api/feed?after=` mỗi 2 giây; lọc Tất cả / Giao việc (agent_start, agent_end, msg) / Lỗi (error + text chứa failed|lỗi|Error); màu `who` cố định theo tên (băm tên → bảng 6 màu); nhãn loại nhỏ; tự cuộn chỉ khi đang ở đầu danh sách.
- **Nhắn team đang chạy**: ô nhập (label rõ), 3 lựa chọn dạng radio: *Chèn vào phiên đang chạy* (em khuyên; tắt khi job không RUNNING), *Dừng rồi chạy tiếp kèm lời nhắn*, *Để cho lượt sau*; nút Gửi → POST `msg`; danh sách `msgs`: chữ, chế độ, trạng thái (`Chờ team dùng công cụ kế tiếp…` / `Đã giao HH:MM cho <agent>` / `Đã ghi cho lượt sau`).
- **Ai đang làm gì**: `agents` (loại, mô tả, đã bao lâu); không có → "(chỉ phiên chính)".
- **Trạng thái team**: mọi `state.fields`, `reason`, `todo` (NEED_HUMAN → khung vàng).
- `#/job/tick`: cùng bố cục, không có nút điều khiển và ô nhắn; tiêu đề "Lượt điều phối gần nhất" + `reason`, `rc`.

### 4.5 Màn Chi tiết mục chờ

- Tiêu đề, mã, loại, App/Team, tuổi. Toàn bộ `body` render markdown đơn giản (đoạn, `**đậm**`, `` `code` ``, danh sách `-`, link `[x](y)` chỉ hiện chữ).
- Hộp "Em khuyên" (`recommend_text`).
- Nếu có `ideas`: lưới thẻ ý tưởng như canvas (id, nhãn "em khuyên" khi ý tưởng được nhắc trong dòng Em khuyên, tên, pitch, thanh điểm, verdict, trạng thái, lý do KHÔNG làm màu đỏ nhạt, kết luận validator có màu: ĐỦ ĐỂ BUILD xanh, CẦN TEST… vàng/xanh dương, KHÔNG ĐỦ đỏ).
- Khối trả lời: nút cho từng option (như thẻ ở Trụ sở) + ô "Trả lời khác / lý do" + nút Gửi. Sau khi gửi: băng xanh "Đã gửi … điều phối đang chạy lượt" + link về Trụ sở.

### 4.6 Hành vi chung

- Gọi `/api/state` mỗi 3 giây; tab ẩn (`document.hidden`) → mỗi 30 giây. Mất kết nối → băng đỏ trên cùng "Mất kết nối với Trụ sở — kiểm `company.sh hq status`", thử lại.
- Mọi POST: nút chuyển trạng thái đang gửi; kết quả hiện toast 5 giây (xanh nếu `ok`, đỏ kèm `output` nếu không).
- Xác nhận hành động nguy hiểm (Dừng, Mở lại, Tạm dừng, Chạy tiếp kèm lời nhắn) bằng hộp thoại tự vẽ (`<dialog>`), không dùng `window.confirm`.
- **Thông báo (đợt 3)**: `document.title` = `(N) Trụ sở · <TÊN>` khi N = số mục inbox > 0; favicon SVG chấm vàng khi N > 0. Nút nhỏ "Bật thông báo" ở thanh trên (ẩn khi đã cấp quyền) → `Notification.requestPermission()`. Khi đã cấp: báo khi có mã inbox mới (không báo lần tải đầu), và khi một job chuyển sang EXITED với `exit≠0`.
- Rộng 390px không cuộn ngang trang: cột phải xuống dưới, thanh trên xuống dòng, bảng Dòng chảy cuộn trong khung.
- Truy cập: nút thật `<button>`, link thật `<a>`, nhãn cho ô nhập, `aria-live="polite"` cho toast, tương phản chữ ≥4.5:1.

### 4.7 Server giả để làm trang (`scripts/tests/hq_mock.py`)

Python stdlib: phục vụ `hq.html` (thay `__HQ_TOKEN__` bằng `mock`), trả JSON trong `scripts/tests/fixtures/hq_api/` (`state.json`, `feed-<job>.json`, `inbox-<id>.json`, `log.json`, `file-report.json`) cho đúng đường dẫn mục 3; `/api/feed` trả thêm 1 sự kiện giả mỗi lần gọi để thấy dòng chảy; `POST /api/action` trả `{"ok":true,"rc":0,"output":"(mock) …"}` và cập nhật trạng thái trong bộ nhớ cho `pause`/`resume`/`answer` (bỏ mục khỏi inbox) để thấy trang đổi. Fixture phải có: 2 mục inbox (một G1 có ideas, một H), 1 job RUNNING izi-team có agents + msgs, 1 job RUNNING izi-scout, 1 job EXITED mã 1, 1 job EXITED 0, 2 lab, 2 app (build, live), log, decisions, orders, report. Chạy: `python3 scripts/tests/hq_mock.py --port 7799`.

---

## 5. Hook nhắn tin — `scripts/boss-msg.sh`

### 5.1 Thử trước (bắt buộc, ghi kết quả vào `docs/hq/SPIKE-hook.md`)

Trong thư mục tạm, với `.claude/settings.json` cục bộ khai hook `PostToolUse` ghi nguyên stdin ra file và (ở lần đầu) trả `additionalContext` chứa một từ bí mật; chạy `claude -p --model haiku --session-id <uuid> "<yêu cầu: chạy bash echo hi, rồi giao một agent general-purpose chạy bash echo sub, cuối cùng nói từ bí mật nếu có ai cho biết>"` (thêm `--dangerously-skip-permissions` hoặc `--allowedTools`). Ghi lại:
1. `additionalContext` của `PostToolUse` có tới model trong `claude -p` không (câu trả lời nhắc từ bí mật).
2. stdin của hook khi tool chạy **trong agent con** có trường nào phân biệt với phiên chính (`agent_id`, `agent_type`, `transcript_path` khác…). Liệt kê các khoá của hai trường hợp.
3. `claude -p --resume <sid> "…"` ghi tiếp vào `<sid>.jsonl` hay tạo file phiên mới.
Kết quả 2 quyết định mục 5.2 bước 3; kết quả 3 ghi lại để server/CLI tham khảo (server đã có đường dự phòng).

### 5.2 Hành vi

PostToolUse, matcher `*`, không bao giờ chặn: luôn `exit 0`, không in gì trừ JSON giao lời nhắn.
1. Thoát ngay (bash thuần, trước khi gọi python) nếu `IZI_COMPANY` khác `1`, thiếu `IZI_J` hoặc `IZI_NAME`, hoặc không có file `$IZI_J/$IZI_NAME.msgs`.
2. Đọc stdin; lấy các lời nhắn `mode=inject` trong `.msgs` chưa có `id` trong `.msgs.done`. Không có → thoát.
3. Nếu spike cho thấy phân biệt được agent con: chỉ giao ở **phiên chính**; riêng lời nhắn đã chờ > 10 phút thì giao ở bất kỳ phiên nào (phòng phiên chính đang chờ agent con rất lâu). Không phân biệt được: giao ở lần đầu tiên gặp.
4. Khoá `mkdir "$IZI_J/$IZI_NAME.msgs.lock"` (có lock cũ > 60 giây thì gỡ); trong khoá đọc lại `.done` để không giao trùng.
5. In `{"hookSpecificOutput":{"hookEventName":"PostToolUse","additionalContext":"<nội dung>"}}`. Nội dung (gộp mọi lời nhắn chờ, cũ trước):
   ```
   LỜI NHẮN CỦA CHỦ CÔNG TY (gửi qua Trụ sở lúc HH:MM): <text>
   Áp dụng ngay cho phần việc còn lại. Nếu bạn đang điều phối team: chuyển lời nhắn cho agent liên quan khi giao việc tiếp, và ghi một dòng vào Nhật ký STATE của team: "nhận lời nhắn của anh: <tóm tắt>". Nếu bạn là agent con: làm theo trong phạm vi việc của mình và nêu lời nhắn này trong báo cáo trả về.
   ```
6. Thêm vào `.msgs.done` mỗi lời nhắn đã giao: `{"id":…,"ts":<epoch>,"agent":"<agent_type nếu là agent con, không thì "chính">","sid":"<session_id>"}`. Gỡ khoá.
- `hooks/hooks.json`: thêm mục `PostToolUse` matcher `*` → `bash "${CLAUDE_PLUGIN_ROOT}/scripts/boss-msg.sh"` (giữ nguyên mục PreToolUse secret-guard).
- Test `scripts/tests/boss-msg.test.sh`: không biến môi trường → im lặng; có lời nhắn → in JSON đúng và ghi done; gọi lần hai → im lặng; hai lời nhắn → gộp một lần; phiên agent con (theo trường spike tìm ra) với lời nhắn mới → im lặng, với lời nhắn > 10 phút → giao; `mode=next` không giao; lock cũ được gỡ.

---

## 6. Tích hợp vào skill và tài liệu

- `skills/company/SKILL.md`:
  - tham số `hq` = `bash company/bin/company.sh hq start` rồi in đúng dòng `TRỤ SỞ:`; `status` in thêm dòng trụ sở (lệnh `live` đã có);
  - `pause`/`resume` dùng `company.sh pause|resume điều phối` (không tự sed);
  - Bước 2 thêm: đọc `company/ORDERS.md` mục `[MỞ]` → áp dụng (việc của app → ghi `apps/<slug>/handoff/CHANGE-<ngày>.md` và nhắc file trong lệnh `run` kế tiếp; việc của lab → thêm vào prompt của lần `run` kế cho lab đó; nếu việc đang chạy → `company.sh msg <việc> inject "…"`), đổi `[XONG <ngày>: …]`, ghi DECISIONS;
  - mục "Việc chết": mở lại bằng `company.sh restart <việc>`;
  - trả lời từ Trụ sở là dòng `→ Trả lời: <chữ cái hoặc chữ tự do>` (đã có luật).
- `skills/company-setup/SKILL.md`: bước 8 nói thêm Trụ sở luôn bật qua launchd và in link; `check` chép lại `hq.py`/`hq.html` (đã có qua `init`), in `company.sh hq status`; chốt (bước 9) in link Trụ sở.
- `company-playbook/FORMATS.md`: dòng `HQ_PORT: 7710` và `HQ: bật` trong mẫu CONFIG; `.jobs/` có `sid`, `.msgs`, `.msgs.done`, `.tick-last`, `hq.*`; mẫu `company/ORDERS.md`.
- `company-playbook/PIPELINE.md`: một đoạn "Lời dặn của anh (ORDERS.md)".
- `README.md`: mục "Trụ sở" (lệnh, ảnh màn hình chữ, bảo mật), sửa "Dùng hằng ngày", "Giới hạn hiện tại (0.1.5)", lộ trình (đánh dấu trang theo dõi), phần kiểm thử thêm `hq.test.py`, `boss-msg.test.sh`.
- Version `0.1.5` trong `plugin.json` và `.claude-plugin/marketplace.json`.

## 7. Tiêu chí xong (cả bản)

1. `bash plugins/izi-company/scripts/tests/company.test.sh`, `python3 plugins/izi-company/scripts/tests/hq.test.py`, `bash plugins/izi-company/scripts/tests/boss-msg.test.sh` đều qua.
2. Workspace giả đầy đủ + `claude` giả: `company.sh hq start` → trang mở, mọi màn hiện dữ liệu; mọi nút gọi đúng lệnh và trang đổi theo (kiểm bằng trình duyệt headless, chụp màn ở 1440px và 390px).
3. Workspace thật `company1`, **chỉ đọc** (server chạy từ repo với `--root`, không POST): trang hiện đúng `lab-vn.scout` đang chạy với agent con và sự kiện mới nhất trễ ≤5 giây, INBOX G1-003 với 3 lựa chọn a/b/c và khuyên `c`, hai thẻ ý tưởng của lab-ads.
4. Không có giá trị bí mật trong bất kỳ phản hồi nào (test tự động + grep thủ công trên workspace thật).

---

## 8. Truy cập từ xa (0.1.6)

```
điện thoại ─https─▶ Cloudflare (Access: mã email, chỉ HQ_ALLOW_EMAIL) ─▶ Tunnel ─▶ cloudflared (launchd) ─▶ hq.py 127.0.0.1:HQ_PORT
```

- **CONFIG**: `HQ_PUBLIC_HOST`, `HQ_ALLOW_EMAIL` (phẩy), `HQ_ACCESS_AUD`, `HQ_ACCESS_TEAM` (`<team>.cloudflareaccess.com`). Bí mật: `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`, `HQ_TUNNEL_TOKEN` (setup tự lưu).
- **hq.py**: Host `127.0.0.1|localhost:<cổng>` như cũ. Host = `HQ_PUBLIC_HOST` (hoặc `:443`) → bắt buộc JWT ở header `Cf-Access-Jwt-Assertion` (hoặc cookie `CF_Authorization`): RS256, khoá lấy từ `https://<team>/cdn-cgi/access/certs` (cache 1 giờ, kid lạ thì lấy lại tối đa mỗi phút), `exp`/`nbf` lệch ≤30 giây, `iss = https://<team>`, `aud` chứa `HQ_ACCESS_AUD`, `email` (chữ thường) trong `HQ_ALLOW_EMAIL`. Thiếu một trong bốn khoá CONFIG → 403 `chưa cấu hình truy cập từ xa`. Sai → 403 `từ xa: <lý do>`. Host khác → 403 như cũ.
- POST từ xa: bắt buộc `Origin: https://<HQ_PUBLIC_HOST>` + token như cũ. `pause`/`resume` từ xa gọi `company.sh pause|resume "anh (từ xa)"`; `hq-actions.log` thêm ` từ xa: <email>`.
- Trang: `<meta name="hq-remote" content="<email>">`; có email → dải "Từ xa · <email>", nút Văn phòng pixel báo chỉ mở trên máy. `/api/ping` thêm `remote` chỉ khi từ xa.
- **CLI** `company.sh hq tunnel`:
  - `setup [host] [email,…]` (mặc định lấy từ CONFIG): kiểm khoá → cài `cloudflared` bằng brew nếu thiếu → `hq_tunnel.py setup` (thứ tự: zone → Zero Trust org (thiếu → mã 3, TAY) → IdP One-time PIN → ứng dụng Access + policy `Chủ công ty` → ghi CONFIG → tunnel `izi-hq-<thư mục>` (config_src cloudflare, ingress host → `http://127.0.0.1:<HQ_PORT>`, còn lại 404) → CNAME proxied; DNS đang trỏ chỗ khác thì không ghi đè, mã 3) → `hq_tunnel.py token | secret-set HQ_TUNNEL_TOKEN` → dòng DECISIONS → bảo đảm Trụ sở nghe đúng cổng → cài launchd `<label>.tunnel` (`hq tunnel run`) → `hq_tunnel.py check` (không đăng nhập phải bị chuyển sang `*.cloudflareaccess.com` hoặc 401/403; trả 200 là NGUY HIỂM, mã 2). In `TRỤ SỞ TỪ XA: https://<host>/`.
  - `run`: `TUNNEL_TOKEN=<bí mật> exec cloudflared tunnel --no-autoupdate run`. `status`: đường hầm chạy/tắt + `check`. `stop`: gỡ agent, tắt cloudflared (tài nguyên Cloudflare giữ nguyên).
  - Có `HQ_PUBLIC_HOST` → `hq serve/start` chỉ dùng đúng `HQ_PORT` (không nhảy +20). `install-cron` cài lại agent đường hầm khi đã có `HQ_TUNNEL_TOKEN`; `uninstall-cron` gỡ cả nó. `hq status` thêm dòng `từ xa: …`.
- **Test**: `tests/hq_remote.test.py` (JWT thật ký bằng openssl: đúng, khoá lạ, kid lạ, alg, hết hạn, aud, iss, email, thiếu cấu hình, Origin), `tests/hq_tunnel.test.py` (API Cloudflare giả: dựng đủ, chạy lại không trùng, Access trước DNS, Zero Trust chưa bật, DNS xung đột), `company.test.sh` (cổng cố định, tham số, gỡ agent).


## 9. Nhân sự (0.1.7 — izi-company 0.3.0)

Hợp đồng đầy đủ: `docs/hr/SPEC.md` §9.
- Mã mục chờ thêm `G7` (Tuyển nhân sự): thẻ có nút a/b/c; chọn b bắt buộc ghi chú, gửi `answer G7-nnn "b — <ghi chú>"`. Mỗi mục có trường `detail` = đường dẫn đầu tiên ở dòng `Chi tiết:` nếu `/api/file` được phép phục vụ, không thì `null`.
- Việc: `hr` là vai izi-company ("Nhân sự"); mọi loại việc ngoài danh sách gốc khớp mẫu vai là nhân viên `izi-staff`, nhãn lấy cột Tên trong `company/STAFF.md`, STATE con `.izi-company`. Nút dừng/mở lại/nhắn chấp nhận vai có trong STAFF.md với mọi trạng thái.
- `/api/state` thêm `staff`: `{"members": [{"id","role","name","plugin","hired","req","status","jobs","pass","fail","note"}], "reqs": [{"id","title","status","app","g7","conclusion"}]}` — REQ chưa kết thúc trước (id tăng), rồi 5 REQ kết thúc gần nhất (mtime). Thiếu/hỏng file → mảng rỗng.
- `GET /api/file?path=<đường dẫn>`: chỉ `company/STAFF.md` và `company/hr/**` đuôi `.md .json .csv .txt`; kiểm mẫu chặt rồi đường dẫn thật (chặn `..`, tuyệt đối, symlink ra ngoài) → 404 khi không hợp lệ. Trả `{"name": null, "path", "text"}`. `?name=` giữ như §3.7.
- Trang: route `#/file/<path>`; khối "Nhân sự" ở cột phải (thử việc vàng, chính thức xanh, tạm nghỉ/nghỉ xám; REQ đang mở kèm nút "Mở G7-xxx →"); ẩn khi không có dữ liệu.

---
name: brand
description: Brand/Social của izi-company — dựng bộ nhận diện (logo, avatar, ảnh bìa đúng kích thước) và đồng bộ tên, avatar, ảnh bìa, bio, link các kênh mạng xã hội của công ty (Facebook Page, Instagram, Threads, TikTok, YouTube, X, LinkedIn, Zalo OA) trong profile Chrome của công ty theo company/BRAND.md; giữ sổ kênh theo thị trường (bộ kênh chung, bộ kênh `tt:<nước>` dùng chung cho mọi app cùng nước, bộ riêng của app) để app nào chỉ đăng lên kênh đúng nước; kênh cần tài khoản mới thì soạn sẵn hồ sơ đăng ký và gom một mục TAY. `/izi-company:brand` = kênh chung (việc `company.brand`, chạy ở gốc workspace); `/izi-company:brand <slug>` = bộ kênh của app (việc `<slug>.brand`, chạy ở apps/<slug>/). Điều phối /company mở sau setup, khi app mới cần kênh riêng, và mỗi 30 ngày.
---

Chạy không người (`IZI_COMPANY=1`): KHÔNG dùng AskUserQuestion, không chờ ai. Bạn không tự soát kênh hay vẽ ảnh — chỉ chuẩn bị, giao agent `izi-company:brand`, rồi in kết quả.

`$ARGUMENTS`: trống = phạm vi `chung`; `<slug>` = phạm vi app `<slug>`.

1. **Workspace.** Từ thư mục hiện tại đi ngược lên (tối đa 8 cấp) tìm thư mục có `company/CONFIG.md` → `WORKSPACE` (đường dẫn tuyệt đối). Không thấy → in `BRAND: 0 kênh đã đồng bộ · 0 đã sửa · 0 thiếu (TAY)` kèm dòng trước nó "không tìm thấy company/CONFIG.md", dừng. Phạm vi app: `APP_DIR` = `WORKSPACE/apps/<slug>`; không có thư mục đó → báo như trên, dừng.
2. **Đọc cấu hình** từ `company/CONFIG.md` (dạng `KHÓA: giá trị`, phần trong ngoặc cuối dòng là chú thích, `(trống)` = trống): `TÊN`, `BRAND_MODE` (trống → `chung+riêng`), `THỊ TRƯỜNG`, `DEPLOY_DOMAIN`, `SOCIAL_EMAIL_DOMAIN` (dòng cùng tên trong CONFIG; không có → `social.<DEPLOY_DOMAIN>`; `DEPLOY_DOMAIN` trống → `không`; **không bao giờ là chính `DEPLOY_DOMAIN`** — tên miền gốc có thể đang chạy mail thật), `COMPANY_GMAIL` có hay không (`bash company/bin/company.sh secret-has COMPANY_GMAIL`). App thêm: `TÊN APP`, thị trường của app (dòng `Thị trường:` trong `company/apps/<slug>.md`, không có thì `handoff/MARKETING_BRIEF.md`) và dòng `Kênh riêng: có` nếu có trong `company/apps/<slug>.md` (anh hoặc CEO đánh dấu app là cược lớn).
3. **Bộ kênh của app** (chỉ phạm vi app) — theo mục "Bộ kênh theo thị trường" của skill `company-playbook` file `FORMATS.md`:
   - Đổi thị trường ra **mã nước** (ISO 2 chữ thường): kênh chung `vn` → `vn`, `global` → `us`, `both` → `vn,us`; app lấy nước đầu tiên của dòng `Thị trường:` (`us`, `kr`, `in`…; `global` → `us`, `vn` → `vn`). Ngôn ngữ của nước theo bảng ở FORMATS.md.
   - `BỘ KÊNH`: `BRAND_MODE: chung` → `chung`. `riêng`, hoặc app có `Kênh riêng: có`, hoặc đã có dòng Phạm vi `<slug>` trong bảng Kênh (giữ bộ cũ) → `<slug>`. Còn lại (`chung+riêng`): nước của app nằm trong nước của kênh chung → `chung`; khác → `tt:<nước>` (bộ kênh thị trường, **mọi app cùng nước dùng chung một bộ**, tên `<TÊN> <Tên nước tiếng Anh>`).
   - `BỘ KÊNH: chung`, hoặc `tt:<nước>` đã có trong bảng Kênh với mọi dòng `khớp`/`đã sửa`/`đề xuất handle …` → giao agent với `KÊNH RIÊNG: không — app dùng bộ <BỘ KÊNH>`: agent không soát kênh, chỉ ghi dòng app vào bảng `## App → bộ kênh` của BRAND.md và thêm handle/link của bộ đó vào `apps/<slug>/mkt/CHANNELS.md`.
4. **Chrome.** `DEVICE_ID`: deviceId trong dòng `Trình duyệt:` của `CLAUDE.md` (app: `APP_DIR/CLAUDE.md`; chung: `lab/CLAUDE.md`), không có thì dòng `CHROME_DEVICE_ID` của CONFIG. Một ToolSearch `select:mcp__claude-in-chrome__list_connected_browsers,mcp__claude-in-chrome__select_browser`, rồi `select_browser` với deviceId đó **trước lệnh Chrome đầu tiên**. Không có deviceId hoặc không thấy trong `list_connected_browsers` → không chọn trình duyệt khác; vẫn giao agent với `DEVICE_ID: không` (agent làm bộ nhận diện, kênh để `chưa kiểm`).
5. **Giao agent** — Agent tool, `subagent_type: "izi-company:brand"`, chạy foreground (không chạy nền), prompt:
   ```
   PHẠM VI: chung | <slug>
   WORKSPACE: <đường dẫn tuyệt đối>
   TÊN: … · BRAND_MODE: … · THỊ TRƯỜNG: … · DEPLOY_DOMAIN: … · SOCIAL_EMAIL_DOMAIN: <tên miền con> | không
   DEVICE_ID: <deviceId> | không
   (app) APP_DIR: … · TÊN APP: … · NƯỚC APP: <mã> · NGÔN NGỮ: <mã> · BỘ KÊNH: chung | tt:<nước> | <slug> · KÊNH RIÊNG: có | không — app dùng bộ <BỘ KÊNH>
   COMPANY_GMAIL: có | không
   LẦN: đầu | soát lại   (soát lại khi company/BRAND.md đã có khối của phạm vi này)
   Hôm nay: <YYYY-MM-DD>. Làm theo agents/brand.md; trả đúng khối "Trả về cho skill".
   ```
   Không thêm ghi chú nào khác vào prompt (nhất là quyết định "bỏ kênh" cũ của CEO, ghi chú lượt trước): agent tự đọc BRAND.md/DECISIONS.md và áp luật bộ nền của agents/brand.md.
6. **In kết quả** (≤10 dòng): các dòng `KÊNH`, `ĐỀ XUẤT HANDLE`, `HỘP THƯ`, `TAY`, `TRONG LÚC CHỜ`, `BLOCKERS` của agent, rồi **dòng cuối cùng** đúng mẫu (vào log việc; `status`/`digest` không in tóm tắt brand — CEO đọc dòng này trong log việc hoặc đọc thẳng bảng kênh của `company/BRAND.md`):
   `BRAND: <n> kênh đã đồng bộ · <m> đã sửa · <k> việc TAY` (k = số việc trên dòng `TAY:` của agent)
   Agent trả câu hỏi thay vì làm ("có đổi…?", "có phải kênh công ty…?", "anh tạo kênh mới…?") → giao lại agent **một lần** kèm dòng `TỰ CHỌN: tài khoản trong profile = của công ty, đổi hết theo bảng Tự chọn của agents/brand.md (trừ tài khoản đã thuộc bộ kênh khác), không hỏi`.
   Agent lỗi hoặc không trả dòng `BRAND:` → đếm lại từ bảng kênh của `company/BRAND.md`, phạm vi này, theo danh sách Trạng thái SPEC §12.10 (`khớp · đã sửa · lệch (<ô>) · đề xuất handle <@mới> · chưa kiểm · chưa rõ · thiếu (TAY) · bỏ`): n = `khớp` + `đã sửa` + `đề xuất handle …` có `Kiểm lần cuối` hôm nay, m = `đã sửa` hôm nay, k = số kênh `chưa kiểm` vì đòi đăng nhập/QR/captcha; `lệch`, `chưa rõ`, `bỏ` không đếm. Rồi in dòng đó.

Không git commit (điều phối commit `company/`). Không đăng bài, không nhắn tin, không tự đăng ký tài khoản mới (kênh con dưới tài khoản đang đăng nhập thì agent tự tạo). Dòng `TAY:` chỉ có hai loại: đăng nhập lại (QR / mã 2 bước / captcha) và **tạo tài khoản cho một bộ kênh** (một dòng mỗi bộ, kèm đường dẫn `SIGNUP.md` agent đã soạn sẵn) — điều phối gom thành một mục INBOX `Trong lúc chờ: marketing đăng các kênh đã có, bỏ kênh đang chờ`.

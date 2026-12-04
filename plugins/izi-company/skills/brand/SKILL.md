---
name: brand
description: Brand/Social của izi-company — dựng bộ nhận diện (logo, avatar, ảnh bìa đúng kích thước) và đồng bộ tên, avatar, ảnh bìa, bio, link các kênh mạng xã hội của công ty (Facebook Page, Instagram, Threads, TikTok, YouTube, X, LinkedIn, Zalo OA) trong profile Chrome của công ty theo company/BRAND.md; kênh còn thiếu thành mục TAY. `/izi-company:brand` = kênh chung (việc `company.brand`, chạy ở gốc workspace); `/izi-company:brand <slug>` = kênh riêng của app (việc `<slug>.brand`, chạy ở apps/<slug>/). Điều phối /company mở sau setup, khi app mới cần kênh riêng, và mỗi 30 ngày.
---

Chạy không người (`IZI_COMPANY=1`): KHÔNG dùng AskUserQuestion, không chờ ai. Bạn không tự soát kênh hay vẽ ảnh — chỉ chuẩn bị, giao agent `izi-company:brand`, rồi in kết quả.

`$ARGUMENTS`: trống = phạm vi `chung`; `<slug>` = phạm vi app `<slug>`.

1. **Workspace.** Từ thư mục hiện tại đi ngược lên (tối đa 8 cấp) tìm thư mục có `company/CONFIG.md` → `WORKSPACE` (đường dẫn tuyệt đối). Không thấy → in `BRAND: 0 kênh đã đồng bộ · 0 đã sửa · 0 thiếu (TAY)` kèm dòng trước nó "không tìm thấy company/CONFIG.md", dừng. Phạm vi app: `APP_DIR` = `WORKSPACE/apps/<slug>`; không có thư mục đó → báo như trên, dừng.
2. **Đọc cấu hình** từ `company/CONFIG.md` (dạng `KHÓA: giá trị`, phần trong ngoặc cuối dòng là chú thích, `(trống)` = trống): `TÊN`, `BRAND_MODE` (trống → `chung+riêng`), `THỊ TRƯỜNG`, `DEPLOY_DOMAIN`. App thêm: `TÊN APP` và thị trường của app (dòng `Thị trường:` trong `company/apps/<slug>.md`, không có thì `handoff/MARKETING_BRIEF.md`).
3. **App có cần kênh riêng không** (chỉ phạm vi app). Ngôn ngữ chính của kênh chung: `vn` → VI, `global` → EN, `both` → VI. Cần kênh riêng khi `BRAND_MODE: riêng`, hoặc `chung+riêng` và ngôn ngữ/thị trường của app khác kênh chung. Không cần (`chung`, hoặc cùng thị trường) → vẫn giao agent với `PHẠM VI: <slug>` và dòng `KÊNH RIÊNG: không — app dùng kênh chung`: agent không soát kênh, chỉ thêm handle/link kênh chung vào `apps/<slug>/mkt/CHANNELS.md` và ghi trong BRAND.md rằng app dùng kênh chung.
4. **Chrome.** `DEVICE_ID`: deviceId trong dòng `Trình duyệt:` của `CLAUDE.md` (app: `APP_DIR/CLAUDE.md`; chung: `lab/CLAUDE.md`), không có thì dòng `CHROME_DEVICE_ID` của CONFIG. Một ToolSearch `select:mcp__claude-in-chrome__list_connected_browsers,mcp__claude-in-chrome__select_browser`, rồi `select_browser` với deviceId đó **trước lệnh Chrome đầu tiên**. Không có deviceId hoặc không thấy trong `list_connected_browsers` → không chọn trình duyệt khác; vẫn giao agent với `DEVICE_ID: không` (agent làm bộ nhận diện, kênh để `chưa kiểm`).
5. **Giao agent** — Agent tool, `subagent_type: "izi-company:brand"`, chạy foreground (không chạy nền), prompt:
   ```
   PHẠM VI: chung | <slug>
   WORKSPACE: <đường dẫn tuyệt đối>
   TÊN: … · BRAND_MODE: … · THỊ TRƯỜNG: … · DEPLOY_DOMAIN: …
   DEVICE_ID: <deviceId> | không
   (app) APP_DIR: … · TÊN APP: … · THỊ TRƯỜNG APP: … · KÊNH RIÊNG: có | không — app dùng kênh chung
   LẦN: đầu | soát lại   (soát lại khi company/BRAND.md đã có khối của phạm vi này)
   Hôm nay: <YYYY-MM-DD>. Làm theo agents/brand.md; trả đúng khối "Trả về cho skill".
   ```
6. **In kết quả** (≤10 dòng): các dòng `KÊNH`, `ĐỀ XUẤT HANDLE`, `TAY`, `TRONG LÚC CHỜ`, `BLOCKERS` của agent, rồi **dòng cuối cùng** đúng mẫu (vào log việc; `status`/`digest` không in tóm tắt brand — CEO đọc dòng này trong log việc hoặc đọc thẳng bảng kênh của `company/BRAND.md`):
   `BRAND: <n> kênh đã đồng bộ · <m> đã sửa · <k> việc TAY` (k = số việc trên dòng `TAY:` của agent)
   Agent trả câu hỏi thay vì làm ("có đổi…?", "có phải kênh công ty…?", "anh tạo kênh mới…?") → giao lại agent **một lần** kèm dòng `TỰ CHỌN: tài khoản trong profile = của công ty, đổi hết theo bảng Tự chọn của agents/brand.md, không hỏi`.
   Agent lỗi hoặc không trả dòng `BRAND:` → đếm lại từ bảng kênh của `company/BRAND.md`, phạm vi này, theo danh sách Trạng thái SPEC §12.10 (`khớp · đã sửa · lệch (<ô>) · đề xuất handle <@mới> · chưa kiểm · chưa rõ · thiếu (TAY) · bỏ`): n = `khớp` + `đã sửa` + `đề xuất handle …` có `Kiểm lần cuối` hôm nay, m = `đã sửa` hôm nay, k = số kênh `chưa kiểm` vì đòi đăng nhập/QR/captcha; `lệch`, `chưa rõ`, `bỏ` không đếm. Rồi in dòng đó.

Không git commit (điều phối commit `company/`). Không đăng bài, không nhắn tin, không đăng ký tài khoản mới (kênh con dưới tài khoản đang đăng nhập thì agent tự tạo). Dòng `TAY:` chỉ có QR / mã 2 bước / captcha — điều phối gom thành một mục INBOX `Trong lúc chờ: marketing bỏ kênh đó`.

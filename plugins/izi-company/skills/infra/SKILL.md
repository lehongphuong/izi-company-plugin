---
name: infra
description: Hạ tầng của một app trong izi-company — soát app cần gì để chạy production (backend riêng, API, web admin, trang chính sách/điều khoản/hỗ trợ), dựng trang tĩnh miễn phí (Cloudflare Pages hoặc Firebase Hosting), deploy backend lên server của công ty dưới /srv/izi/<slug>/ với DNS <slug>-api.<DEPLOY_DOMAIN> qua Cloudflare; thiếu server/khoá thì ghi QUYẾT cho CEO hoặc một mục TAY kèm dự phòng. Kết quả ở handoff/INFRA.md và các dòng API_BASE_URL, PRIVACY_BASE_URL, SUPPORT_URL, ENV_MODE, DEPLOY trong CLAUDE.md của app. `/izi-company:infra <slug>` (việc `<slug>.infra`, chạy ở apps/<slug>/); điều phối /company mở khi app vào setup, chạy lại để kiểm.
---

Chạy không người (`IZI_COMPANY=1`): KHÔNG dùng AskUserQuestion, không chờ ai. Bạn không tự dựng hạ tầng — chỉ chuẩn bị, giao agent `izi-company:infra`, kiểm file kết quả, rồi in dòng cuối.

`$ARGUMENTS`: `<slug>`. Trống → lấy tên thư mục hiện tại khi nó nằm trong `apps/` của workspace.

1. **Workspace.** Từ thư mục hiện tại đi ngược lên (tối đa 8 cấp) tìm thư mục có `company/CONFIG.md` → `WORKSPACE` (đường dẫn tuyệt đối): `d=$PWD; for i in 1 2 3 4 5 6 7 8; do [ -f "$d/company/CONFIG.md" ] && break; d=$(dirname "$d"); done`. `APP_DIR` = `WORKSPACE/apps/<slug>`. Không thấy `company/CONFIG.md`, hoặc không có `APP_DIR` → in dòng lý do rồi `INFRA: trang tĩnh — · backend — · vướng TAY: không tìm thấy <company/CONFIG.md | apps/<slug>>`, dừng.
2. **Đọc cấu hình** từ `company/CONFIG.md` (dạng `KHÓA: giá trị`, phần trong ngoặc cuối dòng là chú thích, `(trống)` = trống): `TÊN`, `STACK`, `DEPLOY_DOMAIN`, `HẠ TẦNG`. Từ `company/PORTFOLIO.md`: cột Giai đoạn của dòng `<slug>` → `GIAI ĐOẠN`. `TÊN APP`: dòng đầu `APP_DIR/CLAUDE.md` (phần trước ` (IDEA-`). Thị trường: dòng `Thị trường:` trong `company/apps/<slug>.md`, không có thì `handoff/MARKETING_BRIEF.md`. `LẦN`: `kiểm lại` khi `APP_DIR/handoff/INFRA.md` có dòng `Kiểm lần cuối:` (`grep -q '^Kiểm lần cuối:'`), không thì `đầu` — file có thể đã có do Ops tạo chỉ với mục `## Khoá public` (SPEC §12.7).
3. **Khoá** — chỉ hỏi có/không, không đọc giá trị:
   ```bash
   for k in SERVER_SSH_HOST SERVER_SSH_USER SERVER_SSH_KEY_PATH SERVER_SSH_PORT CLOUDFLARE_API_TOKEN CLOUDFLARE_ACCOUNT_ID SUPPORT_EMAIL COMPANY_GMAIL; do
     printf '%s=%s ' "$k" "$(bash "$WORKSPACE/company/bin/company.sh" secret-has "$k" 2>/dev/null || true)"; done; echo
   ```
   `SERVER_SSH_PORT` thiếu không sao (mặc định 22); `SUPPORT_EMAIL` thiếu thì trang hỗ trợ dùng `COMPANY_GMAIL`, không phải vướng TAY (SPEC §12.12). Từ đây suy: `server: có` khi đủ ba biến `SERVER_SSH_HOST/USER/KEY_PATH`; `cloudflare: có` khi đủ token + account id; `dns: có` khi thêm `DEPLOY_DOMAIN`.
4. **Chrome.** `DEVICE_ID`: deviceId trong dòng `Trình duyệt:` của `APP_DIR/CLAUDE.md`, không có thì `CHROME_DEVICE_ID` của CONFIG, không có thì `không`. Không mở Chrome ở bước này — agent tự chọn trình duyệt khi cần.
5. **Giao agent** — Agent tool, `subagent_type: "izi-company:infra"`, chạy foreground (không chạy nền), prompt:
   ```
   SLUG: <slug> · WORKSPACE: <đường dẫn tuyệt đối> · APP_DIR: <đường dẫn tuyệt đối>
   TÊN: … · TÊN APP: … · THỊ TRƯỜNG APP: … · GIAI ĐOẠN: …
   STACK: … · DEPLOY_DOMAIN: <giá trị | trống> · HẠ TẦNG: …
   KHOÁ: SERVER_SSH_HOST=yes|no … (dòng của bước 3) → server: có|không · cloudflare: có|không · dns: có|không
   DEVICE_ID: <deviceId> | không
   LẦN: đầu | kiểm lại
   Hôm nay: <YYYY-MM-DD>. Làm theo agents/infra.md; trả đúng khối "Trả về cho skill".
   ```
6. **Kiểm file kết quả** (agent lỗi hoặc làm thiếu thì bạn bù, không dựng hạ tầng thay agent):
   - `APP_DIR/handoff/INFRA.md` chưa có, hoặc không có dòng `Kiểm lần cuối:` → ghi bản tối thiểu theo mẫu INFRA.md của FORMATS.md (không có thì mẫu dự phòng cuối `agents/infra.md`), giữ nguyên mục `## Khoá public` nếu đã có: dòng `INFRA: …` (**không** ghi `Kiểm lần cuối:` — agent chưa soát xong, lượt sau CEO mở lại `<slug>.infra`), bảng URL có dòng `Trang tĩnh` và `Backend API` với cột URL `chưa có (agent lỗi: <một câu>)`, mục `## Thiếu` ghi lý do.
   - `WORKSPACE/company/OPS_LOG.md` không có dòng nào hôm nay với cột Ai `<slug>.infra` → thêm một dòng `| <YYYY-MM-DD HH:MM> | <slug>.infra | - | soát hạ tầng | <xong | lỗi: …> | apps/<slug>/handoff/INFRA.md |`. Chưa có file → tạo theo mẫu OPS_LOG.md của FORMATS.md (tiêu đề, câu mô tả, dòng đầu bảng `| Ngày | Ai | Nền tảng | Việc | Kết quả | Link |`). Chỉ thêm dòng.
   - `APP_DIR/CLAUDE.md` mục `## Trả lời sẵn cho izi-team` thiếu dòng `API_BASE_URL`, `PRIVACY_BASE_URL`, `SUPPORT_URL` hoặc `DEPLOY` mà INFRA.md đã có giá trị → thêm đúng các dòng đó (giá trị công khai, không bí mật).
7. **In kết quả** (≤10 dòng): các dòng `NHU CẦU`, `TRANG TĨNH`, `BACKEND`, `ADMIN`, `TAY`, `QUYẾT` của agent, rồi **dòng cuối cùng** đúng mẫu điều phối đọc qua `company.sh digest`:
   `INFRA: trang tĩnh <url> · backend <url|không cần|thiếu server> · vướng TAY: <…|không>`
   Agent không trả dòng `INFRA:` → lấy phần `INFRA:` trên dòng `Kiểm lần cuối:` (hoặc dòng `INFRA:` của bản tối thiểu) trong `handoff/INFRA.md`; không có thì dựng từ bảng URL và mục `## Thiếu` (trang tĩnh = URL dòng `Trang tĩnh` đầu tiên hoặc `—`; backend = ô URL của dòng `Backend`: URL, `không cần` hoặc `thiếu server`; vướng TAY = các dòng `vướng TAY:` rút gọn, không có thì `không`).

Không git commit trong `company/` (điều phối commit). Không chi tiền, không tạo tài khoản, không đổi nameserver — việc cần tay anh nằm ở dòng `vướng TAY` để điều phối gom thành **một** mục INBOX "Việc tay cho <slug>" kèm `Trong lúc chờ`; mục `## Cần CEO quyết` trong INFRA.md (khối §2 có `Lúc:`) là câu hỏi `QUYẾT` cho điều phối tự trả lời; phương án `(G5)` thì CEO mở G5 (SPEC §12.4, §12.6). Ngoại lệ trên server (proxy chung `/srv/izi/_proxy/`, cài PostgreSQL khi máy chưa có, `certbot --agree-tos`) theo SPEC §12.13, ghi trong agent.

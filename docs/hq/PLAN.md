# Trụ sở (Company HQ) — kế hoạch triển khai

Đặc tả: [SPEC.md](SPEC.md). Nhánh tích hợp: `claude/company-hq` (tách từ `claude/setup-reconfig-appmagic`, bản 0.1.4).

## Cách chạy: subagent song song, không chồng file

Mỗi task là một subagent làm trong **git worktree riêng**, trên nhánh riêng tách từ `claude/company-hq` sau commit spec. Mỗi task chỉ sửa đúng các file mình sở hữu, nên merge không bao giờ xung đột. Task tự commit trên nhánh của mình (không push). Điều phối (phiên chính) merge từng nhánh vào `claude/company-hq`, chạy test tích hợp, sửa chỗ nối, viết tài liệu, rồi push.

| Task | Nhánh / worktree | File sở hữu (chỉ được sửa những file này) | Phụ thuộc |
|---|---|---|---|
| **A · CLI** | `hq/a-cli` · `../izi-company-wt/a-cli` | `plugins/izi-company/scripts/company.sh`, `plugins/izi-company/scripts/tests/company.test.sh` | SPEC §2 |
| **B · Server** | `hq/b-server` · `../izi-company-wt/b-server` | `plugins/izi-company/scripts/hq.py`, `plugins/izi-company/scripts/tests/hq.test.py`, `plugins/izi-company/scripts/tests/fixtures/hq/**` | SPEC §3 |
| **C · Trang** | `hq/c-page` · `../izi-company-wt/c-page` | `plugins/izi-company/scripts/hq.html`, `plugins/izi-company/scripts/tests/hq_mock.py`, `plugins/izi-company/scripts/tests/fixtures/hq_api/**` | SPEC §3 (hình JSON), §4 |
| **D · Hook** | `hq/d-hook` · `../izi-company-wt/d-hook` | `plugins/izi-company/scripts/boss-msg.sh`, `plugins/izi-company/hooks/hooks.json`, `plugins/izi-company/scripts/tests/boss-msg.test.sh`, `docs/hq/SPIKE-hook.md` | SPEC §5 |
| **E · Tích hợp + tài liệu** | `claude/company-hq` (phiên chính) | skill `company`, `company-setup`, `company-playbook/{FORMATS,PIPELINE}.md`, `README.md`, `plugin.json`, `marketplace.json`, và mọi bản vá chỗ nối sau khi merge | A–D |

A, B, C, D chạy cùng lúc. E làm sau khi cả bốn xong.

## Các bước

1. **Spec + plan** → commit `docs: đặc tả và kế hoạch Trụ sở (HQ)` trên `claude/company-hq`.
2. **Tạo 4 worktree**, giao 4 subagent cùng lúc. Mỗi subagent:
   - đọc SPEC (mục của mình + mục hợp đồng liên quan), đọc code hiện có;
   - làm, chạy test của mình tới khi qua (A còn phải giữ test cũ qua);
   - commit nhỏ theo từng phần có ý nghĩa, thông điệp tiếng Việt dạng `hq(<task>): …`, kèm dòng `Co-Authored-By`;
   - báo lại: file đã đổi, lệnh test và kết quả, chỗ lệch khỏi SPEC (nếu có) và lý do.
3. **Merge** lần lượt A → B → C → D vào `claude/company-hq` (`git merge --no-ff`). Chạy cả ba bộ test.
4. **Tích hợp** (phiên chính):
   - dựng workspace giả đầy đủ bằng `company.sh init` + dữ liệu mẫu + `claude` giả; `company.sh hq start`; kiểm mọi API và mọi nút bằng trình duyệt headless (Playwright MCP), chụp 1440px và 390px;
   - chạy `hq.py` từ repo với `--root /Volumes/Code/izi-company/company1` (chỉ GET) để kiểm dữ liệu thật; tắt server sau khi kiểm;
   - sửa chỗ nối, mỗi bản vá một commit `hq(tích hợp): …`.
5. **E · tài liệu + version 0.1.5** → commit.
6. **Kiểm cuối**: ba bộ test, grep bí mật, `git log` gọn. Push `claude/company-hq`, mở PR vào `claude/setup-reconfig-appmagic` (PR #4 chưa merge; khi #4 vào main thì đổi base sang main).

## Rủi ro và cách xử lý

| Rủi ro | Xử lý |
|---|---|
| `additionalContext` của PostToolUse không tới model trong `claude -p` | D ghi rõ trong SPIKE; chế độ `inject` khi đó đổi thành "giao ở lượt điều phối kế" và trang tắt lựa chọn đó (E sửa) |
| Không phân biệt được agent con trong hook | Giao ở lần đầu gặp, nội dung lời nhắn đã dặn agent con báo lại (SPEC §5.2) |
| `--resume` tạo file phiên mới | Server có đường dự phòng: file `.jsonl` mới nhất sau giờ mở việc |
| Định dạng transcript đổi theo bản Claude Code | Parser bỏ qua dòng lạ; fixture test; team-office dùng cùng nguồn nên lỗi lộ ở cả hai |
| Đụng công ty thật đang chạy | Kiểm trên `company1` chỉ bằng GET, không cài launchd, không POST |

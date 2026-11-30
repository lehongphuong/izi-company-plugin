---
name: company-playbook
description: Sổ tay của điều phối công ty izi-company — vòng đời một app qua ba team izi-scout / izi-team / izi-marketing (PIPELINE.md), định dạng các file trong company/ và mẫu báo cáo ngày (FORMATS.md), danh sách môi trường và tài khoản phải hỏi một lần lúc setup (ACCOUNTS.md). Skill /company và /company-setup đọc các file này trước khi làm.
---

Ba file cùng thư mục, đọc file cần cho việc đang làm, không đọc cả ba mỗi lượt:

| File | Đọc khi |
|---|---|
| `PIPELINE.md` | mỗi lượt `/company`: bảng "trạng thái nào → mở team nào bằng lệnh gì", cổng duyệt, luật an toàn |
| `FORMATS.md` | ghi `company/STATE.md`, `PORTFOLIO.md`, `INBOX.md`, hồ sơ app, báo cáo ngày, `CLAUDE.md` của app |
| `ACCOUNTS.md` | `/company-setup`: câu hỏi một lần, biến trong file bí mật, việc người thật làm một lần cho mỗi app |

Nguyên tắc chung:

1. **Công ty không làm việc của team.** Điều phối công ty không nghiên cứu, không viết code, không viết bài, không sửa `scout/`, `qa/`, `mkt/`. Nó chỉ đọc phần đầu các file STATE của ba team, mở team con bằng `company.sh run`, chuyển file bàn giao giữa các thư mục, ghi `company/`.
2. **Mỗi team con một tiến trình riêng, trong đúng thư mục của nó.** `/scout` chạy ở `lab/`, `/team-build`, `/team`, `/mkt` chạy ở `apps/<slug>/`. Không chạy hai team trong một phiên: hook của ba plugin sẽ chặn lẫn nhau.
3. **Team con chạy không người.** `company.sh run` đặt `IZI_COMPANY=1`; ba plugin con (izi-scout ≥ 0.2.2, izi-team ≥ 0.6.6, izi-marketing ≥ 0.1.2) thấy biến này thì chặn hộp hỏi và đọc mục `## Trả lời sẵn`. Câu trả lời cho mọi câu hỏi "một lần" của ba team được ghi sẵn vào `CLAUDE.md` của `lab/` và của từng app (mẫu trong FORMATS.md). Việc chỉ người thật làm được thì team con ghi `STATUS: NEED_HUMAN` + `Lý do` + `Cần làm`; công ty chép sang `company/INBOX.md` và báo anh.
4. **Hỏi một lần lúc setup, không hỏi giữa chừng.** Thứ gì thiếu lúc setup thì khả năng tương ứng bị tắt ngay từ đầu và ghi rõ trong `company/SETUP.md`, không để tới lúc chạy mới phát hiện.
5. **Tiền, tài khoản mới, và những gì không rút lại được luôn chờ người.** Xem mục "Luôn chờ anh" trong PIPELINE.md; không mức tự chủ nào bỏ qua được.
6. **Bí mật chỉ nằm trong file bí mật** (`company.sh secrets-path`, ngoài git, quyền 600). Trong `company/`, `lab/`, `apps/` chỉ ghi tên biến. Hook `secret-guard` chặn ghi giá trị vào workspace.

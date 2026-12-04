# Trụ sở điều khiển — kế hoạch triển khai

Đặc tả: [CONTROL-SPEC.md](CONTROL-SPEC.md). Nhánh tích hợp: `claude/hq-control`, nền = `claude/hr-staff` sau khi HR commit xong (rebase spec lên đó).

## Cách chạy

1. **T0 lõi** làm trước, một agent, trên `claude/hq-control` (tách file, Registry, móc CLI, `core.js`, mock, test lõi). T0 là nền cho mọi task, nên không chạy song song với gì.
2. Sau T0: **T1–T5 song song**, mỗi task một subagent trong **git worktree riêng** (`../izi-company-wt/<task>`, nhánh `hqc/<task>` tách từ `claude/hq-control` sau T0). Mỗi task chỉ sửa file mình sở hữu → merge không xung đột. Task tự commit trên nhánh mình (không push).
3. Điều phối merge lần lượt T1 → T5 (`--no-ff`), chạy `tests/run-all.sh` sau mỗi lần.
4. **T6 Nhân sự** (sau khi HR có trên nền) + **T7 tích hợp/tài liệu** làm ở phiên chính.
5. **Kiểm**: mock + headless 1440/390, company1 chỉ GET, grep bí mật. Rồi push, mở PR.

| Task | Nhánh | File sở hữu (dưới `plugins/izi-company/scripts/` trừ khi ghi khác) | SPEC | Test |
|---|---|---|---|---|
| **T0 Lõi** | `claude/hq-control` | `company.sh`, `hq.py`, `hq.html`, `hq-ui/{app.css,core.js,home.js}`, `tests/hq_mock.py`, `tests/company.test.sh`, `tests/hq.test.py`, `tests/run-all.sh`, `tests/fixtures/hq_api/state.json` | §1, §2 | `run-all.sh` |
| **T1 Ý tưởng** | `hqc/ideas` | `cs-ideas.sh`, `hq_ideas.py`, `hq-ui/ideas.js`, `tests/ideas.test.sh`, `tests/hq_ideas.test.py`, file/hàng **mới** trong `tests/fixtures/hq/workspace/lab*/`, `tests/fixtures/hq_api/idea*.json` | §3 | hai file test |
| **T2 Dev** | `hqc/dev` | `cs-dev.sh`, `hq_dev.py`, `hq-ui/dev.js`, `tests/dev.test.sh`, `tests/hq_dev.test.py`, file **mới** trong `tests/fixtures/hq/workspace/apps/demo/qa/`, `tests/fixtures/hq_api/dev*.json`, `tests/fixtures/hq_api/media/dev-*` | §4 | hai file test |
| **T3 Marketing** | `hqc/mkt` | `cs-mkt.sh`, `hq_mkt.py`, `hq-ui/mkt.js`, `tests/mkt.test.sh`, `tests/hq_mkt.test.py`, `tests/fixtures/hq/workspace/apps/demo/mkt/**`, `tests/fixtures/hq_api/mkt*.json`, `tests/fixtures/hq_api/media/mkt-*` | §5 | hai file test |
| **T4 Cài đặt + Nhật ký** | `hqc/settings` | `cs-config.sh`, `hq_settings.py`, `hq-ui/settings.js`, `hq-ui/history.js`, `tests/config.test.sh`, `tests/hq_settings.test.py`, `tests/fixtures/hq_api/{config,history,reports}.json` | §6 | hai file test |
| **T5 Chỉ mục + sao lưu** | `hqc/index` | `hq_index.py`, `cs-backup.sh`, `hq-ui/trends.js`, `hq-ui/backup.js`, `tests/backup.test.sh`, `tests/hq_index.test.py`, `tests/fixtures/hq_api/{trends,backup}.json` | §7 | hai file test |
| **T6 Nhân sự** | `claude/hq-control` | `hq_staff.py`, `hq-ui/staff.js`, `tests/hq_staff.test.py`, phần Nhân sự trong `hq-ui/home.js` | §8 | test |
| **T7 Tích hợp** | `claude/hq-control` | skill `company`, `company-setup`, `company-playbook/{FORMATS,PIPELINE}.md`, `README.md`, `plugin.json`, `marketplace.json`, vá chỗ nối | §9 | `run-all.sh`, `claude plugin validate .` |

Luật chung cho subagent T1–T5:
- Đọc CONTROL-SPEC §1–§2 (hợp đồng lõi) + mục của mình; đọc `core.js`, `hq.py` (Registry, tiện ích), `company.sh` (hàm lõi) — **không sửa** chúng. Thiếu gì ở lõi → ghi vào báo cáo, không tự vá.
- `company.test.sh` đã có hàm dựng workspace + `claude` giả: test mới `source` phần dùng chung qua `tests/lib.sh` (T0 tách ra) thay vì chép.
- Commit nhỏ, thông điệp tiếng Việt `hqc(<task>): …`, cuối có dòng `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Báo lại ≤25 dòng: file đã đổi, lệnh test + kết quả, lệch SPEC và lý do, việc cần lõi.

## Rủi ro

| Rủi ro | Xử lý |
|---|---|
| HR còn sửa `company.sh`/`hq.py`/`hq.html` | Chỉ bắt đầu T0 khi `claude/hr-staff` sạch (không còn thay đổi chưa commit ở 3 file đó); rebase spec lên đầu nhánh HR |
| Tách `hq.html` làm hỏng màn cũ | T0 chỉ di chuyển code, không viết lại; test cũ + chụp màn trước/sau so sánh |
| Hai task cùng thêm fixture | Mỗi task chỉ thêm file mới trong thư mục riêng (lab / apps/demo/qa / apps/demo/mkt) |
| `python3 -I` không thấy module cạnh `hq.py` | Registry tự `sys.path.insert(0, HERE)` |
| Sao lưu lộ bí mật | Chặn theo giá trị file bí mật + regex trước mỗi commit; repo bắt buộc private |
| Đụng company1 đang chạy | Kiểm chỉ GET, server riêng cổng khác; `backup init` làm sau cùng |

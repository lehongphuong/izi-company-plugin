# PLAN — triển khai SPEC công ty tự chủ

Hợp đồng chung: `docs/ceo/SPEC.md`. Mỗi task sở hữu một nhóm file riêng; không task nào sửa file của task khác. Sub agent không commit; điều phối commit từng task khi task báo xong (một commit mỗi task), rồi review chéo, test, bump version, push, mở PR.

| Task | Repo | File sở hữu | Nội dung (SPEC) | Kiểm |
|---|---|---|---|---|
| T1 CEO | izi-company | `skills/company/SKILL.md`, `skills/company-playbook/PIPELINE.md`, `skills/company-playbook/SKILL.md` | §1, §2 (CEO trả lời), §3–4 (chép vào PIPELINE), §5 (lúc nào mở ops/infra/brand), §6.3, §6.4 | đọc chéo |
| T2 Setup + định dạng | izi-company | `skills/company-playbook/ACCOUNTS.md`, `skills/company-playbook/FORMATS.md`, `skills/company-setup/SKILL.md` | §6.1, §6.2, §6.5, §6.6, §6.7 | đọc chéo |
| T3 Platform Ops | izi-company | `agents/ops.md`, `skills/ops/SKILL.md` | §3, §4, §5.1, §7 | đọc chéo |
| T4 Infra | izi-company | `agents/infra.md`, `skills/infra/SKILL.md` | §3, §4, §5.2, §7 | đọc chéo |
| T5 Brand/Social | izi-company | `agents/brand.md`, `skills/brand/SKILL.md` | §3, §4, §5.3 | đọc chéo |
| T6 Script + Trụ sở | izi-company | `scripts/company.sh`, `scripts/secret-guard.sh`, `scripts/hq.py`, `scripts/hq.html`, `scripts/tests/**` | §5 (tên việc), §5.4 `ledger`, §6.8, §6.9, §7 `secret-set` | `company.test.sh`, `hq.test.py`, `boss-msg.test.sh` |
| T7 izi-team | izi-team | mọi file trong repo izi-team-plugin nêu ở §8, gồm version | §2, §8 | test hook, `office` build + engine test |
| T8 izi-marketing | izi-marketing | mọi file trong repo izi-marketing-plugin nêu ở §9, gồm version | §2, §9 | test có sẵn của repo |
| T9 Chốt (điều phối) | izi-company | `plugin.json`, `marketplace.json`, `README.md` | version 0.2.0, README | — |
| T10 Review chéo | cả ba | (chỉ đọc) | §11.2: tên file, tên việc, tên mục CLAUDE.md, tên biến khớp SPEC | sửa lệch do task sở hữu |

Thứ tự: T1–T8 song song → commit từng cái khi xong → T9 → T10 (sửa lệch nếu có, commit "soát chéo") → chạy lại toàn bộ test → push ba nhánh `claude/ceo-autonomy` → ba PR.

Sau khi anh merge: `/plugin update` ba plugin → ở workspace chạy `/company-setup check` (nâng cấp workspace cũ theo §6.6) → `/company` một lượt: CEO xử lý H-012 (chọn trang tĩnh miễn phí + Ops tạo app record ASC), H-011, mở `company.brand`.

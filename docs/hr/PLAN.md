# PLAN — triển khai SPEC Bộ phận Nhân sự

Hợp đồng chung: `docs/hr/SPEC.md` (mục 2 là bảng tên chuẩn — mọi task dùng đúng). Mỗi task sở hữu một nhóm file riêng; không task nào sửa file của task khác. Sub agent không commit; điều phối commit từng task khi task báo xong (một commit mỗi task, chỉ `git add` đúng file của task), rồi soát chéo, test, bump version, push, PR, merge, cài lên máy.

| Task | File sở hữu (dưới `plugins/izi-company/` trừ khi ghi khác) | SPEC | Kiểm |
|---|---|---|---|
| T1 CEO | `skills/company/SKILL.md`, `skills/company-playbook/PIPELINE.md`, `skills/company-playbook/SKILL.md` | §1, §3, §8, §10 | đọc chéo với §2 |
| T2 Định dạng + setup | `skills/company-playbook/FORMATS.md`, `skills/company-playbook/ACCOUNTS.md`, `skills/company-setup/SKILL.md` | §4, §7.4 (init/preflight phía skill), §4.6 | đọc chéo |
| T3 HR | `agents/hr.md`, `skills/hr/SKILL.md` | §3, §5, §6.3, §6.4, §10 | đọc chéo |
| T4 Script | `scripts/company.sh`, `scripts/tests/company.test.sh` | §7 | `company.test.sh` |
| T5 Trụ sở | `scripts/hq.py`, `scripts/hq.html`, `scripts/tests/hq.test.py`, `scripts/tests/hq_mock.py`, `scripts/tests/fixtures/**` | §9 | `hq.test.py`, `hq_remote.test.py` |
| T6 izi-staff + content-editor | `plugins/izi-staff/**` (repo gốc) | §6 | `claude plugin validate plugins/izi-staff` |
| T7 Chốt (điều phối) | `.claude-plugin/marketplace.json`, `plugins/izi-company/.claude-plugin/plugin.json`, `README.md`, `docs/hr/**` | version izi-company 0.3.0, izi-staff 0.1.0 trong marketplace, README | `claude plugin validate .` |
| T8 Soát chéo | (chỉ đọc; sửa lệch do task sở hữu) | §12 | — |

Thứ tự:
1. T1–T6 song song → commit từng task khi xong.
2. T7.
3. T8 (một agent đọc độc lập SPEC + diff), sửa lệch → commit "soát chéo".
4. Chạy lại toàn bộ test + validate.
5. Push `claude/hr-staff` → PR (gồm cả PR #9 đã gộp) → squash? Không: merge commit để giữ lịch sử PR #9 → `gh pr merge --merge`.
6. Cài lên máy + triển khai N3 theo SPEC §11.

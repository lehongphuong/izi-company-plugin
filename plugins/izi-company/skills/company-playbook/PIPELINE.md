# Vòng đời một app và việc của điều phối ở từng trạng thái

```
lab/ (izi-scout)                         apps/<slug>/ (izi-team + izi-marketing)
scout ──G1──► spec ──► setup ──► build ──► qa ──► release ──► store-wait ──► live ──► d14 ──► d30 ──G6──► scaled | iterating | killed
              (t0 nếu bật)        └────────── marketing: pre ──────────┘  launch ──► live (tick hằng ngày, đóng tuần) ──┘
                                                                          └─ phản hồi người dùng → /team feedback → bản vá
```

`Giai đoạn` và `Marketing` là hai cột của `company/PORTFOLIO.md`. Chỉ điều phối công ty đổi hai cột này, và chỉ đổi khi điều kiện "Xong khi" bên dưới đã đúng theo số `company.sh status` in ra.

## Lệnh mở team con

Luôn qua `bash company/bin/company.sh run <app>.<việc> <thư mục> "<lệnh>"`. Tên app của việc ở `lab/` là `lab`. Việc nặng (`build`, `qa`, `release`, `feedback`) bị script giới hạn theo `MAX_BUILDS`; script trả `HẾT CHỖ` thì để lượt sau, không lách.

| Giai đoạn | Việc | Thư mục | Lệnh | Xong khi | Sang |
|---|---|---|---|---|---|
| (chưa có ý tưởng chờ) | `lab.scout` | `lab` | `/izi-scout:scout <track của CONFIG>` | `lab/scout/STATE.md` `NEED_HUMAN`, `BƯỚC: 5 chờ duyệt` | mở cổng **G1** trong INBOX |
| G1 đã duyệt | `lab.spec` | `lab` | `/izi-scout:scout IDEA-xxx` khi STATE còn ở bước 5; ý tưởng duyệt thêm sau đó → `/izi-scout:scout-spec IDEA-xxx` | có `lab/scout/handoff/IDEA-xxx/REQUIREMENTS.md` + `MARKETING_BRIEF.md` + `VALIDATION.md` | đọc dòng `Kết luận:` của VALIDATION (bảng dưới) |
| `setup` | (điều phối tự làm, không mở Claude) | — | xem "Dựng thư mục app" | thư mục app có `handoff/`, `CLAUDE.md`, `.git` | `build` + marketing `pre` |
| `setup` | `<app>.setup` | app | `/izi-team:team-setup` | job thoát 0 | (cùng lượt với trên) |
| `build` | `<app>.build` | app | `/izi-team:team-build auto no-release handoff/REQUIREMENTS.md` | `qa/STATE.md` `DONE` và `FEATURES.md` không còn `todo`/`in_progress`/`in_review`/`approved` | `qa` |
| `qa` | `<app>.qa` | app | `/izi-team:team no-release` | `qa/STATE.md` `DONE`, có `FINAL_REPORT.md`, bug còn mở trong mức fix = 0 | `release` (mặc định, không hỏi); mở cổng **G4** chỉ khi `CỔNG` có G4 |
| `release` | `<app>.release` | app | `/izi-team:team quick` (không `no-release`; mức phát hành nằm trong `CLAUDE.md` của app) | có `qa/release/RELEASE_NOTES.md` và STATE `DONE` | `store-wait`; marketing `launch` |
| `store-wait` | — | — | mỗi ngày giao `<app>.release` đọc trạng thái duyệt (skill `izi-release-store` nếu có, hoặc agent release) | store báo đã duyệt / đã lên | `live`, ghi `Phát hành: <ngày>` |
| `store-wait`, bị từ chối | `<app>.release` | app | chép lý do vào `qa/release/REJECTION.md` (anh dán hoặc release đọc được) rồi `/izi-team:team quick` | nộp lại xong | giữ `store-wait` |
| `live` | `<app>.feedback` | app | `/izi-team:team feedback` | STATE `DONE` | rồi `<app>.release` cho bản vá nếu có bug đã sửa |
| `live`, ngày phát hành + 14 | `lab.review` | `lab` | `/izi-scout:scout-review IDEA-xxx d14` | có `lab/scout/reviews/IDEA-xxx-D14.md` | ghi tóm tắt vào hồ sơ app |
| `live`, ngày phát hành + 30 | `lab.review` | `lab` | `/izi-scout:scout-review IDEA-xxx d30` | có file `-D30.md` | cổng **G6** |

**Vì sao `qa` là một giai đoạn riêng sau `build`.** `/team-build` chỉ test theo tiêu chí chấp nhận của yêu cầu: designer không chấm lại màn, QA không chạy checklist toàn hệ thống. Lượt `/team` riêng mới có QA đủ (chức năng, edge case, UI, UX), designer chấm giao diện, store-review soát luật store. Không bao giờ đi từ `build` thẳng sang `release`, kể cả khi `/team-build` đã báo `DONE` sạch bug.

**Marketing** (cột `Marketing`):

| Trạng thái | Việc | Lệnh | Khi nào |
|---|---|---|---|
| bắt đầu `build` | `<app>.mkt` | `/izi-marketing:mkt-setup` rồi, lượt sau, `/izi-marketing:mkt pre` | một lần |
| `mkt/STATE.md` `RUNNING` mà không có job | `<app>.mkt` | `/izi-marketing:mkt` | chạy tiếp vòng dở |
| `WAITING` | `<app>.mkttick` | `/izi-marketing:mkt tick` | mỗi ngày một lần (lượt đầu ngày) |
| `WAITING` và ngày trong dòng `Chờ:` đã tới | `<app>.mkt` | `/izi-marketing:mkt` | mở chuyến tuần mới |
| app sang `release` xong | `<app>.mkt` | `/izi-marketing:mkt launch` | một lần; `launch` → `live` plugin tự chuyển |
| app `killed` | `<app>.mkt` | `/izi-marketing:mkt stop` | một lần |

Kết luận của VALIDATION sau khi có bộ bàn giao:

| `Kết luận:` | Làm gì |
|---|---|
| `ĐỦ ĐỂ BUILD` | sang `setup` |
| `CẦN TEST NỘI DUNG` | `T0: bỏ qua` (mặc định) → sang `setup`, nội dung giai đoạn `pre` đóng vai trò phép thử; `T0: chạy trước` → ở `lab/`: `/izi-marketing:mkt-setup` giai đoạn `t0` rồi `/izi-marketing:mkt t0`; có `lab/mkt/T0_RESULT.md` → `/izi-scout:scout-spec IDEA-xxx` để validator kết luận lại; `Đạt = có` → `setup`, `không` → thẻ `parked`, lấy ý tưởng đã duyệt kế tiếp, báo trong báo cáo ngày |
| `CẦN TEST TRẢ PHÍ` | INBOX loại **G5** (chi tiền): kèm kế hoạch test và số tiền trong VALIDATION. Trong lúc chờ lấy ý tưởng đã duyệt kế tiếp |
| `KHÔNG ĐỦ` | thẻ `parked`, ghi DECISIONS, lấy ý tưởng kế tiếp |

## Dựng thư mục app (giai đoạn `setup`, điều phối tự làm bằng Bash)

1. `slug` = tên app trong thẻ, chữ thường, gạch nối. `mkdir -p apps/<slug>/handoff && cp lab/scout/handoff/IDEA-xxx/*.md apps/<slug>/handoff/`.
2. CONFIG có `BASE_SOURCE` → chép base vào `apps/<slug>/` trước (không chép `.git`). Rồi `git init` nếu chưa có.
3. Ghi `apps/<slug>/CLAUDE.md` theo mẫu "CLAUDE.md của app" trong FORMATS.md, điền từ `company/CONFIG.md` và thẻ ý tưởng.
4. Thêm dòng vào `company/PORTFOLIO.md`, tạo `company/apps/<slug>.md`, ghi dòng `Dự án: <đường dẫn tuyệt đối>` vào đầu thẻ `lab/scout/ideas/IDEA-xxx-*.md` (dòng này `/scout-review` cần; đây là ngoại lệ duy nhất công ty ghi vào `scout/`).
5. Tạo việc người thật một-lần-mỗi-app trong INBOX (loại **H**, xem ACCOUNTS.md mục "Mỗi app một lần"): tạo app trên Play Console, nối kênh mạng xã hội vào Post for Me. Các việc này không chặn `build`; chúng chặn `release` và việc tự đăng bài, nên báo ngay từ ngày đầu.

## Cổng duyệt

`CỔNG` trong CONFIG liệt kê cổng đang bật. Cổng tắt = điều phối tự quyết theo cột "Tự quyết" và ghi DECISIONS.

| Cổng | Câu hỏi | Điều phối đưa anh xem | Tự quyết khi tắt |
|---|---|---|---|
| G1 | Làm ý tưởng nào? | 3 thẻ KEEP điểm cao nhất: tên, một câu, điểm, nỗi đau kèm số trích dẫn, đối thủ và doanh thu, lý do mạnh nhất để KHÔNG làm, kết luận validator | không tắt được ở app đầu tiên; từ app thứ hai: lấy thẻ KEEP ≥ `ĐIỂM TỰ DUYỆT` |
| G4 (mặc định tắt) | Nộp store? | FINAL_REPORT rút gọn, bug còn mở ngoài mức fix, kết quả store-review, mức phát hành | nộp theo `PHÁT HÀNH` trong CONFIG, ghi DECISIONS và báo trong báo cáo ngày kèm phiên bản và mức phát hành |
| G5 | Chi tiền? | khoản, số tiền, kỳ vọng, mốc dừng | **không tắt được** |
| G6 | Ngày 30: mở rộng, sửa hay dừng? | bảng dự đoán so với thực tế của `/scout-review`, đề xuất của nó | `SỬA` → giao `/team` với yêu cầu thay đổi; `DỪNG` và `MỞ RỘNG` vẫn chờ anh |

Việc loại **H** (team con `NEED_HUMAN`): chép nguyên `Lý do` và `Cần làm`, kèm app và team. Trước khi làm phiền anh, thử tự gỡ theo bảng:

| Team con hỏi | Điều phối làm |
|---|---|
| mkt: duyệt thông điệp tuần 1 | chọn phương án strategist khuyên, ghi DECISIONS, chạy lại `/izi-marketing:mkt` |
| mkt: bài `held` chờ duyệt (chạm giá, đối thủ, y tế/tài chính) | gom vào INBOX một mục cho cả lô, không chặn vòng |
| mkt: tín hiệu đỏ (3 tuần số không tăng…) | INBOX kèm hai lựa chọn và số; trong lúc chờ marketing vẫn tick |
| team: còn bug ngoài mức fix | theo `MỨC FIX` trong CONFIG, không hỏi |
| team: bug retest fail 3 lần, quá 8 vòng | INBOX, kèm mã bug và file bug |
| team: thiếu khoá/keystore/tài khoản store | INBOX loại H, trỏ đúng mục trong ACCOUNTS.md |
| scout: không có thẻ KEEP nào | chạy vòng mới với track khác hoặc ngách khác trong CONFIG; hai vòng liền không có → INBOX |
| bất kỳ: token hết hạn, tài khoản bị hạn chế | INBOX ngay, gửi Lark ngay (không đợi báo cáo ngày) |

## Luôn chờ anh, ở mọi mức tự chủ

- Chi tiền dưới mọi hình thức: quảng cáo, KOC, mua công cụ, nâng gói dịch vụ, tên miền.
- Tạo tài khoản mới trên dịch vụ cần số điện thoại, giấy tờ, thẻ, hoặc có điều khoản cấm đăng ký tự động.
- Đăng vào nhóm/diễn đàn của người khác (marketing chỉ soạn vào `mkt/community/QUEUE.md`).
- Dừng hẳn một app đã có người dùng; gỡ app khỏi store.
- Bất cứ thứ gì đụng `server-live` của dự án khác, hoặc tài khoản không thuộc team đã khai trong ACCOUNTS.md.

## Giữ dòng chảy

- **Nạp ý tưởng**: số app đang ở `setup`…`store-wait` < `MAX_APPS` và không còn thẻ `approved` chờ → mở `lab.scout` (không quá một vòng mỗi `SCOUT_MỖI` ngày). App đầu tiên chưa `live` thì không mở vòng scout mới, trừ khi anh bảo.
- **Việc chết**: job `STALE` → `company.sh stop <job>` rồi mở lại đúng lệnh cũ (ba team đều đọc STATE chạy tiếp). Job `EXITED` khác 0 mà STATE con vẫn `RUNNING` → mở lại; cùng một việc chết 3 lần trong một ngày → INBOX kèm 10 dòng cuối log, thôi mở lại.
- **Không chờ trong phiên**: mở việc xong là xong lượt. Lượt sau (launchd) đọc kết quả. Cấm `sleep`, cấm vòng lặp đợi file.
- **Một lượt không quá 6 việc mới**, ưu tiên: gỡ việc chết → việc đang chặn app gần phát hành nhất → marketing tick → scout.

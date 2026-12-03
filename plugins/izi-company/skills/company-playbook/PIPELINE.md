# Vòng đời một app và việc của điều phối ở từng trạng thái

```
lab/ (izi-scout)                         apps/<slug>/ (izi-team + izi-marketing)
scout ──G1──► spec ──► setup ──► build ──► qa ──► release ──► store-wait ──► live ──► d14 ──► d30 ──G6──► scaled | iterating | killed
              (t0 nếu bật)        └────────── marketing: pre ──────────┘  launch ──► live (tick hằng ngày, đóng tuần) ──┘
                                                                          └─ phản hồi người dùng → /team feedback → bản vá
```

`Giai đoạn` và `Marketing` là hai cột của `company/PORTFOLIO.md`. Chỉ điều phối công ty đổi hai cột này, và chỉ đổi khi điều kiện "Xong khi" bên dưới đã đúng theo số `company.sh status` in ra.

## Lệnh mở team con

Luôn qua `bash company/bin/company.sh run <app>.<việc> <thư mục> "<lệnh>"`. Tên app của việc ở một lab là tên thư mục lab (`lab`, `lab-ads`…).

**Mỗi track một lab.** izi-scout giữ một STATE cho mỗi thư mục, nên hai track chạy song song phải ở hai thư mục: track đầu trong `TRACK` của CONFIG dùng `lab/`, mỗi track sau dùng `lab-<track>/` (chép `lab/CLAUDE.md`, `lab/.claude/`, ghi `scout/CONFIG.md` riêng với `TRACK` và `THỊ TRƯỜNG` của track đó). `company.sh status` in mọi lab. Trong `company/` gọi thẻ kèm lab khi có hơn một lab: `ads:IDEA-007`. Các dòng `lab` trong bảng dưới áp dụng cho từng lab. Việc nặng (`build`, `qa`, `release`, `feedback`) bị script giới hạn theo `MAX_BUILDS`; script trả `HẾT CHỖ` thì để lượt sau, không lách.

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
| `CẦN TEST TRẢ PHÍ` | INBOX loại **G5** (chi tiền): kèm kế hoạch test và số tiền trong VALIDATION, và lựa chọn "bỏ qua test, build luôn" khi `NGÂN SÁCH UA` là 0. Trong lúc chờ lấy ý tưởng đã duyệt kế tiếp |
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
| scout: không có thẻ KEEP nào (`DONE` hoặc `NEED_HUMAN` mà 0 thẻ `validated`) | xem "Scout không ra ý tưởng" bên dưới |
| bất kỳ: token hết hạn, tài khoản bị hạn chế | INBOX ngay, gửi Lark ngay (không đợi báo cáo ngày) |

## Scout không ra ý tưởng

Vòng scout kết thúc mà không có thẻ KEEP là chuyện thường; xử lý theo đúng thứ tự, không chế cách khác:

1. **Tự xoay, không hỏi** (tới `SCOUT_TỰ_XOAY` vòng 0 KEEP liền nhau mỗi lab, mặc định 3; đây là ngoại lệ của `SCOUT_MỖI`). Mỗi lần một bước, theo thứ tự, ghi DECISIONS:
   - lab có thẻ `PARK` ≥ 55 điểm chưa có `handoff/IDEA-xxx/VALIDATION.md` → `<lab>.spec` chạy `/izi-scout:scout-spec IDEA-xxx` kèm câu "chỉ chạy validator, chưa viết bàn giao" cho thẻ cao điểm nhất (kiểm chứng không tốn tiền, không cần hỏi). Kết luận `ĐỦ ĐỂ BUILD` hoặc `CẦN TEST NỘI DUNG` → mở cổng **G1** với thẻ đó;
   - không thì ghi các ngách vừa bị KILL vào dòng `LOẠI THÊM` của `scout/CONFIG.md` lab đó (ngoại lệ thứ hai công ty được ghi vào `scout/`), đổi `THỊ TRƯỜNG` sang nhóm nước chưa thử của track, rồi mở lại `<lab>.scout`;
   - `TRACK` của công ty còn track chưa có lab → dựng `lab-<track>/` và mở vòng đầu cho nó song song.
2. **Hết lượt tự xoay** (đủ `SCOUT_TỰ_XOAY` vòng liền 0 KEEP ở một lab): dừng mở vòng cho lab đó, một mục INBOX loại **H** với đủ bốn lựa chọn và số từ `status` (3 thẻ điểm cao nhất mỗi lab):
   a) đổi track hoặc thị trường (ghi rõ track nào còn chưa thử);
   b) anh chỉ một ngách hoặc đưa ý tưởng thô → `<lab>.spec` chạy `/izi-scout:scout-spec "<mô tả>"`, hoặc `<lab>.scout` chạy `/izi-scout:scout <track> <mô tả ngách>`;
   c) ép một thẻ đã kiểm chứng đi tiếp dù chưa KEEP → `<lab>.spec` chạy `/izi-scout:scout-spec IDEA-xxx`;
   d) nới ràng buộc đang bóp điểm: bật Sensor Tower/AppMagic (tiêu chí "có tiền trong ngách" chỉ chấm đủ điểm với số đo được), tăng `MVP TỐI ĐA`, hoặc cho `NGÂN SÁCH UA` khác 0.
   Trong mục ghi rõ tiêu chí nào kéo điểm xuống nhiều nhất ở các thẻ đầu bảng (đọc mục `## Chấm điểm` của tối đa 3 thẻ đó: đây là ngoại lệ được đọc file của scout).
3. Sau khi anh trả lời, mỗi lựa chọn chỉ mở đúng một việc; kết quả vẫn 0 KEEP thì quay lại bước 2, không tự mở thêm.

## Anh để lâu không trả lời

`TỰ_CHỌN_SAU` trong CONFIG (giờ; `0` = luôn chờ anh). Mục loại **H** còn `[MỞ]`, chưa có dòng `→ Trả lời`, chờ quá số giờ đó → script gọi một lượt điều phối và in dòng `== TỰ CHỌN: …` trong `status`. Mỗi mục chỉ được xét một lần; mỗi ngày tối đa `TỰ_CHỌN_MỖI_NGÀY` mục (mặc định 3) để vòng "tự chọn → vẫn 0 KEEP → mục mới → tự chọn" không chạy suốt ngày.

Với mỗi mục được xét:
1. Lấy phương án ở dòng `Em khuyên:`. Phương án đó cần anh làm tay (chỉ ngách, đưa ý tưởng, gửi số liệu, đăng nhập, chi tiền, tạo tài khoản) → lấy phương án dự phòng ghi trong cùng dòng (`Không có ngách thì a`). Không có dự phòng tự làm được → không chọn, ghi lý do dưới mục, để `[MỞ]`.
2. Không bao giờ tự chọn thay anh: mục loại **G** (cổng), bất cứ thứ gì trong "Luôn chờ anh", phương án dừng hẳn một app đã có người dùng.
3. Chọn được → làm đúng như anh trả lời phương án đó (Bước 2 của skill, luật "Scout không ra ý tưởng" bước 3: mỗi lựa chọn mở đúng một việc), đổi tiêu đề thành `[XONG <ngày>: em tự chọn <x> sau <N>h anh chưa trả lời]`, ghi DECISIONS với `Ai` = `điều phối (tự chọn)`, và báo trong báo cáo ngày ở mục "Điều phối đã tự quyết hôm nay" để anh đảo lại được.
4. Phương án dẫn tới cổng đang bật (vd ép thẻ đi spec → G1) thì việc vẫn dừng ở cổng đó như thường.

## Luôn chờ anh, ở mọi mức tự chủ

- Chi tiền dưới mọi hình thức: quảng cáo, KOC, mua công cụ, nâng gói dịch vụ, tên miền.
- Tạo tài khoản mới trên dịch vụ cần số điện thoại, giấy tờ, thẻ, hoặc có điều khoản cấm đăng ký tự động.
- Đăng vào nhóm/diễn đàn của người khác (marketing chỉ soạn vào `mkt/community/QUEUE.md`).
- Dừng hẳn một app đã có người dùng; gỡ app khỏi store.
- Bất cứ thứ gì đụng `server-live` của dự án khác, hoặc tài khoản không thuộc team đã khai trong ACCOUNTS.md.

## Anh can thiệp từ Trụ sở

Trang Trụ sở (`company.sh hq start`, `http://127.0.0.1:7710/`) gọi đúng các lệnh `company.sh` dưới đây, nên điều phối gặp lại dấu vết của chúng trong file:

| Anh bấm | Lệnh | Dấu vết điều phối thấy |
|---|---|---|
| chọn lựa chọn / trả lời tự do một mục INBOX | `answer <mã> "<trả lời>"` rồi `kick` | dòng `→ Trả lời:` dưới mục; một lượt điều phối chạy ngay |
| Tạm dừng / Chạy tiếp | `pause anh` / `resume anh` | `STATUS`, dòng Nhật ký, dòng DECISIONS |
| Chạy lượt ngay | `kick` (= `tick --force` chạy nền) | lượt điều phối mới |
| Dừng / Mở lại một việc | `stop <việc>` / `restart <việc>` | `.jobs/<việc>.exit` = 143; việc mở lại |
| Nhắn team · chèn vào phiên | `msg <việc> inject "…"` | hook `boss-msg.sh` đưa lời nhắn vào phiên đang chạy; `.jobs/<việc>.msgs.done` ghi lúc giao |
| Nhắn team · dừng rồi chạy tiếp | `msg <việc> resume "…"` | việc được mở lại bằng `claude --resume <sid>` kèm lời nhắn |
| Nhắn team · để cho lượt sau | `msg <việc> next "…"` | mục `[MỞ]` trong `company/ORDERS.md` (Bước 2 của skill xử lý) |

Mọi lời nhắn đều có một dòng DECISIONS (`Ai` = `anh`). Lời nhắn chỉ là chỉ đạo về cách làm: không mở cổng nào, không thay cho câu trả lời ở cổng đang bật.

## Giữ dòng chảy

- **Nạp ý tưởng**: số app đang ở `setup`…`store-wait` < `MAX_APPS` và không còn thẻ `approved` chờ → mở `<lab>.scout` cho từng lab (không quá một vòng mỗi `SCOUT_MỖI` ngày mỗi lab, trừ ngoại lệ ở "Scout không ra ý tưởng" và khi anh bảo). App đầu tiên chưa `live` thì không mở vòng scout mới, trừ khi anh bảo.
- **Việc chết**: job `EXITED` khác 0 → trước khi mở lại, đọc 5 dòng cuối log (`tail -5 <log>`): lỗi cấu hình (sai model, sai cờ, thiếu plugin) thì sửa nguyên nhân rồi mới mở lại, và báo theo luật "Sửa lỗi của chính hệ thống". Job `STALE` → `company.sh restart <job>` (dừng rồi mở lại đúng lệnh cũ; ba team đều đọc STATE chạy tiếp). Job `EXITED` khác 0 mà STATE con vẫn `RUNNING` → `company.sh restart <job>`; cùng một việc chết 3 lần trong một ngày → INBOX kèm 10 dòng cuối log, thôi mở lại.
- **Không chờ trong phiên**: mở việc xong là xong lượt. Lượt sau (launchd) đọc kết quả. Cấm `sleep`, cấm vòng lặp đợi file.
- **Một lượt không quá 6 việc mới**, ưu tiên: gỡ việc chết → việc đang chặn app gần phát hành nhất → marketing tick → scout.

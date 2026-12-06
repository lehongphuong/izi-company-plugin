# Vòng đời một app và việc của CEO ở từng trạng thái

```
lab/ (izi-scout)                         apps/<slug>/ (izi-team + izi-marketing)
scout ──G1──► spec ──► setup ──► build ──► qa ──► release ──► store-wait ──► live ──► d14 ──► d30 ──G6──► scaled | iterating | killed
              (t0 nếu bật)        └────────── marketing: pre ──────────┘  launch ──► live (tick hằng ngày, đóng tuần) ──┘
                                                                          └─ phản hồi người dùng → /team feedback → bản vá
```

`Giai đoạn` và `Marketing` là hai cột của `company/PORTFOLIO.md`. Chỉ CEO (điều phối công ty) đổi hai cột này, và chỉ đổi khi điều kiện "Xong khi" bên dưới đã đúng theo số `company.sh status` in ra.

**Vai của công ty.** CEO = skill `/company`: quyết và điều phối, không làm việc của team, không tự viết agent, không sửa plugin. Platform Ops (`/izi-company:ops`), Infra (`/izi-company:infra`), Brand/Social (`/izi-company:brand`) = việc nền của izi-company, làm trên tài khoản đã đăng nhập theo "Quyền tự làm". HR (`/izi-company:hr`, việc `company.hr`) = tuyển agent mới khi thiếu người làm (mục "Thiếu người làm (HR)"); nhân viên tuyển xong là agent `izi-staff:<vai>`, giao bằng việc `<app>.<vai>`, danh sách ở `company/STAFF.md`. Finance = `company/LEDGER.md`, CEO ghi (mục "Sổ chi"). Anh chỉ duyệt ý tưởng (G1), chi tiền (G5), tuyển agent mới (G7) và dừng hẳn app đã có người dùng (G6 nhánh `DỪNG`); mọi thứ khác CEO quyết ngay trong lượt.

## Lệnh mở team con

Luôn qua `bash company/bin/company.sh run <app>.<việc> <thư mục> "<lệnh>"`. Tên app của việc ở một lab là tên thư mục lab (`lab`, `lab-ads`…); việc cấp công ty dùng app `company`, chạy ở gốc workspace (`company.brand`, `company.hr`). `ops`, `infra`, `brand`, `hr` và việc nhân viên `<app>.<vai>` không phải việc nặng (không tính `MAX_BUILDS`).

**Mỗi track một lab.** izi-scout giữ một STATE cho mỗi thư mục, nên hai track chạy song song phải ở hai thư mục: track đầu trong `TRACK` của CONFIG dùng `lab/`, mỗi track sau dùng `lab-<track>/` (chép `lab/CLAUDE.md`, `lab/.claude/`, ghi `scout/CONFIG.md` riêng với `TRACK` và `THỊ TRƯỜNG` của track đó). `company.sh status` in mọi lab. Trong `company/` gọi thẻ kèm lab khi có hơn một lab: `ads:IDEA-007`. Các dòng `lab` trong bảng dưới áp dụng cho từng lab. Việc nặng (`build`, `qa`, `release`, `feedback`) bị script giới hạn theo `MAX_BUILDS`; script trả `HẾT CHỖ` thì để lượt sau, không lách.

| Giai đoạn | Việc | Thư mục | Lệnh | Xong khi | Sang |
|---|---|---|---|---|---|
| (chưa có ý tưởng chờ) | `lab.scout` | `lab` | `/izi-scout:scout <track của CONFIG>` | `lab/scout/STATE.md` `NEED_HUMAN`, `BƯỚC: 5 chờ duyệt` | mở cổng **G1** trong INBOX |
| G1 đã duyệt | `lab.spec` | `lab` | `/izi-scout:scout IDEA-xxx` khi STATE còn ở bước 5; ý tưởng duyệt thêm sau đó → `/izi-scout:scout-spec IDEA-xxx` | có `lab/scout/handoff/IDEA-xxx/REQUIREMENTS.md` + `MARKETING_BRIEF.md` + `VALIDATION.md` | đọc dòng `Kết luận:` của VALIDATION (bảng dưới) |
| `setup` | (CEO tự làm, không mở Claude) | — | xem "Dựng thư mục app" | thư mục app có `handoff/`, `CLAUDE.md`, `.git` | `build` + marketing `pre`; cùng lượt mở `setup`, `ops`, `infra` (+ `brand`) |
| `setup` | `<app>.setup` | app | `/izi-team:team-setup` | job thoát 0 | (cùng lượt với trên) |
| `setup` | `<app>.ops` | app | `/izi-company:ops <slug>` (thêm mã việc, vd `asc.app play.sa`, để làm lại riêng việc đó) | có `handoff/OPS.md`, mọi dòng `xong`/`đã có`/`bỏ`/`vướng TAY` | (cùng lượt; không chặn `build`) |
| `setup` | `<app>.infra` | app | `/izi-company:infra <slug>` | `handoff/INFRA.md` có dòng `Kiểm lần cuối: <ngày>` (chỉ Infra ghi) | (cùng lượt; không chặn `build`) |
| `setup` | `<app>.brand` | app | `/izi-company:brand <slug>` | job thoát 0 | mọi app khi `BRAND_MODE` ≠ `chung` (skill tự chọn bộ kênh: `chung`, `tt:<nước>` hoặc bộ riêng, rồi ghi bảng "App → bộ kênh" — thiếu dòng này thì marketing không biết đăng kênh nào); chạy lại sau khi anh xong mục "tạo tài khoản cho bộ …"; brand thoát mà `handoff/OPS.md` dòng `pfm.channels` còn `chưa xong` (`chờ brand`) → mở `<app>.ops pfm.channels` CEO **không** bỏ một kênh của bộ nền (Facebook Page, YouTube, Instagram, Threads, TikTok) chỉ để tránh việc tay tạo tài khoản: Brand tự tạo kênh con/Instagram, nền tảng cần đăng ký thì một dòng TAY kèm SIGNUP.md (email `social.<DEPLOY_DOMAIN>`, vài phút) — trong lúc chờ marketing đăng kênh đã có |
| (công ty) | `company.brand` | `.` (gốc workspace) | `/izi-company:brand` | có `company/BRAND.md` | lượt đầu sau setup khi chưa có `company/BRAND.md`; rồi mỗi 30 ngày (`git log -1 --format=%cs company/BRAND.md`) |
| (công ty), thiếu người làm | `company.hr` | `.` (gốc workspace) | `/izi-company:hr need "<nhu cầu>" --app <slug> --from <nguồn>` · `onboard REQ-<nnn> ["<ghi chú>"]` · `review NV-<nnn> <việc>` · `revise NV-<nnn> "<lý do>"` | job thoát 0, dòng `HR:`/`ĐÃ TUYỂN`/`CHÍNH THỨC`/`ĐỀ XUẤT` cuối log | mục "Thiếu người làm (HR)" |
| bất kỳ, có nhân viên làm được | `<app>.<vai>` | app (việc cấp công ty: app `company`, thư mục `.`) | `/izi-staff:<vai> <tham số>` (thử việc: đúng lệnh ở mục "Việc thử việc" của REQ) | `handoff/STAFF-<vai>.md` `Trạng thái: xong` | `company.hr review` (mục "Thiếu người làm (HR)") |
| `build` | `<app>.build` | app | `/izi-team:team-build auto no-release handoff/REQUIREMENTS.md` | `qa/STATE.md` `DONE` và `FEATURES.md` không còn `todo`/`in_progress`/`in_review`/`approved` | `qa` |
| `qa` | `<app>.qa` | app | `/izi-team:team no-release` | `qa/STATE.md` `DONE`, có `FINAL_REPORT.md`, bug còn mở trong mức fix = 0 | `release` (mặc định, không hỏi); mở cổng **G4** chỉ khi `CỔNG` có G4 |
| `release` | `<app>.release` | app | `/izi-team:team quick` (không `no-release`; mức phát hành nằm trong `CLAUDE.md` của app) | có `qa/release/RELEASE_NOTES.md`, STATE `DONE`, và `handoff/OPS.md` không còn `asc.app`/`play.app` chưa xong (vướng TAY thì release vẫn chạy tới bước làm được) | `store-wait`; marketing `launch` |
| `store-wait` | — | — | mỗi ngày giao `<app>.release` đọc trạng thái duyệt (skill `izi-release-store` nếu có, hoặc agent release) | store báo đã duyệt / đã lên | `live`, ghi `Phát hành: <ngày>` |
| `store-wait`, bị từ chối | `<app>.release` | app | chép lý do vào `qa/release/REJECTION.md` (anh dán hoặc release đọc được) rồi `/izi-team:team quick` | nộp lại xong | giữ `store-wait` |
| `live` | `<app>.feedback` | app | `/izi-team:team feedback` | STATE `DONE` | rồi `<app>.release` cho bản vá nếu có bug đã sửa |
| `live`, ngày phát hành + 14 | `lab.review` | `lab` | `/izi-scout:scout-review IDEA-xxx d14` | có `lab/scout/reviews/IDEA-xxx-D14.md` | ghi tóm tắt vào hồ sơ app |
| `live`, ngày phát hành + 30 | `lab.review` | `lab` | `/izi-scout:scout-review IDEA-xxx d30` | có file `-D30.md` | **G6** theo "Cổng duyệt": CEO tự quyết `SỬA`/`MỞ RỘNG`, chỉ `DỪNG` app có người dùng mới hỏi anh |

**Vì sao `qa` là một giai đoạn riêng sau `build`.** `/team-build` chỉ test theo tiêu chí chấp nhận của yêu cầu: designer không chấm lại màn, QA không chạy checklist toàn hệ thống. Lượt `/team` riêng mới có QA đủ (chức năng, edge case, UI, UX), designer chấm giao diện, store-review soát luật store. Không bao giờ đi từ `build` thẳng sang `release`, kể cả khi `/team-build` đã báo `DONE` sạch bug.

**Ngày ra mắt dự kiến** (một nguồn: dòng `Ra mắt dự kiến` trong hồ sơ app; CEO chép sang `NGÀY RA MẮT` của `mkt/STATE.md` cùng lượt). App build bằng agent: yêu cầu → app chạy được mất 1–2 ngày (geomsu-jlpt, vao-ca), nên không đặt ngày ra mắt theo tuần:
- vào `setup`: hôm nay + 4 ngày;
- `build` thoát DONE: ngày đó + 2 ngày (qa ~1 ngày, release nộp store);
- `release` nộp store xong: ngày nộp + 1 ngày (iOS duyệt thường ≤24–48 giờ); store báo đã lên → `Phát hành: <ngày>`.
Mỗi lần dời: sửa hồ sơ app và `mkt/STATE.md` `NGÀY RA MẮT`, ghi một dòng nhật ký STATE. Không bao giờ dời ra xa hơn chỉ vì `MVP TỐI ĐA` còn dư.

**Marketing** (cột `Marketing`):

| Trạng thái | Việc | Lệnh | Khi nào |
|---|---|---|---|
| bắt đầu `build` | `<app>.mkt` | `/izi-marketing:mkt-setup` rồi, lượt sau, `/izi-marketing:mkt pre` | một lần |
| `mkt/STATE.md` `RUNNING` mà không có job | `<app>.mkt` | `/izi-marketing:mkt` | chạy tiếp vòng dở |
| `WAITING` | `<app>.mkttick` | `/izi-marketing:mkt tick` | mỗi ngày một lần (lượt đầu ngày) |
| `WAITING` và ngày trong dòng `Chờ:` đã tới | `<app>.mkt` | `/izi-marketing:mkt` | mở chuyến tuần mới |
| app sang `release` xong | `<app>.mkt` | `/izi-marketing:mkt launch` | một lần; `launch` → `live` plugin tự chuyển |
| app `killed` | `<app>.mkt` | `/izi-marketing:mkt stop` | một lần |

`handoff/OPS.md` còn `pfm.key`/`pfm.channels` chưa xong thì marketing vẫn chạy: publisher đăng các kênh đã nối, kênh chưa nối để bài ở `approved`.

Kết luận của VALIDATION sau khi có bộ bàn giao:

| `Kết luận:` | Làm gì |
|---|---|
| `ĐỦ ĐỂ BUILD` | sang `setup` |
| `CẦN TEST NỘI DUNG` | `T0: bỏ qua` (mặc định) → sang `setup`, nội dung giai đoạn `pre` đóng vai trò phép thử; `T0: chạy trước` → ở `lab/`: `/izi-marketing:mkt-setup` giai đoạn `t0` rồi `/izi-marketing:mkt t0`; có `lab/mkt/T0_RESULT.md` → `/izi-scout:scout-spec IDEA-xxx` để validator kết luận lại; CEO quyết theo kết quả (ý tưởng đã qua G1, không G1 lần hai): `Đạt = có` → `setup`, `không` → thẻ `parked`, ghi DECISIONS, lấy ý tưởng đã duyệt kế tiếp, báo trong báo cáo ngày |
| `CẦN TEST TRẢ PHÍ` | INBOX loại **G5** (chi tiền): kèm kế hoạch test và số tiền trong VALIDATION, và lựa chọn "bỏ qua test, build luôn" khi `NGÂN SÁCH UA` là 0. Trong lúc chờ lấy ý tưởng đã duyệt kế tiếp |
| `KHÔNG ĐỦ` | thẻ `parked`, ghi DECISIONS, lấy ý tưởng kế tiếp |

## Dựng thư mục app (giai đoạn `setup`, CEO tự làm bằng Bash)

1. `slug` = tên app trong thẻ, chữ thường, gạch nối. `mkdir -p apps/<slug>/handoff && cp lab/scout/handoff/IDEA-xxx/*.md apps/<slug>/handoff/`.
2. CONFIG có `BASE_SOURCE` → chép base vào `apps/<slug>/` trước (không chép `.git`). Rồi `git init` nếu chưa có.
3. Ghi `apps/<slug>/CLAUDE.md` theo mẫu "CLAUDE.md của app" trong FORMATS.md, điền từ `company/CONFIG.md` và thẻ ý tưởng; có đủ hai mục `## Quyền tự làm (izi-company)` và `## Quyết định của CEO (izi-company)`.
4. Thêm dòng vào `company/PORTFOLIO.md`, tạo `company/apps/<slug>.md`, ghi dòng `Dự án: <đường dẫn tuyệt đối>` vào đầu thẻ `lab/scout/ideas/IDEA-xxx-*.md` (dòng này `/scout-review` cần; đây là ngoại lệ duy nhất công ty ghi vào `scout/`).
5. Cùng lượt mở `<app>.setup`, `<app>.ops`, `<app>.infra` (và `<app>.brand` — bảng trên). Ops tạo app record ASC/Play, khoá, nối kênh; Infra soát hạ tầng và dựng trang tĩnh. Không tạo mục INBOX ở bước này: việc nào vướng tay người thì ops/infra/brand báo về, CEO gom ở Bước 3 của skill (một mục H mỗi app).

## Cổng duyệt

`CỔNG` trong CONFIG liệt kê cổng đang bật, mặc định `G1, G5`; G5 và G7 luôn bật. Cổng tắt = CEO tự quyết theo cột "Tự quyết" và ghi DECISIONS.

| Cổng | Câu hỏi | CEO đưa anh xem | Tự quyết khi tắt |
|---|---|---|---|
| G1 | Làm ý tưởng nào? | 3 thẻ KEEP điểm cao nhất: tên, một câu, điểm, nỗi đau kèm số trích dẫn, đối thủ và doanh thu, lý do mạnh nhất để KHÔNG làm, kết luận validator | không tắt được ở app đầu tiên; từ app thứ hai: lấy thẻ KEEP ≥ `ĐIỂM TỰ DUYỆT` |
| G4 (mặc định tắt) | Nộp store? | FINAL_REPORT rút gọn, bug còn mở ngoài mức fix, kết quả store-review, mức phát hành | nộp theo `PHÁT HÀNH` trong CONFIG, ghi DECISIONS và báo trong báo cáo ngày kèm phiên bản và mức phát hành |
| G5 | Chi tiền? | khoản, số tiền, kỳ vọng, mốc dừng, **còn lại sau khoản này** (`company.sh ledger`) | **không tắt được** |
| G6 (chỉ nhánh `DỪNG`) | Ngày 30: dừng hẳn app đã có người dùng thật (đã có bản công khai trên store — `Phát hành:` trong hồ sơ app)? | bảng dự đoán so với thực tế của `/scout-review`, đề xuất của nó, lượt cài | `SỬA` → `<app>.qa` với yêu cầu thay đổi; `MỞ RỘNG` → `scaled` (khoản chi kèm theo → G5; app đang dùng bộ `chung`/`tt:<nước>` mà ngách khác hẳn các app cùng bộ → CEO thêm `Kênh riêng: có` vào hồ sơ app rồi mở `<app>.brand`); `DỪNG` app chưa có lượt cài thật → `killed`. Chỉ `DỪNG` app có người dùng mới hỏi anh, dù `CỔNG` có ghi G6 hay không |
| G7 | Tuyển agent mới? | nhu cầu, agent đã soát, JD 2 dòng (làm / không làm), kết quả phỏng vấn, chi phí, rủi ro (mẫu G7 trong FORMATS.md, chi tiết ở `company/hr/REQ-<nnn>.md`) | **không tắt được**, dù `CỔNG` có ghi G7 hay không |

## Team con hỏi (`NEED_HUMAN`)

Team con chạy dưới công ty ghi khối này vào STATE; `company.sh status` in lại:
```
STATUS: NEED_HUMAN
Lý do: <một câu>
Cần làm: <việc>
Loại: QUYẾT | TAY
Phương án: a) <…> · b) <…> · c) <…>        (bắt buộc khi QUYẾT)
Khuyên: <chữ cái> — <vì sao>
Dự phòng: <chữ cái tự làm được>             (bắt buộc khi TAY)
Lúc: <YYYY-MM-DD HH:MM>                      (giờ ghi NEED_HUMAN)
```
- `QUYẾT` = chọn giữa các cách làm (bỏ tính năng, đổi copy, chọn hosting miễn phí, bỏ một kênh, nới phạm vi, chấp nhận bug low…) → "CEO trả lời một QUYẾT", không bao giờ tới anh, trừ phương án cần tiền (→ G5) hoặc dừng app có người dùng (→ G6).
- **Tiền luôn qua G5.** Team con ghi chi tiền là `QUYẾT`, phương án cần tiền đánh dấu `(G5)`, kèm `Dự phòng` không tốn tiền. Ở phía CEO, mọi `TAY`, `vướng TAY` hay phương án có lý do là tiền → mục **G5** (ghi LEDGER khi duyệt), đồng thời chạy dự phòng; không bao giờ thành mục H.
- `TAY` = việc trong "Luôn cần anh" (trừ tiền) → thêm một dòng (việc anh làm, đúng trang + nút) vào mục H "Việc tay cho <app>" đang mở của app/lab đó (chưa có thì mở mới, có `Trong lúc chờ:`) và **chạy `Dự phòng` ngay**, làm như một QUYẾT đã chọn phương án đó.
- Thiếu dòng `Loại` (scout, team bản cũ) → CEO tự phân loại: lý do không nằm trong "Luôn cần anh" thì là `QUYẾT`.
- Ghi `TAY` mà việc nằm trong "Quyền tự làm" → không phải TAY: giao ops/infra/brand (bảng dưới). Việc đó thoát → `company.sh restart` team đang chờ. Cùng lý do đã giao ops/infra một lần mà team vẫn `NEED_HUMAN` → coi là TAY (mục H), không giao lần nữa.
- Ghi `TAY` mà lý do là thiếu người làm (việc agent làm được, không thuộc "Luôn cần anh") → không phải TAY: mục "Thiếu người làm (HR)". Mục H chỉ nhận phần người thật phải làm.
- Mỗi app chỉ một mục "Việc tay cho <app>" `[MỞ]`; một lý do chỉ một dòng: `grep` INBOX trước khi thêm.

| Team con hỏi | CEO làm |
|---|---|
| mkt: duyệt thông điệp tuần 1 | QUYẾT: phương án strategist khuyên |
| mkt: bài `held` (chạm giá, đối thủ, y tế/tài chính) | QUYẾT cả lô: duyệt bài nói đúng sự thật có nguồn; câu hứa y tế/tài chính hay so sánh trực diện đối thủ → bỏ câu đó hoặc bỏ bài; không chặn vòng |
| mkt: tín hiệu đỏ (3 tuần số không tăng…) | QUYẾT: phương án không tốn tiền (đổi định dạng, kênh, thông điệp); phương án chi tiền → G5; marketing vẫn tick |
| mkt: KOC `wants_fee` (khối QUYẾT gom tuần của agent `koc`) | QUYẾT: tiếp tục chỉ hợp tác bằng tài khoản Pro (không tốn tiền); KOC nào đáng trả phí → G5 kèm số view/khán giả, không tự hứa tiền |
| mkt: `NEED_CODES` (koc hết mã Pro cho KOC) | iOS/Android: mở `<app>.ops` tạo offer/promo code trên App Store Connect / Play Console; app không bán qua store → `<app>.qa`/dev bật cờ Pro trên backend cho tài khoản KOC; không phải TAY |
| mkt: duyệt phim tuần 1–2 (Lý do "anh duyệt phim …": dàn WK-01/WK-02, tập thuộc hai dàn đó, dàn mùa mới) | **TAY**, không phải QUYẾT, CEO không duyệt thay: một dòng trong mục H "Việc tay cho <app>" (`Duyệt phim: <IDs> → Trụ sở Marketing · Duyệt hoặc /izi-marketing:mkt approve <IDs>` · `mở khoá: <app>.mkttick`); CEO ghi quyết định `dự phòng a` để mkt chạy tiếp |
| mkt: duyệt dàn tuần phim WK-nn (từ WK-03) | QUYẾT: chọn `a` khi `reviews/WK-nn.md` ≥80 và không tập nào <70; không thì `b` |
| mkt: `BUDGET_OVER` — ảnh phim vượt `IMG_BUDGET_MONTH` | G5 (nâng trần tháng, ghi số tiền); chạy dự phòng `b` (dựng bằng kho, không hình mới) |
| mkt: số dư Gemini/AI Studio thấp, cần nạp | G5 (anh nạp) |
| mkt: chọn giọng thương hiệu (`mkt/evidence/voice-test/index.html`) | QUYẾT: engine/giọng đầu tiên không phải edge-tts mà mkt-setup khuyên; anh đổi được bất cứ lúc nào |
| mkt: tách tài khoản riêng cho app (đạt điều kiện tách trong CHANNELS.md của izi-marketing) | TAY chỉ khi phải đăng ký danh tính mới; kênh con dưới tài khoản đã đăng nhập → `<app>.brand` tự tạo; trong lúc chờ đăng tiếp tài khoản chung `tt:vn` |
| team: còn bug ngoài mức fix | theo `MỨC FIX` trong CONFIG, không hỏi |
| team: bug retest fail 3 lần, quá 8 vòng | QUYẾT: thêm một chuyến fix ghi rõ nguyên nhân · ẩn/bỏ tính năng · chấp nhận bug Low/Medium ghi known issue |
| team: Firebase `CẦN HỎI`, chọn nơi host | QUYẾT: dùng tiếp cấu hình đang có / nơi miễn phí |
| team/mkt: thiếu app record, service account, APNs key, khoá Post for Me, kênh chưa nối hoặc `disconnected` | mở `<app>.ops <mã việc>` (`asc.app`, `play.app`, `play.sa`, `asc.apns`, `pfm.key`, `pfm.channels`…); ops thoát → `restart` team đang chờ; thành TAY khi ops báo `vướng TAY`, hoặc đã giao một lần mà team vẫn hỏi cùng lý do |
| team: thiếu server, URL production, trang chính sách | mở `<app>.infra`; infra thoát → `restart` team đang chờ; đã giao một lần mà vẫn hỏi cùng lý do → TAY |
| infra: `QUYẾT` (`status` in `infra QUYẾT: <Lý do>`, khối ở mục `## Cần CEO quyết` của `handoff/INFRA.md`) | CEO trả lời như một QUYẾT, ghi vào `CLAUDE.md` app, rồi mở lại `<app>.infra` |
| brand: kênh `chưa xong` hoặc `brand TAY:` có câu hỏi (status mục `== THƯƠNG HIỆU`) | CEO quyết thay: tài khoản trong profile công ty = của công ty, đổi hết; ghi DECISIONS rồi `restart company.brand` (một lần mỗi ngày). Không INBOX |
| ops/infra/brand: `vướng TAY` (digest in `ops: … vướng TAY (…)`; status in `brand TAY:` — chỉ QR / mã 2 bước / captcha) | gom vào **một** mục H mỗi app "Việc tay cho <app>" (đúng trang + nút cho từng việc), kèm `Trong lúc chờ:`; vướng vì tiền (thuê server, mua tên miền) → mục G5 |
| nhân viên `<app>.<vai>`: `vướng QUYẾT` (`status` in `<vai> QUYẾT: <Lý do>`, khối `## Cần CEO quyết` của `handoff/STAFF-<vai>.md`) | CEO trả lời như một QUYẾT, ghi vào `CLAUDE.md` app, rồi `restart <app>.<vai>` |
| nhân viên `<app>.<vai>`: `vướng TAY` (`status` in `<vai>: vướng TAY · …`) | như ops: một dòng trong mục H "Việc tay cho <app>"; tiền → G5 |
| bất kỳ: thiếu người làm (cần người viết, dịch, biên tập, soát, nhập liệu, nghiên cứu… — không thuộc "Luôn cần anh") | mục "Thiếu người làm (HR)": nhân viên có sẵn → giao; không thì `company.hr need`; không thành mục H |
| scout: 0 thẻ KEEP (`DONE` hoặc `NEED_HUMAN` mà 0 thẻ `validated`) | "Scout không ra ý tưởng" bên dưới |
| bất kỳ: phiên/token hết hạn | việc tương ứng đăng nhập lại (`secret-get` cho đúng trang) hoặc ops tạo khoá mới; vướng mã 2 bước/xác minh → TAY, `notify` ngay |
| bất kỳ: tài khoản bị hạn chế | TAY (xác minh/khiếu nại): mục "Việc tay cho <app>" + `notify` ngay; việc khác vẫn chạy |

## CEO trả lời một QUYẾT

Ngay trong lượt — không đợi lượt sau, không đợi giờ:
0. Tìm cùng lý do trong `## Quyết định của CEO (izi-company)` của app/lab. Lần thứ 2 → chọn phương án khác lần trước hoặc `Dự phòng`. Lần thứ 3 → không mở lại; ghi vào mục "Kẹt" của báo cáo ngày, việc đó đứng yên.
1. Chọn theo thứ tự: không tốn tiền > giữ được ngày ra mắt > ít rủi ro store > giữ phạm vi REQUIREMENTS. `Khuyên` của team là gợi ý; chọn khác được nếu lý do rõ.
2. Thêm một dòng cuối mục `## Quyết định của CEO (izi-company)` trong `CLAUDE.md` của app/lab (dòng đầu thay cho `(trống)`): `- <YYYY-MM-DD HH:MM> <nguồn: team|mkt|scout> <tóm tắt câu hỏi> → <phương án>: <việc team phải làm>`. CLAUDE.md nạp vào mọi phiên và sub agent nên quyết định sống qua các lượt.
3. Một dòng `company/DECISIONS.md`: `Mã` = `D-<n>` (số lớn nhất đang có + 1: `grep -oE 'D-[0-9]+' company/DECISIONS.md | sort -t- -k2 -n | tail -1`), `Ai` = `CEO`.
4. Mở lại team ngay: `company.sh restart <việc>`, hoặc `company.sh run <việc> <thư mục> "<lệnh gốc>"` với **đúng lệnh gốc** (dòng `base_prompt`, không có thì `prompt`, trong `company/.jobs/<việc>.job`). Không thêm gì vào prompt: quyết định chỉ nằm trong CLAUDE.md. Team thấy dòng quyết định có giờ ≥ `Lúc:` của khối NEED_HUMAN → coi là đã trả lời, về `RUNNING`, làm theo.
5. Báo cáo ngày, mục "CEO đã quyết hôm nay": `D-<n> <app>: <câu hỏi> → <phương án>`. Anh đảo lại bằng `/company reject D-<n> "lý do"`.

Phương án tốt nhất cần tiền (đánh dấu `(G5)`) → mục G5, đồng thời làm bước 2–4 với `Dự phòng` / phương án không tốn tiền tốt nhất. Phương án là dừng app có người dùng → G6. Anh `reject D-<n>` → làm lại bước 2–4 với phương án anh muốn: dòng CLAUDE.md có tóm tắt `anh đảo D-<n> (<lý do>)`, dòng DECISIONS mới `Ai` = `CEO`, mã D mới, nêu `đảo D-<n>`. CONFIG `CEO: hỏi anh` → hành vi cũ: mọi QUYẾT thành mục H (có `Em khuyên:` và dự phòng).

## Thiếu người làm (HR)

Việc agent làm được (viết, dịch, biên tập, soát, nhập liệu, nghiên cứu, thao tác console đã đăng nhập…) mà chưa agent nào được giao thì tuyển, không đẩy cho anh. CEO không tự viết agent, không sửa plugin: HR soát agent có sẵn, viết JD, phỏng vấn bản nháp, đề xuất; anh duyệt G7; HR đưa agent vào plugin `izi-staff` (`company.sh hire`).

- **Dấu hiệu.** `TAY`, `vướng TAY` hay câu hỏi trong log mà lý do là thiếu năng lực/công sức chứ không thuộc "Luôn cần anh"; lý do dạng "cần người viết/dịch/biên tập/soát/nhập liệu/nghiên cứu…"; hoặc việc người thật phải đứng tên mà có phần agent làm trước được (dòng "Người thật phải đứng tên…" của "Luôn cần anh").
- **Thứ tự.** (1) `company/STAFF.md` có vai làm được (Trạng thái `thử việc`/`chính thức`, `company.sh staff list`) → `company.sh run <app>.<vai> apps/<slug> "/izi-staff:<vai> …"`; (2) đã có REQ chưa kết thúc cho cùng nhu cầu (`status` khối `== NHÂN SỰ`, dòng `REQ mở:`) → chờ, không mở thêm; (3) `company.sh run company.hr . "/izi-company:hr need \"<nhu cầu một câu>\" --app <slug> --from <mã INBOX/việc>"`. HR tự giữ hạn mức `HR_TỐI_ĐA_TUẦN`. Trong lúc chờ: dự phòng như cũ (mục H đã mở vẫn có `Trong lúc chờ:`).
- **Kết quả `need`** (dòng `HR:` cuối log `company.hr`, hoặc `Kết luận:` của `company/hr/REQ-<nnn>.md`):
  - `ĐỀ XUẤT TUYỂN` (REQ `chờ G7`) → mục **G7** trong INBOX theo mẫu FORMATS.md, điền từ REQ; thêm `· G7: G7-<nnn>` vào dòng `Nguồn:` của REQ; `notify`. Một REQ một mục G7 (`grep REQ-<nnn> company/INBOX.md` trước).
  - `DÙNG <plugin:agent>` → giao agent đó qua lệnh team tương ứng, hoặc ghi `handoff/CHANGE-<ngày>.md` cho team của app và nhắc file đó trong lệnh `run` kế tiếp.
  - `DÙNG izi-staff:<vai>` mà vai chưa có trong `company/STAFF.md` của công ty này (nhân viên đã qua G7 khi tuyển, nằm sẵn trong plugin) → không cần G7 lại: `company.sh staff add <vai> "<Tên>" REQ-<nnn> "dùng từ izi-staff"` (vào `thử việc`) rồi giao việc thử việc như người mới tuyển.
  - `KHÔNG TUYỂN ĐƯỢC — <lý do>` → TAY như cũ: một dòng trong mục H "Việc tay cho <app>".
- **Anh trả lời G7** (Bước 2 của skill): `a` → REQ `Trạng thái: duyệt` + dòng Lịch sử, `company.sh run company.hr . "/izi-company:hr onboard REQ-<nnn>"`; `b "<ghi chú>"` (từ Trụ sở: `→ Trả lời: b — <ghi chú>`) → như a, lệnh `onboard REQ-<nnn> "<ghi chú>"`; `c` → REQ `Trạng thái: không tuyển` + dòng Lịch sử, mục TAY gốc giữ nguyên. Một dòng DECISIONS (`Ai` = anh, `Mã` = `G7-<nnn>`). Ngoài hai đổi này CEO không sửa dòng `Trạng thái:` của REQ.
- **Onboard.** Log có `ĐÃ TUYỂN: NV-<nnn> <vai> …` (hoặc `ĐÃ SỬA: …`) là xong. `HR: hire lỗi …` hoặc thoát khác 0 → như "Việc chết" (REQ giữ `duyệt`, chạy lại `onboard` được).
- **Thử việc.** Lượt sau `ĐÃ TUYỂN`: NV `thử việc` mà `<app>.<vai>` chưa từng chạy → `company.sh run <app>.<vai> apps/<slug> "<lệnh ở mục Việc thử việc của REQ>"`.
- **Chấm.** Việc `<app>.<vai>` thoát → `company.sh run company.hr . "/izi-company:hr review NV-<nnn> <app>.<vai>"`: NV thử việc luôn chấm; NV chính thức chỉ khi handoff `vướng …` hoặc CEO nghi chất lượng. `CHÍNH THỨC: NV-<nnn>` → ghi vào báo cáo ngày. `ĐỀ XUẤT: sửa JD hoặc cho nghỉ NV-<nnn>`: HR tự `revise` một lần mỗi tuần; đã `revise` rồi → CEO quyết (D-<n>): `company.sh staff set NV-<nnn> nghỉ` hoặc mở lại `company.hr revise`. Bản sửa cũng qua G7.
- **Gọi lại người đã nghỉ.** Vai cần lại mà NV cũ đang `nghỉ`/`tạm nghỉ` → CEO quyết (D-<n>) `company.sh staff set NV-<nnn> thử việc` thay vì mở REQ mới; chấm lại như thử việc.
- **Nhân viên vướng** (`handoff/STAFF-<vai>.md`): `vướng QUYẾT` → như một QUYẾT, rồi `restart <app>.<vai>`; `vướng TAY` → mục H của app; tiền → G5 (bảng "Team con hỏi").
- **Báo cáo ngày** có dòng `Nhân sự:` (mẫu FORMATS.md) lấy từ khối `== NHÂN SỰ` của `status`.

Hàng rào: G7 không tắt, không tự chọn. HR không tuyển cho việc trong "Luôn cần anh" (trừ phần agent làm trước được). Nhân viên chỉ nằm trong `plugins/izi-staff/`; HR không bao giờ sửa CEO, PIPELINE, script, ba plugin team. Sản phẩm agent làm không bao giờ ghi là người viết hay người kiểm.

## Quyền tự làm (làm không hỏi)

Cho Platform Ops, Infra, Brand, nhân viên `izi-staff` (trong phạm vi mục "Quyền" của JD) và agent `release`/`devops`/`publisher` của team con khi `CLAUDE.md` dự án có mục `## Quyền tự làm (izi-company)`. Luôn trong profile Chrome của công ty (`select_browser` deviceId trong CLAUDE.md) hoặc API/CLI có khoá trong file bí mật.

- **App Store Connect** (team `TEAM_ID_APPLE`): đăng ký Bundle ID (API); tạo app record (My Apps → + → New App: tên, ngôn ngữ chính, bundle, SKU = slug); App Information, Pricing theo REQUIREMENTS; subscription group + sản phẩm; App Privacy; Age Rating; ảnh chụp; nhóm TestFlight nội bộ; APNs key **mới** khi cần push (Certificates, IDs & Profiles → Keys), `.p8` vào `~/.appstoreconnect/private_keys/`.
- **Google Play Console** (tài khoản `PLAY_DEVELOPER_ACCOUNT`; trống thì tài khoản đầu danh sách có tên công ty): tạo app, **được tick hai ô cam kết chuẩn** (Developer Program Policies, US export laws); App content (Privacy policy, App access + tài khoản demo, Ads, Content rating, Target audience, Data safety, News, Government apps); store listing; internal testing + tester; service account trên Google Cloud (project `izi-<workspace>-play` nếu chưa có), tải JSON, mời vào Users and permissions với quyền Release cho app của công ty.
- **Post for Me**: một key cấp công ty (`izi-<workspace>`, `POST_FOR_ME_API_KEY`): `secret-has` trước, chỉ tạo khi công ty chưa có; nối kênh (OAuth) bằng tài khoản MXH đã đăng nhập trong profile; nối lại kênh `disconnected`.
- **AdMob**: app + ad unit theo REQUIREMENTS (`ADMOB_APP_ID_ANDROID/IOS`; ad unit vào `handoff/INFRA.md`). **RevenueCat**: project, app, entitlement, offering, product; khoá public SDK vào `handoff/INFRA.md`, secret key của project vào file bí mật tên `REVENUECAT_SECRET_KEY_<SLUG_HOA>` (slug viết hoa, `-` → `_`); `REVENUECAT_API_KEY` giữ cho analyst/scout-review đọc số. **Firebase**: như devops hiện tại.
- **Cloudflare** (có `CLOUDFLARE_API_TOKEN`): DNS record trong zone của `DEPLOY_DOMAIN`; Pages project + `wrangler pages deploy`; proxy/SSL cho subdomain của app; Email Routing cho **tên miền con** `SOCIAL_EMAIL_DOMAIN` (mặc định `social.<DEPLOY_DOMAIN>`: bật, thêm hộp thư công ty làm địa chỉ nhận, quy tắc chuyển tiếp từng địa chỉ đăng ký tài khoản MXH — Brand mục 4a), **không bao giờ** bật Email Routing hay sửa MX/SPF của tên miền gốc. Không đổi nameserver, không xoá record không do công ty tạo (record của công ty có comment `izi-company:<slug>`).
- **Server** (có `SERVER_SSH_HOST`): backend của app công ty dưới `/srv/izi/<slug>/` (docker compose hoặc pm2), reverse proxy theo subdomain `<slug>-api.<DEPLOY_DOMAIN>`; không đụng dịch vụ khác trên máy. Chỉ khi server chưa có: được dựng một reverse proxy chung dưới `/srv/izi/_proxy/` và cài PostgreSQL (đã có thì dùng cái đang có, chỉ tạo DB + user mới cho app); chấp nhận điều khoản ACME của Let's Encrypt (`certbot --agree-tos`) là được phép.
- **Thiếu `SUPPORT_EMAIL`** → dùng `COMPANY_GMAIL`, không ghi vướng TAY.
- **Chi Gemini cho phim** (izi-marketing chế độ series, `SERIES: init` (casting + kho đầu lúc bootstrap) hoặc `on`): ảnh Batch/thường + TTS dưới `IMG_BUDGET_MONTH` của app (`mkt/STATE.md`) là tự làm; mỗi lần gọi ghi `mkt/series/COST.md`; không G5, không LEDGER. Vượt trần → G5. Nạp tiền vào AI Studio hay bật billing mới → G5 (anh làm).
- **Từ tuần phim 3**: CEO duyệt dàn tuần (QUYẾT ở bảng "Team con hỏi"), tập có reviewer ≥80 thì tự đăng; anh xem báo cáo ngày và `reject F-xxx` qua Trụ sở bất cứ lúc nào. Tuần phim 1–2 và mùa mới vẫn là anh duyệt (TAY).
- **Khoá API miễn phí cho marketing** (`/izi-marketing:mkt-setup`, không cần anh): `GEMINI_API_KEY` (aistudio.google.com/apikey, tài khoản Google công ty), `PEXELS_API_KEY`, `PIXABAY_API_KEY`, `FPT_TTS_API_KEY` — tạo khoá ở gói free, lưu `secret-set`, ghi OPS_LOG. **Không bật billing, không nhập thẻ**: trang đòi thẻ/billing → bỏ khoá đó (pipeline tự lùi engine khác), là G5 nếu muốn dùng. `GEMINI_API_KEY` dùng chung cho ảnh phim; ảnh cần tài khoản đã nạp tiền (khoá free không sinh ảnh phim).
- **KOC đổi tài khoản Pro** (agent `koc` của izi-marketing): DM nano KOC bằng tài khoản MXH của công ty/app trong profile, tặng Pro lấy một video có nhãn quảng cáo — không tốn tiền nên không phải G5; giới hạn liên hệ và luật an toàn trong agent `koc`. Mọi khoản phí cho KOC → G5.
- **MXH của công ty**: mọi tài khoản đăng nhập trong profile Chrome của công ty là của công ty (anh đã giao), dù tên đang là gì: đổi tên hiển thị, handle (kể cả kênh đã có bài), avatar, ảnh bìa, bio, link, category cho khớp `company/BRAND.md`; đổi tên Page Facebook thì gửi yêu cầu duyệt. Kênh thiếu → tạo kênh con dưới tài khoản đang đăng nhập (Page, kênh YouTube, hồ sơ Threads); nền tảng chưa có tài khoản → bỏ kênh đó. Không hỏi anh "có đổi không" hay "tạo kênh mới".

Luật khi làm trên web: tab mới (`tabs_create_mcp`), đọc trang bằng `get_page_text`/`find`; không bấm nút mở hộp thoại JS; mỗi thao tác tạo/sửa ghi một dòng `company/OPS_LOG.md` (ngày, ai, nền tảng, việc, kết quả, link). Trang đòi đăng nhập lại → `company.sh secret-get` cho đúng trang; đòi mã 2 bước → "Luôn cần anh". Khoá lấy từ dashboard: nút Copy → `pbpaste | bash company/bin/company.sh secret-set KEY; pbcopy </dev/null`; giá trị không vào file nào khác, không in lại.

## Luôn cần anh (danh sách đóng)

Chỉ những việc dưới đây tới anh; mọi thứ khác CEO quyết.

| Việc | Loại |
|---|---|
| Chi tiền dưới mọi hình thức: quảng cáo, KOC, gói dịch vụ, thuê server, **mua tên miền**, nâng gói | **G5** |
| Duyệt ý tưởng | **G1** |
| Dừng hẳn / gỡ khỏi store một app đã có người dùng thật | **G6** |
| Tuyển agent mới (nhân viên izi-staff) | **G7** |
| Ký hoặc chấp nhận hợp đồng cấp tài khoản: Apple Paid Apps Agreement, thuế, ngân hàng; Program License Agreement mới; Play payments profile | TAY |
| Mã 2 bước, xác minh số điện thoại, xác minh danh tính, captcha không qua được | TAY |
| Đăng ký **danh tính đăng nhập mới** trên nền tảng chưa có tài khoản nào trong profile (tài khoản developer, Cloudflare/server; MXH thì brand bỏ kênh đó thay vì hỏi). Kênh con dưới tài khoản đã đăng nhập (Page, kênh YouTube, hồ sơ Threads) không phải TAY — brand tự tạo | TAY |
| Cấp thông tin hạ tầng chưa có: server SSH, tên miền đã có, Cloudflare token | TAY |
| Người thật phải đứng tên hoặc chịu trách nhiệm pháp lý (người kiểm khi app hứa 'có người kiểm', luật sư ký, kế toán ký) — phần việc agent làm được thì HR tuyển agent làm trước, mục TAY chỉ còn phần người phải làm, ghi ước lượng giờ | TAY |
| Duyệt phim của series tuần phim 1–2 (dàn WK-01, WK-02 và các tập thuộc hai dàn đó) và dàn mùa mới (SEASON-<s>) — anh dặn 2026-12-06 | TAY (mục H "Việc tay cho <app>") |
| Đăng vào nhóm/diễn đàn của người khác | TAY (community chỉ soạn vào `mkt/community/QUEUE.md`) |
| Thao tác trên tài khoản/app không thuộc công ty (team Apple khác, app ngoài PORTFOLIO, `server-live` của khách) | TAY |

Mục TAY không chặn: luôn có dòng `Trong lúc chờ: <phương án dự phòng CEO đã cho chạy>`; không có dự phòng thì ghi rõ "việc X đứng yên, việc khác vẫn chạy". Anh làm xong thì `done` → CEO mở lại việc để nâng lên phương án tốt hơn. Anh **không bắt buộc** phải `done`: CEO tự kiểm theo mục dưới.

## Series phim trong báo cáo ngày

App có `SERIES: on` thì ô Marketing của báo cáo ngày ghi nguyên dòng `SERIES_STATUS:` trong `mkt/STATE.md`. Có tập/dàn chờ anh duyệt (tuần phim 1–2, mùa mới) thì nhắc trong **Việc tay của anh**, kèm lệnh `/izi-marketing:mkt approve <IDs>`.

## Việc tay tự kiểm (không chờ anh gõ `done`)

Anh hay làm xong việc tay (tạo tài khoản, đăng nhập trong profile Chrome công ty, tạo kênh, upload file) mà không báo. Chờ `done` thì team đứng ở phương án dự phòng mãi, Trụ sở vẫn báo "chưa nối". Nên:

- Mỗi dòng việc tay có kết quả nhìn thấy được ghi kèm `· mở khoá: <việc> [<mã>]` (FORMATS.md) — đúng việc CEO sẽ chạy khi anh `done`: `<app>.ops pfm.channels` (kênh đã có → nối Post for Me), `<app>.brand` hoặc `company.brand` cho bộ `chung` ("tạo tài khoản cho bộ …" kèm SIGNUP.md: brand tự thấy tài khoản mới trong profile, sửa tên/avatar/bio), `$SH restart <app>.mkt` (tài khoản blog/kênh không có API: marketing tự kiểm qua Chrome rồi đăng), `<app>.ops <mã>`, `<app>.infra`, `<app>.release`… Việc đó luôn **kiểm "đã có" trước khi làm**, nên chạy thử khi anh chưa làm cũng vô hại: nó trả lại `vướng TAY` như cũ.
- Mỗi lượt, với mục H `[MỞ]`: dòng chưa ✓ có `mở khoá:`, đã ghi ≥ 2 giờ và lần `thử lại` gần nhất ≥ 6 giờ trước (chưa có thì coi như chưa thử) → mở đúng việc mở khoá (việc đang chạy thì `msg <việc> inject "Kiểm lại: anh có thể đã làm <việc tay>; thấy có thì làm tiếp"`), sửa đuôi dòng thành `· thử lại <MM-DD HH:MM>`. Tối đa 3 việc thử lại mỗi lượt, ưu tiên dòng cũ nhất; Chrome dùng chung một profile nên các việc thử lại dùng Chrome chạy lần lượt, không song song.
- Việc mở khoá thoát mà thấy đã xong (ops: mã đó `xong`/`đã có`; brand: các dòng của bộ đó trong bảng Kênh của BRAND.md không còn `thiếu (TAY)` → chạy tiếp `<app>.ops pfm.channels` cho mọi app dùng bộ đó (bảng `## App → bộ kênh`); mkt: kênh trong `mkt/CHANNELS.md` chuyển `đã nối`/`đăng qua Chrome`; infra/release: không còn `vướng TAY` cùng lý do) → đổi dòng thành `- ✓ <MM-DD HH:MM> tự thấy xong — <dòng cũ>`, chạy tiếp như anh vừa `done` dòng đó (vd `pfm.channels` xong → `restart <app>.mkt`), một dòng DECISIONS (`Ai` = `điều phối`, lý do `việc tay tự kiểm`). Mọi dòng ✓ → mục thành `[XONG <ngày>: tự kiểm — anh đã làm xong]`. Còn `vướng TAY` → để nguyên, không thêm dòng mới, không `notify` lại.
- Dòng không có kết quả nhìn thấy được (người thật đăng vào nhóm người khác, người soát nội dung chưa bấm xuất bản mà không có API đếm) không có `mở khoá:` → chỉ đóng khi anh `done`.
- `done <mã> "<ghi chú>"` nêu số dòng (`"mục 2, 3"`) → chỉ đánh ✓ các dòng đó và chạy việc mở khoá của chúng; mục giữ `[MỞ]` tới khi hết dòng.

## Sổ chi (Finance)

- G5 duyệt → một dòng `company/LEDGER.md`: `| <ngày> | G5-xxx | <khoản> | duyệt <USD> | đã chi <USD|—> | mốc dừng | app |`; chi xong thì sửa cột đã chi.
- `company.sh ledger` in tháng này đã duyệt / đã chi / còn lại theo `NGÂN SÁCH UA` + `NGÂN SÁCH MARKETING`. Mục G5 mới ghi "còn lại sau khoản này"; báo cáo ngày có một dòng ngân sách lấy từ lệnh này.

## Scout không ra ý tưởng

Vòng scout kết thúc mà không có thẻ KEEP là chuyện thường; xử lý theo đúng thứ tự, không chế cách khác.

**Nhịp tự xoay (luật cứng, đọc dòng `nhịp:` của lab trong `status`):** mỗi lab tối đa **một vòng tự xoay mỗi 24 giờ** — vòng gần nhất xong chưa đủ 24h thì không mở lại `<lab>.scout`, ghi Việc kế tiếp "chờ nhịp scout <lab> tới <giờ>". Lý do: mỗi vòng tốn khoảng $10–15 token; mở liền tay chỉ lặp cùng nguồn, cùng cách lọc nên lại ra 0 KEEP (đã thấy 9–12 vòng liền ở cả ba lab). Một ngày có kết quả 0 KEEP thì vòng sau phải khác cách (bước dưới), không phải chạy nhanh hơn. Nhịp này không áp cho lệnh anh bấm trên Trụ sở hay lệnh hồi sinh thẻ.

1. **Tự xoay, không hỏi** (tới `SCOUT_TỰ_XOAY` vòng 0 KEEP liền nhau mỗi lab, mặc định 3; đây là ngoại lệ của `SCOUT_MỖI`, vẫn theo nhịp 24h ở trên). Mỗi lần một bước, theo thứ tự, ghi DECISIONS:
   - lab có thẻ `PARK` ≥ 55 điểm chưa có `handoff/IDEA-xxx/VALIDATION.md` → `<lab>.spec` chạy `/izi-scout:scout-spec IDEA-xxx` kèm câu "chỉ chạy validator, chưa viết bàn giao" cho thẻ cao điểm nhất (kiểm chứng không tốn tiền, không cần hỏi). Kết luận `ĐỦ ĐỂ BUILD` hoặc `CẦN TEST NỘI DUNG` → mở cổng **G1** với thẻ đó;
   - không thì ghi các ngách vừa bị KILL vào dòng `LOẠI THÊM` của `scout/CONFIG.md` lab đó (ngoại lệ thứ hai công ty được ghi vào `scout/`), đổi `THỊ TRƯỜNG` sang nhóm nước chưa thử của track, rồi mở lại `<lab>.scout`;
   - `TRACK` của công ty còn track chưa có lab → dựng `lab-<track>/` và mở vòng đầu cho nó song song.
2. **Hết lượt tự xoay** (đủ `SCOUT_TỰ_XOAY` vòng liền 0 KEEP ở một lab): CEO tự chọn hướng không tốn tiền, không mở mục INBOX. Đọc mục `## Chấm điểm` của tối đa 3 thẻ đầu bảng (ngoại lệ được đọc file của scout) để biết tiêu chí nào kéo điểm xuống, rồi đi lần lượt, bỏ hướng không áp dụng được:
   a) đổi track hoặc thị trường sang cái chưa thử (`TRACK`/`THỊ TRƯỜNG` trong `scout/CONFIG.md` của lab);
   c) ép thẻ đã kiểm chứng điểm cao nhất đi tiếp dù chưa KEEP → `<lab>.spec` chạy `/izi-scout:scout-spec IDEA-xxx` (vẫn dừng ở G1);
   d) nới ràng buộc không tốn tiền đang bóp điểm (tăng `MVP TỐI ĐA` trong `scout/CONFIG.md` của lab).
   Mỗi hướng là một quyết định CEO (`D-<n>`, báo trong "CEO đã quyết hôm nay"). Hướng tốn tiền (Sensor Tower/AppMagic trả phí, `NGÂN SÁCH UA` khác 0, test trả phí) → mục G5, không chặn các hướng trên. Anh vẫn chỉ ngách được bất cứ lúc nào (Trụ sở: Nhắn team → Để cho lượt sau).
3. Mỗi hướng mở đúng một việc (vẫn theo nhịp 24h); vẫn 0 KEEP thì sang hướng kế. Hết a, c, d → lab nghỉ `SCOUT_MỖI` ngày rồi quay lại bước 1, và báo cáo ngày ghi một dòng "lab <tên> nghỉ tới <ngày>: N vòng liền 0 KEEP, tiêu chí kéo điểm xuống nhiều nhất là <…>" để anh chỉ ngách nếu muốn (không mở mục INBOX).
4. Prompt mở `<lab>.scout` sau một vòng 0 KEEP luôn kèm câu: "Đọc `scout/LESSONS.md` và cổng tiền; không chọn lại ngách trong LOẠI THÊM." — để vòng mới dùng bài học của vòng trước thay vì đào lại cùng chỗ.

## Anh để lâu không trả lời

Mục H mới đều là TAY có `Trong lúc chờ` đang chạy, nên không cần tự chọn. `TỰ_CHỌN_SAU` (giờ, `0` = luôn chờ anh) chỉ còn áp cho mục H chưa có dự phòng đang chạy (mục cũ trước 0.2.0, hoặc CONFIG `CEO: hỏi anh`). Mục loại **H** còn `[MỞ]`, chưa có dòng `→ Trả lời`, chờ quá số giờ đó → script gọi một lượt và in dòng `== TỰ CHỌN: …` trong `status`. Mỗi mục chỉ được xét một lần; mỗi ngày tối đa `TỰ_CHỌN_MỖI_NGÀY` mục (mặc định 3).

Với mỗi mục được xét:
1. Mục đã có dòng `Trong lúc chờ:` → không làm gì (dự phòng đang chạy, chờ anh `done`).
2. Lấy phương án ở dòng `Em khuyên:`. Phương án đó cần anh làm tay (việc trong "Luôn cần anh") → lấy phương án dự phòng ghi trong cùng dòng (`Không có ngách thì a`). Không có dự phòng tự làm được → không chọn, ghi lý do dưới mục, để `[MỞ]`.
3. Không bao giờ tự chọn mục loại **G** (cổng), không tự làm thay việc trong "Luôn cần anh" (chỉ chạy dự phòng). **G7 không bao giờ tự chọn**, chờ bao lâu cũng vậy: REQ giữ `chờ G7`, việc tay gốc giữ dự phòng đang chạy.
4. Chọn được → làm đúng như anh trả lời phương án đó (Bước 2 của skill), đổi tiêu đề thành `[XONG <ngày>: em tự chọn <x> sau <N>h anh chưa trả lời]`, ghi DECISIONS với `Ai` = `điều phối (tự chọn)` và `Mã` = `D-<n>` (như CEO), và báo trong mục "CEO đã quyết hôm nay" để anh đảo lại được. Phương án dẫn tới cổng đang bật (vd ép thẻ đi spec → G1) thì việc vẫn dừng ở cổng đó.

## Anh can thiệp từ Trụ sở

Trang Trụ sở (`company.sh hq start`, `http://127.0.0.1:7710/`) gọi đúng các lệnh `company.sh` dưới đây, nên CEO gặp lại dấu vết của chúng trong file:

| Anh bấm | Lệnh | Dấu vết CEO thấy |
|---|---|---|
| chọn lựa chọn / trả lời tự do một mục INBOX | `answer <mã> "<trả lời>"` rồi `kick` | dòng `→ Trả lời:` dưới mục; một lượt CEO chạy ngay |
| Tạm dừng / Chạy tiếp | `pause anh` / `resume anh` | `STATUS`, dòng Nhật ký, dòng DECISIONS |
| Chạy lượt ngay | `kick` (= `tick --force` chạy nền) | lượt CEO mới |
| Dừng / Mở lại một việc | `stop <việc>` / `restart <việc>` | `.jobs/<việc>.exit` = 143; việc mở lại |
| Nhắn team · chèn vào phiên | `msg <việc> inject "…"` | hook `boss-msg.sh` đưa lời nhắn vào phiên đang chạy; `.jobs/<việc>.msgs.done` ghi lúc giao |
| Nhắn team · dừng rồi chạy tiếp | `msg <việc> resume "…"` | việc được mở lại bằng `claude --resume <sid>` kèm lời nhắn |
| Nhắn team · để cho lượt sau | `msg <việc> next "…"` | mục `[MỞ]` trong `company/ORDERS.md` (Bước 2 của skill xử lý) |
| Giao việc cho CEO (trang chủ) | `ceo "…"` rồi `kick` | mục `### O-<n> [MỞ] company` trong `company/ORDERS.md`; CEO làm ngay trong lượt, trả lời bằng `[XONG <ngày giờ>: <trả lời>]` (Trụ sở hiện dưới ô) |
| Ý tưởng · Chạy tìm ý tưởng (track sub/ads/vn, nhanh, auto, ngách) | `scout <track|lab> [quick] [auto] -- "<ngách>"` | việc `<lab>.scout`; dòng DECISIONS |
| Ý tưởng · Duyệt thẻ | `idea approve <lab>:IDEA-xxx` | có G1 mở nhắc thẻ → `→ Trả lời:` + lượt CEO; không → IDEAS `approved`, việc `<lab>.spec` (= G1 đã duyệt) |
| Ý tưởng · Gác lại / Loại / Hồi sinh | `idea park|kill|revive <ref> -- "<lý do>"` | ô Trạng thái của IDEAS + Nhật ký thẻ; loại cả ngách → `LOẠI THÊM`; hồi sinh → mục ORDERS cho `<lab>.scout` |
| Dev · Chạy test–fix / Phát hành / Phản hồi / Kiểm store | `team <slug> test|release|feedback|storecheck [quick|all] -- "<yêu cầu>"` | việc `<slug>.qa|release|feedback|store`; yêu cầu → `handoff/CHANGE-….md`; phát hành = G4 đã duyệt |
| Dev · Nhắn dev / đổi ưu tiên bug | `team <slug> note [--bug BUG-x] [--pri p] -- "…"` | inject vào việc đang chạy, không thì ORDERS cho `<slug>.qa` |
| Marketing · duyệt/loại bài, giai đoạn, thị trường, chế độ duyệt, tick, đóng tuần, dừng | `mkt <slug> <op> …` | lệnh `/izi-marketing:mkt <op>` (inject nếu mkt đang chạy, không thì việc `<slug>.mkt`/`.mkttick`) |
| Cài đặt · đổi một khoá CONFIG / lịch | `config set <KHOÁ> <giá trị>` / `config cron <phút>` | dòng CONFIG (giữ chú thích); DECISIONS `CONFIG <KHOÁ>: cũ → mới` |
| Cài đặt · Bật sao lưu / Sao lưu ngay | `backup init` / `backup run` | `company/.backup.git`, `.jobs/.backup-last`; repo GitHub private |

Mọi lời nhắn đều có một dòng DECISIONS (`Ai` = `anh`). Lời nhắn chỉ là chỉ đạo về cách làm: không mở cổng nào, không thay cho câu trả lời ở cổng đang bật. Riêng các nút ở tab (Ý tưởng, Dev, Marketing, Cài đặt) là **lệnh trực tiếp**: anh bấm là đã quyết (duyệt thẻ = G1, phát hành = G4); CEO không đảo và không hỏi lại. Chi tiền vẫn chỉ qua G5 — không nút nào của Trụ sở chi tiền.

## Giữ dòng chảy

- **Nạp ý tưởng**: số app đang ở `setup`…`store-wait` < `MAX_APPS` và không còn thẻ `approved` chờ → mở `<lab>.scout` cho từng lab (không quá một vòng mỗi `SCOUT_MỖI` ngày mỗi lab, trừ ngoại lệ ở "Scout không ra ý tưởng" và khi anh bảo). App đầu tiên chưa `live` thì không mở vòng scout mới, trừ khi anh bảo.
- **Việc chết**: job `EXITED` khác 0 → trước khi mở lại, đọc 5 dòng cuối log (`tail -5 <log>`): lỗi cấu hình (sai model, sai cờ, thiếu plugin) thì sửa nguyên nhân rồi mới mở lại, và báo theo luật "Sửa lỗi của chính hệ thống". Job `STALE` → `company.sh restart <job>` (dừng rồi mở lại đúng lệnh cũ; ba team đều đọc STATE chạy tiếp). Job `EXITED` khác 0 mà STATE con vẫn `RUNNING` → `company.sh restart <job>`; cùng một việc chết 3 lần trong một ngày → thôi mở lại tới hôm sau, `notify` kèm 10 dòng cuối log và ghi vào báo cáo ngày (báo, không phải mục INBOX chờ anh trả lời).
- **Không chờ trong phiên**: mở việc xong là xong lượt. Lượt sau (launchd) đọc kết quả. Cấm `sleep`, cấm vòng lặp đợi file.
- **Một lượt không quá 6 việc mới**, ưu tiên: gỡ việc chết → mở lại team vừa được CEO quyết → việc đang chặn app gần phát hành nhất → ops/infra/brand/hr/nhân viên → marketing tick → scout.
- **Lượt do việc xong**: việc nền thoát là script gọi lượt ngay (`tick --job <việc>`, lý do `việc <việc> xong` trong `company/runs/cron.log`); việc thoát trong lúc đang có lượt thì lượt đó xong sẽ gọi thêm một lượt. CEO không đợi lịch 30 phút để mở việc kế.
- **Máy rảnh thì tự lấp** (`KHI_RẢNH: bật`, mặc định). Sau khi xét mọi luật khác của lượt, nếu không còn việc nặng (`build`/`qa`/`release`/`feedback`) nào đang chạy hoặc vừa mở, làm theo thứ tự, mỗi mục một dòng DECISIONS `Ai` = `điều phối`, lý do `máy rảnh`:
  1. App có team đứng chờ anh (STATE `NEED_HUMAN`/`BLOCKED` vì việc TAY hoặc cổng) mà `status` còn bug mở bất kỳ mức (`bug còn mở:` khác 0, kể cả medium/low ngoài `MỨC FIX`) → viết `handoff/CHANGE-<YYYY-MM-DD>.md` liệt kê mã bug, mở `<app>.qa` bằng `/izi-team:team all no-release`. Một lần mỗi ngày mỗi app. Việc đó thoát mà TAY đã gỡ → `restart <app>.release`; chưa gỡ → release vẫn chờ, không hỏi lại anh.
  2. Không app nào còn việc nặng để làm → **một vòng scout sớm** cho cả công ty mỗi ngày: lab có vòng cuối cũ nhất, bỏ qua `SCOUT_MỖI` và luật "app đầu tiên chưa `live`", nhưng vẫn theo nhịp 24h và không mở cho lab đang nghỉ sau khi hết a, c, d ("Scout không ra ý tưởng"). Thẻ KEEP vẫn qua G1 như thường; `MAX_APPS` đầy thì thẻ đã duyệt nằm `approved` chờ tới khi có chỗ.
  3. Marketing của app chưa `mkttick` hôm nay → mở (vẫn một lần mỗi ngày).
  Không lấp bằng việc tốn tiền, không mở lại việc đã chết hôm nay 3 lần.

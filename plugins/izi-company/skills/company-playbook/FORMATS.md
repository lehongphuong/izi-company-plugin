# Định dạng file của izi-company

```
<workspace>/                 nơi gõ /company-setup và /company; launchd chạy ở đây
  company/
    CONFIG.md                câu trả lời một lần lúc setup (không có bí mật)
    SETUP.md                 kết quả kiểm môi trường và tài khoản: cái gì có, cái gì thiếu, khả năng nào bị tắt
    STATE.md                 trạng thái điều phối (chỉ /company ghi)
    PORTFOLIO.md             mỗi app một dòng
    INBOX.md                 việc chờ anh quyết
    ORDERS.md                lời dặn của anh cho lượt sau (anh gửi từ Trụ sở; điều phối xử lý ở Bước 2)
    DECISIONS.md             nhật ký quyết định (của anh và của điều phối)
    apps/<slug>.md           hồ sơ một app: mỗi ngày thêm một khối
    reports/YYYY-MM-DD.md    báo cáo ngày của cả công ty
    runs/YYYY-MM-DD/         log từng lần mở team con và từng lượt tick   (không commit)
    bin/company.sh, hq.py, hq.html   bản chép của script và trang Trụ sở   (không commit)
    .jobs/                   sổ việc chạy nền                              (không commit)
      <việc>.job               pid, start, dir, log, prompt, sid (mã phiên Claude Code), resumed
      <việc>.exit              mã thoát
      <việc>.msgs / .msgs.done lời nhắn của anh (JSON mỗi dòng) / lúc hook giao cho team
      .tick-last, .tick-seen   lượt điều phối gần nhất (pid, sid, start, end, rc, lý do) / lần tick gần nhất
      hq.port, hq.pid, hq.token   server Trụ sở (token quyền 600)
  lab/                       izi-scout chạy ở đây: lab/scout/ (và lab/mkt/ khi thử ý tưởng t0)
    CLAUDE.md                câu trả lời sẵn cho /scout
  lab-<track>/               thêm một lab cho mỗi track chạy song song (lab-ads/, lab-sub/…), cấu trúc như lab/
  apps/<slug>/               mỗi app một repo riêng: handoff/ qa/ mkt/ + mã nguồn + CLAUDE.md
```

`apps/` nằm ngoài `lab/` có chủ ý: hook của izi-scout tìm `scout/STATE.md` ngược lên 8 cấp thư mục; để app trong cùng nhánh với `scout/` thì phiên build app sẽ bị hook của scout giữ lại.

## company/CONFIG.md
```
TÊN: IZI Software
TRACK: vn                          (sub | ads | vn, nhiều thì cách nhau dấu phẩy — chép sang lab/scout/CONFIG.md)
THỊ TRƯỜNG: vn                     (vn | global | both — cho marketing)
NỀN TẢNG: cả hai                   (ios | android | cả hai)
MVP TỐI ĐA: 2 tuần
STACK: Flutter + Firebase, không backend riêng
BASE_SOURCE: (trống)               (đường dẫn khung dự án công ty, nếu có)
NGÂN SÁCH UA: 0                    (USD/tháng; mọi khoản chi vẫn qua G5)
NGÂN SÁCH MARKETING: 0
MAX_APPS: 1                        (số app cùng lúc ở setup…store-wait)
MAX_BUILDS: 1                      (số việc nặng cùng lúc: máy ảo ăn RAM)
MỨC FIX: mặc định                  (quick | mặc định | all — tham số của /team)
PHÁT HÀNH: web: không · android: production · ios: review
CỔNG: G1, G5, G6                   (cổng đang bật; G5 luôn bật; thêm G4 nếu muốn duyệt trước khi nộp store)
ĐIỂM TỰ DUYỆT: 80                  (dùng khi G1 tắt)
T0: bỏ qua                         (bỏ qua | chạy trước)
SCOUT_MỖI: 7                       (ngày)
SCOUT_TỰ_XOAY: 3                   (số vòng scout 0 KEEP liền nhau điều phối tự đổi ngách/nước chạy tiếp trước khi hỏi anh; 0 = luôn hỏi)
TỰ_CHỌN_SAU: 4                     (giờ; mục INBOX loại H anh chưa trả lời quá số giờ này thì điều phối tự chọn phương án em khuyên; 0 = luôn chờ anh; cổng G không bao giờ tự chọn)
TỰ_CHỌN_MỖI_NGÀY: 3                (số mục tối đa được tự chọn mỗi ngày)
GIỜ_BÁO_CÁO: 08
HQ: bật                            (bật | tắt — trang Trụ sở luôn chạy qua launchd)
HQ_PORT: 7710
TICK_MAX_GAP_HOURS: 6
MAX_JOB_HOURS: 12
CHILD_FLAGS: --dangerously-skip-permissions
CHILD_MODEL: (trống)               (trống = theo cài đặt của máy)
SECRETS: ~/.izi-company/<tên thư mục>/secrets.env
CHROME_PROFILE_DIR: izi-<tên thư mục>   (thư mục profile Chrome riêng của công ty; trống = dùng profile mặc định của máy)
CHROME_DEVICE_ID: (trống)          (mã trình duyệt của extension Claude trong profile đó; setup ghi sau khi anh chọn)
TEAM_ID_APPLE: KJ448VSKKK
BUNDLE_PREFIX: io.izisoft
GITHUB_OWNER: lehongphuong
REPO_APP: private                  (private | không tạo repo từ xa)
```
`company.sh` đọc các dòng `KHÓA: giá trị`; phần trong ngoặc ở cuối dòng là chú thích, và giá trị chỉ là một cặp ngoặc (`(trống)`) được đọc là trống. Dòng không dùng thì để trống sau dấu hai chấm hoặc ghi `(trống)`, đừng ghi chữ khác.

## company/STATE.md
```
STATUS: RUNNING | PAUSED
BẮT ĐẦU: 2026-12-01
Lượt gần nhất: 2026-12-03 08:02 · mở 3 việc · inbox 2 mở
Báo cáo gần nhất: 2026-12-03
Scout gần nhất: 2026-W49

## Việc kế tiếp
- sitestamp: chờ lab.spec xong → dựng thư mục app

## Nhật ký
- 12-03 08:02 mở sitestamp.build, sitestamp.mkttick; G1 → INBOX
```
Nhật ký mỗi lượt một dòng ≤200 ký tự; quá 150 dòng thì cắt nửa đầu sang `company/runs/STATE_LOG.md`.

## company/PORTFOLIO.md
```
| App | IDEA | Giai đoạn | Marketing | Thư mục | Phát hành | Việc kế tiếp | Cập nhật |
|---|---|---|---|---|---|---|---|
| sitestamp | IDEA-007 | build | pre | apps/sitestamp | - | đợt B2 đang làm 3/9 tính năng | 2026-12-03 |
```
Giai đoạn: `spec` · `t0` · `setup` · `build` · `qa` · `release` · `store-wait` · `live` · `scaled` · `iterating` · `killed`. Marketing: `off` · `t0` · `pre` · `launch` · `live` · `paused`. Giữ đúng thứ tự cột: `company.sh` đọc 5 cột đầu.

## company/INBOX.md — mỗi việc một khối, mới nhất ở trên
```
### G1-003 [MỞ] Chọn ý tưởng vòng 2026-W49 — 2026-12-02
App: (chưa có) · Team: scout
Cần anh quyết: chọn 1 ý tưởng để làm (có thể chọn thêm ý tưởng dự phòng)
| Mã | Tên | Một câu | Điểm | Bằng chứng nỗi đau | Đối thủ · doanh thu | Lý do KHÔNG làm | Validator |
| IDEA-007 | … | … | 78 | 11 trích dẫn / 3 nguồn | … | … | ĐỦ ĐỂ BUILD |
Em khuyên: IDEA-007 vì …
Trả lời: /company approve G1-003 IDEA-007      (hoặc /company reject G1-003 "lý do")
```
Mã: `G1|G4|G5|G6|H` + số tăng dần, không dùng lại. Trạng thái trong ngoặc vuông: `[MỞ]` → `[XONG <ngày>: <trả lời>]`. Anh có thể trả lời bằng lệnh hoặc ghi dòng `→ Trả lời: …` ngay dưới khối; lượt sau điều phối đọc, làm theo, đổi trạng thái. Khối `[XONG]` quá 14 ngày chuyển sang `company/runs/INBOX_ARCHIVE.md`.

## company/ORDERS.md — lời dặn cho lượt sau, mới nhất ở trên
```
# Lời dặn của anh cho lượt sau

Anh dặn ở Trụ sở (Nhắn team → Để cho lượt sau). Điều phối đọc mục [MỞ] mỗi lượt.

### O-2 [MỞ] sitestamp.build — 2026-12-03 08:20
Màn chủ dùng tông xanh lá, bỏ đăng nhập Google.

### O-1 [XONG 2026-12-02: đã chèn vào lab.scout đang chạy] lab.scout — 2026-12-02 21:05
Ưu tiên ngách cho thợ xây dựng.
```
Chỉ `company.sh msg … next` thêm mục; chỉ điều phối đổi `[MỞ]` → `[XONG <ngày>: …]`.

## company/apps/<slug>.md — hồ sơ app
```
# SiteStamp (IDEA-007) — apps/sitestamp
Một câu: …
Track: sub · Thị trường: us · Bắt đầu: 2026-12-02 · Phát hành: -
Dự đoán của scout: <KPI và mốc D14/D30 chép từ MARKETING_BRIEF mục 8>

## 2026-12-03
Giai đoạn: build (ngày 2) · Marketing: pre tuần 1
Team code: đợt B2 · 3/9 tính năng merged · bug mở 0U 1H 2M
Marketing: 4 bài đã lên lịch, 1 chờ duyệt · nhóm dùng thử 12 người
Hôm nay đã làm: …
Vướng: …
Kế tiếp: …
```
Mỗi ngày đúng một khối, khối mới ở cuối. Số lấy từ `company.sh digest <slug>`, không tự ước.

## company/reports/YYYY-MM-DD.md — báo cáo ngày
```
# Báo cáo ngày 2026-12-03

**Cần anh quyết (2):** G1-003 chọn ý tưởng · H-004 tạo app trên Play Console cho SiteStamp
**Tóm tắt:** một đến ba câu: hôm qua tới hôm nay cái gì đã xong, cái gì đang chạy, cái gì kẹt.

| App | Giai đoạn | Tiến độ hôm nay | Bug mở | Marketing | Vướng | Dự kiến bước kế |
|---|---|---|---|---|---|---|
| SiteStamp | build ngày 2 | 3/9 tính năng (+2) | 0U 1H 2M | pre · 4 bài lên lịch | chưa có app trên Play | xong build ~12-06 |

## Ý tưởng
Vòng 2026-W49: 9 thẻ · 3 KEEP · 1 đang chờ anh chọn

## Việc đang chạy
- sitestamp.build 2h14m · sitestamp.mkttick xong 08:05

## Điều phối đã tự quyết hôm nay
- chọn thông điệp "…" cho SiteStamp theo đề xuất của strategist

## Số liệu sau phát hành        (chỉ khi có app live)
| App | Ngày thứ | Lượt cài | Trial | Trả tiền | D1 | D7 | Doanh thu | So với dự đoán |
```
Quy tắc viết: ≤60 dòng; dòng "Cần anh quyết" luôn đứng đầu, không có thì ghi `(không)`; con số phải là số script in ra, số chưa có ghi `n/a`; so với hôm qua thì ghi phần chênh trong ngoặc; không chép log. Bản gửi Lark là phần từ đầu tới hết bảng app (≤25 dòng) kèm đường dẫn file.

## CLAUDE.md của lab/
```
# Phiên này do izi-company mở, chạy không người
Không ai trả lời AskUserQuestion. Cấu hình đã có trong scout/CONFIG.md, không hỏi lại.
Việc chỉ người thật làm được: ghi STATUS: NEED_HUMAN + Lý do + Cần làm vào scout/STATE.md rồi dừng.
Cổng chọn ý tưởng (Bước 5) giữ nguyên: ghi NEED_HUMAN rồi dừng; izi-company sẽ chuyển câu hỏi cho chủ công ty.
Tài khoản nghiên cứu (Sensor Tower, AppMagic…) đã đăng nhập sẵn trong Chrome; tên biến đăng nhập lại nằm trong môi trường, không ghi giá trị vào file.
Trình duyệt: chỉ dùng profile Chrome riêng của công ty. Trước lệnh `mcp__claude-in-chrome__*` đầu tiên gọi `select_browser` với deviceId `<CHROME_DEVICE_ID>` (chủ công ty đã chọn lúc setup, không hỏi lại, không chọn trình duyệt khác). Không thấy deviceId đó trong `list_connected_browsers` → không dùng Chrome; việc bắt buộc cần web thì NEED_HUMAN `Cần làm: bash company/bin/company.sh chrome`.
```
(Dòng `Trình duyệt:` chỉ ghi khi CONFIG có `CHROME_DEVICE_ID`; ghi cả vào mục `## Tài khoản` của `CLAUDE.md` từng app.)
Kèm `lab/scout/CONFIG.md` do `/company-setup` ghi sẵn theo định dạng của izi-scout (`TRACK`, `THỊ TRƯỜNG`, `NỀN TẢNG`, `NGÂN SÁCH UA`, `MVP TỐI ĐA`, `STACK`, `SENSOR TOWER`, `APPMAGIC`, `NGÁCH ƯU TIÊN`).

## CLAUDE.md của app
```
# <Tên app> (IDEA-xxx) — phiên do izi-company mở, chạy không người
Không ai trả lời AskUserQuestion. Mọi câu hỏi "một lần" của /team-build, /team, /mkt-setup, /mkt lấy câu trả lời ở dưới.
Câu không có ở dưới: chọn phương án được khuyên và ghi giả định vào STATE. Việc chỉ người thật làm được:
STATUS: NEED_HUMAN + Lý do + Cần làm trong STATE của team mình rồi dừng. Không chi tiền, không tạo tài khoản mới.

## Trả lời sẵn cho izi-team
(giữ đúng tên hai tiêu đề `## Trả lời sẵn cho izi-team` / `izi-marketing`: skill của hai plugin tìm theo tên này)
- Yêu cầu: handoff/REQUIREMENTS.md · Thành phần và stack: <STACK của CONFIG; có base thì "theo base">
- ENV_MODE: local · DEPLOY_PERMISSION: yes · MỨC FIX: <CONFIG>
- PHÁT HÀNH: <CONFIG>   (chỉ áp dụng khi lệnh không có no-release)
- Bundle id / package: <BUNDLE_PREFIX>.<slug> · Apple team: <TEAM_ID_APPLE>
- Firebase: chưa có thì tạo mới, tên izi-<slug>
- Listing store: lấy handoff/MARKETING_BRIEF.md mục 4 và mkt/aso/ làm bản gốc
- Email hỗ trợ và URL chính sách: biến SUPPORT_EMAIL, PRIVACY_BASE_URL trong môi trường

## Trả lời sẵn cho izi-marketing
- App, người dùng, thị trường, ngân sách: lấy từ handoff/MARKETING_BRIEF.md
- Giai đoạn: pre · Ngày ra mắt dự kiến: <hôm nay + MVP TỐI ĐA + 1 tuần>
- Chế độ duyệt: auto · Ngân sách KOC/Ads: <NGÂN SÁCH MARKETING>
- Thông điệp tuần 1: chọn phương án strategist khuyên
- Kênh: các tài khoản `connected` trong Post for Me; chưa có kênh nào thì vẫn soạn và duyệt bài, để ở approved

## Tài khoản
Giá trị nằm trong biến môi trường (izi-company nạp sẵn). Tên biến: xem `bash ../../company/bin/company.sh secret-keys`.
Không ghi giá trị vào bất kỳ file nào trong repo.
```

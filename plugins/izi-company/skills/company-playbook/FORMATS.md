# Định dạng file của izi-company

```
<workspace>/                 nơi gõ /company-setup và /company; launchd chạy ở đây
  company/
    CONFIG.md                câu trả lời một lần lúc setup (không có bí mật)
    SETUP.md                 kết quả kiểm môi trường và tài khoản: cái gì có, cái gì thiếu, khả năng nào bị tắt
    STATE.md                 trạng thái điều phối (chỉ /company ghi)
    PORTFOLIO.md             mỗi app một dòng
    INBOX.md                 việc chờ anh quyết
    ORDERS.md                lời dặn của anh cho lượt sau + lời anh giao thẳng CEO (việc `company`; anh gửi từ Trụ sở; điều phối xử lý ở Bước 2)
    DECISIONS.md             nhật ký quyết định (của anh và của CEO; quyết định của CEO có mã D-<n>)
    BRAND.md                 nhận diện công ty và bảng kênh mạng xã hội (Brand ghi)
    brand/                   logo, avatar-<nền tảng>.png, cover-<nền tảng>.png; brand/tt-<nước>/ cho bộ kênh thị trường, brand/<slug>/ cho bộ riêng của app; SIGNUP.md hồ sơ đăng ký tài khoản còn thiếu
    LEDGER.md                sổ chi: mỗi khoản G5 đã duyệt một dòng (CEO ghi)
    OPS_LOG.md               mỗi thao tác tạo/sửa trên console/web một dòng (Ops, Infra, Brand, agent team con)
    STAFF.md                 nhân sự: mỗi agent do HR tuyển một dòng NV-<nnn> (`company.sh staff` ghi)
    hr/                      hồ sơ tuyển của HR
      REQ-<nnn>.md           một lần tuyển: nhu cầu, đã soát, JD, phỏng vấn, kết luận
      REQ-<nnn>/             bản nháp agent.md, SKILL.md và trial/ (đầu ra phỏng vấn)
      out/STAFF-<vai>.md     kết quả việc cấp công ty của nhân viên
    apps/<slug>.md           hồ sơ một app: mỗi ngày thêm một khối
    reports/YYYY-MM-DD.md    báo cáo ngày của cả công ty
    runs/YYYY-MM-DD/         log từng lần mở team con và từng lượt tick   (không commit)
    bin/company.sh, cs-*.sh, hq.py, hq_*.py, hq.html, hq-ui/   bản chép của script, các mảng và trang Trụ sở   (không commit)
    .backup.git/             git riêng của sao lưu (worktree = gốc workspace; `company.sh backup`)   (không commit)
    .jobs/                   sổ việc chạy nền                              (không commit)
      <việc>.job               pid, start, dir, log, prompt, sid (mã phiên Claude Code), resumed
      <việc>.exit              mã thoát
      <việc>.msgs / .msgs.done lời nhắn của anh (JSON mỗi dòng) / lúc hook giao cho team
      .tick-last, .tick-seen   lượt điều phối gần nhất (pid, sid, start, end, rc, lý do) / lần tick gần nhất
      hq.port, hq.pid, hq.token   server Trụ sở (token quyền 600)
      hq-index.sqlite          chỉ mục dẫn xuất của Trụ sở: số liệu mỗi ngày để vẽ xu hướng (xoá được, tự dựng lại)
      .backup-last, .backup.lock   lần sao lưu gần nhất (ts, rc, files, commit, pushed) / khoá
  lab/                       izi-scout chạy ở đây: lab/scout/ (và lab/mkt/ khi thử ý tưởng t0)
    CLAUDE.md                câu trả lời sẵn cho /scout
  lab-<track>/               thêm một lab cho mỗi track chạy song song (lab-ads/, lab-sub/…), cấu trúc như lab/
  apps/<slug>/               mỗi app một repo riêng: handoff/ qa/ mkt/ + mã nguồn + CLAUDE.md
    handoff/OPS.md           chuẩn bị store: mỗi mã việc của Platform Ops một dòng (Ops ghi)
    handoff/INFRA.md         hạ tầng production: URL, nơi chạy, cách deploy lại (Infra ghi; release đọc)
    handoff/STAFF-<vai>.md   kết quả việc <slug>.<vai> của nhân viên izi-staff (nhân viên ghi; CEO đọc qua status/digest)
```

`apps/` nằm ngoài `lab/` có chủ ý: hook của izi-scout tìm `scout/STATE.md` ngược lên 8 cấp thư mục; để app trong cùng nhánh với `scout/` thì phiên build app sẽ bị hook của scout giữ lại.

## company/CONFIG.md
```
TÊN: IZI Software
TRACK: vn                          (sub | ads | vn, nhiều thì cách nhau dấu phẩy — chép sang lab/scout/CONFIG.md)
THỊ TRƯỜNG: vn                     (vn | global | both — cho marketing)
BRAND_MODE: chung+riêng            (chung+riêng | chung | riêng)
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
CỔNG: G1, G5                       (G5, G7 luôn bật; G6 chỉ hỏi khi dừng app có người dùng; thêm G4 nếu muốn duyệt trước khi nộp store)
CEO: tự quyết                       (tự quyết | hỏi anh — "hỏi anh" = hành vi cũ: mọi QUYẾT thành mục H)
ĐIỂM TỰ DUYỆT: 80                  (dùng khi G1 tắt)
T0: bỏ qua                         (bỏ qua | chạy trước)
SCOUT_MỖI: 7                       (ngày)
SCOUT_TỰ_XOAY: 3                   (số vòng scout 0 KEEP liền nhau điều phối tự đổi ngách/nước chạy tiếp, mỗi lab tối đa một vòng mỗi 24h; hết lượt thì CEO tự chọn hướng không tốn tiền, chỉ hướng cần tiền mới thành G5)
TỰ_CHỌN_SAU: 4                     (giờ; chỉ còn áp cho mục H cũ không có dự phòng đang chạy: anh chưa trả lời quá số giờ này thì điều phối tự chọn phương án em khuyên; 0 = luôn chờ anh; cổng G không bao giờ tự chọn)
TỰ_CHỌN_MỖI_NGÀY: 3                (số mục tối đa được tự chọn mỗi ngày)
GIỜ_BÁO_CÁO: 08
HQ: bật                            (bật | tắt — trang Trụ sở luôn chạy qua launchd)
HQ_PORT: 7710
HQ_PUBLIC_HOST: (trống)            (vd hq.izisoft.io — `company.sh hq tunnel setup` ghi; có giá trị thì Trụ sở mở được từ xa sau Cloudflare Access)
HQ_ALLOW_EMAIL: (trống)            (email được vào Trụ sở từ xa, cách nhau dấu phẩy — setup ghi)
HQ_ACCESS_AUD: (trống)             (aud của ứng dụng Access — setup ghi; thiếu thì hq.py chặn mọi truy cập từ xa)
HQ_ACCESS_TEAM: (trống)            (vd <team>.cloudflareaccess.com — setup ghi)
TICK_MAX_GAP_HOURS: 6
TICK_KHI_VIỆC_XONG: bật            (bật | tắt — việc nền thoát là gọi lượt điều phối, không đợi lịch 30 phút)
TICK_GOM_PHÚT: 10                  (việc xong thì chờ bấy nhiêu phút, mọi việc xong trong khoảng đó dồn vào một lượt; 0 = gọi ngay)
KHI_RẢNH: bật                      (bật | tắt — máy rảnh thì CEO tự lấp: sửa bug còn lại của app đang chờ anh, scout sớm tối đa một vòng/ngày)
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
DEPLOY_DOMAIN: (trống)             (tên miền công ty đã có, vd izisoft.app; khoá Cloudflare/SSH nằm trong file bí mật)
SOCIAL_EMAIL_DOMAIN: (trống)       (tên miền con nhận email đăng ký tài khoản MXH qua Cloudflare Email Routing; trống = social.<DEPLOY_DOMAIN>; không bao giờ là tên miền gốc)
PLAY_DEVELOPER_ACCOUNT: (trống)    (tên tài khoản nhà phát triển trên Play Console dùng cho app của công ty)
HẠ TẦNG: (trống)                   (tóm tắt setup tự ghi: "server có · cloudflare có" / "chưa có server → trang tĩnh miễn phí, backend chờ anh")
STAFF_REPO_URL: https://github.com/lehongphuong/izi-company-plugin.git  (repo chứa plugins/izi-staff; HR push vào đây)
HR_TỐI_ĐA_TUẦN: 2  (số REQ tối đa được đưa lên G7 mỗi tuần)
BACKUP: tắt                        (bật | tắt — `company.sh backup init` bật; sao lưu mỗi ngày sau GIỜ_BÁO_CÁO)
BACKUP_REPO: (trống)               (<owner>/<tên> repo GitHub PRIVATE nhận bản sao lưu — backup init ghi)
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

### G7-002 [MỞ] Tuyển Biên tập nội dung (content-editor) — 2026-12-05
App: geomsu-jlpt · Team: hr
Vì sao: H-014 mục 2 — cần ≥300 mục N3 trước 2026-12-24; đã soát izi-team:demo-data, izi-marketing:writer: không đủ (lý do trong REQ)
Làm: viết lô mục từ vựng theo schema app, đối chiếu JMdict bằng script, tự soát 2 lượt, nhập ở trạng thái chưa kiểm · Không làm: xuất bản, đánh dấu đã kiểm
Phỏng vấn: 20 mục — 20/20 đúng cách đọc, 2 cờ nghĩa · mẫu company/hr/REQ-003/trial/
Chi phí: ~25 phút máy / 100 mục · 0 USD ngoài gói Claude
Rủi ro: nghĩa tiếng Hàn vẫn cần người soát (H-014 mục 2 còn lại ≈2–3 giờ)
Chi tiết: company/hr/REQ-003.md
Anh chọn:
  a) tuyển — HR đưa vào izi-staff, cài lên máy, CEO giao việc thử việc
  b) tuyển nhưng sửa — ghi điều cần sửa trong trả lời
  c) không tuyển — giữ việc tay
Em khuyên: a) — <một câu>
Trả lời: /company approve G7-002 a   ·   /company approve G7-002 b "…"   ·   /company approve G7-002 c

### H-012 [MỞ] Việc tay cho SiteStamp — 2026-12-03
App: sitestamp · Team: ops
Cần anh làm (không chặn):
- asc.subs: ký Paid Apps Agreement — App Store Connect → Business → Agreements → Paid Apps → View and Agree; thêm thuế và ngân hàng · mở khoá: sitestamp.ops asc.subs
- play.app: xác minh danh tính — Play Console → Settings → Developer account → Verify identity · mở khoá: sitestamp.ops play.app · thử lại 12-03 14:10
Trong lúc chờ: iOS nộp bản chưa bật subscription (paywall ẩn), Android dừng ở bản build; mọi việc khác vẫn chạy (D-14)
Trả lời: /company done H-012      (làm xong phần nào thì ghi rõ: /company done H-012 "xong asc.subs")
```
Mục loại H chỉ dành cho việc tay, không bao giờ cho tiền (chi tiền luôn là mục G5) (danh sách "Luôn cần chủ công ty" trong mẫu `## Quyền tự làm (izi-company)` cuối file này; PIPELINE.md mục "Luôn cần anh" có cùng danh sách) và luôn có dòng `Trong lúc chờ: <phương án dự phòng CEO đã cho chạy>`; không có dự phòng thì ghi `Trong lúc chờ: <việc X> đứng yên, việc khác vẫn chạy`. Mỗi app chỉ một mục "Việc tay cho <app>" đang `[MỞ]`; việc tay mới của app đó thêm dòng vào mục đang mở. Dòng việc nào có kết quả agent nhìn thấy được (tài khoản/kênh đã tạo, đã đăng nhập, đã ký, đã upload, đã xuất bản) phải kèm `· mở khoá: <việc> [<mã>]` — đúng việc CEO sẽ chạy khi việc tay xong, việc đó tự kiểm "đã có" trước khi làm. CEO tự thử lại theo PIPELINE "Việc tay tự kiểm" và thêm `· thử lại <MM-DD HH:MM>`; việc đó thấy đã xong thì dòng thành `- ✓ <MM-DD HH:MM> tự thấy xong — <dòng cũ>`; mọi dòng ✓ (hoặc anh `done`) → `[XONG <ngày>: …]`. Câu hỏi chọn cách làm (`Loại: QUYẾT`) không vào INBOX khi `CEO: tự quyết`, trừ phương án cần tiền (G5) hoặc dừng app có người dùng (G6).

Mục G7 (tuyển nhân sự) chỉ CEO ghi, khi việc `company.hr` kết luận `ĐỀ XUẤT TUYỂN` (REQ `Trạng thái: chờ G7`); dòng `G7:` trong REQ trỏ về mã mục. G7 không tắt được và không bao giờ tự chọn khi anh im lặng. Anh trả lời → CEO đổi REQ: `a`/`b` → `duyệt` (rồi mở `company.hr` `onboard`, ghi chú của `b` đi kèm lệnh), `c` → `không tuyển`, mục TAY gốc giữ nguyên.

Mã: `G1|G4|G5|G6|G7|H` + số tăng dần, không dùng lại. Trạng thái trong ngoặc vuông: `[MỞ]` → `[XONG <ngày>: <trả lời>]`. Anh có thể trả lời bằng lệnh hoặc ghi dòng `→ Trả lời: …` ngay dưới khối; lượt sau điều phối đọc, làm theo, đổi trạng thái. Khối `[XONG]` quá 14 ngày chuyển sang `company/runs/INBOX_ARCHIVE.md`.

## company/ORDERS.md — lời dặn cho lượt sau, mới nhất ở trên
```
# Lời dặn của anh cho lượt sau

Anh dặn ở Trụ sở (Nhắn team → Để cho lượt sau). Điều phối đọc mục [MỞ] mỗi lượt.

### O-3 [XONG 2026-12-03 09:12: em đã mở sitestamp.mkt chạy video đầu, hẹn đăng 19:00 hôm nay; kênh TikTok chưa nối nên mở sitestamp.ops pfm.channels] company — 2026-12-03 09:05
Sao sitestamp chưa có video nào? Kiểm tra rồi cho chạy marketing.

### O-2 [MỞ] sitestamp.build — 2026-12-03 08:20
Màn chủ dùng tông xanh lá, bỏ đăng nhập Google.

### O-1 [XONG 2026-12-02: đã chèn vào lab.scout đang chạy] lab.scout — 2026-12-02 21:05
Ưu tiên ngách cho thợ xây dựng.
```
Chỉ `company.sh msg … next` thêm mục; chỉ điều phối đổi `[MỞ]` → `[XONG <ngày>: …]`.

## company/DECISIONS.md — mỗi quyết định một dòng, mới nhất ở dưới
```
# Nhật ký quyết định

| Ngày | Ai | App | Quyết định | Lý do | Mã |
|---|---|---|---|---|---|
| 2026-12-02 | anh | lab | G1-003 chọn IDEA-007 | | |
| 2026-12-03 | CEO | sitestamp | team hỏi giữ lời hứa "biên tập viên người thật" → c) bỏ lời hứa, copy "nội dung được soát kỹ" | không tốn tiền, giữ ngày ra mắt | D-14 |
```
`Ai`: `anh` · `anh (Trụ sở)` · `CEO` · `điều phối (tự chọn)` · `setup`. `Mã` ghi cho mọi dòng `Ai` = `CEO` hoặc `điều phối (tự chọn)`: `D-<n>`, n = mã D lớn nhất trong file + 1, không dùng lại; dòng `Ai` = `anh`/`anh (Trụ sở)` trả lời một cổng G7 ghi mã mục đó (`G7-<nnn>`); dòng khác để trống ô cuối (dòng 5 ô do `company.sh` tự ghi vẫn hợp lệ). Dòng của CEO ghi thẳng vào cuối bảng, đủ 6 ô. Anh đảo một quyết định bằng `/company reject D-<n> "…"`: CEO ghi một dòng mới (mã D mới) nêu `đảo D-<n>`. Workspace cũ có bảng 5 cột → `/company-setup check` thêm cột `Mã` vào cuối dòng tiêu đề và dòng kẻ, dòng cũ để nguyên.

## company/LEDGER.md — sổ chi (CEO ghi khi một mục G5 được duyệt và khi biết số đã chi)
```
# Sổ chi

Mỗi khoản G5 anh đã duyệt một dòng. `company.sh ledger` cộng theo tháng so với NGÂN SÁCH UA + NGÂN SÁCH MARKETING.

| Ngày | Mã | Khoản | Duyệt (USD) | Đã chi (USD) | Mốc dừng | App |
|---|---|---|---|---|---|---|
| 2026-12-05 | G5-002 | TikTok Spark Ads 7 ngày | 50 | 12 | CPI > 0.8 USD sau 3 ngày thì dừng | sitestamp |
| 2026-12-06 | G5-003 | gói VPS 1 tháng | 6 | — | — | company |
```
Mỗi khoản G5 đã duyệt đúng một dòng; ô tiền là số USD (`—` = chưa chi); script lấy số đầu tiên trong ô. Chi thêm cho cùng khoản thì sửa ô `Đã chi`, không thêm dòng. `company.sh ledger` in tháng này đã duyệt / đã chi / còn lại (= `NGÂN SÁCH UA` + `NGÂN SÁCH MARKETING` − đã duyệt); mục G5 mới trong INBOX ghi "còn lại sau khoản này: <USD>".

## company/OPS_LOG.md — mỗi thao tác tạo/sửa trên console/web một dòng, mới nhất ở dưới
```
# Nhật ký thao tác trên nền tảng

Mỗi thao tác tạo/sửa trên console/dashboard một dòng (Ops, Infra, Brand, release, publisher).

| Ngày | Ai | Nền tảng | Việc | Kết quả | Link |
|---|---|---|---|---|---|
| 2026-12-03 09:12 | sitestamp.ops | App Store Connect | asc.app: tạo app record SiteStamp, SKU sitestamp | xong | https://appstoreconnect.apple.com/apps/67… |
| 2026-12-03 10:40 | company.brand | TikTok | sửa tên hiển thị → IZI Software, avatar, bio VN | xong | https://www.tiktok.com/@izisoftware |
```
`Ai` luôn là tên việc `<slug>.<vai>` (`sitestamp.ops`, `sitestamp.infra`, `company.brand`, `sitestamp.release`, `sitestamp.mkt`); agent team con dùng tên việc đang chạy nó. Không ghi khoá, mật khẩu, mã 2 bước vào file này; khoá mới chỉ ghi "đã lưu `<TÊN_BIẾN>`".

## company/STAFF.md — nhân sự (`company.sh staff` ghi)
```
# Nhân sự — agent do HR tuyển

Mỗi nhân viên một dòng. `company.sh staff` đọc/ghi; CEO giao việc theo cột Vai. Trạng thái: thử việc | chính thức | tạm nghỉ | nghỉ.

| Mã | Vai | Tên | Plugin | Tuyển | REQ | Trạng thái | Việc | Đạt/Trượt | Ghi chú |
|---|---|---|---|---|---|---|---|---|---|
| NV-001 | content-editor | Biên tập nội dung | izi-staff | 2026-12-05 | trực tiếp | thử việc | 0 | 0/0 | N3 geomsu-jlpt |
```
Cột theo `awk -F'|'`: `$2` Mã, `$3` Vai, `$4` Tên, `$5` Plugin, `$6` Tuyển, `$7` REQ, `$8` Trạng thái, `$9` Việc, `$10` Đạt/Trượt, `$11` Ghi chú. Vai đang làm việc = Trạng thái `thử việc` hoặc `chính thức`. Chỉ `company.sh staff` và `company.sh hire` ghi bảng; không sửa tay. `<vai>` khớp `^[a-z][a-z0-9-]{1,30}$`, không trùng loại việc gốc (`scout spec review setup build qa release feedback mkt mkttick ops infra brand hr company`); việc của nhân viên là `<app>.<vai>` (agent `izi-staff:<vai>`, skill `/izi-staff:<vai>`), STATE con ở `.izi-company` như ops. `init` tạo file chỉ có tiêu đề, câu giới thiệu và dòng đầu bảng.

## company/hr/REQ-<nnn>.md — một lần tuyển (HR ghi)
```
# REQ-003 Biên tập nội dung (content-editor) — 2026-12-05
Trạng thái: chờ G7
Loại: tuyển mới            (hoặc: sửa NV-001)
Nguồn: H-014 mục 2 · App: geomsu-jlpt · G7: G7-002
Vai: content-editor
Tên: Biên tập nội dung
Model: claude-opus-5-5
Kết luận: ĐỀ XUẤT TUYỂN   (hoặc: DÙNG izi-team:demo-data · KHÔNG TUYỂN ĐƯỢC — <lý do>)

## Nhu cầu
<việc gì, cho app nào, hạn nào, vì sao đang thiếu — 3–6 dòng>

## Đã soát agent có sẵn
| Agent | Gần nhất ở chỗ | Vì sao không đủ |
|---|---|---|

## Mô tả việc (JD)
- Làm: …
- Không làm: … (luôn có: không chi tiền, không đăng nhập danh tính mới, không đánh dấu thay người)
- Đầu vào: <file/đường dẫn cụ thể>
- Đầu ra: <file cụ thể> + `handoff/STAFF-<vai>.md`
- Công cụ: <danh sách tools> — <vì sao từng cái ngoài Read/Glob/Grep>
- Quyền: <phần nào của "Quyền tự làm" được dùng; không gì ngoài đó>

## Tiêu chí đạt (chấm thử việc)
1. … (đo được: số, tỉ lệ, kiểm bằng script)

## Việc thử việc
Lệnh: `/izi-staff:<vai> <tham số> thử` · Thư mục: apps/<slug> · Quy mô: <nhỏ>

## Phỏng vấn
Bản nháp chạy trên: <mẫu> · Kết quả: <điểm theo tiêu chí> · Mẫu đầu ra: `company/hr/REQ-003/trial/`
<≤15 dòng trích>

## Chi phí ước tính
<phút máy / lô; tiền ngoài gói Claude: 0 hoặc → G5>

## Rủi ro
- …

## Lịch sử
- 2026-12-05 10:20 HR mở REQ (nguồn H-014 mục 2)
```
Trạng thái (dòng `Trạng thái:`): `mở` → `phỏng vấn` → `chờ G7` → `duyệt` → `đã tuyển NV-nnn`; kết thúc khác: `dùng <plugin:agent>`, `không tuyển được`, `không tuyển`. Chỉ HR và `company.sh hire` đổi dòng này, trừ `chờ G7 → duyệt|không tuyển` do CEO đổi khi anh trả lời G7. Mỗi lần đổi thêm một dòng vào `## Lịch sử`. `company.sh hire` đọc `Trạng thái:`, `Loại:`, `Vai:`, `Tên:` và mã `G7:` trong dòng `Nguồn:` — giữ đúng tên các dòng này. Số REQ tăng dần, không dùng lại; mỗi 7 ngày tối đa `HR_TỐI_ĐA_TUẦN` REQ có `G7:`.

### Bản nháp trong `company/hr/REQ-<nnn>/`
- `agent.md`: frontmatter `name: <vai>`, `description:` (một đoạn, bắt đầu bằng tên tiếng Việt, kết thúc "Do skill /izi-staff:<vai> giao."), `tools:` (chỉ trong `Read, Glob, Grep, Bash, Write, Edit, MultiEdit, WebFetch, WebSearch, Skill, mcp__claude-in-chrome__*`; không `Agent`), `model:` (`claude-opus-5-5` | `claude-sonnet-5-5` | `claude-haiku-5-5`), `effort:`; thân theo khung agent nhân viên của skill `hr` (mục "Không làm" luôn có câu trung thực: không ghi rằng người viết/kiểm, không đánh dấu thay người).
- `SKILL.md`: frontmatter `name: <vai>`, `description:`; thân: đọc tham số, chuẩn bị biến, giao agent `izi-staff:<vai>`, kiểm đầu ra, ghi `handoff/STAFF-<vai>.md`, in một dòng `KẾT QUẢ: …`.
- `trial/`: đầu ra phỏng vấn. Không bao giờ nằm trong app.

Khi tuyển, `company.sh hire` chép hai file sang `plugins/izi-staff/agents/<vai>.md` và `plugins/izi-staff/skills/<vai>/SKILL.md` trong bản clone riêng của repo `STAFF_REPO_URL` (`~/.izi-company/<tên workspace>/staff-repo`); không ai sửa tay plugin `izi-staff`.

## company/BRAND.md — nhận diện và kênh (Brand ghi)
```
# Thương hiệu — IZI Software
Tên: IZI Software
Màu: chính #1F6FEB · đậm #0B1F3A · nhấn #FFB020 · nền #FFFFFF
Giọng: <một câu, vd "nói như người làm nghề, ngắn, có số, không hô khẩu hiệu">
Bio VN: <≤150 ký tự>
Bio EN: <≤150 ký tự>
Link: https://izisoft.app
Bộ nhận diện: company/brand/ (logo.svg, logo-512.png, avatar-<nền tảng>.png, cover-<nền tảng>.png) · bộ thị trường: company/brand/tt-<nước>/ · app: company/brand/<slug>/

## Bộ tt:kr
Tên kênh: IZI Software Korea · Ngôn ngữ: ko · Bio: <≤150 ký tự tiếng Hàn> (nghĩa: <bản tiếng Việt>) · Hồ sơ đăng ký: company/brand/tt-kr/SIGNUP.md

## Kênh
| Nền tảng | Phạm vi | Handle | Tên hiển thị | Avatar | Bio | Link | Số bài | Trạng thái | Kiểm lần cuối | Nước | Ngôn ngữ | Post for Me |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| TikTok | chung | @izisoftware | IZI Software | brand/avatar-tiktok.png | VN | https://izisoft.app | 0 | khớp | 2026-12-03 | vn | vi | spc_123 |
| YouTube | tt:kr | @izisoftware.kr | IZI Software Korea | brand/tt-kr/avatar-youtube.png | KO | https://izisoft.app | 0 | đã sửa (tạo mới) | 2026-12-03 | kr | ko | — |
| TikTok | tt:kr | — | IZI Software Korea | — | — | — | — | thiếu (TAY) | 2026-12-03 | kr | ko | — |
| TikTok | sitestamp | @chuyenluongthang | SiteStamp by IZI Software | brand/sitestamp/avatar-tiktok.png | EN | https://sitestamp.izisoft.app | 12 | đề xuất handle @sitestamp.app (4 biến thể đều bị chiếm) | 2026-12-03 | us | en | spc_456 |

## App → bộ kênh
| App | Nước | Bộ kênh | Ghi lúc |
|---|---|---|---|
| sitestamp | us | sitestamp | 2026-12-03 |
| hanjaflash | kr | tt:kr | 2026-12-03 |
```
`Phạm vi` = **bộ kênh**: `chung` · `tt:<nước>` · slug app. `Trạng thái`: `khớp` · `đã sửa` · `lệch (<ô>)` · `đề xuất handle <@mới>` · `chưa kiểm` · `chưa rõ` · `thiếu (TAY)` · `bỏ` (không áp dụng). Handle đề xuất nằm ngay trong ô Trạng thái, không có mục riêng; báo cáo ngày nhắc các dòng này. Kênh `thiếu (TAY)` có hồ sơ đăng ký `company/brand/<thư mục bộ>/SIGNUP.md` (email `<nền tảng>.<mã bộ>@social.<DEPLOY_DOMAIN>` chuyển về hộp thư công ty qua Cloudflare Email Routing — không tạo Gmail mới; khối "Nhịp tạo" ≤2 tài khoản/ngày/nền tảng + 3 ngày hâm nóng; agents/brand.md mục 4a), gom vào một mục H "tạo tài khoản cho bộ <bộ>"; trong lúc chờ marketing đăng các kênh đã có của bộ, không đăng sang bộ khác. Ba cột cuối thêm từ 0.5.0, nằm **sau** `Kiểm lần cuối` để script đọc cột Trạng thái như cũ; bảng cũ thiếu ba cột thì Brand thêm khi soát lại (dòng `chung`: nước theo `THỊ TRƯỜNG` của CONFIG). `Post for Me` = id tài khoản `connected` (Ops `pfm.channels` ghi), `—` khi chưa nối.

### Bộ kênh theo thị trường
Thuật toán TikTok/Reels/Shorts/Facebook phân phối theo người đang theo dõi và tương tác với kênh: một kênh đăng lẫn nhiều nước/ngôn ngữ thì bài của nước nào cũng bị đẩy cho sai người, tương tác thấp, cả kênh tụt. Vì vậy **mỗi tài khoản thuộc đúng một bộ kênh, mỗi bộ một nước (một ngôn ngữ)**, và app chỉ đăng lên bộ của mình.
- `chung` — kênh công ty, nước theo `THỊ TRƯỜNG` của CONFIG: `vn` → `vn`; `global` → `us`; `both` → `vn,us` (bài VN và EN tách theo kênh như CHANNELS.md của izi-marketing).
- `tt:<nước>` — bộ thị trường, tên `<TÊN> <Tên nước tiếng Anh>`, **mọi app cùng nước dùng chung** (mỗi nước tạo tài khoản một lần). Mặc định cho app ở nước khác kênh chung khi `BRAND_MODE: chung+riêng`.
- `<slug>` — bộ riêng `<Tên app> by <TÊN>`: khi `BRAND_MODE: riêng`, hoặc `company/apps/<slug>.md` có dòng `Kênh riêng: có`, hoặc app đã có bộ riêng từ trước (giữ). `Kênh riêng: có` chỉ đặt khi app **đã chứng minh được** (CEO đặt ở G6 `MỞ RỘNG` ngày 30, hoặc anh tự ghi) — không đặt lúc setup: mỗi bộ riêng là thêm tài khoản TikTok/Instagram/X phải đăng ký tay, tài khoản mới trống dễ bị nền tảng nghi, và chia nhỏ người theo dõi. 10 app ở 3 nước = 3 bộ `tt:<nước>`, không phải 10 bộ.
- `BRAND_MODE: chung` — mọi app dùng `chung` (chấp nhận đăng lẫn nước).
- Nước của app: dòng `Thị trường:` của `company/apps/<slug>.md` (mã nước đầu tiên; `global` → `us`). Ngôn ngữ và múi giờ mặc định theo nước:

| Nước | Ngôn ngữ | Múi giờ | | Nước | Ngôn ngữ | Múi giờ |
|---|---|---|---|---|---|---|
| vn | vi | Asia/Ho_Chi_Minh | | in | en (hi khi brief ghi) | Asia/Kolkata |
| us | en | America/New_York | | id | id | Asia/Jakarta |
| gb | en | Europe/London | | th | th | Asia/Bangkok |
| kr | ko | Asia/Seoul | | ph | en | Asia/Manila |
| jp | ja | Asia/Tokyo | | br | pt | America/Sao_Paulo |
| tw | zh-Hant | Asia/Taipei | | de/fr/es/mx | de/fr/es/es | múi giờ thủ đô |

Nước không có trong bảng → ngôn ngữ chính thức đầu tiên của nước, múi giờ thủ đô.
- Ai đọc sổ này: Ops `pfm.channels` (nối đúng tài khoản, ghi id), mkt-setup (kênh của app = các dòng của bộ app, không phải mọi tài khoản đã nối), publisher (đăng theo handle/id, không theo tên nền tảng), Trụ sở.

## apps/<slug>/handoff/OPS.md — chuẩn bị store (Platform Ops ghi)
```
# Chuẩn bị store — SiteStamp
Cập nhật: 2026-12-03 09:40 · OPS: 7 xong · 1 vướng TAY (asc.subs)

| Mã việc | Việc | Trạng thái | Kết quả / link | Ghi chú |
|---|---|---|---|---|
| asc.bundle | Bundle ID io.izisoft.sitestamp | xong | https://developer.apple.com/account/resources/identifiers/… | |
| asc.app | app record App Store Connect | xong | APP_STORE_APP_ID 67… | |
| asc.subs | subscription group + sản phẩm | vướng TAY | | vướng TAY: ký Paid Apps Agreement — App Store Connect → Business → Agreements → View and Agree |
| asc.apns | APNs key | bỏ | | REQUIREMENTS không có push |
| play.app | tạo app trên Play Console | xong | PLAY_PACKAGE io.izisoft.sitestamp | |
| play.content | App content (privacy, app access, ads, rating, audience, data safety…) | xong | | |
| play.sa | service account cho Play | đã có | PLAY_SERVICE_ACCOUNT_JSON | |
| pfm.key | API key Post for Me | xong | đã lưu POST_FOR_ME_API_KEY | |
| pfm.channels | nối kênh theo BRAND.md | xong | TikTok sitestamp, FB Page chung | |
| admob.app | app + ad unit AdMob | bỏ | | track sub |
| rc.project | RevenueCat project, entitlement, offering, product | xong | khoá public SDK ở INFRA.md | |
```
Đủ 11 mã việc trên, đúng thứ tự, mỗi mã một dòng. Cột 1 là mã việc, cột 3 đúng một trong `xong | đã có | vướng TAY | bỏ | chưa xong` (`bỏ` = không áp dụng, lý do ở Ghi chú; `chưa xong` = đang chờ việc khác hoặc lỗi tạm, Ghi chú `chờ <…>` / `lỗi: <…>`, CEO mở lại `<app>.ops` lượt sau, tối đa một lần mỗi ngày) — `company.sh digest` đếm theo hai cột này. Dòng `vướng TAY` có Ghi chú bắt đầu bằng `vướng TAY: <việc anh làm, đúng trang + nút>`. Không ghi giá trị bí mật; khoá chỉ ghi tên biến.

## apps/<slug>/handoff/INFRA.md — hạ tầng production (Infra ghi, agent release đọc)
```
# Hạ tầng production — SiteStamp
Kiểm lần cuối: 2026-12-03 10:05 · INFRA: trang tĩnh https://sitestamp-legal.pages.dev · backend https://sitestamp-api.izisoft.app · vướng TAY: không

| Thứ | URL production | Nơi chạy | Cách deploy lại | Healthcheck | Ngày kiểm |
|---|---|---|---|---|---|
| Trang tĩnh: chính sách quyền riêng tư | https://sitestamp-legal.pages.dev/legal/privacy | Cloudflare Pages `sitestamp-legal` | `wrangler pages deploy site --project-name sitestamp-legal` | `curl -fsS -o /dev/null -w '%{http_code}' <url>` = 200 | 2026-12-03 |
| Trang tĩnh: điều khoản | https://sitestamp-legal.pages.dev/legal/terms | như trên | như trên | như trên | 2026-12-03 |
| Trang tĩnh: hỗ trợ | https://sitestamp-legal.pages.dev/support | như trên | như trên | như trên | 2026-12-03 |
| Backend API | https://sitestamp-api.izisoft.app | server `/srv/izi/sitestamp/`, docker compose | `ssh -i "$SERVER_SSH_KEY_PATH" -p "${SERVER_SSH_PORT:-22}" "$SERVER_SSH_USER@$SERVER_SSH_HOST" 'cd /srv/izi/sitestamp && git pull && docker compose up -d --build'` | `curl -fsS https://sitestamp-api.izisoft.app/health` | 2026-12-03 |
| Web admin | không cần | — | — | — | 2026-12-03 |

## Khoá public (không bí mật)
- RevenueCat public SDK key: iOS appl_… · Android goog_…
- AdMob ad unit: (không có — track sub)

## Thiếu
- (không)

## Cần CEO quyết          (chỉ khi có; khối như §2 "Team con hỏi")
Loại: QUYẾT
Lý do: …
Phương án: a) … · b) … · c) …
Khuyên: <chữ> — <vì sao>
Lúc: <YYYY-MM-DD HH:MM>
```
Dòng `Kiểm lần cuối: <ngày giờ> · INFRA: …` chỉ Infra ghi, và có dòng này mới coi việc `infra` là xong. Ops chỉ được tạo/sửa mục `## Khoá public (không bí mật)`, không đụng phần khác. Mục `## Cần CEO quyết` có khối → `company.sh status` in `infra QUYẾT: <Lý do>`; CEO trả lời vào `CLAUDE.md` app rồi mở lại `<app>.infra`. Mọi tên của app là subdomain một cấp (`<slug>-api`, `<slug>-admin`, `<slug>-legal`), không bao giờ `api.<slug>.…`.
Ô đầu của trang tĩnh bắt đầu bằng `Trang tĩnh`, của backend bằng `Backend` — `company.sh status` lấy URL https đầu tiên của hai loại dòng này. Thứ không cần ghi `không cần` ở cột URL; thiếu thì ghi `thiếu server` ở cột URL và dòng ở mục Thiếu nêu dự phòng đang chạy. Lệnh deploy lại dùng tên biến của file bí mật (`$SERVER_SSH_HOST`…), không ghi giá trị.

## apps/<slug>/handoff/STAFF-<vai>.md — kết quả việc của nhân viên (nhân viên ghi, CEO đọc qua `status`/`digest`)
```
# <Tên> (<vai>) — <app>
Trạng thái: xong | đang làm | vướng QUYẾT | vướng TAY
Kết quả: <một dòng: làm được gì, số lượng>
Lần cuối: <YYYY-MM-DD HH:MM> · việc <app>.<vai> · <thử|đủ>

## Chi tiết
…

## Cần CEO quyết          (chỉ khi vướng QUYẾT; khối như PIPELINE "Team con hỏi")
Lý do: …
Phương án: a) … · b) …
Khuyên: …
Dự phòng: …
Lúc: …

## Việc tay                (chỉ khi vướng TAY: đúng trang + nút; tiền → ghi (G5))
```
Việc cấp công ty (không thuộc app) ghi cùng mẫu vào `company/hr/out/STAFF-<vai>.md`. `company.sh status`/`digest` in mỗi file `    <vai>: <Trạng thái> · <Kết quả>`; có `## Cần CEO quyết` với dòng `Lý do:` thì in thêm `    <vai> QUYẾT: <Lý do>` (cả khi `--stable`). CEO trả lời như mọi QUYẾT (dòng trong `## Quyết định của CEO (izi-company)` của `CLAUDE.md` app, rồi mở lại `<app>.<vai>`); `vướng TAY` → mục H của app. Không ghi giá trị bí mật; sản phẩm của nhân viên không bao giờ ghi là người viết hay người kiểm.

## company/apps/<slug>.md — hồ sơ app
```
# SiteStamp (IDEA-007) — apps/sitestamp
Một câu: …
Track: sub · Thị trường: us · Bắt đầu: 2026-12-02 · Phát hành: - · Ra mắt dự kiến: 2026-12-06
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

**Cần anh quyết (2):** G1-003 chọn ý tưởng · G5-004 Spark Ads 50 USD cho SiteStamp (còn lại sau khoản này: 44 USD)
**Việc tay của anh (không chặn):** H-012 ký Paid Apps Agreement cho SiteStamp — trong lúc chờ: iOS nộp bản chưa bật subscription
**Nhân sự:** 3 người (1 thử việc, 2 chính thức) · REQ mở: REQ-004 chờ G7-003 · hôm nay: NV-001 đạt thử việc
**Kẹt:** (không)
**Ngân sách tháng 12:** duyệt 56 · đã chi 12 · còn lại 94 / 150 USD (UA + marketing)
**Tóm tắt:** một đến ba câu: hôm qua tới hôm nay cái gì đã xong, cái gì đang chạy, cái gì kẹt.

| App | Giai đoạn | Tiến độ hôm nay | Bug mở | Marketing | Vướng | Dự kiến bước kế |
|---|---|---|---|---|---|---|
| SiteStamp | build ngày 2 | 3/9 tính năng (+2) | 0U 1H 2M | pre · 4 bài lên lịch | ops: 1 vướng TAY (asc.subs) | xong build ~12-06 |

## Ý tưởng
Vòng 2026-W49: 9 thẻ · 3 KEEP · 1 đang chờ anh chọn

## Việc đang chạy
- sitestamp.build 2h14m · sitestamp.mkttick xong 08:05

## CEO đã quyết hôm nay
- D-14 SiteStamp: team hỏi giữ lời hứa "biên tập viên người thật" → c) bỏ lời hứa, đổi copy (không tốn tiền, giữ ngày ra mắt)
- D-15 SiteStamp: chọn thông điệp tuần 1 "…" theo đề xuất của strategist
- H-009 em tự chọn b) sau 4h anh chưa trả lời
Anh đảo lại: /company reject D-<n> "lý do"

## Số liệu sau phát hành        (chỉ khi có app live)
| App | Ngày thứ | Lượt cài | Trial | Trả tiền | D1 | D7 | Doanh thu | So với dự đoán |
```
Quy tắc viết: ≤60 dòng; dòng "Cần anh quyết" luôn đứng đầu và chỉ gồm cổng G, không có thì ghi `(không)`; dòng "Việc tay của anh (không chặn)" liệt kê mục H đang mở kèm phần `Trong lúc chờ`, không có thì `(không)`; dòng "Nhân sự" lấy số người và trạng thái từ `company.sh staff list`, REQ chưa kết thúc từ khối `NHÂN SỰ` của `company.sh status`, phần "hôm nay" là tuyển/đạt/trượt/nghỉ trong ngày (không có thì bỏ phần này); chưa có STAFF.md và không có REQ thì `(chưa có)`; dòng "Kẹt" liệt kê việc mà team con hỏi cùng một lý do lần thứ 3 (CEO không mở lại, việc đó đứng yên): `<việc>: <lý do> (D-<n>, D-<m>)`, không có thì `(không)`; dòng ngân sách lấy từ `company.sh ledger`; mục "CEO đã quyết hôm nay" liệt kê mọi dòng DECISIONS hôm nay có `Ai` = `CEO` (kèm mã D) hoặc `điều phối (tự chọn)`, không có thì `(không)`; con số phải là số script in ra, số chưa có ghi `n/a`; so với hôm qua thì ghi phần chênh trong ngoặc; không chép log. Bản gửi Lark là phần từ đầu tới hết bảng app (≤25 dòng) kèm đường dẫn file.

## CLAUDE.md của lab/
```
# Phiên này do izi-company mở, chạy không người
Không ai trả lời AskUserQuestion. Cấu hình đã có trong scout/CONFIG.md, không hỏi lại.
Việc chỉ người thật làm được hoặc cần chọn cách làm: ghi STATUS: NEED_HUMAN + Lý do + Cần làm (kèm khối trong `## Quyền tự làm (izi-company)`) vào scout/STATE.md rồi dừng.
Cổng chọn ý tưởng (Bước 5) giữ nguyên: ghi NEED_HUMAN rồi dừng; izi-company sẽ chuyển câu hỏi cho chủ công ty.
Tài khoản nghiên cứu (Sensor Tower, AppMagic…) đã đăng nhập sẵn trong Chrome; tên biến đăng nhập lại nằm trong môi trường, không ghi giá trị vào file.
Trình duyệt: chỉ dùng profile Chrome riêng của công ty. Trước lệnh `mcp__claude-in-chrome__*` đầu tiên gọi `select_browser` với deviceId `<CHROME_DEVICE_ID>` (chủ công ty đã chọn lúc setup, không hỏi lại, không chọn trình duyệt khác). Không thấy deviceId đó trong `list_connected_browsers` → không dùng Chrome; việc bắt buộc cần web thì NEED_HUMAN `Cần làm: bash company/bin/company.sh chrome`.

<mục `## Quyền tự làm (izi-company)` — chép nguyên mẫu ở cuối file này>

## Quyết định của CEO (izi-company)
(trống)
```
(Dòng `Trình duyệt:` chỉ ghi khi CONFIG có `CHROME_DEVICE_ID`; ghi cả vào mục `## Tài khoản` của `CLAUDE.md` từng app.)
Kèm `lab/scout/CONFIG.md` do `/company-setup` ghi sẵn theo định dạng của izi-scout (`TRACK`, `THỊ TRƯỜNG`, `NỀN TẢNG`, `NGÂN SÁCH UA`, `MVP TỐI ĐA`, `STACK`, `SENSOR TOWER`, `APPMAGIC`, `NGÁCH ƯU TIÊN`).

## CLAUDE.md của app
```
# <Tên app> (IDEA-xxx) — phiên do izi-company mở, chạy không người
Không ai trả lời AskUserQuestion. Mọi câu hỏi "một lần" của /team-build, /team, /mkt-setup, /mkt lấy câu trả lời ở dưới.
Câu không có ở dưới: chọn phương án được khuyên và ghi giả định vào STATE. Thiếu thứ trên console/web: làm theo
`## Quyền tự làm (izi-company)` trước. Cần người thật hoặc cần chọn cách làm: STATUS: NEED_HUMAN kèm khối trong mục đó,
ghi vào STATE của team mình rồi dừng. Không làm việc trong danh sách "Luôn cần chủ công ty" của mục đó.

## Trả lời sẵn cho izi-team
(giữ đúng tên hai tiêu đề `## Trả lời sẵn cho izi-team` / `izi-marketing`: skill của hai plugin tìm theo tên này)
- Yêu cầu: handoff/REQUIREMENTS.md · Thành phần và stack: <STACK của CONFIG; có base thì "theo base">
- ENV_MODE: local · DEPLOY_PERMISSION: yes · MỨC FIX: <CONFIG>
- PHÁT HÀNH: <CONFIG>   (chỉ áp dụng khi lệnh không có no-release)
- Bundle id / package: <BUNDLE_PREFIX>.<slug> · Apple team: <TEAM_ID_APPLE>
- Firebase: chưa có thì tạo mới, tên izi-<slug>
- Listing store: lấy handoff/MARKETING_BRIEF.md mục 4 và mkt/aso/ làm bản gốc
- Email hỗ trợ và URL chính sách: biến SUPPORT_EMAIL, PRIVACY_BASE_URL trong môi trường
- Store: handoff/OPS.md (Platform Ops thêm dòng `APP_STORE_APP_ID`, `PLAY_PACKAGE`… vào mục này khi tạo xong)
- Hạ tầng production: handoff/INFRA.md (Infra ghi đè `API_BASE_URL`, `PRIVACY_BASE_URL`, `SUPPORT_URL`, `ENV_MODE`, `DEPLOY` trong mục này khi dựng xong)

## Trả lời sẵn cho izi-marketing
- App, người dùng, thị trường, ngân sách: lấy từ handoff/MARKETING_BRIEF.md
- Giai đoạn: pre · Ngày ra mắt dự kiến: <hôm nay + 4 ngày> (app build bằng agent xong trong 1–2 ngày: build ~2 ngày + qa ~1 ngày + nộp store; `MVP TỐI ĐA` là trần của phạm vi, không phải lịch. CEO dời lại theo "Ngày ra mắt dự kiến" trong PIPELINE)
- Lịch đăng: bài/video đầu tiên lên ngay trong ngày mở marketing (không chờ thứ Hai, không chờ tuần sau); tuần 1 tính từ hôm nay
- Chế độ duyệt: auto · Ngân sách KOC/Ads: <NGÂN SÁCH MARKETING>
- Thông điệp tuần 1: chọn phương án strategist khuyên
- Kênh: các tài khoản `connected` trong Post for Me; chưa có kênh nào thì vẫn soạn và duyệt bài, để ở approved

## Tài khoản
Giá trị nằm trong biến môi trường (izi-company nạp sẵn). Tên biến: xem `bash ../../company/bin/company.sh secret-keys`.
Không ghi giá trị vào bất kỳ file nào trong repo.

<mục `## Quyền tự làm (izi-company)` — chép nguyên mẫu dưới>

## Quyết định của CEO (izi-company)
(trống)
```
Mục `## Quyết định của CEO (izi-company)` luôn là mục cuối file. CEO thêm mỗi quyết định một dòng `- <YYYY-MM-DD HH:MM> <nguồn: team|mkt|scout> <tóm tắt câu hỏi> → <phương án>: <việc team phải làm>` (dòng đầu tiên thay cho `(trống)`). Team con thấy dòng có giờ ≥ `Lúc:` của khối NEED_HUMAN của mình → đó là trả lời: đổi STATE về `RUNNING`, ghi Nhật ký, làm theo. CEO mở lại team bằng `company.sh restart` hoặc `run` với đúng lệnh gốc; quyết định không bao giờ nằm trong prompt.

## Mục `## Quyền tự làm (izi-company)` — dùng chung cho CLAUDE.md của lab và app
Bản gọn của luật công ty cho agent team con; agent đọc mục này, không cần đọc tài liệu nào khác. `/company-setup` điền `<WS>` (đường dẫn tuyệt đối của workspace), `<CHROME_DEVICE_ID>`, `<TEAM_ID_APPLE>`, `<PLAY_DEVELOPER_ACCOUNT>`, `<DEPLOY_DOMAIN>` từ CONFIG; giá trị trống thì ghi `(chưa có)` và việc cần nó coi như vướng mục "Luôn cần chủ công ty".
```
## Quyền tự làm (izi-company)
Trước khi ghi NEED_HUMAN vì thiếu thứ trên console/web, thử làm theo mục này. Chỉ ghi NEED_HUMAN khi đã thử mà vướng
"Luôn cần chủ công ty" bên dưới, hoặc khi cần chọn giữa các cách làm. Ghi NEED_HUMAN thì kèm đủ khối:

STATUS: NEED_HUMAN
Lý do: <một câu>
Cần làm: <việc>
Loại: QUYẾT | TAY
Phương án: a) <…> · b) <…> · c) <…>        (bắt buộc khi QUYẾT; khuyến khích khi TAY)
Khuyên: <chữ cái> — <một câu vì sao>
Dự phòng: <chữ cái tự làm được nếu phương án khuyên cần tay người>   (bắt buộc khi TAY)
Lúc: <YYYY-MM-DD HH:MM>                      (giờ ghi NEED_HUMAN)

QUYẾT = chọn giữa các cách làm (bỏ tính năng, đổi copy, chọn hosting miễn phí, bỏ một kênh, nới phạm vi, chấp nhận
bug low…): CEO trả lời ngay trong lượt, ghi vào `## Quyết định của CEO (izi-company)` cuối file này. TAY = chỉ người làm
được, thuộc danh sách "Luôn cần chủ công ty". Cần chi tiền → `QUYẾT`, phương án tốn tiền đánh dấu `(G5)`, kèm `Dự phòng`
không tốn tiền. Câu hỏi coi là đã được trả lời khi mục Quyết định có dòng `- <YYYY-MM-DD HH:MM> …` mới hơn hoặc bằng
`Lúc`: khi đó đổi STATE về `RUNNING`, ghi Nhật ký, làm theo.

Làm ở đâu: profile Chrome của công ty (`select_browser` deviceId `<CHROME_DEVICE_ID>`) hoặc API/CLI với khoá trong biến
môi trường. Mở tab mới (`tabs_create_mcp`), đọc trang bằng `get_page_text`/`find`, không bấm nút mở hộp thoại JS. Mỗi thao
tác tạo/sửa ghi một dòng vào `<WS>/company/OPS_LOG.md` (ngày giờ, ai, nền tảng, việc, kết quả, link). Trang đòi đăng nhập
lại → `bash <WS>/company/bin/company.sh secret-get <BIẾN>` cho đúng trang đó; đòi mã 2 bước → TAY.
Lưu khoá lấy từ dashboard: bấm Copy → `pbpaste | bash <WS>/company/bin/company.sh secret-set <BIẾN>; pbcopy </dev/null`;
không có nút Copy → truyền giá trị qua stdin heredoc tới `secret-set`. File tải về: `.p8` → `~/.appstoreconnect/private_keys/`,
JSON → `~/.izi-company/<tên workspace>/keys/`, `chmod 600`, rồi `secret-set` đường dẫn. Không ghi giá trị khoá vào file
nào khác, không in lại.

Được làm, không hỏi:
- App Store Connect (team `<TEAM_ID_APPLE>`): đăng ký Bundle ID (API); tạo app record (My Apps → + → New App: tên, ngôn ngữ
  chính, bundle, SKU = slug); App Information, Pricing theo REQUIREMENTS; subscription group + sản phẩm; App Privacy; Age
  Rating; ảnh chụp; nhóm TestFlight nội bộ; tạo APNs key mới khi cần push (Certificates, IDs & Profiles → Keys), lưu `.p8`.
- Google Play Console (tài khoản `<PLAY_DEVELOPER_ACCOUNT>`): tạo app, được tick hai ô cam kết chuẩn khi tạo (Developer
  Program Policies, US export laws); App content (Privacy policy, App access + tài khoản demo, Ads, Content rating, Target
  audience, Data safety, News, Government apps); store listing; internal testing + tester; service account trên Google
  Cloud (project `izi-<tên workspace>-play`) mời vào Users and permissions với quyền Release cho app của công ty.
- Post for Me: một key cấp công ty (`izi-<tên workspace>`): `secret-has POST_FOR_ME_API_KEY` trước, có thì dùng, chỉ tạo
  khi công ty chưa có; nối kênh (OAuth) bằng tài khoản mạng xã hội đã đăng nhập; nối lại kênh `disconnected`.
- AdMob: app + ad unit theo REQUIREMENTS (`ADMOB_APP_ID_ANDROID/IOS`; ad unit vào `handoff/INFRA.md`). RevenueCat: project,
  app, entitlement, offering, product; khoá public SDK vào `handoff/INFRA.md`, secret key của project vào file bí mật tên
  `REVENUECAT_SECRET_KEY_<SLUG_HOA>` (slug viết hoa, `-` → `_`); `REVENUECAT_API_KEY` để analyst/scout-review đọc số.
  Firebase: như devops vẫn làm.
- Cloudflare (khi có `CLOUDFLARE_API_TOKEN`): DNS record trong zone `<DEPLOY_DOMAIN>` (comment `izi-company:<slug>`), Pages
  project + `wrangler pages deploy`, proxy/SSL cho subdomain của app. Không đổi nameserver, không xoá record không có comment
  `izi-company:`.
- Server (khi có `SERVER_SSH_HOST`): backend của app dưới `/srv/izi/<slug>/` (docker compose hoặc pm2), reverse proxy theo
  `<slug>-api.<DEPLOY_DOMAIN>`; không đụng dịch vụ khác trên máy. Chỉ khi server chưa có: được dựng một reverse proxy
  chung dưới `/srv/izi/_proxy/` và cài PostgreSQL (đã có thì dùng cái đang có, chỉ tạo DB + user mới cho app). Chấp nhận
  điều khoản ACME của Let's Encrypt (`certbot --agree-tos`) được phép, không phải hợp đồng cấp tài khoản.
- Thiếu `SUPPORT_EMAIL` → dùng `COMPANY_GMAIL`, không ghi vướng TAY.
- Mạng xã hội của công ty: mọi tài khoản đăng nhập trong profile Chrome của công ty là của công ty, dù tên đang là gì —
  đổi tên hiển thị, handle (kể cả kênh đã có bài), avatar, ảnh bìa, bio, link, category cho khớp `<WS>/company/BRAND.md`; không hỏi.
- Không bao giờ xoá hoặc thu hồi chứng chỉ, khoá đang dùng.

Luôn cần chủ công ty (không tự làm, không lách; ghi NEED_HUMAN `Loại: TAY` kèm `Dự phòng`, riêng chi tiền ghi `QUYẾT`):
- Chi tiền dưới mọi hình thức: quảng cáo, KOC, gói dịch vụ, thuê server, mua tên miền, nâng gói → `Loại: QUYẾT`, phương
  án tốn tiền đánh dấu `(G5)`, `Dự phòng` không tốn tiền (CEO mở cổng G5 và cho chạy dự phòng).
- Duyệt ý tưởng (G1); dừng hẳn hoặc gỡ khỏi store một app đã có người dùng thật (G6).
- Ký/chấp nhận hợp đồng: Apple Paid Apps Agreement, thuế, ngân hàng; Program License Agreement mới; Play payments profile.
- Mã 2 bước, xác minh số điện thoại, xác minh danh tính, captcha không qua được.
- Tạo tài khoản mới trên nền tảng (kênh mạng xã hội mới, tài khoản developer, tài khoản Cloudflare/server).
- Cấp hạ tầng chưa có: server SSH, tên miền, Cloudflare token.
- Người thật phải đứng tên hoặc chịu trách nhiệm pháp lý (người kiểm khi app hứa "có người kiểm", luật sư ký, kế toán ký).
  Phần việc agent làm được (viết, dịch, biên tập, soát, nhập liệu…) không phải TAY: ghi `Lý do:` nói rõ thiếu người làm
  gì, CEO cho HR tuyển agent làm trước; TAY chỉ còn phần người phải làm, ghi ước lượng giờ.
- Đăng vào nhóm/diễn đàn của người khác (chỉ soạn).
- Tài khoản/app không thuộc công ty (team Apple khác, app ngoài PORTFOLIO, `server-live` của khách).
```

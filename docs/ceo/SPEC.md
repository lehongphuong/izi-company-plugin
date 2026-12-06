# SPEC — Công ty tự chủ: CEO quyết, agent tự làm trên tài khoản đã đăng nhập

Phiên bản đích: izi-company 0.2.0 · izi-team 0.7.0 · izi-marketing 0.2.0 · ngày 2026-12-04.
Nhánh: `claude/ceo-autonomy` ở cả ba repo.

## 0. Vấn đề (từ INBOX thật của workspace company1)

| Hiện tượng | Gốc |
|---|---|
| H-012 hỏi anh tạo app record App Store Connect dù Chrome đã đăng nhập ASC | `PIPELINE.md` "Dựng thư mục app" bước 5 và `ACCOUNTS.md` mục E coi việc trên console là việc người; `release.md` cấm tick ô khai báo, cấm tạo khoá |
| Setup ghi `POST_FOR_ME_API_KEY: bỏ qua (dashboard đã đăng nhập)`, Play service account `bỏ qua` | không ai được giao tự lấy khoá từ dashboard đã đăng nhập |
| H-012 có phương án c miễn phí, H-011 có c (bỏ lời hứa) nhưng đứng chờ 4h | điều phối chỉ chuyển câu hỏi; quyết định sản phẩm phải đợi `TỰ_CHỌN_SAU` |
| BLK-16 thiếu host production, phát hiện lúc release | setup không hỏi server / tên miền / Cloudflare; không ai soát hạ tầng từ ngày đầu |
| TikTok @chuyenluongthang, Gmail cá nhân | không ai lo nhận diện kênh |

## 1. Nguyên tắc mới (thay cho các nguyên tắc cũ trái ngược)

1. **Anh chỉ duyệt hai thứ: ý tưởng (G1) và chi tiền (G5).** Ngoại lệ duy nhất thêm: dừng hẳn một app đã có người dùng thật (G6 nhánh `DỪNG`). Mọi thứ khác **CEO quyết ngay trong lượt**.
2. **Điều phối là CEO.** Gặp câu hỏi của team con → chọn phương án, ghi DECISIONS, ghi vào `CLAUDE.md` của app/lab, mở lại team ngay trong lượt (không đợi lượt sau, không đợi giờ).
3. **Có phiên đăng nhập thì tự làm.** Việc nằm trong danh sách "Quyền tự làm" (mục 3) được làm qua Chrome profile của công ty hoặc API, không hỏi.
4. **Chỉ những gì cần tay người mới vào INBOX**, theo danh sách đóng (mục 4). Mỗi mục như vậy **không chặn**: CEO chọn ngay phương án dự phòng tự làm được và chạy tiếp; anh làm xong thì `done` để công ty nâng lên phương án tốt hơn.
5. **Thiếu hạ tầng thì nói ngay từ đầu**: setup hỏi server, tên miền, Cloudflare; ngày app vào `setup` vai Infra soát app cần gì và gom **một** mục duy nhất nếu thiếu, kèm phương án miễn phí đang chạy.
6. **Công ty có đủ vai**: CEO (điều phối), Platform Ops, Infra, Brand/Social, Finance (sổ chi, không phải agent riêng).

## 2. Loại câu hỏi của team con: `Loại: QUYẾT | TAY`

Không thêm giá trị STATUS mới (hook keep-going, văn phòng, company.sh đang đọc `NEED_HUMAN`). Team con, khi ghi `STATUS: NEED_HUMAN` lúc chạy dưới công ty (`IZI_COMPANY=1`), ghi thêm ngay dưới `Lý do:`/`Cần làm:`:

```
STATUS: NEED_HUMAN
Lý do: <một câu>
Cần làm: <việc>
Loại: QUYẾT | TAY
Phương án: a) <…> · b) <…> · c) <…>        (bắt buộc khi QUYẾT; khuyến khích khi TAY)
Khuyên: <chữ cái> — <một câu vì sao>
Dự phòng: <chữ cái tự làm được nếu phương án khuyên cần tay người>   (bắt buộc khi TAY)
```

- `QUYẾT` = chọn giữa các cách làm (bỏ tính năng, đổi copy, chọn hosting miễn phí, bỏ một kênh, nới phạm vi, chấp nhận bug low…). **CEO trả lời, không bao giờ tới anh**, trừ khi phương án cần tiền (→ G5) hoặc là dừng app có người dùng (→ G6).
- `TAY` = chỉ người làm được, thuộc danh sách mục 4.
- Thiếu dòng `Loại` (team cũ, scout) → CEO tự phân loại theo mục 4: lý do không nằm trong danh sách TAY thì coi là `QUYẾT`.
- Team con (izi-team, izi-marketing) **trước khi** ghi NEED_HUMAN vì thiếu một thứ trên console/web phải thử làm qua Chrome theo `## Quyền tự làm (izi-company)` của `CLAUDE.md` dự án (mục 3). Chỉ ghi NEED_HUMAN khi đã thử mà vướng mục 4, hoặc khi không có mục đó trong CLAUDE.md.

### CEO trả lời một `QUYẾT`

1. Chọn phương án theo thứ tự: không tốn tiền > giữ được ngày ra mắt > ít rủi ro store > giữ phạm vi REQUIREMENTS. Khuyên của team là gợi ý, CEO được chọn khác nếu lý do rõ.
2. Ghi một dòng vào `## Quyết định của CEO (izi-company)` cuối `CLAUDE.md` của app/lab: `- <YYYY-MM-DD HH:MM> <nguồn: team|mkt|scout> <tóm tắt câu hỏi> → <phương án>: <việc team phải làm>`. Claude Code nạp `CLAUDE.md` vào mọi phiên và sub agent, nên quyết định sống qua các lượt.
3. Ghi `company/DECISIONS.md` với `Ai` = `CEO`.
4. Mở lại team ngay: `company.sh restart <việc>` nếu việc vừa thoát, hoặc `company.sh run <việc> <dir> "<lệnh cũ> — CEO đã quyết: <một câu>. Xem mục Quyết định của CEO trong CLAUDE.md."`. Team đọc STATE `NEED_HUMAN` + câu này → đổi STATE về `RUNNING`, ghi Nhật ký, làm tiếp.
5. Báo trong báo cáo ngày mục **"CEO đã quyết hôm nay"** (anh đảo lại được bằng `/company reject D-<n> "…"` — xem mục 6).

## 3. Quyền tự làm (danh sách mở — làm không hỏi)

Áp dụng cho Platform Ops, Infra, Brand và cho agent `release`/`devops`/`publisher` của team con khi `CLAUDE.md` dự án có mục `## Quyền tự làm (izi-company)`. Luôn trong profile Chrome của công ty (`select_browser` deviceId trong CLAUDE.md) hoặc API/CLI có khoá trong file bí mật.

**App Store Connect** (team trong `TEAM_ID_APPLE`): đăng ký Bundle ID (API); tạo app record (web: My Apps → + → New App, tên + ngôn ngữ chính + bundle + SKU = slug); App Information, Pricing theo REQUIREMENTS; subscription group + sản phẩm (API hoặc web); App Privacy; Age Rating; ảnh chụp; nhóm TestFlight nội bộ; tạo APNs key **mới** cho app khi cần push (web: Certificates, IDs & Profiles → Keys) và lưu `.p8` vào `~/.appstoreconnect/private_keys/`.

**Google Play Console** (tài khoản nhà phát triển ghi ở `PLAY_DEVELOPER_ACCOUNT` của CONFIG, không có thì tài khoản đầu danh sách mà có tên công ty): tạo app, **được tick hai ô cam kết chuẩn khi tạo app** (Developer Program Policies, US export laws); App content (Privacy policy, App access + tài khoản demo, Ads, Content rating, Target audience, Data safety, News, Government apps); store listing; internal testing track + tester; tạo **service account** cho công ty trên Google Cloud (project `izi-<workspace>-play`, nếu chưa có), tải JSON, mời vào Play Console → Users and permissions với quyền Release cho app của công ty.

**Post for Me**: tạo API key nếu chưa có và lưu (mục 7); nối kênh (OAuth) bằng tài khoản mạng xã hội đã đăng nhập trong profile; nối lại kênh `disconnected`.

**AdMob**: tạo app + ad unit theo REQUIREMENTS, lưu id (`ADMOB_APP_ID_ANDROID/IOS`, ad unit vào `handoff/INFRA.md`). **RevenueCat**: project, app, entitlement, offering, product theo REQUIREMENTS; API key public SDK vào `handoff/INFRA.md` (khoá public, không bí mật), secret key vào file bí mật. **Firebase**: như devops hiện tại.

**Cloudflare** (có `CLOUDFLARE_API_TOKEN`): tạo/sửa DNS record trong zone của `DEPLOY_DOMAIN`; tạo Pages project và deploy trang tĩnh (`wrangler pages deploy`); bật proxy/SSL cho subdomain của app. Không đổi nameserver, không xoá record không do công ty tạo (record công ty tạo có comment `izi-company:<slug>`).

**Server** (có `SERVER_SSH_HOST`): cài/chạy backend của app của công ty dưới thư mục `/srv/izi/<slug>/`, docker compose hoặc pm2, reverse proxy theo subdomain `<slug>-api.<DEPLOY_DOMAIN>`; không đụng dịch vụ khác đang chạy trên máy.

**Mạng xã hội của công ty** (sửa 0.2.1): mọi tài khoản đăng nhập trong profile Chrome của công ty là của công ty, dù tên đang là gì. Đổi tên hiển thị, handle/username (kể cả kênh đã có bài), avatar, ảnh bìa, bio, link, category cho khớp `company/BRAND.md`; không hỏi. Kênh thiếu → tạo kênh con dưới tài khoản đang đăng nhập; nền tảng chưa có tài khoản → bỏ kênh.

**Luật chung khi làm trên web**: tab mới (`tabs_create_mcp`), đọc trang bằng `get_page_text`/`find`; không bấm nút mở hộp thoại JS; mỗi thao tác tạo/sửa ghi một dòng vào `company/OPS_LOG.md` (ngày, ai, nền tảng, việc, kết quả, link). Trang đòi đăng nhập lại → `company.sh secret-get` cho đúng trang đó; đòi mã 2 bước → mục 4.

## 4. Luôn cần anh (danh sách đóng — loại TAY hoặc cổng G)

| Việc | Loại |
|---|---|
| Chi tiền dưới mọi hình thức: quảng cáo, KOC, gói dịch vụ, thuê server, **mua tên miền**, nâng gói | **G5** |
| Duyệt ý tưởng | **G1** |
| Dừng hẳn / gỡ khỏi store một app đã có người dùng thật | **G6** |
| Ký hoặc chấp nhận hợp đồng cấp tài khoản: Apple Paid Apps Agreement, thuế, ngân hàng; Program License Agreement mới; Play payments profile | TAY |
| Mã 2 bước, xác minh số điện thoại, xác minh danh tính, captcha không qua được | TAY |
| Tạo **tài khoản mới** trên nền tảng (kênh MXH mới cho thị trường mới, tài khoản developer, tài khoản Cloudflare/server) | TAY |
| Cấp thông tin hạ tầng chưa có: server SSH, tên miền đã có, Cloudflare token | TAY |
| Chuyên gia người thật (biên tập viên ngôn ngữ, luật sư) — **chỉ khi CEO đã quyết giữ lời hứa cần người đó**; mặc định CEO chọn phương án không cần | TAY |
| Đăng vào nhóm/diễn đàn của người khác | TAY (community chỉ soạn) |
| Thao tác trên tài khoản/app không thuộc công ty (team Apple khác, app ngoài PORTFOLIO, `server-live` của khách) | TAY |

Mục TAY trong INBOX phải có dòng `Trong lúc chờ: <phương án dự phòng CEO đã cho chạy>`; không có dự phòng thì ghi rõ "việc X đứng yên, việc khác vẫn chạy".

## 5. Vai mới (agent + skill trong izi-company)

Cả ba chạy bằng `company.sh run <app>.<việc> <thư mục> "/izi-company:<skill> …"`; tên việc mới: `ops`, `infra`, `brand` (không phải việc nặng, không tính `MAX_BUILDS`). App của việc cấp công ty là `company` (vd `company.brand` chạy ở gốc workspace).

### 5.1 Platform Ops — `agents/ops.md`, `skills/ops/SKILL.md`
- Lệnh: `/izi-company:ops <slug> [việc…]`; chạy ở `apps/<slug>/`. Không tham số việc = làm đủ danh sách "chuẩn bị store" theo `NỀN TẢNG` và track của app.
- Danh sách chuẩn bị store (mỗi việc một dòng trong `handoff/OPS.md`, trạng thái `xong | đã có | vướng TAY | bỏ (không áp dụng)`):
  `asc.bundle`, `asc.app`, `asc.subs` (track sub), `asc.apns` (khi REQUIREMENTS có push), `play.app`, `play.content`, `play.sa` (khi chưa có `PLAY_SERVICE_ACCOUNT_JSON`), `pfm.key` (khi chưa có `POST_FOR_ME_API_KEY`), `pfm.channels` (theo BRAND.md mục kênh của app), `admob.app` (track ads), `rc.project` (track sub).
- Kết quả: `handoff/OPS.md` (bảng trên + link), dòng vào `company/OPS_LOG.md`, cập nhật mục `## Trả lời sẵn cho izi-team` của `CLAUDE.md` app (`APP_STORE_APP_ID`, `PLAY_PACKAGE`, …) nếu có giá trị mới (không bí mật).
- Vướng mục 4 → ghi `apps/<slug>/handoff/OPS.md` dòng `vướng TAY: <việc anh làm, đúng trang + nút>`; cuối phiên in `OPS: <n> xong · <m> vướng TAY (<mã việc>)`. CEO đọc qua `company.sh digest`.
- Không đọc/sửa mã nguồn app.

### 5.2 Infra — `agents/infra.md`, `skills/infra/SKILL.md`
- Lệnh: `/izi-company:infra <slug>`; chạy ở `apps/<slug>/`.
- Bước: (1) soát nhu cầu: có backend riêng không (đọc STACK, `qa/SPEC.md`, cấu trúc repo: `apps/api`, `packages/*`, Dockerfile…), cần URL nào (`API_BASE_URL`, `/legal/privacy`, `/legal/terms`, `/support`, web admin). (2) Đối chiếu khoá: `SERVER_SSH_HOST/USER/KEY_PATH`, `DEPLOY_DOMAIN`, `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID` (`company.sh secret-has`). (3) Dựng:
  - Trang tĩnh (legal, support, landing): luôn được, miễn phí — Cloudflare Pages khi có token (`<slug>-legal.pages.dev` hoặc `<slug>-legal.<DEPLOY_DOMAIN>`), không thì Firebase Hosting của project Firebase app. Nội dung lấy từ `qa/release/store/` hoặc tự soạn theo REQUIREMENTS (chính sách quyền riêng tư theo Data safety).
  - Backend: có server → deploy dưới `/srv/izi/<slug>/`, subdomain `<slug>-api.<DEPLOY_DOMAIN>` qua Cloudflare DNS (proxy bật, SSL Full), healthcheck. Không có server → dự phòng theo thứ tự: chạy được không cần backend production (dữ liệu đóng gói, Firebase) → ghi `Loại: QUYẾT` cho CEO; không thì mục TAY "cấp server" kèm gợi ý gói rẻ nhất (mua = G5).
- Kết quả: `apps/<slug>/handoff/INFRA.md` (bảng URL production, nơi chạy, cách deploy lại, healthcheck, ngày kiểm), các dòng `API_BASE_URL`, `PRIVACY_BASE_URL`, `SUPPORT_URL`, `ENV_MODE`, `DEPLOY` trong `## Trả lời sẵn cho izi-team` của CLAUDE.md app. Agent `release` của izi-team dùng INFRA.md để deploy production về sau.
- In cuối phiên: `INFRA: trang tĩnh <url> · backend <url|không cần|thiếu server> · vướng TAY: <…|không>`.

### 5.3 Brand/Social — `agents/brand.md`, `skills/brand/SKILL.md`
- Lệnh: `/izi-company:brand` (cấp công ty, chạy ở gốc workspace, việc `company.brand`) hoặc `/izi-company:brand <slug>` (bộ kênh của app, chạy ở `apps/<slug>/`, việc `<slug>.brand`).
- `BRAND_MODE` trong CONFIG: `chung+riêng` (mặc định) · `chung` · `riêng`.
  - Kênh chung: tên hiển thị = `TÊN` của CONFIG (vd `IZI Software`), avatar = logo công ty.
  - Kênh riêng của app (chỉ khi `chung+riêng` và app có thị trường/ngôn ngữ khác kênh chung, hoặc `riêng`): tên `<Tên app> by <TÊN>` (cắt theo giới hạn ký tự nền tảng), avatar = icon app.
- Bước: (1) dựng bộ nhận diện nếu chưa có: `company/brand/` — `logo.svg`, `logo-512.png`, `avatar-<nền tảng>.png`, `cover-<nền tảng>.png` đúng kích thước (FB 820×312, YouTube 2560×1440, X 1500×500, LinkedIn 1584×396, TikTok/IG/Threads avatar 320+), làm bằng HTML/CSS → PNG (Chrome headless) theo màu trong `BRAND.md`; app: `company/brand/<slug>/` từ icon app. (2) Soát từng kênh trong profile Chrome: đọc tên, handle, avatar, bio, link, số bài. (3) Sửa cho khớp BRAND.md (quyền ở mục 3). (4) Kênh cần mà chưa có → mục TAY "tạo kênh" (một mục gom mọi kênh thiếu), trong lúc chờ marketing bỏ kênh đó.
- Kết quả: `company/BRAND.md` (mẫu ở FORMATS.md: tên, màu, giọng một câu, bio chuẩn VN/EN, bảng kênh), dòng `OPS_LOG.md`. Kênh của app ghi thêm vào `apps/<slug>/mkt/CHANNELS.md` nếu file có (chỉ thêm dòng handle/link, không sửa phần khác).
- In cuối phiên: `BRAND: <n> kênh đã đồng bộ · <m> đã sửa · <k> việc TAY` (k = số việc trên dòng `TAY:`; QR / mã 2 bước / captcha, và từ 0.5.0 tạo tài khoản cho một bộ kênh kèm SIGNUP.md).
- (0.2.1) Tài khoản đăng nhập trong profile Chrome của công ty = của công ty: brand đổi tên, handle (kể cả kênh đã có bài), avatar, bio, link mà không hỏi; nhiều tài khoản → tự chọn; kênh thiếu → tự tạo kênh con dưới tài khoản đang đăng nhập, nền tảng chưa có tài khoản → `bỏ`. Brand không bao giờ trả câu hỏi.
- Chạy: lượt đầu sau setup (`company.brand`), mỗi app mới vào `setup` khi `BRAND_MODE` ≠ `chung` (`<slug>.brand`), và mỗi 30 ngày soát lại.
- (0.5.0) **Bộ kênh theo thị trường.** Thuật toán phân phối theo người đang theo dõi kênh, nên một tài khoản đăng lẫn nhiều nước thì bài nước nào cũng bị đẩy sai người. Luật mới:
  - Cột `Phạm vi` của bảng Kênh là **bộ kênh**: `chung` · `tt:<nước>` (bộ thị trường `<TÊN> <Nước>`, mọi app cùng nước dùng chung — mặc định của `chung+riêng` cho app ở nước khác kênh chung) · `<slug>` (bộ riêng: `riêng`, app có `Kênh riêng: có` trong hồ sơ, hoặc đã có từ trước). Thêm ba cột cuối `Nước | Ngôn ngữ | Post for Me` (sau `Kiểm lần cuối`, script đọc cột Trạng thái như cũ) và bảng `## App → bộ kênh`.
  - Mỗi tài khoản thuộc đúng một bộ: brand không đổi tên/handle/bio tài khoản đã thuộc bộ khác, không mượn kênh nước khác.
  - Nền tảng phải đăng ký tài khoản mới → brand soạn `company/brand/<bộ>/SIGNUP.md` (email bí danh, mật khẩu sinh sẵn lưu file bí mật `SOCIAL_PW_<BỘ>_<NỀN_TẢNG>`, handle còn trống, bio đúng ngôn ngữ, avatar, lưu ý vùng TikTok) và **một** dòng TAY mỗi bộ (thay cho `bỏ` không báo của 0.2.1).
  - Ops `pfm.channels` nối theo bộ của app và so theo `username`/handle, ghi id vào cột `Post for Me`; chưa có dòng App → bộ kênh → `chờ brand`. izi-marketing (publisher, mkt-setup, Trụ sở) chỉ đăng/coi là đã nối theo handle/id của bộ app, không theo tên nền tảng.

### 5.4 Finance — `company/LEDGER.md` (CEO ghi, không phải agent)
- Mỗi khoản G5 được duyệt: một dòng `| <ngày> | G5-xxx | <khoản> | duyệt <USD> | đã chi <USD|—> | mốc dừng | app |`.
- `company.sh ledger` in: tháng này đã duyệt / đã chi / còn lại theo `NGÂN SÁCH UA` + `NGÂN SÁCH MARKETING`.
- Báo cáo ngày có một dòng ngân sách; mục G5 mới phải ghi "còn lại sau khoản này".

## 6. Thay đổi trong izi-company

### 6.1 `company/CONFIG.md` (dòng mới / đổi mặc định — mẫu trong FORMATS.md)
```
CỔNG: G1, G5                       (G5 luôn bật; G6 chỉ hỏi khi dừng app có người dùng; thêm G4 nếu muốn duyệt trước khi nộp store)
CEO: tự quyết                       (tự quyết | hỏi anh — "hỏi anh" = hành vi cũ: mọi QUYẾT thành mục H)
BRAND_MODE: chung+riêng            (chung+riêng | chung | riêng)
DEPLOY_DOMAIN: (trống)             (tên miền công ty đã có, vd izisoft.app; khoá Cloudflare/SSH nằm trong file bí mật)
SOCIAL_EMAIL_DOMAIN: (trống)       (tên miền con nhận email đăng ký tài khoản MXH qua Cloudflare Email Routing; trống = social.<DEPLOY_DOMAIN>; không bao giờ là tên miền gốc)
PLAY_DEVELOPER_ACCOUNT: (trống)    (tên tài khoản nhà phát triển trên Play Console dùng cho app của công ty)
HẠ TẦNG: (trống)                   (tóm tắt setup tự ghi: "server có · cloudflare có" / "chưa có server → trang tĩnh miễn phí, backend chờ anh")
```
`TỰ_CHỌN_SAU` giữ nguyên ý nghĩa nhưng chỉ còn áp cho mục H cũ không có dự phòng đang chạy.

### 6.2 File bí mật — biến mới
`SERVER_SSH_HOST`, `SERVER_SSH_USER`, `SERVER_SSH_KEY_PATH` (đường dẫn khoá), `SERVER_SSH_PORT` (tuỳ chọn), `CLOUDFLARE_API_TOKEN` (quyền Zone.DNS Edit + Pages Edit cho zone của `DEPLOY_DOMAIN`), `CLOUDFLARE_ACCOUNT_ID`, `PLAY_SERVICE_ACCOUNT_JSON` (Ops tự tạo được), `POST_FOR_ME_API_KEY` (Ops tự lấy được), `REVENUECAT_SECRET_KEY`.

### 6.3 Skill `company` (CEO)
- Đổi tiêu đề vai: "BẠN LÀ CEO CỦA CÔNG TY — QUYẾT VÀ ĐIỀU PHỐI, KHÔNG LÀM VIỆC CỦA TEAM".
- Bước 2 thêm: mục INBOX `[MỞ]` loại H mà theo mục 2/4 là `QUYẾT` (mục cũ) → CEO quyết luôn, đóng `[XONG <ngày>: CEO quyết <x> — <lý do>]`.
- Bước 3: team con `NEED_HUMAN` → đọc `Loại` (từ `status`) → `QUYẾT`: làm mục 2 "CEO trả lời một QUYẾT" ngay trong lượt; `TAY`: mục INBOX H theo mục 4 + chạy `Dự phòng` ngay.
- Bước 3: giai đoạn `setup` → sau khi dựng thư mục, mở `<app>.ops`, `<app>.infra` cùng lượt (và `<app>.brand` khi cần kênh riêng). Lần đầu công ty chạy và chưa có `company/BRAND.md` → mở `company.brand`.
- Bước 3: kết quả `ops`/`infra`/`brand` có `vướng TAY` → gom thành **một** mục H mỗi app ("Việc tay cho <app>"), kèm `Trong lúc chờ`.
- Scout hết lượt tự xoay → CEO tự chọn hướng (a/c/d không tốn tiền) theo thứ tự trong PIPELINE, ghi DECISIONS; chỉ phương án cần tiền mới thành G5. Không còn mục H "hết tự xoay" chờ anh.
- G6: `SỬA` và `MỞ RỘNG` (không tốn tiền) CEO tự quyết; `DỪNG` app có người dùng → INBOX G6.
- Báo cáo ngày: thêm mục "CEO đã quyết hôm nay" (mã `D-<n>` tăng dần trong DECISIONS) và một dòng ngân sách (`company.sh ledger`).
- `reject D-<n> "…"` = anh đảo quyết định của CEO: CEO ghi lại quyết định ngược vào CLAUDE.md app và mở lại việc liên quan.
- Luật cứng: bỏ "Không tự tạo tài khoản" chung chung → thay bằng "không làm việc trong mục 4"; thêm "không hỏi anh điều gì ngoài mục 4".

### 6.4 `PIPELINE.md`
- Bảng giai đoạn: thêm dòng `setup` → `<app>.ops` (`/izi-company:ops <slug>`), `<app>.infra` (`/izi-company:infra <slug>`), `<app>.brand` (khi BRAND_MODE cần). Điều kiện "Xong khi" của `release` thêm: `handoff/OPS.md` không còn `asc.app`/`play.app` ở trạng thái chưa xong (nếu vướng TAY thì release vẫn chạy tới bước có thể).
- "Dựng thư mục app" bước 5: thay "tạo việc người thật H" bằng "mở ops + infra (+ brand)".
- Bảng "Team con hỏi → Điều phối làm": viết lại theo `Loại`.
- "Cổng duyệt": mặc định G1, G5; G6 chỉ nhánh DỪNG.
- "Scout không ra ý tưởng" bước 2: CEO tự chọn, không INBOX (trừ tiền).
- "Luôn chờ anh": thay bằng tham chiếu mục 4 của SPEC (chép bảng vào PIPELINE, playbook phải tự đủ).
- Thêm mục "Quyền tự làm" (chép mục 3, gọn).
- Marketing: `pfm.channels` chưa xong thì marketing vẫn chạy, publisher đăng các kênh đã nối.

### 6.5 `ACCOUNTS.md`
- Mục C thêm bảng biến hạ tầng (6.2) và cột "Ops tự lấy được?" (`POST_FOR_ME_API_KEY`, `PLAY_SERVICE_ACCOUNT_JSON`, `ADMOB_*`, `REVENUECAT_*` = có).
- Mục mới **C2. Hạ tầng**: hỏi một lần: có server chưa (SSH), tên miền đã có chưa, Cloudflare quản lý DNS chưa. STACK có backend riêng (base source có `apps/api`, NestJS, Supabase tự host…) mà chưa có server → setup báo ngay trong tóm tắt và SETUP.md "Khả năng bị tắt", nói rõ anh cần cung cấp gì.
- Mục E viết lại: "Mỗi app một lần — Platform Ops tự làm" + danh sách việc TAY còn lại (mục 4).
- Mục "Điều setup phải nói rõ": sửa câu "tài khoản nền tảng được tạo một lần có anh ngồi cùng" thành chỉ áp cho tài khoản mới; thao tác trong tài khoản có sẵn thì Ops tự làm.

### 6.6 `company-setup`
- Bước 3 (định hướng): thêm câu BRAND_MODE (khuyên `chung+riêng`), bỏ G6 khỏi CỔNG mặc định.
- Bước 4 (tài khoản): thêm khối hạ tầng (6.2), lọc theo STACK. Khoá Ops tự lấy được thì không bắt anh điền, ghi `Ops tự lấy`.
- Bước 5: thêm Cloudflare dashboard vào danh sách trang đăng nhập khi có tên miền.
- Bước 6: `CLAUDE.md` của lab và app có mục `## Quyền tự làm (izi-company)` (mẫu FORMATS.md).
- `check` thêm **nâng cấp workspace cũ**: thêm dòng CONFIG còn thiếu (giữ giá trị cũ; `CỔNG` có G6 → giữ, chỉ thêm ghi chú), thêm mục `## Quyền tự làm (izi-company)` và `## Quyết định của CEO (izi-company)` vào `CLAUDE.md` của mọi lab/app chưa có, tạo `company/LEDGER.md`, `company/OPS_LOG.md` rỗng, ghi DECISIONS "nâng cấp 0.2.0".
- Bước 9 tóm tắt: thêm dòng "Hạ tầng" và "Thương hiệu".

### 6.7 `FORMATS.md`
- Cây thư mục: thêm `company/BRAND.md`, `company/brand/`, `company/LEDGER.md`, `company/OPS_LOG.md`, `apps/<slug>/handoff/OPS.md`, `handoff/INFRA.md`.
- Mẫu CONFIG (6.1), mẫu BRAND.md, LEDGER.md, OPS_LOG.md, OPS.md, INFRA.md.
- Mẫu `CLAUDE.md` của app/lab thêm hai mục: `## Quyền tự làm (izi-company)` (bản gọn mục 3 + mục 4, kèm câu "trước khi ghi NEED_HUMAN vì thiếu thứ trên console, thử làm theo mục này") và `## Quyết định của CEO (izi-company)` (rỗng `(trống)`).
- Mẫu INBOX H: thêm dòng `Trong lúc chờ:`; mẫu DECISIONS: cột `Mã` (`D-<n>` cho quyết định của CEO).
- Mẫu báo cáo ngày: mục "CEO đã quyết hôm nay", dòng ngân sách, dòng "Việc tay của anh (không chặn)".

### 6.8 `company.sh`
- `JOB_RE` (và `hq.py` `JOB_RE`) thêm `ops|infra|brand`.
- `state_brief`: khi `NEED_HUMAN` in thêm `Loại`, `Phương án`, `Khuyên`, `Dự phòng` nếu có.
- `app_brief`: in tóm tắt `handoff/OPS.md` (`ops: n xong · m vướng TAY (mã…)`) và `handoff/INFRA.md` (dòng URL production) nếu có.
- Lệnh mới `secret-set KEY`: đọc giá trị từ stdin (một dòng, bỏ xuống dòng cuối), từ chối tên sai mẫu `^[A-Z][A-Z0-9_]*$`, ghi/đè dòng `KEY=…` trong file bí mật (giữ quyền 600, ghi nguyên tử), in `ĐÃ LƯU KEY` (không in giá trị). Cách dùng chuẩn: `pbpaste | bash company/bin/company.sh secret-set POST_FOR_ME_API_KEY; pbcopy </dev/null`.
- Lệnh mới `ledger`: in tổng tháng từ `company/LEDGER.md` so với ngân sách CONFIG.
- `preflight`: thêm các biến hạ tầng; thêm `wrangler` (tuỳ chọn) và `ssh` tới server khi có (`ssh -o BatchMode=yes -o ConnectTimeout=5 … true`, chỉ báo có/không).
- `init`: tạo `company/LEDGER.md`, `company/OPS_LOG.md` nếu chưa có.
- `secret-guard.sh`: không chặn `secret-set` (lệnh có `company.sh` đã được bỏ qua ở nhánh Bash; kiểm lại có test).
- Test trong `scripts/tests/company.test.sh` cho mọi lệnh mới; `hq.test.py` cho JOB_RE mới.

### 6.9 Trụ sở (`hq.py`, `hq.html`)
- `team_of`: `ops|infra|brand` → team `izi-company`, vai `ops`/`infra`/`brand`; hiển thị tên vai tiếng Việt: "Platform Ops", "Hạ tầng", "Thương hiệu".
- Thẻ việc chờ anh: mục H có dòng `Trong lúc chờ` → hiện nhãn "không chặn".

## 7. Lưu khoá lấy từ dashboard

Ưu tiên đường **clipboard** để giá trị không đi qua ngữ cảnh model: trong Chrome bấm nút "Copy" của dashboard → `pbpaste | bash <workspace>/company/bin/company.sh secret-set KEY; pbcopy </dev/null`. Dashboard không có nút copy → đọc giá trị và truyền qua stdin heredoc tới `secret-set` (không bao giờ ghi vào file nào khác, không in lại). File tải về (service account JSON, `.p8`): chuyển tới `~/.izi-company/<ws>/keys/` (hoặc `~/.appstoreconnect/private_keys/` cho `.p8`), `chmod 600`, rồi `secret-set` đường dẫn.

## 8. Thay đổi trong izi-team (0.7.0)

- `skills/team/SKILL.md` mục "CHẠY KHÔNG NGƯỜI": khi `IZI_COMPANY=1`, mọi `NEED_HUMAN` ghi đủ khối mục 2 (`Loại`, `Phương án`, `Khuyên`, `Dự phòng`). Câu hỏi về cách làm (bug ngoài mức fix, bỏ tính năng, đổi copy, chọn nơi host miễn phí, Firebase CẦN HỎI…) là `QUYẾT`. Đầu lượt: STATE đang `NEED_HUMAN` và prompt có "CEO đã quyết" hoặc mục `## Quyết định của CEO` trong CLAUDE.md có dòng mới hơn lúc ghi NEED_HUMAN → đổi `RUNNING`, ghi Nhật ký, làm theo.
- `skills/team-build/SKILL.md`: cùng luật (một đoạn ngắn tham chiếu).
- `agents/release.md`: mục mới "Khi CLAUDE.md có `## Quyền tự làm (izi-company)`": thiếu app record ASC / app Play / service account / APNs key → **tự làm qua Chrome theo mục đó** trước khi ghi BLOCKERS; được tick hai ô cam kết khi tạo app Play; dùng `handoff/INFRA.md` cho URL production và cách deploy backend. Câu cấm "tạo/xoá chứng chỉ hay API key" thu lại thành "xoá hoặc thu hồi chứng chỉ/khoá đang dùng; tạo mới chỉ khi CLAUDE.md có mục Quyền tự làm". BLOCKERS ghi `Loại: TAY|QUYẾT`.
- `agents/devops.md`: Firebase `CẦN HỎI` dưới công ty → ghi `Loại: QUYẾT` (mặc định dùng tiếp cấu hình đang có); thiếu thông tin server production → đọc `handoff/INFRA.md` trước.
- `skills/qa-playbook/TRACKER.md` (mẫu STATE): thêm ba dòng `Loại`, `Phương án`, `Khuyên`, `Dự phòng` (chỉ khi NEED_HUMAN).
- `office/src/events.js` (+ bản build `office/index.html` theo cách repo đang build) đọc thêm `Loại` để banner ghi "CEO sẽ quyết" khi `QUYẾT`; test `office/test/engine.test.js`.
- Bump `plugin.json` + `marketplace.json` 0.7.0.

## 9. Thay đổi trong izi-marketing (0.2.0)

- `skills/mkt/SKILL.md` + `skills/mkt-playbook/TRACKER.md`: khối `Loại`… như mục 2 khi `IZI_COMPANY=1`; duyệt thông điệp tuần 1, bài `held`, tín hiệu đỏ = `QUYẾT`.
- `agents/publisher.md`: tài khoản `disconnected` hoặc kênh trong CHANNELS.md chưa nối → khi CLAUDE.md có `## Quyền tự làm (izi-company)`, nối/nối lại qua Chrome (Post for Me dashboard → Social accounts → Connect, OAuth bằng tài khoản đã đăng nhập trong profile) rồi đăng; chỉ ghi BLOCKERS khi vướng mã 2 bước/kênh chưa tồn tại (TAY).
- `skills/mkt-setup/SKILL.md`: thiếu `POST_FOR_ME_API_KEY` mà dashboard đã đăng nhập và có Quyền tự làm → tự tạo/copy key, lưu bằng `secret-set` (mục 7) và vào `.env` của dự án theo cách mkt-setup đang dùng; không còn in hướng dẫn bắt người dán.
- Bump 0.2.0.

## 10. Không làm trong đợt này

- Gộp ba plugin vào izi-company (mục 3 của anh, làm đợt riêng); vai mới đã đặt sẵn trong izi-company nên gộp sau không phải dời.
- izi-scout: không sửa (nhánh `claude/appmagic-top-charts` đang mở); CEO tự phân loại câu hỏi của scout theo mục 4.
- Tự mua tên miền/server: luôn G5.

## 11. Tiêu chí xong

1. Toàn bộ test hiện có của ba repo xanh + test mới cho `secret-set`, `ledger`, JOB_RE, `state_brief` có `Loại`, `office` đọc `Loại`.
2. Đọc chéo: mọi tên file, tên việc, tên mục CLAUDE.md, tên biến trong skill/agent khớp SPEC này (một reviewer agent soát).
3. Chạy giả trên fixture: `company.sh status` của một app có STATE `NEED_HUMAN` + `Loại: QUYẾT` in đủ khối; `run x.ops` được chấp nhận.
4. Ba PR mở trên GitHub, mô tả liệt kê thay đổi và cách nâng cấp workspace (`/plugin update` → `/company-setup check`).

## 12. Chốt sau soát chéo (ưu tiên hơn các mục trên khi lệch)

1. **Không đưa quyết định vào prompt.** CEO mở lại team bằng `company.sh restart <việc>` hoặc `run` với **đúng lệnh gốc** (không thêm "CEO đã quyết…"). Quyết định chỉ nằm trong `## Quyết định của CEO (izi-company)` của CLAUDE.md.
2. **Mốc thời gian.** Khối §2 có thêm dòng `Lúc: <YYYY-MM-DD HH:MM>` (giờ ghi NEED_HUMAN). Dòng quyết định của CEO bắt đầu bằng `- <YYYY-MM-DD HH:MM>`. Team chỉ coi câu hỏi đã được trả lời khi có dòng quyết định mới hơn hoặc bằng `Lúc`, khi đó đổi RUNNING và làm theo.
3. **Hỏi lại cùng một câu.** Trước khi quyết, CEO tìm cùng lý do trong mục Quyết định. Lần thứ 2: chọn phương án khác hoặc `Dự phòng`. Lần thứ 3: không mở lại; ghi vào báo cáo ngày mục "Kẹt", việc đó đứng yên.
4. **Tiền luôn qua G5.** Team con ghi chi tiền là `Loại: QUYẾT` với phương án đánh dấu `(G5)` và `Dự phòng` không tốn tiền. Ở phía CEO: mọi `TAY`, `vướng TAY` hay phương án có lý do là tiền thì mở **mục G5** (ghi LEDGER khi được duyệt), đồng thời chạy dự phòng. Không bao giờ thành mục H.
5. **Ops/Infra xong thì mở lại team đang chờ.** Team `NEED_HUMAN` vì một việc trong Quyền tự làm → CEO mở `<app>.ops <mã>` hoặc `<app>.infra`. Việc đó thoát → `restart` team đang chờ. Cùng lý do mà đã giao ops/infra một lần rồi vẫn `NEED_HUMAN` → coi là TAY (mục H), không mở ops/infra lần nữa.
6. **Infra hỏi CEO.** `handoff/INFRA.md` có mục `## Cần CEO quyết` chứa khối §2. `company.sh` in dòng `infra QUYẾT: <Lý do>`. CEO trả lời như một QUYẾT, ghi vào CLAUDE.md app, rồi mở lại `<app>.infra`.
7. **Infra coi là xong** khi `INFRA.md` có dòng `Kiểm lần cuối: <ngày>` (chỉ Infra ghi dòng này). Ops chỉ được tạo/sửa mục `## Khoá public (không bí mật)`.
8. **Khoá RevenueCat.** Mỗi app (mỗi project) có một secret key riêng: `REVENUECAT_SECRET_KEY_<SLUG_HOA>` (slug viết hoa, `-` đổi thành `_`). `REVENUECAT_API_KEY` (đã có từ setup) giữ cho analyst/scout-review đọc số. Khoá public SDK nằm trong INFRA.md.
9. **Cột `Ai` của OPS_LOG** = tên việc `<slug>.<vai>` (`geomsu-jlpt.ops`, `company.brand`, `geomsu-jlpt.release`, `geomsu-jlpt.mkt`).
10. **Trạng thái kênh trong BRAND.md**: `khớp · đã sửa · lệch (<ô>) · đề xuất handle · chưa kiểm · chưa rõ · thiếu (TAY) · bỏ`.
11. **Post for Me dùng một key cấp công ty** (`izi-<workspace>`). mkt-setup kiểm `secret-has POST_FOR_ME_API_KEY` trước, có thì dùng. Chỉ tạo key khi công ty chưa có.
12. **Thiếu `SUPPORT_EMAIL`** thì dùng `COMPANY_GMAIL`, không ghi vướng TAY.
13. **Ngoại lệ của Infra trên server**, chỉ khi server chưa có thứ đó:
    - được dựng một reverse proxy chung dưới `/srv/izi/_proxy/`;
    - được cài PostgreSQL. Server đã có thì dùng cái đang có, chỉ tạo DB và user mới cho app.
    - Chấp nhận điều khoản ACME của Let's Encrypt (`certbot --agree-tos`) là được phép (không phải hợp đồng cấp tài khoản).
14. **t0**: ý tưởng đã qua G1, nên kết quả t0 do CEO quyết theo PIPELINE (đạt → `setup`, không đạt → `parked`). Không có G1 lần hai.
15. **`inbox_overdue`** bỏ qua mục có dòng `Trong lúc chờ:`.
16. **Dưới izi-company, các câu cũ "người dùng điền trên Console" hết hiệu lực** với mọi việc có trong Quyền tự làm (Content rating, Data safety, tạo app Play, khoá…): release hoặc ops tự làm. Release làm việc nào thì cập nhật đúng dòng của việc đó trong `handoff/OPS.md`.

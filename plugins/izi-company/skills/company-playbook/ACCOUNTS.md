# Môi trường và tài khoản — hỏi một lần lúc `/company-setup`

Mục tiêu: sau setup, ba team chạy nhiều tuần mà không phải dừng vì thiếu tài khoản. Mỗi mục có ba cách trả lời: **có** (điền), **chưa có, làm ngay** (setup hướng dẫn, anh làm cùng), **bỏ qua** (khả năng tương ứng bị tắt, ghi vào `company/SETUP.md`). Khoá có cột "Ops tự lấy được?" = **có** thì không bắt anh điền: để trống, SETUP.md ghi `Ops tự lấy`, Platform Ops lấy từ dashboard đã đăng nhập khi app đầu tiên vào `setup`.

## Cách nhận thông tin

- **Mật khẩu và khoá không dán vào khung chat.** Anh mở file bí mật (`bash company/bin/company.sh secrets-path`) bằng editor và điền sau dấu `=`. File nằm ngoài git, quyền 600. Trong chat chỉ nói "đã điền".
- **Đăng nhập web: ưu tiên phiên đăng nhập, không ưu tiên mật khẩu.** Setup mở lần lượt các trang trong Chrome (profile có extension Claude), anh đăng nhập một lần, kể cả mã 2 bước và captcha. Agent về sau dùng phiên đó. Mật khẩu trong file bí mật chỉ để đăng nhập lại khi phiên hết hạn; trang nào đòi mã 2 bước lúc đăng nhập lại thì thành việc `H` trong INBOX.
- **Dùng hộp thư riêng của công ty**, không dùng Gmail cá nhân: mọi dịch vụ đăng ký bằng hộp thư này, email xác minh về một chỗ, và nếu lộ thì không kéo theo tài khoản cá nhân.
- **Khoá agent tự lấy từ dashboard** được lưu thẳng vào file bí mật, giá trị không qua chat: bấm nút Copy của dashboard rồi `pbpaste | bash company/bin/company.sh secret-set KEY; pbcopy </dev/null`. File tải về (service account JSON, `.p8`) chuyển vào `~/.izi-company/<tên workspace>/keys/` (`.p8` vào `~/.appstoreconnect/private_keys/`), `chmod 600`, rồi `secret-set` đường dẫn.

## A. Máy (script tự kiểm: `company.sh preflight`)

claude CLI · git · python3 · node · jq · gh đã đăng nhập · flutter · Xcode · Android SDK + một system image · ffmpeg · edge-tts · firebase CLI đã đăng nhập · Google Chrome + extension Claude · bốn plugin `izi-scout`, `izi-team`, `izi-marketing`, `izi-company`.

Thêm cho bộ phận Nhân sự (HR), không chặn setup:
- Plugin `izi-staff` (nhân viên do HR tuyển; `/plugin install izi-staff@izi-company`, cùng marketplace với `izi-company`). Thiếu thì CEO chưa giao được việc cho nhân viên đã tuyển.
- `gh` đã đăng nhập (`gh auth status`) bằng tài khoản có quyền push và merge PR vào repo `STAFF_REPO_URL` của CONFIG (mặc định repo izi-company-plugin). `company.sh hire` đưa nhân viên mới vào `plugins/izi-staff/` bằng nhánh `hr/REQ-<nnn>` + PR + tự merge; thiếu quyền thì HR vẫn viết JD, phỏng vấn, đề xuất G7, nhưng anh duyệt xong `hire` báo `LỖI GIT`. `STAFF_REPO_URL`, `HR_TỐI_ĐA_TUẦN` có mặc định, setup không hỏi.

Máy phải bật liên tục và không ngủ (`sudo pmset -a sleep 0` hoặc `caffeinate`), vì launchd không chạy khi máy ngủ.

## B. Định hướng (một AskUserQuestion gộp, ghi vào `company/CONFIG.md`)

Hỏi lúc setup lần đầu; về sau chọn lại bằng `/company-setup reconfig` (hỏi lại đủ các câu dưới, giá trị đang dùng đứng đầu).

1. Track: `vn` (app cho người Việt) · `sub` (subscription) · `ads` (quảng cáo). Chọn nhiều được.
   1b. Nước cho từng track đã chọn (mã nước store, ghi vào `THỊ TRƯỜNG` của lab track đó): `sub` mặc định `us, gb, de` (lựa chọn khác: thêm `ca, au` · thêm `fr, jp`); `ads` mặc định `in, id, br` (lựa chọn khác: `ph, mx, tr, eg` · `vn, th, my`); `vn` luôn `vn`, không hỏi. Anh gõ danh sách riêng ở ô Khác.
   1c. Nền tảng: `ios` · `android` · cả hai (mặc định: `sub` → ios, `ads` → android, `vn` → cả hai).
   1d. Thị trường marketing: `vn` · `global` · `both` (suy từ track, chỉ hỏi khi có cả `vn` lẫn track khác).
2. Stack mặc định: Flutter + Firebase không backend riêng (khuyên cho app tự phát hành) · Flutter + Supabase · base source của công ty (đưa đường dẫn).
3. Thời gian MVP tối đa (1 · 2 · 3 tuần) và số app chạy cùng lúc (1 khuyên cho lần đầu · 2 · 3).
4. Ngân sách: quảng cáo/tháng và marketing/tháng. `0` vẫn chạy được; có số thì các team mới được *đề xuất* chi, và mọi khoản chi vẫn chờ duyệt.
5. Cổng duyệt: mặc định `G1, G5` (anh chỉ duyệt ý tưởng và chi tiền). G6 không cần bật: chỉ còn hỏi khi dừng hẳn một app đã có người dùng thật; sửa hay mở rộng app CEO tự quyết. Nộp store không cần duyệt: izi-team đã test–fix, soát luật store và chỉ phát hành khi sạch bug trong mức fix. Muốn xem trước khi nộp thì thêm `G4`. Tuyển agent mới (`G7`) luôn qua anh như G5: không tắt được, không hỏi ở đây. Mọi câu hỏi cách làm của team con CEO tự quyết (`CEO: tự quyết`, không hỏi; anh muốn mọi câu tới anh như cũ thì bảo đổi thành `hỏi anh`).
6. Mức phát hành mặc định: Android `production`, iOS `review` (gửi xét duyệt, lên store công khai). Lựa chọn khác: Android `internal` · `closed`; iOS `testflight`.
7. Quyền của team con: `--dangerously-skip-permissions` (tự động hoàn toàn; chỉ nên dùng trên máy riêng cho việc này) · allowlist của từng plugin (an toàn hơn, sẽ có lúc việc dừng vì bị chặn quyền).
8. Giờ nhận báo cáo ngày và chu kỳ lượt điều phối (mặc định 08:00, 30 phút).
9. Kênh mạng xã hội (`BRAND_MODE`): `chung+riêng` (khuyên: kênh chung tên `TÊN` công ty; app ở nước khác kênh chung dùng **bộ kênh thị trường** `<TÊN> <Nước>`, mọi app cùng nước dùng chung một bộ, nên mỗi nước anh chỉ tạo tài khoản một lần; app đánh dấu `Kênh riêng: có` mới có bộ riêng `<Tên app> by <TÊN>`) · `chung` (mọi app đăng trên kênh công ty, kể cả khác nước — phân phối kém) · `riêng` (mỗi app một bộ kênh). Chi tiết: FORMATS.md mục "Bộ kênh theo thị trường".

## C. Tài khoản và khoá (file bí mật)

| Biến | Dùng cho | Thiếu thì | Ops tự lấy được? |
|---|---|---|---|
| `COMPANY_GMAIL`, `COMPANY_GMAIL_PASSWORD` | hộp thư công ty: đăng ký dịch vụ, nhận mã xác minh | không tự đăng ký được gì mới; việc đăng ký thành việc `H` | không |
| `LARK_WEBHOOK_URL` | báo cáo ngày, việc chờ duyệt (bot webhook của một nhóm Lark) | báo cáo chỉ nằm trong `company/reports/` | không |
| `POST_FOR_ME_API_KEY` | marketing lên lịch và đăng bài; **một key cấp công ty** (`izi-<tên workspace>`) dùng chung mọi app, mkt-setup kiểm `secret-has` trước và chỉ tạo khi công ty chưa có | bài dừng ở `approved`, không tự đăng | **có** (`pfm.key`, dashboard Post for Me đã đăng nhập) |
| App Store Connect API key | nộp iOS. Team IZI SOFTWARE đã có sẵn ở `~/.appstoreconnect/izi-software.env`, không hỏi lại | iOS chỉ build | — (đã có) |
| `PLAY_SERVICE_ACCOUNT_JSON` (đường dẫn file) | nộp Google Play | Android chỉ build | **có** (`play.sa`, Google Cloud + Play Console đã đăng nhập) |
| `SUPPORT_EMAIL`, `PRIVACY_BASE_URL` | listing store bắt buộc có | store-review báo chặn, không nộp được | `SUPPORT_EMAIL` không (thiếu thì dùng `COMPANY_GMAIL`, không thành vướng TAY); `PRIVACY_BASE_URL` **có** (Infra dựng trang tĩnh miễn phí) |
| `REVENUECAT_API_KEY` (đọc số cho analyst/scout-review), `REVENUECAT_SECRET_KEY_<SLUG_HOA>` (mỗi app/project một key; slug viết hoa, `-` → `_`) | track `sub`: trial, trả tiền, doanh thu; Ops dựng project/offering; khoá public SDK nằm trong `handoff/INFRA.md` | phễu doanh thu `n/a`, `/scout-review` phải hỏi số | **có** (`rc.project`) |
| `ADMOB_APP_ID_ANDROID`, `ADMOB_APP_ID_IOS` (hoặc tài khoản AdMob đã đăng nhập) | track `ads` | app dùng id quảng cáo thử, không có doanh thu | **có** (`admob.app`) |
| `SENSORTOWER_EMAIL`, `SENSORTOWER_PASSWORD`; `APPMAGIC_EMAIL`, `APPMAGIC_PASSWORD` (AppMagic: bảng xếp hạng có sẵn lượt tải và doanh thu) | scout: doanh thu và lượt tải đối thủ | scout dùng nguồn miễn phí, điểm "có tiền trong ngách" kém tin cậy hơn | không |
| `ZALO_OA_ID` | marketing VN | bỏ kênh Zalo OA | không |

**Hạ tầng** (hỏi theo mục C2; `DEPLOY_DOMAIN` và `PLAY_DEVELOPER_ACCOUNT` không bí mật, ghi vào CONFIG):

| Biến | Dùng cho | Thiếu thì | Ops tự lấy được? |
|---|---|---|---|
| `SERVER_SSH_HOST`, `SERVER_SSH_USER`, `SERVER_SSH_KEY_PATH` (đường dẫn khoá), `SERVER_SSH_PORT` (tuỳ chọn) | Infra deploy backend của app dưới `/srv/izi/<slug>/` | app có backend riêng không có chỗ chạy production; Infra dùng dự phòng không cần backend hoặc gom mục "cấp server" | không (TAY) |
| `CLOUDFLARE_API_TOKEN` (quyền Zone.DNS Edit + Pages Edit cho zone của `DEPLOY_DOMAIN`), `CLOUDFLARE_ACCOUNT_ID` | DNS subdomain của app, Cloudflare Pages cho trang tĩnh | trang tĩnh lên Firebase Hosting; không có subdomain riêng | không (TAY; account ID chép cùng trang tạo token) |

Thêm biến khác tuỳ ý (`REDDIT_USERNAME`, `PRODUCTHUNT_…`): team con nhận mọi biến trong file qua môi trường.

## C2. Hạ tầng (hỏi một lần ở bước 4, trước khi mở file bí mật)

Một AskUserQuestion, lọc theo `STACK`:
1. Server chạy backend (SSH): có (điền `SERVER_SSH_*`) · chưa có. Chỉ hỏi khi STACK có backend riêng (base source có `apps/api`, NestJS, Supabase tự host, Dockerfile backend…); `Flutter + Firebase, không backend riêng` thì không hỏi.
2. Tên miền công ty đã có: có (gõ tên ở ô Khác, vd `izisoft.app` → `DEPLOY_DOMAIN`) · chưa có. Setup không mua tên miền: mua là G5.
3. Cloudflare đã quản lý DNS của tên miền đó: có (anh tạo API token đúng quyền ở bảng trên, điền `CLOUDFLARE_*`) · chưa. Chỉ hỏi khi câu 2 là có.

Setup ghi `DEPLOY_DOMAIN` và dòng `HẠ TẦNG` của CONFIG (vd `server có · cloudflare có` / `chưa có server → trang tĩnh miễn phí, backend chờ anh`).

Không có gì vẫn chạy: Infra luôn dựng được trang tĩnh (chính sách, điều khoản, hỗ trợ) miễn phí, trên Cloudflare Pages khi có token, không thì Firebase Hosting của app. STACK có backend riêng mà chưa có server → setup báo ngay trong tóm tắt (bước 9) và ghi vào mục **Khả năng bị tắt** của SETUP.md, nói rõ anh cần cung cấp gì, ví dụ: "Chưa có server → backend chưa có chỗ chạy production; app chỉ phát hành được nếu chạy không cần backend. Anh cần cấp `SERVER_SSH_HOST`, `SERVER_SSH_USER`, `SERVER_SSH_KEY_PATH` (máy đã có), hoặc duyệt G5 thuê gói rẻ nhất."

## D. Đăng nhập một lần trong Chrome

**Profile riêng của công ty.** Agent không dùng profile Chrome cá nhân của anh. Setup tạo một profile riêng (`CHROME_PROFILE_DIR`, mặc định `izi-<tên workspace>`), anh đăng nhập mọi tài khoản dưới đây vào đó. Ghép một lần:
1. `bash company/bin/company.sh chrome https://claude.ai/chrome` mở profile (Chrome tự tạo nếu chưa có).
2. Trong cửa sổ đó anh cài extension Claude, đăng nhập claude.ai bằng đúng tài khoản đang chạy Claude Code, đặt tên trình duyệt (ví dụ `izi-company`).
3. Setup gọi `list_connected_browsers`, hỏi anh trình duyệt nào là của công ty (AskUserQuestion, không tự chọn), gọi `select_browser`, ghi deviceId vào dòng `CHROME_DEVICE_ID` của CONFIG và dòng `Trình duyệt:` trong `CLAUDE.md` của mọi lab và app.
Profile này phải đang mở khi team con cần web; `company.sh run` tự mở lại nếu Chrome tắt hẳn, và `company.sh live` báo khi Chrome đang tắt.

Mở lần lượt, anh đăng nhập, setup kiểm lại bằng cách đọc tên tài khoản trên trang:

Gmail công ty · App Store Connect (cùng phiên dùng cho Certificates, IDs & Profiles) · Google Play Console · Google Cloud Console (cùng tài khoản Google với Play, để Ops tạo service account) · Firebase Console · AdMob hoặc RevenueCat (theo track) · Post for Me dashboard · Cloudflare dashboard (`https://dash.cloudflare.com`, khi có tên miền) · Facebook (Page của công ty) · TikTok · YouTube Studio · Threads/Instagram · X · Zalo OA (thị trường VN) · Sensor Tower · AppMagic (`https://appmagic.rocks/top-charts/apps`, kiểm bảng có hiện cột lượt tải và doanh thu không) · Reddit, Product Hunt (thị trường global).

Ở trang Play Console setup đọc tên tài khoản nhà phát triển và ghi `PLAY_DEVELOPER_ACCOUNT` của CONFIG; có nhiều tài khoản thì hỏi anh chọn (cùng lượt hỏi đăng nhập).

Không cần nối kênh trong Post for Me lúc setup: Platform Ops (`pfm.channels`) nối theo bảng kênh trong `company/BRAND.md`. Anh chỉ cần đăng nhập sẵn các tài khoản mạng xã hội trong profile để OAuth đi qua không hỏi.

## E. Mỗi app một lần — Platform Ops tự làm

Không hỏi lúc setup, không thành việc `H`. Khi app vào `setup`, CEO mở `<slug>.ops`, `<slug>.infra` (và `<slug>.brand` khi `BRAND_MODE` ≠ `chung`, để chọn bộ kênh đúng nước). Kết quả nằm ở `apps/<slug>/handoff/OPS.md` và `handoff/INFRA.md` (mẫu trong FORMATS.md).

- **Platform Ops** (qua Chrome profile của công ty hoặc API): Bundle ID, app record App Store Connect, subscription, APNs key (`asc.*`); tạo app Play, App content, service account (`play.*`); API key và nối kênh Post for Me (`pfm.*`); app AdMob (`admob.app`); project RevenueCat (`rc.project`).
- **Infra**: trang tĩnh chính sách/điều khoản/hỗ trợ (miễn phí), backend lên server của công ty nếu có, DNS qua Cloudflare.
- **Brand**: bộ kênh của app theo `BRAND_MODE` — dùng bộ có sẵn của nước đó, hoặc dựng bộ mới (tên, avatar, bio đúng ngôn ngữ, link; tự tạo Page Facebook, kênh YouTube, Threads); nền tảng phải đăng ký tài khoản mới (TikTok, Instagram, X) thì soạn sẵn `SIGNUP.md` (email `<nền tảng>.<bộ>@social.<DEPLOY_DOMAIN>` do Brand tự bật Cloudflare Email Routing cho tên miền con — không tạo Gmail mới, không đụng mail của tên miền gốc; dự phòng bí danh Gmail; mật khẩu đã lưu file bí mật, handle còn trống, bio, avatar) để anh chỉ bấm đăng ký và nhập mã.
- **Nhóm dùng thử** (Zalo/FB/Discord): marketing tạo bằng tài khoản công ty đã đăng nhập.

Việc tay còn lại (mục 4 của SPEC; CEO gom thành **một** mục H "Việc tay cho <app>", có dòng `Trong lúc chờ:` và không chặn app):
- **Apple**: ký Paid Apps Agreement, thuế, ngân hàng trước khi bán subscription; chấp nhận Program License Agreement mới. Lần đầu ký bản build, Keychain hỏi mật khẩu → anh chọn Always Allow.
- **Google Play**: payments profile (app có trả tiền); xác minh danh tính khi Play đòi.
- Mã 2 bước, xác minh số điện thoại, captcha không qua được khi phiên đăng nhập hết hạn.
- **Tạo tài khoản mới**: tài khoản mạng xã hội cho bộ kênh của nước mới (Brand gom một mục "tạo tài khoản cho bộ tt:<nước>" kèm `SIGNUP.md`, mỗi nước một lần, khoảng 10–15 phút; trong lúc chờ marketing đăng các kênh đã có của bộ, không đăng sang bộ nước khác), tài khoản developer, tài khoản Cloudflare/server.
- **Hạ tầng chưa có**: server SSH, tên miền, Cloudflare token (Infra gom một mục kèm phương án miễn phí đang chạy; mua là G5).
- Chi tiền dưới mọi hình thức là G5, không phải việc tay.

## Điều setup phải nói rõ với anh

- Anh chỉ duyệt ý tưởng (G1), chi tiền (G5) và tuyển agent mới (G7), cộng việc dừng hẳn một app đã có người dùng. Việc agent làm được mà chưa có ai làm (viết, dịch, biên tập, soát, nhập liệu…) không đẩy về anh: HR viết JD, phỏng vấn thử rồi đề xuất G7 kèm kết quả; anh duyệt một chữ là có nhân viên trong plugin `izi-staff`. Mọi câu hỏi về cách làm của team con CEO quyết ngay trong lượt, ghi `D-<n>` vào DECISIONS và báo ở mục "CEO đã quyết hôm nay" của báo cáo ngày; anh đảo lại bằng `/company reject D-<n> "…"`.
- Đăng ký tài khoản mới hoàn toàn tự động là không đáng tin: Google, TikTok, Facebook, Apple đều có xác minh số điện thoại, captcha, và điều khoản cấm bot đăng ký. Tài khoản tạo bằng bot dễ bị khoá đúng lúc app vừa lên. Vì vậy **tài khoản mới** trên nền tảng được tạo có anh ngồi cùng (ở bước D, hoặc qua mục việc tay về sau). Thao tác bên trong tài khoản đã có (tạo app record, khai App content, tạo khoá mới, nối kênh, sửa hồ sơ kênh) thì Platform Ops, Infra, Brand tự làm qua phiên đăng nhập, không hỏi; khi tạo app Play, Ops được tick hai ô cam kết chuẩn (Developer Program Policies, US export laws). Không agent nào xoá hoặc thu hồi khoá, chứng chỉ đang dùng.
- `--dangerously-skip-permissions` cho team con quyền chạy mọi lệnh trên máy. Chỉ để thông tin dev/staging trong các repo app; không để khoá production của dự án khách hàng trên máy này.
- Mật khẩu được nạp vào biến môi trường của team con. Log trong `company/runs/` chỉ chứa câu trả lời cuối của mỗi phiên, không chứa biến môi trường, nhưng vẫn không nên commit thư mục đó (đã có trong `.gitignore`).

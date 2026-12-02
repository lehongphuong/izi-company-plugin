# Môi trường và tài khoản — hỏi một lần lúc `/company-setup`

Mục tiêu: sau setup, ba team chạy nhiều tuần mà không phải dừng vì thiếu tài khoản. Mỗi mục có ba cách trả lời: **có** (điền), **chưa có, làm ngay** (setup hướng dẫn, anh làm cùng), **bỏ qua** (khả năng tương ứng bị tắt, ghi vào `company/SETUP.md`).

## Cách nhận thông tin

- **Mật khẩu và khoá không dán vào khung chat.** Anh mở file bí mật (`bash company/bin/company.sh secrets-path`) bằng editor và điền sau dấu `=`. File nằm ngoài git, quyền 600. Trong chat chỉ nói "đã điền".
- **Đăng nhập web: ưu tiên phiên đăng nhập, không ưu tiên mật khẩu.** Setup mở lần lượt các trang trong Chrome (profile có extension Claude), anh đăng nhập một lần, kể cả mã 2 bước và captcha. Agent về sau dùng phiên đó. Mật khẩu trong file bí mật chỉ để đăng nhập lại khi phiên hết hạn; trang nào đòi mã 2 bước lúc đăng nhập lại thì thành việc `H` trong INBOX.
- **Dùng hộp thư riêng của công ty**, không dùng Gmail cá nhân: mọi dịch vụ đăng ký bằng hộp thư này, email xác minh về một chỗ, và nếu lộ thì không kéo theo tài khoản cá nhân.

## A. Máy (script tự kiểm: `company.sh preflight`)

claude CLI · git · python3 · node · jq · gh đã đăng nhập · flutter · Xcode · Android SDK + một system image · ffmpeg · edge-tts · firebase CLI đã đăng nhập · Google Chrome + extension Claude · bốn plugin `izi-scout`, `izi-team`, `izi-marketing`, `izi-company`.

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
5. Cổng duyệt: mặc định `G1, G5, G6`. Nộp store không cần duyệt: izi-team đã test–fix, soát luật store và chỉ phát hành khi sạch bug trong mức fix. Muốn xem trước khi nộp thì thêm `G4`.
6. Mức phát hành mặc định: Android `production`, iOS `review` (gửi xét duyệt, lên store công khai). Lựa chọn khác: Android `internal` · `closed`; iOS `testflight`.
7. Quyền của team con: `--dangerously-skip-permissions` (tự động hoàn toàn; chỉ nên dùng trên máy riêng cho việc này) · allowlist của từng plugin (an toàn hơn, sẽ có lúc việc dừng vì bị chặn quyền).
8. Giờ nhận báo cáo ngày và chu kỳ lượt điều phối (mặc định 08:00, 30 phút).

## C. Tài khoản và khoá (file bí mật)

| Biến | Dùng cho | Thiếu thì |
|---|---|---|
| `COMPANY_GMAIL`, `COMPANY_GMAIL_PASSWORD` | hộp thư công ty: đăng ký dịch vụ, nhận mã xác minh | không tự đăng ký được gì mới; việc đăng ký thành việc `H` |
| `LARK_WEBHOOK_URL` | báo cáo ngày, việc chờ duyệt (bot webhook của một nhóm Lark) | báo cáo chỉ nằm trong `company/reports/` |
| `POST_FOR_ME_API_KEY` | marketing lên lịch và đăng bài | bài dừng ở `approved`, không tự đăng |
| App Store Connect API key | nộp iOS. Team IZI SOFTWARE đã có sẵn ở `~/.appstoreconnect/izi-software.env`, không hỏi lại | iOS chỉ build |
| `PLAY_SERVICE_ACCOUNT_JSON` (đường dẫn file) | nộp Google Play | Android chỉ build |
| `SUPPORT_EMAIL`, `PRIVACY_BASE_URL` | listing store bắt buộc có | store-review báo chặn, không nộp được |
| `REVENUECAT_API_KEY` | track `sub`: trial, trả tiền, doanh thu | phễu doanh thu `n/a`, `/scout-review` phải hỏi số |
| `ADMOB_APP_ID_ANDROID`, `ADMOB_APP_ID_IOS` (hoặc tài khoản AdMob đã đăng nhập) | track `ads` | app dùng id quảng cáo thử, không có doanh thu |
| `SENSORTOWER_EMAIL`, `SENSORTOWER_PASSWORD`; `APPMAGIC_EMAIL`, `APPMAGIC_PASSWORD` (AppMagic: bảng xếp hạng có sẵn lượt tải và doanh thu) | scout: doanh thu và lượt tải đối thủ | scout dùng nguồn miễn phí, điểm "có tiền trong ngách" kém tin cậy hơn |
| `ZALO_OA_ID` | marketing VN | bỏ kênh Zalo OA |

Thêm biến khác tuỳ ý (`REDDIT_USERNAME`, `PRODUCTHUNT_…`): team con nhận mọi biến trong file qua môi trường.

## D. Đăng nhập một lần trong Chrome

**Profile riêng của công ty.** Agent không dùng profile Chrome cá nhân của anh. Setup tạo một profile riêng (`CHROME_PROFILE_DIR`, mặc định `izi-<tên workspace>`), anh đăng nhập mọi tài khoản dưới đây vào đó. Ghép một lần:
1. `bash company/bin/company.sh chrome https://claude.ai/chrome` mở profile (Chrome tự tạo nếu chưa có).
2. Trong cửa sổ đó anh cài extension Claude, đăng nhập claude.ai bằng đúng tài khoản đang chạy Claude Code, đặt tên trình duyệt (ví dụ `izi-company`).
3. Setup gọi `list_connected_browsers`, hỏi anh trình duyệt nào là của công ty (AskUserQuestion, không tự chọn), gọi `select_browser`, ghi deviceId vào dòng `CHROME_DEVICE_ID` của CONFIG và dòng `Trình duyệt:` trong `CLAUDE.md` của mọi lab và app.
Profile này phải đang mở khi team con cần web; `company.sh run` tự mở lại nếu Chrome tắt hẳn, và `company.sh live` báo khi Chrome đang tắt.

Mở lần lượt, anh đăng nhập, setup kiểm lại bằng cách đọc tên tài khoản trên trang:

Gmail công ty · App Store Connect · Google Play Console · Firebase Console · AdMob hoặc RevenueCat (theo track) · Post for Me dashboard · Facebook (Page của công ty) · TikTok · YouTube Studio · Threads/Instagram · X · Zalo OA (thị trường VN) · Sensor Tower · AppMagic (`https://appmagic.rocks/top-charts/apps`, kiểm bảng có hiện cột lượt tải và doanh thu không) · Reddit, Product Hunt (thị trường global).

Trong Post for Me dashboard: nối sẵn các kênh sẽ dùng (FB Page, TikTok, YouTube, Instagram, Threads, X). `bash mkt/bin/pfm.sh accounts` phải liệt kê chúng ở trạng thái `connected`.

## E. Mỗi app một lần (không hỏi lúc setup; thành việc `H` ngay khi app vào `setup`)

- **Google Play**: tạo app trên Play Console (Play không cho tạo app mới bằng API), điền Data safety lần đầu. Agent `release` làm được qua Chrome đã đăng nhập; chỗ nào Play đòi xác nhận danh tính thì cần anh.
- **Kênh mạng xã hội của riêng app** (nếu không dùng chung kênh công ty): tạo Page/kênh rồi nối vào Post for Me.
- **Nhóm dùng thử** (Zalo/FB/Discord): tạo nhóm, đưa link cho marketing.
- **Apple**: mục thuế và ngân hàng phải xong trước khi bán subscription; lần đầu ký bản build, Keychain hỏi mật khẩu → chọn Always Allow.

## Điều setup phải nói rõ với anh

- Đăng ký tài khoản mới hoàn toàn tự động là không đáng tin: Google, TikTok, Facebook, Apple đều có xác minh số điện thoại, captcha, và điều khoản cấm bot đăng ký. Tài khoản tạo bằng bot dễ bị khoá đúng lúc app vừa lên. Vì vậy tài khoản nền tảng được tạo một lần, có anh ngồi cùng, ở bước D.
- `--dangerously-skip-permissions` cho team con quyền chạy mọi lệnh trên máy. Chỉ để thông tin dev/staging trong các repo app; không để khoá production của dự án khách hàng trên máy này.
- Mật khẩu được nạp vào biến môi trường của team con. Log trong `company/runs/` chỉ chứa câu trả lời cuối của mỗi phiên, không chứa biến môi trường, nhưng vẫn không nên commit thư mục đó (đã có trong `.gitignore`).

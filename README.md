# 🏢 izi-company

**Một "công ty" chạy trong Claude Code: tự tìm ý tưởng app, build, test–fix, nộp store, làm marketing hằng ngày, đo kết quả rồi học cho vòng sau. Bạn duyệt ý tưởng và đọc báo cáo mỗi sáng.**

*An orchestrator that chains izi-scout → izi-team → izi-marketing into one closed loop across many apps, on a schedule, with a daily per-app report.*

izi-company không có agent làm việc riêng. Nó là lớp điều phối đứng trên ba plugin anh em:

| Plugin | Trả lời câu hỏi | Lệnh |
|---|---|---|
| [izi-scout](https://github.com/lehongphuong/izi-scout-plugin) | nên làm app gì | `/scout`, `/scout-spec`, `/scout-review` |
| [izi-team](https://github.com/lehongphuong/izi-team-plugin) | làm app đó cho xong và sạch bug, nộp store | `/team-build`, `/team` |
| [izi-marketing](https://github.com/lehongphuong/izi-marketing-plugin) | kéo người dùng về | `/mkt-setup`, `/mkt` |

Ba plugin đã trao đổi với nhau bằng file (`handoff/`, `qa/`, `mkt/`). Phần còn thiếu là người giữ nhịp: ai gõ lệnh kế tiếp, ai nhớ ngày thứ 14 phải đánh giá, ai gom mọi câu "cần anh quyết" về một chỗ. Đó là việc của plugin này.

## Vòng khép kín

```
        ┌───────────────────────────── bài học chỉnh thang điểm ─────────────────────────────┐
        ▼                                                                                    │
  izi-scout ──G1──► bộ bàn giao ──► /team-build ──► /team (test–fix đủ) ──► nộp store ──► live ──► đánh giá ngày 14, 30 ──G6
  tìm ý tưởng      REQUIREMENTS      build            QA + designer +            release          │
                   + BRIEF            │               store-review                                │
                                      └──── /mkt pre ────────────────► /mkt launch ──► /mkt live (tick mỗi ngày)
                                                                         phản hồi người dùng ──► /team feedback ──► bản vá
```

- **G1** bạn chọn ý tưởng (3 thẻ tốt nhất, kèm bằng chứng và lý do không nên làm). Đây là cổng duy nhất trước khi app lên store.
- **Nộp store không hỏi**: izi-team sạch bug trong mức fix và qua store-review thì phát hành công khai luôn (Android `production`, iOS gửi xét duyệt). Muốn duyệt tay thì thêm cổng `G4` trong `company/CONFIG.md`.
- **G5** mọi khoản chi tiền (không tắt được). **G6** chỉ hỏi khi muốn dừng hẳn một app đã có người dùng; sửa hay mở rộng (không tốn tiền) thì CEO tự quyết.
- **CEO quyết mọi thứ còn lại.** Team con hỏi cách làm (`Loại: QUYẾT`) thì điều phối — giờ là CEO — chọn phương án ngay trong lượt, ghi vào `CLAUDE.md` của app và `DECISIONS.md`, mở lại team luôn. Báo cáo ngày có mục "CEO đã quyết hôm nay" để bạn đảo lại (`/company reject D-12 "…"`).
- Sau `/team-build` luôn có một lượt `/team` riêng: `/team-build` chỉ test theo tiêu chí của yêu cầu; lượt `/team` mới chạy QA đủ, designer chấm giao diện và store-review soát luật store.

## Cách nó chạy

```
<workspace>/
  company/     CONFIG · STATE · PORTFOLIO · INBOX · DECISIONS · BRAND · LEDGER · OPS_LOG · apps/<slug>.md · reports/<ngày>.md · brand/
  lab/         izi-scout làm việc ở đây (lab/scout/)
  apps/<slug>/ mỗi app một repo: handoff/ qa/ mkt/ + mã nguồn
```

- Mỗi team là **một tiến trình `claude -p` riêng** trong đúng thư mục của nó. Ba plugin đều có hook giữ lượt và hook chặn điều phối; chạy chung một phiên thì chúng chặn lẫn nhau.
- `launchd` gọi `company.sh tick` mỗi 30 phút. Script so trạng thái ba team với lượt trước bằng shell; **chỉ khi có gì đổi mới gọi Claude** (`/company tick`), nên những giờ không có gì xảy ra không tốn token.
- Mỗi lượt `/company`: đọc ảnh chụp trạng thái → nhận câu trả lời của bạn trong INBOX → mở team cần chạy → ghi sổ → tới giờ thì viết báo cáo ngày. Xong là dừng, không ngồi chờ.
- Team con chạy không người: câu trả lời cho mọi câu hỏi "một lần" của ba plugin được ghi sẵn vào `CLAUDE.md` của `lab/` và của từng app. Việc chỉ người làm được thì team con ghi `NEED_HUMAN` + `Loại: TAY`, công ty chép sang `company/INBOX.md` (kèm phương án dự phòng đang chạy, không chặn) và gửi Lark.

### Các vai của công ty

| Vai | Lệnh | Làm gì |
|---|---|---|
| CEO | `/company` | quyết, điều phối ba team, chỉ đưa bạn ý tưởng (G1) và chi tiền (G5) |
| Platform Ops | `/izi-company:ops <app>` | tự làm trên console đã đăng nhập: app record App Store Connect, app Google Play + App content, service account Play, APNs key, API key và nối kênh Post for Me, AdMob, RevenueCat |
| Hạ tầng | `/izi-company:infra <app>` | soát app cần gì (backend, trang chính sách, support), dựng trang tĩnh miễn phí (Cloudflare Pages / Firebase Hosting), deploy backend lên server của bạn qua SSH + DNS Cloudflare |
| Thương hiệu | `/izi-company:brand [app]` | dựng logo/avatar/ảnh bìa, đồng bộ tên, avatar, bio, link của mọi kênh mạng xã hội theo `company/BRAND.md` (kênh chung của công ty + kênh riêng của app khi cần) |
| Tài chính | `company.sh ledger` | sổ chi `company/LEDGER.md` so với ngân sách tháng |
| Nhân sự (HR) | `/izi-company:hr` (CEO mở) | thiếu người làm thì soát agent có sẵn, viết JD, phỏng vấn bản nháp trên mẫu nhỏ, đề xuất tuyển (G7); bạn duyệt → đưa agent mới vào plugin `izi-staff`, push, cài lên máy, ghi `company/STAFF.md`; chấm thử việc |
| Nhân viên | `/izi-staff:<vai>` (CEO giao) | agent do HR tuyển, vd `content-editor` (Biên tập nội dung): soạn lô nội dung theo schema app, đối chiếu từ điển bằng script, tự soát hai lượt, nhập ở trạng thái chưa kiểm cho người kiểm thật |

Khoá lấy từ dashboard được lưu bằng `pbpaste | company.sh secret-set KEY` (giá trị không đi qua file nào khác).

## Cài đặt

Cần đủ bốn plugin (và `izi-staff` — nhân viên do HR tuyển — cài cùng marketplace izi-company):

```
/plugin marketplace add lehongphuong/izi-scout-plugin      → /plugin install izi-scout@izisoft-scout
/plugin marketplace add lehongphuong/izi-team-plugin       → /plugin install izi-team@izisoft
/plugin marketplace add lehongphuong/izi-marketing-plugin  → /plugin install izi-marketing@izi-marketing
/plugin marketplace add lehongphuong/izi-company-plugin    → /plugin install izi-company@izi-company
                                                            → /plugin install izi-staff@izi-company
```

Rồi:

```
mkdir ~/izi-company && cd ~/izi-company && claude
/company-setup        hỏi một lần: định hướng, ngân sách, cổng duyệt, tài khoản, đăng nhập web; cài lịch chạy
/company              bắt đầu: việc đầu tiên là cho scout đi tìm ý tưởng
```

### `/company-setup` hỏi gì

Hỏi hết một lần để về sau không dừng giữa chừng. Chi tiết: [`ACCOUNTS.md`](plugins/izi-company/skills/company-playbook/ACCOUNTS.md).

1. **Máy**: tự kiểm claude, git, flutter, Xcode, Android SDK, ffmpeg, gh, firebase, Chrome, bốn plugin.
2. **Định hướng**: track (`vn`/`sub`/`ads`), stack mặc định, thời gian MVP, số app cùng lúc, ngân sách, cổng duyệt, mức phát hành, quyền của team con.
3. **Tài khoản và khoá**: hộp thư công ty, Lark webhook, Post for Me, App Store Connect, service account Play, RevenueCat/AdMob, Sensor Tower… Bạn điền vào **file bí mật ngoài git** (quyền 600), không dán vào chat.
4. **Đăng nhập một lần trong Chrome**: store console, Firebase, mạng xã hội, công cụ nghiên cứu. Agent dùng lại phiên đó.

Mục nào bỏ qua thì khả năng tương ứng bị tắt ngay từ đầu và ghi rõ trong `company/SETUP.md` (ví dụ: không có Post for Me → bài chỉ soạn, không tự đăng).

## Dùng hằng ngày

| Lệnh | |
|---|---|
| `/company` | chạy một lượt điều phối ngay (bình thường lịch tự gọi) |
| `/company hq` | mở trang **Trụ sở** (xem bên dưới) |
| `/company status` | cả công ty trong ≤15 dòng |
| `/company app <slug>` | một app: giai đoạn, tính năng, bug, marketing, việc đang chạy |
| `/company report` | viết báo cáo ngày ngay bây giờ |
| `/company approve G1-003 IDEA-007` · `reject G6-005 "lý do"` · `done H-006` | trả lời một mục trong INBOX |
| `/company pause` · `resume` · `stop` | tạm dừng điều phối · chạy lại · dừng cả việc đang chạy nền |
| `/company-setup check` · `accounts` · `reconfig` | kiểm lại môi trường · bổ sung tài khoản · chọn lại định hướng (track, nước, nền tảng, ngân sách, cổng, mức phát hành) |

Không mở Claude cũng xem được: trang Trụ sở, `bash company/bin/company.sh status`, hoặc đọc file.

### 🏢 Trụ sở — trang theo dõi và điều khiển

`http://127.0.0.1:7710/` — luôn bật sau `/company-setup` (launchd giữ sống), hoặc `bash company/bin/company.sh hq start`.

```
┌ IZI Software · Trụ sở · ĐANG CHẠY · lượt kế 08:30 (còn 12') · Chrome ✓ ────── [Tạm dừng] [Chạy lượt ngay] ┐
│ CHỜ ANH      G1-003 Chọn ý tưởng   [a] [b] [c ★em khuyên] [Trả lời khác…]                             │
│ DÒNG CHẢY    Scout │ Spec │ Setup │ Build │ QA │ Phát hành │ Chờ store │ Live                          │
│ ĐANG CHẠY    sitestamp.build · 2h14m · đợt B2 · dev#1 sửa stamp_list.dart · reviewer → APPROVE …    │
│              [Chi tiết] [Văn phòng pixel] [Nhắn team] [Dừng]                                         │
│ NHẬT KÝ      08:02 mở sitestamp.build · 07:40 việc chết, tự mở lại · tự quyết: chọn thông điệp A   │
└──────────────────────────────────────────────────────────────────────────────────────────────────────┘
```

- **Nhìn**: team nào đang chạy, bước nào, agent con nào đang làm gì, từng lệnh vừa chạy (đọc transcript Claude Code của đúng phiên nhờ `--session-id`), số token, lượt điều phối gần nhất, app ở giai đoạn nào, nhật ký những gì điều phối tự quyết.
- **Can thiệp**: trả lời INBOX bằng một nút (điều phối chạy lượt ngay, không chờ 30 phút); tạm dừng / chạy tiếp; chạy lượt ngay; dừng hoặc mở lại một việc; mở văn phòng pixel của izi-team cho app.
- **Nhắn team đang chạy**: *chèn vào phiên* (hook `boss-msg.sh` đưa lời nhắn vào lần dùng công cụ kế tiếp, team không phải dừng) · *dừng rồi chạy tiếp* (`claude --resume` giữ nguyên ngữ cảnh) · *để cho lượt sau* (`company/ORDERS.md`). Mọi lời nhắn có dòng trong DECISIONS.
- **Các tab điều khiển** (0.4.0) — mỗi nút gọi một lệnh `company.sh`, có hộp xác nhận, ghi DECISIONS:
  - **Ý tưởng**: mọi thẻ của mọi lab (lọc track/verdict/trạng thái/vòng, tìm không dấu), chi tiết thẻ (điểm từng phần, nỗi đau kèm trích dẫn, kết luận kiểm chứng, file bàn giao); **Chạy tìm ý tưởng** theo track `sub`/`ads`/`vn` (vòng nhanh, auto, ngách) — `company.sh scout`; **Duyệt** (= G1) / **Gác lại** / **Loại** (kèm loại cả ngách) / **Hồi sinh** — `company.sh idea`.
  - **Dev**: tính năng theo đợt, bug (lọc, ảnh bằng chứng), store (phiên bản, trạng thái duyệt), việc còn vướng; **Chạy test–fix** (quick/mặc định/all), **Phát hành** (= G4), **Xử lý phản hồi**, **Kiểm trạng thái store** (việc nhẹ `<app>.store`), **Nhắn dev / đổi ưu tiên bug** — `company.sh team`.
  - **Marketing**: hàng chờ duyệt có xem trước ảnh/video, bảng bài, kênh đã nối, lịch 12 tuần, số liệu tuần, phản hồi người dùng; **Duyệt/Loại bài**, đổi **giai đoạn**/**thị trường**/**chế độ duyệt**, **tick**, **đóng tuần**, **dừng** — `company.sh mkt`.
  - **Nhân sự**: nhân viên izi-staff, hồ sơ tuyển (JD, chạy thử), cổng G7.
  - **Nhật ký**: toàn bộ DECISIONS, nút đã bấm, nhật ký điều phối, báo cáo theo ngày.
  - **Cài đặt**: sửa khoá CONFIG trong danh sách cho phép (track, ngân sách, MAX_*, cổng — G5 luôn bật, tự động…), lịch tự động, **sao lưu**.
  - **Tổng quan** thêm ô số (ý tưởng đáng xem, bug mở, bài chờ duyệt, việc đang chạy) và **xu hướng 30 ngày** (chỉ mục SQLite dẫn xuất `company/.jobs/hq-index.sqlite`).
- **Sao lưu**: `company.sh backup init` tạo repo GitHub **private** `<GITHUB_OWNER>/izi-<workspace>-data`, mỗi ngày đẩy `company/`, `lab*/scout/` (trừ evidence), `apps/*/{CLAUDE.md,handoff,qa/*.md,qa/bugs,qa/features,mkt}` (trừ video, file > 5 MB); file chứa giá trị bí mật bị bỏ trước khi commit. Dữ liệu gốc vẫn là file Markdown trên máy.
- **Thông báo**: tiêu đề tab hiện số việc chờ; bật thông báo trình duyệt để biết khi có mục INBOX mới hoặc một việc chết.
- **An toàn**: chỉ nghe `127.0.0.1`; nút bấm cần token trong trang và từ chối Host/Origin lạ; giá trị trong file bí mật bị che `•••` ở mọi chỗ trang hiện; nút chỉ gọi các lệnh `company.sh` cố định.

#### Xem và điều khiển từ xa (Cloudflare Tunnel + Access)

```bash
bash company/bin/company.sh hq tunnel setup hq.izisoft.io anh@example.com   # một lần; thêm email: cách nhau dấu phẩy
bash company/bin/company.sh hq tunnel status | stop
```

- Cần `CLOUDFLARE_HQ_API_TOKEN` (hoặc `CLOUDFLARE_API_TOKEN` nếu đủ quyền) (quyền: Account › Cloudflare Tunnel Edit, Access: Apps and Policies Edit, Access: Organizations, Identity Providers, and Groups Edit; Zone › DNS Edit) và `CLOUDFLARE_ACCOUNT_ID` trong file bí mật, tên miền đã nằm trên Cloudflare, và Zero Trust đã bật (gói Free, đặt team name một lần ở one.dash.cloudflare.com).
- `setup` dựng bằng API theo thứ tự **đóng trước, mở sau**: đăng nhập bằng mã email (One-time PIN) → ứng dụng Access chỉ cho các email đã ghi → ghi `HQ_PUBLIC_HOST`, `HQ_ALLOW_EMAIL`, `HQ_ACCESS_AUD`, `HQ_ACCESS_TEAM` vào CONFIG → đường hầm trỏ `127.0.0.1:<HQ_PORT>` → DNS. Token đường hầm lưu `HQ_TUNNEL_TOKEN` trong file bí mật; launchd giữ `cloudflared` luôn chạy (`<label>.tunnel`, log `company/runs/tunnel.log`). Cuối lệnh tự kiểm người lạ vào bị chặn.
- Hai lớp: Cloudflare chặn ở biên; `hq.py` tự xác minh JWT Access (RS256, đúng `aud`/`iss`, email trong danh sách) cho mọi yêu cầu mang tên miền công khai, thiếu cấu hình thì chặn hết. Nút bấm từ xa ghi `anh (từ xa)` và email vào `company/runs/hq-actions.log`.
- Đã mở ra mạng thì Trụ sở luôn nghe đúng `HQ_PORT` (không nhảy cổng). Văn phòng pixel chỉ mở được trên máy. Máy Mac ngủ thì cả công ty lẫn đường hầm cùng dừng.

Đặc tả: [`docs/hq/SPEC.md`](docs/hq/SPEC.md), các tab điều khiển: [`docs/hq/CONTROL-SPEC.md`](docs/hq/CONTROL-SPEC.md).

### Báo cáo và trạng thái theo ngày

- `company/reports/YYYY-MM-DD.md`: báo cáo ngày của cả công ty. Dòng đầu là việc cần bạn quyết; sau đó mỗi app một dòng (giai đoạn, tiến độ hôm nay so với hôm qua, bug mở, marketing, vướng gì, dự kiến bước kế). Gửi kèm qua Lark nếu có webhook.
- `company/apps/<slug>.md`: hồ sơ từng app, mỗi ngày thêm một khối. Đọc từ trên xuống là thấy app đi qua từng ngày thế nào.
- `company/INBOX.md`: việc chờ bạn. Trả lời bằng lệnh, hoặc ghi dòng `→ Trả lời: …` ngay dưới mục.
- `company/DECISIONS.md`: ai quyết gì, khi nào, vì sao (cả những việc điều phối tự quyết).
- `company/` được commit mỗi ngày, nên `git log company/` là lịch sử trạng thái.

Mọi con số trong báo cáo lấy từ script đếm trên file của ba team (`FEATURES.md`, `BUGS.md`, `POSTS.md`, `METRICS.md`), không do model ước.

## Nó luôn dừng chờ bạn ở đâu

Duyệt ý tưởng (G1) · chi tiền dưới mọi hình thức, kể cả thuê server, mua tên miền (G5) · dừng hẳn một app đã có người dùng (G6) · tuyển agent mới (G7). Ngoài ra chỉ những việc nền tảng bắt người thật: ký hợp đồng cấp tài khoản (Paid Apps Agreement, thuế, ngân hàng), mã 2 bước / số điện thoại / xác minh danh tính, tạo tài khoản mới, cấp thông tin server/tên miền/Cloudflare chưa có, đăng vào nhóm của người khác, người thật phải đứng tên (người kiểm khi app hứa "có người kiểm", luật sư ký) — phần agent làm trước được thì HR tuyển agent làm, bạn chỉ còn phần phải là người. Những mục này không chặn: CEO cho chạy phương án dự phòng trong lúc chờ. Cổng G thì bạn im lặng không được tính là đồng ý.

## ⚠️ Nên biết trước khi bật

- **`--dangerously-skip-permissions`** (lựa chọn "tự động hoàn toàn" lúc setup) cho team con chạy mọi lệnh trên máy. Nên dùng một máy riêng cho việc này, và không để khoá production của dự án khác trên đó.
- **Đăng ký tài khoản bằng bot dễ bị khoá.** Tài khoản nền tảng (Google, Apple, TikTok, Facebook) được tạo và đăng nhập một lần lúc setup, có bạn ngồi cùng. Plugin không tự đăng ký tài khoản mới; thao tác **trong** tài khoản đã đăng nhập (tạo app, lấy khoá, nối kênh, sửa profile) thì Platform Ops và Thương hiệu tự làm, ghi từng việc vào `company/OPS_LOG.md`.
- **Mật khẩu** nằm trong `~/.izi-company/<workspace>/secrets.env` và được nạp vào môi trường của team con. Hook `secret-guard` chặn đọc thẳng file đó và chặn ghi giá trị vào `company/`, `lab/`, `CLAUDE.md`.
- **Chi phí token**: một app đi từ ý tưởng tới store là ba team chạy nhiều giờ. `MAX_APPS` và `MAX_BUILDS` mặc định là 1; nâng lên khi đã chạy trọn một app.
- **Máy phải thức**: launchd không chạy khi máy ngủ.
- **HR push vào repo plugin**: khi bạn duyệt G7, `company.sh hire` dùng bản clone riêng `~/.izi-company/<workspace>/staff-repo`, đẩy nhánh `hr/REQ-xxx`, mở PR và tự merge vào `main` của `STAFF_REPO_URL`, rồi `claude plugin update`. Máy cần `gh` đã đăng nhập với quyền push repo đó.

## Kiểm thử

```
bash plugins/izi-company/scripts/tests/run-all.sh                  # mọi bộ test (*.test.sh, *.test.py)
python3 plugins/izi-company/scripts/tests/hq_mock.py --port 7799   # trang Trụ sở với dữ liệu mẫu, không cần workspace
```

- `company.test.sh`: `company.sh` và `secret-guard.sh` trên một workspace giả với một `claude` giả: đọc trạng thái, mở/giới hạn việc chạy nền, lượt tick chỉ gọi Claude khi có thay đổi, các lệnh của Trụ sở (answer, pause, msg, restart, hq), không lộ bí mật.
- `hq.test.py`: server Trụ sở trên workspace và transcript giả: hình JSON của API, đọc transcript tăng dần, che bí mật, chặn token/Host/Origin sai, nút gọi đúng lệnh.
- `boss-msg.test.sh`: hook nhắn tin giao đúng một lần, gộp lời nhắn, không chạy ngoài phiên do công ty mở.
- Mỗi tab một cặp test: `ideas.test.sh` + `hq_ideas.test.py`, `dev.test.sh` + `hq_dev.test.py`, `mkt.test.sh` + `hq_mkt.test.py`, `config.test.sh` + `hq_settings.test.py`, `backup.test.sh` + `hq_index.test.py`, `hq_staff.test.py`.

## Giới hạn hiện tại (0.4.0)

- Nhân viên `izi-staff` chưa chạy trọn trên dữ liệu thật; chất lượng thật được chấm ở việc thử việc đầu tiên.
- Việc mở bằng bản cũ hơn 0.1.5 không có mã phiên: Trụ sở đoán transcript theo thời gian mở việc, và "dừng rồi chạy tiếp" mở lại từ đầu kèm lời nhắn thay vì `--resume`.
- Hook nhắn tin chỉ có trong phiên con khi plugin izi-company đã cập nhật lên 0.1.5 (hook đọc từ bản plugin đã cài).
- Chưa chạy trọn một app thật qua cả bốn plugin. Script có kiểm thử tự động; hai skill điều phối thì chưa được thử trên dữ liệu thật, và lần chạy đầu gần như chắc chắn lộ chỗ lệch ở các điểm nối file.
- Chế độ chạy không người cần izi-scout ≥ 0.2.2, izi-team ≥ 0.6.6, izi-marketing ≥ 0.1.2 (hook `unattended.sh` chặn hộp hỏi khi `IZI_COMPANY=1`). Bản cũ hơn vẫn chạy nhờ `CLAUDE.md`, nhưng câu hỏi lọt qua sẽ treo tới khi quá `MAX_JOB_HOURS`.
- Trả lời INBOX bằng lệnh, sửa file hoặc nút trên Trụ sở. Trả lời thẳng trên Lark chưa có.
- Kiểm trạng thái store là việc nhẹ do anh bấm (Dev → Kiểm trạng thái store) hoặc CEO mở; chưa tự chạy mỗi ngày.
- Trụ sở chỉ có một người dùng (chủ công ty), chưa phân quyền theo vai.
- Lịch tự động mới có cho macOS (launchd); Linux in sẵn dòng crontab.

## Lộ trình

- [x] 0.1 — khung điều phối, setup hỏi một lần, tick theo lịch, INBOX, báo cáo ngày
- [x] 0.1.1 — ba plugin con hiểu trực tiếp `IZI_COMPANY=1` (chặn hộp hỏi, lấy trả lời sẵn)
- [x] 0.1.2 — sửa sau lượt chạy thật đầu tiên: `CHILD_MODEL: (trống)` không còn thành `--model`; phiên con chờ agent nền tới khi xong; `status` in mọi lab (`lab-<track>/`) kèm 3 thẻ điểm cao nhất; tick không gọi Claude khi team con chỉ đổi bước; tick hỏng thì lượt sau thử lại; màn hình theo dõi `company.sh watch`; thông báo màn hình khi chưa có Lark; scout 0 KEEP thì điều phối tự xoay tới `SCOUT_TỰ_XOAY` vòng trước khi hỏi; `stop` dừng cả cây tiến trình; log bỏ cảnh báo quyền; quy trình rõ cho vòng scout 0 KEEP
- [x] 0.1.3 — profile Chrome riêng cho công ty (`CHROME_PROFILE_DIR`, `CHROME_DEVICE_ID`, lệnh `company.sh chrome`): agent không dùng profile cá nhân của chủ máy
- [x] 0.1.4 — `/company-setup reconfig` hỏi lại định hướng kèm nước của từng track; `accounts`/`check` in định hướng đang dùng; AppMagic là nguồn số liệu của scout (`APPMAGIC: web`)
- [x] 0.1.5 — trang **Trụ sở** (`company.sh hq`): xem team con và agent con theo thời gian thực từ transcript, trả lời INBOX bằng nút, tạm dừng/chạy lượt ngay, dừng/mở lại việc, nhắn team đang chạy (chèn vào phiên, `--resume`, dặn cho lượt sau), thông báo trình duyệt; `company.sh` thêm `pause resume kick answer restart msg hq office`
- [x] 0.2.0 — công ty tự chủ: điều phối thành CEO tự quyết (`Loại: QUYẾT | TAY`), cổng mặc định chỉ G1 + G5; vai mới Platform Ops, Hạ tầng, Thương hiệu, sổ chi; setup hỏi server / tên miền / Cloudflare từ đầu; `company.sh secret-set`, `ledger`; cần izi-team ≥ 0.7.0, izi-marketing ≥ 0.2.0. Nâng cấp workspace cũ: `/company-setup check`
- [x] 0.2.3 — Trụ sở từ xa: `company.sh hq tunnel` dựng Cloudflare Tunnel + Access bằng API, `hq.py` xác minh JWT Access
- [x] 0.3.0 — bộ phận **Nhân sự (HR)**: thiếu người làm thì HR soát agent có sẵn, viết JD, phỏng vấn bản nháp, đề xuất cổng **G7**; duyệt → agent vào plugin mới `izi-staff`, push + PR + merge, cập nhật máy, `company/STAFF.md` (thử việc → chính thức); `company.sh hire`, `company.sh staff`; Trụ sở có khối Nhân sự; nhân viên đầu tiên `content-editor`. Thiết kế: `docs/hr/SPEC.md`
- [x] 0.4.0 — **Trụ sở điều khiển**: tab Ý tưởng / Dev / Marketing / Nhân sự / Nhật ký / Cài đặt, chạy scout theo track, duyệt/loại/hồi sinh thẻ, test–fix/phát hành/kiểm store, lệnh marketing, sửa CONFIG, xu hướng 30 ngày (SQLite dẫn xuất), sao lưu lên repo GitHub private; tách `hq.py`/`company.sh`/`hq.html` theo mảng. Thiết kế: `docs/hq/CONTROL-SPEC.md`
- [x] 0.4.1 — **Việc tay tự kiểm**: dòng việc tay có `mở khoá:`, CEO tự chạy lại việc mở khoá mỗi 6 giờ thay vì chờ anh `done` (anh tạo tài khoản/đăng nhập mà quên báo thì team vẫn đi tiếp); `done H-xxx "mục 2, 3"` đóng từng dòng. Trụ sở tab Marketing: kênh có 4 trạng thái (đã nối · người đăng · chờ tài khoản · tạm bỏ) thay vì luôn "chưa nối", đối chiếu `mkt/evidence/accounts-*.json` của Post for Me
- [x] 0.5.0 — **Bộ kênh theo thị trường**: mỗi tài khoản mạng xã hội thuộc đúng một bộ kênh (`chung` · `tt:<nước>` dùng chung cho mọi app cùng nước · bộ riêng của app), bảng Kênh thêm cột `Nước | Ngôn ngữ | Post for Me` và bảng `App → bộ kênh`; Brand không đổi tên tài khoản của bộ khác, tài khoản phải đăng ký mới thì soạn `SIGNUP.md` (email bí danh, mật khẩu lưu file bí mật, handle còn trống, bio đúng ngôn ngữ, lưu ý vùng TikTok) và một việc tay mỗi bộ có `mở khoá:`; Ops nối Post for Me theo handle; Trụ sở chỉ coi kênh đã nối khi đúng tài khoản
- [x] 0.6.1 — **Email đăng ký theo tên miền**: Brand tự bật Cloudflare Email Routing cho tên miền con `social.<DEPLOY_DOMAIN>` (API, không đủ quyền thì qua dashboard; không bao giờ đụng MX của tên miền gốc), mỗi tài khoản TikTok/X/Instagram cần đăng ký có địa chỉ `<nền tảng>.<bộ>@social.<tên miền>` về hộp thư công ty — không phải tạo Gmail mới; `SIGNUP.md` có khối Nhịp tạo (≤2 tài khoản/ngày/nền tảng, 3 ngày hâm nóng, cấm antidetect/mua tài khoản/SIM thuê); `Kênh riêng: có` chỉ đặt khi app đã chứng minh (G6 `MỞ RỘNG`), mặc định mọi app cùng nước dùng chung bộ `tt:<nước>`
- [x] 0.6.3 — **Brand tự tạo đủ bộ kênh nền**: bộ của app luôn gồm Facebook Page, YouTube, Instagram, Threads, TikTok (+ kênh thêm của brief), không chỉ kênh brief nhắc; tự tạo Page/kênh YouTube/Instagram (Tạo tài khoản mới trong Accounts Center, email `social.<tên miền>` khi bị đòi)/Threads, TikTok/X vào SIGNUP.md; CEO không bỏ kênh chỉ để tránh việc tay; Brand sửa dòng `chờ tài khoản` cũ trong CHANNELS.md khi kênh đã có
- [x] 0.6.4 — Brand **phải thử tạo thật** Facebook Page/YouTube/Instagram/Threads trước khi ghi `thiếu (TAY)` (ghi đúng chặn gặp phải); chưa có MX ở `social.<tên miền>` là việc phải bật ngay, không phải lý do dùng bí danh Gmail; quyết định cũ "bỏ kênh" để tránh việc tay hết hiệu lực; skill không chèn ghi chú cũ vào prompt
- [x] 0.6.2 — **Giao việc cho CEO ngay trên Trụ sở**: trang chủ có ô "Giao việc cho CEO" (dưới "Chờ anh") — viết việc giao, câu hỏi hoặc định hướng, bấm Gửi (⌘↵) là ghi mục `company` vào `ORDERS.md` (`company.sh ceo`) và gọi lượt điều phối ngay; CEO xử lý trước mọi việc khác trong lượt và trả lời bằng `[XONG <giờ>: <trả lời>]`, Trụ sở hiện câu trả lời ngay dưới lời giao (8 lời gần nhất, cả lời hết hiệu lực); gửi lúc CEO đang có lượt thì lượt đó xong sẽ tự gọi thêm một lượt
- [ ] 0.4 — trả lời cổng duyệt ngay trên Lark
- [ ] 0.5 — nhiều app song song, tự nâng mức tự chủ theo kết quả các app trước

## Giấy phép

MIT

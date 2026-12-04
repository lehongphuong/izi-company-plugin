# SPEC — Bộ phận Nhân sự (HR): thiếu người thì tuyển agent

Phiên bản đích: izi-company 0.3.0 · izi-staff 0.1.0 (plugin mới, cùng marketplace `izi-company`) · ngày 2026-12-05.
Nhánh: `claude/hr-staff` (nền: `origin/main` 0.2.4 + gộp `claude/hq-remote` PR #9).

## 0. Vấn đề (từ INBOX thật của workspace company1)

| Hiện tượng | Gốc |
|---|---|
| H-010/H-011/H-014 mục 2: "Biên tập viên Nhật–Hàn cho ≥300 mục N3" nằm chờ anh 3 ngày, chặn gửi App Review, ngày ra mắt 2026-12-24 | PIPELINE "Luôn cần anh" có dòng **"Chuyên gia người thật (biên tập viên ngôn ngữ, luật sư) → TAY"**: công ty không có cách tạo người làm mới, nên mọi việc cần chuyên môn mà agent đang có không làm đều đẩy về anh |
| Danh sách agent cố định (izi-scout, izi-team, izi-marketing, ops/infra/brand) | thêm vai mới = anh tự viết plugin |

## 1. Nguyên tắc

1. **Thiếu người làm thì tuyển, không đẩy cho anh.** Việc mà một agent làm được (viết, dịch, biên tập, soát, nhập liệu, nghiên cứu, thao tác console đã đăng nhập…) nhưng chưa có agent nào được giao → CEO mở HR. Chỉ việc trong "Luôn cần anh" (tiền, hợp đồng, mã 2 bước, danh tính mới, tài khoản không phải của công ty, đăng vào nhóm người khác, **người thật phải đứng tên/chịu trách nhiệm**) mới tới anh.
2. **Tuyển luôn qua anh: cổng G7.** Như G5: không tắt được, không tự chọn khi anh im lặng. Anh duyệt trên Trụ sở bằng một chữ.
3. **HR viết JD, phỏng vấn, rồi mới đề xuất.** Đề xuất G7 luôn kèm kết quả chạy thử bản nháp trên một mẫu nhỏ, để anh thấy chất lượng trước khi duyệt.
4. **Duyệt xong là có người ngay:** HR đưa agent vào plugin `izi-staff` (repo izi-company-plugin), push, PR, tự merge, cập nhật plugin trên máy, ghi `company/STAFF.md`. Lượt CEO kế tiếp giao việc thử việc.
5. **Nhân viên mới tách khỏi bộ điều phối.** HR chỉ ghi vào `plugins/izi-staff/`; không bao giờ sửa CEO, PIPELINE, script, ba plugin team. Tuyển nhầm không làm hỏng công ty.
6. **Trung thực.** Sản phẩm agent làm ra không bao giờ ghi là người viết hay người kiểm; agent không tự đánh dấu "đã kiểm thay người".
7. **Thử việc rồi mới chính thức.** Việc đầu tiên nhỏ, HR chấm theo tiêu chí trong JD; đạt → chính thức; trượt 2 lần → HR sửa JD hoặc CEO cho nghỉ.

## 2. Tên chuẩn (hợp đồng giữa các task — mọi file phải dùng đúng)

| Thứ | Tên |
|---|---|
| Vai HR | skill `/izi-company:hr`, agent `izi-company:hr`, file `skills/hr/SKILL.md`, `agents/hr.md` |
| Việc HR | `company.hr`, thư mục `.` (gốc workspace), loại việc `hr` (không nặng) |
| Plugin nhân viên | `izi-staff`, thư mục `plugins/izi-staff/`, cài `izi-staff@izi-company` |
| Nhân viên | agent `izi-staff:<vai>`, skill `/izi-staff:<vai>`; `<vai>` khớp `^[a-z][a-z0-9-]{1,30}$`, không trùng loại việc gốc (`scout spec review setup build qa release feedback mkt mkttick ops infra brand hr company`) |
| Việc của nhân viên | `<app>.<vai>` (vd `geomsu-jlpt.content-editor`), loại việc không nặng; thư mục STATE con `.izi-company` (như ops) |
| Cổng | **G7** "Tuyển nhân sự", mã `G7-<nnn>` |
| Hồ sơ tuyển | `company/hr/REQ-<nnn>.md`, bản nháp `company/hr/REQ-<nnn>/agent.md`, `company/hr/REQ-<nnn>/SKILL.md`, chạy thử `company/hr/REQ-<nnn>/trial/` |
| Danh sách nhân sự | `company/STAFF.md` (của công ty), `plugins/izi-staff/ROSTER.md` (của plugin) |
| Mã nhân viên | `NV-<nnn>` (trong STAFF.md của workspace) |
| Kết quả việc của nhân viên | `apps/<slug>/handoff/STAFF-<vai>.md` (việc của app) hoặc `company/hr/out/STAFF-<vai>.md` (việc cấp công ty) |
| Lệnh script | `company.sh hire REQ-<nnn>`, `company.sh staff [list|kinds|add|set|result]` |
| Khoá CONFIG | `STAFF_REPO_URL` (mặc định `https://github.com/lehongphuong/izi-company-plugin.git`), `HR_TỐI_ĐA_TUẦN` (mặc định `2`) |
| Nhân viên đầu tiên | `content-editor` "Biên tập nội dung" — NV-001 ở company1 |

## 3. Luồng tuyển

```
CEO (Bước 3) gặp việc thiếu người
  ├─ STAFF.md có vai làm được (thử việc|chính thức) → run <app>.<vai>   (không tuyển)
  ├─ đã có REQ đang mở cho cùng nhu cầu → chờ, không mở thêm
  └─ run company.hr . "/izi-company:hr need \"<nhu cầu>\" --app <slug> --from <nguồn>"
        HR: REQ-nnn [mở] → soát agent có sẵn → JD + bản nháp → phỏng vấn → chấm
        Kết luận: DÙNG <plugin:agent>       → REQ [dùng <agent>]; CEO giao agent đó (qua skill/lệnh team có sẵn)
                  KHÔNG TUYỂN ĐƯỢC — <lý do> → REQ [không tuyển được]; CEO giữ TAY như cũ
                  ĐỀ XUẤT TUYỂN              → REQ [chờ G7]; CEO mở mục G7-nnn trong INBOX + notify
Anh: approve G7-nnn a | b "<sửa gì>" | c
  a/b → REQ [duyệt] → run company.hr . "/izi-company:hr onboard REQ-nnn [\"<ghi chú b>\"]"
        HR sửa bản nháp theo ghi chú (b) → company.sh hire REQ-nnn
        → push PR merge → plugin update → STAFF.md thêm NV [thử việc] → REQ [đã tuyển NV-nnn]
  c   → REQ [không tuyển]; mục TAY gốc giữ nguyên
CEO lượt sau: STAFF có NV thử việc chưa có việc → run <app>.<vai> theo "Việc thử việc" của REQ
  việc thoát → run company.hr . "/izi-company:hr review NV-nnn <app>.<vai>"
        đạt → company.sh staff result NV-nnn đạt → chính thức (tự đổi khi đang thử việc)
        trượt → staff result … trượt; trượt lần 2 khi thử việc → HR `revise` (REQ mới Loại: sửa) hoặc CEO cho nghỉ
```

Trạng thái REQ (dòng `Trạng thái:`): `mở` → `phỏng vấn` → `chờ G7` → `duyệt` → `đã tuyển NV-nnn`; kết thúc khác: `dùng <plugin:agent>`, `không tuyển được`, `không tuyển`. Chỉ HR và `company.sh hire` đổi dòng này, trừ `chờ G7 → duyệt|không tuyển` do CEO đổi khi anh trả lời G7. HR ghi `Nguồn: <nguồn> · App: <slug>` (không ghi `G7:`); CEO thêm `· G7: G7-<nnn>` khi mở mục G7 — `HR_TỐI_ĐA_TUẦN` đếm REQ có `G7:` trong 7 ngày. HR tự `revise` tối đa một lần mỗi NV mỗi tuần; quá thì CEO quyết.

## 4. Định dạng file (FORMATS.md chép nguyên)

### 4.1 `company/STAFF.md`

```
# Nhân sự — agent do HR tuyển

Mỗi nhân viên một dòng. `company.sh staff` đọc/ghi; CEO giao việc theo cột Vai. Trạng thái: thử việc | chính thức | tạm nghỉ | nghỉ.

| Mã | Vai | Tên | Plugin | Tuyển | REQ | Trạng thái | Việc | Đạt/Trượt | Ghi chú |
|---|---|---|---|---|---|---|---|---|---|
| NV-001 | content-editor | Biên tập nội dung | izi-staff | 2026-12-05 | trực tiếp | thử việc | 0 | 0/0 | N3 geomsu-jlpt |
```
Cột theo `awk -F'|'`: `$2` Mã, `$3` Vai, `$4` Tên, `$5` Plugin, `$6` Tuyển, `$7` REQ, `$8` Trạng thái, `$9` Việc, `$10` Đạt/Trượt, `$11` Ghi chú. Vai đang làm việc = Trạng thái `thử việc` hoặc `chính thức`.

### 4.2 `company/hr/REQ-<nnn>.md`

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

### 4.3 Bản nháp
- `company/hr/REQ-<nnn>/agent.md`: frontmatter `name: <vai>`, `description:` (một đoạn, bắt đầu bằng tên tiếng Việt, kết thúc "Do skill /izi-staff:<vai> giao."), `tools:` (chỉ trong tập cho phép §6.3), `model:`, `effort:`; thân theo khung §6.4.
- `company/hr/REQ-<nnn>/SKILL.md`: frontmatter `name: <vai>`, `description:`; thân: đọc tham số, chuẩn bị biến, giao agent `izi-staff:<vai>`, kiểm đầu ra, ghi `handoff/STAFF-<vai>.md`, in một dòng `KẾT QUẢ: …`.
- `company/hr/REQ-<nnn>/trial/`: đầu ra phỏng vấn. Không bao giờ nằm trong app.

### 4.4 `handoff/STAFF-<vai>.md` (nhân viên ghi, CEO đọc qua `status`/`digest`)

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

### 4.5 Mục G7 trong INBOX

```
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
```

### 4.6 CONFIG (thêm, có chú thích như các khoá khác)
```
STAFF_REPO_URL: https://github.com/lehongphuong/izi-company-plugin.git  (repo chứa plugins/izi-staff; HR push vào đây)
HR_TỐI_ĐA_TUẦN: 2  (số REQ tối đa được đưa lên G7 mỗi tuần)
```

### 4.7 Báo cáo ngày — thêm một dòng sau "Việc tay của anh"
`Nhân sự: 3 người (1 thử việc, 2 chính thức) · REQ mở: REQ-004 chờ G7-003 · hôm nay: NV-001 đạt thử việc`

## 5. Vai HR (`skills/hr/SKILL.md` + `agents/hr.md`)

Skill điều phối, agent làm (agent con không gọi được agent khác, nên phỏng vấn do skill giao). Chạy trong việc `company.hr` ở gốc workspace, không hỏi ai.

Tham số:
- `need "<nhu cầu>" [--app <slug>] [--from <nguồn>]`
- `onboard REQ-<nnn> ["<ghi chú của anh>"]`
- `review NV-<nnn> <tên việc>`
- `revise NV-<nnn> "<lý do>"` (REQ mới `Loại: sửa NV-<nnn>`, đi lại luồng `need` từ bước JD; bản sửa **luôn** qua G7 như tuyển mới)

### 5.1 `need`
1. Skill: kiểm `HR_TỐI_ĐA_TUẦN` (đếm REQ có `G7:` trong 7 ngày); đủ → ghi REQ `Kết luận: KHÔNG TUYỂN ĐƯỢC — đủ hạn mức tuần` và thoát 0. `grep` REQ đang mở cùng nhu cầu → in `ĐÃ CÓ: REQ-xxx`, thoát.
2. Agent `hr` (lượt 1): tạo `REQ-<n+1>.md` `Trạng thái: mở`; soát agent có sẵn: mọi `agents/*.md` trong `~/.claude/plugins/cache/*/*/*/agents/` (bản mới nhất mỗi plugin) — đọc `name` + `description`; ghi bảng "Đã soát". Có agent làm được ≥ 80% việc → `Kết luận: DÙNG <plugin:agent>`, `Trạng thái: dùng <plugin:agent>`, thoát. Việc thuộc "Luôn cần anh" → `KHÔNG TUYỂN ĐƯỢC — <lý do>`. Còn lại: viết JD, tiêu chí đạt (đo được), việc thử việc, bản nháp `agent.md` + `SKILL.md` theo §6.3–6.4; `Trạng thái: phỏng vấn`.
3. Skill: phỏng vấn — giao Agent `general-purpose` với **nguyên văn thân `agent.md`** làm chỉ dẫn, kèm: "chế độ phỏng vấn: chỉ đọc nguồn, chỉ ghi vào `company/hr/REQ-<nnn>/trial/`, không nhập vào hệ thống nào, không gọi API ghi, không đăng nhập"; quy mô nhỏ (≤ 20 đơn vị việc, ≤ 15 phút).
4. Agent `hr` (lượt 2): chấm `trial/` theo tiêu chí (chạy script kiểm khi tiêu chí đo được), ghi mục Phỏng vấn, Chi phí, Rủi ro; sửa bản nháp nếu chỗ trượt do chỉ dẫn; `Kết luận: ĐỀ XUẤT TUYỂN` (đạt) hoặc `KHÔNG TUYỂN ĐƯỢC — trượt phỏng vấn: <tiêu chí>`; `Trạng thái: chờ G7` khi đề xuất.
5. Skill in một dòng: `HR: REQ-003 ĐỀ XUẤT TUYỂN content-editor — chờ CEO mở G7` (hoặc kết luận khác). HR **không** ghi INBOX (CEO ghi).

### 5.2 `onboard`
1. REQ phải `Trạng thái: duyệt`, khác thì in lý do, thoát 3.
2. Có ghi chú của anh → agent `hr` sửa bản nháp đúng ghi chú, ghi Lịch sử.
3. Agent kiểm bản nháp lần cuối (§6.3 danh sách cấm, frontmatter đủ, `name` = `Vai`).
4. Skill chạy `bash company/bin/company.sh hire REQ-<nnn>`; in nguyên dòng cuối. Lỗi → giữ `Trạng thái: duyệt`, thêm Lịch sử dòng lỗi, in `HR: hire lỗi <mã> — <dòng lỗi>` (CEO xử lý như việc chết).

### 5.3 `review`
Đọc REQ (tiêu chí), `handoff/STAFF-<vai>.md`, đầu ra JD nêu; chạy script kiểm tiêu chí đo được; kết luận `đạt`/`trượt` + một câu → `company.sh staff result NV-<nnn> đạt|trượt "<câu>"`, thêm dòng Lịch sử vào REQ gốc. Script in `ĐỀ XUẤT: sửa JD hoặc cho nghỉ` → skill chạy luôn `revise` (một lần cho mỗi NV mỗi tuần).

### 5.4 Khung agent `agents/hr.md`
frontmatter: `name: hr`, `tools: Read, Glob, Grep, Bash, Write, Edit, WebFetch, WebSearch`, `model: claude-opus-5-5`, `effort: high`. Thân: vai, không hỏi ai, chỉ ghi trong `company/hr/` (+ `STAFF.md` qua script), không sửa plugin nào trực tiếp (chỉ `company.sh hire`), tập công cụ cho phép, danh sách "Luôn cần anh" không tuyển được, khung agent §6.4, luật trung thực.

## 6. Plugin `izi-staff`

### 6.1 Cấu trúc
```
plugins/izi-staff/
  .claude-plugin/plugin.json   {name: izi-staff, version: 0.1.0, description, author, homepage, license MIT, keywords}
  README.md                    nhân viên là gì, ai tuyển (HR của izi-company), cách gọi, không sửa tay
  ROSTER.md                    | Vai | Tên | Tuyển | REQ | Workspace | Mô tả ngắn |
  agents/<vai>.md
  skills/<vai>/SKILL.md
```
`.claude-plugin/marketplace.json` của repo thêm mục `izi-staff` (`source: ./plugins/izi-staff`, version khớp plugin.json, category `productivity`).

### 6.2 Phiên bản
`company.sh hire` tăng patch của izi-staff (cả `plugin.json` và mục trong `marketplace.json`) mỗi lần tuyển/sửa.

### 6.3 Luật bản nháp (HR và `hire` cùng kiểm)
- `tools` chỉ trong: `Read, Glob, Grep, Bash, Write, Edit, MultiEdit, WebFetch, WebSearch, Skill, mcp__claude-in-chrome__*` (Chrome chỉ khi JD có việc trên console đã đăng nhập trong "Quyền tự làm"). Không `Agent`.
- `model` một trong `claude-opus-5-5`, `claude-sonnet-5-5`, `claude-haiku-5-5`.
- Thân không chứa: lệnh `secret-get` (trừ khi JD nêu trang cần đăng nhập lại), `git push`, `claude plugin`, sửa `company/CONFIG.md`, `company/bin/`, `INBOX.md`, `DECISIONS.md`.
- `hire` kiểm máy: frontmatter có `name` = vai, `description`, `tools` ⊆ tập trên, không chứa `Agent`; vi phạm → thoát 5.

### 6.4 Khung thân agent nhân viên (HR điền)
1. Bạn là <Tên> của izi-company. KHÔNG hỏi ai. Mục tiêu (đầu ra cụ thể).
2. Đọc trước: `CLAUDE.md` app (mục Quyền tự làm, Quyết định của CEO), file đầu vào JD.
3. Quy trình đánh số, mỗi bước có cách tự kiểm (ưu tiên script).
4. Chế độ `thử` (quy mô thử việc) và `phỏng vấn` (chỉ ghi vào thư mục được chỉ).
5. Không làm (luôn gồm: chi tiền, danh tính mới, đánh dấu thay người, ghi rằng người viết/kiểm, đọc/in giá trị bí mật).
6. Vướng: ghi `handoff/STAFF-<vai>.md` `Trạng thái: vướng QUYẾT` + khối `## Cần CEO quyết`, hoặc `vướng TAY` + `## Việc tay`; tiền → `(G5)`.
7. Kết: cập nhật `handoff/STAFF-<vai>.md`, in `KẾT QUẢ: …`.

### 6.5 Nhân viên đầu tiên: `content-editor` (Biên tập nội dung)

Việc: soạn nội dung dữ liệu cho app nội dung (từ vựng, nghĩa, câu ví dụ, bản dịch, giải thích) theo đúng schema app, đối chiếu nguồn tham chiếu có giấy phép bằng script, tự soát hai lượt, nhập vào hệ thống của app ở trạng thái **chưa kiểm**, và chuẩn bị bảng soát cho người kiểm thật.

- `agents/content-editor.md`: `tools: Read, Glob, Grep, Bash, Write, Edit, WebFetch, WebSearch`, `model: claude-opus-5-5`, `effort: high`. Chế độ `viết` và `soát` (soát = đọc lô như người chưa từng thấy, không đọc ghi chú của người viết, ghi cờ).
- `skills/content-editor/SKILL.md` tham số: `/izi-staff:content-editor [số mục | lô <n>] [thử | đủ | phỏng vấn --out <dir>]`, chạy ở thư mục app. Mặc định `thử` = 20 mục. Điều phối: (1) agent `viết` → (2) agent `soát` trong ngữ cảnh mới → (3) agent sửa theo cờ → (4) script kiểm tự động → (5) nhập (không ở `thử`/`phỏng vấn`) → (6) ghi `handoff/STAFF-content-editor.md`.
- Đầu ra: `content-work/B<nnn>/items.json` (đúng schema app), `content-work/B<nnn>/check.txt` (kết quả script), `content-work/B<nnn>/REVIEW.md` (bảng cho người soát: mục có cờ lên đầu, mỗi dòng: id, từ, cách đọc, nghĩa, ví dụ, cờ; kèm hướng dẫn soát và ước lượng giờ), `content-work/B<nnn>/review.csv`.
- Nguồn tham chiếu: chỉ nguồn có giấy phép dùng được (vd JMdict CC BY-SA 4.0, ghi nguồn); danh sách từ theo cấp độ lấy từ nguồn mở có ghi giấy phép, không chép bộ đề có bản quyền. Ghi nguồn vào `REVIEW.md`.
- Kiểm bằng script (agent viết script vào `content-work/tools/`, dùng lại các lô sau): đúng schema, `item_id` không trùng và không dùng lại, mỗi `headword`+`reading` có trong từ điển tham chiếu, `meanings_ko` 1–3 mục, ví dụ có thì có đủ cặp, câu ví dụ chứa headword (hoặc dạng chia), không trùng mục đã có.
- Nhập: tìm đường nhập của app (API admin / trang nhập lô của web admin / script seed) theo `CLAUDE.md` app và mã nguồn backend (chỉ đọc). Tài khoản admin: `qa/TEST_ACCOUNTS.md` hoặc khoá trong file bí mật (`secret-has` trước). Nhập ở trạng thái chưa kiểm, `author_code` theo dòng quyết định trong `CLAUDE.md` app (mặc định `AI`). **Không bấm xuất bản, không đánh dấu đã kiểm, không điền mã người kiểm.** Không có đường nhập → vướng QUYẾT (`a) dev thêm script nhập lô · b) nhập qua web admin bằng Chrome`).
- Không sửa mã nguồn app, không commit (skill commit `content-work/` và handoff trong repo app nếu là git).

## 7. Script `company.sh`

### 7.1 Loại việc động
- `JOB_KINDS` gốc thêm `hr`. Hàm `staff_kinds`: các Vai có Trạng thái `thử việc|chính thức` trong `company/STAFF.md`. `cmd_run` chấp nhận `<app>.<kind>` khi kind thuộc gốc hoặc `staff_kinds`; thông báo lỗi liệt kê cả hai.
- `job_state_dir`: `ops|infra|brand|hr` và mọi vai nhân viên → `<dir>/.izi-company`.
- Việc nhân viên và `hr` không nặng.

### 7.2 `company.sh staff`
- `staff` / `staff list`: in bảng gọn `NV-001 content-editor (Biên tập nội dung) · thử việc · 0 việc · 0/0`.
- `staff kinds`: mỗi vai đang làm một dòng.
- `staff add <vai> "<Tên>" [REQ-nnn|trực tiếp] ["ghi chú"]`: kiểm vai hợp lệ (§2), chưa có dòng đang làm cùng vai; thêm dòng `NV-<max+1>` `thử việc`, ngày hôm nay, Plugin `izi-staff`; tạo STAFF.md nếu chưa có (đầu bảng §4.1). In `ĐÃ THÊM: NV-xxx <vai>`.
- `staff set NV-nnn <thử việc|chính thức|tạm nghỉ|nghỉ>`: đổi cột 8 rồi in dòng mới. Script không ghi DECISIONS (CEO ghi).
- `staff result NV-nnn đạt|trượt ["ghi chú"]`: Việc +1, Đạt hoặc Trượt +1; đang `thử việc` mà đạt → `chính thức`, in `CHÍNH THỨC: NV-xxx`; đang thử việc mà Trượt ≥ 2 → in `ĐỀ XUẤT: sửa JD hoặc cho nghỉ NV-xxx`. Ghi chú thay cột 11 khi có.
- Ghi bằng python3 hoặc awk ra file tạm rồi `mv` (không hỏng bảng khi lỗi giữa chừng).

### 7.3 `company.sh hire REQ-nnn [--dry-run]`
1. Đọc `company/hr/REQ-nnn.md`: `Trạng thái:` phải là `duyệt` (khác → in `CHƯA DUYỆT: …`, thoát 3); `Vai:`, `Tên:`, `Loại:`, `G7:` từ dòng `Nguồn:`. Có đủ `REQ-nnn/agent.md`, `REQ-nnn/SKILL.md`.
2. Kiểm vai (§2) và bản nháp (§6.3) → sai thoát 5. `Loại: tuyển mới` mà vai đã có trong `ROSTER.md` của repo → thoát 5; `Loại: sửa NV-xxx` thì được ghi đè.
3. Repo riêng của HR: `$HOME/.izi-company/<tên workspace>/staff-repo` (biến môi trường `IZI_STAFF_REPO` thay được, để test). Chưa có → `git clone <STAFF_REPO_URL>`; có → `git fetch origin`. `git checkout -B hr/REQ-nnn origin/main`. Không bao giờ đụng bản làm việc khác của anh.
4. Chép `agent.md` → `plugins/izi-staff/agents/<vai>.md`, `SKILL.md` → `plugins/izi-staff/skills/<vai>/SKILL.md`; thêm/cập nhật dòng `ROSTER.md`; tăng patch version izi-staff ở `plugin.json` và `marketplace.json` (python3 json, giữ thụt lề 2).
5. `"$CLAUDE_BIN" plugin validate plugins/izi-staff` (có lệnh thì chạy; lỗi → thoát 5).
6. `--dry-run` → in diff tên file + version mới, dừng (không commit/push/cài).
7. `git commit -m "izi-staff <ver>: tuyển <vai> (REQ-nnn, G7-xxx)"` (sửa: `sửa <vai>`) kèm dòng `Co-Authored-By` như các commit khác; `git push -u origin hr/REQ-nnn`; `gh pr create --base main --head hr/REQ-nnn --title "<dòng commit>" --body "<tóm tắt REQ + link file>"`; `gh pr merge --squash --delete-branch <số PR>`. Biến `IZI_GH` thay `gh` (test). Lỗi ở bước nào → in `LỖI GIT: <bước>`, thoát 4 (REQ giữ `duyệt`).
8. Cập nhật máy: `"$CLAUDE_BIN" plugin marketplace update izi-company`; `"$CLAUDE_BIN" plugin list` có `izi-staff` → `plugin update izi-staff@izi-company`, không → `plugin install izi-staff@izi-company`. Lỗi → `LỖI CÀI: …`, thoát 6 (code đã trên main; chạy lại `hire` sẽ bỏ qua bước 3–7 khi `ROSTER.md` trên `origin/main` đã có đúng vai + version).
9. Thành công: `staff add` (tuyển mới; sửa thì không thêm dòng, chỉ ghi chú), REQ `Trạng thái: đã tuyển NV-xxx` + dòng Lịch sử. In dòng cuối: `ĐÃ TUYỂN: NV-003 content-editor · izi-staff 0.1.1 · PR #12` (sửa: `ĐÃ SỬA: …`).

### 7.4 `status`, `digest`, `init`, `preflight`
- `status`: sau `brand_brief`, khối `== NHÂN SỰ company/STAFF.md` khi có STAFF.md hoặc `company/hr/`:
  `    3 người: 1 thử việc · 2 chính thức` + mỗi NV đang làm một dòng (`staff list`), + `    REQ mở: REQ-004 content-editor chờ G7 (G7-003)` cho mỗi REQ chưa kết thúc. Dòng `ĐỀ XUẤT` của `staff result` không lưu; CEO thấy ở log việc `company.hr`.
- `app_brief` (cả `status` và `digest`): mỗi file `handoff/STAFF-*.md` của app in `    <vai>: <Trạng thái> · <Kết quả>`; có `## Cần CEO quyết` với `Lý do:` → `    <vai> QUYẾT: <Lý do>` (in cả khi `--stable`, như `infra QUYẾT`).
- `init`: tạo `company/hr/` và `company/STAFF.md` (đầu bảng rỗng) nếu chưa có; thêm khoá CONFIG §4.6 khi CONFIG đã có mà thiếu khoá (không đụng giá trị đã có).
- `preflight`: kiểm cả `izi-staff`; thiếu → in `thiếu plugin izi-staff: /plugin install izi-staff@izi-company` (không chặn).
- Mục dùng của `usage`/help: thêm `hire`, `staff`.

### 7.5 Test (`scripts/tests/company.test.sh`)
- `staff add/list/kinds/set/result` (cả chuyển chính thức và ĐỀ XUẤT), vai sai bị từ chối, vai trùng loại gốc bị từ chối.
- `run x.content-editor` được khi STAFF có vai đang làm; bị từ chối khi `nghỉ`; `run company.hr` được.
- `hire`: REQ chưa duyệt → 3; bản nháp có `Agent` trong tools → 5; trọn vòng với repo bare cục bộ (`git init --bare` + clone có sẵn `plugins/izi-staff` và `marketplace.json`), `IZI_GH` giả in URL PR, `claude` giả (đã có trong test) nhận `plugin validate|marketplace update|list|install|update` → kết quả: nhánh `hr/REQ-nnn` có trên remote, version tăng ở cả hai file, STAFF.md có NV mới, REQ `đã tuyển`; `--dry-run` không commit.
- `status` có khối NHÂN SỰ và dòng `<vai> QUYẾT:` từ `handoff/STAFF-<vai>.md`.
- Toàn bộ test cũ vẫn PASS.

## 8. CEO (`skills/company/SKILL.md`, `skills/company-playbook/PIPELINE.md`)

### 8.1 "Luôn cần anh"
- Dòng "Chuyên gia người thật (biên tập viên ngôn ngữ, luật sư)…" đổi thành: **"Người thật phải đứng tên hoặc chịu trách nhiệm pháp lý (người kiểm khi app hứa 'có người kiểm', luật sư ký, kế toán ký) — phần việc agent làm được thì HR tuyển agent làm trước, mục TAY chỉ còn phần người phải làm, ghi ước lượng giờ | TAY"**.
- Thêm dòng **"Tuyển agent mới (nhân viên izi-staff) | G7"**.

### 8.2 Cổng
Bảng "Cổng duyệt" thêm G7: câu hỏi "Tuyển agent mới?"; CEO đưa anh xem: nhu cầu, đã soát, JD 2 dòng, kết quả phỏng vấn, chi phí, rủi ro (mẫu §4.5); tự quyết khi tắt: **không tắt được**. "Anh để lâu không trả lời": G7 không bao giờ tự chọn.

### 8.3 Mục mới trong PIPELINE: "Thiếu người làm (HR)"
- Dấu hiệu: TAY/`vướng TAY`/câu hỏi trong log mà lý do là thiếu năng lực/công sức chứ không phải danh sách "Luôn cần anh"; hoặc lý do dạng "cần người viết/dịch/biên tập/soát/nhập liệu/nghiên cứu…"; hoặc việc người thật có phần agent làm trước được (dòng sửa ở §8.1).
- Thứ tự: (1) STAFF.md có vai làm được → `run <app>.<vai> apps/<slug> "/izi-staff:<vai> …"`; (2) REQ đang mở cùng nhu cầu → chờ; (3) `$SH run company.hr . "/izi-company:hr need \"<nhu cầu một câu>\" --app <slug> --from <mã INBOX/việc>"`. Trong lúc chờ: dự phòng như cũ (mục H vẫn có `Trong lúc chờ:` nếu đã mở).
- Kết quả `company.hr` (dòng `HR:` trong log, hoặc `REQ … Kết luận:`): `ĐỀ XUẤT TUYỂN` → mục **G7** theo mẫu §4.5 + `notify`; `DÙNG <agent>` → giao agent đó qua lệnh team tương ứng (hoặc ghi CHANGE cho team) ; `KHÔNG TUYỂN ĐƯỢC` → TAY như cũ (một dòng trong mục H của app).
- Anh trả lời G7 (Bước 2): `a` → REQ `Trạng thái: duyệt` + Lịch sử, `run company.hr . "/izi-company:hr onboard REQ-nnn"`; `b "<ghi chú>"` → như a, kèm ghi chú vào lệnh; `c` → REQ `không tuyển`. Ghi DECISIONS (`Ai` = anh, `Mã` = G7-nnn).
- Sau `ĐÃ TUYỂN`: lượt kế giao việc thử việc theo REQ; việc nhân viên thoát → `run company.hr . "/izi-company:hr review NV-nnn <việc>"` (thử việc luôn chấm; chính thức chỉ khi handoff `vướng` hoặc CEO nghi chất lượng). `ĐỀ XUẤT: … cho nghỉ` → CEO quyết (D-n): `staff set NV-nnn nghỉ` hoặc để HR `revise`.
- Việc nhân viên `vướng QUYẾT` (`status` in `<vai> QUYẾT:`) → CEO trả lời như QUYẾT (ghi CLAUDE.md app, restart việc); `vướng TAY` → mục H của app.
- Bảng "Lệnh mở team con" thêm dòng `company.hr` và `<app>.<vai>`.
- Báo cáo ngày: dòng Nhân sự (§4.7).

### 8.4 `skills/company/SKILL.md`
Bước 2 thêm G7; Bước 3 thêm gạch đầu dòng "Thiếu người làm" (trước dòng TAY) và "việc nhân viên vướng"; Bước 5 thêm dòng Nhân sự; mục "Vai của công ty" (PIPELINE) thêm HR; câu mở đầu skill: CEO không tự viết agent, không sửa plugin.

## 9. Trụ sở (`hq.py`, `hq.html`)
- `INBOX_ID_RE` thêm `G7`. Thẻ G7: nhãn "Tuyển nhân sự", nút chọn a/b/c như G5, ô ghi chú cho b; link "Chi tiết" mở `company/hr/REQ-nnn.md` qua `/api/file`.
- `COMPANY_ROLES` thêm `hr: "Nhân sự"`; vai nhân viên đọc từ `company/STAFF.md` (vai → Tên) mỗi lần dựng state: `team_of(kind)` trả `("izi-staff", kind)`; nhãn việc dùng Tên.
- `/api/state` thêm `staff`: `{"members": [{"id","role","name","plugin","hired","req","status","jobs","pass","fail","note"}], "reqs": [{"id","title","status","app","g7","conclusion"}]}` (REQ chưa kết thúc + 5 REQ kết thúc gần nhất).
- `/api/file` cho phép `company/STAFF.md`, `company/hr/**` (`.md`, `.json`, `.csv`, `.txt`), vẫn chặn ngoài workspace.
- Trang: khối "Nhân sự" (danh sách NV với trạng thái màu: thử việc vàng, chính thức xanh, nghỉ xám; số việc, đạt/trượt; REQ đang mở với trạng thái và nút mở G7 tương ứng). Chạy được khi không có STAFF.md (khối ẩn hoặc "chưa có nhân viên").
- Test: `hq.test.py` (G7 trong inbox, staff trong state, `/api/file` cho REQ, việc `x.content-editor` thuộc team izi-staff), fixture workspace thêm STAFF.md + một REQ + mục G7.

## 10. Hàng rào
- G7 không tắt, không tự chọn; `HR_TỐI_ĐA_TUẦN`.
- HR không tuyển cho "Luôn cần anh" (trừ phần agent làm trước được, §8.1).
- Bản nháp kiểm cả bởi HR và `hire` (§6.3); không `Agent`, không push, không sửa file điều phối.
- `hire` dùng repo riêng `~/.izi-company/<ws>/staff-repo`, nhánh `hr/REQ-nnn`, PR + squash merge; không đụng bản làm việc của anh.
- `secret-guard` của izi-company vẫn áp cho mọi phiên (hook toàn cục).
- Trung thực (§1.6): bản nháp phải có câu này trong mục "Không làm".

## 11. Triển khai cho N3 (geomsu-jlpt) — làm ngay sau khi lên main

Anh đã duyệt trực tiếp trong phiên 2026-12-05 (thay cho G7): tuyển `content-editor`; N3 theo phương án **AI viết + người soát**: trên thẻ, `author_code` = `AI`, người kiểm = mã người thật; câu "한국어 뜻과 예문은 편집자가 직접 작성했습니다 (사전 번역 아님)" đổi thành **"AI 초안을 편집자가 검수·수정했습니다 (사전 번역 아님)"** ở app và listing.

1. Máy: `claude plugin marketplace update izi-company`, `claude plugin update izi-company@izi-company`, `claude plugin install izi-staff@izi-company`.
2. company1: `company.sh init` bản mới (chép script, tạo `hr/`, `STAFF.md`, khoá CONFIG); `company.sh staff add content-editor "Biên tập nội dung" trực tiếp "N3 geomsu-jlpt — anh duyệt trực tiếp 2026-12-05"`.
3. company1 `DECISIONS.md`: một dòng `Ai` = anh: tuyển content-editor; H-014 mục 2 → AI viết + người soát, câu mới.
4. `company/ORDERS.md` lời dặn cho lượt sau (CEO làm trong lượt kế): ghi quyết định vào `apps/geomsu-jlpt/CLAUDE.md` mục Quyết định của CEO (author_code `AI`, câu mới); `handoff/CHANGE-<ngày>.md` cho team đổi copy app + listing KR; giao `geomsu-jlpt.content-editor` thử 20 mục → HR review → đủ ≥300 mục; mục H-014 mục 2 sửa thành "người Hàn soát lô AI qua `content-work/B*/REVIEW.md` (≈2–3 giờ/300 mục); thuê ngoài → G5".

## 12. Kiểm cuối
- Mọi test: `company.test.sh`, `hq.test.py`, `hq_remote.test.py`, `hq_tunnel.test.py`, `boss-msg.test.sh` PASS.
- `claude plugin validate` cho `plugins/izi-company` và `plugins/izi-staff` (và repo marketplace) PASS.
- Soát chéo tên (§2) giữa SKILL/PIPELINE/FORMATS/script/hq/izi-staff.
- Sau khi lên main và cài: `claude plugin list` có izi-staff 0.1.0; company1 `company.sh status` có khối NHÂN SỰ; `hq.py --dump-state` có `staff`.

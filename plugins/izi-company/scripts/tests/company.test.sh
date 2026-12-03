#!/usr/bin/env bash
# Kiểm thử company.sh và secret-guard.sh bằng một workspace giả và một `claude` giả. Chạy: bash scripts/tests/company.test.sh
HERE=$(cd "$(dirname "$0")/.." && pwd); SH="$HERE/company.sh"; GUARD="$HERE/secret-guard.sh"
T=$(mktemp -d)
# dọn: Trụ sở giả và tiến trình chiếm cổng còn chạy nền (nếu test dừng giữa chừng)
cleanup() {
  local p
  for p in $(cat "$T/ws/company/.jobs/hq.pid" 2>/dev/null) ${OCC:-}; do kill "$p" 2>/dev/null; done
  rm -rf "$T"
}
trap cleanup EXIT
PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); }
no() { FAIL=$((FAIL+1)); printf 'FAIL: %s\n' "$1"; }
has() { case "$2" in *"$3"*) ok ;; *) no "$1 — thiếu '$3' trong: $(printf '%s' "$2" | head -5)" ;; esac; }
hasnt() { case "$2" in *"$3"*) no "$1 — không được có '$3'" ;; *) ok ;; esac; }

mkdir -p "$T/home" "$T/bin" "$T/ws"; export HOME="$T/home"
printf '#!/bin/bash\necho "Permission allow rule (x): y"\necho "fake: $* cwd=$PWD co=$IZI_COMPANY key=${POST_FOR_ME_API_KEY:+set}"\necho "env: j=${IZI_J:-} n=${IZI_NAME:-} s=${IZI_SID:-}"\nsleep "${FAKE_SLEEP:-0}"\nexit "${FAKE_EXIT:-0}"\n' > "$T/bin/claude"; chmod +x "$T/bin/claude"
export CLAUDE_BIN="$T/bin/claude"
cd "$T/ws" || exit 1

out=$(bash "$SH" status 2>&1); has "chưa setup thì báo lỗi" "$out" "company-setup"
out=$(bash "$SH" init); has "init in đường dẫn bí mật" "$out" "secrets.env"
SEC="$HOME/.izi-company/ws/secrets.env"
[ -f "$SEC" ] && ok || no "init tạo file bí mật"
perm=$(stat -f '%Lp' "$SEC" 2>/dev/null || stat -c '%a' "$SEC"); [ "$perm" = 600 ] && ok || no "file bí mật quyền 600 (đang $perm)"
[ -x company/bin/company.sh ] && ok || no "init chép script vào company/bin"
grep -q '^/apps/' .gitignore && ok || no "gitignore có /apps/"
printf 'MAX_BUILDS: 1\nCHILD_FLAGS: --flag-x  (chú thích)\nGIỜ_BÁO_CÁO: 00\n' > company/CONFIG.md
echo 'POST_FOR_ME_API_KEY=abc123456789' >> "$SEC"

mkdir -p lab/scout apps/demo/qa apps/demo/mkt
printf 'STATUS: NEED_HUMAN\nBƯỚC: 5 chờ duyệt\nLý do: chọn ý tưởng\nCần làm: trả lời IDEA-xxx\n\n## Nhật ký\n- x\n' > lab/scout/STATE.md
printf '| ID | Tên | Track | Ngách | Điểm | Verdict | Trạng thái | Vòng |\n|---|---|---|---|---|---|---|---|\n| IDEA-007 | A | sub | n | 78 | KEEP | validated | W49 |\n| IDEA-008 | B | sub | n | 50 | KILL | killed | W49 |\n' > lab/scout/IDEAS.md
printf 'STATUS: RUNNING\nVòng: 2\nBước: 4\n\n## Nhật ký\n- a\n' > apps/demo/qa/STATE.md
printf '| ID | Pri | Type | Comp | Status | Title | Assignee |\n|---|---|---|---|---|---|---|\n| BUG-001 | high | bug | web | done | t | dev |\n| BUG-002 | urgent | bug | mobile | open | t | - |\n| BUG-003 | medium | ux | web | reopened | t | - |\n' > apps/demo/qa/BUGS.md
printf '| ID | Pri | Wave | Comp | Status | Title | Depends | Assignee |\n|---|---|---|---|---|---|---|---|\n| FEAT-000 | must | B0 | all | merged | n | - | dev |\n| FEAT-001 | must | B1 | m | in_progress | n | - | dev |\n| FEAT-002 | must | B1 | m | todo | n | - | - |\n' > apps/demo/qa/FEATURES.md
printf 'STATUS: WAITING\nGIAI ĐOẠN: pre\nTUẦN: 2\n\n## Việc người thật\n- đăng C-004\n\n## Nhật ký\n' > apps/demo/mkt/STATE.md
printf '| FB-001 | a |\n| FB-002 | b |\n' > apps/demo/mkt/PRODUCT_FEEDBACK.md
printf '| FB | Ngày |\n| FB-001 | x |\n' > apps/demo/qa/FEEDBACK_INTAKE.md
echo '| demo | IDEA-007 | build | pre | apps/demo | - | chờ | 2026-12-01 |' >> company/PORTFOLIO.md

out=$(bash "$SH" status)
has "status: lab NEED_HUMAN" "$out" "scout: STATUS NEED_HUMAN"
has "status: lý do" "$out" "Lý do: chọn ý tưởng"
has "status: đếm ý tưởng" "$out" "1 validated"
has "status: app" "$out" "== APP demo (IDEA-007 · giai đoạn build · marketing pre) apps/demo"
has "status: tính năng" "$out" "1 merged / 1 đang làm / 1 chờ"
has "status: bug" "$out" "1 urgent · 0 high · 1 medium · 0 low · đã xong 1"
has "status: marketing" "$out" "marketing: STATUS WAITING · GIAI ĐOẠN pre · TUẦN 2"
has "status: phản hồi" "$out" "2 dòng, 1 chưa chuyển"
hasnt "status không lộ bí mật" "$out" "abc123456789"

# nhiều lab (mỗi track một thư mục) đều hiện trong status
mkdir -p lab-ads/scout
printf 'STATUS: RUNNING\nBƯỚC: 1 quét\n\n## Nhật ký\n' > lab-ads/scout/STATE.md
out=$(bash "$SH" status); has "status: lab thứ hai" "$out" "== LAB (izi-scout) lab-ads/"
has "status: thẻ điểm cao nhất" "$out" "IDEA-007 A · 78 đ · KEEP"
# ảnh chụp để so thay đổi: team con đổi bước/số đếm thì KHÔNG đổi, đổi STATUS thì đổi
s1=$(bash "$SH" status --stable)
printf 'STATUS: RUNNING\nBƯỚC: 3 chấm\n\n## Nhật ký\n' > lab-ads/scout/STATE.md
echo '| IDEA-009 | C | sub | n | 40 | KILL | killed | W49 |' >> lab/scout/IDEAS.md
echo '| BUG-004 | low | bug | web | open | t | - |' >> apps/demo/qa/BUGS.md
s2=$(bash "$SH" status --stable); [ "$s1" = "$s2" ] && ok || no "stable: đổi bước/số đếm không được làm đổi ảnh chụp"
printf 'STATUS: DONE\nBƯỚC: 7\n\n## Nhật ký\n' > lab-ads/scout/STATE.md
s3=$(bash "$SH" status --stable); [ "$s1" != "$s3" ] && ok || no "stable: đổi STATUS phải làm đổi ảnh chụp"
rm -rf lab-ads

out=$(bash "$SH" run bad apps/demo x 2>&1); has "run: tên sai" "$out" "tên việc sai"
out=$(bash "$SH" run demo.build nope x 2>&1); has "run: thư mục sai" "$out" "không có thư mục"
out=$(FAKE_SLEEP=2 bash "$SH" run demo.build apps/demo "/izi-team:team-build auto"); has "run: mở việc" "$out" "ĐÃ MỞ: demo.build"
out=$(bash "$SH" run demo.build apps/demo x); rc=$?; [ $rc = 3 ] && ok || no "run trùng trả 3 (đang $rc)"
out=$(bash "$SH" run other.qa apps/demo x); rc=$?; [ $rc = 4 ] && ok || no "việc nặng thứ hai trả 4 (đang $rc)"
out=$(bash "$SH" run demo.mkttick apps/demo "/izi-marketing:mkt tick"); has "việc nhẹ không bị giới hạn" "$out" "ĐÃ MỞ"
mkdir -p apps/demo/qa/.agents; printf 'agent_type=izi-team:dev\nsession_id=s\nstarted=%s\n' "$(($(date +%s)-120))" > apps/demo/qa/.agents/a1
out=$(bash "$SH" live)
has "live: việc đang chạy" "$out" "demo.build · đã chạy"
has "live: agent đang làm" "$out" "👤 dev · 2m"
has "live: trạng thái team con" "$out" "STATUS RUNNING · Bước 4 · Vòng 2"
has "live: mục chờ anh" "$out" "(không có gì)"
rm -rf apps/demo/qa/.agents
out=$(bash "$SH" ps); has "ps: đang chạy" "$out" "demo.build RUNNING"
sleep 3
out=$(bash "$SH" ps); has "ps: đã thoát" "$out" "demo.build EXITED(0)"
log=$(cat company/runs/*/demo.build-*.log)
has "con chạy đúng thư mục" "$log" "cwd=$T/ws/apps/demo"
has "con nhận cờ, bỏ chú thích" "$log" "/izi-team:team-build auto --flag-x cwd"
has "con nhận IZI_COMPANY" "$log" "co=1"
has "con nhận bí mật qua môi trường" "$log" "key=set"
# CHILD_MODEL "(trống)" là chú thích, không phải tên model; có giá trị thì truyền --model
printf 'CHILD_MODEL: (trống)               (trống = theo cài đặt của máy)\n' >> company/CONFIG.md
bash "$SH" run demo.setup apps/demo "x" >/dev/null; sleep 1
log=$(cat company/runs/*/demo.setup-*.log); hasnt "model (trống) không thành --model" "$log" "--model"
hasnt "log đã lọc cảnh báo quyền" "$log" "Permission allow rule"
sed -i.bak 's/^CHILD_MODEL:.*/CHILD_MODEL: opus  (chú thích)/' company/CONFIG.md
rm -f company/runs/*/demo.setup-*.log; bash "$SH" run demo.setup apps/demo "x" >/dev/null; sleep 1
has "model có giá trị thì truyền" "$(cat company/runs/*/demo.setup-*.log)" "--model opus cwd"
sed -i.bak '/^CHILD_MODEL:/d' company/CONFIG.md
# có profile Chrome riêng đã ghép → phiên con được bật --chrome
out=$(bash "$SH" chrome 2>&1); has "chrome: chưa cấu hình thì báo" "$out" "CHROME_PROFILE_DIR"
printf 'CHROME_PROFILE_DIR: izi-test\nCHROME_DEVICE_ID: dev-123  (chú thích)\n' >> company/CONFIG.md
rm -f company/runs/*/demo.setup-*.log; bash "$SH" run demo.setup apps/demo "x" >/dev/null; sleep 1
has "có trình duyệt riêng thì bật --chrome" "$(cat company/runs/*/demo.setup-*.log)" "--flag-x --chrome cwd"
has "live: dòng trình duyệt" "$(bash "$SH" live)" 'trình duyệt: profile "izi-test"'
sed -i.bak '/^CHROME_/d' company/CONFIG.md
FAKE_EXIT=7 bash "$SH" run demo.spec apps/demo "x" >/dev/null; sleep 1
out=$(bash "$SH" ps); has "mã thoát của claude được ghi đúng" "$out" "demo.spec EXITED(7)"
bash "$SH" reap; [ $? = 0 ] && ok || no "reap trả 0"

out=$(bash "$SH" digest demo); has "digest: việc người thật" "$out" "đăng C-004"
out=$(bash "$SH" digest nope 2>&1); has "digest: app lạ" "$out" "không có app"

out=$(bash "$SH" tick); has "tick: PAUSED thì bỏ qua" "$out" "PAUSED"
sed -i.bak 's/^STATUS: PAUSED/STATUS: RUNNING/' company/STATE.md
out=$(bash "$SH" tick); has "tick: có thay đổi thì gọi Claude" "$out" "gọi /company tick"
has "tick: đúng lệnh" "$(cat company/runs/*/tick-*.log)" "/izi-company:company tick --flag-x"
[ -d company/.jobs/.tick.lock ] && no "tick phải gỡ khoá" || ok
# lượt Claude hỏng thì không ghi dấu, lượt sau gọi lại
rm -f company/.jobs/.last-fp company/.jobs/.last-llm company/.jobs/.last-day
out=$(FAKE_EXIT=1 bash "$SH" tick); has "tick: claude lỗi thì báo" "$out" "LỖI"
[ -f company/.jobs/.last-fp ] && no "tick lỗi không được ghi dấu" || ok
out=$(bash "$SH" tick); has "tick: lượt sau gọi lại" "$out" "gọi /company tick"
touch "company/reports/$(date +%Y-%m-%d).md"
out=$(bash "$SH" tick); has "tick: không đổi thì không gọi Claude" "$out" "không gọi Claude"
sed -i.bak 's/^STATUS: RUNNING/STATUS: DONE/' apps/demo/qa/STATE.md
out=$(bash "$SH" tick); has "tick: team con đổi trạng thái thì gọi lại" "$out" "trạng thái đổi"
echo '### H-001 [MỞ] x' >> company/INBOX.md
out=$(bash "$SH" tick); has "tick: INBOX đổi thì gọi lại" "$out" "trạng thái đổi"

# --- tự chọn mục H anh để lâu ---
bash "$SH" tick >/dev/null
out=$(bash "$SH" tick); has "tự chọn: chưa bật thì không gọi" "$out" "không gọi Claude"
printf 'TỰ_CHỌN_SAU: 4   (giờ)\nTỰ_CHỌN_MỖI_NGÀY: 1\n' >> company/CONFIG.md
printf '\n### H-002 [MỞ] y\n→ Trả lời: a\n\n### G1-003 [MỞ] z\n' >> company/INBOX.md
bash "$SH" status >/dev/null
has "tự chọn: ghi lúc thấy mục H" "$(cat "company/.jobs/.inbox-seen")" "H-001 "
hasnt "tự chọn: mục đã có trả lời thì không tính" "$(cat "company/.jobs/.inbox-seen")" "H-002"
hasnt "tự chọn: cổng G không tính" "$(cat "company/.jobs/.inbox-seen")" "G1-003"
bash "$SH" tick >/dev/null
out=$(bash "$SH" tick); has "tự chọn: chưa quá hạn thì không gọi" "$out" "không gọi Claude"
old=$(( $(date +%s) - 5*3600 )); sed -i.bak "s/^H-001 .*/H-001 $old/" "company/.jobs/.inbox-seen"
has "tự chọn: status in dòng TỰ CHỌN" "$(bash "$SH" status)" "== TỰ CHỌN: anh chưa trả lời quá 4h"
out=$(bash "$SH" tick); has "tự chọn: quá hạn thì gọi Claude" "$out" "anh chưa trả lời quá 4h: H-001"
out=$(bash "$SH" tick); has "tự chọn: mỗi mục chỉ xét một lần" "$out" "không gọi Claude"
echo '### H-004 [MỞ] w' >> company/INBOX.md; bash "$SH" status >/dev/null
sed -i.bak "s/^H-004 .*/H-004 $old/" "company/.jobs/.inbox-seen"; bash "$SH" tick >/dev/null
out=$(bash "$SH" tick); has "tự chọn: hết lượt trong ngày thì thôi" "$out" "không gọi Claude"
hasnt "tự chọn: hết lượt thì status không in" "$(bash "$SH" status)" "TỰ CHỌN"
sed -i.bak '/^TỰ_CHỌN_/d' company/CONFIG.md

out=$(bash "$SH" secret-keys); has "secret-keys chỉ in tên" "$out" "POST_FOR_ME_API_KEY"; hasnt "secret-keys không in giá trị" "$out" "abc123456789"
out=$(bash "$SH" secret-has POST_FOR_ME_API_KEY); has "secret-has có" "$out" "yes"
out=$(bash "$SH" secret-has LARK_WEBHOOK_URL); has "secret-has trống" "$out" "no"
out=$(IZI_COMPANY_DESKTOP_NOTIFY=0 bash "$SH" notify "x"); has "notify không có webhook thì bỏ qua" "$out" "bỏ qua"
out=$(bash "$SH" preflight); has "preflight: thiếu khoá" "$out" "✗ LARK_WEBHOOK_URL"; has "preflight: có khoá" "$out" "✓ POST_FOR_ME_API_KEY"; hasnt "preflight không lộ" "$out" "abc123456789"

g() { printf '%s' "$1" | bash "$GUARD"; }
has "guard: chặn Read file bí mật" "$(g '{"tool_name":"Read","tool_input":{"file_path":"/Users/a/.izi-company/ws/secrets.env"}}')" '"deny"'
has "guard: chặn cat file bí mật" "$(g '{"tool_name":"Bash","tool_input":{"command":"cat ~/.izi-company/ws/secrets.env"}}')" '"deny"'
[ -z "$(g '{"tool_name":"Bash","tool_input":{"command":"open -t ~/.izi-company/ws/secrets.env"}}')" ] && ok || no "guard: cho mở editor"
[ -z "$(g '{"tool_name":"Bash","tool_input":{"command":"bash company/bin/company.sh secret-has X"}}')" ] && ok || no "guard: cho company.sh"
has "guard: chặn ghi mật khẩu vào company/" "$(g '{"tool_name":"Write","tool_input":{"file_path":"/w/company/SETUP.md","content":"COMPANY_GMAIL_PASSWORD=hunter2hunter2"}}')" '"deny"'
[ -z "$(g '{"tool_name":"Write","tool_input":{"file_path":"/w/company/SETUP.md","content":"thiếu POST_FOR_ME_API_KEY → không tự đăng"}}')" ] && ok || no "guard: cho ghi tên biến"
[ -z "$(g '{"tool_name":"Write","tool_input":{"file_path":"/w/apps/x/.env","content":"FIREBASE_API_KEY=AIzaSyA1234567890"}}')" ] && ok || no "guard: không đụng .env của app"
has "guard: chặn git add secrets" "$(g '{"tool_name":"Bash","tool_input":{"command":"git add .env"}}')" '"deny"'

# ================= Trụ sở (HQ): lệnh mới của company.sh =================
JJ=company/.jobs
jf() { grep -m1 "^$2=" "$JJ/$1.job" | cut -d= -f2-; }
# chờ_tới <giây> <lệnh…> — thử lại tới khi lệnh đúng (cho việc chạy nền)
wait_for() { local n=$(( $1 * 5 )); shift; while [ $n -gt 0 ]; do "$@" && return 0; sleep 0.2; n=$((n-1)); done; return 1; }
not_alive() { ! kill -0 "$(jf "$1" pid)" 2>/dev/null; }
has "init tạo ORDERS.md" "$(cat company/ORDERS.md)" "Điều phối đọc mục [MỞ] mỗi lượt."

# --- run: mã phiên ---
rm -f company/runs/*/demo.review-*.log
out=$(bash "$SH" run demo.review apps/demo "/izi-scout:scout-review IDEA-007"); has "run có sid: mở việc" "$out" "ĐÃ MỞ: demo.review"
wait_for 5 not_alive demo.review
sid=$(jf demo.review sid)
printf '%s' "$sid" | grep -qE '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' && ok || no "run: sid phải là uuid chữ thường (đang '$sid')"
log=$(cat company/runs/*/demo.review-*.log)
has "run: claude nhận --session-id" "$log" "--session-id $sid --append-system-prompt "
has "run: báo trước kênh nhắn của anh" "$log" "LỜI NHẮN CỦA CHỦ CÔNG TY"
has "run: prompt sau -p" "$log" " -p /izi-scout:scout-review IDEA-007"
has "run: export IZI_J IZI_NAME IZI_SID tới claude" "$log" "env: j=$T/ws/company/.jobs n=demo.review s=$sid"
grep -q '^resumed=' "$JJ/demo.review.job" && no "run thường không có resumed=" || ok
# --resume: dùng phiên cũ, giữ lịch sử nhắn
echo '{"id":"M-1-0001","ts":1,"mode":"inject","text":"cũ"}' > "$JJ/demo.review.msgs"
rm -f company/runs/*/demo.review-*.log
out=$(bash "$SH" run --resume abc demo.review apps/demo "làm tiếp"); has "run --resume: mở việc" "$out" "ĐÃ MỞ: demo.review"
wait_for 5 not_alive demo.review
has "run --resume: truyền --resume" "$(cat company/runs/*/demo.review-*.log)" "--resume abc --append-system-prompt "
has "run --resume: prompt" "$(cat company/runs/*/demo.review-*.log)" " -p làm tiếp"
hasnt "run --resume: không có --session-id" "$(cat company/runs/*/demo.review-*.log)" "--session-id"
[ "$(jf demo.review sid)" = abc ] && ok || no "run --resume: .job có sid=abc"
[ "$(jf demo.review resumed)" = 1 ] && ok || no "run --resume: .job có resumed=1"
[ -f "$JJ/demo.review.msgs" ] && ok || no "run --resume: giữ nguyên .msgs"
out=$(bash "$SH" run --resume 'a b' demo.review apps/demo x 2>&1); has "run --resume: mã phiên sai" "$out" "mã phiên sai"
# run thường: cất .msgs của lần trước thành .msgs.<start cũ>
st=$(jf demo.review start)
bash "$SH" run demo.review apps/demo "/izi-scout:scout-review IDEA-007" >/dev/null; wait_for 5 not_alive demo.review
[ ! -f "$JJ/demo.review.msgs" ] && [ -f "$JJ/demo.review.msgs.$st" ] && ok || no "run thường: đổi tên .msgs cũ thành .msgs.$st"

# --- file mới trong .jobs không làm ps/fingerprint đổi ---
s1=$(bash "$SH" status --stable); p1=$(bash "$SH" ps)
echo 1 > "$JJ/demo.review.msgs"; echo 1 > "$JJ/demo.review.msgs.done"; echo 1 > "$JJ/hq.pid"; echo 1 > "$JJ/hq.port"
printf 'pid=1\nsid=x\n' > "$JJ/.tick-last"; echo 1 > "$JJ/.tick-seen"; echo 30 > "$JJ/.cron-interval"
[ "$s1" = "$(bash "$SH" status --stable)" ] && ok || no "file .msgs/hq.*/.tick-* không được làm đổi ảnh chụp"
[ "$p1" = "$(bash "$SH" ps)" ] && ok || no "ps chỉ liệt kê *.job"
rm -f "$JJ/demo.review.msgs" "$JJ/demo.review.msgs.done" "$JJ/hq.pid" "$JJ/hq.port" "$JJ/.tick-last" "$JJ/.tick-seen" "$JJ/.cron-interval"

# --- tick: .tick-seen, .tick-last, --force ---
bash "$SH" tick >/dev/null
out=$(bash "$SH" tick); has "tick: lượt hai không đổi" "$out" "không gọi Claude"
[ -s "$JJ/.tick-seen" ] && ok || no "tick: ghi .tick-seen kể cả khi không có gì đổi"
cp "$JJ/.tick-last" "$T/tick-last.before" 2>/dev/null
out=$(bash "$SH" tick --force); has "tick --force: gọi Claude dù không đổi" "$out" "gọi /company tick (anh bấm chạy ngay)"
tl=$(cat "$JJ/.tick-last")
tsid=$(grep '^sid=' "$JJ/.tick-last" | cut -d= -f2)
printf '%s' "$tsid" | grep -qE '^[0-9a-f-]{36}$' && ok || no "tick: .tick-last có sid uuid ($tsid)"
has "tick: .tick-last có pid" "$tl" "pid="
has "tick: .tick-last có reason" "$tl" "reason=anh bấm chạy ngay"
has "tick: .tick-last có end" "$tl" "end="
has "tick: .tick-last có rc" "$tl" "rc=0"
tlog=$(grep '^log=' "$JJ/.tick-last" | cut -d= -f2)
case "$tlog" in company/runs/*/tick-*.log) ok ;; *) no "tick: log= tương đối với gốc ($tlog)" ;; esac
has "tick: claude nhận --session-id" "$(cat "$tlog")" "--session-id $tsid -p /izi-company:company tick --flag-x"
out=$(FAKE_EXIT=3 bash "$SH" tick --force); has "tick --force lỗi vẫn báo" "$out" "LỖI"
grep -q '^rc=3$' "$JJ/.tick-last" && ok || no "tick: .tick-last ghi rc khác 0"

# --- kick ---
sed -i.bak 's/^STATUS: RUNNING/STATUS: PAUSED/' company/STATE.md
out=$(bash "$SH" kick); rc=$?; [ $rc = 5 ] && ok || no "kick khi PAUSED trả 5 (đang $rc)"; has "kick: PAUSED" "$out" "CÔNG TY ĐANG TẠM DỪNG"
sed -i.bak 's/^STATUS: PAUSED/STATUS: RUNNING/' company/STATE.md
mkdir "$JJ/.tick.lock"; date +%s > "$JJ/.tick.lock/at"
out=$(bash "$SH" kick); rc=$?; [ $rc = 3 ] && ok || no "kick khi có lượt trả 3 (đang $rc)"; has "kick: đang có lượt" "$out" "ĐANG CÓ LƯỢT"
rm -rf "$JJ/.tick.lock"
old_tsid=$(grep '^sid=' "$JJ/.tick-last" | cut -d= -f2)
out=$(bash "$SH" kick); rc=$?; [ $rc = 0 ] && ok || no "kick trả 0 (đang $rc)"; has "kick: gọi lượt" "$out" "ĐÃ GỌI LƯỢT ĐIỀU PHỐI"
kick_done() { [ "$(grep '^sid=' "$JJ/.tick-last" | cut -d= -f2)" != "$old_tsid" ] && grep -q '^rc=0$' "$JJ/.tick-last" && [ ! -d "$JJ/.tick.lock" ]; }
wait_for 10 kick_done && ok || no "kick: lượt nền chạy xong (tick --force)"
has "kick: ghi vào cron.log" "$(cat company/runs/cron.log)" "anh bấm chạy ngay"

# --- pause / resume ---
out=$(bash "$SH" pause); has "pause" "$out" "ĐÃ TẠM DỪNG"
[ "$(grep -m1 '^STATUS:' company/STATE.md)" = "STATUS: PAUSED" ] && ok || no "pause đổi STATUS"
has "pause: nhật ký STATE" "$(tail -1 company/STATE.md)" "anh tạm dừng công ty (Trụ sở)"
printf '%s' "$(tail -1 company/STATE.md)" | grep -qE '^- [0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2} anh ' && ok || no "pause: dòng nhật ký dạng - MM-DD HH:MM"
has "pause: DECISIONS" "$(cat company/DECISIONS.md)" "| $(date +%Y-%m-%d) | anh | - | tạm dừng công ty | qua Trụ sở |"
out=$(bash "$SH" pause); has "pause lần hai" "$out" "ĐÃ Ở TRẠNG THÁI PAUSED"
[ "$(grep -c 'tạm dừng công ty' company/DECISIONS.md)" = 1 ] && ok || no "pause lần hai không ghi trùng DECISIONS"
[ "$(grep -c 'tạm dừng công ty (Trụ sở)' company/STATE.md)" = 1 ] && ok || no "pause lần hai không ghi trùng nhật ký"
out=$(bash "$SH" tick); has "tick sau pause thì bỏ qua" "$out" "PAUSED"
out=$(bash "$SH" resume điều phối); has "resume" "$out" "ĐÃ CHẠY TIẾP"
[ "$(grep -m1 '^STATUS:' company/STATE.md)" = "STATUS: RUNNING" ] && ok || no "resume đổi STATUS"
has "resume: nhật ký (ai nhiều chữ)" "$(tail -1 company/STATE.md)" "điều phối cho công ty chạy tiếp (Trụ sở)"
has "resume: DECISIONS" "$(cat company/DECISIONS.md)" "| điều phối | - | cho công ty chạy tiếp | qua Trụ sở |"
out=$(bash "$SH" resume); has "resume lần hai" "$out" "ĐÃ Ở TRẠNG THÁI RUNNING"

# --- answer ---
cat > company/INBOX.md <<'EOF'
# Việc chờ anh quyết

### G1-003 [MỞ] Chọn ý tưởng ads — 2026-12-02
App: (chưa có) · Team: scout
a) đi tiếp IDEA-007
b) dừng
Em khuyên: a)

### H-002 [XONG 2026-12-01: a — xong] Đăng nhập App Store — 2026-12-01
đã làm

### G4-001 [MỞ] Nộp store — 2026-12-02
Trả lời: /company approve G4-001
EOF
out=$(bash "$SH" answer G1-003 a); has "answer: in" "$out" "ĐÃ GHI: G1-003 → a"
[ "$(grep -A1 '^Em khuyên: a)' company/INBOX.md | tail -1)" = "→ Trả lời: a" ] && ok || no "answer: chèn sau dòng không rỗng cuối của khối giữa"
[ "$(grep -B1 '^### H-002' company/INBOX.md | head -1)" = "" ] && ok || no "answer: giữ dòng trống trước khối kế"
out=$(bash "$SH" answer G1-003 "$(printf 'b thôi\nnhé')"); has "answer: thay" "$out" "ĐÃ GHI: G1-003 → b thôi nhé"
[ "$(grep -c '^→ Trả lời:' company/INBOX.md)" = 1 ] && ok || no "answer lần hai thay dòng cũ, không thêm"
grep -qx '→ Trả lời: b thôi nhé' company/INBOX.md && ok || no "answer: xuống dòng thành dấu cách"
out=$(bash "$SH" answer G4-001 ok); [ "$(tail -1 company/INBOX.md)" = "→ Trả lời: ok" ] && ok || no "answer: khối cuối file"
[ "$(grep -A1 '^Trả lời: /company approve G4-001' company/INBOX.md | tail -1)" = "→ Trả lời: ok" ] && ok || no "answer: khối cuối chèn ngay sau dòng cuối"
out=$(bash "$SH" answer H-002 a); rc=$?; [ $rc = 2 ] && ok || no "answer mục XONG trả 2 (đang $rc)"; has "answer: mục xong" "$out" "mục H-002 đã xong"
out=$(bash "$SH" answer G1-999 a); rc=$?; [ $rc = 1 ] && ok || no "answer mục không có trả 1 (đang $rc)"; has "answer: không có mục" "$out" "không có mục G1-999"
out=$(bash "$SH" answer X-1 a 2>&1); rc=$?; [ $rc = 1 ] && ok || no "answer mã sai trả 1"; has "answer: mã sai" "$out" "mã sai"
out=$(bash "$SH" answer G4-001 "   " 2>&1); rc=$?; [ $rc = 1 ] && ok || no "answer rỗng trả 1"
long=$(python3 -c 'print("á"*1001)')
out=$(bash "$SH" answer G4-001 "$long" 2>&1); rc=$?; [ $rc = 1 ] && ok || no "answer dài quá 1000 ký tự trả 1"
ok900=$(python3 -c 'print("á"*900)')
bash "$SH" answer G4-001 "$ok900" >/dev/null; [ $? = 0 ] && ok || no "answer 900 ký tự tiếng Việt (nhiều byte) vẫn nhận"
ls company/.INBOX.md.tmp.* >/dev/null 2>&1 && no "answer không để lại file tạm" || ok

# --- restart ---
rm -f company/runs/*/demo.review-*.log
out=$(bash "$SH" restart demo.review); has "restart: mở lại" "$out" "ĐÃ MỞ: demo.review"
wait_for 5 not_alive demo.review
has "restart: đúng prompt" "$(cat company/runs/*/demo.review-*.log)" "-p /izi-scout:scout-review IDEA-007 --flag-x"
out=$(bash "$SH" restart nope.qa 2>&1); rc=$?; [ $rc = 1 ] && ok || no "restart việc không có trả 1 (đang $rc)"
# đang chạy + --note + có sid → dừng rồi --resume đúng phiên
FAKE_SLEEP=30 bash "$SH" run demo.review apps/demo "/izi-scout:scout-review IDEA-007" >/dev/null
rsid=$(jf demo.review sid); oldpid=$(jf demo.review pid)
rm -f company/runs/*/demo.review-*.log
out=$(bash "$SH" restart demo.review --note "thêm test cho màn chính"); rc=$?
[ $rc = 0 ] && ok || no "restart --note trả 0 (đang $rc: $out)"
has "restart --note: dừng việc đang chạy" "$out" "đã dừng demo.review"
has "restart --note: mở lại" "$out" "ĐÃ MỞ: demo.review"
kill -0 "$oldpid" 2>/dev/null && no "restart: tiến trình cũ phải chết" || ok
wait_for 5 not_alive demo.review
log=$(cat company/runs/*/demo.review-*.log)
has "restart --note: --resume đúng sid" "$log" "--resume $rsid --append-system-prompt "
has "restart --note: prompt là lời nhắn" "$log" " -p Lời nhắn của chủ công ty (gửi qua Trụ sở lúc "
has "restart --note: kèm lời nhắn" "$log" "): thêm test cho màn chính"
has "restart --note: dặn làm tiếp" "$log" "Phiên này vừa bị dừng để nhận lời nhắn."
[ "$(jf demo.review resumed)" = 1 ] && [ "$(jf demo.review sid)" = "$rsid" ] && ok || no "restart --note: .job giữ sid, resumed=1"
[ "$(grep -c '' "$JJ/demo.review.job")" -le 9 ] && ok || no "restart --note: prompt nhiều dòng ghi thành một dòng trong .job"
# mở lại không lời nhắn sau đó → việc gốc, phiên mới
rm -f company/runs/*/demo.review-*.log
bash "$SH" restart demo.review >/dev/null; wait_for 5 not_alive demo.review
log=$(cat company/runs/*/demo.review-*.log)
has "restart sau --note: chạy lại việc gốc" "$log" "-p /izi-scout:scout-review IDEA-007 --flag-x"
has "restart sau --note: phiên mới" "$log" "--session-id"
# việc bản cũ (không sid) + --note → prompt cũ + lời nhắn, không --resume
printf 'pid=999999\nstart=%s\ndir=%s\nlog=x\nprompt=/izi-team:team qa\n' "$(date +%s)" "$T/ws/apps/demo" > "$JJ/demo.qa.job"
rm -f company/runs/*/demo.qa-*.log
out=$(bash "$SH" restart demo.qa --note "ưu tiên bug urgent"); has "restart không sid: mở" "$out" "ĐÃ MỞ: demo.qa"
wait_for 5 not_alive demo.qa
log=$(cat company/runs/*/demo.qa-*.log)
has "restart không sid: prompt cũ" "$log" "-p /izi-team:team qa"
has "restart không sid: kèm lời nhắn" "$log" "ưu tiên bug urgent"
hasnt "restart không sid: không --resume" "$log" "--resume"

# --- msg ---
out=$(bash "$SH" msg demo.review inject "chào"); rc=$?; [ $rc = 2 ] && ok || no "msg inject việc không chạy trả 2 (đang $rc)"
has "msg inject: việc không chạy" "$out" "việc không chạy — dùng resume hoặc next"
[ -f "$JJ/demo.review.msgs" ] && no "msg inject hỏng không được ghi .msgs" || ok
out=$(bash "$SH" msg demo.review shout "x" 2>&1); rc=$?; [ $rc = 1 ] && ok || no "msg chế độ sai trả 1"
out=$(bash "$SH" msg demo.review next "" 2>&1); rc=$?; [ $rc = 1 ] && ok || no "msg rỗng trả 1"
out=$(bash "$SH" msg demo.review next "$(python3 -c 'print("x"*2001)')" 2>&1); rc=$?; [ $rc = 1 ] && ok || no "msg dài quá 2000 trả 1"
FAKE_SLEEP=30 bash "$SH" run demo.review apps/demo "/izi-scout:scout-review IDEA-007" >/dev/null
msid=$(jf demo.review sid)
out=$(bash "$SH" msg demo.review inject "$(printf 'dùng "màu" xanh | nhé\ndòng hai')"); has "msg inject: gửi" "$out" "ĐÃ GỬI: chờ team dùng công cụ kế tiếp"
chk=$(python3 -c '
import json,sys
L=[json.loads(l) for l in open(sys.argv[1],encoding="utf-8") if l.strip()]
m=L[-1]
print(len(L), m["mode"], m["id"][:2], type(m["ts"]).__name__, m["text"]==u"dùng \"màu\" xanh | nhé\ndòng hai")' "$JJ/demo.review.msgs" 2>&1)
[ "$chk" = "1 inject M- int True" ] && ok || no "msg inject: dòng JSON đúng ($chk)"
grep -qE '"id": ?"M-[0-9]+-[0-9]{4}"' "$JJ/demo.review.msgs" && ok || no "msg: id dạng M-<epoch>-<4 số>"
has "msg: DECISIONS" "$(cat company/DECISIONS.md)" "| anh | demo | nhắn demo.review (inject): dùng \"màu\" xanh / nhé dòng hai | qua Trụ sở |"
out=$(bash "$SH" msg demo.review resume "đổi sang màu đỏ"); rc=$?
[ $rc = 0 ] && ok || no "msg resume trả 0 (đang $rc: $out)"
has "msg resume: in dòng của restart" "$out" "ĐÃ MỞ: demo.review"
wait_for 5 not_alive demo.review
[ "$(grep -c '' "$JJ/demo.review.msgs")" = 2 ] && ok || no "msg resume: giữ lời nhắn cũ và thêm lời mới vào .msgs"
has "msg resume: ghi done" "$(cat "$JJ/demo.review.msgs.done")" '"agent": "resume"'
has "msg resume: done có sid" "$(cat "$JJ/demo.review.msgs.done")" "\"sid\": \"$msid\""
has "msg resume: chạy tiếp đúng phiên" "$(cat company/runs/*/demo.review-*.log)" "--resume $msid"
out=$(bash "$SH" msg demo.review next "lượt sau ưu tiên ads"); has "msg next: O-1" "$out" "ĐÃ GHI LỜI DẶN O-1 cho lượt sau"
out=$(bash "$SH" msg demo.review next "$(printf 'thứ hai\n### không phải mục')"); has "msg next: O-2" "$out" "ĐÃ GHI LỜI DẶN O-2 cho lượt sau"
[ "$(head -1 company/ORDERS.md)" = "# Lời dặn của anh cho lượt sau" ] && ok || no "ORDERS.md: tiêu đề"
grep -E '^### ' company/ORDERS.md | head -1 | grep -qE "^### O-2 \[MỞ\] demo\.review — $(date +%Y)-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}$" && ok || no "ORDERS.md: O-2 đứng trên"
[ "$(grep -cE '^### O-' company/ORDERS.md)" = 2 ] && ok || no "ORDERS.md: dòng ### trong lời nhắn không thành mục mới"
grep -A1 '^### O-1 ' company/ORDERS.md | tail -1 | grep -qx 'lượt sau ưu tiên ads' && ok || no "ORDERS.md: thân lời dặn ngay dưới tiêu đề"
[ "$(sed -n 3p company/ORDERS.md)" = "Anh dặn ở Trụ sở (Nhắn team → Để cho lượt sau). Điều phối đọc mục [MỞ] mỗi lượt." ] && ok || no "ORDERS.md: dòng hướng dẫn giữ nguyên"
[ "$(grep -c '"agent": "next"' "$JJ/demo.review.msgs.done")" = 2 ] && ok || no "msg next: ghi done ngay"
has "msg next: DECISIONS" "$(cat company/DECISIONS.md)" "nhắn demo.review (next): lượt sau ưu tiên ads"
rm -f company/ORDERS.md; bash "$SH" msg demo.review next "tạo lại" >/dev/null
has "msg next: tạo ORDERS.md khi chưa có" "$(cat company/ORDERS.md)" "### O-1 [MỞ] demo.review"

# --- office ---
printf '#!/bin/bash\n[ "$1" = start ] || exit 9\necho "🏢 http://localhost:7777/office/"\necho "cwd=$PWD no_open=${OFFICE_NO_OPEN:-}" > "%s/office.ran"\n' "$T" > "$T/bin/office.sh"
out=$(IZI_TEAM_OFFICE="$T/bin/office.sh" bash "$SH" office demo); has "office: in link" "$out" "VĂN PHÒNG: http://localhost:7777/office/"
has "office: chạy trong thư mục app, không tự mở trình duyệt" "$(cat "$T/office.ran")" "cwd=$T/ws/apps/demo no_open=1"
out=$(IZI_TEAM_OFFICE="$T/bin/office.sh" bash "$SH" office nope); rc=$?; [ $rc = 1 ] && ok || no "office app lạ trả 1"; has "office: app lạ" "$out" "app nope chưa có văn phòng (chưa có qa/)"
out=$(IZI_TEAM_OFFICE="$T/none.sh" bash "$SH" office demo); rc=$?; [ $rc = 1 ] && ok || no "office thiếu izi-team trả 1"; has "office: chưa cài" "$out" "chưa cài izi-team"

# --- hq ---
HQP=$((40000 + RANDOM % 20000))
printf 'HQ_PORT: %s  (cổng Trụ sở)\n' "$HQP" >> company/CONFIG.md
# init đã chép hq.py thật của plugin (nằm cạnh script nguồn) → bỏ đi để kiểm trường hợp thiếu
rm -f company/bin/hq.py company/bin/hq.html
out=$(bash "$SH" hq start); rc=$?; [ $rc = 1 ] && ok || no "hq thiếu hq.py trả 1"; has "hq: thiếu hq.py" "$out" "thiếu company/bin/hq.py — chạy /company-setup check"
cat > company/bin/hq.py <<'EOF'
import sys, json, http.server
port = int(sys.argv[sys.argv.index("--port") + 1])
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        b = json.dumps({"ok": True} if self.path == "/api/ping" else {"ok": False}).encode()
        self.send_response(200); self.send_header("Content-Type", "application/json"); self.end_headers(); self.wfile.write(b)
    def log_message(self, *a): pass
http.server.ThreadingHTTPServer(("127.0.0.1", port), H).serve_forever()
EOF
mkdir -p "$T/nopy"; for f in /bin/* /usr/bin/*; do case "${f##*/}" in python3*) continue ;; esac; ln -s "$f" "$T/nopy/" 2>/dev/null; done
out=$(PATH="$T/nopy" /bin/bash "$SH" hq start); rc=$?; [ $rc = 1 ] && ok || no "hq thiếu python3 trả 1"; has "hq: thiếu python3" "$out" "thiếu python3"
has "live: trụ sở tắt" "$(bash "$SH" live)" "trụ sở: tắt (bật: bash company/bin/company.sh hq start)"
# cổng cấu hình đang bận → thử cổng kế
python3 company/bin/hq.py --port "$HQP" >/dev/null 2>&1 & OCC=$!
wait_for 5 curl -s -m 1 "http://127.0.0.1:$HQP/api/ping" >/dev/null
out=$(bash "$SH" hq start); rc=$?; [ $rc = 0 ] && ok || no "hq start trả 0 (đang $rc: $out)"
has "hq start: dòng TRỤ SỞ" "$out" "TRỤ SỞ: http://127.0.0.1:"
has "hq start: cổng bận thì sang cổng kế" "$out" "TRỤ SỞ: http://127.0.0.1:$((HQP+1))/"
[ "$(cat "$JJ/hq.port")" = "$((HQP+1))" ] && ok || no "hq: ghi hq.port"
hqpid=$(cat "$JJ/hq.pid"); kill -0 "$hqpid" 2>/dev/null && ok || no "hq: hq.pid là tiến trình đang sống"
tok=$(cat "$JJ/hq.token"); [ ${#tok} = 32 ] && printf '%s' "$tok" | grep -qE '^[0-9a-f]+$' && ok || no "hq: token 32 hex"
perm=$(stat -f '%Lp' "$JJ/hq.token" 2>/dev/null || stat -c '%a' "$JJ/hq.token"); [ "$perm" = 600 ] && ok || no "hq: token quyền 600 (đang $perm)"
hasnt "hq start không in token" "$out" "$tok"
out=$(bash "$SH" hq start); has "hq start lần hai: in link" "$out" "TRỤ SỞ: http://127.0.0.1:$((HQP+1))/"
[ "$(cat "$JJ/hq.pid")" = "$hqpid" ] && ok || no "hq start lần hai không mở server mới"
has "hq status" "$(bash "$SH" hq status)" "đang chạy · http://127.0.0.1:$((HQP+1))/"
[ "$(bash "$SH" hq url)" = "http://127.0.0.1:$((HQP+1))/" ] && ok || no "hq url chỉ in URL"
has "live: trụ sở đang chạy" "$(bash "$SH" live)" "   trụ sở: http://127.0.0.1:$((HQP+1))/"
out=$(bash "$SH" hq stop); has "hq stop" "$out" "đã tắt Trụ sở"
kill -0 "$hqpid" 2>/dev/null && no "hq stop phải tắt server" || ok
[ -f "$JJ/hq.pid" ] && no "hq stop xoá hq.pid" || ok
has "hq status sau stop" "$(bash "$SH" hq status)" "tắt"
{ kill "$OCC"; wait "$OCC"; } 2>/dev/null; OCC=""
# pid cũ trỏ vào tiến trình khác (không phải Trụ sở) thì không giết nhầm
sleep 30 & other=$!; echo "$other" > "$JJ/hq.pid"
out=$(bash "$SH" hq stop); has "hq stop: pid lạ" "$out" "Trụ sở vốn đang tắt"
kill -0 "$other" 2>/dev/null && ok || no "hq stop không được giết tiến trình lạ"; { kill "$other"; wait "$other"; } 2>/dev/null

# --- install-cron / uninstall-cron với launchctl giả (không đụng launchd thật) ---
if [ "$(uname)" = Darwin ]; then
  printf '#!/bin/bash\necho "$*" >> "%s/launchctl.log"\n' "$T" > "$T/bin/launchctl"; chmod +x "$T/bin/launchctl"
  label="io.izisoft.company.ws"; LA="$HOME/Library/LaunchAgents"
  out=$(IZI_LAUNCHCTL="$T/bin/launchctl" bash "$SH" install-cron 15)
  has "install-cron: lịch" "$out" "đã cài launchd $label: mỗi 15 phút"
  has "install-cron: dòng Trụ sở" "$out" "Trụ sở: http://127.0.0.1:"
  has "install-cron: luôn bật" "$out" "(luôn bật)"
  [ "$(cat "$JJ/.cron-interval")" = 15 ] && ok || no "install-cron ghi .cron-interval"
  has "install-cron: plist lịch" "$(cat "$LA/$label.plist")" "<integer>900</integer>"
  hp=$(cat "$LA/$label.hq.plist" 2>/dev/null)
  has "install-cron: agent hq chạy hq serve" "$hp" "<string>$T/ws/company/bin/company.sh</string><string>hq</string><string>serve</string>"
  has "install-cron: agent hq KeepAlive" "$hp" "<key>KeepAlive</key><true/>"
  has "install-cron: agent hq RunAtLoad" "$hp" "<key>RunAtLoad</key><true/>"
  has "install-cron: log hq" "$hp" "$T/ws/company/runs/hq.log"
  has "install-cron: env" "$hp" "<key>EnvironmentVariables</key>"
  if command -v plutil >/dev/null 2>&1; then plutil -lint "$LA/$label.plist" "$LA/$label.hq.plist" >/dev/null && ok || no "plist hợp lệ (plutil)"; fi
  has "install-cron: nạp agent hq" "$(cat "$T/launchctl.log")" "$LA/$label.hq.plist"
  has "hq stop khi có agent launchd" "$(bash "$SH" hq stop)" "launchd sẽ bật lại; gỡ hẳn: company.sh uninstall-cron"
  out=$(IZI_LAUNCHCTL="$T/bin/launchctl" bash "$SH" uninstall-cron); has "uninstall-cron" "$out" "đã gỡ $label"; has "uninstall-cron: gỡ hq" "$out" "đã gỡ $label.hq"
  [ ! -f "$LA/$label.plist" ] && [ ! -f "$LA/$label.hq.plist" ] && ok || no "uninstall-cron xoá cả hai plist"
  has "uninstall-cron: bootout hq" "$(cat "$T/launchctl.log")" "bootout gui/$(id -u)/$label.hq"
  printf 'HQ: tắt\n' >> company/CONFIG.md
  out=$(IZI_LAUNCHCTL="$T/bin/launchctl" bash "$SH" install-cron 30); has "install-cron: HQ tắt" "$out" "Trụ sở: không cài"
  [ -f "$LA/$label.hq.plist" ] && no "HQ: tắt thì không cài agent hq" || ok
  IZI_LAUNCHCTL="$T/bin/launchctl" bash "$SH" uninstall-cron >/dev/null
  sed -i.bak '/^HQ: tắt/d' company/CONFIG.md
fi

# --- reap xoá .msgs* của việc đã gỡ ---
printf 'pid=999999\nstart=1\ndir=x\nlog=x\nprompt=x\n' > "$JJ/old.qa.job"; echo 0 > "$JJ/old.qa.exit"
echo '{}' > "$JJ/old.qa.msgs"; echo '{}' > "$JJ/old.qa.msgs.done"; echo '{}' > "$JJ/old.qa.msgs.123"
bash "$SH" reap
[ ! -e "$JJ/old.qa.job" ] && [ ! -e "$JJ/old.qa.msgs" ] && [ ! -e "$JJ/old.qa.msgs.done" ] && [ ! -e "$JJ/old.qa.msgs.123" ] && ok || no "reap xoá .job và .msgs*"
[ -f "$JJ/demo.review.msgs" ] && ok || no "reap không đụng .msgs của việc còn mới"

# --- init chép hq.py / hq.html cạnh script nguồn ---
mkdir -p "$T/plug" "$T/ws2"; cp "$SH" "$T/plug/company.sh"; echo '# hq' > "$T/plug/hq.py"; echo '<html>' > "$T/plug/hq.html"
( cd "$T/ws2" && bash "$T/plug/company.sh" init >/dev/null )
[ -f "$T/ws2/company/bin/hq.py" ] && [ -f "$T/ws2/company/bin/hq.html" ] && ok || no "init chép hq.py, hq.html vào company/bin"
[ -f "$T/ws2/company/bin/boss-msg.sh" ] && no "init không chép boss-msg.sh" || ok
has "init: ORDERS.md" "$(cat "$T/ws2/company/ORDERS.md")" "# Lời dặn của anh cho lượt sau"
has "usage có lệnh mới" "$(bash "$SH" nope 2>&1)" "company.sh hq start|stop|status|open|url|serve"

printf 'PASS %d/%d\n' "$PASS" "$((PASS+FAIL))"; [ "$FAIL" = 0 ]

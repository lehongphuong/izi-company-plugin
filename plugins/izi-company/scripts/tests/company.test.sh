#!/usr/bin/env bash
# Kiểm thử company.sh và secret-guard.sh bằng một workspace giả và một `claude` giả. Chạy: bash scripts/tests/company.test.sh
# Phần dựng chung (thư mục tạm, HOME giả, `claude` giả, mk_workspace, ok/no/has/hasnt, jf/wait_for) ở lib.sh — test mảng dùng lại.
. "$(dirname "$0")/lib.sh"

out=$(bash "$SH" status 2>&1); has "chưa setup thì báo lỗi" "$out" "company-setup"
out=$(mk_workspace); has "init in đường dẫn bí mật" "$out" "secrets.env"
[ -f "$SEC" ] && ok || no "init tạo file bí mật"
perm=$(stat -f '%Lp' "$SEC" 2>/dev/null || stat -c '%a' "$SEC"); [ "$perm" = 600 ] && ok || no "file bí mật quyền 600 (đang $perm)"
[ -x company/bin/company.sh ] && ok || no "init chép script vào company/bin"
grep -q '^/apps/' .gitignore && ok || no "gitignore có /apps/"
grep -q '^POST_FOR_ME_API_KEY=abc123456789$' "$SEC" && ok || no "mk_workspace ghi khoá vào file bí mật"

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
# mục có `Trong lúc chờ:` (việc tay không chặn) không bao giờ tự chọn — kể cả khi `→ Trả lời` đứng trước nó (SPEC §12.15)
: > company/.jobs/.autopick-fired
printf '\n### H-005 [MỞ] Việc tay cho demo — 2026-12-04\nApp: demo · Team: ops\nTrong lúc chờ: Android dừng ở bản build\n\n### H-006 [MỞ] Việc tay cho need — 2026-12-04\n- Trong lúc chờ: iOS nộp bản chưa bật subscription\n' >> company/INBOX.md
sed -i.bak '/^### H-001 /,/^$/d; /^### H-004 /d' company/INBOX.md
bash "$SH" status >/dev/null
sed -i.bak -e "s/^H-005 .*/H-005 $old/" -e "s/^H-006 .*/H-006 $old/" "company/.jobs/.inbox-seen"
st=$(bash "$SH" status); hasnt "tự chọn: bỏ mục có Trong lúc chờ" "$st" "H-005"; hasnt "tự chọn: bỏ mục có '- Trong lúc chờ'" "$st" "H-006"
hasnt "tự chọn: chỉ có mục Trong lúc chờ thì không in TỰ CHỌN" "$st" "== TỰ CHỌN"
printf '\n### H-007 [MỞ] Việc tay cho x — 2026-12-04\n→ Trả lời: chưa\nTrong lúc chờ: x đứng yên\n\n### H-008 [MỞ] chưa có dự phòng\nApp: x\n' >> company/INBOX.md
bash "$SH" status >/dev/null; sed -i.bak -e "s/^H-008 .*/H-008 $old/" "company/.jobs/.inbox-seen"
st=$(bash "$SH" status); hasnt "tự chọn: Trong lúc chờ sau → Trả lời vẫn bỏ" "$st" "H-007"
has "tự chọn: mục không có Trong lúc chờ vẫn tự chọn" "$st" "== TỰ CHỌN: anh chưa trả lời quá 4h → chọn phương án em khuyên (PIPELINE \"Anh để lâu không trả lời\"): H-008"
out=$(bash "$SH" tick); has "tự chọn: tick chỉ đưa mục không có Trong lúc chờ" "$out" "anh chưa trả lời quá 4h: H-008"
hasnt "tự chọn: tick không đưa H-005" "$out" "H-005"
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
# quét cả ổ đĩa: chỉ chặn ở phiên nền của công ty
gc() { printf '%s' "$1" | IZI_COMPANY=1 bash "$GUARD"; }
has "guard: chặn find /" "$(gc '{"tool_name":"Bash","tool_input":{"command":"find / -name \"SKILL.md\" -path \"*scout-playbook*\" 2>/dev/null | head -2"}}')" '"deny"'
has "guard: chặn find ~" "$(gc '{"tool_name":"Bash","tool_input":{"command":"cd x; find ~ -name a.md"}}')" '"deny"'
has "guard: chặn find $HOME" "$(gc '{"tool_name":"Bash","tool_input":{"command":"find $HOME -maxdepth 5 -name a"}}')" '"deny"'
has "guard: chặn grep -r ~" "$(gc '{"tool_name":"Bash","tool_input":{"command":"grep -rl playbook ~ 2>/dev/null"}}')" '"deny"'
has "guard: chặn Containers" "$(gc '{"tool_name":"Bash","tool_input":{"command":"ls ~/Library/Containers/com.apple.mail"}}')" '"deny"'
has "guard: chặn /Users" "$(gc '{"tool_name":"Bash","tool_input":{"command":"find /Users/phuonglh -name x"}}')" '"deny"'
[ -z "$(gc '{"tool_name":"Bash","tool_input":{"command":"find ~/.claude/plugins/cache -name FORMATS.md"}}')" ] && ok || no "guard: cho find trong plugin cache"
[ -z "$(gc '{"tool_name":"Bash","tool_input":{"command":"find . -name \"*.md\" | head"}}')" ] && ok || no "guard: cho find ."
[ -z "$(gc '{"tool_name":"Bash","tool_input":{"command":"ls -d ~/.claude/plugins/cache/*/*/*/skills/scout-playbook"}}')" ] && ok || no "guard: cho ls plugin"
[ -z "$(gc '{"tool_name":"Bash","tool_input":{"command":"find /Volumes/Code/izi-company/company1/lab -name a"}}')" ] && ok || no "guard: cho find trong workspace"
[ -z "$(g '{"tool_name":"Bash","tool_input":{"command":"find / -name x"}}')" ] && ok || no "guard: phiên thường không chặn find /"
[ -z "$(g '{"tool_name":"Bash","tool_input":{"command":"bash company/bin/company.sh secret-has X"}}')" ] && ok || no "guard: cho company.sh"
has "guard: chặn ghi mật khẩu vào company/" "$(g '{"tool_name":"Write","tool_input":{"file_path":"/w/company/SETUP.md","content":"COMPANY_GMAIL_PASSWORD=hunter2hunter2"}}')" '"deny"'
[ -z "$(g '{"tool_name":"Write","tool_input":{"file_path":"/w/company/SETUP.md","content":"thiếu POST_FOR_ME_API_KEY → không tự đăng"}}')" ] && ok || no "guard: cho ghi tên biến"
[ -z "$(g '{"tool_name":"Write","tool_input":{"file_path":"/w/apps/x/.env","content":"FIREBASE_API_KEY=AIzaSyA1234567890"}}')" ] && ok || no "guard: không đụng .env của app"
has "guard: chặn git add secrets" "$(g '{"tool_name":"Bash","tool_input":{"command":"git add .env"}}')" '"deny"'

# ================= Trụ sở (HQ): lệnh mới của company.sh =================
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
# --- ceo: anh giao thẳng CEO (ô "Giao việc cho CEO" ở Trụ sở) ---
out=$(bash "$SH" ceo "" 2>&1); rc=$?; [ $rc = 1 ] && ok || no "ceo rỗng trả 1 (đang $rc)"
out=$(bash "$SH" ceo "$(python3 -c 'print("x"*2001)')" 2>&1); rc=$?; [ $rc = 1 ] && ok || no "ceo dài quá 2000 trả 1"
out=$(bash "$SH" ceo "$(printf 'tuần này dồn sức cho store | tạm dừng scout\n# không phải mục')"); rc=$?
[ $rc = 0 ] && ok || no "ceo trả 0 (đang $rc: $out)"
has "ceo: in mã" "$out" "ĐÃ GIAO CEO O-2"
grep -E '^### ' company/ORDERS.md | head -1 | grep -qE "^### O-2 \[MỞ\] company — $(date +%Y)-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}$" && ok || no "ceo: mục O-2 company đứng trên"
grep -A2 '^### O-2 ' company/ORDERS.md | sed -n 3p | grep -qx ' # không phải mục' && ok || no "ceo: dòng # trong lời giao bị lùi vào"
has "ceo: DECISIONS" "$(cat company/DECISIONS.md)" "| anh | company | giao CEO O-2: tuần này dồn sức cho store / tạm dừng scout # không phải mục | qua Trụ sở |"
[ -s "$JJ/.tick-pending" ] && no "ceo: không có lượt thì không ghi .tick-pending" || ok
mkdir -p "$JJ/.tick.lock"; bash "$SH" ceo "gửi lúc đang có lượt" >/dev/null; rmdir "$JJ/.tick.lock"
[ "$(cat "$JJ/.tick-pending" 2>/dev/null)" = "company(O-3)" ] && ok || no "ceo lúc đang có lượt: ghi .tick-pending để gọi thêm lượt"
rm -f "$JJ/.tick-pending"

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
# --- Trụ sở từ xa: chưa mở / thiếu tham số / đã mở thì cổng cố định ---
has "hq tunnel status: chưa mở" "$(bash "$SH" hq tunnel status)" "từ xa: chưa mở"
out=$(bash "$SH" hq tunnel setup 2>&1); rc=$?; [ $rc = 1 ] && ok || no "hq tunnel setup thiếu host trả 1"; has "hq tunnel setup: dùng" "$out" "dùng: hq tunnel setup"
out=$(bash "$SH" hq tunnel setup hq.example.test 2>&1); has "hq tunnel setup: cần email" "$out" "cần email được vào Trụ sở"
printf 'HQ_PUBLIC_HOST: hq.example.test\n' >> company/CONFIG.md
python3 company/bin/hq.py --port "$HQP" >/dev/null 2>&1 & OCC=$!
wait_for 5 curl -s -m 1 "http://127.0.0.1:$HQP/api/ping" >/dev/null
out=$(bash "$SH" hq start); rc=$?; [ $rc = 1 ] && ok || no "đã mở ra mạng: cổng bận thì không nhảy cổng (đang $rc: $out)"
has "hq status: dòng từ xa" "$(bash "$SH" hq status)" "từ xa: đường hầm"
{ kill "$OCC"; wait "$OCC"; } 2>/dev/null; OCC=""
out=$(bash "$SH" hq start); has "đã mở ra mạng: đúng cổng cấu hình" "$out" "TRỤ SỞ: http://127.0.0.1:$HQP/"
bash "$SH" hq stop >/dev/null
sed -i.bak '/^HQ_PUBLIC_HOST:/d' company/CONFIG.md
out=$(bash "$SH" hq tunnel setup hq.example.test a@b.co 2>&1); rc=$?
case "$(bash "$SH" secret-has CLOUDFLARE_API_TOKEN >/dev/null 2>&1; echo $?)" in *) ;; esac
has "hq tunnel setup: thiếu khoá Cloudflare" "$out" "thiếu CLOUDFLARE_API_TOKEN"
[ $rc = 2 ] && ok || no "hq tunnel setup thiếu khoá trả 2 (đang $rc)"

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
  printf '<plist/>\n' > "$LA/$label.tunnel.plist"
  out=$(IZI_LAUNCHCTL="$T/bin/launchctl" bash "$SH" uninstall-cron); has "uninstall-cron: gỡ đường hầm" "$out" "đã gỡ $label.tunnel"
  [ ! -f "$LA/$label.tunnel.plist" ] && ok || no "uninstall-cron xoá plist đường hầm"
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

# ================= Công ty tự chủ (docs/ceo/SPEC.md §6.8) =================
# --- init: LEDGER.md, OPS_LOG.md (không đụng file đã có) ---
has "init: LEDGER.md" "$(cat "$T/ws2/company/LEDGER.md")" "| Ngày | Mã | Khoản | Duyệt (USD) | Đã chi (USD) | Mốc dừng | App |"
has "init: OPS_LOG.md" "$(cat "$T/ws2/company/OPS_LOG.md")" "| Ngày | Ai | Nền tảng | Việc | Kết quả | Link |"
has "init: file bí mật có biến hạ tầng" "$(cat "$HOME/.izi-company/ws2/secrets.env")" "SERVER_SSH_HOST="
has "init: ghi chú khoá RevenueCat từng app" "$(cat "$HOME/.izi-company/ws2/secrets.env")" "REVENUECAT_SECRET_KEY_<SLUG>"
hasnt "init: không còn REVENUECAT_SECRET_KEY chung" "$(cat "$HOME/.izi-company/ws2/secrets.env")" "REVENUECAT_SECRET_KEY="
has "init: REVENUECAT_API_KEY vẫn còn" "$(cat "$HOME/.izi-company/ws2/secrets.env")" "REVENUECAT_API_KEY="
echo '| giữ nguyên |' > "$T/ws2/company/LEDGER.md"; echo 'log cũ' > "$T/ws2/company/OPS_LOG.md"
( cd "$T/ws2" && bash "$T/plug/company.sh" init >/dev/null )
[ "$(cat "$T/ws2/company/LEDGER.md")" = '| giữ nguyên |' ] && [ "$(cat "$T/ws2/company/OPS_LOG.md")" = 'log cũ' ] && ok || no "init lần hai không ghi đè LEDGER.md/OPS_LOG.md"

# --- tên việc ops/infra/brand, việc cấp công ty company.<x> ---
out=$(bash "$SH" run demo.nope apps/demo x 2>&1); has "run: lỗi tên việc liệt kê vai mới" "$out" "mkttick|ops|infra|brand"
FAKE_SLEEP=3 bash "$SH" run demo.build apps/demo "/izi-team:team" >/dev/null
out=$(bash "$SH" run demo.ops apps/demo "/izi-company:ops demo"); has "run: ops không tính việc nặng" "$out" "ĐÃ MỞ: demo.ops"
out=$(bash "$SH" run demo.infra apps/demo "/izi-company:infra demo"); has "run: infra mở được" "$out" "ĐÃ MỞ: demo.infra"
out=$(bash "$SH" run company.brand . "/izi-company:brand"); has "run: company.brand ở gốc workspace" "$out" "ĐÃ MỞ: company.brand"
[ "$(jf company.brand dir)" = "$T/ws" ] && ok || no "company.brand chạy ở gốc workspace (dir=$(jf company.brand dir))"
out=$(bash "$SH" msg company.brand next "soát lại avatar"); has "msg: company.brand hợp lệ" "$out" "ĐÃ GHI LỜI DẶN"
wait_for 6 not_alive demo.build; wait_for 5 not_alive company.brand
has "company.brand: claude chạy ở gốc" "$(cat company/runs/*/company.brand-*.log)" "cwd=$T/ws co=1"

# --- state_brief: khối Loại / Phương án / Khuyên / Dự phòng khi NEED_HUMAN ---
mkdir -p apps/need/qa apps/need/handoff
FXA="$HERE/tests/fixtures/hq/workspace/apps/need"
cp "$FXA/qa/STATE.md" apps/need/qa/STATE.md; cp "$FXA/handoff/OPS.md" "$FXA/handoff/INFRA.md" apps/need/handoff/
echo '| need | IDEA-009 | release | pre | apps/need | - | chờ host | 2026-12-04 |' >> company/PORTFOLIO.md
out=$(bash "$SH" status)
has "state_brief: STATUS" "$out" "  team: STATUS NEED_HUMAN · VÒNG 1"
has "state_brief: Lý do" "$out" "    Lý do: chưa có host production cho backend"
has "state_brief: Cần làm" "$out" "    Cần làm: chọn nơi chạy backend"
has "state_brief: Loại" "$out" "    Loại: QUYẾT"
has "state_brief: Phương án" "$out" "    Phương án: a) chờ anh cấp server · b) Firebase Hosting"
has "state_brief: Khuyên" "$out" "    Khuyên: b — miễn phí, giữ được ngày ra mắt"
has "state_brief: Dự phòng" "$out" "    Dự phòng: b"
st=$(bash "$SH" status --stable); has "stable: vẫn có Loại" "$st" "    Loại: QUYẾT"
# --- app_brief: OPS.md, INFRA.md ---
has "app_brief: ops (mẫu FORMATS 5 cột)" "$out" "    ops: 3 xong · 2 vướng TAY (play.sa pfm.key) · 1 chưa xong (play.content)"$'\n'
has "app_brief: infra (mẫu FORMATS)" "$out" "    infra: trang tĩnh https://need-legal.pages.dev/legal/privacy · API https://api.need.izisoft.app"$'\n'
has "app_brief: infra QUYẾT" "$out" "    infra QUYẾT: app cần backend lưu ảnh nhưng server chỉ còn 2 GB đĩa"
hasnt "stable: không in số đếm ops" "$st" "ops:"
hasnt "stable: không in URL infra" "$st" "    infra: "
has "stable: vẫn in infra QUYẾT" "$st" "    infra QUYẾT: app cần backend lưu ảnh nhưng server chỉ còn 2 GB đĩa"
has "digest: ops" "$(bash "$SH" digest need)" "ops: 3 xong"
has "digest: infra QUYẾT" "$(bash "$SH" digest need)" "infra QUYẾT: app cần backend"
# trạng thái đúng ở cột 3; Ghi chú `vướng TAY: …` của dòng khác không làm đếm sai
printf '| Mã | Việc | Trạng thái | Kết quả | Ghi chú |\n|---|---|---|---|---|\n| asc.app | app record | xong | APP_STORE_APP_ID 1 | |\n| asc.apns | APNs key | bỏ | | vướng TAY: không cần, REQUIREMENTS không có push |\n' > apps/need/handoff/OPS.md
has "ops: không vướng thì không có ngoặc" "$(bash "$SH" status)" "    ops: 1 xong · 0 vướng TAY"$'\n'
printf '| Mã | Việc | Trạng thái | Kết quả | Ghi chú |\n|---|---|---|---|---|\n| asc.app | app record | xong | | |\n| play.content | App content | chưa xong | | chờ URL chính sách |\n' > apps/need/handoff/OPS.md
has "ops: đếm chưa xong" "$(bash "$SH" status)" "    ops: 1 xong · 0 vướng TAY · 1 chưa xong (play.content)"
printf '| Việc | Trạng thái |\n|---|---|\n| asc.app | xong |\n| play.sa | vướng TAY: xác minh |\n' > apps/need/handoff/OPS.md
has "ops: bảng cũ ít cột vẫn đọc được" "$(bash "$SH" status)" "    ops: 1 xong · 1 vướng TAY (play.sa)"
printf '| Thứ | URL production |\n|---|---|\n| Backend API | thiếu server |\n\n## Thiếu\n- vướng TAY: cấp server · Trong lúc chờ: backend local\n' > apps/need/handoff/INFRA.md
out=$(bash "$SH" status); has "infra: API chưa có URL" "$out" "    infra: API thiếu server"
hasnt "infra: không có mục Cần CEO quyết thì không in QUYẾT" "$out" "infra QUYẾT"
printf '| Thứ | URL production |\n|---|---|\n| Backend API | thiếu server |\n\n## Cần CEO quyết\nLoại: QUYẾT\nPhương án: a) x · b) y\n\n## Thiếu\n- Lý do: không phải câu hỏi\n' > apps/need/handoff/INFRA.md
hasnt "infra: Lý do ngoài mục Cần CEO quyết không tính" "$(bash "$SH" status)" "infra QUYẾT"
printf '# Hạ tầng\nAPI_BASE_URL: https://api.x.example\n' > apps/need/handoff/INFRA.md
has "infra: đọc API_BASE_URL khi không có bảng" "$(bash "$SH" status)" "    infra: API https://api.x.example"
printf '# Hạ tầng\n' > apps/need/handoff/INFRA.md
has "infra: chưa có URL" "$(bash "$SH" status)" "    infra: (chưa có URL production)"
# việc ops không hiện nhầm STATE của team code trong live
FAKE_SLEEP=3 bash "$SH" run need.ops apps/need "/izi-company:ops need" >/dev/null
out=$(bash "$SH" live); has "live: việc ops" "$out" "need.ops · đã chạy"
hasnt "live: ops không lấy STATE qa/" "$out" "trạng thái: STATUS NEED_HUMAN"
wait_for 6 not_alive need.ops

# --- secret-set ---
SEC="$HOME/.izi-company/ws/secrets.env"
VAL="it's \$HOME \`id\` \"q\" ; | & a b"
out=$(printf '%s\n' "$VAL" | bash "$SH" secret-set CLOUDFLARE_API_TOKEN); has "secret-set: in ĐÃ LƯU" "$out" "ĐÃ LƯU CLOUDFLARE_API_TOKEN"
hasnt "secret-set: không in giá trị" "$out" "HOME"
[ "$(bash "$SH" secret-get CLOUDFLARE_API_TOKEN)" = "$VAL" ] && ok || no "secret-set: ký tự đặc biệt đọc lại đúng nguyên văn"
( set -a; . "$SEC"; set +a; [ "$CLOUDFLARE_API_TOKEN" = "$VAL" ] ) && ok || no "secret-set: file vẫn source được"
perm=$(stat -f '%Lp' "$SEC" 2>/dev/null || stat -c '%a' "$SEC"); [ "$perm" = 600 ] && ok || no "secret-set: giữ quyền 600 (đang $perm)"
printf 'v2\r\n' | bash "$SH" secret-set CLOUDFLARE_API_TOKEN >/dev/null
[ "$(bash "$SH" secret-get CLOUDFLARE_API_TOKEN)" = v2 ] && ok || no "secret-set: đè giá trị, bỏ \\r\\n cuối"
[ "$(grep -c '^CLOUDFLARE_API_TOKEN=' "$SEC")" = 1 ] && ok || no "secret-set: chỉ một dòng KEY"
grep -qx 'CLOUDFLARE_API_TOKEN=v2' "$SEC" && ok || no "secret-set: giá trị thường không bọc nháy"
printf 'export LARK_WEBHOOK_URL=old\n' >> "$SEC"
printf 'https://open.larksuite.com/hook/abc' | bash "$SH" secret-set LARK_WEBHOOK_URL >/dev/null
grep -q '^export LARK_WEBHOOK_URL' "$SEC" && no "secret-set: thay cả dòng export KEY=" || ok
[ "$(bash "$SH" secret-get LARK_WEBHOOK_URL)" = "https://open.larksuite.com/hook/abc" ] && ok || no "secret-set: stdin không xuống dòng cuối vẫn nhận"
[ "$(grep -c '^LARK_WEBHOOK_URL=' "$SEC")" = 1 ] && ok || no "secret-set: gộp dòng trùng"
has "secret-set: giữ dòng khác" "$(cat "$SEC")" "POST_FOR_ME_API_KEY=abc123456789"
out=$(printf '' | bash "$SH" secret-set EMPTY_ONE 2>&1); rc=$?; [ $rc = 1 ] && ok || no "secret-set rỗng trả 1"; has "secret-set: rỗng" "$out" "rỗng"
out=$(printf '\n' | bash "$SH" secret-set EMPTY_ONE 2>&1); rc=$?; [ $rc = 1 ] && ok || no "secret-set dòng trống trả 1"
grep -q '^EMPTY_ONE' "$SEC" && no "secret-set rỗng không được ghi" || ok
out=$(echo x | bash "$SH" secret-set bad_key 2>&1); rc=$?; [ $rc = 1 ] && ok || no "secret-set tên sai trả 1"; has "secret-set: tên sai" "$out" "tên khoá sai"
out=$(echo x | bash "$SH" secret-set 'A;rm' 2>&1); rc=$?; [ $rc = 1 ] && ok || no "secret-set tên có ký tự lạ trả 1"
out=$(printf 'dòng1\ndòng2\n' | bash "$SH" secret-set MULTI 2>&1); rc=$?; [ $rc = 1 ] && ok || no "secret-set nhiều dòng trả 1"; hasnt "secret-set nhiều dòng không in giá trị" "$out" "dòng2"
out=$(bash "$SH" secret-set HEREDOC_KEY <<'EOF'
heredoc-value-42
EOF
); has "secret-set: heredoc" "$out" "ĐÃ LƯU HEREDOC_KEY"
[ "$(bash "$SH" secret-get HEREDOC_KEY)" = heredoc-value-42 ] && ok || no "secret-set: heredoc lưu đúng"
ls "$(dirname "$SEC")"/.secrets.env.tmp.* >/dev/null 2>&1 && no "secret-set không để lại file tạm" || ok
# file bí mật chưa có → tạo (quyền 600)
printf 'SECRETS: %s/newsec/s.env\n' "$T" >> company/CONFIG.md
printf 'abc' | bash "$SH" secret-set NEW_KEY >/dev/null
perm=$(stat -f '%Lp' "$T/newsec/s.env" 2>/dev/null || stat -c '%a' "$T/newsec/s.env"); [ "$perm" = 600 ] && ok || no "secret-set tạo file mới quyền 600 (đang $perm)"
[ "$(cat "$T/newsec/s.env")" = "NEW_KEY=abc" ] && ok || no "secret-set: file mới chỉ có dòng KEY"
sed -i.bak '/^SECRETS:/d' company/CONFIG.md
has "usage: secret-set" "$(bash "$SH" nope 2>&1)" "secret-set KEY"
has "usage: ledger" "$(bash "$SH" nope 2>&1)" "company.sh ledger"

# --- ledger ---
rm -f company/LEDGER.md
printf 'NGÂN SÁCH UA: 100                  (USD/tháng; mọi khoản chi vẫn qua G5)\nNGÂN SÁCH MARKETING: 50 USD\n' >> company/CONFIG.md
out=$(bash "$SH" ledger); has "ledger: chưa có file" "$out" "(chưa có khoản chi)"
has "ledger: ngân sách khi chưa có file" "$out" "ngân sách tháng: 150 USD (UA 100 + marketing 50) · còn lại 150 USD"
cp "$HERE/tests/fixtures/hq/workspace/company/LEDGER.md" company/LEDGER.md
out=$(bash "$SH" ledger 2026-12)
has "ledger: tiêu đề" "$out" "== SỔ CHI 2026-12"
has "ledger: tổng tháng" "$out" "đã duyệt: 90 USD · đã chi: 12.50 USD · 2 khoản"
has "ledger: còn lại" "$out" "ngân sách tháng: 150 USD (UA 100 + marketing 50) · còn lại 60 USD"
hasnt "ledger: không lẫn tháng khác" "$out" "VƯỢT"
out=$(bash "$SH" ledger 2026-11); has "ledger: tháng trước" "$out" "đã duyệt: 30 USD · đã chi: 30 USD · 1 khoản"
printf '| Ngày | Mã | Khoản | Duyệt | Đã chi | Mốc dừng | App |\n|---|---|---|---|---|---|---|\n| %s-02 | G5-009 | Ads | 1,200 | 0 | - | demo |\n' "$(date +%Y-%m)" > company/LEDGER.md
out=$(bash "$SH" ledger); has "ledger: tháng này mặc định, dấu phẩy ngăn nghìn" "$out" "đã duyệt: 1200 USD"
has "ledger: vượt ngân sách" "$out" "VƯỢT NGÂN SÁCH"
out=$(bash "$SH" ledger 12-2026 2>&1); rc=$?; [ $rc = 1 ] && ok || no "ledger tháng sai trả 1"
sed -i.bak '/^NGÂN SÁCH/d' company/CONFIG.md

# --- preflight: biến hạ tầng, wrangler, ssh ---
out=$(bash "$SH" preflight)
has "preflight: SERVER_SSH_HOST" "$out" "✗ SERVER_SSH_HOST"
has "preflight: CLOUDFLARE_API_TOKEN" "$out" "✓ CLOUDFLARE_API_TOKEN"
has "preflight: CLOUDFLARE_ACCOUNT_ID" "$out" "✗ CLOUDFLARE_ACCOUNT_ID"
has "preflight: Play SA Ops tự tạo" "$out" "PLAY_SERVICE_ACCOUNT_JSON (nộp Google Play · Ops tự tạo được)"
has "preflight: Post for Me Ops tự lấy" "$out" "✓ POST_FOR_ME_API_KEY (marketing tự đăng bài · Ops tự lấy được)"
has "preflight: wrangler" "$out" "wrangler (tuỳ chọn"
has "preflight: PRIVACY_BASE_URL Infra tự dựng" "$out" "✗ PRIVACY_BASE_URL (nơi đặt trang chính sách quyền riêng tư) — Infra tự dựng trang tĩnh nếu thiếu"
has "preflight: REVENUECAT_API_KEY cho analyst" "$out" "✗ REVENUECAT_API_KEY (analyst đọc số) — Ops tự lấy được"
has "preflight: ghi chú khoá RevenueCat từng app" "$out" "REVENUECAT_SECRET_KEY_<SLUG>"
has "preflight: Play SA thiếu thì Ops tự lấy" "$out" "✗ PLAY_SERVICE_ACCOUNT_JSON (nộp Google Play · Ops tự tạo được) — Ops tự lấy được"
has "preflight: AdMob Android Ops tự lấy" "$out" "✗ ADMOB_APP_ID_ANDROID (track ads) — Ops tự lấy được"
has "preflight: AdMob iOS Ops tự lấy" "$out" "✗ ADMOB_APP_ID_IOS (track ads) — Ops tự lấy được"
hasnt "preflight: không nói bị tắt (chỉ soạn)" "$out" "bài chỉ soạn"
hasnt "preflight: không nói bị tắt (chỉ build)" "$out" "Android chỉ build"
hasnt "preflight: không nói không nộp store được" "$out" "không nộp store được"
hasnt "preflight: không kiểm REVENUECAT_SECRET_KEY chung" "$out" "REVENUECAT_SECRET_KEY "
hasnt "preflight: chưa có host thì không thử ssh" "$out" "ssh tới server"
printf '#!/bin/bash\necho "$*" > "%s/ssh.args"\nexit "${FAKE_SSH_EXIT:-0}"\n' "$T" > "$T/bin/ssh"; chmod +x "$T/bin/ssh"
printf 'host.example.invalid' | bash "$SH" secret-set SERVER_SSH_HOST >/dev/null
printf 'deploy' | bash "$SH" secret-set SERVER_SSH_USER >/dev/null
printf '2222' | bash "$SH" secret-set SERVER_SSH_PORT >/dev/null
printf '~/.ssh/izi key' | bash "$SH" secret-set SERVER_SSH_KEY_PATH >/dev/null
out=$(IZI_SSH="$T/bin/ssh" bash "$SH" preflight); has "preflight: ssh vào được" "$out" "✓ ssh tới server"
[ "$(cat "$T/ssh.args")" = "-o BatchMode=yes -o ConnectTimeout=5 -p 2222 -i $HOME/.ssh/izi key deploy@host.example.invalid true" ] && ok || no "preflight: đối số ssh ($(cat "$T/ssh.args"))"
hasnt "preflight: không in host" "$out" "host.example.invalid"
out=$(FAKE_SSH_EXIT=255 IZI_SSH="$T/bin/ssh" bash "$SH" preflight); has "preflight: ssh không vào được" "$out" "✗ ssh tới server"

# --- brand_brief: bảng Kênh của company/BRAND.md + dòng TAY của lượt company.brand gần nhất ---
hasnt "brand: chưa có BRAND.md thì không in" "$(bash "$SH" status)" "THƯƠNG HIỆU"
printf '# Thương hiệu\n\n## Kênh\n| Nền tảng | Phạm vi | Handle | Tên hiển thị | Avatar | Bio | Link | Số bài | Trạng thái | Kiểm lần cuối |\n|---|---|---|---|---|---|---|---|---|---|\n| Facebook Page | chung | @izi | IZI | a | VN | - | 3 | đã sửa | 2026-12-04 |\n| TikTok | chung | @x | X | a | VN | - | 1 | chưa rõ | 2026-12-04 |\n| LinkedIn | chung | — | — | — | — | — | — | bỏ | 2026-12-04 |\n| TikTok | tt:kr | — | IZI Korea | — | — | — | — | thiếu (TAY) | 2026-12-04 | kr | ko | — |\n\n## App → bộ kênh\n| App | Nước | Bộ kênh | Ghi lúc |\n|---|---|---|---|\n| han | kr | tt:kr | 2026-12-04 |\n\nTrạng thái: `khớp` · `chưa rõ`\n' > company/BRAND.md
out=$(bash "$SH" status)
has "brand: đếm kênh" "$out" "    kênh: 1 khớp · 2 chưa xong (TikTok/chung chưa rõ, TikTok/tt:kr thiếu (TAY)) · 1 bỏ"
FAKE_SLEEP=0 bash "$SH" run company.brand . "/izi-company:brand" >/dev/null; sleep 1
printf 'TAY: quét QR Zalo OA\nBRAND: 1 kênh đã đồng bộ · 1 đã sửa · 1 việc TAY\n' >> "$(bash "$SH" ps | awk '/^company.brand /{print $NF}')"
has "brand: in dòng TAY của log" "$(bash "$SH" status)" "    brand TAY: quét QR Zalo OA"
printf 'TAY: không\n' >> "$(bash "$SH" ps | awk '/^company.brand /{print $NF}')"
hasnt "brand: TAY không thì không in" "$(bash "$SH" status)" "brand TAY:"

# --- lượt do việc xong: tick --job, và --pending khi đang có lượt ---
sed -i '' 's/^STATUS:.*/STATUS: RUNNING/' company/STATE.md 2>/dev/null || sed -i 's/^STATUS:.*/STATUS: RUNNING/' company/STATE.md
rm -rf company/.jobs/.tick.lock company/.jobs/.tick-pending
IZI_TICK_GOM_SEC=0 IZI_JOB_TICK=bật bash "$SH" run evt.ops apps/need "/izi-company:ops need" >/dev/null
for i in 1 2 3 4 5 6 7 8 9 10; do grep -q 'việc evt.ops xong' company/runs/cron.log 2>/dev/null && break; sleep 1; done
has "việc xong: gọi lượt ngay" "$(cat company/runs/cron.log)" "gọi /company tick (việc evt.ops xong)"
for i in 1 2 3 4 5; do [ -d company/.jobs/.tick.lock ] || break; sleep 1; done
mkdir company/.jobs/.tick.lock; date +%s > company/.jobs/.tick.lock/at
out=$(IZI_TICK_GOM_SEC=0 bash "$SH" tick --job evt2.infra); has "đang có lượt: ghi chờ" "$out" "việc evt2.infra xong trong lúc có lượt"
[ "$(cat company/.jobs/.tick-pending)" = "evt2.infra" ] && ok || no "đang có lượt: .tick-pending"
rm -rf company/.jobs/.tick.lock
out=$(bash "$SH" tick --pending); has "pending: gọi lượt" "$out" "gọi /company tick (việc evt2.infra xong trong lúc có lượt)"
[ ! -f company/.jobs/.tick-pending ] && ok || no "pending: xoá .tick-pending"
IZI_JOB_TICK=tắt bash "$SH" run evt3.ops apps/need "/izi-company:ops need" >/dev/null; sleep 2
hasnt "TICK_KHI_VIỆC_XONG tắt: không gọi" "$(cat company/runs/cron.log)" "việc evt3.ops xong"
# gom: hai việc xong trong khoảng chờ → một lượt cho cả hai
rm -f company/.jobs/.tick-pending company/.jobs/.tick-gom; rm -rf company/.jobs/.tick.lock
IZI_TICK_GOM_SEC=3 bash "$SH" tick --job gomA.ops > "$T/gomA.out" 2>&1 &
sleep 1; out=$(IZI_TICK_GOM_SEC=3 bash "$SH" tick --job gomB.infra); has "gom: việc thứ hai gộp vào lượt chờ" "$out" "gộp vào lượt đang chờ gom"
wait; has "gom: một lượt cho cả hai việc" "$(cat "$T/gomA.out")" "gọi /company tick (việc gomA.ops gomB.infra xong (gom 0 phút))"
[ ! -f company/.jobs/.tick-pending ] && ok || no "gom: xoá hàng chờ"
# gom: lượt khác đã chạy trong lúc chờ → không gọi thêm
IZI_TICK_GOM_SEC=2 bash "$SH" tick --job gomC.ops > "$T/gomC.out" 2>&1 &
sleep 1; bash "$SH" tick --force >/dev/null; wait
has "gom: lượt khác đã xử lý thì thôi" "$(cat "$T/gomC.out")" "việc đã được lượt khác xử lý"

# --- state_trim: Việc kế tiếp chỉ giữ 10 dòng mới nhất, phần cũ sang company/archive/ ---
cp company/STATE.md "$T/state.bak"
python3 -I - company/STATE.md <<'PY'
import sys,re
f=sys.argv[1]; s=open(f).read()
items="".join("- %02d:00 việc cũ %d\n" % (i, i) for i in range(15))
s=re.sub(r"## Việc kế tiếp\n(.*?)(\n## )", lambda m: "## Việc kế tiếp\n"+items+m.group(2), s, count=1, flags=re.S)
open(f,"w").write(s)
PY
rm -rf company/.jobs/.tick.lock; out=$(bash "$SH" tick --force)
has "state_trim: báo đã chuyển" "$out" "chuyển 5 dòng Việc kế tiếp cũ"
[ "$(sed -n '/^## Việc kế tiếp/,/^## [^V]/p' company/STATE.md | grep -c '^- ')" = 10 ] && ok || no "state_trim: còn 10 dòng"
has "state_trim: dòng cũ vào archive" "$(cat company/archive/STATE-viec-*.md)" "- 14:00 việc cũ 14"
hasnt "state_trim: dòng mới không vào archive" "$(cat company/archive/STATE-viec-*.md)" "việc cũ 0
"
cp "$T/state.bak" company/STATE.md

# --- tabsweep: tab Chrome phiên con dùng mà chưa đóng ---
bash "$SH" run tab.ops apps/need "/izi-company:ops need" >/dev/null; sleep 1
TSID=$(grep '^sid=' company/.jobs/tab.ops.job | cut -d= -f2)
mkdir -p "$HOME/.claude/projects/p/$TSID/subagents"
{
  echo '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"u1","name":"mcp__claude-in-chrome__tabs_context_mcp","input":{"createIfEmpty":true}}]}}'
  echo '{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"u1","content":[{"type":"text","text":"Available tabs:\n  • tabId 1000001: \"New Tab\""}]}]}}'
  echo '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"u2","name":"mcp__claude-in-chrome__tabs_create_mcp","input":{}}]}}'
  echo '{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"u2","content":[{"type":"text","text":"Created new tab. Tab ID: 1000002"}]}]}}'
  echo '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"u3","name":"mcp__claude-in-chrome__browser_batch","input":{"actions":[{"name":"navigate","input":{"url":"https://x","tabId":1000002}},{"name":"tabs_close_mcp","input":{"tabId":1000002}}]}}]}}'
} > "$HOME/.claude/projects/p/$TSID.jsonl"
echo '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"s1","name":"mcp__claude-in-chrome__navigate","input":{"url":"https://y","tabId":1000003}}]}}' > "$HOME/.claude/projects/p/$TSID/subagents/agent-a.jsonl"
out=$(bash "$SH" tabsweep tab.ops)
has "tabsweep: tab nhóm + tab agent con chưa đóng" "$out" "tab.ops: tab còn sót 1000001 1000003"
hasnt "tabsweep: tab đã đóng trong browser_batch không tính" "$out" "1000002"
hasnt "tabsweep: việc không dùng Chrome thì im" "$(bash "$SH" tabsweep evt.ops)" "tab"
[ "$(IZI_TABSWEEP=0 bash "$SH" tabsweep tab.ops)" = "" ] && ok || no "tabsweep: IZI_TABSWEEP=0 tắt"
has "help có tabsweep" "$(sed -n 1,40p "$SH")" "company.sh tabsweep"

# --- quyền macOS: preflight + tabsweep dừng khi chưa có quyền ---
if [ "$(uname)" = Darwin ]; then
  rm -f company/.jobs/.ae-blocked company/.jobs/.ae-granted
  has "preflight: chưa xin quyền" "$(bash "$SH" preflight)" "chưa xin quyền một lượt"
  echo "2026-12-05 01:00" > company/.jobs/.ae-blocked
  has "preflight: bị chặn" "$(bash "$SH" preflight)" "✗ claude chưa được điều khiển Chrome"
  has "tabsweep: bị chặn thì chỉ liệt kê" "$(IZI_TABSWEEP_DRY=0 bash "$SH" tabsweep tab.ops)" "tab.ops: tab còn sót 1000001 1000003"
  rm -f company/.jobs/.ae-blocked; echo "2026-12-05 01:05" > company/.jobs/.ae-granted
  has "preflight: đã xin" "$(bash "$SH" preflight)" "✓ đã xin quyền lúc 2026-12-05 01:05"
fi
has "dặn phiên con không dùng osascript" "$(grep -c 'KHÔNG dùng osascript' "$SH")" "1"

# --- sổ tay plugin ghi sẵn vào lời dặn phiên con ---
mkdir -p "$HOME/.claude/plugins/cache/m/izi-scout/0.2.3/skills/scout-playbook" "$HOME/.claude/plugins/cache/m/izi-scout/0.2.10/skills/scout-playbook" "$HOME/.claude/plugins/cache/n/izi-marketing/0.2.0/skills/mkt-playbook"
bash "$SH" run pb.ops apps/need "/izi-company:ops need" >/dev/null; sleep 1
out=$(cat "$(bash "$SH" ps | awk '/^pb.ops /{print $NF}')")
has "lời dặn có scout-playbook bản mới nhất" "$out" "scout-playbook=$HOME/.claude/plugins/cache/m/izi-scout/0.2.10/skills/scout-playbook"
has "lời dặn có mkt-playbook" "$out" "mkt-playbook=$HOME/.claude/plugins/cache/n/izi-marketing/0.2.0/skills/mkt-playbook"
hasnt "không lặp bản cũ" "$out" "0.2.3/skills/scout-playbook"

# --- secret-guard: secret-set qua clipboard/heredoc không bị chặn; Write/Edit vẫn chặn giá trị ---
[ -z "$(g '{"tool_name":"Bash","tool_input":{"command":"pbpaste | bash company/bin/company.sh secret-set POST_FOR_ME_API_KEY; pbcopy </dev/null"}}')" ] && ok || no "guard: cho pbpaste | secret-set"
[ -z "$(g '{"tool_name":"Bash","tool_input":{"command":"bash company/bin/company.sh secret-set CLOUDFLARE_API_TOKEN <<'"'"'EOF'"'"'\nabcdEFGH12345678\nEOF"}}')" ] && ok || no "guard: cho heredoc vào secret-set"
[ -z "$(g '{"tool_name":"Bash","tool_input":{"command":"bash /ws/company/bin/company.sh secret-set PLAY_SERVICE_ACCOUNT_JSON <<< \"$HOME/.izi-company/ws/keys/play.json\""}}')" ] && ok || no "guard: cho here-string đường dẫn khoá vào secret-set"
has "guard: vẫn chặn Write giá trị khoá vào CLAUDE.md" "$(g '{"tool_name":"Write","tool_input":{"file_path":"/w/apps/x/CLAUDE.md","content":"CLOUDFLARE_API_TOKEN=abcd1234efgh5678"}}')" '"deny"'
has "guard: vẫn chặn Edit giá trị khoá vào company/" "$(g '{"tool_name":"Edit","tool_input":{"file_path":"/w/company/OPS_LOG.md","old_string":"x","new_string":"REVENUECAT_SECRET_KEY: sk_live_abcdefgh"}}')" '"deny"'
[ -z "$(g '{"tool_name":"Write","tool_input":{"file_path":"/w/company/OPS_LOG.md","content":"| 2026-12-04 | ops | Post for Me | tạo POST_FOR_ME_API_KEY, lưu bằng secret-set | xong | - |"}}')" ] && ok || no "guard: cho ghi OPS_LOG chỉ có tên biến"

# ================= Nhân sự (HR): docs/hr/SPEC.md §7 =================
# --- init: company/hr/, STAFF.md, khoá CONFIG §4.6 (thêm khi thiếu, không đụng giá trị đã có) ---
[ -d company/hr ] && ok || no "init tạo company/hr/"
has "init: STAFF.md đầu bảng" "$(cat company/STAFF.md)" "| Mã | Vai | Tên | Plugin | Tuyển | REQ | Trạng thái | Việc | Đạt/Trượt | Ghi chú |"
printf 'STAFF_REPO_URL: https://example.invalid/giu-nguyen.git\n' > "$T/ws2/company/CONFIG.md"
( cd "$T/ws2" && bash "$T/plug/company.sh" init >/dev/null )
( cd "$T/ws2" && bash "$T/plug/company.sh" init >/dev/null )
c2=$(cat "$T/ws2/company/CONFIG.md")
has "init: giữ STAFF_REPO_URL đã có" "$c2" "STAFF_REPO_URL: https://example.invalid/giu-nguyen.git"
has "init: thêm HR_TỐI_ĐA_TUẦN" "$c2" "HR_TỐI_ĐA_TUẦN: 2  (số REQ tối đa được đưa lên G7 mỗi tuần)"
[ "$(grep -c '^STAFF_REPO_URL:' "$T/ws2/company/CONFIG.md")" = 1 ] && [ "$(grep -c '^HR_TỐI_ĐA_TUẦN:' "$T/ws2/company/CONFIG.md")" = 1 ] && ok || no "init lần hai không thêm khoá trùng"
rm -f "$T/ws2/company/CONFIG.md"; ( cd "$T/ws2" && bash "$T/plug/company.sh" init >/dev/null )
[ -f "$T/ws2/company/CONFIG.md" ] && no "init không tự tạo CONFIG.md" || ok
echo '| NV-009 | giu | x | izi-staff | 2026-12-01 | trực tiếp | nghỉ | 0 | 0/0 | |' >> "$T/ws2/company/STAFF.md"
( cd "$T/ws2" && bash "$T/plug/company.sh" init >/dev/null ); has "init không ghi đè STAFF.md" "$(cat "$T/ws2/company/STAFF.md")" "NV-009 | giu"

# --- staff add/list/kinds/set/result ---
has "staff list: chưa có" "$(bash "$SH" staff)" "(chưa có nhân viên"
[ -z "$(bash "$SH" staff kinds)" ] && ok || no "staff kinds rỗng khi chưa có nhân viên"
out=$(bash "$SH" staff add content-editor "Biên tập nội dung" trực tiếp "N3 geomsu-jlpt"); has "staff add: in" "$out" "ĐÃ THÊM: NV-001 content-editor"
grep -qF "| NV-001 | content-editor | Biên tập nội dung | izi-staff | $(date +%Y-%m-%d) | trực tiếp | thử việc | 0 | 0/0 | N3 geomsu-jlpt |" company/STAFF.md && ok || no "staff add: dòng đúng §4.1 ($(grep NV-001 company/STAFF.md))"
out=$(bash "$SH" staff add content-editor "Khác" 2>&1); rc=$?; [ $rc = 1 ] && ok || no "staff add vai đang làm trả 1 (đang $rc)"; has "staff add: trùng vai" "$out" "đã có NV-001"
out=$(bash "$SH" staff add qa "QA" 2>&1); rc=$?; [ $rc = 1 ] && ok || no "staff add vai trùng loại gốc trả 1"; has "staff add: trùng loại gốc" "$out" "trùng loại việc gốc"
out=$(bash "$SH" staff add company "x" 2>&1); has "staff add: company bị từ chối" "$out" "trùng loại việc gốc"
out=$(bash "$SH" staff add Bad_Vai "x" 2>&1); rc=$?; [ $rc = 1 ] && ok || no "staff add vai sai trả 1"; has "staff add: vai sai" "$out" "vai sai"
out=$(bash "$SH" staff add a "x" 2>&1); has "staff add: vai một ký tự sai" "$out" "vai sai"
out=$(bash "$SH" staff add translator "Dịch thuật" REQ-002 "ghi | chú"); has "staff add: NV-002" "$out" "ĐÃ THÊM: NV-002 translator"
grep -qF '| REQ-002 | thử việc | 0 | 0/0 | ghi / chú |' company/STAFF.md && ok || no "staff add: | trong ô thành /"
out=$(bash "$SH" staff list)
has "staff list: dòng gọn" "$out" "NV-001 content-editor (Biên tập nội dung) · thử việc · 0 việc · 0/0"
has "staff list: NV-002" "$out" "NV-002 translator (Dịch thuật) · thử việc · 0 việc · 0/0"
[ "$(bash "$SH" staff kinds | tr '\n' ' ')" = "content-editor translator " ] && ok || no "staff kinds: mỗi vai một dòng ($(bash "$SH" staff kinds | tr '\n' ' '))"
out=$(bash "$SH" staff result NV-002 đạt "làm tốt"); has "staff result đạt: chuyển chính thức" "$out" "CHÍNH THỨC: NV-002"
grep -qF '| NV-002 | translator | Dịch thuật | izi-staff |' company/STAFF.md && grep -qF '| chính thức | 1 | 1/0 | làm tốt |' company/STAFF.md && ok || no "staff result: cột 8–11 ($(grep NV-002 company/STAFF.md))"
out=$(bash "$SH" staff result NV-001 trượt); hasnt "staff result trượt lần 1: chưa đề xuất" "$out" "ĐỀ XUẤT"
has "staff result trượt lần 1: dòng mới" "$out" "NV-001 content-editor (Biên tập nội dung) · thử việc · 1 việc · 0/1"
out=$(bash "$SH" staff result NV-001 trượt); has "staff result trượt lần 2: ĐỀ XUẤT" "$out" "ĐỀ XUẤT: sửa JD hoặc cho nghỉ NV-001"
has "staff result: ghi chú giữ nguyên khi không truyền" "$(grep NV-001 company/STAFF.md)" "| 2 | 0/2 | N3 geomsu-jlpt |"
out=$(bash "$SH" staff result NV-002 trượt); hasnt "staff result: chính thức trượt không đề xuất" "$out" "ĐỀ XUẤT"
out=$(bash "$SH" staff result NV-001 xấu 2>&1); rc=$?; [ $rc = 1 ] && ok || no "staff result kết quả sai trả 1"
out=$(bash "$SH" staff result NV-099 đạt 2>&1); rc=$?; [ $rc = 1 ] && ok || no "staff result NV lạ trả 1"; has "staff result: NV lạ" "$out" "không có NV-099"
out=$(bash "$SH" staff set NV-002 tạm nghỉ); has "staff set: in dòng mới" "$out" "NV-002 translator (Dịch thuật) · tạm nghỉ · 2 việc · 1/1"
out=$(bash "$SH" staff set NV-002 nghỉ việc 2>&1); rc=$?; [ $rc = 1 ] && ok || no "staff set trạng thái sai trả 1"
[ "$(bash "$SH" staff kinds)" = "content-editor" ] && ok || no "staff kinds: chỉ vai đang làm"
ls company/.STAFF.md.tmp.* >/dev/null 2>&1 && no "staff không để lại file tạm" || ok
has "usage: staff, hire" "$(bash "$SH" nope 2>&1)" "company.sh hire REQ-<nnn> [--dry-run]"
has "usage: staff" "$(bash "$SH" nope 2>&1)" "company.sh staff [list|kinds]"

# --- loại việc động: hr + vai nhân viên đang làm ---
out=$(FAKE_SLEEP=3 bash "$SH" run demo.content-editor apps/demo "/izi-staff:content-editor thử"); has "run: vai nhân viên đang làm" "$out" "ĐÃ MỞ: demo.content-editor"
out=$(bash "$SH" live); has "live: việc nhân viên" "$out" "demo.content-editor · đã chạy"
hasnt "live: việc nhân viên không lấy STATE qa/" "$out" "trạng thái: STATUS"
out=$(bash "$SH" msg demo.content-editor next "làm 20 mục"); has "msg: việc nhân viên hợp lệ" "$out" "ĐÃ GHI LỜI DẶN"
wait_for 6 not_alive demo.content-editor
has "việc nhân viên chạy đúng prompt" "$(cat company/runs/*/demo.content-editor-*.log)" "-p /izi-staff:content-editor thử"
out=$(bash "$SH" run demo.translator apps/demo x 2>&1); rc=$?; [ $rc = 1 ] && ok || no "run: vai tạm nghỉ trả 1"
has "run: lỗi liệt kê cả vai nhân viên" "$out" "|brand|hr|store> hoặc vai nhân viên <app>.<content-editor>"
bash "$SH" staff set NV-001 nghỉ >/dev/null
out=$(bash "$SH" run demo.content-editor apps/demo x 2>&1); rc=$?; [ $rc = 1 ] && ok || no "run: vai nghỉ bị từ chối (đang $rc)"; has "run: vai nghỉ" "$out" "tên việc sai"
out=$(bash "$SH" run company.hr . "/izi-company:hr need \"biên tập N3\" --app demo"); has "run: company.hr" "$out" "ĐÃ MỞ: company.hr"
[ "$(jf company.hr dir)" = "$T/ws" ] && ok || no "company.hr chạy ở gốc workspace"
FAKE_SLEEP=3 bash "$SH" run demo.build apps/demo "/izi-team:team" >/dev/null
out=$(bash "$SH" run demo.hr apps/demo x); has "run: hr không tính việc nặng" "$out" "ĐÃ MỞ: demo.hr"
wait_for 6 not_alive demo.build; wait_for 5 not_alive company.hr; wait_for 5 not_alive demo.hr

# --- status: khối NHÂN SỰ, REQ mở, handoff STAFF-<vai>.md ---
bash "$SH" staff set NV-001 thử việc >/dev/null
mkdir -p company/hr
printf '# REQ-004 Biên tập nội dung (content-editor) — 2026-12-05\nTrạng thái: chờ G7\nLoại: tuyển mới            (hoặc: sửa NV-001)\nNguồn: H-014 mục 2 · App: need · G7: G7-003\nVai: content-editor\n\n## Lịch sử\n- x\n' > company/hr/REQ-004.md
printf '# REQ-003 x\nTrạng thái: đã tuyển NV-001\nVai: content-editor\n' > company/hr/REQ-003.md
printf '# REQ-001 x\nTrạng thái: phỏng vấn\nVai: researcher\nNguồn: H-1\n' > company/hr/REQ-001.md
out=$(bash "$SH" status)
has "status: khối NHÂN SỰ" "$out" "== NHÂN SỰ company/STAFF.md"
has "status: đếm người" "$out" "    1 người: 1 thử việc · 0 chính thức · 1 tạm nghỉ"
has "status: NV đang làm" "$out" "    NV-001 content-editor (Biên tập nội dung) · thử việc · 2 việc · 0/2"
hasnt "status: NV tạm nghỉ không liệt kê" "$out" "    NV-002"
has "status: REQ chờ G7" "$out" "    REQ mở: REQ-004 content-editor chờ G7 (G7-003)"
has "status: REQ đang phỏng vấn" "$out" "    REQ mở: REQ-001 researcher phỏng vấn"
hasnt "status: REQ đã kết thúc không in" "$out" "REQ-003"
st=$(bash "$SH" status --stable)
has "stable: REQ chờ G7 vẫn in" "$st" "REQ mở: REQ-004 content-editor chờ G7 (G7-003)"
hasnt "stable: REQ trong tay HR không in" "$st" "REQ-001"
hasnt "stable: không in số việc" "$st" "2 việc"
s1=$(bash "$SH" status --stable); bash "$SH" staff result NV-001 trượt >/dev/null; s2=$(bash "$SH" status --stable)
[ "$s1" = "$s2" ] && ok || no "stable: đổi số việc không làm đổi ảnh chụp"
printf '# Biên tập nội dung (content-editor) — need\nTrạng thái: vướng QUYẾT\nKết quả: 18/20 mục, 2 mục chờ quyết\nLần cuối: 2026-12-05 10:00 · việc need.content-editor · thử\n\n## Chi tiết\n- Lý do: không phải câu hỏi\n\n## Cần CEO quyết\nLý do: app chưa có đường nhập lô — chọn cách nhập\nPhương án: a) dev thêm script · b) web admin\n' > apps/need/handoff/STAFF-content-editor.md
out=$(bash "$SH" status)
has "app_brief: dòng nhân viên" "$out" "    content-editor: vướng QUYẾT · 18/20 mục, 2 mục chờ quyết"
has "app_brief: nhân viên QUYẾT" "$out" "    content-editor QUYẾT: app chưa có đường nhập lô — chọn cách nhập"
st=$(bash "$SH" status --stable)
has "stable: vẫn in nhân viên QUYẾT" "$st" "    content-editor QUYẾT: app chưa có đường nhập lô"
hasnt "stable: không in Kết quả" "$st" "18/20"
has "digest: nhân viên QUYẾT" "$(bash "$SH" digest need)" "content-editor QUYẾT: app chưa có đường nhập lô"
printf '# x\nTrạng thái: xong\nKết quả: 20 mục\n' > apps/need/handoff/STAFF-content-editor.md
hasnt "nhân viên xong: không QUYẾT" "$(bash "$SH" status)" "content-editor QUYẾT"
mkdir -p company/hr/out; printf '# x\nTrạng thái: vướng TAY\nKết quả: chờ đăng nhập\n' > company/hr/out/STAFF-translator.md
has "status: handoff cấp công ty" "$(bash "$SH" status)" "    translator: vướng TAY · chờ đăng nhập"
rm -rf company/hr/out apps/need/handoff/STAFF-content-editor.md company/hr/REQ-001.md company/hr/REQ-003.md company/hr/REQ-004.md

# --- preflight: izi-staff không chặn ---
has "preflight: thiếu izi-staff" "$(bash "$SH" preflight)" "thiếu plugin izi-staff: /plugin install izi-staff@izi-company"
has "preflight: có izi-staff" "$(FAKE_PLUGIN_LIST='izi-staff@izi-company 0.1.0' bash "$SH" preflight)" "✓ izi-staff"

# --- hire: repo bare cục bộ, gh giả, claude giả (không mạng, không GitHub, không plugin thật) ---
export GIT_CONFIG_NOSYSTEM=1
SR="$T/staff-origin.git"; git init -q --bare --initial-branch=main "$SR"
git clone -q "$SR" "$T/seed" 2>/dev/null
mkdir -p "$T/seed/.claude-plugin" "$T/seed/plugins/izi-staff/.claude-plugin"
cat > "$T/seed/.claude-plugin/marketplace.json" <<'EOF'
{
  "name": "izi-company",
  "plugins": [
    {
      "name": "izi-company",
      "source": "./plugins/izi-company",
      "version": "0.3.0",
      "category": "productivity"
    },
    {
      "name": "izi-staff",
      "source": "./plugins/izi-staff",
      "description": "Nhân viên agent",
      "version": "0.1.0",
      "category": "productivity"
    }
  ]
}
EOF
printf '{\n  "name": "izi-staff",\n  "version": "0.1.0",\n  "description": "Nhân viên agent"\n}\n' > "$T/seed/plugins/izi-staff/.claude-plugin/plugin.json"
printf '# Nhân viên izi-staff\n\n| Vai | Tên | Tuyển | REQ | Workspace | Mô tả ngắn |\n|---|---|---|---|---|---|\n| content-editor | Biên tập nội dung | 2026-12-05 | trực tiếp | company1 | Biên tập nội dung |\n\nKhông sửa tay.\n' > "$T/seed/plugins/izi-staff/ROSTER.md"
( cd "$T/seed" && git add -A && git -c user.name=t -c user.email=t@t.invalid commit -qm seed && git push -q origin main ) 2>/dev/null
# gh giả: pr create in URL; pr merge = đẩy nhánh lên main (fast-forward) để lần chạy sau thấy code đã ở main; nhánh vẫn còn
cat > "$T/bin/gh" <<'EOF'
#!/bin/bash
echo "$*" >> "$FAKE_GH_LOG"
[ -n "${FAKE_GH_FAIL:-}" ] && [ "$2" = "$FAKE_GH_FAIL" ] && exit 1
case "$1 $2" in
  "pr create") echo "https://github.example/o/r/pull/$(( $(grep -c '^pr create' "$FAKE_GH_LOG") + 11 ))" ;;
  "pr merge") git push -q origin HEAD:main ;;
  "pr view") exit 1 ;;
esac
EOF
chmod +x "$T/bin/gh"
export IZI_GH="$T/bin/gh" FAKE_GH_LOG="$T/gh.log" IZI_STAFF_REPO="$T/hr-repo"
printf 'STAFF_REPO_URL: %s  (repo chứa plugins/izi-staff)\n' "$SR" >> company/CONFIG.md
# mkreq <nnn> <vai> <trạng thái> <loại> <tools>
mkreq() {
  mkdir -p "company/hr/REQ-$1"
  printf '# REQ-%s Soát chính tả (%s) — 2026-12-05\nTrạng thái: %s\nLoại: %s            (hoặc: sửa NV-001)\nNguồn: H-014 mục 2 · App: demo · G7: G7-%s\nVai: %s\nTên: Soát chính tả\nModel: claude-opus-5-5\nKết luận: ĐỀ XUẤT TUYỂN\n\n## Nhu cầu\nSoát chính tả lô nội dung của demo.\n\n## Lịch sử\n- 2026-12-05 10:20 HR mở REQ\n\n' "$1" "$2" "$3" "$4" "$1" "$2" > "company/hr/REQ-$1.md"
  printf -- '---\nname: %s\ndescription: Soát chính tả của izi-company — đọc lô nội dung, ghi cờ lỗi. Do skill /izi-staff:%s giao.\ntools: %s\nmodel: claude-opus-5-5\neffort: high\n---\n\n1. Bạn là Soát chính tả của izi-company. KHÔNG hỏi ai.\n' "$2" "$2" "$5" > "company/hr/REQ-$1/agent.md"
  printf -- '---\nname: %s\ndescription: Soát chính tả — giao agent izi-staff:%s.\n---\n\nIn KẾT QUẢ: …\n' "$2" "$2" > "company/hr/REQ-$1/SKILL.md"
}
remote_has() { git --git-dir="$SR" rev-parse -q --verify "refs/heads/$1" >/dev/null; }
main_ver() { git --git-dir="$SR" show "main:$1" | python3 -c 'import json,sys
d=json.load(sys.stdin); print(d["version"] if "version" in d else [p["version"] for p in d["plugins"] if p["name"]=="izi-staff"][0])'; }
mkreq 005 proof-reader "chờ G7" "tuyển mới" "Read, Grep"
out=$(bash "$SH" hire REQ-005); rc=$?; [ $rc = 3 ] && ok || no "hire REQ chưa duyệt trả 3 (đang $rc)"; has "hire: chưa duyệt" "$out" "CHƯA DUYỆT: REQ-005"
out=$(bash "$SH" hire REQ-999 2>&1); rc=$?; [ $rc = 1 ] && ok || no "hire REQ không có trả 1"
mkreq 006 proof-reader duyệt "tuyển mới" "Read, Grep, Agent"
out=$(bash "$SH" hire REQ-006); rc=$?; [ $rc = 5 ] && ok || no "hire tools có Agent trả 5 (đang $rc: $out)"; has "hire: Agent bị từ chối" "$out" "tools có Agent"
mkreq 006 proof-reader duyệt "tuyển mới" "Read, mcp__plane__create_issue"
out=$(bash "$SH" hire REQ-006); rc=$?; [ $rc = 5 ] && ok || no "hire tool ngoài tập trả 5"; has "hire: tool ngoài tập" "$out" "mcp__plane__create_issue"
mkreq 006 proof-reader duyệt "tuyển mới" "Read"; sed -i.bak 's/^name: .*/name: khac/' company/hr/REQ-006/agent.md
out=$(bash "$SH" hire REQ-006); rc=$?; [ $rc = 5 ] && ok || no "hire name khác vai trả 5"; has "hire: name khác vai" "$out" "name 'khac' khác vai 'proof-reader'"
mkreq 006 qa duyệt "tuyển mới" "Read"
out=$(bash "$SH" hire REQ-006); rc=$?; [ $rc = 5 ] && ok || no "hire vai trùng loại gốc trả 5"
mkreq 006 content-editor duyệt "tuyển mới" "Read"
out=$(bash "$SH" hire REQ-006); rc=$?; [ $rc = 5 ] && ok || no "hire tuyển mới vai đã có trả 5 (đang $rc: $out)"
rm -rf company/hr/REQ-006 company/hr/REQ-006.md
[ -e "$SR/refs/heads/hr" ] && no "hire bị từ chối không được push" || ok
[ ! -s "$T/gh.log" ] && ok || no "hire bị từ chối không gọi gh"
# --dry-run: chuẩn bị nhánh, tăng version, không commit/push/cài
mkreq 007 proof-reader duyệt "tuyển mới" "Read, Glob, Grep, Bash, Write, mcp__claude-in-chrome__navigate"
: > "$FAKE_PLUGIN_LOG"
out=$(bash "$SH" hire REQ-007 --dry-run); rc=$?; [ $rc = 0 ] && ok || no "hire --dry-run trả 0 (đang $rc: $out)"
has "dry-run: version mới" "$out" "izi-staff 0.1.1"
has "dry-run: liệt kê file" "$out" "plugins/izi-staff/"
remote_has hr/REQ-007 && no "dry-run không push" || ok
[ "$(git -C "$T/hr-repo" rev-parse HEAD)" = "$(git --git-dir="$SR" rev-parse main)" ] && ok || no "dry-run không commit"
[ ! -s "$T/gh.log" ] && ok || no "dry-run không gọi gh"
has "dry-run: chạy plugin validate" "$(cat "$FAKE_PLUGIN_LOG")" "plugin validate plugins/izi-staff cwd=$T/hr-repo"
hasnt "dry-run: không cài" "$(cat "$FAKE_PLUGIN_LOG")" "install"
has "dry-run: REQ vẫn duyệt" "$(cat company/hr/REQ-007.md)" "Trạng thái: duyệt"
hasnt "dry-run: chưa ghi STAFF" "$(cat company/STAFF.md)" "proof-reader"
out=$(FAKE_PLUGIN_FAIL=validate bash "$SH" hire REQ-007); rc=$?; [ $rc = 5 ] && ok || no "hire plugin validate lỗi trả 5 (đang $rc)"
remote_has hr/REQ-007 && no "validate lỗi không push" || ok
# trọn vòng
: > "$FAKE_PLUGIN_LOG"
out=$(bash "$SH" hire REQ-007); rc=$?; [ $rc = 0 ] && ok || no "hire trọn vòng trả 0 (đang $rc: $out)"
has "hire: dòng cuối" "$(printf '%s' "$out" | tail -1)" "ĐÃ TUYỂN: NV-003 proof-reader · izi-staff 0.1.1 · PR #12"
remote_has hr/REQ-007 && ok || no "hire: nhánh hr/REQ-007 có trên remote"
[ "$(main_ver plugins/izi-staff/.claude-plugin/plugin.json)" = 0.1.1 ] && ok || no "hire: plugin.json lên 0.1.1"
[ "$(main_ver .claude-plugin/marketplace.json)" = 0.1.1 ] && ok || no "hire: marketplace.json lên 0.1.1"
has "hire: marketplace giữ thụt lề 2" "$(git --git-dir="$SR" show main:.claude-plugin/marketplace.json)" $'\n      "version": "0.1.1",'
has "hire: marketplace giữ mục izi-company" "$(git --git-dir="$SR" show main:.claude-plugin/marketplace.json)" '"version": "0.3.0"'
has "hire: chép agent" "$(git --git-dir="$SR" show main:plugins/izi-staff/agents/proof-reader.md)" "name: proof-reader"
has "hire: chép skill" "$(git --git-dir="$SR" show main:plugins/izi-staff/skills/proof-reader/SKILL.md)" "name: proof-reader"
ro=$(git --git-dir="$SR" show main:plugins/izi-staff/ROSTER.md)
has "hire: ROSTER thêm dòng" "$ro" "| proof-reader | Soát chính tả | $(date +%Y-%m-%d) | REQ-007 | ws | Soát chính tả của izi-company |"
has "hire: ROSTER giữ dòng cũ" "$ro" "| content-editor | Biên tập nội dung |"
has "hire: ROSTER giữ chữ sau bảng" "$ro" "Không sửa tay."
cm=$(git --git-dir="$SR" log -1 --format=%B hr/REQ-007)
has "hire: commit message" "$cm" "izi-staff 0.1.1: tuyển proof-reader (REQ-007, G7-007)"
has "hire: commit Co-Authored-By" "$cm" "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
gl=$(cat "$T/gh.log")
has "hire: gh pr create" "$gl" "pr create --base main --head hr/REQ-007 --title izi-staff 0.1.1: tuyển proof-reader (REQ-007, G7-007) --body"
has "hire: gh pr merge" "$gl" "pr merge --squash --delete-branch 12"
pl=$(cat "$FAKE_PLUGIN_LOG")
has "hire: marketplace update" "$pl" "plugin marketplace update izi-company"
has "hire: plugin list" "$pl" "plugin list"
has "hire: chưa có izi-staff thì install" "$pl" "plugin install izi-staff@izi-company"
has "hire: STAFF có NV mới" "$(grep NV-003 company/STAFF.md)" "| NV-003 | proof-reader | Soát chính tả | izi-staff | $(date +%Y-%m-%d) | REQ-007 | thử việc | 0 | 0/0 | G7-007 · demo |"
has "hire: REQ đã tuyển" "$(cat company/hr/REQ-007.md)" "Trạng thái: đã tuyển NV-003"
has "hire: REQ Lịch sử" "$(sed -n '/^## Lịch sử/,$p' company/hr/REQ-007.md)" "hire: izi-staff 0.1.1 · PR #12 · NV-003 proof-reader"
has "hire: vai mới thành loại việc" "$(bash "$SH" staff kinds)" "proof-reader"
out=$(bash "$SH" hire REQ-007); rc=$?; [ $rc = 3 ] && ok || no "hire REQ đã tuyển trả 3 (đang $rc)"
# lỗi cài → 6, code đã trên main; chạy lại không push/PR lại, dùng update khi plugin đã có
mkreq 008 spell-checker duyệt "tuyển mới" "Read, Grep"
out=$(FAKE_PLUGIN_FAIL=install bash "$SH" hire REQ-008); rc=$?; [ $rc = 6 ] && ok || no "hire lỗi cài trả 6 (đang $rc: $out)"
has "hire: LỖI CÀI" "$(printf '%s' "$out" | tail -1)" "LỖI CÀI: claude plugin install izi-staff@izi-company"
[ "$(main_ver plugins/izi-staff/.claude-plugin/plugin.json)" = 0.1.2 ] && ok || no "hire lỗi cài: code đã trên main 0.1.2"
has "hire lỗi cài: REQ giữ duyệt" "$(cat company/hr/REQ-008.md)" "Trạng thái: duyệt"
hasnt "hire lỗi cài: chưa ghi STAFF" "$(cat company/STAFF.md)" "spell-checker"
n1=$(grep -c '^pr create' "$T/gh.log"); h1=$(git --git-dir="$SR" rev-parse main)
: > "$FAKE_PLUGIN_LOG"
out=$(FAKE_PLUGIN_LIST='izi-staff@izi-company 0.1.1' bash "$SH" hire REQ-008 2>&1); rc=$?; [ $rc = 0 ] && ok || no "hire chạy lại sau lỗi cài trả 0 (đang $rc: $out)"
has "hire chạy lại: báo bỏ qua bước 3–7" "$out" "đã có trên main: spell-checker (REQ-008) izi-staff 0.1.2"
has "hire chạy lại: dòng cuối" "$(printf '%s' "$out" | tail -1)" "ĐÃ TUYỂN: NV-004 spell-checker · izi-staff 0.1.2 · PR #13"
[ "$(grep -c '^pr create' "$T/gh.log")" = "$n1" ] && ok || no "hire chạy lại: không mở PR lại"
[ "$(git --git-dir="$SR" rev-parse main)" = "$h1" ] && ok || no "hire chạy lại: không push lên main lại"
has "hire chạy lại: plugin đã có thì update" "$(cat "$FAKE_PLUGIN_LOG")" "plugin update izi-staff@izi-company"
hasnt "hire chạy lại: không install" "$(cat "$FAKE_PLUGIN_LOG")" "plugin install"
[ "$(grep -c 'spell-checker' company/STAFF.md)" = 1 ] && ok || no "hire chạy lại: STAFF một dòng"
# lỗi git (merge) → 4, REQ giữ duyệt
mkreq 009 fact-checker duyệt "tuyển mới" "Read"
out=$(FAKE_GH_FAIL=merge bash "$SH" hire REQ-009); rc=$?; [ $rc = 4 ] && ok || no "hire lỗi merge trả 4 (đang $rc: $out)"
has "hire: LỖI GIT" "$(printf '%s' "$out" | tail -1)" "LỖI GIT: gh pr merge"
has "hire lỗi git: REQ giữ duyệt" "$(cat company/hr/REQ-009.md)" "Trạng thái: duyệt"
# sửa NV: ghi đè agent, không thêm dòng STAFF
mkreq 010 proof-reader duyệt "sửa NV-003" "Read, Grep, WebFetch"
out=$(bash "$SH" hire REQ-010); rc=$?; [ $rc = 0 ] && ok || no "hire sửa trả 0 (đang $rc: $out)"
has "hire sửa: dòng cuối" "$(printf '%s' "$out" | tail -1)" "ĐÃ SỬA: NV-003 proof-reader · izi-staff "
has "hire sửa: commit" "$(git --git-dir="$SR" log -1 --format=%B hr/REQ-010)" ": sửa proof-reader (REQ-010, G7-010)"
has "hire sửa: agent mới trên main" "$(git --git-dir="$SR" show main:plugins/izi-staff/agents/proof-reader.md)" "WebFetch"
[ "$(grep -c '| proof-reader |' company/STAFF.md)" = 1 ] && ok || no "hire sửa: không thêm dòng STAFF"
has "hire sửa: ghi chú NV" "$(grep NV-003 company/STAFF.md)" "sửa theo REQ-010"
[ "$(git --git-dir="$SR" show main:plugins/izi-staff/ROSTER.md | grep -c '| proof-reader |')" = 1 ] && ok || no "hire sửa: ROSTER cập nhật đúng một dòng"
mkreq 011 proof-reader duyệt "sửa NV-001" "Read"
out=$(bash "$SH" hire REQ-011); rc=$?; [ $rc = 5 ] && ok || no "hire sửa NV khác vai trả 5 (đang $rc)"
unset IZI_GH FAKE_GH_LOG IZI_STAFF_REPO GIT_CONFIG_NOSYSTEM
sed -i.bak '/^STAFF_REPO_URL:/d' company/CONFIG.md


# ================= Trụ sở điều khiển — lõi (docs/hq/CONTROL-SPEC.md §2.1, §2.5) =================
# --- lệnh lạ, mảng giả cs-zz.sh: ext_<lệnh>, ontick_*, hàm dùng chung ---
out=$(bash "$SH" khonglenhnao 2>&1); rc=$?; [ $rc = 1 ] && ok || no "lệnh lạ không có ext_ trả 1 (đang $rc)"
has "lệnh lạ: in cách dùng" "$out" "company.sh hq start|stop|status|open|url|serve"
has "lệnh lạ: dòng mảng" "$out" "mảng: "
PX="$T/plugx"; mkdir -p "$PX"; cp "$SH" "$PX/company.sh"
cat > "$PX/cs-zz.sh" <<'ZZ'
# mảng giả cho test lõi: chỉ định nghĩa hàm
ext_zz() { echo "zz: $*"; return 6; }
ext_zz_top() { echo "zz-top: $*"; }
ext_zz_cell() { md_cell_set "$@"; }
ext_zz_get() { md_cell_get "$@"; }
ext_zz_order() { order_add "$@"; }
ext_zz_dec() { decision "$@"; }
ext_zz_log() { state_log "$*"; }
ext_zz_lab() { lab_of_track "$1"; }
ext_zz_app() { app_dir "$1"; }
ext_zz_busy() { job_busy "$@"; }
ext_zz_paused() { paused_note; }
ontick_zz() { echo "móc zz chạy"; echo x >> "$J/zz-ticks"; }
ontick_zzbad() { echo "móc hỏng"; exit 7; }
ZZ
ZSH="$PX/company.sh"
out=$(bash "$ZSH" zz a "b c"); rc=$?; has "ext: gọi ext_zz kèm đối số" "$out" "zz: a b c"; [ $rc = 6 ] && ok || no "ext: trả đúng mã của hàm mảng (đang $rc)"
has "ext: dấu - thành _" "$(bash "$ZSH" zz-top x)" "zz-top: x"
out=$(bash "$ZSH" khonglenhnao 2>&1); rc=$?; [ $rc = 1 ] && ok || no "có mảng mà lệnh lạ vẫn trả 1"
has "usage liệt kê lệnh mảng" "$out" "mảng: zz zz-app zz-busy zz-cell"
# móc tick: chạy cả khi không có gì đổi, móc lỗi không làm tick lỗi
rm -rf "$JJ/.tick.lock" "$JJ/zz-ticks"
bash "$ZSH" tick >/dev/null 2>&1; rm -f "$JJ/zz-ticks"
out=$(bash "$ZSH" tick 2>&1); rc=$?; [ $rc = 0 ] && ok || no "tick có móc lỗi vẫn trả 0 (đang $rc)"
has "tick: gọi ontick_zz" "$out" "móc zz chạy"
has "tick: đầu ra móc hỏng vẫn vào log" "$out" "móc hỏng"
has "tick: báo móc lỗi" "$out" "móc ontick_zzbad lỗi (mã 7)"
[ "$(grep -c x "$JJ/zz-ticks" 2>/dev/null)" = 1 ] && ok || no "tick: móc chạy đúng một lần"
[ -d "$JJ/.tick.lock" ] && no "tick có móc vẫn gỡ khoá" || ok
sed -i.bak 's/^STATUS: RUNNING/STATUS: PAUSED/' company/STATE.md
out=$(bash "$ZSH" tick 2>&1); has "tick PAUSED vẫn gọi móc" "$out" "móc zz chạy"; has "tick PAUSED" "$out" "PAUSED"
has "paused_note khi PAUSED" "$(bash "$ZSH" zz-paused)" "(công ty đang tạm dừng — việc này vẫn chạy vì anh mở)"
sed -i.bak 's/^STATUS: PAUSED/STATUS: RUNNING/' company/STATE.md
[ -z "$(bash "$ZSH" zz-paused)" ] && ok || no "paused_note khi chạy thì im"
# md_cell_set / md_cell_get
cat > "$T/feat.md" <<'MD'
# Tính năng

| ID | Pri | Wave | Comp | Status | Title |
|---|---|---|---|---|---|
| FEAT-000 | must | B0 | all | merged (abc) | nền |
| FEAT-001 |  must | B1 | m | in_progress | a \| b |

## Ghi chú
| ID | Status |
|---|---|
| FEAT-001 | khác |
MD
cp "$T/feat.md" "$T/feat.orig"
has "md_cell_get: đọc ô merged (abc)" "$(bash "$ZSH" zz-get "$T/feat.md" FEAT-000 Status)" "merged (abc)"
bash "$ZSH" zz-cell "$T/feat.md" FEAT-001 Status "merged (def)"; rc=$?; [ $rc = 0 ] && ok || no "md_cell_set trả 0 (đang $rc)"
grep -qxF '| FEAT-001 |  must | B1 | m | merged (def) | a \| b |' "$T/feat.md" && ok || no "md_cell_set: chỉ đổi đúng ô, giữ ô có \\| ($(grep 'FEAT-001 |  must' "$T/feat.md"))"
[ "$(diff "$T/feat.orig" "$T/feat.md" | grep -c '^[<>]')" = 2 ] && ok || no "md_cell_set: chỉ đổi một dòng"
grep -qxF '| FEAT-001 | khác |' "$T/feat.md" && ok || no "md_cell_set: không đụng bảng thứ hai"
has "md_cell_get sau khi sửa" "$(bash "$ZSH" zz-get "$T/feat.md" FEAT-001 Status)" "merged (def)"
bash "$ZSH" zz-cell "$T/feat.md" FEAT-001 Title 'x | y'; grep -q '| merged (def) | x / y |$' "$T/feat.md" && ok || no "md_cell_set: | trong giá trị thành /"
bash "$ZSH" zz-cell "$T/feat.md" FEAT-999 Status x; rc=$?; [ $rc = 1 ] && ok || no "md_cell_set ID không có trả 1 (đang $rc)"
bash "$ZSH" zz-cell "$T/feat.md" FEAT-001 Nope x; rc=$?; [ $rc = 1 ] && ok || no "md_cell_set cột không có trả 1 (đang $rc)"
bash "$ZSH" zz-get "$T/feat.md" FEAT-999 Status >/dev/null; rc=$?; [ $rc = 1 ] && ok || no "md_cell_get ID không có trả 1"
ls "$T"/.feat.md.tmp.* >/dev/null 2>&1 && no "md_cell_set không để lại file tạm" || ok
# order_add: số tăng, khối trên cùng
n1=$(bash "$ZSH" zz-order demo.qa "lời dặn một"); n2=$(bash "$ZSH" zz-order demo.qa "lời dặn hai")
case "$n1" in O-[0-9]*) ok ;; *) no "order_add in O-<n> (đang '$n1')" ;; esac
[ "${n2#O-}" = $(( ${n1#O-} + 1 )) ] && ok || no "order_add tăng số ($n1 → $n2)"
grep -E '^### ' company/ORDERS.md | head -1 | grep -qE "^### $n2 \[MỞ\] demo\.qa — [0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}$" && ok || no "order_add: khối mới trên cùng"
out=$(bash "$SH" msg demo.review next "qua msg"); has "msg next vẫn dùng order_add" "$out" "ĐÃ GHI LỜI DẶN O-$(( ${n2#O-} + 1 )) cho lượt sau"
# decision: thoát |, cắt 160 ký tự
bash "$ZSH" zz-dec anh demo "mkt approve V-1 | V-2" "qua Trụ sở"
has "decision: thoát |" "$(cat company/DECISIONS.md)" "| $(date +%Y-%m-%d) | anh | demo | mkt approve V-1 / V-2 | qua Trụ sở | |"
bash "$ZSH" zz-dec anh - "$(python3 -c 'print("ê"*200)')" "dài"
[ "$(tail -1 company/DECISIONS.md | python3 -c 'import sys;print(sys.stdin.read().split("|")[4].strip().count("ê"))')" = 160 ] && ok || no "decision: cắt việc ≤160 ký tự"
# state_log: vào cuối ## Nhật ký (không phải cuối file)
printf 'STATUS: RUNNING\n\n## Nhật ký\n- 12-01 10:00 cũ\n\n## Việc kế tiếp\n- x\n' > company/STATE.md
bash "$ZSH" zz-log "anh mở lab.scout qua Trụ sở"
[ "$(sed -n 5p company/STATE.md | sed -E 's/^- [0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2} //')" = "anh mở lab.scout qua Trụ sở" ] && ok || no "state_log: dòng mới ngay sau dòng nhật ký cuối"
[ "$(tail -1 company/STATE.md)" = "- x" ] && ok || no "state_log: giữ mục sau"
printf 'STATUS: RUNNING\n' > company/STATE.md; bash "$ZSH" zz-log "lần đầu"
has "state_log: tạo mục Nhật ký khi thiếu" "$(cat company/STATE.md)" "## Nhật ký"
# lab_of_track / app_dir / job_busy
mkdir -p lab-ads/scout lab-x/scout; printf 'TRACK: vn  (chú thích)\n' > lab-x/scout/CONFIG.md
printf 'TRACK: sub, ads\n' >> company/CONFIG.md
has "lab_of_track: tên lab" "$(bash "$ZSH" zz-lab lab-x)" "lab-x"
has "lab_of_track: lab-<track>" "$(bash "$ZSH" zz-lab ads)" "lab-ads"
has "lab_of_track: TRACK của lab" "$(bash "$ZSH" zz-lab vn)" "lab-x"
has "lab_of_track: lab chung theo TRACK công ty" "$(bash "$ZSH" zz-lab sub)" "lab"
out=$(bash "$ZSH" zz-lab zz); rc=$?; [ $rc = 1 ] && ok || no "lab_of_track không có trả 1"; has "lab_of_track: lý do" "$out" "không có lab cho track zz — tạo lab-zz/ bằng /company-setup check"
rm -rf lab-ads lab-x; sed -i.bak '/^TRACK:/d' company/CONFIG.md
[ "$(bash "$ZSH" zz-app demo)" = "$T/ws/apps/demo" ] && ok || no "app_dir: thư mục tuyệt đối"
bash "$ZSH" zz-app nope >/dev/null; [ $? = 1 ] && ok || no "app_dir: app lạ trả 1"
bash "$ZSH" zz-busy nope.qa demo.review; [ $? = 1 ] && ok || no "job_busy: không việc nào chạy trả 1"
FAKE_SLEEP=3 bash "$SH" run demo.review apps/demo x >/dev/null
bash "$ZSH" zz-busy nope.qa demo.review; [ $? = 0 ] && ok || no "job_busy: có việc đang chạy trả 0"
# --- count_col: ô trạng thái kèm mã commit `merged (abc)` vẫn đếm là merged ---
echo '| FEAT-003 | must | B1 | m | merged (758fc9e) | n | - | dev |' >> apps/demo/qa/FEATURES.md
echo '| FEAT-004 | must | B1 | m | **Merged** | n | - | dev |' >> apps/demo/qa/FEATURES.md
has "status: đếm merged (hash)" "$(bash "$SH" status)" "tính năng: 3 merged / 1 đang làm / 1 chờ"
# --- loại việc nhẹ store: STATE ở qa/, không bị MAX_BUILDS chặn ---
FAKE_SLEEP=3 bash "$SH" run demo.build apps/demo "/izi-team:team" >/dev/null
out=$(bash "$SH" run demo.store apps/demo "chỉ kiểm store"); has "run: store là việc nhẹ" "$out" "ĐÃ MỞ: demo.store"
has "live: store đọc STATE qa/" "$(bash "$SH" live)" "trạng thái: STATUS"
wait_for 6 not_alive demo.build; wait_for 5 not_alive demo.store; wait_for 5 not_alive demo.review
# --- init chép hq_*.py (trừ hq_mock.py), cs-*.sh, hq-ui/ ---
echo '# zz' > "$T/plug/hq_zz.py"; echo '# mock' > "$T/plug/hq_mock.py"; echo 'ext_q() { :; }' > "$T/plug/cs-q.sh"
mkdir -p "$T/plug/hq-ui"; echo '/* core */' > "$T/plug/hq-ui/core.js"; echo '/* cũ */' > "$T/plug/hq-ui/old.js"; echo 'body{}' > "$T/plug/hq-ui/app.css"
( cd "$T/ws2" && bash "$T/plug/company.sh" init >/dev/null )
[ -f "$T/ws2/company/bin/hq_zz.py" ] && ok || no "init chép hq_*.py"
[ -f "$T/ws2/company/bin/hq_mock.py" ] && no "init không chép hq_mock.py" || ok
[ -f "$T/ws2/company/bin/cs-q.sh" ] && ok || no "init chép cs-*.sh"
[ -f "$T/ws2/company/bin/hq-ui/core.js" ] && [ -f "$T/ws2/company/bin/hq-ui/app.css" ] && ok || no "init chép hq-ui/"
rm -f "$T/plug/hq-ui/old.js"; echo '/* mới */' > "$T/plug/hq-ui/core.js"
( cd "$T/ws2" && bash "$T/plug/company.sh" init >/dev/null )
[ -f "$T/ws2/company/bin/hq-ui/old.js" ] && no "init bỏ file trang đã gỡ khỏi plugin" || ok
has "init chép lại hq-ui/ bản mới" "$(cat "$T/ws2/company/bin/hq-ui/core.js")" "mới"
ls "$T/ws2/company/bin/hq-ui"/.*.new "$T/ws2/company/bin"/.*.new >/dev/null 2>&1 && no "init không để lại file tạm" || ok

lib_done

#!/usr/bin/env bash
# Kiểm thử company.sh và secret-guard.sh bằng một workspace giả và một `claude` giả. Chạy: bash scripts/tests/company.test.sh
HERE=$(cd "$(dirname "$0")/.." && pwd); SH="$HERE/company.sh"; GUARD="$HERE/secret-guard.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); }
no() { FAIL=$((FAIL+1)); printf 'FAIL: %s\n' "$1"; }
has() { case "$2" in *"$3"*) ok ;; *) no "$1 — thiếu '$3' trong: $(printf '%s' "$2" | head -5)" ;; esac; }
hasnt() { case "$2" in *"$3"*) no "$1 — không được có '$3'" ;; *) ok ;; esac; }

mkdir -p "$T/home" "$T/bin" "$T/ws"; export HOME="$T/home"
printf '#!/bin/bash\necho "Permission allow rule (x): y"\necho "fake: $* cwd=$PWD co=$IZI_COMPANY key=${POST_FOR_ME_API_KEY:+set}"\nsleep "${FAKE_SLEEP:-0}"\nexit "${FAKE_EXIT:-0}"\n' > "$T/bin/claude"; chmod +x "$T/bin/claude"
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

printf 'PASS %d/%d\n' "$PASS" "$((PASS+FAIL))"; [ "$FAIL" = 0 ]

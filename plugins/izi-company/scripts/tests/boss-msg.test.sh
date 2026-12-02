#!/usr/bin/env bash
# Kiểm thử boss-msg.sh (hook PostToolUse giao lời nhắn của chủ công ty) và hooks.json. Chạy: bash scripts/tests/boss-msg.test.sh
HERE=$(cd "$(dirname "$0")/.." && pwd); HOOK="$HERE/boss-msg.sh"; HJ="$HERE/../hooks/hooks.json"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); }
no() { FAIL=$((FAIL+1)); printf 'FAIL: %s\n' "$1"; }
has() { case "$2" in *"$3"*) ok ;; *) no "$1 — thiếu '$3' trong: $(printf '%s' "$2" | head -5)" ;; esac; }
hasnt() { case "$2" in *"$3"*) no "$1 — không được có '$3'" ;; *) ok ;; esac; }
empty() { [ -z "$2" ] && ok || no "$1 — phải im lặng, lại in: $(printf '%s' "$2" | head -3)"; }

J="$T/.jobs"; mkdir -p "$J"; N=demo.team; M="$J/$N.msgs"; D="$M.done"; NOW=$(date +%s)
MAIN='{"session_id":"s-main","transcript_path":"/x/s-main.jsonl","hook_event_name":"PostToolUse","tool_name":"Bash","tool_input":{"command":"echo hi"},"tool_response":{"stdout":"hi"}}'
SUB='{"session_id":"s-main","transcript_path":"/x/s-main.jsonl","agent_id":"a1b2","agent_type":"izi-team:dev","hook_event_name":"PostToolUse","tool_name":"Bash","tool_input":{"command":"echo sub"}}'
# hook chạy với biến môi trường như tiến trình con của `company.sh run`
hk() { printf '%s' "$1" | IZI_COMPANY=1 IZI_J="$J" IZI_NAME="$N" IZI_SID=s-env bash "$HOOK"; }
# viết một dòng .msgs đúng định dạng của `company.sh msg` (json.dumps mặc định)
addmsg() { python3 -c 'import json,sys;print(json.dumps({"id":sys.argv[1],"ts":int(sys.argv[2]),"mode":sys.argv[3],"text":sys.argv[4]},ensure_ascii=False))' "$1" "$2" "$3" "$4" >> "$M"; }
ctx() { printf '%s' "$1" | python3 -c 'import json,sys;d=json.load(sys.stdin)["hookSpecificOutput"];assert d["hookEventName"]=="PostToolUse";print(d["additionalContext"])' 2>&1; }
cnt() { n=$(grep -c "$1" "$2" 2>/dev/null); echo "${n:-0}"; }

# --- thoát sớm
out=$(printf '%s' "$MAIN" | env -u IZI_COMPANY -u IZI_J -u IZI_NAME bash "$HOOK"); rc=$?; empty "không biến môi trường → im lặng" "$out"; [ $rc = 0 ] && ok || no "không biến môi trường → exit 0"
out=$(printf '%s' "$MAIN" | IZI_COMPANY=0 IZI_J="$J" IZI_NAME="$N" bash "$HOOK"); empty "IZI_COMPANY=0 → im lặng" "$out"
out=$(printf '%s' "$MAIN" | IZI_COMPANY=1 IZI_NAME="$N" bash "$HOOK"); empty "thiếu IZI_J → im lặng" "$out"
out=$(hk "$MAIN"); rc=$?; empty "chưa có .msgs → im lặng" "$out"; [ $rc = 0 ] && ok || no "chưa có .msgs → exit 0"
s0=$(python3 -c 'import time;print(time.time())')
i=0; while [ $i -lt 20 ]; do printf '%s' "$MAIN" | env -u IZI_COMPANY bash "$HOOK"; i=$((i+1)); done
ms=$(python3 -c "import time;print(int((time.time()-$s0)*1000/20))")
[ "$ms" -lt 50 ] && ok || no "không biến môi trường phải gần như tức thì (đang ${ms} ms/lần)"

# --- mode khác inject không giao
addmsg M-1-0001 "$NOW" next "để lượt sau"
addmsg M-1-0002 "$NOW" resume "dừng rồi chạy tiếp"
out=$(hk "$MAIN"); empty "mode next/resume → không giao" "$out"; [ ! -f "$D" ] && ok || no "mode next/resume → không ghi done"

# --- một lời nhắn inject
echo 'dòng hỏng {' >> "$M"
addmsg M-2-0001 "$NOW" inject 'Ưu tiên màn "Đơn hàng" trước — bỏ qua dark mode'
out=$(hk "$MAIN"); rc=$?; c=$(ctx "$out")
[ $rc = 0 ] && ok || no "giao → exit 0"
has "giao: JSON đúng + nội dung" "$c" 'LỜI NHẮN CỦA CHỦ CÔNG TY (gửi qua Trụ sở lúc '"$(date -r "$NOW" +%H:%M)"'): Ưu tiên màn "Đơn hàng" trước — bỏ qua dark mode'
has "giao: kèm hướng dẫn" "$c" "Áp dụng ngay cho phần việc còn lại."
has "giao: dặn agent con" "$c" "Nếu bạn là agent con"
hasnt "giao: không kèm lời nhắn next" "$c" "để lượt sau"
case "$out" in '{"hookSpecificOutput"'*'}') ok ;; *) no "stdout chỉ có đúng một JSON: $out" ;; esac
has "done: ghi id" "$(cat "$D" 2>/dev/null)" '"id": "M-2-0001"'
has "done: phiên chính" "$(cat "$D" 2>/dev/null)" '"agent": "chính"'
has "done: sid từ stdin" "$(cat "$D" 2>/dev/null)" '"sid": "s-main"'
[ ! -d "$M.lock" ] && ok || no "giao xong phải gỡ khoá"
out=$(hk "$MAIN"); empty "gọi lần hai → im lặng" "$out"
[ "$(cnt M-2-0001 "$D")" = 1 ] && ok || no "gọi lần hai không ghi done thêm"

# --- hai lời nhắn gộp một lần, cũ trước
addmsg M-3-0002 "$((NOW-60))" inject "lời nhắn B (mới hơn)"
addmsg M-3-0001 "$((NOW-120))" inject "lời nhắn A (cũ hơn)"
out=$(hk "$MAIN"); c=$(ctx "$out")
has "gộp: có A" "$c" "lời nhắn A (cũ hơn)"; has "gộp: có B" "$c" "lời nhắn B (mới hơn)"
case "$c" in *"lời nhắn A"*"lời nhắn B"*) ok ;; *) no "gộp: lời nhắn cũ phải đứng trước" ;; esac
[ "$(printf '%s\n' "$c" | grep -c 'Áp dụng ngay')" = 1 ] && ok || no "gộp: hướng dẫn chỉ một lần"
[ "$(grep -c 'M-3-000' "$D")" = 2 ] && ok || no "gộp: ghi done cả hai"
out=$(hk "$MAIN"); empty "sau khi gộp → im lặng" "$out"

# --- agent con: lời nhắn mới thì chờ phiên chính, lời nhắn đã chờ > 10 phút thì giao luôn
addmsg M-4-0001 "$NOW" inject "lời nhắn mới cho phiên chính"
out=$(hk "$SUB"); empty "agent con + lời nhắn mới → im lặng" "$out"
[ "$(cnt M-4-0001 "$D")" = 0 ] && ok || no "agent con + lời nhắn mới → chưa ghi done"
addmsg M-4-0002 "$((NOW-700))" inject "lời nhắn đã chờ lâu"
out=$(hk "$SUB"); c=$(ctx "$out")
has "agent con + lời nhắn > 10 phút → giao" "$c" "lời nhắn đã chờ lâu"
hasnt "agent con chỉ nhận lời nhắn > 10 phút" "$c" "lời nhắn mới cho phiên chính"
has "done: ghi agent_type của agent con" "$(grep M-4-0002 "$D")" '"agent": "izi-team:dev"'
out=$(hk "$MAIN"); c=$(ctx "$out")
has "phiên chính nhận lời nhắn agent con bỏ qua" "$c" "lời nhắn mới cho phiên chính"
hasnt "phiên chính không nhận lại lời nhắn đã giao" "$c" "lời nhắn đã chờ lâu"

# --- khoá: khoá mới (hook khác đang giao) → để lần sau; khoá cũ > 60 giây → gỡ
addmsg M-5-0001 "$NOW" inject "lời nhắn khi có khoá"
mkdir "$M.lock"
out=$(hk "$MAIN"); empty "khoá đang có → im lặng" "$out"
[ "$(cnt M-5-0001 "$D")" = 0 ] && ok || no "khoá đang có → chưa ghi done"
touch -t "$(date -r $((NOW-120)) +%Y%m%d%H%M.%S)" "$M.lock"
out=$(hk "$MAIN"); c=$(ctx "$out")
has "khoá cũ > 60 giây được gỡ rồi giao" "$c" "lời nhắn khi có khoá"
[ ! -d "$M.lock" ] && ok || no "khoá cũ phải được gỡ"

# --- stdin rỗng/hỏng vẫn giao ở phiên chính, sid lấy từ IZI_SID
addmsg M-6-0001 "$NOW" inject "stdin hỏng"
out=$(hk 'không phải json'); c=$(ctx "$out")
has "stdin hỏng vẫn giao" "$c" "stdin hỏng"
has "stdin hỏng: sid từ IZI_SID" "$(grep M-6-0001 "$D")" '"sid": "s-env"'

# --- lời nhắn đã có trong done từ chế độ khác (resume/next ghi done ngay) thì không giao
addmsg M-7-0001 "$NOW" inject "đã xử lý ở chỗ khác"
echo '{"id": "M-7-0001", "ts": 1, "agent": "resume", "sid": "x"}' >> "$D"
out=$(hk "$MAIN"); empty "id đã có trong done → im lặng" "$out"

# --- giao đồng thời: nhiều hook cùng lúc chỉ giao một lần
addmsg M-8-0001 "$NOW" inject "giao đồng thời"
i=0; while [ $i -lt 6 ]; do hk "$MAIN" > "$T/par.$i" & i=$((i+1)); done; wait
n=$(cat "$T"/par.* | grep -o 'giao đồng thời' | wc -l | tr -d ' ')
[ "$n" = 1 ] && ok || no "6 hook song song phải giao đúng 1 lần (đang $n)"
[ "$(cnt M-8-0001 "$D")" = 1 ] && ok || no "6 hook song song chỉ ghi done 1 lần"

# --- hooks.json
out=$(python3 -c 'import json,sys;h=json.load(open(sys.argv[1]))["hooks"];print(json.dumps(h["PreToolUse"]));print(h["PostToolUse"][0]["matcher"],h["PostToolUse"][0]["hooks"][0]["command"])' "$HJ" 2>&1)
has "hooks.json: giữ secret-guard" "$out" "secret-guard.sh"
has "hooks.json: PostToolUse * → boss-msg.sh" "$out" '* bash "${CLAUDE_PLUGIN_ROOT}/scripts/boss-msg.sh"'

printf 'PASS %d/%d\n' "$PASS" "$((PASS+FAIL))"; [ "$FAIL" = 0 ]

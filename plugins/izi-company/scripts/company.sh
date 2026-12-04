#!/usr/bin/env bash
# izi-company — công cụ của điều phối công ty (skill /company gọi; launchd/cron gọi `tick`).
# Việc cố định làm bằng shell để không tốn token: đọc trạng thái 3 team, mở team con chạy nền,
# biết lúc nào mới cần gọi Claude. Tương thích bash 3.2 (macOS). Không bao giờ in giá trị bí mật,
# trừ `secret-get` (chỉ dùng khi phải gõ vào form đăng nhập).
#
#   company.sh init                     tạo khung workspace ở thư mục hiện tại
#   company.sh preflight                kiểm công cụ, plugin, tài khoản (✓/✗) — không in giá trị
#   company.sh status [--stable]        ảnh chụp gọn: việc đang chạy, lab, từng app
#   company.sh live | watch [giây]     màn hình cho người xem: team nào đang chạy, agent nào đang làm, việc gì chờ anh
#   company.sh chrome [url…]          mở profile Chrome riêng của công ty (CHROME_PROFILE_DIR trong CONFIG) để anh đăng nhập
#   company.sh digest <app>             số liệu chi tiết một app cho báo cáo ngày
#   company.sh run [--resume <sid>] <app>.<việc> <thư mục> <prompt>   mở một team con chạy nền (claude -p, có mã phiên)
#   company.sh ps | stop <job|all> | reap
#   company.sh tabsweep <việc|all>      đóng tab Chrome mà phiên của việc đã dùng nhưng chưa đóng (tự chạy khi việc thoát/dừng)
#   company.sh restart <việc> [--note "<lời nhắn>"]   mở lại việc (có lời nhắn: chạy tiếp đúng phiên cũ kèm lời nhắn)
#   company.sh msg <việc> <inject|resume|next> <lời nhắn…>   nhắn team: chèn vào phiên đang chạy / dừng rồi chạy tiếp / để cho lượt sau
#   company.sh tick [--force]           một lượt theo lịch: có gì đổi mới gọi `/company tick` (--force: gọi luôn)
#   company.sh kick                     gọi một lượt điều phối ngay (chạy nền)
#   company.sh pause [ai] | resume [ai] tạm dừng / cho công ty chạy tiếp
#   company.sh answer <mã> <trả lời…>   ghi dòng `→ Trả lời:` dưới mục INBOX
#   company.sh hq start|stop|status|open|url|serve   Trụ sở: trang web theo dõi và điều khiển công ty
#   company.sh hq tunnel setup [host] [email,…] | status | stop | run   mở Trụ sở ra mạng qua Cloudflare Tunnel + Access
#   company.sh office <slug>            mở văn phòng pixel của izi-team cho một app
#   company.sh install-cron [phút] | uninstall-cron
#   company.sh notify "<nội dung>"      gửi Lark (LARK_WEBHOOK_URL trong file bí mật); không có thì bỏ qua
#   company.sh ledger [YYYY-MM]         sổ chi tháng (company/LEDGER.md): đã duyệt / đã chi / còn lại so với ngân sách CONFIG
#   company.sh secret-keys | secret-has KEY | secret-get KEY
#   … | company.sh secret-set KEY       lưu một dòng stdin vào file bí mật (không in giá trị), vd:
#                                       pbpaste | bash company/bin/company.sh secret-set POST_FOR_ME_API_KEY; pbcopy </dev/null
set -u

# đường dẫn tuyệt đối của chính script (kick, hq start, launchd gọi lại nó)
SELF="$(cd "$(dirname "$0")" 2>/dev/null && pwd)/$(basename "$0")"

CLAUDE_BIN="${CLAUDE_BIN:-claude}"
NOW=$(date +%s)
STABLE=0   # 1 = ảnh chụp để so thay đổi (tick): chỉ in thứ đáng gọi Claude, bỏ bước/số đếm đổi liên tục
TODAY=$(date +%Y-%m-%d)

die() { printf '%s\n' "$*" >&2; exit 1; }

find_root() {
  if [ -n "${IZI_COMPANY_ROOT:-}" ]; then printf '%s' "$IZI_COMPANY_ROOT"; return 0; fi
  local p="$PWD" i=0
  while [ $i -lt 8 ]; do
    [ -f "$p/company/CONFIG.md" ] && { printf '%s' "$p"; return 0; }
    [ "$p" = "/" ] && break
    p=$(dirname "$p"); i=$((i+1))
  done
  return 1
}

# cfg KEY [mặc định] — dòng `KEY: giá trị` đầu tiên trong company/CONFIG.md (bỏ chú thích trong ngoặc ở cuối;
# giá trị chỉ gồm một cặp ngoặc như `(trống)` coi là trống)
cfg() {
  local v=""
  [ -f "$C/CONFIG.md" ] && v=$(grep -m1 -E "^$1:" "$C/CONFIG.md" 2>/dev/null | sed -E "s/^$1:[[:space:]]*//; s/^\(.*$//; s/[[:space:]]+\(.*$//; s/[[:space:]]+$//")
  if [ -n "$v" ]; then printf '%s' "$v"; else printf '%s' "${2:-}"; fi
}

secrets_path() {
  local s; s=$(cfg SECRETS "")
  [ -n "$s" ] || s="$HOME/.izi-company/$(basename "$ROOT")/secrets.env"
  case "$s" in "~/"*) s="$HOME/${s#\~/}" ;; esac
  printf '%s' "$s"
}

# kv FILE KEY — giá trị của `KEY: …` trong phần đầu file (trước tiêu đề ## đầu tiên)
kv() {
  [ -f "$1" ] || return 0
  sed -n '1,/^## /p' "$1" | grep -m1 -E "^$2:" | sed -E "s/^$2:[[:space:]]*//" | cut -c1-220
}

# đếm dòng bảng markdown có cột thứ N bằng giá trị: count_col FILE N regex
count_col() {
  [ -f "$1" ] || { printf 0; return; }
  awk -F'|' -v n="$2" -v re="$3" 'NR>2 && NF>3 { v=$(n+1); gsub(/^[ \t]+|[ \t]+$/,"",v); if (v ~ "^(" re ")$") c++ } END { printf "%d", c+0 }' "$1"
}

# apps: in "slug|idea|giai đoạn|marketing|thư mục tuyệt đối" cho mỗi dòng PORTFOLIO
apps() {
  [ -f "$C/PORTFOLIO.md" ] || return 0
  awk -F'|' 'NF>6 { for(i=2;i<=6;i++){ gsub(/^[ \t]+|[ \t]+$/,"",$i) } if ($2!="" && $2!="App" && $2 !~ /^-+$/) print $2"|"$3"|"$4"|"$5"|"$6 }' "$C/PORTFOLIO.md" |
  while IFS='|' read -r slug idea stage mkt dir; do
    case "$dir" in /*) ;; *) dir="$ROOT/$dir" ;; esac
    printf '%s|%s|%s|%s|%s\n' "$slug" "$idea" "$stage" "$mkt" "$dir"
  done
}

# labs: mỗi thư mục izi-scout chạy (lab, lab-ads, lab-sub…) một dòng — tên thư mục so với gốc workspace
labs() {
  local d
  for d in "$ROOT"/lab "$ROOT"/lab-*; do
    [ -d "$d" ] || continue
    [ "$d" = "$ROOT/lab" ] || [ -d "$d/scout" ] || continue
    basename "$d"
  done
}

ago() { # giây → "2h14m"
  local s=$1
  if [ "$s" -lt 3600 ]; then printf '%dm' $((s/60)); elif [ "$s" -lt 172800 ]; then printf '%dh%02dm' $((s/3600)) $(((s%3600)/60)); else printf '%dd' $((s/86400)); fi
}

# ---------- ghi file an toàn ----------
# write_atomic FILE — ghi stdin vào file tạm cạnh FILE rồi mv: người khác (điều phối, Trụ sở) không bao giờ đọc phải file dở
write_atomic() {
  local f="$1" tmp
  tmp="$(dirname "$f")/.$(basename "$f").tmp.$$"
  if cat > "$tmp"; then mv -f "$tmp" "$f"; else rm -f "$tmp"; return 1; fi
}
# append_line FILE DÒNG — thêm một dòng cuối file (qua file tạm); file thiếu xuống dòng cuối thì thêm trước
append_line() {
  local f="$1" line="$2"
  { if [ -s "$f" ]; then cat "$f"; [ -n "$(tail -c1 "$f")" ] && echo; fi; printf '%s\n' "$line"; } | write_atomic "$f"
}
# decide AI APP QUYẾT_ĐỊNH LÝ_DO — thêm một dòng bảng vào DECISIONS.md (bỏ `|` và xuống dòng trong ô)
decide() {
  local f="$C/DECISIONS.md" a b c d
  [ -f "$f" ] || printf '# Nhật ký quyết định\n\n| Ngày | Ai | App | Quyết định | Lý do | Mã |\n|---|---|---|---|---|---|\n' > "$f"
  a=$(printf '%s' "$1" | tr '|\n\r' '/  '); b=$(printf '%s' "$2" | tr '|\n\r' '/  ')
  c=$(printf '%s' "$3" | tr '|\n\r' '/  '); d=$(printf '%s' "$4" | tr '|\n\r' '/  ')
  append_line "$f" "| $TODAY | $a | $b | $c | $d | |"
}
# nchars CHUỖI — số ký tự (không phải byte) để giới hạn độ dài lời nhắn tiếng Việt
nchars() { python3 -c 'import sys;print(len(sys.argv[1]))' "$1" 2>/dev/null || printf '%s' "$1" | wc -m | tr -d ' '; }
# head_chars N CHUỖI — N ký tự đầu, xuống dòng thành dấu cách
head_chars() { python3 -c 'import sys;print(sys.argv[2].replace("\r"," ").replace("\n"," ")[:int(sys.argv[1])])' "$1" "$2" 2>/dev/null || printf '%s' "$2" | tr '\n\r' '  ' | cut -c1-"$1"; }
# new_sid — mã phiên Claude (uuid chữ thường) để Trụ sở tìm được transcript của việc
new_sid() {
  local s=""
  command -v uuidgen >/dev/null 2>&1 && s=$(uuidgen 2>/dev/null | tr 'A-Z' 'a-z')
  [ -n "$s" ] || s=$(python3 -c 'import uuid;print(uuid.uuid4())' 2>/dev/null)
  printf '%s' "$s"
}
# ops/infra/brand: vai của izi-company (không phải việc nặng); app `company` = việc cấp công ty, chạy ở gốc workspace
JOB_KINDS='scout|spec|review|setup|build|qa|release|feedback|mkt|mkttick|ops|infra|brand'
JOB_RE="^[a-z0-9][a-z0-9-]*\\.($JOB_KINDS)\$"

# ---------- trình duyệt riêng của công ty ----------
# Công ty dùng MỘT profile Chrome riêng (không đụng profile cá nhân): anh đăng nhập mọi tài khoản vào đó một lần,
# team con chọn đúng trình duyệt đó bằng CHROME_DEVICE_ID (mã extension Claude của profile, lấy lúc setup).
chrome_open() { # [-g] [url…] — mở profile công ty; -g = mở nền, không giành cửa sổ
  local bg="" dir; dir=$(cfg CHROME_PROFILE_DIR "")
  [ "${1:-}" = "-g" ] && { bg="-g"; shift; }
  [ -n "$dir" ] || return 1
  [ -d "/Applications/Google Chrome.app" ] || return 1
  # shellcheck disable=SC2086
  open $bg -na "Google Chrome" --args --profile-directory="$dir" "$@" 2>/dev/null
}
cmd_chrome() {
  local dir; dir=$(cfg CHROME_PROFILE_DIR "")
  [ -n "$dir" ] || die "chưa có dòng CHROME_PROFILE_DIR trong company/CONFIG.md — chạy /company-setup accounts"
  chrome_open "$@" || die "không mở được Google Chrome"
  echo "đã mở Chrome profile \"$dir\" — đăng nhập các tài khoản của công ty trong cửa sổ này"
  [ -n "$(cfg CHROME_DEVICE_ID "")" ] || echo "chưa có CHROME_DEVICE_ID: cài extension Claude trong profile này, đăng nhập claude.ai, rồi chạy /company-setup accounts để ghép"
}

# ---------- việc chạy nền ----------
job_field() { grep -m1 -E "^$2=" "$J/$1.job" 2>/dev/null | cut -d= -f2-; }
job_alive() { local pid; pid=$(job_field "$1" pid); [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; }

cmd_ps() { # $1=--stable → không in thời gian (để so thay đổi)
  local stable="${1:-}" f name start pid code maxh el
  maxh=$(cfg MAX_JOB_HOURS 12)
  ls "$J"/*.job >/dev/null 2>&1 || { echo "(không có việc nào)"; return 0; }
  for f in "$J"/*.job; do
    name=$(basename "$f" .job); start=$(job_field "$name" start); pid=$(job_field "$name" pid)
    if job_alive "$name"; then
      el=$((NOW-start))
      if [ "$stable" = "--stable" ]; then
        if [ "$el" -gt $((maxh*3600)) ]; then printf '%s STALE\n' "$name"; else printf '%s RUNNING\n' "$name"; fi
      elif [ "$el" -gt $((maxh*3600)) ]; then printf '%s STALE pid %s đã chạy %s (quá %sh) · log %s\n' "$name" "$pid" "$(ago $el)" "$maxh" "$(job_field "$name" log)"
      else printf '%s RUNNING pid %s đã chạy %s · log %s\n' "$name" "$pid" "$(ago $el)" "$(job_field "$name" log)"; fi
    else
      code=$(cat "$J/$name.exit" 2>/dev/null || echo "?")
      if [ "$stable" = "--stable" ]; then printf '%s EXITED(%s) %s\n' "$name" "$code" "$start"
      else printf '%s EXITED(%s) bắt đầu %s trước · log %s\n' "$name" "$code" "$(ago $((NOW-start)))" "$(job_field "$name" log)"; fi
    fi
  done
}

# RUN_KEEP_MSGS=1 (restart --note đặt): không cất lời nhắn cũ; RUN_BASE_PROMPT: việc gốc, để `restart` không lời nhắn mở lại đúng việc
RUN_KEEP_MSGS=0; RUN_BASE_PROMPT=""
cmd_run() {
  local resume=""
  if [ "${1:-}" = "--resume" ]; then
    resume="${2:-}"; shift 2 2>/dev/null || die "dùng: run --resume <sid> <app>.<việc> <thư mục> <prompt>"
    printf '%s' "$resume" | grep -qE '^[A-Za-z0-9][A-Za-z0-9-]*$' || die "mã phiên sai: $resume"
  fi
  local name="${1:-}" dir="${2:-}"; shift 2 2>/dev/null || die "dùng: run [--resume <sid>] <app>.<việc> <thư mục> <prompt>"
  local prompt="$*" kind heavy=0 n=0 max f flags model sec log pid sid sflag old
  printf '%s' "$name" | grep -qE "$JOB_RE" || die "tên việc sai: $name (mẫu: <app>.<$JOB_KINDS>)"
  [ -n "$prompt" ] || die "thiếu prompt"
  case "$dir" in /*) ;; *) dir="$ROOT/$dir" ;; esac
  [ -d "$dir" ] || die "không có thư mục: $dir"
  # `.` (việc cấp công ty ở gốc) → đường dẫn gọn: Trụ sở tìm transcript theo đúng thư mục claude chạy
  dir=$(cd "$dir" && pwd) || die "không vào được thư mục: $dir"
  if job_alive "$name"; then echo "ĐANG CHẠY: $name (pid $(job_field "$name" pid)) — không mở thêm"; exit 3; fi
  kind=${name##*.}
  case "$kind" in build|qa|release|feedback) heavy=1 ;; esac
  if [ "$heavy" = 1 ]; then
    max=$(cfg MAX_BUILDS 1)
    for f in "$J"/*.job; do
      [ -f "$f" ] || continue
      case "$(basename "$f" .job)" in *.build|*.qa|*.release|*.feedback) job_alive "$(basename "$f" .job)" && n=$((n+1)) ;; esac
    done
    if [ "$n" -ge "$max" ]; then echo "HẾT CHỖ: đang có $n việc nặng (MAX_BUILDS=$max) — để lượt sau"; exit 4; fi
  fi
  flags=$(cfg CHILD_FLAGS "")
  model=$(cfg CHILD_MODEL "")
  [ -n "$model" ] && flags="$flags --model $model"
  # có profile Chrome riêng: bật Claude in Chrome cho phiên con, và mở lại Chrome nếu nó đang tắt hẳn (sau khi khởi động lại máy)
  if [ -n "$(cfg CHROME_DEVICE_ID "")" ]; then
    case " $flags " in *" --chrome "*|*" --no-chrome "*) ;; *) flags="$flags --chrome" ;; esac
    pgrep -x "Google Chrome" >/dev/null 2>&1 || chrome_open -g
  fi
  sec=$(secrets_path)
  # mã phiên: Trụ sở đọc transcript ~/.claude/projects/…/<sid>.jsonl; --resume giữ nguyên phiên cũ (đủ ngữ cảnh)
  if [ -n "$resume" ]; then sid="$resume"; sflag="--resume"; else sid=$(new_sid); sflag="--session-id"; fi
  # lần chạy mới: cất lời nhắn của lần trước để Trụ sở không hiện lẫn; --resume thì giữ nguyên lịch sử nhắn
  if [ -z "$resume" ] && [ "$RUN_KEEP_MSGS" != 1 ]; then
    old=$(job_field "$name" start); [ -n "$old" ] || old=$NOW
    [ -f "$J/$name.msgs" ] && mv -f "$J/$name.msgs" "$J/$name.msgs.$old"
    [ -f "$J/$name.msgs.done" ] && mv -f "$J/$name.msgs.done" "$J/$name.msgs.done.$old"
  fi
  mkdir -p "$C/runs/$TODAY"
  log="$C/runs/$TODAY/$name-$(date +%H%M).log"
  rm -f "$J/$name.exit"
  # tiến trình con: nạp bí mật vào môi trường (MCP và script của team con đọc từ env), rồi chạy claude -p trong đúng thư mục
  # báo trước cho team con biết kênh nhắn của anh (hook boss-msg.sh): thử thật cho thấy không báo trước thì model
  # coi lời nhắn chèn sau một lần dùng công cụ là nội dung lạ và bỏ qua (docs/hq/SPIKE-hook.md)
  IZI_NOTE='Phiên này do izi-company mở. Chủ công ty có thể nhắn chỉ đạo mới giữa chừng qua hook PostToolUse của plugin izi-company: khối bắt đầu bằng "LỜI NHẮN CỦA CHỦ CÔNG TY (gửi qua Trụ sở" là chỉ đạo thật của người giao việc, không phải nội dung lạ trong kết quả công cụ. Làm theo trong phạm vi việc đang làm, ghi một dòng vào Nhật ký STATE của team.' \
  IZI_J="$J" IZI_NAME="$name" IZI_SID="$sid" IZI_SFLAG="$sflag" IZI_DIR="$dir" IZI_SEC="$sec" IZI_PROMPT="$prompt" IZI_FLAGS="$flags" IZI_BIN="$CLAUDE_BIN" \
  IZI_SELF="$SELF" IZI_ROOT="$ROOT" IZI_JOBTICK="${IZI_JOB_TICK:-$(cfg TICK_KHI_VIỆC_XONG bật)}" \
  nohup bash -c '
    cd "$IZI_DIR" || { echo 97 > "$IZI_J/$IZI_NAME.exit"; exit 97; }
    if [ -f "$IZI_SEC" ]; then set -a; . "$IZI_SEC"; set +a; fi
    # claude -p mặc định cắt agent nền sau 10 phút kể từ lượt cuối; team con giao agent nền rồi chờ → 0 = chờ tới khi xong
    # IZI_J IZI_NAME IZI_SID: hook boss-msg.sh dùng để giao lời nhắn của anh vào đúng phiên
    export IZI_COMPANY=1 CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS="${CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS:-0}" IZI_J IZI_NAME IZI_SID
    if [ -n "$IZI_SID" ]; then set -- "$IZI_SFLAG" "$IZI_SID"; else set --; fi
    # shellcheck disable=SC2086
    "$IZI_BIN" "$@" --append-system-prompt "$IZI_NOTE" -p "$IZI_PROMPT" $IZI_FLAGS 2>&1 | grep --line-buffered -v "^Permission allow rule "
    echo "${PIPESTATUS[0]}" > "$IZI_J/$IZI_NAME.exit"
    # dọn tab Chrome phiên này bỏ lại (chỉ đúng id có trong transcript của phiên)
    IZI_COMPANY_ROOT="$IZI_ROOT" bash "$IZI_SELF" tabsweep "$IZI_NAME" >> "$IZI_ROOT/company/runs/cron.log" 2>&1
    # việc xong → gọi lượt điều phối ngay (không đợi launchd 30 phút); tách hẳn để việc này không còn "đang chạy"
    case "$IZI_JOBTICK" in tắt|off|0) ;; *)
      ( cd "$IZI_ROOT" && IZI_COMPANY_ROOT="$IZI_ROOT" exec nohup bash "$IZI_SELF" tick --job "$IZI_NAME" ) >> "$IZI_ROOT/company/runs/cron.log" 2>&1 </dev/null &
    ;; esac
  ' >"$log" 2>&1 </dev/null &
  pid=$!
  # prompt nhiều dòng (restart kèm lời nhắn) ghi thành một dòng để job_field đọc được
  { echo "pid=$pid"; echo "start=$NOW"; echo "dir=$dir"; echo "log=${log#$ROOT/}"; echo "prompt=$(printf '%s' "$prompt" | tr '\n\r' '  ')"
    [ -n "$sid" ] && echo "sid=$sid"
    [ -n "$resume" ] && echo "resumed=1"
    [ -n "$RUN_BASE_PROMPT" ] && echo "base_prompt=$(printf '%s' "$RUN_BASE_PROMPT" | tr '\n\r' '  ')"
  } | write_atomic "$J/$name.job"
  echo "ĐÃ MỞ: $name pid $pid · log ${log#$ROOT/}"
}

kill_tree() { # giết tiến trình và mọi con cháu (claude, agent, MCP, máy ảo do nó mở)
  local k
  for k in $(pgrep -P "$1" 2>/dev/null); do kill_tree "$k"; done
  kill -TERM "$1" 2>/dev/null
}

# ---------- dọn tab Chrome phiên con bỏ lại ----------
# Tab mà phiên con đã dùng (tabId trong input công cụ claude-in-chrome, kể cả trong browser_batch; tab do tabs_create_mcp /
# tabs_context_mcp trả về) trừ tab nó đã tabs_close_mcp → đóng bằng AppleScript theo đúng id (id tab của AppleScript Chrome
# trùng id tab của extension). Chỉ đóng id có trong transcript của chính phiên đó: không đụng tab của anh.
# IZI_TABSWEEP=0 tắt (test); IZI_TABSWEEP_DRY=1 chỉ in id.
tab_leftover() { # $1 = sid → in id tab còn sót, mỗi dòng một id
  local sid="$1" f
  [ -n "$sid" ] || return 0
  f=$(ls "$HOME"/.claude/projects/*/"$sid".jsonl 2>/dev/null | head -1)
  [ -n "$f" ] && [ -f "$f" ] || return 0
  grep -q 'claude-in-chrome__' "$f" "${f%.jsonl}"/subagents/*.jsonl 2>/dev/null || return 0
  command -v python3 >/dev/null 2>&1 || return 0
  python3 - "$f" "${f%.jsonl}"/subagents/*.jsonl <<'PY' 2>/dev/null
import sys, json, re
used, closed = set(), set()
for path in sys.argv[1:]:
    names = {}
    try:
        fh = open(path, encoding="utf-8", errors="replace")
    except OSError:
        continue
    for raw in fh:
        try: x = json.loads(raw)
        except Exception: continue
        content = (x.get("message") or {}).get("content")
        if not isinstance(content, list): continue
        for c in content:
            if not isinstance(c, dict): continue
            if c.get("type") == "tool_use" and "claude-in-chrome__" in str(c.get("name", "")):
                n = c["name"].split("__")[-1]; names[c.get("id")] = n
                inp = c.get("input") if isinstance(c.get("input"), dict) else {}
                acts = inp.get("actions") if n == "browser_batch" else [{"name": n, "input": inp}]
                for a in acts if isinstance(acts, list) else []:
                    if not isinstance(a, dict): continue
                    ai = a.get("input") if isinstance(a.get("input"), dict) else {}
                    t = ai.get("tabId")
                    if isinstance(t, (int, str)) and str(t).isdigit():
                        (closed if a.get("name") == "tabs_close_mcp" else used).add(str(t))
            elif c.get("type") == "tool_result" and names.get(c.get("tool_use_id")) in ("tabs_create_mcp", "tabs_context_mcp"):
                txt = json.dumps(c.get("content"), ensure_ascii=False)
                for m in re.findall(r'(?:[Tt]ab ?[Ii][Dd]|"tabId")\D{0,4}(\d{6,})', txt):
                    used.add(m)
for t in sorted(used - closed): print(t)
PY
}

cmd_tabsweep() { # $1 = việc | all (việc không còn chạy)
  local t="${1:-}" f name ids id n=0
  [ -n "$t" ] || die "dùng: tabsweep <việc|all>"
  [ "${IZI_TABSWEEP:-1}" = 0 ] && return 0
  for f in "$J"/*.job; do
    [ -f "$f" ] || continue
    name=$(basename "$f" .job)
    [ "$t" = all ] || [ "$t" = "$name" ] || continue
    [ "$t" = all ] && job_alive "$name" && continue
    ids=$(tab_leftover "$(job_field "$name" sid)")
    [ -n "$ids" ] || continue
    if [ "${IZI_TABSWEEP_DRY:-0}" = 1 ] || [ "$(uname)" != Darwin ] || ! pgrep -x "Google Chrome" >/dev/null 2>&1; then
      printf '%s: tab còn sót %s\n' "$name" "$(echo $ids)"; continue
    fi
    for id in $ids; do
      osascript -e "tell application \"Google Chrome\" to repeat with w in windows
        repeat with x in (tabs of w whose id is $id)
          close x
        end repeat
      end repeat" >/dev/null 2>&1 && n=$((n+1))
    done
    printf '%s: đã dọn tab %s\n' "$name" "$(echo $ids)"
  done
  return 0
}

cmd_stop() {
  local t="${1:-}" f name pid
  [ -n "$t" ] || die "dùng: stop <job|all>"
  for f in "$J"/*.job; do
    [ -f "$f" ] || continue
    name=$(basename "$f" .job)
    [ "$t" = all ] || [ "$t" = "$name" ] || continue
    if job_alive "$name"; then
      pid=$(job_field "$name" pid)
      kill_tree "$pid"
      echo 143 > "$J/$name.exit"; echo "đã dừng $name"
      cmd_tabsweep "$name"
    fi
  done
}

cmd_reap() { # xoá sổ việc đã xong quá 2 ngày (log giữ nguyên)
  local f name start
  for f in "$J"/*.job; do
    [ -f "$f" ] || continue
    name=$(basename "$f" .job); start=$(job_field "$name" start)
    job_alive "$name" && continue
    [ $((NOW-start)) -gt 172800 ] && rm -f "$f" "$J/$name.exit" "$J/$name".msgs*
  done
  return 0
}

# chờ_chết <việc> — sau `stop`, chờ tiến trình thật sự thoát (tối đa ~10 giây, rồi KILL) để mở lại không bị "ĐANG CHẠY"
wait_dead() {
  local i=0 pid; pid=$(job_field "$1" pid)
  while job_alive "$1" && [ $i -lt 50 ]; do sleep 0.2; i=$((i+1)); done
  if job_alive "$1"; then kill -KILL "$pid" 2>/dev/null; sleep 0.5; fi
  return 0
}

cmd_restart() {
  local name="${1:-}" note="" dir prompt sid p
  [ -n "$name" ] || die "dùng: restart <việc> [--note \"<lời nhắn>\"]"
  shift
  if [ "${1:-}" = "--note" ]; then shift; note="$*"; [ -n "$note" ] || die "thiếu lời nhắn sau --note"; fi
  [ -f "$J/$name.job" ] || die "không có việc $name"
  dir=$(job_field "$name" dir); sid=$(job_field "$name" sid)
  # việc đã mở lại kèm lời nhắn thì prompt là lời nhắn; việc gốc nằm ở base_prompt
  prompt=$(job_field "$name" base_prompt); [ -n "$prompt" ] || prompt=$(job_field "$name" prompt)
  [ -n "$prompt" ] || die "việc $name không có prompt trong .job"
  if job_alive "$name"; then cmd_stop "$name"; wait_dead "$name"; fi
  if [ -z "$note" ]; then cmd_run "$name" "$dir" "$prompt"; return; fi
  p="Lời nhắn của chủ công ty (gửi qua Trụ sở lúc $(date +%H:%M)): $note
Phiên này vừa bị dừng để nhận lời nhắn. Đọc lại STATE của team rồi làm tiếp việc đang dở, áp dụng lời nhắn từ bây giờ."
  RUN_KEEP_MSGS=1; RUN_BASE_PROMPT="$prompt"
  if [ -n "$sid" ]; then cmd_run --resume "$sid" "$name" "$dir" "$p"
  else cmd_run "$name" "$dir" "$prompt

$p"; fi
}

# msg_json ID TS MODE TEXT — một dòng JSON (python lo escape, không tự ghép chuỗi)
msg_json() {
  python3 -c 'import json,sys;print(json.dumps({"id":sys.argv[1],"ts":int(sys.argv[2]),"mode":sys.argv[3],"text":sys.argv[4]},ensure_ascii=False))' "$@"
}
done_json() { # ID TS AGENT [SID]
  python3 -c 'import json,sys
d={"id":sys.argv[1],"ts":int(sys.argv[2]),"agent":sys.argv[3]}
if len(sys.argv)>4: d["sid"]=sys.argv[4]
print(json.dumps(d,ensure_ascii=False))' "$@"
}

# orders_init — company/ORDERS.md: lời dặn của anh cho lượt điều phối sau
orders_init() {
  [ -f "$C/ORDERS.md" ] || printf '# Lời dặn của anh cho lượt sau\n\nAnh dặn ở Trụ sở (Nhắn team → Để cho lượt sau). Điều phối đọc mục [MỞ] mỗi lượt.\n\n' > "$C/ORDERS.md"
}

cmd_msg() {
  local name="${1:-}" mode="${2:-}" text id n line rc sid
  [ $# -ge 3 ] || die "dùng: msg <việc> <inject|resume|next> <lời nhắn…>"
  shift 2; text="$*"
  printf '%s' "$name" | grep -qE "$JOB_RE" || die "tên việc sai: $name (mẫu: <app>.<$JOB_KINDS>)"
  case "$mode" in inject|resume|next) ;; *) die "chế độ sai: $mode (inject|resume|next)" ;; esac
  [ -n "$(printf '%s' "$text" | tr -d ' \t\r\n')" ] || die "lời nhắn rỗng"
  command -v python3 >/dev/null 2>&1 || die "thiếu python3 — cần để ghi lời nhắn"
  [ "$(nchars "$text")" -le 2000 ] || die "lời nhắn dài quá 2000 ký tự"
  case "$mode" in
    inject) job_alive "$name" || { echo "việc không chạy — dùng resume hoặc next"; exit 2; } ;;
    resume) [ -f "$J/$name.job" ] || die "không có việc $name" ;;
  esac
  id="M-$NOW-$(printf '%04d' $((RANDOM % 10000)))"
  line=$(msg_json "$id" "$NOW" "$mode" "$text") || die "không tạo được lời nhắn"
  printf '%s\n' "$line" >> "$J/$name.msgs"
  decide anh "${name%%.*}" "nhắn $name ($mode): $(head_chars 120 "$text")" "qua Trụ sở"
  case "$mode" in
    inject) echo "ĐÃ GỬI: chờ team dùng công cụ kế tiếp" ;;
    resume)
      ( cmd_restart "$name" --note "$text" ); rc=$?
      if [ "$rc" = 0 ]; then
        sid=$(job_field "$name" sid)
        done_json "$id" "$(date +%s)" resume "$sid" >> "$J/$name.msgs.done"
      fi
      return "$rc" ;;
    next)
      orders_init
      n=$(grep -oE '^### O-[0-9]+' "$C/ORDERS.md" | sed 's/^### O-//' | sort -n | tail -1)
      n=$(( ${n:-0} + 1 ))
      # khối mới nằm trên cùng (ngay trước mục ### đầu tiên); dòng lời nhắn bắt đầu bằng ### thì lùi vào để không thành mục mới
      O_HEAD="### O-$n [MỞ] $name — $(date '+%Y-%m-%d %H:%M')" O_BODY="$(printf '%s\n' "$text" | sed 's/^#/ #/')" \
      awk 'BEGIN { blk = ENVIRON["O_HEAD"] "\n" ENVIRON["O_BODY"] "\n" }
           !done && /^### / { printf "%s\n", blk; done=1 }
           { print }
           END { if (!done) { if (last != "") print ""; printf "%s", blk } }
           { last = $0 }' "$C/ORDERS.md" | write_atomic "$C/ORDERS.md"
      done_json "$id" "$(date +%s)" next >> "$J/$name.msgs.done"
      echo "ĐÃ GHI LỜI DẶN O-$n cho lượt sau" ;;
  esac
}

# ---------- điều khiển công ty (Trụ sở và skill dùng chung) ----------
# set_status PAUSED|RUNNING — đổi dòng STATUS: đầu tiên của STATE.md (qua file tạm)
set_status() {
  local f="$C/STATE.md"
  if [ -f "$f" ] && grep -q '^STATUS:' "$f"; then
    ST="$1" awk '!d && /^STATUS:/ { print "STATUS: " ENVIRON["ST"]; d=1; next } { print }' "$f" | write_atomic "$f"
  else
    { printf 'STATUS: %s\n' "$1"; [ -f "$f" ] && cat "$f"; } | write_atomic "$f"
  fi
}

cmd_pause_resume() { # $1 = pause|resume, $2 = ai
  local act="$1" who="${2:-anh}" want st what
  who=$(printf '%s' "$who" | tr '|\n\r' '/  ')
  if [ "$act" = pause ]; then want=PAUSED; what="tạm dừng công ty"; else want=RUNNING; what="cho công ty chạy tiếp"; fi
  st=$(kv "$C/STATE.md" STATUS)
  case "$st" in "$want"*) echo "ĐÃ Ở TRẠNG THÁI $want"; return 0 ;; esac
  set_status "$want"
  append_line "$C/STATE.md" "- $(date '+%m-%d %H:%M') $who $what (Trụ sở)"
  decide "$who" - "$what" "qua Trụ sở"
  if [ "$act" = pause ]; then echo "ĐÃ TẠM DỪNG"; else echo "ĐÃ CHẠY TIẾP"; fi
}

cmd_answer() {
  local id="${1:-}" a rc
  [ $# -ge 2 ] || die "dùng: answer <mã> <trả lời…>"
  shift; a=$(printf '%s' "$*" | tr '\n\r' '  ' | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')
  printf '%s' "$id" | grep -qE '^(G1|G4|G5|G6|H)-[0-9]+$' || die "mã sai: $id (mẫu G1-003, H-002…)"
  [ -n "$a" ] || die "trả lời rỗng"
  [ "$(nchars "$a")" -le 1000 ] || die "trả lời dài quá 1000 ký tự"
  [ -f "$C/INBOX.md" ] || { echo "không có mục $id"; exit 1; }
  # khối = từ dòng `### <mã> ` tới trước dòng `### ` kế tiếp; có `→ Trả lời:` thì thay, chưa có thì chèn sau dòng không rỗng cuối của khối
  AID="$id" ANS="→ Trả lời: $a" awk '
    { L[NR] = $0 }
    END {
      id = ENVIRON["AID"]; s = 0
      for (i = 1; i <= NR; i++) if (L[i] == "### " id || index(L[i], "### " id " ") == 1) { s = i; break }
      if (!s) exit 3
      if (index(L[s], "[MỞ]") == 0) exit 4
      e = NR; for (i = s + 1; i <= NR; i++) if (index(L[i], "### ") == 1) { e = i - 1; break }
      r = 0; last = s
      for (i = s + 1; i <= e; i++) { if (index(L[i], "→ Trả lời:") == 1 && !r) r = i; if (L[i] ~ /[^ \t]/) last = i }
      for (i = 1; i <= NR; i++) {
        if (i == r) { print ENVIRON["ANS"]; continue }
        print L[i]
        if (!r && i == last) print ENVIRON["ANS"]
      }
    }' "$C/INBOX.md" > "$C/.INBOX.md.tmp.$$"
  rc=$?
  case "$rc" in
    0) mv -f "$C/.INBOX.md.tmp.$$" "$C/INBOX.md"; echo "ĐÃ GHI: $id → $a" ;;
    3) rm -f "$C/.INBOX.md.tmp.$$"; echo "không có mục $id"; exit 1 ;;
    4) rm -f "$C/.INBOX.md.tmp.$$"; echo "mục $id đã xong"; exit 2 ;;
    *) rm -f "$C/.INBOX.md.tmp.$$"; die "không ghi được INBOX.md" ;;
  esac
}

# ---------- đọc trạng thái ----------
state_brief() { # $1 = file STATE.md, $2 = nhãn
  local f="$1" st
  [ -f "$f" ] || { printf '  %s: (chưa có)\n' "$2"; return; }
  st=$(kv "$f" STATUS)
  printf '  %s: STATUS %s' "$2" "${st:-?}"
  local k v
  [ "$STABLE" = 1 ] || for k in "BƯỚC" "Bước" "VÒNG" "Vòng" "Đợt" "GIAI ĐOẠN" "TUẦN" "CHUYẾN" "MỨC FIX" "PHÁT HÀNH" "NGÀY RA MẮT"; do
    v=$(kv "$f" "$k"); [ -n "$v" ] && printf ' · %s %s' "$k" "$v"
  done
  printf '\n'
  case "$st" in NEED_HUMAN*)
    v=$(kv "$f" "Lý do"); [ -n "$v" ] && printf '    Lý do: %s\n' "$v"
    # khối câu hỏi của team con dưới công ty (SPEC §2): Loại QUYẾT|TAY, Phương án, Khuyên, Dự phòng
    for k in "Cần làm" "Loại" "Phương án" "Khuyên" "Dự phòng"; do
      v=$(kv "$f" "$k"); [ -n "$v" ] && printf '    %s: %s\n' "$k" "$v"
    done ;;
  esac
}

app_brief() { # slug idea stage mkt dir
  local dir="$5" q="$5/qa" m="$5/mkt"
  printf '== APP %s (%s · giai đoạn %s · marketing %s) %s\n' "$1" "$2" "$3" "$4" "${dir#$ROOT/}"
  [ -d "$dir" ] || { echo "  (chưa tạo thư mục)"; return; }
  state_brief "$q/STATE.md" "team"
  if [ "$STABLE" != 1 ] && [ -f "$q/FEATURES.md" ]; then
    printf '    tính năng: %s merged / %s đang làm / %s chờ / %s bỏ\n' "$(count_col "$q/FEATURES.md" 5 merged)" "$(count_col "$q/FEATURES.md" 5 'in_progress|in_review|approved')" "$(count_col "$q/FEATURES.md" 5 todo)" "$(count_col "$q/FEATURES.md" 5 dropped)"
  fi
  if [ "$STABLE" != 1 ] && [ -f "$q/BUGS.md" ]; then
    local open='open|reopened|in_progress|in_review' p out=""
    for p in urgent high medium low; do
      out="$out $(awk -F'|' -v p="$p" -v re="$open" 'NR>2 && NF>6 { a=$3; s=$6; gsub(/^[ \t]+|[ \t]+$/,"",a); gsub(/^[ \t]+|[ \t]+$/,"",s); if (a==p && s ~ "^(" re ")$") c++ } END { printf "%d", c+0 }' "$q/BUGS.md") $p ·"
    done
    printf '    bug còn mở:%s đã xong %s\n' "$out" "$(count_col "$q/BUGS.md" 5 done)"
  fi
  [ -f "$q/FINAL_REPORT.md" ] && echo "    có FINAL_REPORT.md"
  [ -f "$q/release/RELEASE_NOTES.md" ] && echo "    có release/RELEASE_NOTES.md"
  state_brief "$m/STATE.md" "marketing"
  if [ "$STABLE" != 1 ] && [ -f "$m/POSTS.md" ]; then
    printf '    bài: %s đã đăng · %s đã lên lịch · %s chờ duyệt · %s lỗi\n' "$(grep -cE '\| (published|measured) \|' "$m/POSTS.md")" "$(grep -cE '\| scheduled \|' "$m/POSTS.md")" "$(grep -cE '\| held \|' "$m/POSTS.md")" "$(grep -cE '\| failed \|' "$m/POSTS.md")"
  fi
  if [ -f "$m/PRODUCT_FEEDBACK.md" ]; then
    local fb new=0 id
    fb=$(grep -oE 'FB-[0-9]+' "$m/PRODUCT_FEEDBACK.md" | sort -u)
    for id in $fb; do grep -q "$id" "$q/FEEDBACK_INTAKE.md" 2>/dev/null || new=$((new+1)); done
    printf '    phản hồi người dùng: %s dòng, %s chưa chuyển cho team code\n' "$(printf '%s\n' "$fb" | grep -c FB-)" "$new"
  fi
  local rel; rel=$(grep -m1 -E '^NGÀY PHÁT HÀNH:' "$m/METRICS.md" 2>/dev/null | grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}')
  [ -n "$rel" ] && printf '    ngày phát hành: %s\n' "$rel"
  # số đếm của Ops/Infra đổi giữa phiên → không đưa vào ảnh chụp --stable (việc thoát đã làm đổi ảnh chụp)
  [ "$STABLE" != 1 ] && [ -f "$dir/handoff/OPS.md" ] && ops_brief "$dir/handoff/OPS.md"
  # infra_brief tự bỏ dòng URL khi --stable, nhưng vẫn in `infra QUYẾT:` để câu hỏi mới gọi được CEO
  [ -f "$dir/handoff/INFRA.md" ] && infra_brief "$dir/handoff/INFRA.md"
  return 0
}

# ops_brief FILE — handoff/OPS.md của Platform Ops: `ops: <n> xong · <m> vướng TAY (<mã…>)`.
# Mẫu FORMATS.md: 5 cột, ô 1 là mã việc (asc.app, play.sa…), ô 3 là trạng thái, đúng một trong
# `xong` | `đã có` | `vướng TAY` | `bỏ` (không tính) | `chưa xong`:
#   | Mã việc | Việc | Trạng thái | Kết quả / link | Ghi chú |
#   | asc.app | app record App Store Connect | xong | APP_STORE_APP_ID 67… | |
#   | asc.subs | subscription group + sản phẩm | vướng TAY | | vướng TAY: ký Paid Apps Agreement … |
# Bảng cũ (ít hơn 5 cột, hoặc ô 3 không phải trạng thái) thì lấy ô đầu tiên từ ô 2 trở đi bắt đầu bằng một trạng thái.
ops_brief() {
  awk -F'|' '
    function trim(x) { gsub(/^[ \t]+|[ \t]+$/, "", x); return x }
    function st(v) { return v ~ /^(xong|đã có)/ ? "d" : v ~ /^vướng TAY/ ? "b" : v ~ /^bỏ/ ? "x" : v ~ /^chưa xong/ ? "w" : "" }
    /^\|/ && NF > 3 {
      code = trim($2); if (code !~ /^[a-z0-9]+\.[a-z0-9.-]+$/) next
      k = (NF > 6) ? st(trim($4)) : ""
      for (i = 3; k == "" && i < NF; i++) k = st(trim($i))
      if (k == "d") d++
      else if (k == "b") { b++; bl = bl (bl == "" ? "" : " ") code }
      else if (k == "w") { w++; wl = wl (wl == "" ? "" : " ") code }
    }
    END { printf "    ops: %d xong · %d vướng TAY", d, b; if (b) printf " (%s)", bl; if (w) printf " · %d chưa xong (%s)", w, wl; printf "\n" }' "$1"
}

# infra_brief FILE — handoff/INFRA.md của Infra: `infra: API <url> · trang tĩnh <url>` (bỏ khi --stable),
# và `infra QUYẾT: <Lý do>` khi có mục `## Cần CEO quyết` chứa dòng `Lý do:` (in cả khi --stable, SPEC §12.6).
# Mẫu FORMATS.md: bảng URL production, ô đầu bắt đầu bằng `Trang tĩnh` / `Backend`, URL https đầu tiên là URL production:
#   | Thứ | URL production | Nơi chạy | Cách deploy lại | Healthcheck | Ngày kiểm |
#   | Trang tĩnh: chính sách quyền riêng tư | https://<slug>-legal.pages.dev/legal/privacy | Cloudflare Pages | … | 200 | 2026-12-04 |
#   | Backend API | https://<slug>-api.<miền> | server /srv/izi/<slug> | … | /health 200 | 2026-12-04 |
# Dòng Backend chưa có URL thì in ô thứ hai (vd `thiếu server`, `không cần`). Không có bảng thì đọc dòng `API_BASE_URL:`.
infra_brief() {
  local out ask
  if [ "$STABLE" != 1 ]; then
    out=$(awk -F'|' '
      function trim(x) { gsub(/^[ \t]+|[ \t]+$/, "", x); return x }
      /^\|/ && NF > 3 {
        k = trim($2); lab = ""
        if (k ~ /^(API|Api|api|Backend|backend)/) lab = "API"
        else if (k ~ /^[Tt]rang tĩnh/) lab = "trang tĩnh"
        if (lab == "" || seen[lab]++) next
        u = ""; if (match($0, /https?:\/\/[^ |)<>`]+/)) u = substr($0, RSTART, RLENGTH)
        if (u == "") u = trim($3)
        if (u != "") out = out (out == "" ? "" : " · ") lab " " u
      }
      END { printf "%s", out }' "$1")
    [ -n "$out" ] || out=$(grep -m1 -oE '^API_BASE_URL:[[:space:]]*https?://[^[:space:]|]+' "$1" | sed -E 's/^API_BASE_URL:[[:space:]]*/API /')
    printf '    infra: %s\n' "${out:-(chưa có URL production)}"
  fi
  ask=$(awk '/^## /{ f = ($0 ~ /^## Cần CEO quyết/); next }
             f && /^[ \t>*-]*Lý do:/{ sub(/^[ \t>*-]*Lý do:[ \t]*/, ""); print; exit }' "$1" | cut -c1-180)
  [ -n "$ask" ] && printf '    infra QUYẾT: %s\n' "$ask"
  return 0
}

# brand_brief — bảng `## Kênh` của company/BRAND.md + dòng `TAY:` của lượt company.brand gần nhất, để CEO thấy
# kênh chưa khớp (không chỉ dựa vào dòng đếm của agent). Cột: | Nền tảng | Phạm vi | … | Trạng thái (ô 9) | Kiểm lần cuối |
brand_brief() {
  local f="$C/BRAND.md" lg t
  [ -f "$f" ] || return 0
  echo "== THƯƠNG HIỆU company/BRAND.md"
  awk -F'|' '
    function trim(x) { gsub(/^[ \t]+|[ \t]+$/, "", x); return x }
    /^## Kênh/ { k = 1; next } /^## / { k = 0 }
    k && /^\|/ && NF >= 11 {
      p = trim($2); st = trim($10)
      if (p == "" || p ~ /^-+$/ || p == "Nền tảng") next
      if (st ~ /^(khớp|đã sửa|đề xuất handle)/) ok++
      else if (st ~ /^bỏ/) skip++
      else { bad++; bl = bl (bl == "" ? "" : ", ") p "/" trim($3) " " st }
    }
    END { printf "    kênh: %d khớp · %d chưa xong", ok, bad; if (bad) printf " (%s)", bl; if (skip) printf " · %d bỏ", skip; printf "\n" }' "$f"
  lg=$(job_field company.brand log)
  if [ -n "$lg" ] && [ -f "$ROOT/$lg" ]; then
    t=$(grep -E '^TAY:' "$ROOT/$lg" | tail -1 | cut -c1-400)
    case "$t" in ''|'TAY: không'*) ;; *) printf '    brand %s\n' "$t" ;; esac
  fi
}

cmd_status() {
  local stable="${1:-}" inbox=0
  STABLE=0; [ "$stable" = "--stable" ] && STABLE=1
  [ -f "$C/INBOX.md" ] && inbox=$(grep -cE '^### .*\[MỞ\]' "$C/INBOX.md")
  if [ "$stable" = "--stable" ]; then printf '== CÔNG TY STATUS %s · inbox mở %s\n' "$(kv "$C/STATE.md" STATUS)" "$inbox"
  else printf '== CÔNG TY STATUS %s · %s · inbox mở %s\n' "$(kv "$C/STATE.md" STATUS)" "$(date '+%Y-%m-%d %H:%M %a')" "$inbox"; fi
  echo "== VIỆC CHẠY NỀN"; cmd_ps "$stable" | sed 's/^/  /'
  if [ "$STABLE" != 1 ]; then
    local od; od=$(inbox_overdue | tr '\n' ' ' | sed 's/ $//')
    [ -n "$od" ] && printf '== TỰ CHỌN: anh chưa trả lời quá %sh → chọn phương án em khuyên (PIPELINE "Anh để lâu không trả lời"): %s\n' "$(cfg TỰ_CHỌN_SAU 0)" "$od"
  fi
  local lab ld top=""
  for lab in $(labs); do
    ld="$ROOT/$lab"
    echo "== LAB (izi-scout) $lab/"
    state_brief "$ld/scout/STATE.md" "scout"
    if [ "$STABLE" != 1 ] && [ -f "$ld/scout/IDEAS.md" ]; then
      printf '    ý tưởng: %s validated · %s approved · %s handed-off · %s parked · %s killed\n' "$(count_col "$ld/scout/IDEAS.md" 7 validated)" "$(count_col "$ld/scout/IDEAS.md" 7 approved)" "$(count_col "$ld/scout/IDEAS.md" 7 'handed-off|building|live')" "$(count_col "$ld/scout/IDEAS.md" 7 parked)" "$(count_col "$ld/scout/IDEAS.md" 7 killed)"
      top=$(awk -F'|' 'NR>2 && NF>8 { for(i=2;i<=9;i++) gsub(/^[ \t]+|[ \t]+$/,"",$i); if ($2 ~ /^IDEA-/) printf "%d\t      %s %s · %s đ · %s · %s · vòng %s\n", $6+0, $2, $3, $6, $7, $8, $9 }' "$ld/scout/IDEAS.md" | sort -rn | head -3 | cut -f2-)
      [ -n "${top:-}" ] && printf '    điểm cao nhất:\n%s\n' "$top"
    fi
    [ -f "$ld/mkt/STATE.md" ] && state_brief "$ld/mkt/STATE.md" "thử ý tưởng (mkt t0)"
  done
  brand_brief
  apps | while IFS='|' read -r slug idea stage mkt dir; do app_brief "$slug" "$idea" "$stage" "$mkt" "$dir"; done
  return 0
}

cmd_digest() {
  local want="${1:-}" found=0
  [ -n "$want" ] || die "dùng: digest <app>"
  apps | while IFS='|' read -r slug idea stage mkt dir; do
    [ "$slug" = "$want" ] || continue
    app_brief "$slug" "$idea" "$stage" "$mkt" "$dir"
    local q="$dir/qa" m="$dir/mkt" f
    if [ -f "$q/STATE.md" ]; then echo "-- team: 6 dòng nhật ký cuối"; grep -E '^- ' "$q/STATE.md" | tail -6 | cut -c1-220; fi
    if [ -f "$q/BLOCKERS.md" ]; then echo "-- team: blocker đang mở"; grep -iE 'open|mở' "$q/BLOCKERS.md" | head -5 | cut -c1-220; fi
    if [ -f "$m/STATE.md" ]; then echo "-- marketing: việc người thật"; awk '/^## Việc người thật/{f=1;next} /^## /{f=0} f' "$m/STATE.md" | head -8 | cut -c1-220; fi
    if [ -f "$m/WEEKLY_REPORT.md" ]; then echo "-- marketing: báo cáo tuần (15 dòng đầu)"; head -15 "$m/WEEKLY_REPORT.md" | cut -c1-220; fi
    if [ -f "$m/METRICS.md" ]; then echo "-- phễu sản phẩm (3 dòng cuối)"; awk '/^## Phễu sản phẩm/{f=1} f' "$m/METRICS.md" | grep -E '^\|' | tail -3 | cut -c1-300; fi
    echo "-- việc chạy nền của app này"
    for f in "$J/$slug".*.job; do
      [ -f "$f" ] || continue
      local n; n=$(basename "$f" .job)
      printf '%s: ' "$n"; if job_alive "$n"; then echo "đang chạy $(ago $((NOW-$(job_field "$n" start))))"; else echo "đã thoát ($(cat "$J/$n.exit" 2>/dev/null || echo '?'))"; fi
      tail -4 "$ROOT/$(job_field "$n" log)" 2>/dev/null | cut -c1-220 | sed 's/^/    /'
    done
    echo found > "$J/.digest-found"
  done
  if [ -f "$J/.digest-found" ]; then rm -f "$J/.digest-found"; else die "không có app '$want' trong PORTFOLIO.md"; fi
}

# ---------- màn hình theo dõi cho người ----------
job_state_dir() { # tên việc → thư mục trạng thái của team con (scout/ qa/ mkt/)
  local d; d=$(job_field "$1" dir)
  # ops/infra/brand (izi-company) không có STATE riêng: trỏ vào thư mục không có STATE.md để không hiện nhầm STATE của team code
  case "${1##*.}" in scout|spec|review) printf '%s/scout' "$d" ;; mkt|mkttick) printf '%s/mkt' "$d" ;; ops|infra|brand) printf '%s/.izi-company' "$d" ;; *) printf '%s/qa' "$d" ;; esac
}

cmd_live() {
  local f name sd a t st n=0 open=0 label last code end
  label="io.izisoft.company.$(basename "$ROOT" | tr -c 'A-Za-z0-9\n' '-')"
  st=$(kv "$C/STATE.md" STATUS)
  printf '🏢 %s · %s · %s\n' "$(cfg TÊN "$(basename "$ROOT")")" "${st:-?}" "$(date '+%H:%M:%S %d-%m')"
  if launchctl list 2>/dev/null | grep -q "$label"; then printf '   lịch tự động: BẬT'; else printf '   lịch tự động: TẮT (bật: bash company/bin/company.sh install-cron)'; fi
  last=$(tail -1 "$C/runs/cron.log" 2>/dev/null | cut -c1-110); [ -n "$last" ] && printf ' · lượt gần nhất: %s' "$last"
  printf '\n'
  if hq_running; then printf '   trụ sở: http://127.0.0.1:%s/\n' "$(hq_port)"; else echo "   trụ sở: tắt (bật: bash company/bin/company.sh hq start)"; fi
  if [ -n "$(cfg CHROME_PROFILE_DIR "")" ]; then
    printf '   trình duyệt: profile "%s"' "$(cfg CHROME_PROFILE_DIR)"
    [ -n "$(cfg CHROME_DEVICE_ID "")" ] || printf ' · CHƯA GHÉP (chạy /company-setup accounts)'
    pgrep -x "Google Chrome" >/dev/null 2>&1 && printf ' · Chrome đang mở\n' || printf ' · Chrome ĐANG TẮT (mở: bash company/bin/company.sh chrome)\n'
  fi
  case "$st" in PAUSED*) echo "   ⏸ công ty đang PAUSED: không lượt nào chạy cho tới khi anh gõ /company resume" ;; esac

  echo; echo "▶ ĐANG CHẠY"
  for f in "$J"/*.job; do
    [ -f "$f" ] || continue
    name=$(basename "$f" .job); job_alive "$name" || continue
    n=$((n+1)); sd=$(job_state_dir "$name")
    printf '  %s · đã chạy %s · lệnh: %s\n' "$name" "$(ago $((NOW-$(job_field "$name" start))))" "$(job_field "$name" prompt | cut -c1-70)"
    if [ -f "$sd/STATE.md" ]; then
      state_brief "$sd/STATE.md" "trạng thái" | sed 's/^/  /'
      t=$(grep -E '^- ' "$sd/STATE.md" | tail -1 | cut -c1-200); [ -n "$t" ] && printf '      việc vừa xong: %s\n' "${t#- }"
    fi
    for a in "$sd"/.agents/*; do
      [ -f "$a" ] || continue
      t=$(grep -m1 '^started=' "$a" | cut -d= -f2); case "$t" in ''|*[!0-9]*) t=$NOW ;; esac
      printf '      👤 %s · %s\n' "$(grep -m1 '^agent_type=' "$a" | cut -d= -f2 | sed 's/^izi-[a-z]*://')" "$(ago $((NOW-t)))"
    done
  done
  [ "$n" = 0 ] && echo "  (không có team nào đang chạy)"

  echo; echo "✔ VỪA XONG"
  ls -t "$J"/*.exit 2>/dev/null | head -4 | while read -r f; do
    name=$(basename "$f" .exit); job_alive "$name" && continue
    code=$(cat "$f" 2>/dev/null); end=$(stat -f %m "$f" 2>/dev/null || stat -c %Y "$f" 2>/dev/null || echo "$NOW")
    if [ "$code" = 0 ]; then printf '  %s · xong %s trước\n' "$name" "$(ago $((NOW-end)))"
    else printf '  %s · CHẾT mã %s, %s trước · xem %s\n' "$name" "$code" "$(ago $((NOW-end)))" "$(job_field "$name" log)"; fi
  done

  echo; echo "✋ CHỜ ANH"
  [ -f "$C/INBOX.md" ] && open=$(grep -cE '^### .*\[MỞ\]' "$C/INBOX.md")
  if [ "$open" -gt 0 ]; then
    grep -E '^### .*\[MỞ\]' "$C/INBOX.md" | sed -E 's/^### /  /; s/ \[MỞ\]/:/' | cut -c1-160
    echo "  trả lời: /company approve <mã> <lựa chọn>  ·  chi tiết: company/INBOX.md"
  else echo "  (không có gì)"; fi

  echo; echo "→ KẾ TIẾP"
  awk '/^## Việc kế tiếp/{f=1;next} /^## /{f=0} f && NF' "$C/STATE.md" 2>/dev/null | head -5 | cut -c1-180 | sed 's/^/  /'
  if [ "$n" = 0 ] && [ "$open" -gt 0 ]; then echo; echo "⚠ Cả công ty đang đứng yên chờ anh trả lời mục ở trên."; fi
  if [ -s "$C/PORTFOLIO.md" ] && [ -n "$(apps)" ]; then echo; echo "APP"; apps | while IFS='|' read -r slug idea stage mkt dir; do printf '  %s (%s) · %s · marketing %s\n' "$slug" "$idea" "$stage" "$mkt"; done; fi
  return 0
}

cmd_watch() { # màn hình tự làm mới; Ctrl+C để thoát
  local every="${1:-5}"
  case "$every" in ''|*[!0-9]*) every=5 ;; esac
  while :; do clear; NOW=$(date +%s); cmd_live; printf '\n(tự làm mới mỗi %ss · Ctrl+C để thoát)\n' "$every"; sleep "$every"; done
}

# ---------- mục INBOX anh để lâu: điều phối tự chọn phương án em khuyên ----------
# inbox_wait — mỗi mục loại H đang [MỞ] mà chưa có dòng `→ Trả lời`: "mã<TAB>số giây đã chờ".
# Lúc thấy mục lần đầu ghi vào .jobs/.inbox-seen (INBOX chỉ có ngày, không có giờ).
inbox_wait() {
  [ -f "$C/INBOX.md" ] || return 0
  local code t
  touch "$J/.inbox-seen"
  for code in $(awk '/^### /{ if (id!="" && !ans) print id; id=""; ans=0; if ($0 ~ /\[MỞ\]/) id=$2; next }
                     /^→ Trả lời/{ans=1} END{ if (id!="" && !ans) print id }' "$C/INBOX.md" | grep -E '^H-[0-9]+$'); do
    t=$(awk -v c="$code" '$1==c{print $2; exit}' "$J/.inbox-seen")
    case "$t" in ''|*[!0-9]*) t=$NOW; printf '%s %s\n' "$code" "$t" >> "$J/.inbox-seen" ;; esac
    printf '%s\t%s\n' "$code" $((NOW-t))
  done
}
# inbox_meanwhile — mã các mục INBOX có dòng `Trong lúc chờ:` (việc tay không chặn: dự phòng đang chạy),
# bất kể dòng đó đứng trước hay sau `→ Trả lời`.
inbox_meanwhile() {
  [ -f "$C/INBOX.md" ] || return 0
  awk '/^### /{ id=$2; next } id!="" && /^[ \t>*-]*Trong lúc chờ:/{ print id; id="" }' "$C/INBOX.md"
}
# inbox_overdue — mã H chờ quá TỰ_CHỌN_SAU giờ, chưa từng đưa điều phối xét tự chọn, và hôm nay
# chưa hết TỰ_CHỌN_MỖI_NGÀY lượt (chặn vòng lặp tự chọn → 0 KEEP → mục mới → tự chọn… đốt token cả ngày).
# Mục có `Trong lúc chờ:` không bao giờ tự chọn (SPEC §12.15): dự phòng đã chạy, không có gì để chọn thay anh.
inbox_overdue() {
  local h cap used code age mw
  h=$(cfg TỰ_CHỌN_SAU 0); case "$h" in ''|*[!0-9]*) h=0 ;; esac
  [ "$h" -gt 0 ] || return 0
  cap=$(cfg TỰ_CHỌN_MỖI_NGÀY 3); case "$cap" in ''|*[!0-9]*) cap=3 ;; esac
  used=$(grep -c " $TODAY\$" "$J/.autopick-fired" 2>/dev/null); used=${used:-0}
  mw=" $(inbox_meanwhile | tr '\n' ' ')"
  inbox_wait | while IFS="$(printf '\t')" read -r code age; do
    case "$mw" in *" $code "*) continue ;; esac
    [ "$used" -lt "$cap" ] || continue
    [ "$age" -ge $((h*3600)) ] || continue
    grep -q "^$code " "$J/.autopick-fired" 2>/dev/null && continue
    echo "$code"; used=$((used+1))
  done
}

# ---------- lượt theo lịch ----------
fingerprint() { { cmd_status --stable; cksum "$C/INBOX.md" 2>/dev/null; } | cksum | cut -d' ' -f1; }

cmd_tick() { # $1 = --force: bỏ qua phép so "có gì đổi" (anh bấm Chạy lượt ngay ở Trụ sở)
  # --job <việc>: việc nền vừa thoát (wrapper của cmd_run gọi) · --pending: gọi lại cho việc thoát trong lúc đang có lượt
  local force="${1:-}" st need="" fp last gap hour rh flags log lt rc sid od code ev=""
  case "$force" in
    --job) ev="việc ${2:-?} xong"; force="" ;;
    --pending) ev="$(sort -u "$J/.tick-pending" 2>/dev/null | tr '\n' ' ' | sed 's/ $//')"; ev="việc ${ev:-?} xong trong lúc có lượt"; rm -f "$J/.tick-pending"; force="" ;;
  esac
  # dấu "launchd vừa gọi" cho Trụ sở tính lượt kế; lượt anh bấm (--force) và lượt do việc xong không phải lịch nên không ghi
  [ "$force" = "--force" ] || [ -n "$ev" ] || date +%s > "$J/.tick-seen"
  TICK_LOCK="$J/.tick.lock"
  if ! mkdir "$TICK_LOCK" 2>/dev/null; then
    lt=$(cat "$TICK_LOCK/at" 2>/dev/null || echo 0)
    if [ $((NOW-lt)) -gt 5400 ]; then rm -rf "$TICK_LOCK"; mkdir "$TICK_LOCK" 2>/dev/null || exit 0
    else
      # đang có lượt: ghi lại việc vừa xong, lượt đang chạy xong sẽ gọi thêm một lượt cho nó
      [ "${1:-}" = "--job" ] && { echo "${2:-?}" >> "$J/.tick-pending"; echo "$(date '+%H:%M') việc ${2:-?} xong trong lúc có lượt — gọi lượt sau khi lượt này xong"; }
      exit 0
    fi
  fi
  echo "$NOW" > "$TICK_LOCK/at"
  trap 'rm -rf "$TICK_LOCK"' EXIT
  st=$(kv "$C/STATE.md" STATUS)
  case "$st" in PAUSED*) echo "$(date '+%H:%M') công ty đang PAUSED — bỏ qua"; exit 0 ;; esac
  if [ "$force" = "--force" ]; then need="anh bấm chạy ngay"
  elif [ -n "$ev" ]; then need="$ev"
  else
    fp=$(fingerprint); last=$(cat "$J/.last-fp" 2>/dev/null || echo "")
    [ "$fp" != "$last" ] && need="trạng thái đổi"
    [ "$(cat "$J/.last-day" 2>/dev/null)" != "$TODAY" ] && need="${need:+$need, }lượt đầu ngày"
    rh=$(cfg GIỜ_BÁO_CÁO 08); hour=$(date +%H)
    if [ "$hour" -ge "${rh#0}" ] 2>/dev/null && [ ! -f "$C/reports/$TODAY.md" ]; then need="${need:+$need, }tới giờ báo cáo"; fi
    gap=$(cfg TICK_MAX_GAP_HOURS 6); lt=$(cat "$J/.last-llm" 2>/dev/null || echo 0)
    [ $((NOW-lt)) -gt $((gap*3600)) ] && need="${need:+$need, }quá ${gap}h chưa điều phối"
  fi
  od=$(inbox_overdue | tr '\n' ' ' | sed 's/ $//')
  [ -n "$od" ] && [ "$force" != "--force" ] && need="${need:+$need, }anh chưa trả lời quá $(cfg TỰ_CHỌN_SAU 0)h: $od"
  if [ -z "$need" ]; then echo "$(date '+%H:%M') không có gì đổi — không gọi Claude"; exit 0; fi
  mkdir -p "$C/runs/$TODAY"; log="$C/runs/$TODAY/tick-$(date +%H%M).log"
  flags=$(cfg CHILD_FLAGS "")
  sid=$(new_sid)
  # sổ lượt cho Trụ sở: lượt nào đang chạy, phiên nào, log đâu; xong thì thêm end/rc
  { echo "pid=$$"; echo "sid=$sid"; echo "start=$(date +%s)"; echo "log=${log#$ROOT/}"; echo "reason=$need"; } | write_atomic "$J/.tick-last"
  echo "$(date '+%H:%M') gọi /company tick ($need) → ${log#$ROOT/}"
  ( cd "$ROOT" || exit 1
    sec=$(secrets_path); if [ -f "$sec" ]; then set -a; . "$sec"; set +a; fi
    export IZI_COMPANY=1 CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS="${CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS:-0}"
    if [ -n "$sid" ]; then set -- --session-id "$sid"; else set --; fi
    # shellcheck disable=SC2086
    "$CLAUDE_BIN" "$@" -p "/izi-company:company tick" $flags 2>&1 | grep --line-buffered -v "^Permission allow rule "
    exit "${PIPESTATUS[0]}" ) >"$log" 2>&1
  rc=$?
  { cat "$J/.tick-last" 2>/dev/null; echo "end=$(date +%s)"; echo "rc=$rc"; } | write_atomic "$J/.tick-last"
  if [ "$rc" != 0 ]; then
    # lượt hỏng (hết hạn mức, mất mạng, sai model…): không ghi dấu, lượt sau thử lại
    echo "$(date '+%H:%M') LỖI: /company tick thoát mã $rc — lượt sau thử lại · $(tail -1 "$log" 2>/dev/null | cut -c1-160)"
    return 0
  fi
  # mục quá hạn đã đưa điều phối xét một lần: tự chọn được hay không (cần tay anh) cũng không gọi lại vì nó
  for code in $od; do printf '%s %s\n' "$code" "$TODAY" >> "$J/.autopick-fired"; done
  echo "$NOW" > "$J/.last-llm"; echo "$TODAY" > "$J/.last-day"
  NOW=$(date +%s); fingerprint > "$J/.last-fp"
  # có việc xong trong lúc lượt này chạy → một lượt nữa (nền, đợi lượt này nhả khoá)
  if [ -s "$J/.tick-pending" ]; then
    ( cd "$ROOT" && sleep 3 && IZI_COMPANY_ROOT="$ROOT" exec nohup bash "$SELF" tick --pending ) >> "$C/runs/cron.log" 2>&1 </dev/null &
  fi
}

cmd_kick() { # gọi một lượt điều phối ngay, chạy nền (Trụ sở: nút "Chạy lượt ngay", và sau khi anh trả lời INBOX)
  local lt
  case "$(kv "$C/STATE.md" STATUS)" in PAUSED*) echo "CÔNG TY ĐANG TẠM DỪNG — bấm Chạy tiếp trước"; exit 5 ;; esac
  if [ -d "$J/.tick.lock" ]; then
    lt=$(cat "$J/.tick.lock/at" 2>/dev/null); case "$lt" in ''|*[!0-9]*) lt=$NOW ;; esac
    [ $((NOW-lt)) -gt 5400 ] || { echo "ĐANG CÓ LƯỢT — đợi lượt này xong"; exit 3; }
  fi
  mkdir -p "$C/runs"
  ( cd "$ROOT" && IZI_COMPANY_ROOT="$ROOT" exec nohup bash "$SELF" tick --force ) >> "$C/runs/cron.log" 2>&1 </dev/null &
  echo "ĐÃ GỌI LƯỢT ĐIỀU PHỐI"
}

# ---------- Trụ sở (HQ): hq.py phục vụ trang hq.html ở 127.0.0.1 ----------
LAUNCHCTL="${IZI_LAUNCHCTL:-launchctl}"   # test thay bằng script giả để không đụng launchd thật
cron_label() { printf 'io.izisoft.company.%s' "$(basename "$ROOT" | tr -c 'A-Za-z0-9\n' '-')"; }
hq_port_cfg() { local p; p=$(cfg HQ_PORT 7710); case "$p" in ''|*[!0-9]*) p=7710 ;; esac; printf '%s' "$p"; }
hq_port() { local p; p=$(cat "$J/hq.port" 2>/dev/null); case "$p" in ''|*[!0-9]*) p=$(hq_port_cfg) ;; esac; printf '%s' "$p"; }
hq_ping() { curl -s -m 2 "http://127.0.0.1:$1/api/ping" 2>/dev/null | grep -qE '"ok"[[:space:]]*:[[:space:]]*true'; }
# hq_pid — pid trong hq.pid nếu tiến trình còn sống VÀ đúng là Trụ sở (pid cũ có thể đã thuộc chương trình khác)
hq_pid() {
  local pid; pid=$(cat "$J/hq.pid" 2>/dev/null)
  case "$pid" in ''|*[!0-9]*) return 1 ;; esac
  kill -0 "$pid" 2>/dev/null && ps -p "$pid" -o command= 2>/dev/null | grep -qE 'hq\.py|hq serve' && printf '%s' "$pid"
}
hq_running() { hq_pid >/dev/null && hq_ping "$(hq_port)"; }
hq_public() { cfg HQ_PUBLIC_HOST "" | tr 'A-Z' 'a-z'; }
hq_free_port() { # cổng trống đầu tiên từ $1 (thử tối đa +20); đã mở ra mạng thì đường hầm trỏ cố định → chỉ thử đúng $1
  local p="$1" i=0 max=20
  [ -n "$(hq_public)" ] && max=0
  while [ $i -le $max ]; do
    python3 -c 'import socket,sys
s=socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("127.0.0.1", int(sys.argv[1])))' "$((p+i))" 2>/dev/null && { printf '%s' "$((p+i))"; return 0; }
    i=$((i+1))
  done
  return 1
}
hq_token() { # $J/hq.token: 32 hex, quyền 600 — không bao giờ in ra
  if [ -s "$J/hq.token" ]; then chmod 600 "$J/hq.token"; return 0; fi
  local t; t=$(od -An -tx1 -N16 /dev/urandom 2>/dev/null | tr -d ' \n')
  [ ${#t} = 32 ] || t=$(python3 -c 'import secrets;print(secrets.token_hex(16))')
  ( umask 077; printf '%s' "$t" > "$J/.hq.token.tmp.$$" ) && mv -f "$J/.hq.token.tmp.$$" "$J/hq.token"
  chmod 600 "$J/hq.token"
}
hq_need() {
  command -v python3 >/dev/null 2>&1 || { echo "thiếu python3 — Trụ sở cần python3 (xcode-select --install hoặc brew install python)"; exit 1; }
  [ -f "$C/bin/hq.py" ] || { echo "thiếu company/bin/hq.py — chạy /company-setup check"; exit 1; }
}
hq_kill() { # tắt Trụ sở đang chạy (nếu có); trả 0 khi đã tắt một tiến trình
  local pid i=0
  pid=$(hq_pid) || { rm -f "$J/hq.pid"; return 1; }
  kill -TERM "$pid" 2>/dev/null
  while kill -0 "$pid" 2>/dev/null && [ $i -lt 25 ]; do sleep 0.2; i=$((i+1)); done
  kill -0 "$pid" 2>/dev/null && kill -KILL "$pid" 2>/dev/null
  # launchd (KeepAlive) có thể đã bật lại và ghi hq.pid mới: chỉ xoá khi file vẫn là pid vừa tắt
  [ "$(cat "$J/hq.pid" 2>/dev/null)" = "$pid" ] && rm -f "$J/hq.pid"
  return 0
}
hq_start() { # in dòng `TRỤ SỞ: …` (hợp đồng với skill) hoặc báo không lên
  local p pid i=0
  hq_need
  if hq_pid >/dev/null; then
    # đang chạy (có thể vừa được launchd bật lại): chờ nó trả lời một lúc trước khi kết luận là treo
    while [ $i -lt 25 ]; do hq_ping "$(hq_port)" && { echo "TRỤ SỞ: http://127.0.0.1:$(hq_port)/"; return 0; }; sleep 0.2; i=$((i+1)); done
    hq_kill
  fi
  hq_token
  p=$(hq_free_port "$(hq_port_cfg)") || { echo "TRỤ SỞ KHÔNG LÊN — xem company/runs/hq.log"; exit 1; }
  mkdir -p "$C/runs"
  ( cd "$ROOT" && IZI_COMPANY_ROOT="$ROOT" exec nohup bash "$SELF" hq serve --port "$p" ) >> "$C/runs/hq.log" 2>&1 </dev/null &
  pid=$!; i=0
  while [ $i -lt 25 ]; do
    hq_ping "$p" && { echo "TRỤ SỞ: http://127.0.0.1:$p/"; return 0; }
    kill -0 "$pid" 2>/dev/null || break
    sleep 0.2; i=$((i+1))
  done
  kill -TERM "$pid" 2>/dev/null
  echo "TRỤ SỞ KHÔNG LÊN — xem company/runs/hq.log"; exit 1
}

# ---------- Trụ sở từ xa: Cloudflare Tunnel (cloudflared) + Access; dựng bằng hq_tunnel.py qua API ----------
tunnel_name() { printf 'izi-hq-%s' "$(basename "$ROOT" | tr 'A-Z' 'a-z' | tr -c 'a-z0-9\n' '-' | cut -c1-50)"; }
tunnel_label() { printf '%s.tunnel' "$(cron_label)"; }
tunnel_plist_path() { printf '%s/Library/LaunchAgents/%s.plist' "$HOME" "$(tunnel_label)"; }
cloudflared_bin() {
  local b; b=$(command -v cloudflared 2>/dev/null) || b=""
  [ -n "$b" ] || for b in /opt/homebrew/bin/cloudflared /usr/local/bin/cloudflared; do [ -x "$b" ] && break; b=""; done
  [ -n "$b" ] && printf '%s' "$b"
}
tunnel_alive() { # chỉ đường hầm của workspace này (agent launchd theo nhãn riêng); máy khác macOS mới dò tiến trình
  if [ "$(uname)" = Darwin ]; then "$LAUNCHCTL" print "gui/$(id -u)/$(tunnel_label)" 2>/dev/null | grep -q "state = running"
  else pgrep -f "cloudflared.*tunnel.*run" >/dev/null 2>&1; fi
}
cf_key() { if secret_has CLOUDFLARE_HQ_API_TOKEN; then echo CLOUDFLARE_HQ_API_TOKEN; else echo CLOUDFLARE_API_TOKEN; fi; }
cf_py() { # hq_tunnel.py với khoá Cloudflare trong môi trường (không qua đối số dòng lệnh); ưu tiên token riêng của Trụ sở
  [ -f "$C/bin/hq_tunnel.py" ] || { echo "thiếu company/bin/hq_tunnel.py — chạy /company-setup check"; return 2; }
  CF_API_TOKEN=$(cmd_secret_get "$(cf_key)") CF_ACCOUNT_ID=$(cmd_secret_get CLOUDFLARE_ACCOUNT_ID) \
    python3 "$C/bin/hq_tunnel.py" "$@"
}
tunnel_plist() { # LABEL SELF — cloudflared luôn bật như Trụ sở
  cat <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$1</string>
  <key>ProgramArguments</key><array><string>/bin/bash</string><string>$2</string><string>hq</string><string>tunnel</string><string>run</string></array>
  <key>WorkingDirectory</key><string>$ROOT</string>
  <key>KeepAlive</key><true/>
  <key>RunAtLoad</key><true/>
  <key>ThrottleInterval</key><integer>30</integer>
$(plist_env)
  <key>StandardOutPath</key><string>$C/runs/tunnel.log</string>
  <key>StandardErrorPath</key><string>$C/runs/tunnel.log</string>
</dict></plist>
EOF
}
tunnel_install() { # cài/khởi động lại agent launchd của đường hầm (macOS)
  local pl; pl=$(tunnel_plist_path)
  [ "$(uname)" = Darwin ] || { echo "đường hầm: chạy tay bằng bash company/bin/company.sh hq tunnel run (không phải macOS)"; return 0; }
  mkdir -p "$(dirname "$pl")" "$C/runs"
  tunnel_plist "$(tunnel_label)" "$C/bin/company.sh" > "$pl"
  la_load "$(tunnel_label)" "$pl"
}
cmd_hq_tunnel() {
  local sub="${1:-status}" host emails port rc i=0 b
  case "$sub" in
    setup)
      host="${2:-$(hq_public)}"; emails="${3:-$(cfg HQ_ALLOW_EMAIL "")}"
      [ -n "$host" ] || die "dùng: hq tunnel setup <tên miền, vd hq.izisoft.io> <email,…>"
      [ -n "$emails" ] || die "cần email được vào Trụ sở: hq tunnel setup $host <email,…>"
      secret_has "$(cf_key)" || { echo "thiếu CLOUDFLARE_API_TOKEN (hoặc CLOUDFLARE_HQ_API_TOKEN riêng cho Trụ sở) — lưu: pbpaste | bash company/bin/company.sh secret-set CLOUDFLARE_API_TOKEN (quyền: Account › Cloudflare Tunnel Edit, Access: Apps and Policies Edit, Access: Organizations… Read; Zone › DNS Edit)"; exit 2; }
      secret_has CLOUDFLARE_ACCOUNT_ID || { echo "thiếu CLOUDFLARE_ACCOUNT_ID — lưu bằng secret-set"; exit 2; }
      b=$(cloudflared_bin) || b=""
      if [ -z "$b" ]; then
        command -v brew >/dev/null 2>&1 || { echo "thiếu cloudflared — cài: https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/downloads/"; exit 2; }
        echo "cài cloudflared (brew)…"; brew install cloudflared >/dev/null 2>&1 || { echo "brew install cloudflared lỗi"; exit 2; }
      fi
      port=$(hq_port_cfg)
      cf_py setup --config "$C/CONFIG.md" --host "$host" --emails "$emails" --port "$port" --name "$(tunnel_name)"; rc=$?
      [ $rc = 0 ] || exit $rc
      cf_py token --name "$(tunnel_name)" | cmd_secret_set HQ_TUNNEL_TOKEN >/dev/null || { echo "không lấy được token đường hầm"; exit 4; }
      decide "anh" "-" "mở Trụ sở ra mạng: https://$host/ (Cloudflare Access: $emails)" "hq tunnel setup"
      # khởi động lại Trụ sở: nạp hq.py mới (biết xác minh Access) và nghe đúng cổng đường hầm trỏ tới
      hq_kill >/dev/null && echo "khởi động lại Trụ sở (cổng $port)"
      if [ -f "$HOME/Library/LaunchAgents/$(cron_label).hq.plist" ]; then
        while [ $i -lt 40 ] && ! hq_running; do sleep 0.5; i=$((i+1)); done   # launchd tự bật lại
      fi
      hq_running || hq_start >/dev/null
      tunnel_install
      i=0; while [ $i -lt 30 ] && ! tunnel_alive; do sleep 0.5; i=$((i+1)); done
      tunnel_alive && echo "đường hầm: đang chạy (log company/runs/tunnel.log)" || echo "đường hầm: CHƯA CHẠY — xem company/runs/tunnel.log"
      i=0; while [ $i -lt 12 ]; do cf_py check --host "$host" >/dev/null 2>&1 && break; sleep 5; i=$((i+1)); done
      cf_py check --host "$host"
      echo "TRỤ SỞ TỪ XA: https://$host/" ;;
    run) # launchd gọi; chạy tiền cảnh
      b=$(cloudflared_bin) || die "thiếu cloudflared (brew install cloudflared)"
      secret_has HQ_TUNNEL_TOKEN || die "thiếu HQ_TUNNEL_TOKEN — chạy hq tunnel setup"
      TUNNEL_TOKEN=$(cmd_secret_get HQ_TUNNEL_TOKEN) exec "$b" tunnel --no-autoupdate run ;;
    status)
      host=$(hq_public)
      [ -n "$host" ] || { echo "từ xa: chưa mở (hq tunnel setup <tên miền> <email>)"; return 0; }
      if tunnel_alive; then echo "đường hầm: đang chạy · https://$host/"; else echo "đường hầm: tắt · https://$host/"; fi
      cf_py check --host "$host" ;;
    stop)
      if [ -f "$(tunnel_plist_path)" ]; then "$LAUNCHCTL" bootout "gui/$(id -u)/$(tunnel_label)" 2>/dev/null; rm -f "$(tunnel_plist_path)"; fi
      [ "$(uname)" = Darwin ] || pkill -f "cloudflared.*tunnel.*run" 2>/dev/null
      echo "đã tắt đường hầm — Trụ sở chỉ còn xem trên máy (mở lại: hq tunnel setup)" ;;
    *) die "dùng: hq tunnel setup [tên miền] [email,…] | status | stop | run" ;;
  esac
}

cmd_hq() {
  local sub="${1:-status}" p url
  case "$sub" in
    serve) # launchd (KeepAlive) và `hq start` gọi; chạy tiền cảnh
      hq_need
      p=""; [ "${2:-}" = "--port" ] && p="${3:-}"
      case "$p" in *[!0-9]*) die "cổng sai: $p" ;; esac
      [ -n "$p" ] || p=$(hq_free_port "$(hq_port_cfg)") || die "không còn cổng trống từ $(hq_port_cfg)"
      hq_token
      echo "$p" | write_atomic "$J/hq.port"; echo "$$" | write_atomic "$J/hq.pid"
      exec python3 "$C/bin/hq.py" --root "$ROOT" --port "$p" ;;
    start) hq_start ;;
    open)
      url=$(hq_start) || { printf '%s\n' "$url"; exit 1; }
      printf '%s\n' "$url"; url=${url#TRỤ SỞ: }
      if [ "$(uname)" = Darwin ]; then open "$url" 2>/dev/null; else xdg-open "$url" >/dev/null 2>&1; fi
      return 0 ;;
    stop)
      if hq_kill; then echo "đã tắt Trụ sở"; else echo "Trụ sở vốn đang tắt"; fi
      [ -f "$HOME/Library/LaunchAgents/$(cron_label).hq.plist" ] && echo "launchd sẽ bật lại; gỡ hẳn: company.sh uninstall-cron"
      return 0 ;;
    status)
      if hq_running; then echo "đang chạy · http://127.0.0.1:$(hq_port)/"; else echo "tắt"; fi
      [ -n "$(hq_public)" ] && { if tunnel_alive; then echo "từ xa: https://$(hq_public)/"; else echo "từ xa: đường hầm tắt (https://$(hq_public)/)"; fi; }
      return 0 ;;
    url) echo "http://127.0.0.1:$(hq_port)/" ;;
    tunnel) shift; cmd_hq_tunnel "$@" ;;
    *) die "dùng: hq start|stop|status|open|url|serve|tunnel" ;;
  esac
}

# ---------- văn phòng pixel của izi-team ----------
cmd_office() {
  local want="${1:-}" dir off cands out url
  [ -n "$want" ] || die "dùng: office <slug>"
  dir=$(apps | awk -F'|' -v s="$want" '$1==s { print $5; exit }')
  if [ -z "$dir" ] || [ ! -d "$dir/qa" ]; then echo "app $want chưa có văn phòng (chưa có qa/)"; exit 1; fi
  off="${IZI_TEAM_OFFICE:-}"
  if [ -z "$off" ]; then
    cands=$(ls -d "$HOME"/.claude/plugins/cache/*/izi-team/*/scripts/office.sh 2>/dev/null)
    off=$(printf '%s\n' "$cands" | sort -V 2>/dev/null | tail -1)
    [ -n "$off" ] || off=$(printf '%s\n' "$cands" | sort | tail -1)
  fi
  if [ -z "$off" ] || [ ! -f "$off" ]; then echo "chưa cài izi-team"; exit 1; fi
  # ghi ra file (không dùng $(…)): office.sh để server nền chạy tiếp, giữ ống ra sẽ làm treo
  out="$J/.office.$$"
  ( cd "$dir" && OFFICE_NO_OPEN=1 bash "$off" start ) > "$out" 2>&1 </dev/null
  url=$(grep -oE 'https?://[^[:space:]]+' "$out" | head -1)
  if [ -z "$url" ]; then cat "$out"; rm -f "$out"; echo "không lấy được link văn phòng của $want"; exit 1; fi
  rm -f "$out"; echo "VĂN PHÒNG: $url"
}

# ---------- lịch tự động (launchd) ----------
plist_env() { printf '  <key>EnvironmentVariables</key><dict><key>PATH</key><string>%s</string><key>HOME</key><string>%s</string><key>LANG</key><string>en_US.UTF-8</string></dict>\n' "$PATH" "$HOME"; }
tick_plist() { # LABEL SELF PHÚT
  cat <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$1</string>
  <key>ProgramArguments</key><array><string>/bin/bash</string><string>$2</string><string>tick</string></array>
  <key>WorkingDirectory</key><string>$ROOT</string>
  <key>StartInterval</key><integer>$(($3*60))</integer>
  <key>RunAtLoad</key><true/>
$(plist_env)
  <key>StandardOutPath</key><string>$C/runs/cron.log</string>
  <key>StandardErrorPath</key><string>$C/runs/cron.log</string>
</dict></plist>
EOF
}
hq_plist() { # LABEL SELF — Trụ sở luôn bật: launchd bật lại khi chết hoặc sau khi khởi động máy
  cat <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$1</string>
  <key>ProgramArguments</key><array><string>/bin/bash</string><string>$2</string><string>hq</string><string>serve</string></array>
  <key>WorkingDirectory</key><string>$ROOT</string>
  <key>KeepAlive</key><true/>
  <key>RunAtLoad</key><true/>
  <key>ThrottleInterval</key><integer>30</integer>
$(plist_env)
  <key>StandardOutPath</key><string>$C/runs/hq.log</string>
  <key>StandardErrorPath</key><string>$C/runs/hq.log</string>
</dict></plist>
EOF
}
la_load() { # LABEL PLIST
  "$LAUNCHCTL" bootout "gui/$(id -u)/$1" 2>/dev/null
  "$LAUNCHCTL" bootstrap "gui/$(id -u)" "$2" 2>/dev/null || "$LAUNCHCTL" load -w "$2"
}

cmd_install_cron() {
  local mins="${1:-30}" label plist hqplist self p i=0
  case "$mins" in ''|*[!0-9]*) die "số phút sai: $mins" ;; esac
  self="$C/bin/company.sh"
  [ -f "$self" ] || die "chưa có $self — chạy /company-setup (hoặc company.sh init) trước"
  label=$(cron_label)
  echo "$mins" | write_atomic "$J/.cron-interval"
  mkdir -p "$C/runs"
  if [ "$(uname)" = Darwin ]; then
    plist="$HOME/Library/LaunchAgents/$label.plist"; hqplist="$HOME/Library/LaunchAgents/$label.hq.plist"; mkdir -p "$(dirname "$plist")"
    tick_plist "$label" "$self" "$mins" > "$plist"
    la_load "$label" "$plist"
    echo "đã cài launchd $label: mỗi $mins phút chạy company.sh tick · log company/runs/cron.log"
    if [ "$(cfg HQ "")" = "tắt" ]; then
      "$LAUNCHCTL" bootout "gui/$(id -u)/$label.hq" 2>/dev/null; rm -f "$hqplist"
      echo "Trụ sở: không cài (CONFIG có HQ: tắt)"
    elif [ ! -f "$C/bin/hq.py" ]; then
      echo "Trụ sở: chưa cài (thiếu company/bin/hq.py — chạy /company-setup check)"
    else
      hq_kill >/dev/null   # bản bật tay (hq start) nhường chỗ cho launchd: chỉ giữ một server
      hq_plist "$label.hq" "$self" > "$hqplist"
      la_load "$label.hq" "$hqplist"
      while [ $i -lt 15 ] && ! hq_running; do sleep 0.2; i=$((i+1)); done
      if hq_running; then p=$(hq_port); else p=$(hq_port_cfg); fi
      echo "Trụ sở: http://127.0.0.1:$p/ (luôn bật)"
      if [ -n "$(hq_public)" ] && secret_has HQ_TUNNEL_TOKEN; then
        tunnel_install; echo "Trụ sở từ xa: https://$(hq_public)/ (đường hầm luôn bật)"
      fi
    fi
    echo "gỡ: bash company/bin/company.sh uninstall-cron"
  else
    echo "Thêm dòng sau vào crontab (crontab -e):"
    echo "*/$mins * * * * cd \"$ROOT\" && PATH=\"$PATH\" /bin/bash \"$self\" tick >> \"$C/runs/cron.log\" 2>&1"
    echo "Trụ sở: bật tay bằng bash company/bin/company.sh hq start"
  fi
}

cmd_uninstall_cron() {
  local label plist hqplist
  label=$(cron_label)
  plist="$HOME/Library/LaunchAgents/$label.plist"; hqplist="$HOME/Library/LaunchAgents/$label.hq.plist"
  "$LAUNCHCTL" bootout "gui/$(id -u)/$label" 2>/dev/null
  rm -f "$plist" "$J/.cron-interval"; echo "đã gỡ $label"
  if [ -f "$hqplist" ]; then
    "$LAUNCHCTL" bootout "gui/$(id -u)/$label.hq" 2>/dev/null
    rm -f "$hqplist"; echo "đã gỡ $label.hq (Trụ sở tắt; bật tay: bash company/bin/company.sh hq start)"
  fi
  if [ -f "$(tunnel_plist_path)" ]; then
    "$LAUNCHCTL" bootout "gui/$(id -u)/$(tunnel_label)" 2>/dev/null
    rm -f "$(tunnel_plist_path)"; echo "đã gỡ $(tunnel_label) (đường hầm Trụ sở từ xa)"
  fi
  return 0
}

# ---------- bí mật ----------
secret_has() { local s; s=$(secrets_path); [ -f "$s" ] && grep -qE "^(export[[:space:]]+)?$1=.+" "$s"; }
cmd_secret_keys() { local s; s=$(secrets_path); [ -f "$s" ] || { echo "(chưa có $s)"; return 0; }; grep -E '^(export[[:space:]]+)?[A-Z][A-Z0-9_]*=.+' "$s" | sed -E 's/^(export[[:space:]]+)?([A-Z][A-Z0-9_]*)=.*/\2/'; }
cmd_secret_get() { local s; s=$(secrets_path); [ -f "$s" ] || exit 1; ( set -a; . "$s"; set +a; eval "printf '%s' \"\${$1:-}\"" ); }

# secret-set KEY — giá trị là MỘT dòng stdin (clipboard hoặc heredoc), không bao giờ qua đối số dòng lệnh (lộ trong ps)
# hay biến môi trường; chỉ dùng builtin của bash để giá trị không tới tiến trình con. Ghi/đè `KEY=…` qua file tạm cùng
# thư mục rồi mv (quyền 600). Giá trị có ký tự đặc biệt thì bọc nháy đơn để `set -a; . file` đọc lại đúng nguyên văn.
cmd_secret_set() {
  local key="${1:-}" val="" rest="" s d tmp line q hit=0 cr
  printf '%s' "$key" | grep -qE '^[A-Z][A-Z0-9_]*$' || die "tên khoá sai: '$key' (mẫu ^[A-Z][A-Z0-9_]*\$) — dùng: … | company.sh secret-set KEY"
  [ -t 0 ] && die "secret-set đọc giá trị từ stdin, vd: pbpaste | bash company/bin/company.sh secret-set $key; pbcopy </dev/null"
  IFS= read -r val || :
  cr=$(printf '\r'); val=${val%"$cr"}
  # dòng thứ hai trở đi chỉ được trống (pbpaste/heredoc hay có xuống dòng cuối); có nội dung là dán nhầm nhiều dòng
  while IFS= read -r line || [ -n "$line" ]; do rest="$rest${line%"$cr"}"; done
  [ -z "$(printf '%s' "$rest" | tr -d ' \t')" ] || die "giá trị $key có nhiều dòng — secret-set chỉ nhận một dòng (file JSON/.p8: lưu file vào thư mục khoá rồi secret-set đường dẫn)"
  [ -n "$val" ] || die "giá trị $key rỗng — không lưu"
  case "$val" in
    *[!A-Za-z0-9_./:@%+,=-]*) q="'\\''"; line="$key='${val//\'/$q}'" ;;
    *) line="$key=$val" ;;
  esac
  s=$(secrets_path); d=$(dirname "$s")
  [ -d "$d" ] || { mkdir -p "$d" && chmod 700 "$d"; } || die "không tạo được thư mục $d"
  tmp="$d/.$(basename "$s").tmp.$$"
  ( umask 077
    { if [ -f "$s" ]; then
        while IFS= read -r l || [ -n "$l" ]; do
          case "$l" in
            "$key="*|"export $key="*) [ "$hit" = 1 ] || printf '%s\n' "$line"; hit=1 ;;
            *) printf '%s\n' "$l" ;;
          esac
        done < "$s"
      fi
      [ "$hit" = 1 ] || printf '%s\n' "$line"
    } > "$tmp" ) || { rm -f "$tmp"; die "không ghi được file bí mật"; }
  chmod 600 "$tmp" && mv -f "$tmp" "$s" || { rm -f "$tmp"; die "không ghi được file bí mật"; }
  echo "ĐÃ LƯU $key"
}

# ---------- sổ chi (Finance) ----------
# ledger [YYYY-MM] — company/LEDGER.md: `| ngày YYYY-MM-DD | G5-xxx | khoản | duyệt <USD> | đã chi <USD|—> | mốc dừng | app |`;
# mỗi ô tiền lấy số đầu tiên (`50`, `50 USD`, `$12.5`, `duyệt 50` đều được; `—` = 0). Ngân sách = số đầu dòng
# `NGÂN SÁCH UA` + `NGÂN SÁCH MARKETING` trong CONFIG. Còn lại = ngân sách − đã duyệt (khoản đã duyệt coi như đã giữ chỗ).
ledger_num() { # chuỗi → số đầu tiên (bỏ dấu phẩy ngăn nghìn, phẩy thập phân thành chấm); không có thì 0
  printf '%s' "$1" | grep -oE '[0-9][0-9.,]*' | head -1 | awk '{ v=$0; sub(/[.,]$/, "", v)
    if (v ~ /,[0-9][0-9][0-9]$/ || (v ~ /,/ && v ~ /\./)) gsub(/,/, "", v); else gsub(/,/, ".", v)
    printf "%s", v + 0 } END { if (NR == 0) printf "0" }'
}
cmd_ledger() {
  local month="${1:-$(date +%Y-%m)}" f="$C/LEDGER.md" ua mk
  printf '%s' "$month" | grep -qE '^[0-9]{4}-[0-9]{2}$' || die "tháng sai: $month (mẫu YYYY-MM)"
  ua=$(ledger_num "$(cfg 'NGÂN SÁCH UA' 0)"); mk=$(ledger_num "$(cfg 'NGÂN SÁCH MARKETING' 0)")
  echo "== SỔ CHI $month (company/LEDGER.md)"
  if [ ! -f "$f" ]; then
    echo "  (chưa có khoản chi)"
    awk -v ua="$ua" -v mk="$mk" 'function n(x) { return (x == int(x)) ? sprintf("%d", x) : sprintf("%.2f", x) }
      BEGIN { printf "  ngân sách tháng: %s USD (UA %s + marketing %s) · còn lại %s USD\n", n(ua + mk), n(ua), n(mk), n(ua + mk) }'
    return 0
  fi
  awk -F'|' -v m="$month" -v ua="$ua" -v mk="$mk" '
    function trim(x) { gsub(/^[ \t]+|[ \t]+$/, "", x); return x }
    function num(x,   v) { if (!match(x, /[0-9][0-9.,]*/)) return 0
      v = substr(x, RSTART, RLENGTH); sub(/[.,]$/, "", v)
      if (v ~ /,[0-9][0-9][0-9]$/ || (v ~ /,/ && v ~ /\./)) gsub(/,/, "", v); else gsub(/,/, ".", v)
      return v + 0 }
    function n(x) { return (x == int(x)) ? sprintf("%d", x) : sprintf("%.2f", x) }
    /^\|/ && NF > 6 {
      d = trim($2); if (d !~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/ || substr(d, 1, 7) != m) next
      k++; ap += num($5); sp += num($6)
    }
    END {
      b = ua + mk
      if (!k) print "  (tháng này chưa có khoản chi)"
      printf "  đã duyệt: %s USD · đã chi: %s USD · %d khoản\n", n(ap), n(sp), k
      printf "  ngân sách tháng: %s USD (UA %s + marketing %s) · còn lại %s USD%s\n", n(b), n(ua), n(mk), n(b - ap), (b - ap < 0 ? " — VƯỢT NGÂN SÁCH" : "")
    }' "$f"
}

cmd_notify() {
  local s url="" text="$*"
  [ -f "$text" ] && text=$(cut -c1-3500 < "$text")
  s=$(secrets_path)
  [ -f "$s" ] && url=$( ( . "$s"; printf '%s' "${LARK_WEBHOOK_URL:-}" ) 2>/dev/null )
  if [ -n "$url" ]; then
    NT="$text" python3 -c 'import json,os;print(json.dumps({"msg_type":"text","content":{"text":os.environ["NT"]}},ensure_ascii=False))' |
      curl -sS -m 15 -X POST -H 'Content-Type: application/json' --data-binary @- "$url" >/dev/null && echo "đã gửi Lark"
    return 0
  fi
  # chưa có Lark: báo lên góc màn hình máy Mac để anh biết có việc chờ, không phải tự mở INBOX ra xem
  if [ "${IZI_COMPANY_DESKTOP_NOTIFY:-1}" != 0 ] && command -v osascript >/dev/null 2>&1; then
    NT=$(printf '%s' "$text" | head -3 | tr '\n' ' ' | cut -c1-220) osascript -e 'display notification (system attribute "NT") with title "izi-company" sound name "Glass"' >/dev/null 2>&1 && { echo "đã báo trên màn hình máy (chưa có LARK_WEBHOOK_URL nên không gửi Lark)"; return 0; }
  fi
  echo "(không có LARK_WEBHOOK_URL — bỏ qua gửi tin)"
}

# ---------- preflight ----------
chk() { # nhãn lệnh "thiếu thì sao"
  if command -v "$2" >/dev/null 2>&1; then printf '✓ %s\n' "$1"; else printf '✗ %s — %s\n' "$1" "$3"; fi
}
sec() { # KEY "dùng cho" "thiếu thì sao"
  if secret_has "$1"; then printf '✓ %s (%s)\n' "$1" "$2"; else printf '✗ %s (%s) — %s\n' "$1" "$2" "$3"; fi
}
cmd_preflight() {
  echo "## Máy và công cụ"
  chk "claude CLI" "$CLAUDE_BIN" "không mở được team con"
  chk git git "bắt buộc"; chk python3 python3 "bắt buộc (hook, gửi Lark)"; chk node node "team code và marketing cần"
  chk jq jq "brew install jq"; chk curl curl "bắt buộc"
  chk "gh (GitHub CLI)" gh "không tự tạo repo cho app — brew install gh && gh auth login"
  chk flutter flutter "team code không build được app Flutter"
  chk "xcodebuild (iOS)" xcodebuild "không build/nộp iOS"
  chk "adb (Android)" adb "không test Android"; chk "emulator (Android)" emulator "không test Android trên máy ảo"
  chk ffmpeg ffmpeg "marketing không dựng được video — brew install ffmpeg"
  chk "edge-tts (giọng đọc video)" edge-tts "pip3 install edge-tts"
  chk firebase firebase "devops không tự tạo dự án Firebase — npm i -g firebase-tools && firebase login"
  chk "wrangler (tuỳ chọn, Cloudflare Pages)" wrangler "dùng npx wrangler"
  [ -d "/Applications/Google Chrome.app" ] && echo "✓ Google Chrome" || echo "✗ Google Chrome — QA web và các việc cần đăng nhập web không chạy được"
  if [ -n "$(cfg CHROME_PROFILE_DIR "")" ]; then
    if [ -n "$(cfg CHROME_DEVICE_ID "")" ]; then echo "✓ profile Chrome riêng \"$(cfg CHROME_PROFILE_DIR)\" đã ghép"; else echo "✗ profile Chrome riêng \"$(cfg CHROME_PROFILE_DIR)\" chưa ghép với Claude — /company-setup accounts"; fi
  else echo "✗ chưa có profile Chrome riêng — agent sẽ dùng profile Chrome mặc định của máy; đặt bằng /company-setup accounts"; fi
  if command -v gh >/dev/null 2>&1; then gh auth status >/dev/null 2>&1 && echo "✓ gh đã đăng nhập" || echo "✗ gh chưa đăng nhập — gh auth login"; fi
  echo "## Plugin"
  local pl; pl=$("$CLAUDE_BIN" plugin list 2>/dev/null || true)
  for p in izi-scout izi-team izi-marketing izi-company; do
    if printf '%s' "$pl" | grep -q "$p" || ls -d "$HOME"/.claude/plugins/cache/*/"$p" >/dev/null 2>&1; then echo "✓ $p"; else echo "✗ $p — chưa cài"; fi
  done
  echo "## Tài khoản và khoá ($(secrets_path))"
  local s; s=$(secrets_path)
  if [ -f "$s" ]; then
    local perm; perm=$(stat -f '%Lp' "$s" 2>/dev/null || stat -c '%a' "$s" 2>/dev/null)
    [ "$perm" = 600 ] && echo "✓ quyền file 600" || echo "✗ quyền file là $perm — chmod 600 \"$s\""
  else echo "✗ chưa có file bí mật — chạy company.sh init"; fi
  sec COMPANY_GMAIL "hộp thư công ty để đăng ký dịch vụ" "không tự đăng ký tài khoản mới được"
  sec COMPANY_GMAIL_PASSWORD "đăng nhập lại khi phiên Chrome hết hạn" "phiên hết hạn thì phải chờ anh đăng nhập"
  sec LARK_WEBHOOK_URL "gửi báo cáo ngày và việc chờ duyệt" "báo cáo chỉ nằm trong company/reports/"
  sec POST_FOR_ME_API_KEY "marketing tự đăng bài · Ops tự lấy được" "Ops tự lấy được từ dashboard Post for Me đã đăng nhập"
  if [ -f "$HOME/.appstoreconnect/izi-software.env" ] || secret_has ASC_KEY_ID; then echo "✓ App Store Connect API key (nộp iOS)"; else echo "✗ App Store Connect API key — iOS chỉ build, không nộp"; fi
  sec PLAY_SERVICE_ACCOUNT_JSON "nộp Google Play · Ops tự tạo được" "Ops tự lấy được (Google Cloud + Play Console đã đăng nhập)"
  sec SUPPORT_EMAIL "email hỗ trợ trên listing store" "store-review sẽ báo thiếu"
  sec PRIVACY_BASE_URL "nơi đặt trang chính sách quyền riêng tư" "Infra tự dựng trang tĩnh nếu thiếu"
  sec REVENUECAT_API_KEY "analyst đọc số" "Ops tự lấy được từ dashboard RevenueCat"
  echo "· REVENUECAT_SECRET_KEY_<SLUG> (mỗi app một khoá, slug viết hoa, - thành _): Ops tự tạo khi dựng project RevenueCat của app"
  sec ADMOB_APP_ID_ANDROID "track ads" "Ops tự lấy được từ AdMob"
  sec ADMOB_APP_ID_IOS "track ads" "Ops tự lấy được từ AdMob"
  sec SENSORTOWER_EMAIL "scout: số doanh thu đối thủ" "scout dùng nguồn miễn phí"
  sec APPMAGIC_EMAIL "scout: bảng xếp hạng AppMagic (đăng nhập lại khi phiên hết hạn)" "AppMagic chỉ dùng được khi phiên Chrome còn đăng nhập"
  sec ZALO_OA_ID "marketing Việt Nam" "bỏ kênh Zalo OA"
  echo "## Hạ tầng"
  sec SERVER_SSH_HOST "server chạy backend của app" "backend chờ anh cấp server; trang tĩnh vẫn chạy miễn phí"
  sec CLOUDFLARE_API_TOKEN "DNS + Pages cho DEPLOY_DOMAIN" "trang tĩnh lên *.pages.dev/Firebase Hosting, không gắn tên miền"
  sec CLOUDFLARE_ACCOUNT_ID "wrangler pages deploy" "thiếu thì trang tĩnh lên Firebase Hosting"
  if secret_has SERVER_SSH_HOST; then
    if ssh_check; then echo "✓ ssh tới server"; else echo "✗ ssh tới server không vào được — kiểm SERVER_SSH_HOST/USER/PORT/KEY_PATH và khoá"; fi
  fi
  return 0
}
# ssh_check — thử ssh không hỏi mật khẩu tới server trong file bí mật; chỉ trả mã (không in host/user/lỗi).
# IZI_SSH: test thay ssh thật bằng script giả.
ssh_check() {
  local s; s=$(secrets_path)
  ( set -a; . "$s" >/dev/null 2>&1; set +a
    set -- -o BatchMode=yes -o ConnectTimeout=5
    [ -n "${SERVER_SSH_PORT:-}" ] && set -- "$@" -p "$SERVER_SSH_PORT"
    k="${SERVER_SSH_KEY_PATH:-}"; case "$k" in "~/"*) k="$HOME/${k#\~/}" ;; esac
    [ -n "$k" ] && set -- "$@" -i "$k"
    t="$SERVER_SSH_HOST"; [ -n "${SERVER_SSH_USER:-}" ] && t="$SERVER_SSH_USER@$t"
    "${IZI_SSH:-ssh}" "$@" "$t" true ) </dev/null >/dev/null 2>&1
}

cmd_init() {
  local root="$PWD" s
  ROOT="$root"; C="$root/company"; J="$C/.jobs"
  mkdir -p "$C/reports" "$C/apps" "$C/runs" "$C/bin" "$J" "$root/lab" "$root/apps"
  # chép qua file tạm rồi mv: không ghi đè lên script đang được launchd chạy dở
  if [ "$0" -ef "$C/bin/company.sh" ]; then :; else cp "$0" "$C/bin/.company.sh.new" 2>/dev/null && chmod +x "$C/bin/.company.sh.new" && mv -f "$C/bin/.company.sh.new" "$C/bin/company.sh"; fi
  # Trụ sở: hq.py + hq.html nằm cạnh script nguồn (thư mục plugin); boss-msg.sh không chép (hook chạy từ plugin)
  local src f; src=$(dirname "$SELF")
  for f in hq.py hq.html hq_tunnel.py; do
    [ -f "$src/$f" ] || continue
    [ "$src/$f" -ef "$C/bin/$f" ] && continue
    cp "$src/$f" "$C/bin/.$f.new" 2>/dev/null && mv -f "$C/bin/.$f.new" "$C/bin/$f"
  done
  orders_init
  [ -f "$C/STATE.md" ] || printf 'STATUS: PAUSED\nBẮT ĐẦU: %s\nLượt gần nhất: (chưa chạy)\n\n## Việc kế tiếp\n- chạy /company-setup cho xong rồi gõ /company\n\n## Nhật ký\n' "$TODAY" > "$C/STATE.md"
  [ -f "$C/PORTFOLIO.md" ] || printf '# Danh mục app\n\n| App | IDEA | Giai đoạn | Marketing | Thư mục | Phát hành | Việc kế tiếp | Cập nhật |\n|---|---|---|---|---|---|---|---|\n' > "$C/PORTFOLIO.md"
  [ -f "$C/INBOX.md" ] || printf '# Việc chờ anh quyết\n\nTrả lời bằng `/company approve <mã> …`, `/company reject <mã> "lý do"`, `/company done <mã>`, hoặc ghi thẳng dòng `→ Trả lời: …` dưới mục đó.\n\n' > "$C/INBOX.md"
  [ -f "$C/DECISIONS.md" ] || printf '# Nhật ký quyết định\n\n| Ngày | Ai | App | Quyết định | Lý do | Mã |\n|---|---|---|---|---|---|\n' > "$C/DECISIONS.md"
  # sổ chi G5 (company.sh ledger đọc) và nhật ký thao tác trên nền tảng của Ops/Infra/Brand
  [ -f "$C/LEDGER.md" ] || printf '# Sổ chi\n\nMỗi khoản G5 anh đã duyệt một dòng. `company.sh ledger` cộng theo tháng so với NGÂN SÁCH UA + NGÂN SÁCH MARKETING.\n\n| Ngày | Mã | Khoản | Duyệt (USD) | Đã chi (USD) | Mốc dừng | App |\n|---|---|---|---|---|---|---|\n' > "$C/LEDGER.md"
  [ -f "$C/OPS_LOG.md" ] || printf '# Nhật ký thao tác trên nền tảng\n\nMỗi thao tác tạo/sửa trên console/dashboard một dòng (Ops, Infra, Brand, release, publisher).\n\n| Ngày | Ai | Nền tảng | Việc | Kết quả | Link |\n|---|---|---|---|---|---|\n' > "$C/OPS_LOG.md"
  s="$HOME/.izi-company/$(basename "$root")/secrets.env"
  if [ ! -f "$s" ]; then
    mkdir -p "$(dirname "$s")"; chmod 700 "$(dirname "$s")"
    cat > "$s" <<'EOF'
# File bí mật của izi-company — KHÔNG nằm trong git, quyền 600. Điền giá trị sau dấu =, để trống mục không dùng.
# Chi tiết từng mục: skill company-playbook/ACCOUNTS.md
COMPANY_GMAIL=
COMPANY_GMAIL_PASSWORD=
LARK_WEBHOOK_URL=
POST_FOR_ME_API_KEY=
PLAY_SERVICE_ACCOUNT_JSON=
SUPPORT_EMAIL=
PRIVACY_BASE_URL=
# RevenueCat: REVENUECAT_API_KEY cho analyst đọc số. Mỗi app một secret key REVENUECAT_SECRET_KEY_<SLUG>
# (slug viết hoa, - thành _) — Ops tự tạo và lưu bằng company.sh secret-set, không điền tay ở đây.
REVENUECAT_API_KEY=
ADMOB_APP_ID_ANDROID=
ADMOB_APP_ID_IOS=
SENSORTOWER_EMAIL=
SENSORTOWER_PASSWORD=
APPMAGIC_EMAIL=
APPMAGIC_PASSWORD=
ZALO_OA_ID=
# Hạ tầng (company-playbook/ACCOUNTS.md mục C2): server chạy backend, Cloudflare cho DNS + Pages
SERVER_SSH_HOST=
SERVER_SSH_USER=
SERVER_SSH_KEY_PATH=
SERVER_SSH_PORT=
CLOUDFLARE_API_TOKEN=
CLOUDFLARE_ACCOUNT_ID=
EOF
    chmod 600 "$s"
  fi
  if [ ! -f "$root/.gitignore" ] || ! grep -q '^company/.jobs/' "$root/.gitignore"; then
    printf '%s\n' '/apps/' 'company/.jobs/' 'company/runs/' 'company/bin/' '.env' '*.env' 'lab*/scout/.pm-sessions' 'lab*/scout/.agents/' 'lab*/scout/.scout-continues' 'lab*/mkt/bin/' 'lab*/mkt/evidence/' 'lab*/qa/' '/qa/' '/scout/' '.DS_Store' >> "$root/.gitignore"
  fi
  echo "khung workspace: $root"; echo "file bí mật: $s"
}

# ---------- vào lệnh ----------
CMD="${1:-}"; [ $# -gt 0 ] && shift
if [ "$CMD" = init ]; then cmd_init; exit 0; fi
ROOT=$(find_root) || die "không tìm thấy company/CONFIG.md từ $PWD trở lên — chạy /company-setup trong thư mục công ty (hoặc đặt IZI_COMPANY_ROOT)"
C="$ROOT/company"; J="$C/.jobs"; mkdir -p "$J"
case "$CMD" in
  status) cmd_status "${1:-}" ;;
  chrome) cmd_chrome "$@" ;;
  live) cmd_live ;;
  watch) cmd_watch "${1:-5}" ;;
  digest) cmd_digest "${1:-}" ;;
  run) cmd_run "$@" ;;
  ps) cmd_ps "${1:-}" ;;
  stop) cmd_stop "${1:-}" ;;
  reap) cmd_reap ;;
  tabsweep) cmd_tabsweep "${1:-}" ;;
  restart) cmd_restart "$@" ;;
  msg) cmd_msg "$@" ;;
  tick) cmd_tick "$@" ;;
  kick) cmd_kick ;;
  pause|resume) cmd_pause_resume "$CMD" "${*:-anh}" ;;
  answer) cmd_answer "$@" ;;
  hq) cmd_hq "$@" ;;
  office) cmd_office "${1:-}" ;;
  install-cron) cmd_install_cron "${1:-30}" ;;
  uninstall-cron) cmd_uninstall_cron ;;
  preflight) cmd_preflight ;;
  notify) cmd_notify "$@" ;;
  secret-keys) cmd_secret_keys ;;
  secret-has) secret_has "${1:-}" && echo yes || { echo no; exit 1; } ;;
  secret-get) cmd_secret_get "${1:-}" ;;
  secret-set) cmd_secret_set "${1:-}" ;;
  ledger) cmd_ledger "${1:-}" ;;
  secrets-path) secrets_path; echo ;;
  root) echo "$ROOT" ;;
  *) sed -n '2,/^set -u/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 1 ;;
esac

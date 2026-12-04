# shellcheck shell=bash
# cs-dev.sh — mảng Dev của Trụ sở điều khiển (docs/hq/CONTROL-SPEC.md §4.3). company.sh nạp file này (`. cs-dev.sh`):
# chỉ định nghĩa hàm, không chạy gì khi nạp. Dùng hàm lõi: app_dir, cmd_run, cmd_msg, order_add, decision, state_log,
# job_alive, paused_note, nchars, head_chars. Tương thích bash 3.2.
#
#   company.sh team <slug> test [quick|all] [-- <yêu cầu>]      chạy vòng test–fix (<slug>.qa, /izi-team:team … no-release)
#   company.sh team <slug> release [-- <ghi chú>]              phát hành (<slug>.release, /izi-team:team quick) — G4 trực tiếp
#   company.sh team <slug> feedback [-- <ghi chú>]             xử lý phản hồi người dùng (<slug>.feedback)
#   company.sh team <slug> storecheck [-- <ghi chú>]           chỉ KIỂM trạng thái store (<slug>.store, việc nhẹ)
#   company.sh team <slug> note [--bug BUG-n] [--pri p] -- <lời nhắn>   nhắn dev: chèn vào việc đang chạy, không thì để cho lượt sau
#
# Mã: 0 xong · 1 sai tham số / không có app · 3 đang chạy · 4 hết chỗ (MAX_BUILDS) — đúng mã của cmd_run.

DEV_STORE_PROMPT='Chỉ KIỂM trạng thái store của app này, không build, không nộp, không sửa code. Đọc qa/STORE.md và CLAUDE.md (mục phát hành, team Apple) để biết bundle id, app id, file khoá API. Gọi App Store Connect API (chỉ GET: apps, appStoreVersions, reviewSubmissions, builds) và Google Play Developer API nếu có service account. Ghi kết quả vào mục "## Trạng thái store" ở CUỐI qa/STORE.md (thay mục cũ): ngày giờ, từng nền tảng: phiên bản, build, trạng thái, lý do từ chối nếu có. Không in hay ghi giá trị bí mật.'

dev_usage() {
  echo "dùng: team <slug> test|release|feedback|storecheck [quick|all] [-- <ghi chú>]"
  echo "      team <slug> note [--bug BUG-<n>] [--pri urgent|high|medium|low] -- <lời nhắn>"
}

ext_team() {
  local slug="${1:-}" op="${2:-}" dir
  if [ -z "$slug" ] || [ -z "$op" ]; then dev_usage; return 1; fi
  printf '%s' "$slug" | grep -qE '^[a-z0-9][a-z0-9-]*$' || { echo "slug sai: $slug"; return 1; }
  dir=$(app_dir "$slug") || { echo "không có app $slug trong PORTFOLIO"; return 1; }
  [ -d "$dir" ] || { echo "không có thư mục app: $dir"; return 1; }
  shift 2
  case "$op" in
    test|release|feedback|storecheck) dev_op "$slug" "$dir" "$op" "$@" ;;
    note) dev_note "$slug" "$@" ;;
    *) echo "op sai: $op"; dev_usage; return 1 ;;
  esac
}

# dev_busy SLUG — in tên việc izi-team nặng đầu tiên đang chạy của app (build|qa|release|feedback); mã 1 nếu không có
dev_busy() {
  local k
  for k in qa build release feedback; do
    if job_alive "$1.$k"; then printf '%s\n' "$1.$k"; return 0; fi
  done
  return 1
}

# dev_change DIR NOTE — ghi handoff/CHANGE-YYYY-MM-DD-HHMM.md (yêu cầu của anh), in đường dẫn tương đối với DIR
dev_change() {
  local dir="$1" note="$2" base rel i=2
  mkdir -p "$dir/handoff" || return 1
  base="handoff/CHANGE-$(date +%Y-%m-%d-%H%M)"; rel="$base.md"
  while [ -e "$dir/$rel" ]; do rel="$base-$i.md"; i=$((i+1)); done
  printf '# Yêu cầu của anh (Trụ sở)\n\n%s\n' "$note" | write_atomic "$dir/$rel" || return 1
  printf '%s\n' "$rel"
}

dev_op() {
  local slug="$1" dir="$2" op="$3" level="" note="" job prompt busy change="" out rc what
  shift 3
  while [ $# -gt 0 ]; do
    case "$1" in
      quick|all) level="$1" ;;
      --) shift; note="$*"; break ;;
      *) echo "tham số lạ: $1"; dev_usage; return 1 ;;
    esac
    shift
  done
  if [ -n "$note" ] && [ "$(nchars "$note")" -gt 1000 ]; then echo "ghi chú dài quá 1000 ký tự"; return 1; fi
  case "$op" in
    test) job="$slug.qa"; prompt="/izi-team:team${level:+ $level} no-release" ;;
    release) job="$slug.release"; prompt="/izi-team:team quick" ;;
    feedback) job="$slug.feedback"; prompt="/izi-team:team feedback" ;;
    storecheck) job="$slug.store"; prompt="$DEV_STORE_PROMPT" ;;
  esac
  # test/phát hành/phản hồi cùng làm trong qa/ của app: một việc izi-team một lúc
  if [ "$op" != storecheck ] && busy=$(dev_busy "$slug"); then
    echo "ĐANG CHẠY: $busy — đợi việc này xong (hoặc nhắn dev)"; return 3
  fi
  if [ -n "$note" ]; then
    if [ "$op" = storecheck ]; then
      prompt="$prompt Ghi chú của anh: $(printf '%s' "$note" | tr '\n\r' '  ')"
    else
      change=$(dev_change "$dir" "$note") || { echo "không ghi được handoff/CHANGE-….md"; return 1; }
      prompt="$prompt — đọc $change (yêu cầu của anh)"
    fi
  fi
  [ "$op" = release ] && [ ! -f "$dir/qa/FINAL_REPORT.md" ] && echo "(chưa có FINAL_REPORT — vòng QA chưa xong)"
  paused_note
  out=$( cmd_run "$job" "$dir" "$prompt" 2>&1 ); rc=$?
  [ -n "$out" ] && printf '%s\n' "$out"
  if [ "$rc" != 0 ]; then
    [ -n "$change" ] && rm -f "$dir/$change"   # không mở được → bỏ file yêu cầu vừa ghi
    return "$rc"
  fi
  [ -n "$change" ] && echo "yêu cầu của anh: $change"
  if [ "$op" = release ]; then what="phát hành (G4 trực tiếp)"; else what="$op${level:+ $level}"; fi
  decision anh "$slug" "$what" "qua Trụ sở${note:+: $(head_chars 80 "$note")}"
  state_log "anh mở $job ($what) qua Trụ sở"
  return 0
}

dev_note() {
  local slug="$1" bug="" pri="" text="" msg job n out rc
  shift
  while [ $# -gt 0 ]; do
    case "$1" in
      --bug) bug="${2:-}"; shift 2 || { dev_usage; return 1; } ;;
      --pri) pri="${2:-}"; shift 2 || { dev_usage; return 1; } ;;
      --) shift; text="$*"; break ;;
      *) echo "tham số lạ: $1"; dev_usage; return 1 ;;
    esac
  done
  [ -z "$bug" ] || printf '%s' "$bug" | grep -qE '^BUG-[0-9]+$' || { echo "mã bug sai: $bug"; return 1; }
  case "$pri" in ''|urgent|high|medium|low) ;; *) echo "ưu tiên sai: $pri (urgent|high|medium|low)"; return 1 ;; esac
  [ -z "$pri" ] || [ -n "$bug" ] || { echo "đổi ưu tiên cần --bug"; return 1; }
  [ -n "$(printf '%s' "$text" | tr -d ' \t\r\n')" ] || { echo "lời nhắn rỗng"; dev_usage; return 1; }
  if [ -n "$bug" ] && [ -n "$pri" ]; then msg="[$bug → $pri] $text"
  elif [ -n "$bug" ]; then msg="[$bug] $text"
  else msg="$text"; fi
  [ "$(nchars "$msg")" -le 2000 ] || { echo "lời nhắn dài quá 2000 ký tự"; return 1; }
  # không sửa BUGS.md: dev/điều phối đọc lời nhắn rồi tự đổi ưu tiên
  if job=$(dev_busy "$slug"); then
    out=$( cmd_msg "$job" inject "$msg" 2>&1 ); rc=$?   # cmd_msg tự ghi DECISIONS
    echo "nhắn $job (đang chạy):"
    [ -n "$out" ] && printf '%s\n' "$out"
    return "$rc"
  fi
  n=$(order_add "$slug.qa" "$msg") || { echo "không ghi được ORDERS.md"; return 1; }
  decision anh "$slug" "nhắn dev: $(head_chars 120 "$msg")" "qua Trụ sở — không có việc dev đang chạy, để cho lượt sau ($n)"
  echo "ĐÃ GHI LỜI DẶN $n cho $slug.qa (không có việc dev nào đang chạy — điều phối giao ở lượt sau)"
}

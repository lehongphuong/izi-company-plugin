# izi-company — mảng Marketing của Trụ sở điều khiển (docs/hq/CONTROL-SPEC.md §5.3).
# company.sh nạp file này (`. cs-mkt.sh`) trước khi điều phối lệnh: CHỈ định nghĩa hàm, không chạy gì khi nạp. bash 3.2.
#
#   company.sh mkt <slug> approve <ID…>            duyệt bài (P-/V-/A-/C-xxx)
#   company.sh mkt <slug> reject <ID> -- <lý do>   loại một bài (lý do bắt buộc)
#   company.sh mkt <slug> phase pre|launch|live    đổi giai đoạn (đi lùi vẫn chạy, có cảnh báo)
#   company.sh mkt <slug> market vn|global|both    đổi thị trường
#   company.sh mkt <slug> mode review-all|auto     đổi chế độ duyệt
#   company.sh mkt <slug> focus -- <chủ đề>        ưu tiên chủ đề/chiến dịch tuần này
#   company.sh mkt <slug> week | stop | resume     đóng tuần · dừng · chạy tiếp vòng lặp marketing
#   company.sh mkt <slug> tick                     một lượt ngắn (<slug>.mkttick; đang chạy → mã 3)
# Giao lệnh: <slug>.mkt hoặc <slug>.mkttick đang chạy → chèn lời nhắn vào phiên đó (msg inject);
# không chạy → mở <slug>.mkt với `/izi-marketing:mkt <op…>`. Mã: 0 xong · 1 sai tham số/không có app/bài · 3 đang chạy.
# Hàm lõi dùng: app_dir, job_alive, cmd_run, cmd_msg, decision, paused_note, kv (company.sh).

# mkt_id_ok ID — mẫu ID bài của izi-marketing (P-001, V-002, A-001, C-004)
mkt_id_ok() { printf '%s' "$1" | grep -qE '^[A-Z]{1,3}-[0-9]+$'; }

# mkt_usage — cách dùng (in ra stdout)
mkt_usage() {
  echo "dùng: mkt <slug> approve <ID…> | reject <ID> -- <lý do> | phase pre|launch|live | market vn|global|both"
  echo "      | mode review-all|auto | focus -- <chủ đề> | week | stop | resume | tick"
}

# mkt_clean CHUỖI — một dòng: bỏ ký tự điều khiển, xuống dòng thành dấu cách, bỏ dấu " (prompt đặt trong ngoặc kép), cắt khoảng trắng hai đầu
mkt_clean() {
  printf '%s' "$1" | tr '\n\r\t"' '    ' | tr -d '\000-\010\013\014\016-\037\177' | sed -E 's/[[:space:]]+/ /g; s/^ //; s/ $//'
}

# mkt_has_id MKT_DIR ID — bài có trong POSTS.md (ô đầu của hàng bảng), community/QUEUE.md (đầu dòng / hàng bảng / tiêu đề ###),
# mục `## Hàng đợi duyệt` của STATE.md, hoặc có file posts/ videos/ assets/ mang tên ID (ảnh A-xxx không có hàng POSTS)
mkt_has_id() {
  local m="$1" id="$2" f
  grep -qE "^[[:space:]]*\|[[:space:]]*\**$id\**[[:space:]]*\|" "$m/POSTS.md" 2>/dev/null && return 0
  grep -qE "^[[:space:]#|*]*$id([^0-9]|\$)" "$m/community/QUEUE.md" 2>/dev/null && return 0
  [ -f "$m/STATE.md" ] && awk '/^## /{ s = ($0 ~ /^## Hàng đợi duyệt/) } s' "$m/STATE.md" | grep -qE "(^|[^A-Z0-9-])$id([^0-9]|\$)" && return 0
  for f in "$m"/posts/"$id".* "$m"/posts/"$id"-* "$m"/videos/"$id" "$m"/videos/"$id".* "$m"/videos/"$id"-*; do
    [ -e "$f" ] && return 0
  done
  [ -d "$m/assets" ] && [ -n "$(find "$m/assets" -maxdepth 3 \( -name "$id.*" -o -name "$id-*" \) -print 2>/dev/null | head -1)" ] && return 0
  return 1
}

# mkt_phase_rank GIAI_ĐOẠN — thứ tự để biết đổi lùi (t0 < pre < launch < live)
mkt_phase_rank() {
  case "$1" in t0) echo 0 ;; pre) echo 1 ;; launch) echo 2 ;; live) echo 3 ;; *) echo -1 ;; esac
}

# mkt_running SLUG — in việc marketing đang chạy đầu tiên (<slug>.mkt rồi <slug>.mkttick); mã 1 khi không có
mkt_running() {
  local n
  for n in "$1.mkt" "$1.mkttick"; do job_alive "$n" && { echo "$n"; return 0; }; done
  return 1
}

ext_mkt() {
  local slug="${1:-}" op="${2:-}" dir m args="" id ids="" reason="" val="" text="" cur rc job out what
  if [ -z "$slug" ] || [ -z "$op" ]; then mkt_usage; return 1; fi
  shift 2
  dir=$(app_dir "$slug") || { echo "không có app $slug trong PORTFOLIO"; return 1; }
  m="$dir/mkt"
  [ -d "$m" ] || { echo "app $slug chưa có mkt/ — chạy /izi-marketing:mkt-setup trong apps/$slug trước"; return 1; }
  case "$op" in
    approve)
      [ $# -ge 1 ] || { echo "thiếu ID bài cần duyệt"; return 1; }
      [ $# -le 30 ] || { echo "nhiều quá 30 bài một lần"; return 1; }
      for id in "$@"; do
        mkt_id_ok "$id" || { echo "ID sai: $id (mẫu P-001, V-002, A-001, C-004)"; return 1; }
        mkt_has_id "$m" "$id" || { echo "không có bài $id"; return 1; }
        case " $ids " in *" $id "*) ;; *) ids="${ids:+$ids }$id" ;; esac
      done
      args="approve $ids"; what="mkt approve $ids" ;;
    reject)
      id="${1:-}"; [ -n "$id" ] || { echo "thiếu ID bài cần loại"; return 1; }
      shift
      mkt_id_ok "$id" || { echo "ID sai: $id (mẫu P-001, V-002)"; return 1; }
      [ "${1:-}" = "--" ] && shift
      reason=$(mkt_clean "$*")
      [ -n "$reason" ] || { echo "thiếu lý do loại $id (reject <ID> -- <lý do>)"; return 1; }
      [ "$(nchars "$reason")" -le 1000 ] || { echo "lý do dài quá 1000 ký tự"; return 1; }
      mkt_has_id "$m" "$id" || { echo "không có bài $id"; return 1; }
      args="reject $id \"$reason\""; what="mkt reject $id: $reason" ;;
    phase|market|mode)
      val="${1:-}"
      case "$op:$val" in
        phase:pre|phase:launch|phase:live|market:vn|market:global|market:both|mode:review-all|mode:auto) ;;
        phase:*) echo "giai đoạn sai: ${val:-(trống)} (pre|launch|live)"; return 1 ;;
        market:*) echo "thị trường sai: ${val:-(trống)} (vn|global|both)"; return 1 ;;
        *) echo "chế độ duyệt sai: ${val:-(trống)} (review-all|auto)"; return 1 ;;
      esac
      if [ "$op" = phase ]; then
        cur=$(kv "$m/STATE.md" "GIAI ĐOẠN" | awk '{ print tolower($1) }')
        if [ "$(mkt_phase_rank "$val")" -lt "$(mkt_phase_rank "$cur")" ]; then
          echo "(cảnh báo: đổi lùi giai đoạn $cur → $val — lịch và tỷ lệ bài sẽ theo $val)"
        fi
      fi
      args="$val"; what="mkt $op $val" ;;
    focus)
      [ "${1:-}" = "--" ] && shift
      text=$(mkt_clean "$*")
      [ -n "$text" ] || { echo "thiếu chủ đề (focus -- <chủ đề>)"; return 1; }
      [ "$(nchars "$text")" -le 1000 ] || { echo "chủ đề dài quá 1000 ký tự"; return 1; }
      args="$text"; what="mkt focus: $text" ;;
    week|stop|tick) args="$op"; what="mkt $op" ;;
    resume) args=""; what="mkt resume" ;;
    *) echo "lệnh mkt lạ: $op"; mkt_usage; return 1 ;;
  esac

  if [ "$op" = tick ]; then
    paused_note
    ( cmd_run "$slug.mkttick" "$dir" "/izi-marketing:mkt tick" ); rc=$?
    [ "$rc" = 0 ] && decision anh "$slug" "$what" "qua Trụ sở"
    return "$rc"
  fi

  # đang chạy → chèn lệnh vào phiên (cmd_msg tự ghi một dòng DECISIONS); việc vừa thoát giữa chừng thì mở mới
  if job=$(mkt_running "$slug"); then
    out=$( cmd_msg "$job" inject "Anh (Trụ sở) ra lệnh: xử lý như /izi-marketing:mkt${args:+ $args}" 2>&1 ); rc=$?
    if [ "$rc" = 0 ]; then
      echo "ĐÃ GỬI VÀO PHIÊN ĐANG CHẠY: $job"
      return 0
    fi
    [ "$rc" = 2 ] || { printf '%s\n' "$out"; return "$rc"; }
  fi
  paused_note
  ( cmd_run "$slug.mkt" "$dir" "/izi-marketing:mkt${args:+ $args}" ); rc=$?
  [ "$rc" = 0 ] && decision anh "$slug" "$what" "qua Trụ sở"
  return "$rc"
}

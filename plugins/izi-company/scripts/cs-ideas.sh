# shellcheck shell=bash
# izi-company — mảng Ý tưởng của Trụ sở điều khiển (docs/hq/CONTROL-SPEC.md §3.3). company.sh nạp file này (`. cs-ideas.sh`):
# chỉ định nghĩa hàm, không chạy gì khi nạp. Dùng hàm lõi: lab_of_track, job_busy, job_alive, cmd_run, cmd_answer, cmd_kick,
# order_add, decision, state_log, md_cell_get/set, kv, cfg, paused_note, write_atomic. Tương thích bash 3.2.
#
#   company.sh scout <track|lab> [quick] [auto] [-- <ngách>]          mở một vòng izi-scout ở lab của track
#   company.sh idea approve <lab>:<IDEA-x> [--force] [-- <ghi chú>]   duyệt thẻ (= anh trả lời G1)
#   company.sh idea park|kill <lab>:<IDEA-x> [--exclude-niche] -- <lý do>   gác / loại thẻ (kill bắt buộc lý do)
#   company.sh idea revive <lab>:<IDEA-x> [-- <ghi chú>]              hồi sinh thẻ parked/killed → scored + lời dặn cho vòng scout kế
# Mã thoát: 0 xong · 1 sai tham số / không có · 2 trạng thái thẻ không cho phép · 3 lab đang chạy · 4 lab chờ anh chọn ý tưởng

# ideas_clean CHUỖI — một dòng: bỏ ký tự điều khiển và dấu ", gộp khoảng trắng
ideas_clean() { printf '%s' "$1" | tr '\n\r\t' '   ' | tr -d '\000-\037\177"' | sed -E 's/[[:space:]]+/ /g; s/^ //; s/ $//'; }

# ideas_running LAB — in tên việc scout/spec đang chạy của lab (mã 1 nếu không có)
ideas_running() {
  local k
  for k in scout spec; do job_alive "$1.$k" && { printf '%s.%s\n' "$1" "$k"; return 0; }; done
  return 1
}

# ideas_lab_tracks LAB — các track trong scout/CONFIG.md của lab (cách nhau dấu cách)
ideas_lab_tracks() {
  grep -m1 -E '^TRACK:' "$ROOT/$1/scout/CONFIG.md" 2>/dev/null | sed -E 's/^TRACK:[[:space:]]*//; s/[[:space:]]+\(.*$//' | tr ',;/|' '    ' | tr -s ' ' | sed 's/^ //; s/ $//'
}

# ideas_step5 LAB — mã 0 khi STATE của lab là NEED_HUMAN ở BƯỚC 5 (chờ anh chọn ý tưởng)
ideas_step5() {
  local f="$ROOT/$1/scout/STATE.md" st b
  st=$(kv "$f" STATUS); b=$(kv "$f" "BƯỚC"); [ -n "$b" ] || b=$(kv "$f" "Bước")
  case "$st" in NEED_HUMAN*) ;; *) return 1 ;; esac
  case "$b" in 5*) return 0 ;; esac
  return 1
}
ideas_at_step5() { # như ideas_step5 nhưng chỉ xét BƯỚC (approve: chọn prompt /izi-scout:scout <ID> hay scout-spec)
  local f="$ROOT/$1/scout/STATE.md" b
  b=$(kv "$f" "BƯỚC"); [ -n "$b" ] || b=$(kv "$f" "Bước")
  case "$b" in 5*) return 0 ;; esac
  return 1
}

# ideas_card LAB ID — đường dẫn thẻ ideas/<ID>-*.md (hoặc <ID>.md)
ideas_card() {
  local f
  for f in "$ROOT/$1/scout/ideas/$2".md "$ROOT/$1/scout/ideas/$2"-*.md; do [ -f "$f" ] && { printf '%s\n' "$f"; return 0; }; done
  return 1
}

# ideas_card_log FILE DÒNG — thêm DÒNG vào cuối mục `## Nhật ký` của thẻ (chưa có mục thì tạo cuối file), qua file tạm
ideas_card_log() {
  local f="$1"
  [ -f "$f" ] || return 1
  IL="$2" awk '
    { L[NR] = $0 }
    END {
      s = 0; for (i = 1; i <= NR; i++) if (L[i] ~ /^## Nhật ký/) { s = i; break }
      if (!s) { for (i = 1; i <= NR; i++) print L[i]; if (NR && L[NR] != "") print ""; print "## Nhật ký"; print ENVIRON["IL"]; exit }
      e = NR; for (i = s + 1; i <= NR; i++) if (L[i] ~ /^## /) { e = i - 1; break }
      last = s; for (i = s + 1; i <= e; i++) if (L[i] ~ /[^ \t]/) last = i
      for (i = 1; i <= NR; i++) { print L[i]; if (i == last) print ENVIRON["IL"] }
    }' "$f" | write_atomic "$f"
}

# ideas_g1 LAB ID — mã mục G1 [MỞ] đầu tiên trong INBOX nhắc ID (tiền tố khớp lab/track của lab, hoặc không tiền tố)
ideas_g1() {
  [ -f "$C/INBOX.md" ] || return 1
  python3 - "$C/INBOX.md" "$1" "$2" "$(ideas_lab_tracks "$1")" <<'PY'
import re, sys
path, lab, iid, tracks = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4].split()
ok = {lab} | set(tracks)
if lab.startswith("lab-"):
    ok.add(lab[4:])
cur, blocks = None, []
for ln in open(path, encoding="utf-8", errors="replace").read().split("\n"):
    m = re.match(r"^### (G1-\d+) \[(.*?)\]", ln)
    if m:
        cur = [m.group(1), [ln]] if m.group(2).strip() == "MỞ" else None
        if cur:
            blocks.append(cur)
        continue
    if ln.startswith("### ") or re.match(r"^#{1,2} ", ln):
        cur = None
        continue
    if cur:
        cur[1].append(ln)
rx = re.compile(r"(?<![\w-])(?:([A-Za-z][\w-]*):)?%s(?!\d)" % re.escape(iid))
for gid, lines in blocks:
    for m in rx.finditer("\n".join(lines)):
        if m.group(1) is None or m.group(1) in ok:
            print(gid)
            sys.exit(0)
sys.exit(1)
PY
}

# ideas_exclude_niche CONFIG NGÁCH — nối NGÁCH vào dòng `LOẠI THÊM:` (phân cách `; `, không trùng); thiếu dòng thì thêm
ideas_exclude_niche() {
  python3 - "$1" "$2" <<'PY'
import os, re, sys
path, niche = sys.argv[1], " ".join(sys.argv[2].split())
if not niche:
    sys.exit(1)
try:
    lines = open(path, encoding="utf-8").read().split("\n")
except OSError:
    lines = []
for i, ln in enumerate(lines):
    if ln.startswith("LOẠI THÊM:"):
        v = ln[len("LOẠI THÊM:"):].strip()
        items = [x.strip() for x in re.split(r";\s*", v) if x.strip()]
        if niche.lower() in (x.lower() for x in items):
            print("đã có")
            sys.exit(0)
        lines[i] = "LOẠI THÊM: " + ("; ".join(items + [niche]) if v else niche)
        break
else:
    if lines and lines[-1] == "":
        lines.insert(len(lines) - 1, "LOẠI THÊM: " + niche)
    else:
        lines.append("LOẠI THÊM: " + niche)
tmp = os.path.join(os.path.dirname(os.path.abspath(path)), ".%s.tmp.%d" % (os.path.basename(path), os.getpid()))
with open(tmp, "w", encoding="utf-8") as f:
    f.write("\n".join(lines))
os.replace(tmp, path)
print("đã thêm")
PY
}

# ---------- scout <track|lab> [quick] [auto] [-- <ngách>] ----------
ext_scout() {
  local t="${1:-}" lab track quick="" auto="" niche="" a run prompt rc flags ctr
  [ -n "$t" ] || { echo "dùng: scout <sub|ads|vn|lab…> [quick] [auto] [-- <ngách>]"; exit 1; }
  shift
  while [ $# -gt 0 ]; do
    a="$1"; shift
    case "$a" in
      quick) quick=quick ;;
      auto) auto=auto ;;
      --) niche="$*"; break ;;
      *) echo "tham số lạ: $a (dùng: scout <track|lab> [quick] [auto] [-- <ngách>])"; exit 1 ;;
    esac
  done
  lab=$(lab_of_track "$t") || { echo "$lab"; exit 1; }
  if [ -d "$ROOT/$t/scout" ]; then
    track=$(ideas_lab_tracks "$lab" | awk '{ print $1 }')
  else
    track="$t"
  fi
  if run=$(ideas_running "$lab"); then echo "ĐANG CHẠY: $run — đợi vòng này xong"; exit 3; fi
  if ideas_step5 "$lab"; then echo "LAB ĐANG CHỜ ANH CHỌN Ý TƯỞNG — duyệt hoặc loại thẻ ở tab Ý tưởng trước"; exit 4; fi
  niche=$(ideas_clean "$niche")
  if [ -n "$track" ]; then
    ctr=" $(cfg TRACK "" | tr ',;/|' '    ' | tr 'A-Z' 'a-z') "
    case "$ctr" in *" $track "*) ;; *) echo "(track $track đang tắt trong CONFIG — chỉ chạy vòng này)" ;; esac
  fi
  prompt="/izi-scout:scout"
  [ -n "$track" ] && prompt="$prompt $track"
  [ -n "$quick" ] && prompt="$prompt quick"
  [ -n "$auto" ] && prompt="$prompt auto"
  [ -n "$niche" ] && prompt="$prompt \"$niche\""
  paused_note
  ( cmd_run "$lab.scout" "$lab" "$prompt" ); rc=$?
  if [ "$rc" = 0 ]; then
    flags=$(printf '%s %s' "$quick" "$auto" | sed -E 's/^ +//; s/ +$//; s/ +/ /g')
    decision anh "$lab" "chạy scout ${track:-$lab}${flags:+ $flags}${niche:+ \"$niche\"}" "qua Trụ sở"
    state_log "anh mở $lab.scout (${track:-$lab}${flags:+ $flags}${niche:+ \"$niche\"}) qua Trụ sở"
  fi
  return "$rc"
}

# ---------- idea approve|park|kill|revive <lab>:<IDEA-x> … ----------
ext_idea() {
  local op="${1:-}" ref="${2:-}" force=0 excl=0 note="" a lab iid f st card
  case "$op" in approve|park|kill|revive) ;; *)
    echo "dùng: idea approve|park|kill|revive <lab>:<IDEA-x> [--force] [--exclude-niche] [-- <ghi chú/lý do>]"; exit 1 ;; esac
  printf '%s' "$ref" | grep -qE '^lab(-[a-z0-9-]+)?:IDEA-[0-9]+$' || { echo "ref sai: '$ref' (mẫu lab-ads:IDEA-007)"; exit 1; }
  shift 2
  while [ $# -gt 0 ]; do
    a="$1"; shift
    case "$a" in
      --force) force=1 ;;
      --exclude-niche) excl=1 ;;
      --) note="$*"; break ;;
      *) echo "tham số lạ: $a"; exit 1 ;;
    esac
  done
  note=$(ideas_clean "$note")
  [ "$(nchars "$note")" -le 500 ] || { echo "ghi chú dài quá 500 ký tự"; exit 1; }
  lab=${ref%%:*}; iid=${ref#*:}
  f="$ROOT/$lab/scout/IDEAS.md"
  [ -f "$f" ] || { echo "không có $lab/scout/IDEAS.md"; exit 1; }
  st=$(md_cell_get "$f" "$iid" "Trạng thái") || { echo "không có $iid trong $lab/scout/IDEAS.md"; exit 1; }
  st=$(printf '%s' "$st" | sed -E 's/^[*`~ ]+//' | awk '{ print tolower($1) }' | sed -E 's/[(*`~,;:].*$//')
  card=$(ideas_card "$lab" "$iid") || card=""
  case "$op" in
    approve) ideas_approve ;;
    park|kill) ideas_park_kill ;;
    revive) ideas_revive ;;
  esac
}

# biến dùng chung từ ext_idea: op ref lab iid f st card note force excl
ideas_approve() {
  local g1 rc run n prompt
  case "$st" in approved|handed-off|building|live|scaled|iterating) echo "ĐÃ DUYỆT RỒI ($st)"; exit 0 ;; esac
  if [ "$st" = killed ] && [ "$force" != 1 ]; then echo "THẺ ĐÃ BỊ LOẠI — bấm lại với \"vẫn duyệt\""; exit 2; fi
  if g1=$(ideas_g1 "$lab" "$iid"); then
    ( cmd_answer "$g1" "$ref (anh duyệt ở tab Ý tưởng)${note:+: $note}" ); rc=$?
    if [ "$rc" = 0 ]; then
      ( cmd_kick )
      decision anh "$lab" "G1 duyệt $ref (trả lời $g1)" "qua Trụ sở${note:+: $note}"
      state_log "anh duyệt $ref ở tab Ý tưởng → trả lời $g1"
    fi
    exit "$rc"
  fi
  if job_alive "$lab.spec"; then
    n=$(order_add "$lab.spec" "anh duyệt $ref — bàn giao sau khi xong thẻ đang làm${note:+: $note}") || { echo "không ghi được ORDERS.md"; exit 1; }
    echo "ĐÃ GHI LỜI DẶN $n: $ref sẽ bàn giao ở lượt sau"
    decision anh "$lab" "G1 duyệt $ref (lời dặn $n, $lab.spec đang chạy)" "qua Trụ sở${note:+: $note}"
    state_log "anh duyệt $ref ở tab Ý tưởng → lời dặn $n cho $lab.spec"
    exit 0
  fi
  if job_alive "$lab.scout"; then echo "ĐANG CHẠY: $lab.scout — đợi vòng này xong"; exit 3; fi
  md_cell_set "$f" "$iid" "Trạng thái" approved || { echo "không sửa được $lab/scout/IDEAS.md"; exit 1; }
  [ -n "$card" ] && ideas_card_log "$card" "- $TODAY anh (Trụ sở): duyệt${note:+: $note}"
  if ideas_at_step5 "$lab"; then prompt="/izi-scout:scout $iid"; else prompt="/izi-scout:scout-spec $iid"; fi
  paused_note
  ( cmd_run "$lab.spec" "$lab" "$prompt" ); rc=$?
  decision anh "$lab" "G1 duyệt $ref (trực tiếp)" "qua Trụ sở${note:+: $note}"
  state_log "anh duyệt $ref ở tab Ý tưởng → mở $lab.spec ($prompt)"
  exit "$rc"
}

ideas_park_kill() {
  local to run g1 ni res
  if [ "$op" = kill ] && [ -z "$note" ]; then echo "loại thẻ cần lý do: idea kill $ref -- <lý do>"; exit 1; fi
  if run=$(ideas_running "$lab"); then echo "ĐANG CHẠY: $run — đợi vòng này xong"; exit 3; fi
  if [ "$op" = park ]; then
    to=parked
    case "$st" in draft|scored|validated) ;; *) echo "KHÔNG ĐỔI ĐƯỢC: $ref đang ${st:-?} — chỉ gác thẻ draft/scored/validated"; exit 2 ;; esac
  else
    to=killed
    case "$st" in draft|scored|validated|parked) ;; *) echo "KHÔNG ĐỔI ĐƯỢC: $ref đang ${st:-?} — chỉ loại thẻ draft/scored/validated/parked"; exit 2 ;; esac
  fi
  md_cell_set "$f" "$iid" "Trạng thái" "$to" || { echo "không sửa được $lab/scout/IDEAS.md"; exit 1; }
  [ -n "$card" ] && ideas_card_log "$card" "- $TODAY anh (Trụ sở): → $to${note:+: $note}"
  if [ "$excl" = 1 ]; then
    ni=$(md_cell_get "$f" "$iid" "Ngách" | sed -E 's/[[:space:]]*\([^()]*[PS]-[0-9][^()]*\)[[:space:]]*$//')
    if [ -n "$ni" ]; then
      res=$(ideas_exclude_niche "$ROOT/$lab/scout/CONFIG.md" "$ni") && echo "LOẠI THÊM ($res): $ni"
    fi
  fi
  if g1=$(ideas_g1 "$lab" "$iid"); then echo "($g1 vẫn mở — trả lời ở Tổng quan nếu muốn bỏ cả mục)"; fi
  local extra=""; [ "$excl" = 1 ] && extra=" (loại cả ngách)"
  decision anh "$lab" "$op $ref → $to$extra" "qua Trụ sở${note:+: $note}"
  state_log "anh đổi $ref → $to qua Trụ sở"
  echo "ĐÃ ĐỔI: $ref → $to"
}

ideas_revive() {
  local run n
  if run=$(ideas_running "$lab"); then echo "ĐANG CHẠY: $run — đợi vòng này xong"; exit 3; fi
  case "$st" in parked|killed) ;; *) echo "KHÔNG HỒI SINH ĐƯỢC: $ref đang ${st:-?} — chỉ thẻ parked/killed"; exit 2 ;; esac
  md_cell_set "$f" "$iid" "Trạng thái" scored || { echo "không sửa được $lab/scout/IDEAS.md"; exit 1; }
  [ -n "$card" ] && ideas_card_log "$card" "- $TODAY anh (Trụ sở): hồi sinh $st → scored${note:+: $note}"
  n=$(order_add "$lab.scout" "anh hồi sinh $ref: cho validator kiểm chứng lại thẻ này ở vòng kế${note:+: $note}") || { echo "không ghi được ORDERS.md"; exit 1; }
  decision anh "$lab" "hồi sinh $ref ($st → scored, lời dặn $n)" "qua Trụ sở${note:+: $note}"
  state_log "anh hồi sinh $ref qua Trụ sở (lời dặn $n)"
  echo "ĐÃ HỒI SINH: $ref · lời dặn $n cho vòng scout kế"
}

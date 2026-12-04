#!/usr/bin/env bash
# Kiểm thử lệnh mảng Ý tưởng (cs-ideas.sh: scout, idea) — CONTROL-SPEC §3.3, §3.5. Chạy: bash plugins/izi-company/scripts/tests/ideas.test.sh
. "$(dirname "$0")/lib.sh"
mk_workspace >/dev/null
CS() { bash "$SH" "$@"; }
printf 'TRACK: sub, ads      (sub | ads | vn)\n' >> company/CONFIG.md
# lab/ (mk_workspace): NEED_HUMAN bước 5, IDEA-007 validated, IDEA-008 killed — không có CONFIG riêng (track sub theo CONFIG công ty)
mkdir -p lab-ads/scout/ideas lab-vn/scout
printf 'TRACK: ads\nTHỊ TRƯỜNG: ads=ph\nNGÁCH ƯU TIÊN:\nLOẠI THÊM: sổ nợ\nMỞ LẠI:\n' > lab-ads/scout/CONFIG.md
printf 'STATUS: DONE\nVÒNG: 2026-W49c\nBƯỚC: 7 tổng kết\n\n## Nhật ký\n- 10:00 xong\n' > lab-ads/scout/STATE.md
cat > lab-ads/scout/IDEAS.md <<'EOF'
| ID | Tên | Track | Ngách | Điểm | Verdict | Trạng thái | Vòng |
|---|---|---|---|---|---|---|---|
| IDEA-001 | Một | ads | tính phụ cấp (P-001; S-002) | 58 | PARK | scored | W49b |
| IDEA-002 | Hai | ads | lịch giờ mùa | 50 | PARK | parked | W49b |
| IDEA-003 | Ba | ads | đổi tiền | 72 | KEEP | validated | W49c |
| IDEA-004 | Bốn | ads | lịch giờ mùa | 39 | KILL | killed | W49c |
| IDEA-005 | Năm | ads | n5 | 44 | KILL | draft | W49c |
| IDEA-006 | Sáu | ads | n6 | 80 | KEEP | handed-off | W49c |
EOF
printf '# IDEA-001 · Một\nTrack: ads\n\n## Một câu\nx\n\n## Nhật ký\n- 2026-12-01 idea-maker: tạo thẻ\n\n' > lab-ads/scout/ideas/IDEA-001-mot.md
printf '# IDEA-003 · Ba\nTrack: ads\n\n## Nhật ký\n- 2026-12-01 idea-maker: tạo thẻ\n\n## Ghi chú\n- khác\n' > lab-ads/scout/ideas/IDEA-003-ba.md
printf '# IDEA-004 · Bốn\nTrack: ads\n\n## Một câu\ny\n' > lab-ads/scout/ideas/IDEA-004-bon.md
printf 'TRACK: vn\n' > lab-vn/scout/CONFIG.md
printf 'STATUS: DONE\nBƯỚC: 7 tổng kết\n' > lab-vn/scout/STATE.md
printf '| ID | Tên | Track | Ngách | Điểm | Verdict | Trạng thái | Vòng |\n|---|---|---|---|---|---|---|---|\n' > lab-vn/scout/IDEAS.md

DEC=company/DECISIONS.md
dcount() { local n; n=$(grep -c '^| 20' "$DEC" 2>/dev/null); echo "${n:-0}"; }
# chạy lệnh, giữ đầu ra + mã, và kiểm DECISIONS tăng đúng N dòng
run() { local want="$1"; shift; local d0; d0=$(dcount); out=$(CS "$@" 2>&1); rc=$?; DD=$(( $(dcount) - d0 )); [ "$DD" = "$want" ] || no "DECISIONS +$want sau '$*' (được +$DD): $out"; }
# việc giả "đang chạy": .job trỏ vào một tiến trình sleep
fake_job() { local p; p=$(sleep 60 >/dev/null 2>&1 & echo $!); OCC="${OCC:-} $p"; printf 'pid=%s\nstart=%s\ndir=%s\nlog=x\nprompt=x\n' "$p" "$(date +%s)" "$PWD/$2" > "$JJ/$1.job"; }
end_job() { kill "$(jf "$1" pid)" 2>/dev/null; rm -f "$JJ/$1.job"; }
st_of() { awk -F'|' -v id="$2" '{ g=$2; gsub(/ /,"",g) } g==id { s=$8; gsub(/^ +| +$/,"",s); print s }' "$1/scout/IDEAS.md"; }

# ---------- lệnh có trong usage ----------
out=$(CS 2>&1); has "usage liệt kê lệnh mảng" "$out" "scout"; has "usage có idea" "$out" "idea"

# ---------- scout ----------
run 1 scout ads
[ "$rc" = 0 ] && ok || no "scout ads mã $rc: $out"
has "scout ads mở việc" "$out" "ĐÃ MỞ: lab-ads.scout"
[ "$(jf lab-ads.scout prompt)" = "/izi-scout:scout ads" ] && ok || no "prompt scout ads: $(jf lab-ads.scout prompt)"
[ "$(jf lab-ads.scout dir)" = "$PWD/lab-ads" ] && ok || no "thư mục scout: $(jf lab-ads.scout dir)"
has "DECISIONS scout" "$(tail -1 $DEC)" "| anh | lab-ads | chạy scout ads | qua Trụ sở |"
has "STATE nhật ký scout" "$(cat company/STATE.md)" "anh mở lab-ads.scout (ads) qua Trụ sở"
hasnt "track ads đang bật — không chú thích" "$out" "đang tắt"
wait_for 5 not_alive lab-ads.scout || no "lab-ads.scout không thoát"

run 1 scout lab-ads quick auto -- 'app "chấm"	công  cho tiệm nail'
[ "$rc" = 0 ] && ok || no "scout lab-ads quick auto mã $rc: $out"
[ "$(jf lab-ads.scout prompt)" = '/izi-scout:scout ads quick auto "app chấm công cho tiệm nail"' ] && ok || no "prompt có cờ + ngách: $(jf lab-ads.scout prompt)"
has "DECISIONS ghi cờ + ngách" "$(tail -1 $DEC)" 'chạy scout ads quick auto "app chấm công cho tiệm nail"'
wait_for 5 not_alive lab-ads.scout || no "lab-ads.scout (lần 2) không thoát"

run 1 scout vn
[ "$rc" = 0 ] && ok || no "scout vn (track tắt) vẫn chạy, mã $rc: $out"
has "chú thích track tắt" "$out" "(track vn đang tắt trong CONFIG — chỉ chạy vòng này)"
[ "$(jf lab-vn.scout prompt)" = "/izi-scout:scout vn" ] && ok || no "prompt scout vn: $(jf lab-vn.scout prompt)"
wait_for 5 not_alive lab-vn.scout || no "lab-vn.scout không thoát"

run 0 scout b2b
[ "$rc" = 1 ] && ok || no "track không có lab → mã 1 (được $rc)"
has "câu track không có lab" "$out" "không có lab cho track b2b"

run 0 scout ads lạ
[ "$rc" = 1 ] && ok || no "tham số lạ → mã 1 (được $rc)"

fake_job lab-ads.scout lab-ads
run 0 scout ads
[ "$rc" = 3 ] && ok || no "lab đang chạy → mã 3 (được $rc)"
has "câu đang chạy" "$out" "ĐANG CHẠY: lab-ads.scout — đợi vòng này xong"
end_job lab-ads.scout
fake_job lab-ads.spec lab-ads
run 0 scout ads
[ "$rc" = 3 ] && ok || no "spec đang chạy → mã 3 (được $rc)"
has "câu spec đang chạy" "$out" "ĐANG CHẠY: lab-ads.spec"
end_job lab-ads.spec

run 0 scout sub
[ "$rc" = 4 ] && ok || no "lab chờ bước 5 → mã 4 (được $rc): $out"
has "câu chờ anh chọn" "$out" "LAB ĐANG CHỜ ANH CHỌN Ý TƯỞNG"

printf 'STATUS: PAUSED\n' > company/STATE.md
run 1 scout ads
has "công ty tạm dừng vẫn chạy, có dòng nhắc" "$out" "(công ty đang tạm dừng — việc này vẫn chạy vì anh mở)"
wait_for 5 not_alive lab-ads.scout || no "lab-ads.scout (paused) không thoát"
printf 'STATUS: RUNNING\n\n## Nhật ký\n- a\n' > company/STATE.md

# ---------- idea: tham số ----------
run 0 idea
[ "$rc" = 1 ] && ok || no "idea không op → 1"
run 0 idea approve IDEA-007
[ "$rc" = 1 ] && ok || no "ref thiếu lab → 1"
has "câu ref sai" "$out" "ref sai"
run 0 idea approve lab-ads:IDEA-099
[ "$rc" = 1 ] && ok || no "thẻ không có → 1"
run 0 idea approve lab-zz:IDEA-001
[ "$rc" = 1 ] && ok || no "lab không có → 1"

# ---------- idea approve qua G1 ----------
cat > company/INBOX.md <<'EOF'
# Việc chờ anh quyết

### G1-004 [MỞ] Chọn ý tưởng sub — 2026-12-04
App: (chưa có) · Team: scout (lab/, track sub)
- sub:IDEA-007 A — critic KEEP 78đ.
Anh chọn:
  a) đi tiếp IDEA-007
Trả lời: /company approve G1-004 a

### G1-002 [XONG 2026-12-01: a] cũ — 2026-12-01
- lab-ads:IDEA-003 cũ
EOF
run 1 idea approve lab:IDEA-007 -- làm bản iOS trước
[ "$rc" = 0 ] && ok || no "approve qua G1 mã $rc: $out"
has "approve G1 in dòng answer" "$out" "ĐÃ GHI: G1-004 → lab:IDEA-007 (anh duyệt ở tab Ý tưởng): làm bản iOS trước"
has "approve G1 in dòng kick" "$out" "ĐÃ GỌI LƯỢT ĐIỀU PHỐI"
has "INBOX có → Trả lời" "$(cat company/INBOX.md)" "→ Trả lời: lab:IDEA-007 (anh duyệt ở tab Ý tưởng): làm bản iOS trước"
[ "$(st_of lab IDEA-007)" = validated ] && ok || no "qua G1 không tự sửa IDEAS (được $(st_of lab IDEA-007))"
has "DECISIONS G1" "$(tail -1 $DEC)" "G1 duyệt lab:IDEA-007 (trả lời G1-004)"
wait_for 10 test ! -d "$JJ/.tick.lock" || no "lượt điều phối do kick không xong"
# G1 đã XONG không tính: lab-ads:IDEA-003 đi thẳng (lab-ads không ở bước 5 → scout-spec)
run 1 idea approve lab-ads:IDEA-003
[ "$rc" = 0 ] && ok || no "approve trực tiếp mã $rc: $out"
has "approve trực tiếp mở spec" "$out" "ĐÃ MỞ: lab-ads.spec"
[ "$(st_of lab-ads IDEA-003)" = approved ] && ok || no "IDEAS → approved (được $(st_of lab-ads IDEA-003))"
[ "$(jf lab-ads.spec prompt)" = "/izi-scout:scout-spec IDEA-003" ] && ok || no "prompt spec: $(jf lab-ads.spec prompt)"
has "Nhật ký thẻ khi duyệt" "$(sed -n '/^## Nhật ký/,/^## Ghi chú/p' lab-ads/scout/ideas/IDEA-003-ba.md)" "- $(date +%Y-%m-%d) anh (Trụ sở): duyệt"
has "mục sau Nhật ký giữ nguyên" "$(tail -2 lab-ads/scout/ideas/IDEA-003-ba.md)" "## Ghi chú"
has "DECISIONS trực tiếp" "$(tail -1 $DEC)" "G1 duyệt lab-ads:IDEA-003 (trực tiếp)"
wait_for 5 not_alive lab-ads.spec || no "lab-ads.spec không thoát"

run 0 idea approve lab-ads:IDEA-003
[ "$rc" = 0 ] && ok || no "duyệt lại thẻ approved → 0"
has "đã duyệt rồi" "$out" "ĐÃ DUYỆT RỒI (approved)"
run 0 idea approve lab-ads:IDEA-006
has "handed-off cũng là đã duyệt" "$out" "ĐÃ DUYỆT RỒI (handed-off)"

run 0 idea approve lab-ads:IDEA-004
[ "$rc" = 2 ] && ok || no "killed không --force → 2 (được $rc)"
has "câu thẻ đã loại" "$out" 'THẺ ĐÃ BỊ LOẠI — bấm lại với "vẫn duyệt"'

# lab ở bước 5, không G1 (đã trả lời) → prompt /izi-scout:scout <ID>; killed + --force được
printf '# x\n' > company/INBOX.md
run 1 idea approve lab:IDEA-008 --force
[ "$rc" = 0 ] && ok || no "approve --force mã $rc: $out"
[ "$(jf lab.spec prompt)" = "/izi-scout:scout IDEA-008" ] && ok || no "bước 5 → /izi-scout:scout <ID>: $(jf lab.spec prompt)"
wait_for 5 not_alive lab.spec || no "lab.spec không thoát"

# spec đang chạy → lời dặn; scout đang chạy → 3
fake_job lab-ads.spec lab-ads
run 1 idea approve lab-ads:IDEA-001 -- gấp
[ "$rc" = 0 ] && ok || no "approve khi spec chạy mã $rc: $out"
has "lời dặn khi spec chạy" "$out" "ĐÃ GHI LỜI DẶN O-1: lab-ads:IDEA-001 sẽ bàn giao ở lượt sau"
has "ORDERS có khối" "$(cat company/ORDERS.md)" "### O-1 [MỞ] lab-ads.spec"
has "ORDERS thân" "$(cat company/ORDERS.md)" "anh duyệt lab-ads:IDEA-001 — bàn giao sau khi xong thẻ đang làm: gấp"
[ "$(st_of lab-ads IDEA-001)" = scored ] && ok || no "lời dặn không sửa IDEAS"
end_job lab-ads.spec
fake_job lab-ads.scout lab-ads
run 0 idea approve lab-ads:IDEA-001
[ "$rc" = 3 ] && ok || no "approve khi scout chạy → 3 (được $rc)"
run 0 idea park lab-ads:IDEA-001 -- x
[ "$rc" = 3 ] && ok || no "park khi scout chạy → 3 (được $rc)"
run 0 idea revive lab-ads:IDEA-002
[ "$rc" = 3 ] && ok || no "revive khi scout chạy → 3 (được $rc)"
end_job lab-ads.scout

# ---------- park / kill ----------
cat > company/INBOX.md <<'EOF'
### G1-005 [MỞ] Chọn ý tưởng ads — 2026-12-04
- ads:IDEA-001 Một
EOF
run 1 idea park lab-ads:IDEA-001 -- chờ số liệu tháng 1
[ "$rc" = 0 ] && ok || no "park mã $rc: $out"
has "park in đã đổi" "$out" "ĐÃ ĐỔI: lab-ads:IDEA-001 → parked"
has "park nhắc G1 vẫn mở" "$out" "(G1-005 vẫn mở — trả lời ở Tổng quan nếu muốn bỏ cả mục)"
[ "$(st_of lab-ads IDEA-001)" = parked ] && ok || no "IDEAS → parked"
has "IDEAS giữ Verdict" "$(grep IDEA-001 lab-ads/scout/IDEAS.md)" "| PARK | parked |"
has "Nhật ký thẻ park" "$(cat lab-ads/scout/ideas/IDEA-001-mot.md)" "- $(date +%Y-%m-%d) anh (Trụ sở): → parked: chờ số liệu tháng 1"
[ "$(grep -A1 'idea-maker: tạo thẻ' lab-ads/scout/ideas/IDEA-001-mot.md | tail -1)" = "- $(date +%Y-%m-%d) anh (Trụ sở): → parked: chờ số liệu tháng 1" ] && ok || no "dòng nhật ký nằm ngay sau dòng cuối của mục Nhật ký"
has "INBOX không đổi" "$(cat company/INBOX.md)" "### G1-005 [MỞ]"
hasnt "INBOX không trả lời" "$(cat company/INBOX.md)" "→ Trả lời"

run 0 idea park lab-ads:IDEA-004 -- x
[ "$rc" = 2 ] && ok || no "park thẻ killed → 2 (được $rc)"
run 0 idea kill lab-ads:IDEA-001
[ "$rc" = 1 ] && ok || no "kill không lý do → 1 (được $rc)"
has "câu thiếu lý do" "$out" "loại thẻ cần lý do"

run 1 idea kill lab-ads:IDEA-002 --exclude-niche -- ngách nhỏ
[ "$rc" = 0 ] && ok || no "kill --exclude-niche mã $rc: $out"
[ "$(st_of lab-ads IDEA-002)" = killed ] && ok || no "IDEAS → killed"
has "LOẠI THÊM nối ngách" "$(grep '^LOẠI THÊM:' lab-ads/scout/CONFIG.md)" "LOẠI THÊM: sổ nợ; lịch giờ mùa"
has "DECISIONS kill ghi loại cả ngách" "$(tail -1 $DEC)" "kill lab-ads:IDEA-002 → killed (loại cả ngách)"
# thẻ khác cùng ngách → không trùng; draft → kill được; thẻ không có card, không có mục Nhật ký
run 1 idea kill lab-ads:IDEA-005 --exclude-niche -- trùng
[ "$rc" = 0 ] && ok || no "kill draft mã $rc: $out"
printf '| IDEA-009 | Chín | ads | lịch giờ mùa | 40 | KILL | scored | W49c |\n' >> lab-ads/scout/IDEAS.md
run 1 idea kill lab-ads:IDEA-009 --exclude-niche -- trùng ngách
[ "$(grep -o 'lịch giờ mùa' lab-ads/scout/CONFIG.md | wc -l | tr -d ' ')" = 1 ] && ok || no "LOẠI THÊM không trùng: $(grep '^LOẠI THÊM:' lab-ads/scout/CONFIG.md)"
# ngách bỏ phần (P-…; S-…) cuối khi nối; CONFIG chưa có dòng LOẠI THÊM → thêm dòng
printf 'TRACK: ads\n' > lab-ads/scout/CONFIG.md
printf '| IDEA-010 | Mười | ads | tính phụ cấp (P-001; S-002) | 40 | KILL | scored | W49c |\n' >> lab-ads/scout/IDEAS.md
run 1 idea kill lab-ads:IDEA-010 --exclude-niche -- y
has "thêm dòng LOẠI THÊM, bỏ mã nguồn" "$(cat lab-ads/scout/CONFIG.md)" "LOẠI THÊM: tính phụ cấp"
hasnt "không chép mã P-" "$(grep '^LOẠI THÊM:' lab-ads/scout/CONFIG.md)" "P-001"

# ---------- revive ----------
run 1 idea revive lab-ads:IDEA-004 -- thị trường đổi
[ "$rc" = 0 ] && ok || no "revive mã $rc: $out"
has "revive in" "$out" "ĐÃ HỒI SINH: lab-ads:IDEA-004 · lời dặn O-2 cho vòng scout kế"
[ "$(st_of lab-ads IDEA-004)" = scored ] && ok || no "IDEAS → scored (được $(st_of lab-ads IDEA-004))"
has "ORDERS cho scout" "$(cat company/ORDERS.md)" "### O-2 [MỞ] lab-ads.scout"
has "ORDERS thân revive" "$(cat company/ORDERS.md)" "anh hồi sinh lab-ads:IDEA-004: cho validator kiểm chứng lại thẻ này ở vòng kế: thị trường đổi"
has "Nhật ký thẻ revive (tạo mục)" "$(cat lab-ads/scout/ideas/IDEA-004-bon.md)" "## Nhật ký"
has "Nhật ký thẻ revive dòng" "$(cat lab-ads/scout/ideas/IDEA-004-bon.md)" "anh (Trụ sở): hồi sinh killed → scored: thị trường đổi"
run 0 idea revive lab-ads:IDEA-004
[ "$rc" = 2 ] && ok || no "revive thẻ scored → 2 (được $rc)"

# ---------- Trụ sở gọi đúng lệnh (đối số như hq_ideas.validate_idea tạo ra) ----------
run 1 idea park lab-ads:IDEA-004
[ "$rc" = 0 ] && ok || no "park không lý do được: $out"
has "park không lý do: nhật ký không có ':'" "$(tail -1 lab-ads/scout/ideas/IDEA-004-bon.md)" "anh (Trụ sở): → parked"

lib_done

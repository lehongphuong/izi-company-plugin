#!/usr/bin/env bash
# Kiểm thử mảng Cài đặt: company.sh config get|schema|set|cron (cs-config.sh — docs/hq/CONTROL-SPEC.md §6.1, §6.3).
# Chạy: bash plugins/izi-company/scripts/tests/config.test.sh   (workspace giả trong thư mục tạm, launchctl giả)
. "$(dirname "$0")/lib.sh"
mk_workspace >/dev/null

CFG=company/CONFIG.md
cat > "$CFG" <<'EOF'
TÊN: Công ty Thử
TRACK: sub, ads                         (sub | ads | vn, nhiều thì cách nhau dấu phẩy)
THỊ TRƯỜNG: both                     (vn | global | both — cho marketing)
NỀN TẢNG: cả hai                   (ios | android | cả hai)
MVP TỐI ĐA: 2 tuần
NGÂN SÁCH UA: 300                  (USD/tháng; mọi khoản chi vẫn qua G5)
NGÂN SÁCH MARKETING: 50 USD
MAX_BUILDS: 1                      (số việc nặng cùng lúc: máy ảo ăn RAM)
CỔNG: G1, G6                       (G6 chỉ hỏi khi dừng app)
GIỜ_BÁO_CÁO: 08
CHILD_FLAGS: --flag-x  (chú thích)
CHILD_MODEL: (trống)
HQ: tắt
HQ_ACCESS_AUD: aud0123456789abcdef
GHI_CHÚ_RIÊNG: giữ nguyên dòng này   (không ai sửa)
EOF
cp "$CFG" "$T/config.orig"
ndec() { grep -c 'CONFIG ' company/DECISIONS.md; }
line() { grep -m1 -E "^$1:" "$CFG"; }

# --- schema: JSON hợp lệ, đúng bảng khoá ---
sch=$(bash "$SH" config schema); rc=$?
[ $rc = 0 ] && ok || no "config schema mã 0 (đang $rc)"
chk=$(printf '%s' "$sch" | python3 -c '
import json, sys
d = json.load(sys.stdin)
k = {e["key"]: e for e in d}
assert isinstance(d, list) and all(e.get("editable") is True for e in d)
assert k["TRACK"]["type"] == "list" and k["TRACK"]["options"] == ["sub", "ads", "vn"] and k["TRACK"]["min_items"] == 1
assert k["CỔNG"]["always"] == ["G5"] and k["CỔNG"]["options"] == ["G1", "G4", "G5", "G6"]
assert k["THỊ TRƯỜNG"]["options"] == ["vn", "global", "both"] and k["NỀN TẢNG"]["options"][2] == "cả hai"
assert (k["MAX_BUILDS"]["min"], k["MAX_BUILDS"]["max"]) == (1, 4) and k["MVP TỐI ĐA"]["unit"] == "tuần"
assert k["GIỜ_BÁO_CÁO"]["type"] == "hour" and k["HR_TỐI_ĐA_TUẦN"]["if_present"] is True
assert (k["TICK_GOM_PHÚT"]["min"], k["TICK_GOM_PHÚT"]["max"], k["TICK_GOM_PHÚT"]["unit"]) == (0, 60, "phút")
assert "SECRETS" not in k and "CHILD_FLAGS" not in k and len(d) == 26
print("ok")' 2>&1)
has "schema là JSON đúng bảng khoá" "$chk" "ok"

# --- get ---
has "get một khoá (bỏ chú thích)" "$(bash "$SH" config get MAX_BUILDS)" "MAX_BUILDS: 1"
[ "$(bash "$SH" config get "THỊ TRƯỜNG")" = "THỊ TRƯỜNG: both" ] && ok || no "get khoá tiếng Việt"
[ "$(bash "$SH" config get "thị trường")" = "THỊ TRƯỜNG: both" ] && ok || no "get không phân biệt hoa thường"
out=$(bash "$SH" config get); has "get tất cả" "$out" "NGÂN SÁCH UA: 300"
has "get che khoá bí mật" "$out" "HQ_ACCESS_AUD: •••"; hasnt "get không lộ giá trị bí mật" "$out" "aud0123456789"
has "get khoá (trống) → rỗng" "$out" "CHILD_MODEL: "; hasnt "get bỏ (trống)" "$out" "(trống)"
bash "$SH" config get KHÔNG_CÓ >/dev/null; rc=$?; [ $rc = 1 ] && ok || no "get khoá không có → mã 1 (đang $rc)"

# --- set: giữ chú thích, giữ cột, chỉ đổi đúng dòng ---
out=$(bash "$SH" config set "NGÂN SÁCH UA" 1500); rc=$?
[ $rc = 0 ] && ok || no "set số mã 0 (đang $rc: $out)"
has "set in ĐÃ ĐỔI" "$out" "ĐÃ ĐỔI: NGÂN SÁCH UA = 1500"
[ "$(line "NGÂN SÁCH UA")" = "NGÂN SÁCH UA: 1500                 (USD/tháng; mọi khoản chi vẫn qua G5)" ] && ok || no "giữ chú thích đúng cột: $(line "NGÂN SÁCH UA")"
has "DECISIONS ghi đổi" "$(cat company/DECISIONS.md)" "| anh | - | CONFIG NGÂN SÁCH UA: 300 → 1500 | qua Trụ sở |"
out=$(bash "$SH" config set "thị trường" VN); has "set khoá tiếng Việt (chữ thường)" "$out" "ĐÃ ĐỔI: THỊ TRƯỜNG = vn"
[ "$(line "THỊ TRƯỜNG")" = "THỊ TRƯỜNG: vn                       (vn | global | both — cho marketing)" ] && ok || no "khoá tiếng Việt giữ chú thích: $(line "THỊ TRƯỜNG")"
bash "$SH" config set "NỀN TẢNG" "Cả Hai" >/dev/null; [ "$(line "NỀN TẢNG")" = "NỀN TẢNG: cả hai                   (ios | android | cả hai)" ] && ok || no "chọn có dấu cách, không đổi"
out=$(bash "$SH" config set TRACK "vn sub"); has "danh sách xếp theo miền" "$out" "ĐÃ ĐỔI: TRACK = sub, vn"
has "danh sách giữ chú thích" "$(line TRACK)" "TRACK: sub, vn                          (sub | ads | vn"
out=$(bash "$SH" config set "MVP TỐI ĐA" 3); has "số + tuần" "$out" "ĐÃ ĐỔI: MVP TỐI ĐA = 3 tuần"
[ "$(line "MVP TỐI ĐA")" = "MVP TỐI ĐA: 3 tuần" ] && ok || no "MVP ghi kèm tuần"
bash "$SH" config set "MVP TỐI ĐA" "4 tuần" >/dev/null; [ "$(line "MVP TỐI ĐA")" = "MVP TỐI ĐA: 4 tuần" ] && ok || no "MVP nhận cả '4 tuần'"
bash "$SH" config set "NGÂN SÁCH MARKETING" 60 >/dev/null; [ "$(line "NGÂN SÁCH MARKETING")" = "NGÂN SÁCH MARKETING: 60 USD" ] && ok || no "giữ đơn vị cũ sau số: $(line "NGÂN SÁCH MARKETING")"
out=$(bash "$SH" config set GIỜ_BÁO_CÁO 7); has "giờ 2 chữ số" "$out" "ĐÃ ĐỔI: GIỜ_BÁO_CÁO = 07"

# --- CỔNG luôn giữ G5 ---
out=$(bash "$SH" config set CỔNG "G1 G4"); rc=$?
[ $rc = 0 ] && ok || no "CỔNG mã 0 (đang $rc)"
has "CỔNG cảnh báo tự thêm G5" "$out" "G5 luôn bật"; has "CỔNG có G5" "$out" "ĐÃ ĐỔI: CỔNG = G1, G4, G5"
[ "$(line CỔNG)" = "CỔNG: G1, G4, G5                   (G6 chỉ hỏi khi dừng app)" ] && ok || no "CỔNG giữ chú thích: $(line CỔNG)"
out=$(bash "$SH" config set CỔNG ""); has "CỔNG rỗng → chỉ G5" "$out" "ĐÃ ĐỔI: CỔNG = G5"
sed -i.bak "s/^CỔNG:.*/CỔNG: G1, G6   (cũ)/" "$CFG"
out=$(bash "$SH" config set CỔNG "G1, G6"); has "CỔNG cũ thiếu G5 → vẫn ghi thêm G5" "$out" "ĐÃ ĐỔI: CỔNG = G1, G5, G6"

# --- KHÔNG ĐỔI ---
n=$(ndec); out=$(bash "$SH" config set MAX_BUILDS 1); rc=$?
[ $rc = 0 ] && ok || no "KHÔNG ĐỔI mã 0 (đang $rc)"
has "KHÔNG ĐỔI" "$out" "KHÔNG ĐỔI"; [ "$(ndec)" = "$n" ] && ok || no "KHÔNG ĐỔI không ghi DECISIONS"
out=$(bash "$SH" config set CỔNG "G6 G5 G1"); has "danh sách cùng tập → KHÔNG ĐỔI" "$out" "KHÔNG ĐỔI"
out=$(bash "$SH" config set "NGÂN SÁCH MARKETING" "60 USD"); has "số kèm đơn vị cũ → KHÔNG ĐỔI" "$out" "KHÔNG ĐỔI"

# --- khoá cấm → 2, miền sai → 1, file không đổi ---
cp "$CFG" "$T/before"; n=$(ndec)
for k in CHILD_FLAGS SECRETS HQ_ACCESS_AUD HQ_PORT TÊN XYZ; do
  out=$(bash "$SH" config set "$k" abc); rc=$?
  [ $rc = 2 ] && ok || no "khoá cấm $k → mã 2 (đang $rc: $out)"
done
has "khoá cấm: lời nhắn" "$out" "khoá không cho sửa từ Trụ sở: XYZ"
while IFS='|' read -r k v want; do
  out=$(bash "$SH" config set "$k" "$v"); rc=$?
  [ $rc = 1 ] && ok || no "miền sai $k=$v → mã 1 (đang $rc: $out)"
  has "miền sai $k: lời nhắn" "$out" "giá trị không hợp lệ cho $k: $want"
done <<'EOF'
MAX_BUILDS|9|số 1–4
MAX_BUILDS|-1|số 1–4
MAX_BUILDS|2.5|số 1–4
THỊ TRƯỜNG|mars|vn | global | both
TRACK||một hay nhiều trong {sub, ads, vn}, ít nhất 1
TRACK|sub, ios|một hay nhiều trong {sub, ads, vn}
CỔNG|G7|một hay nhiều trong {G1, G4, G5, G6}, luôn có G5
GIỜ_BÁO_CÁO|24|giờ 00–23
ĐIỂM TỰ DUYỆT|49|số 50–100
MVP TỐI ĐA|3 ngày|số 1–8 tuần
NGÂN SÁCH UA|100001|số 0–100000
KHI_RẢNH|có|bật | tắt
EOF
cmp -s "$CFG" "$T/before" && ok || no "khoá cấm / miền sai không sửa file"
[ "$(ndec)" = "$n" ] && ok || no "khoá cấm / miền sai không ghi DECISIONS"
out=$(bash "$SH" config set MAX_BUILDS "$(printf '2\nX: y')"); rc=$?; [ $rc = 1 ] && ok || no "giá trị nhiều dòng → mã 1 (đang $rc)"

# --- khoá chưa có → thêm cuối file (kể cả file thiếu xuống dòng cuối) ---
printf 'HQ_PORT: 7710' >> "$CFG"
out=$(bash "$SH" config set BACKUP bật); has "khoá chưa có" "$out" "ĐÃ ĐỔI: BACKUP = bật"
[ "$(tail -2 "$CFG")" = "$(printf 'HQ_PORT: 7710\nBACKUP: bật')" ] && ok || no "thêm BACKUP cuối file: $(tail -2 "$CFG")"
has "DECISIONS: khoá mới (trống) → bật" "$(cat company/DECISIONS.md)" "CONFIG BACKUP: (trống) → bật"
bash "$SH" config set HR_TỐI_ĐA_TUẦN 3 >/dev/null; [ "$(tail -1 "$CFG")" = "HR_TỐI_ĐA_TUẦN: 3" ] && ok || no "thêm HR_TỐI_ĐA_TUẦN"

# --- dòng khác giữ nguyên từng byte; DECISIONS đúng số dòng ---
for k in "TÊN" "CHILD_FLAGS" "CHILD_MODEL" "HQ_ACCESS_AUD" "GHI_CHÚ_RIÊNG" "MAX_BUILDS"; do
  [ "$(line "$k")" = "$(grep -m1 -E "^$k:" "$T/config.orig")" ] && ok || no "dòng $k giữ nguyên"
done
[ "$(grep -c . "$CFG")" = "$(( $(grep -c . "$T/config.orig") + 3 ))" ] && ok || no "không thêm/bớt dòng nào khác"
# đổi thành công: UA, THỊ TRƯỜNG, TRACK, MVP×2, MARKETING, GIỜ, CỔNG×3, BACKUP, HR = 12
[ "$(ndec)" = 12 ] && ok || no "DECISIONS: mỗi lần đổi đúng một dòng (đang $(ndec))"
ls company/.CONFIG.md.tmp.* >/dev/null 2>&1 && no "còn file tạm" || ok

# --- cron ---
printf '#!/bin/bash\necho "$*" >> "%s/launchctl.log"\n' "$T" > "$T/bin/launchctl"; chmod +x "$T/bin/launchctl"
for m in 4 241 abc "" 0015x; do
  out=$(IZI_LAUNCHCTL="$T/bin/launchctl" bash "$SH" config cron "$m"); rc=$?
  [ $rc = 1 ] && ok || no "cron '$m' → mã 1 (đang $rc)"
done
has "cron sai: lời nhắn" "$out" "số phút không hợp lệ"
out=$(IZI_LAUNCHCTL="$T/bin/launchctl" bash "$SH" config cron 15); rc=$?
[ $rc = 0 ] && ok || no "cron 15 mã 0 (đang $rc: $out)"
[ "$(cat "$JJ/.cron-interval")" = 15 ] && ok || no "cron ghi .cron-interval"
if [ "$(uname)" = Darwin ]; then has "cron in lại đầu ra install-cron" "$out" "mỗi 15 phút"; else has "cron in dòng crontab" "$out" "*/15 * * * *"; fi
has "cron ghi DECISIONS" "$(cat company/DECISIONS.md)" "lịch tick mỗi 15 phút"
out=$(IZI_LAUNCHCTL="$T/bin/launchctl" bash "$SH" config cron 090); [ "$(cat "$JJ/.cron-interval")" = 90 ] && ok || no "cron 090 → 90"

# --- cron bấm từ Trụ sở (macOS): không được tắt chính server đang chờ kết quả ---
if [ "$(uname)" = Darwin ]; then
  label="io.izisoft.company.ws"; LA="$HOME/Library/LaunchAgents"; mkdir -p "$LA"
  # Trụ sở giả: tiến trình tên *hq.py* ghi pid của nó vào .jobs/hq.pid rồi gọi company.sh như hq.py (run_cs)
  cat > "$T/fake_hq.py" <<'EOF'
import os, subprocess, sys
open(os.path.join(sys.argv[1], "hq.pid"), "w").write(str(os.getpid()))
r = subprocess.run(["bash", sys.argv[2], "config", "cron", sys.argv[3]], stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
sys.stdout.write(r.stdout.decode("utf-8") + "rc=%d\n" % r.returncode)
EOF
  : > "$T/launchctl.log"; touch "$LA/$label.hq.plist"
  out=$(IZI_LAUNCHCTL="$T/bin/launchctl" python3 "$T/fake_hq.py" "$JJ" "$SH" 20)
  has "cron từ Trụ sở: mã 0" "$out" "rc=0"; has "cron từ Trụ sở: giữ Trụ sở" "$out" "Trụ sở: giữ nguyên"
  [ "$(cat "$JJ/.cron-interval")" = 20 ] && ok || no "cron từ Trụ sở ghi .cron-interval"
  has "cron từ Trụ sở: plist tick mới" "$(cat "$LA/$label.plist")" "<integer>1200</integer>"
  hasnt "cron từ Trụ sở: không đụng agent Trụ sở" "$(cat "$T/launchctl.log")" "$label.hq"
  has "cron từ Trụ sở: DECISIONS" "$(cat company/DECISIONS.md)" "lịch tick mỗi 20 phút"
  rm -f "$LA/$label.hq.plist"
  out=$(IZI_LAUNCHCTL="$T/bin/launchctl" python3 "$T/fake_hq.py" "$JJ" "$SH" 25)
  has "cron từ Trụ sở chưa có agent: trả lời ngay" "$out" "đang cài lịch tick mỗi 25 phút"
  wait_for 8 grep -qx 25 "$JJ/.cron-interval" && ok || no "cron từ Trụ sở chưa có agent: install-cron chạy nền"
  rm -f "$JJ/hq.pid"
fi

# --- cách dùng ---
bash "$SH" config >/dev/null; rc=$?; [ $rc = 1 ] && ok || no "config không lệnh con → mã 1"
out=$(bash "$SH" config set MAX_BUILDS); rc=$?; [ $rc = 1 ] && ok || no "set thiếu giá trị → mã 1"; has "set thiếu: cách dùng" "$out" "dùng: company.sh config"
has "usage liệt kê mảng config" "$(bash "$SH" khonglenh 2>&1)" "config"

lib_done

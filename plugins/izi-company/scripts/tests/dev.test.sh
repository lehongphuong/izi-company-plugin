#!/usr/bin/env bash
# Kiểm cs-dev.sh (mảng Dev, docs/hq/CONTROL-SPEC.md §4.3) bằng workspace giả + `claude` giả của lib.sh.
# Chạy: bash plugins/izi-company/scripts/tests/dev.test.sh
. "$(dirname "$0")/lib.sh"
mk_workspace >/dev/null
# app thứ hai (để thử HẾT CHỖ khi MAX_BUILDS=1)
mkdir -p apps/other/qa
printf 'STATUS: RUNNING\n\n## Nhật ký\n' > apps/other/qa/STATE.md
echo '| other | IDEA-009 | build | - | apps/other | - | chờ | 2026-12-01 |' >> company/PORTFOLIO.md
DEC=company/DECISIONS.md
ndec() { grep -c "| $1 |" "$DEC" 2>/dev/null || true; }
nchg() { ls "$1"/handoff/CHANGE-*.md 2>/dev/null | wc -l | tr -d ' '; }

# ----- sai tham số / không có app
out=$(bash "$SH" team 2>&1); rc=$?; [ $rc = 1 ] && ok || no "team không tham số → 1 (đang $rc)"; has "team: cách dùng" "$out" "dùng: team <slug>"
out=$(bash "$SH" team nope test 2>&1); rc=$?; [ $rc = 1 ] && ok || no "app không có → 1 (đang $rc)"; has "app không có" "$out" "không có app nope"
out=$(bash "$SH" team demo deploy 2>&1); rc=$?; [ $rc = 1 ] && ok || no "op sai → 1 (đang $rc)"; has "op sai" "$out" "op sai: deploy"
out=$(bash "$SH" team demo test fast 2>&1); rc=$?; [ $rc = 1 ] && ok || no "mức sai → 1 (đang $rc)"
out=$(bash "$SH" 2>&1); has "usage liệt kê mảng team" "$out" "team"

# ----- test: công ty PAUSED vẫn chạy (anh mở), có ghi chú → CHANGE file + prompt
d0=$(ndec demo)
out=$(FAKE_SLEEP=4 bash "$SH" team demo test quick -- "sửa màn chủ trước" 2>&1); rc=$?
[ $rc = 0 ] && ok || no "test → 0 (đang $rc): $out"
has "test: mở demo.qa" "$out" "ĐÃ MỞ: demo.qa"
has "test: công ty tạm dừng vẫn chạy" "$out" "công ty đang tạm dừng — việc này vẫn chạy vì anh mở"
chg=$(ls apps/demo/handoff/CHANGE-*.md 2>/dev/null | head -1)
[ -n "$chg" ] && ok || no "test: ghi handoff/CHANGE-….md"
case "$(basename "$chg")" in CHANGE-[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]-[0-9][0-9][0-9][0-9].md) ok ;; *) no "tên CHANGE sai: $chg" ;; esac
has "CHANGE: tiêu đề" "$(cat "$chg")" "# Yêu cầu của anh (Trụ sở)"
has "CHANGE: nội dung" "$(cat "$chg")" "sửa màn chủ trước"
[ "$(jf demo.qa prompt)" = "/izi-team:team quick no-release — đọc handoff/$(basename "$chg") (yêu cầu của anh)" ] && ok || no "test: prompt sai: $(jf demo.qa prompt)"
[ "$(jf demo.qa dir)" = "$T/ws/apps/demo" ] && ok || no "test: chạy trong thư mục app"
[ $(( $(ndec demo) - d0 )) = 1 ] && ok || no "test: DECISIONS đúng một dòng"
has "test: DECISIONS" "$(cat "$DEC")" "| anh | demo | test quick | qua Trụ sở: sửa màn chủ trước |"
has "test: nhật ký công ty" "$(cat company/STATE.md)" "anh mở demo.qa (test quick) qua Trụ sở"
sed -i.bak 's/^STATUS: PAUSED/STATUS: RUNNING/' company/STATE.md

# ----- đang chạy → mã 3, không ghi CHANGE, không ghi DECISIONS
d0=$(ndec demo); c0=$(nchg apps/demo)
for op in test release feedback; do
  out=$(bash "$SH" team demo $op -- "x" 2>&1); rc=$?
  [ $rc = 3 ] && ok || no "$op khi demo.qa chạy → 3 (đang $rc)"
  has "$op: báo đang chạy" "$out" "ĐANG CHẠY: demo.qa"
done
[ "$(nchg apps/demo)" = "$c0" ] && ok || no "mã 3 không để lại CHANGE file"
[ "$(ndec demo)" = "$d0" ] && ok || no "mã 3 không ghi DECISIONS"

# ----- storecheck: việc nhẹ, không bị MAX_BUILDS chặn dù demo.qa (nặng) đang chạy
out=$(bash "$SH" team demo storecheck 2>&1); rc=$?
[ $rc = 0 ] && ok || no "storecheck → 0 (đang $rc): $out"
has "storecheck: mở demo.store" "$out" "ĐÃ MỞ: demo.store"
hasnt "storecheck: không hết chỗ" "$out" "HẾT CHỖ"
has "storecheck: prompt chỉ kiểm" "$(jf demo.store prompt)" "Chỉ KIỂM trạng thái store của app này"
has "storecheck: prompt ghi mục" "$(jf demo.store prompt)" '"## Trạng thái store" ở CUỐI qa/STORE.md'
has "storecheck: DECISIONS" "$(cat "$DEC")" "| anh | demo | storecheck | qua Trụ sở |"
hasnt "storecheck: không ghi CHANGE" "$(ls apps/demo/handoff)" "-2.md"

# ----- việc nặng thứ hai ở app khác → HẾT CHỖ (4), bỏ CHANGE vừa ghi
out=$(bash "$SH" team other test -- "y" 2>&1); rc=$?
[ $rc = 4 ] && ok || no "app khác khi hết chỗ → 4 (đang $rc)"; has "hết chỗ" "$out" "HẾT CHỖ"
[ "$(nchg apps/other)" = 0 ] && ok || no "hết chỗ thì xoá CHANGE vừa ghi"

# ----- note khi đang chạy → inject vào demo.qa, không sửa BUGS.md
b0=$(cksum < apps/demo/qa/BUGS.md)
out=$(bash "$SH" team demo note --bug BUG-002 --pri urgent -- "làm bug này trước" 2>&1); rc=$?
[ $rc = 0 ] && ok || no "note inject → 0 (đang $rc): $out"
has "note: gửi vào việc đang chạy" "$out" "nhắn demo.qa"
has "note: ĐÃ GỬI" "$out" "ĐÃ GỬI"
has "note: lời nhắn có mã bug + ưu tiên" "$(cat $JJ/demo.qa.msgs)" '"mode": "inject", "text": "[BUG-002 → urgent] làm bug này trước"'
[ "$(cksum < apps/demo/qa/BUGS.md)" = "$b0" ] && ok || no "note không sửa BUGS.md"
[ "$(grep -c 'nhắn demo.qa (inject)' "$DEC")" = 1 ] && ok || no "note inject ghi DECISIONS đúng một lần"

# ----- note sai tham số
out=$(bash "$SH" team demo note --pri high -- "x" 2>&1); rc=$?; [ $rc = 1 ] && ok || no "--pri thiếu --bug → 1 (đang $rc)"
out=$(bash "$SH" team demo note --bug BUG-x -- "x" 2>&1); rc=$?; [ $rc = 1 ] && ok || no "mã bug sai → 1 (đang $rc)"
out=$(bash "$SH" team demo note --bug BUG-1 --pri gấp -- "x" 2>&1); rc=$?; [ $rc = 1 ] && ok || no "ưu tiên sai → 1 (đang $rc)"
out=$(bash "$SH" team demo note -- "   " 2>&1); rc=$?; [ $rc = 1 ] && ok || no "lời nhắn rỗng → 1 (đang $rc)"

# ----- hết việc chạy → note thành lời dặn ORDERS cho demo.qa
wait_for 10 not_alive demo.qa && ok || no "demo.qa giả phải thoát"
d0=$(ndec demo)
out=$(bash "$SH" team demo note --bug BUG-003 -- "xem lại màn đăng nhập" 2>&1); rc=$?
[ $rc = 0 ] && ok || no "note không có việc chạy → 0 (đang $rc): $out"
has "note: ghi lời dặn" "$out" "ĐÃ GHI LỜI DẶN O-1 cho demo.qa"
has "ORDERS: khối mới" "$(cat company/ORDERS.md)" "### O-1 [MỞ] demo.qa —"
has "ORDERS: nội dung" "$(cat company/ORDERS.md)" "[BUG-003] xem lại màn đăng nhập"
[ $(( $(ndec demo) - d0 )) = 1 ] && ok || no "note lời dặn ghi DECISIONS đúng một dòng"
out=$(bash "$SH" team demo note -- "lần hai" 2>&1); has "note: số lời dặn tăng" "$out" "O-2"

# ----- release: chưa FINAL_REPORT → cảnh báo nhưng vẫn chạy, ghi G4 trực tiếp
d0=$(ndec demo)
out=$(bash "$SH" team demo release -- "bản 1.0" 2>&1); rc=$?
[ $rc = 0 ] && ok || no "release → 0 (đang $rc): $out"
has "release: cảnh báo FINAL_REPORT" "$out" "(chưa có FINAL_REPORT — vòng QA chưa xong)"
has "release: mở demo.release" "$out" "ĐÃ MỞ: demo.release"
has "release: prompt" "$(jf demo.release prompt)" "/izi-team:team quick — đọc handoff/CHANGE-"
has "release: DECISIONS G4" "$(cat "$DEC")" "| anh | demo | phát hành (G4 trực tiếp) | qua Trụ sở: bản 1.0 |"
[ $(( $(ndec demo) - d0 )) = 1 ] && ok || no "release ghi DECISIONS đúng một dòng"
wait_for 10 not_alive demo.release || no "demo.release giả phải thoát"
touch apps/demo/qa/FINAL_REPORT.md
out=$(bash "$SH" team demo release 2>&1); hasnt "release có FINAL_REPORT thì không cảnh báo" "$out" "chưa có FINAL_REPORT"
[ "$(jf demo.release prompt)" = "/izi-team:team quick" ] && ok || no "release không ghi chú: prompt gọn"
wait_for 10 not_alive demo.release || no "demo.release giả phải thoát (2)"

# ----- feedback, test mức mặc định
out=$(bash "$SH" team demo feedback 2>&1); has "feedback: mở" "$out" "ĐÃ MỞ: demo.feedback"
[ "$(jf demo.feedback prompt)" = "/izi-team:team feedback" ] && ok || no "feedback: prompt sai: $(jf demo.feedback prompt)"
has "feedback: DECISIONS" "$(cat "$DEC")" "| anh | demo | feedback | qua Trụ sở |"
wait_for 10 not_alive demo.feedback || no "demo.feedback giả phải thoát"
out=$(bash "$SH" team demo test all 2>&1)
[ "$(jf demo.qa prompt)" = "/izi-team:team all no-release" ] && ok || no "test all: prompt sai: $(jf demo.qa prompt)"
wait_for 10 not_alive demo.qa || no "demo.qa giả phải thoát (2)"
out=$(bash "$SH" team demo test 2>&1)
[ "$(jf demo.qa prompt)" = "/izi-team:team no-release" ] && ok || no "test mặc định: prompt sai: $(jf demo.qa prompt)"
hasnt "không lộ bí mật" "$(cat "$DEC" company/ORDERS.md)" "abc123456789"

lib_done

#!/usr/bin/env bash
# Kiểm thử lệnh `company.sh mkt …` (cs-mkt.sh, CONTROL-SPEC §5.3) bằng workspace giả + `claude` giả của lib.sh.
# Chạy: bash plugins/izi-company/scripts/tests/mkt.test.sh
. "$(dirname "$0")/lib.sh"

mk_workspace >/dev/null
M=apps/demo/mkt
mkdir -p "$M/posts" "$M/videos/V-001" "$M/assets/mockups" "$M/community"
cat > "$M/POSTS.md" <<'EOF'
# POSTS

| ID | Kênh | Định dạng | Chủ đề | Giai đoạn | Tuần | Status | Đăng lúc | Link | UTM | needs_human |
|---|---|---|---|---|---|---|---|---|---|---|
| P-001 | fb-page | bài ảnh | nỗi đau | pre | C1 | approved | - | - | - | no |
| V-001 | tiktok | video ngắn | mẹo | pre | C1 | approved | - | - | - | yes (chạm giá) |
| P-002 | threads | bài chữ | hỏi ý | pre | C1 | review | - | - | - | no |
EOF
printf -- '---\nid: P-001\n---\n## Nội dung\nxin chào\n' > "$M/posts/P-001.md"
: > "$M/assets/mockups/A-001-card-1080x1350.png"
printf '# QUEUE\n\n## Trả lời giúp\nC-004 · Naver · chờ người\n' > "$M/community/QUEUE.md"
printf 'STATUS: WAITING\nGIAI ĐOẠN: launch (đổi 12-05)\nTUẦN: 2\n\n## Hàng đợi duyệt (review-all / needs_human)\n- V-001 needs_human: chạm giá\n## Việc người thật\n- đăng C-004\n\n## Nhật ký\n' > "$M/STATE.md"
ndec() { grep -c "$1" company/DECISIONS.md 2>/dev/null || true; }

# --- tham số sai: mã 1, không mở việc, không ghi DECISIONS ---
out=$(bash "$SH" mkt 2>&1); rc=$?; [ $rc = 1 ] && ok || no "mkt thiếu tham số trả 1 (đang $rc)"; has "mkt: cách dùng" "$out" "dùng: mkt <slug>"
out=$(bash "$SH" mkt nope approve P-001 2>&1); rc=$?; [ $rc = 1 ] && ok || no "app lạ trả 1 (đang $rc)"; has "app lạ" "$out" "không có app nope"
mkdir -p apps/nomkt; echo '| nomkt | IDEA-010 | build | - | apps/nomkt | - | - | 2026-12-05 |' >> company/PORTFOLIO.md
out=$(bash "$SH" mkt nomkt week 2>&1); rc=$?; [ $rc = 1 ] && ok || no "app chưa có mkt/ trả 1 (đang $rc)"; has "chưa có mkt/" "$out" "chưa có mkt/"
out=$(bash "$SH" mkt demo approve P-999 2>&1); rc=$?; [ $rc = 1 ] && ok || no "ID lạ trả 1 (đang $rc)"; has "ID lạ" "$out" "không có bài P-999"
out=$(bash "$SH" mkt demo approve p-1 2>&1); rc=$?; [ $rc = 1 ] && ok || no "ID sai mẫu trả 1 (đang $rc)"; has "ID sai mẫu" "$out" "ID sai"
out=$(bash "$SH" mkt demo reject P-001 2>&1); rc=$?; [ $rc = 1 ] && ok || no "reject thiếu lý do trả 1 (đang $rc)"; has "reject thiếu lý do" "$out" "thiếu lý do"
out=$(bash "$SH" mkt demo reject P-001 -- '   ' 2>&1); rc=$?; [ $rc = 1 ] && ok || no "reject lý do rỗng trả 1 (đang $rc)"
out=$(bash "$SH" mkt demo reject P-999 -- sai giá 2>&1); rc=$?; [ $rc = 1 ] && ok || no "reject ID lạ trả 1 (đang $rc)"
out=$(bash "$SH" mkt demo phase beta 2>&1); rc=$?; [ $rc = 1 ] && ok || no "phase sai trả 1 (đang $rc)"; has "phase sai" "$out" "giai đoạn sai"
out=$(bash "$SH" mkt demo market asia 2>&1); rc=$?; [ $rc = 1 ] && ok || no "market sai trả 1 (đang $rc)"
out=$(bash "$SH" mkt demo mode manual 2>&1); rc=$?; [ $rc = 1 ] && ok || no "mode sai trả 1 (đang $rc)"
out=$(bash "$SH" mkt demo focus -- 2>&1); rc=$?; [ $rc = 1 ] && ok || no "focus rỗng trả 1 (đang $rc)"
out=$(bash "$SH" mkt demo dance 2>&1); rc=$?; [ $rc = 1 ] && ok || no "op lạ trả 1 (đang $rc)"
[ -f "$JJ/demo.mkt.job" ] && no "tham số sai không được mở việc" || ok
[ "$(ndec 'mkt ')" = 0 ] && ok || no "tham số sai không ghi DECISIONS"

# --- approve khi không chạy → mở demo.mkt với prompt đúng, một dòng DECISIONS ---
out=$(bash "$SH" mkt demo approve P-001 V-001 P-001 2>&1); rc=$?
[ $rc = 0 ] && ok || no "approve trả 0 (đang $rc: $out)"
has "approve mở việc" "$out" "ĐÃ MỞ: demo.mkt"
[ "$(jf demo.mkt prompt)" = "/izi-marketing:mkt approve P-001 V-001" ] && ok || no "approve prompt (đang '$(jf demo.mkt prompt)')"
[ "$(jf demo.mkt dir)" = "$T/ws/apps/demo" ] && ok || no "approve chạy ở thư mục app (đang $(jf demo.mkt dir))"
[ "$(ndec 'mkt approve P-001 V-001')" = 1 ] && ok || no "approve ghi DECISIONS đúng một dòng"
grep -q '| anh | demo | mkt approve P-001 V-001 | qua Trụ sở |' company/DECISIONS.md && ok || no "dòng DECISIONS đúng mẫu"
wait_for 5 not_alive demo.mkt || no "việc giả phải thoát"
# ảnh A-xxx (file trong assets/) và bài cộng đồng C-xxx (QUEUE.md) cũng duyệt được
out=$(bash "$SH" mkt demo approve A-001 C-004 2>&1); rc=$?; [ $rc = 0 ] && ok || no "approve A-/C- trả 0 (đang $rc: $out)"
wait_for 5 not_alive demo.mkt
# reject: lý do vào prompt trong ngoặc kép (bỏ " và xuống dòng của lý do)
out=$(bash "$SH" mkt demo reject P-002 -- 'sai "giá"
gói Pro' 2>&1); rc=$?; [ $rc = 0 ] && ok || no "reject trả 0 (đang $rc: $out)"
[ "$(jf demo.mkt prompt)" = '/izi-marketing:mkt reject P-002 "sai giá gói Pro"' ] && ok || no "reject prompt (đang '$(jf demo.mkt prompt)')"
[ "$(ndec 'mkt reject P-002: sai giá gói Pro')" = 1 ] && ok || no "reject ghi DECISIONS kèm lý do"
wait_for 5 not_alive demo.mkt
# phase đi lùi: vẫn chạy, có cảnh báo; đi tới: không cảnh báo
out=$(bash "$SH" mkt demo phase pre 2>&1); rc=$?; [ $rc = 0 ] && ok || no "phase lùi vẫn chạy (đang $rc)"
has "phase lùi cảnh báo" "$out" "đổi lùi giai đoạn launch → pre"
[ "$(jf demo.mkt prompt)" = "/izi-marketing:mkt pre" ] && ok || no "phase prompt (đang '$(jf demo.mkt prompt)')"
wait_for 5 not_alive demo.mkt
out=$(bash "$SH" mkt demo phase live 2>&1); hasnt "phase tới không cảnh báo" "$out" "đổi lùi"
wait_for 5 not_alive demo.mkt
out=$(bash "$SH" mkt demo mode review-all 2>&1); [ "$(jf demo.mkt prompt)" = "/izi-marketing:mkt review-all" ] && ok || no "mode prompt"
wait_for 5 not_alive demo.mkt
out=$(bash "$SH" mkt demo focus -- 'Tết: "lì xì" app' 2>&1); [ "$(jf demo.mkt prompt)" = "/izi-marketing:mkt Tết: lì xì app" ] && ok || no "focus prompt (đang '$(jf demo.mkt prompt)')"
wait_for 5 not_alive demo.mkt
out=$(bash "$SH" mkt demo resume 2>&1); [ "$(jf demo.mkt prompt)" = "/izi-marketing:mkt" ] && ok || no "resume prompt (đang '$(jf demo.mkt prompt)')"
wait_for 5 not_alive demo.mkt
# công ty tạm dừng: vẫn chạy, có dòng nhắc
sed -i.bak 's/^STATUS:.*/STATUS: PAUSED/' company/STATE.md 2>/dev/null || printf 'STATUS: PAUSED\n' > company/STATE.md
grep -q '^STATUS: PAUSED' company/STATE.md || printf 'STATUS: PAUSED\n' > company/STATE.md
out=$(bash "$SH" mkt demo week 2>&1); has "PAUSED vẫn chạy" "$out" "ĐÃ MỞ: demo.mkt"; has "PAUSED có dòng nhắc" "$out" "công ty đang tạm dừng"
[ "$(jf demo.mkt prompt)" = "/izi-marketing:mkt week" ] && ok || no "week prompt"
wait_for 5 not_alive demo.mkt

# --- đang chạy → chèn lệnh vào phiên (.msgs), không mở thêm, DECISIONS một dòng (của msg) ---
FAKE_SLEEP=20 bash "$SH" run demo.mkt apps/demo "/izi-marketing:mkt" >/dev/null
wait_for 5 test -f "$JJ/demo.mkt.job"
pid1=$(jf demo.mkt pid)
d0=$(grep -c . company/DECISIONS.md)
out=$(bash "$SH" mkt demo approve V-001 2>&1); rc=$?
[ $rc = 0 ] && ok || no "approve khi đang chạy trả 0 (đang $rc: $out)"
has "approve khi chạy: chèn vào phiên" "$out" "ĐÃ GỬI VÀO PHIÊN ĐANG CHẠY: demo.mkt"
grep -q 'Anh (Trụ sở) ra lệnh: xử lý như /izi-marketing:mkt approve V-001' "$JJ/demo.mkt.msgs" && ok || no ".msgs có lệnh approve"
grep -q '"mode": *"inject"' "$JJ/demo.mkt.msgs" && ok || no ".msgs chế độ inject"
[ "$(jf demo.mkt pid)" = "$pid1" ] && ok || no "không mở việc mới khi đang chạy"
[ $(( $(grep -c . company/DECISIONS.md) - d0 )) = 1 ] && ok || no "chèn lệnh ghi DECISIONS đúng một dòng"
# mkttick đang chạy cũng nhận lệnh khi .mkt không chạy
bash "$SH" stop demo.mkt >/dev/null 2>&1; wait_for 5 not_alive demo.mkt
FAKE_SLEEP=20 bash "$SH" run demo.mkttick apps/demo "/izi-marketing:mkt tick" >/dev/null
out=$(bash "$SH" mkt demo market both 2>&1); has "lệnh vào phiên mkttick" "$out" "ĐÃ GỬI VÀO PHIÊN ĐANG CHẠY: demo.mkttick"
grep -q 'xử lý như /izi-marketing:mkt both' "$JJ/demo.mkttick.msgs" && ok || no ".msgs của mkttick có lệnh market"
# tick khi mkttick đang chạy → mã 3, không ghi DECISIONS
d0=$(grep -c . company/DECISIONS.md)
out=$(bash "$SH" mkt demo tick 2>&1); rc=$?; [ $rc = 3 ] && ok || no "tick đang chạy trả 3 (đang $rc: $out)"
has "tick đang chạy" "$out" "ĐANG CHẠY: demo.mkttick"
[ "$(grep -c . company/DECISIONS.md)" = "$d0" ] && ok || no "tick bị chặn không ghi DECISIONS"
bash "$SH" stop demo.mkttick >/dev/null 2>&1; wait_for 5 not_alive demo.mkttick
out=$(bash "$SH" mkt demo tick 2>&1); rc=$?; [ $rc = 0 ] && ok || no "tick trả 0 (đang $rc: $out)"
[ "$(jf demo.mkttick prompt)" = "/izi-marketing:mkt tick" ] && ok || no "tick prompt"
[ "$(ndec '| mkt tick |')" = 1 ] && ok || no "tick ghi DECISIONS"
wait_for 5 not_alive demo.mkttick

# --- usage của company.sh liệt kê mảng mkt ---
out=$(bash "$SH" khonglenhnao 2>&1); has "usage có mảng mkt" "$out" "mkt"
hasnt "không lộ bí mật" "$(cat company/DECISIONS.md "$JJ"/*.msgs 2>/dev/null)" "abc123456789"

lib_done

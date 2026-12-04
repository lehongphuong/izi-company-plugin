#!/usr/bin/env bash
# Phần dùng chung của các test shell (company.test.sh và test của từng mảng: ideas, dev, mkt, config, backup…).
# Dùng:   . "$(dirname "$0")/lib.sh"        → có T (thư mục tạm, tự dọn), HOME giả, `claude` giả, đã cd "$T/ws"
#         mk_workspace                      → init + CONFIG, file bí mật, lab/ (IDEAS, STATE), app demo (qa/, mkt/), PORTFOLIO
#         ok / no "tên" / has "tên" "$out" "chuỗi" / hasnt …  ·  jf <việc> <khoá> · wait_for <giây> <lệnh…> · not_alive <việc>
#         cuối file test: lib_done   (in PASS x/y, mã ≠ 0 khi có lỗi)
# Biến: HERE (thư mục scripts/), SH (company.sh nguồn), GUARD (secret-guard.sh), SEC (file bí mật của ws), JJ (company/.jobs)
# `claude` giả: `claude plugin …` ghi lệnh vào $FAKE_PLUGIN_LOG (`plugin list` in $FAKE_PLUGIN_LIST, FAKE_PLUGIN_FAIL=<lệnh con>
# làm lệnh đó lỗi); còn lại in đối số + cwd + IZI_COMPANY + có/không khoá + IZI_J/IZI_NAME/IZI_SID, ngủ $FAKE_SLEEP, thoát $FAKE_EXIT.
# Không bao giờ đụng plugin thật, launchd thật hay tab Chrome thật của máy chạy test.
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd); SH="$HERE/company.sh"; GUARD="$HERE/secret-guard.sh"
T=$(mktemp -d)
# dọn: Trụ sở giả và tiến trình chiếm cổng còn chạy nền (nếu test dừng giữa chừng); test thêm pid vào OCC để dọn theo
cleanup() {
  local p
  for p in $(cat "$T/ws/company/.jobs/hq.pid" 2>/dev/null) ${OCC:-}; do kill "$p" 2>/dev/null; done
  rm -rf "$T"
}
trap cleanup EXIT
PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); }
no() { FAIL=$((FAIL+1)); printf 'FAIL: %s\n' "$1"; }
has() { case "$2" in *"$3"*) ok ;; *) no "$1 — thiếu '$3' trong: $(printf '%s' "$2" | head -5)" ;; esac; }
hasnt() { case "$2" in *"$3"*) no "$1 — không được có '$3'" ;; *) ok ;; esac; }
lib_done() { printf 'PASS %d/%d\n' "$PASS" "$((PASS+FAIL))"; [ "$FAIL" = 0 ]; }

mkdir -p "$T/home" "$T/bin" "$T/ws"; export HOME="$T/home"
cat > "$T/bin/claude" <<'FAKE'
#!/bin/bash
if [ "$1" = plugin ]; then
  echo "$* cwd=$PWD" >> "${FAKE_PLUGIN_LOG:-/dev/null}"
  [ "$2" = list ] && printf '%s\n' "${FAKE_PLUGIN_LIST:-}"
  [ -n "${FAKE_PLUGIN_FAIL:-}" ] && [ "$2" = "$FAKE_PLUGIN_FAIL" ] && exit 1
  exit 0
fi
FAKE
printf 'echo "Permission allow rule (x): y"\necho "fake: $* cwd=$PWD co=$IZI_COMPANY key=${POST_FOR_ME_API_KEY:+set}"\necho "env: j=${IZI_J:-} n=${IZI_NAME:-} s=${IZI_SID:-}"\nsleep "${FAKE_SLEEP:-0}"\nexit "${FAKE_EXIT:-0}"\n' >> "$T/bin/claude"; chmod +x "$T/bin/claude"
export FAKE_PLUGIN_LOG="$T/claude-plugin.log"
export CLAUDE_BIN="$T/bin/claude"
# việc xong không tự gọi lượt trong các test khác (company.test.sh có test riêng ở mục "lượt do việc xong")
export IZI_JOB_TICK=0
# không bao giờ đóng tab Chrome thật của máy chạy test
export IZI_TABSWEEP_DRY=1
cd "$T/ws" || exit 1
SEC="$HOME/.izi-company/ws/secrets.env"
JJ=company/.jobs

# mk_workspace — dựng công ty giả trong thư mục hiện tại ($T/ws): `company.sh init` (in đầu ra của init), CONFIG tối thiểu
# (MAX_BUILDS 1, CHILD_FLAGS --flag-x, GIỜ_BÁO_CÁO 00), một khoá bí mật, lab/ NEED_HUMAN bước 5 với 2 thẻ (IDEA-007 validated,
# IDEA-008 killed), app demo (qa/STATE, BUGS 3 dòng, FEATURES 3 dòng, mkt/STATE, PRODUCT_FEEDBACK) và dòng PORTFOLIO.
mk_workspace() {
  bash "$SH" init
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
}

# jf <việc> <khoá> — một trường của company/.jobs/<việc>.job
jf() { grep -m1 "^$2=" "$JJ/$1.job" | cut -d= -f2-; }
# wait_for <giây> <lệnh…> — thử lại tới khi lệnh đúng (cho việc chạy nền)
wait_for() { local n=$(( $1 * 5 )); shift; while [ $n -gt 0 ]; do "$@" && return 0; sleep 0.2; n=$((n-1)); done; return 1; }
not_alive() { ! kill -0 "$(jf "$1" pid)" 2>/dev/null; }

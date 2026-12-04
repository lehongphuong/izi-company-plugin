#!/usr/bin/env bash
# Chạy mọi bộ test của izi-company: tests/*.test.sh (bash) và tests/*.test.py (python3 -I), in kết quả từng bộ và tổng.
# Mã thoát ≠ 0 khi có bộ lỗi. Chạy: bash plugins/izi-company/scripts/tests/run-all.sh   (thêm -v để in toàn bộ đầu ra)
# Bộ nào lỗi thì in 40 dòng cuối của nó. Tương thích bash 3.2 (macOS).
DIR=$(cd "$(dirname "$0")" && pwd)
VERBOSE=0; [ "${1:-}" = "-v" ] && VERBOSE=1
OUT=$(mktemp -d); trap 'rm -rf "$OUT"' EXIT
pass=0; fail=0; failed=""
for t in "$DIR"/*.test.sh "$DIR"/*.test.py; do
  [ -f "$t" ] || continue
  n=$(basename "$t"); log="$OUT/$n.log"; s=$(date +%s)
  case "$n" in
    *.sh) bash "$t" > "$log" 2>&1 ;;
    *.py) python3 -I "$t" > "$log" 2>&1 ;;
  esac
  rc=$?; el=$(( $(date +%s) - s ))
  # dòng tóm tắt: `PASS x/y` (shell) hoặc `Ran N tests` + OK/FAILED (unittest)
  sum=$(grep -E '^PASS [0-9]+/[0-9]+' "$log" | tail -1)
  [ -n "$sum" ] || sum=$(printf '%s %s' "$(grep -E '^Ran [0-9]+ tests?' "$log" | tail -1)" "$(grep -E '^(OK|FAILED)' "$log" | tail -1)")
  if [ "$rc" = 0 ]; then
    pass=$((pass+1)); printf '✓ %-24s %s (%ss)\n' "$n" "$sum" "$el"
  else
    fail=$((fail+1)); failed="$failed $n"; printf '✗ %-24s mã %s · %s (%ss)\n' "$n" "$rc" "$sum" "$el"
    [ "$VERBOSE" = 1 ] || tail -40 "$log" | sed 's/^/    /'
  fi
  [ "$VERBOSE" = 1 ] && sed 's/^/    /' "$log"
done
printf '\nTỔNG: %d bộ qua · %d bộ lỗi%s\n' "$pass" "$fail" "${failed:+ (${failed# })}"
[ "$fail" = 0 ]

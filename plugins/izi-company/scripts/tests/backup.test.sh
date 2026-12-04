#!/usr/bin/env bash
# Kiểm thử mảng Sao lưu (cs-backup.sh, CONTROL-SPEC §7.2–7.3) với `gh` giả và remote là repo bare cục bộ.
# Không bao giờ gọi gh thật, không đẩy lên GitHub. Chạy: bash plugins/izi-company/scripts/tests/backup.test.sh
. "$(dirname "$0")/lib.sh"
mk_workspace >/dev/null

# ---------- gh giả: trạng thái repo trong $FAKE_GH_DIR/<owner>_<tên> (PRIVATE|PUBLIC), mọi lệnh ghi vào $FAKE_GH_LOG
export FAKE_GH_DIR="$T/gh" FAKE_GH_LOG="$T/gh.log"; mkdir -p "$FAKE_GH_DIR"
cat > "$T/bin/gh" <<'FAKE'
#!/bin/bash
echo "$*" >> "$FAKE_GH_LOG"
f="$FAKE_GH_DIR/$(printf '%s' "${3:-}" | tr / _)"
case "$1 ${2:-}" in
  "auth status") exit "${FAKE_GH_AUTH:-0}" ;;
  "api user") echo "${FAKE_GH_USER:-ghuser}" ;;
  "repo view") [ -f "$f" ] || { echo "GraphQL: Could not resolve to a Repository" >&2; exit 1; }; cat "$f" ;;
  "repo create") case " $* " in *" --private "*) echo PRIVATE > "$f" ;; *) echo PUBLIC > "$f" ;; esac ;;
  *) exit 1 ;;
esac
FAKE
chmod +x "$T/bin/gh"
export IZI_GH="$T/bin/gh"
REMOTE="$T/remote.git"; git init -q --bare "$REMOTE"
export IZI_BACKUP_REMOTE="$REMOTE"
printf 'GITHUB_OWNER: me\nBACKUP: tắt        (bật | tắt — company.sh backup init)\n' >> company/CONFIG.md
cs() { bash "$SH" "$@" 2>&1; }
tree() { git --git-dir="$REMOTE" ls-tree -r --name-only main 2>/dev/null; }

# ---------- dữ liệu workspace: trong phạm vi / ngoài phạm vi
printf '/apps/\ncompany/runs/\n' > .gitignore            # .gitignore của workspace không được làm mất file sao lưu
mkdir -p company/runs/2026-12-05 company/bin lab/scout/evidence lab/scout/.agents lab/scout/ideas \
  apps/demo/src apps/demo/handoff apps/demo/qa/bugs apps/demo/qa/release/App.xcarchive apps/demo/qa/evidence \
  apps/demo/mkt/videos/V-001 apps/demo/mkt/evidence apps/demo/mkt/runs apps/demo/mkt/posts
(cd apps/demo && git init -q)                            # app là repo git riêng (lồng trong worktree sao lưu)
echo '# app' > apps/demo/CLAUDE.md
echo 'code' > apps/demo/src/main.js
echo 'ops' > apps/demo/handoff/OPS.md
echo 'b1' > apps/demo/qa/bugs/BUG-001.md
echo 'notes' > apps/demo/qa/release/NOTES.md
echo 'ipa' > apps/demo/qa/release/app.ipa
echo 'x' > apps/demo/qa/release/App.xcarchive/Info.plist
echo 'png' > apps/demo/qa/evidence/shot.png
echo 'post' > apps/demo/mkt/posts/P-001.md
echo 'mp4' > apps/demo/mkt/videos/V-001/v.mp4
echo 'cover' > apps/demo/mkt/videos/V-001/cover.png
echo 'ev' > apps/demo/mkt/evidence/e.png
echo 'run' > apps/demo/mkt/runs/r.log
dd if=/dev/zero of=apps/demo/mkt/big.png bs=1048576 count=6 2>/dev/null
echo 'small' > company/runs/2026-12-05/tick-0900.log
dd if=/dev/zero of=company/runs/2026-12-05/huge.log bs=1048576 count=2 2>/dev/null
echo 'bin' > company/bin/tool.sh
echo 'sig' > lab/scout/SIGNALS.md
echo 'card' > lab/scout/ideas/IDEA-007.md
echo 'ev' > lab/scout/evidence/e.png
echo 'a' > lab/scout/.agents/a1
echo 'khoá lộ: abc123456789 ở đây' > apps/demo/handoff/LEAK.md          # giá trị của file bí mật
printf 'GITHUB_TOKEN=ghp_%s\n' "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghij" > company/NOTE.md   # mẫu khoá
echo 'GITHUB_TOKEN: (trong file bí mật)' > company/OK-NOTE.md            # chỉ tên biến → giữ

# ---------- tắt / chưa đăng nhập / repo public
out=$(cs backup run); rc=$?
[ "$rc" = 0 ] && ok || no "run khi tắt mã $rc"; has "run khi tắt" "$out" "SAO LƯU ĐANG TẮT"
out=$(cs backup status); has "status khi tắt" "$out" "tắt"
out=$(FAKE_GH_AUTH=1 cs backup init); rc=$?
[ "$rc" = 1 ] && ok || no "init chưa đăng nhập mã $rc"; has "init chưa đăng nhập" "$out" "chưa đăng nhập gh — chạy gh auth login"
echo PUBLIC > "$FAKE_GH_DIR/me_pub"
out=$(cs backup init me/pub); rc=$?
[ "$rc" = 2 ] && ok || no "repo public phải mã 2, được $rc: $out"; has "repo public" "$out" "không private"
grep -q '^BACKUP: tắt' company/CONFIG.md && ok || no "repo public không được bật BACKUP"
[ -d company/.backup.git ] && no "repo public không được tạo .backup.git" || ok
out=$(cs backup init 'bad repo'); rc=$?
[ "$rc" = 1 ] && ok || no "tên repo sai mã $rc"

# ---------- init: repo mặc định, tạo private, cấu hình, lần sao lưu đầu
out=$(cs backup init); rc=$?
[ "$rc" = 0 ] && ok || no "init mã $rc: $out"
has "init tạo repo" "$out" "ĐÃ TẠO REPO PRIVATE: me/izi-ws-data"
has "init sao lưu lần đầu" "$out" "ĐÃ SAO LƯU:"
has "init đẩy" "$out" "đã đẩy"
grep -q 'repo create me/izi-ws-data --private' "$FAKE_GH_LOG" && ok || no "gh repo create --private"
grep -q '^BACKUP: bật        (bật | tắt — company.sh backup init)$' company/CONFIG.md && ok || no "CONFIG BACKUP giữ chú thích: $(grep '^BACKUP:' company/CONFIG.md)"
grep -q '^BACKUP_REPO: me/izi-ws-data$' company/CONFIG.md && ok || no "CONFIG BACKUP_REPO thêm cuối"
[ "$(grep -c '^BACKUP:' company/CONFIG.md)" = 1 ] && ok || no "BACKUP chỉ một dòng"
[ "$(git --git-dir=company/.backup.git config core.worktree)" = "$PWD" ] || [ "$(cd "$(git --git-dir=company/.backup.git config core.worktree)" && pwd -P)" = "$(pwd -P)" ] && ok || no "core.worktree = gốc workspace"
[ "$(git --git-dir=company/.backup.git config user.name)" = "izi-company backup" ] && ok || no "user.name"
[ "$(git --git-dir=company/.backup.git symbolic-ref HEAD)" = refs/heads/main ] && ok || no "nhánh main"
[ "$(grep -c 'bật sao lưu → me/izi-ws-data' company/DECISIONS.md)" = 1 ] && ok || no "DECISIONS một dòng"
hasnt "không in giá trị bí mật" "$out" "abc123456789"
hasnt "không in token" "$out" "ghp_ABCDEF"
has "bỏ file có bí mật" "$out" "BỎ (có bí mật): apps/demo/handoff/LEAK.md"
has "bỏ file có mẫu khoá" "$out" "BỎ (có bí mật): company/NOTE.md"
has "bỏ file > 5 MB" "$out" "BỎ (> 5 MB): apps/demo/mkt/big.png"
has "bỏ log > 1 MB" "$out" "BỎ (log > 1 MB): company/runs/2026-12-05/huge.log"

t=$(tree)
for f in company/CONFIG.md company/DECISIONS.md company/OK-NOTE.md company/runs/2026-12-05/tick-0900.log lab/scout/SIGNALS.md \
  lab/scout/ideas/IDEA-007.md lab/scout/IDEAS.md apps/demo/CLAUDE.md apps/demo/handoff/OPS.md apps/demo/qa/BUGS.md \
  apps/demo/qa/bugs/BUG-001.md apps/demo/qa/release/NOTES.md apps/demo/mkt/STATE.md apps/demo/mkt/posts/P-001.md \
  apps/demo/mkt/videos/V-001/cover.png; do
  case "$t" in *"$f"*) ok ;; *) no "phải sao lưu $f" ;; esac
done
for f in company/.jobs company/bin company/.backup.git company/runs/2026-12-05/huge.log company/NOTE.md lab/scout/evidence \
  lab/scout/.agents apps/demo/src apps/demo/handoff/LEAK.md apps/demo/qa/release/app.ipa App.xcarchive apps/demo/qa/evidence \
  apps/demo/mkt/videos/V-001/v.mp4 apps/demo/mkt/evidence apps/demo/mkt/runs apps/demo/mkt/big.png .gitignore; do
  case "$t" in *"$f"*) no "không được sao lưu $f" ;; *) ok ;; esac
done
# không giá trị bí mật nào trong nội dung đã đẩy
if git --git-dir="$REMOTE" grep -q -e abc123456789 -e ghp_ABCDEF main -- 2>/dev/null; then no "remote chứa bí mật"; else ok; fi

# .backup-last
grep -q '^rc=0$' "$JJ/.backup-last" && grep -q '^pushed=yes$' "$JJ/.backup-last" && grep -qE '^commit=[0-9a-f]{7}$' "$JJ/.backup-last" && ok || no ".backup-last: $(cat "$JJ/.backup-last")"
n=$(grep '^files=' "$JJ/.backup-last" | cut -d= -f2); [ "${n:-0}" -ge 15 ] && ok || no "files=$n"
[ ! -d "$JJ/.backup.lock" ] && ok || no "khoá phải được gỡ"
out=$(cs backup status); has "status bật" "$out" "bật · me/izi-ws-data · lần cuối"; has "status đẩy" "$out" "đẩy: có"

# ---------- lần hai không đổi
out=$(cs backup run); rc=$?
[ "$rc" = 0 ] && ok || no "run lần hai mã $rc"; has "lần hai" "$out" "KHÔNG CÓ GÌ MỚI"
c1=$(git --git-dir="$REMOTE" rev-list --count main)

# ---------- đổi + xoá file → một commit, remote phản ánh việc xoá
echo 'sig2' >> lab/scout/SIGNALS.md; rm apps/demo/qa/release/NOTES.md
out=$(cs backup run); rc=$?
[ "$rc" = 0 ] && ok || no "run sau khi đổi mã $rc: $out"
has "commit 2 file" "$out" "ĐÃ SAO LƯU: 2 file"
[ "$(git --git-dir="$REMOTE" rev-list --count main)" = $((c1+1)) ] && ok || no "remote thêm đúng 1 commit"
case "$(tree)" in *NOTES.md*) no "file đã xoá phải mất khỏi bản sao lưu" ;; *) ok ;; esac
git --git-dir="$REMOTE" log -1 --format=%s main | grep -qE '^sao lưu [0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2} \(2 file\)$' && ok || no "thông điệp commit"
# file có bí mật được sửa sạch → lần sau mới vào
echo 'đã sạch' > apps/demo/handoff/LEAK.md
out=$(cs backup run); has "file sạch được sao lưu" "$(tree)" "apps/demo/handoff/LEAK.md"
# file đã sao lưu mà sau đó có bí mật → bị gỡ khỏi bản sao lưu
echo 'lộ lại abc123456789' >> apps/demo/handoff/OPS.md
out=$(cs backup run); has "gỡ file vừa có bí mật" "$out" "BỎ (có bí mật): apps/demo/handoff/OPS.md"
case "$(tree)" in *handoff/OPS.md*) no "OPS.md có bí mật phải bị gỡ" ;; *) ok ;; esac
echo 'ops' > apps/demo/handoff/OPS.md

# ---------- push lỗi → giữ commit, lần sau đẩy lại
git --git-dir=company/.backup.git remote set-url origin "$T/khong-co.git"
echo 'x' >> lab/scout/SIGNALS.md
out=$(cs backup run); rc=$?
[ "$rc" = 1 ] && ok || no "push lỗi phải mã 1, được $rc"
has "push lỗi" "$out" "CHƯA ĐẨY"
grep -q '^pushed=no$' "$JJ/.backup-last" && ok || no "pushed=no"
git --git-dir=company/.backup.git remote set-url origin "$REMOTE"
out=$(cs backup run); rc=$?
[ "$rc" = 0 ] && ok || no "đẩy lại mã $rc: $out"
has "đẩy commit treo" "$out" "đã đẩy"
[ "$(git --git-dir=company/.backup.git rev-parse main)" = "$(git --git-dir="$REMOTE" rev-parse main)" ] && ok || no "remote bằng local sau khi đẩy lại"

# ---------- khoá
mkdir "$JJ/.backup.lock"; date +%s > "$JJ/.backup.lock/at"
out=$(cs backup run); rc=$?
[ "$rc" = 3 ] && ok || no "đang khoá phải mã 3, được $rc"; has "đang khoá" "$out" "ĐANG SAO LƯU"
rm -rf "$JJ/.backup.lock"

# ---------- chạy nền (Trụ sở): trả ngay, kết quả vào .backup-last
echo 'bg' >> lab/scout/SIGNALS.md; before=$(grep '^ts=' "$JJ/.backup-last")
sed -i.bak 's/^ts=.*/ts=1/' "$JJ/.backup-last"; rm -f "$JJ/.backup-last.bak"
out=$(cs backup run --bg); rc=$?
[ "$rc" = 0 ] && ok || no "run --bg mã $rc"; has "run --bg" "$out" "ĐANG SAO LƯU NỀN"
bg_done() { [ "$(grep '^ts=' "$JJ/.backup-last")" != "ts=1" ] && [ ! -d "$JJ/.backup.lock" ]; }
wait_for 20 bg_done && ok || no "sao lưu nền không xong"

# ---------- ontick_backup theo giờ (qua company.sh tick: móc chạy cuối lượt)
setts() { printf 'ts=%s\nrc=0\nfiles=1\ncommit=abcdef1\npushed=yes\n' "$1" > "$JJ/.backup-last"; }
sed -i.bak 's/^GIỜ_BÁO_CÁO:.*/GIỜ_BÁO_CÁO: 07/' company/CONFIG.md; rm -f company/CONFIG.md.bak
setts $(( $(date +%s) - 21*3600 ))
IZI_BACKUP_HOUR=06 bash "$SH" tick >/dev/null 2>&1
[ "$(grep '^commit=' "$JJ/.backup-last")" = "commit=abcdef1" ] && ok || no "trước GIỜ_BÁO_CÁO không sao lưu"
setts $(( $(date +%s) - 3*3600 ))
out=$(IZI_BACKUP_HOUR=09 bash "$SH" tick 2>&1)
[ "$(grep '^commit=' "$JJ/.backup-last")" = "commit=abcdef1" ] && ok || no "lần cuối < 20 giờ không sao lưu"
setts $(( $(date +%s) - 21*3600 ))
out=$(IZI_BACKUP_HOUR=09 bash "$SH" tick 2>&1)
has "tick sao lưu hằng ngày" "$out" "sao lưu hằng ngày"
[ "$(grep '^commit=' "$JJ/.backup-last")" != "commit=abcdef1" ] && ok || no "quá 20 giờ + sau GIỜ_BÁO_CÁO phải sao lưu: $out"
# tắt → móc không làm gì
sed -i.bak 's/^BACKUP: bật/BACKUP: tắt/' company/CONFIG.md; rm -f company/CONFIG.md.bak
setts $(( $(date +%s) - 30*3600 ))
IZI_BACKUP_HOUR=09 bash "$SH" tick >/dev/null 2>&1
[ "$(grep '^commit=' "$JJ/.backup-last")" = "commit=abcdef1" ] && ok || no "BACKUP tắt thì móc không chạy"

# ---------- init lại repo đã có (private) → không tạo lại, vẫn bật
sed -i.bak 's/^BACKUP: tắt/BACKUP: bật/' company/CONFIG.md; rm -f company/CONFIG.md.bak
: > "$FAKE_GH_LOG"
out=$(cs backup init me/izi-ws-data); rc=$?
[ "$rc" = 0 ] && ok || no "init lại mã $rc: $out"
grep -q 'repo create' "$FAKE_GH_LOG" && no "init lại không được tạo repo" || ok
[ "$(grep -c '^BACKUP_REPO:' company/CONFIG.md)" = 1 ] && ok || no "BACKUP_REPO vẫn một dòng"

# ---------- lệnh lạ của mảng
out=$(cs backup xyz); rc=$?
[ "$rc" = 1 ] && ok || no "backup xyz mã $rc"; has "usage" "$out" "backup init"
lib_done

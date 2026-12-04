# cs-backup.sh — mảng Sao lưu của Trụ sở điều khiển (docs/hq/CONTROL-SPEC.md §7.2). company.sh nạp file này (`. cs-*.sh`):
# chỉ định nghĩa hàm, không chạy gì khi nạp. Tương thích bash 3.2. Dùng hàm lõi: cfg, decision, state_log, secrets_path,
# write_atomic, append_line, ago; biến ROOT, C, J, NOW, SELF.
#
#   company.sh backup init [owner/tên] [--bg]   tạo repo GitHub PRIVATE (nếu chưa có), git riêng company/.backup.git
#                                               (worktree = gốc workspace), ghi CONFIG BACKUP/BACKUP_REPO rồi sao lưu lần đầu
#   company.sh backup run [--bg]                sao lưu một lần (--bg: chạy nền, kết quả ở .backup-last / Trụ sở)
#   company.sh backup status                    bật · repo · lần cuối · số file · commit · đã đẩy chưa
#   ontick_backup                               cuối mỗi tick: BACKUP bật, lần cuối > 20 giờ, đã tới GIỜ_BÁO_CÁO → backup run
#
# Test: IZI_GH thay lệnh gh (mặc định gh); IZI_BACKUP_REMOTE thay địa chỉ remote (vd repo bare cục bộ);
#       IZI_BACKUP_HOUR thay giờ hiện tại cho ontick_backup. Không bao giờ in giá trị bí mật.

bk_gh() { "${IZI_GH:-gh}" "$@"; }
bk_dir() { printf '%s' "$C/.backup.git"; }
# bk_git … — git của bản sao lưu: GIT_DIR riêng, worktree = gốc workspace, không hook, không ký
bk_git() {
  git --git-dir="$(bk_dir)" --work-tree="$ROOT" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c core.quotepath=off "$@"
}
bk_hour() { local h="${IZI_BACKUP_HOUR:-$(date +%H)}"; h="${h#0}"; printf '%s' "${h:-0}"; }
bk_repo_ok() { printf '%s' "$1" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9-]{0,38}/[A-Za-z0-9._-]{1,100}$'; }

# bk_cfg_set KHOÁ GIÁ_TRỊ — sửa dòng `KHOÁ:` đầu tiên của CONFIG.md (giữ chú thích `  (…)` cuối dòng) hoặc thêm cuối file
bk_cfg_set() {
  local f="$C/CONFIG.md"
  if grep -q "^$1:" "$f" 2>/dev/null; then
    K="$1" V="$2" awk 'BEGIN { k = ENVIRON["K"]; v = ENVIRON["V"] }
      !d && index($0, k ":") == 1 {
        rest = substr($0, length(k) + 2); c = ""
        t = rest; sub(/^[ \t]+/, "", t)
        if (substr(t, 1, 1) != "(" && match(rest, /[ \t]+\(.*$/)) c = substr(rest, RSTART)
        print k ": " v c; d = 1; next }
      { print }' "$f" | write_atomic "$f"
  else
    append_line "$f" "$1: $2"
  fi
}

# bk_default_repo — <GITHUB_OWNER>/izi-<tên thư mục workspace>-data (không có GITHUB_OWNER thì hỏi gh tài khoản đang đăng nhập)
bk_default_repo() {
  local owner ws
  owner=$(cfg GITHUB_OWNER "")
  [ -n "$owner" ] || owner=$(bk_gh api user --jq .login 2>/dev/null | head -1)
  [ -n "$owner" ] || return 1
  ws=$(basename "$ROOT" | tr 'A-Z' 'a-z' | tr -c 'a-z0-9\n' '-' | sed 's/^-*//; s/-*$//')
  printf '%s/izi-%s-data' "$owner" "${ws:-workspace}"
}

bk_visibility() { bk_gh repo view "$1" --json visibility --jq .visibility 2>/dev/null | head -1 | tr 'a-z' 'A-Z'; }

bk_init() {
  local repo="" bg="" a vis url ghp
  for a in "$@"; do case "$a" in --bg) bg=1 ;; *) [ -z "$repo" ] && repo="$a" ;; esac; done
  command -v git >/dev/null 2>&1 || { echo "thiếu git"; return 1; }
  bk_gh auth status >/dev/null 2>&1 || { echo "chưa đăng nhập gh — chạy gh auth login"; return 1; }
  [ -n "$repo" ] || repo=$(bk_default_repo) || { echo "không biết chủ repo — thêm GITHUB_OWNER vào company/CONFIG.md hoặc ghi: backup init <owner>/<tên>"; return 1; }
  bk_repo_ok "$repo" || { echo "tên repo sai: $repo (cần owner/tên)"; return 1; }
  vis=$(bk_visibility "$repo")
  if [ -z "$vis" ]; then
    bk_gh repo create "$repo" --private --description "Sao lưu dữ liệu izi-company (tự động)" >/dev/null 2>&1 ||
      { echo "không tạo được repo $repo trên GitHub (gh repo create lỗi)"; return 1; }
    echo "ĐÃ TẠO REPO PRIVATE: $repo"
    vis=$(bk_visibility "$repo")
  fi
  if [ "$vis" != PRIVATE ]; then
    echo "TỪ CHỐI: repo $repo không private (${vis:-không đọc được}) — sao lưu chỉ đẩy lên repo private"; return 2
  fi
  if [ ! -d "$(bk_dir)" ]; then
    git init -q --bare "$(bk_dir)" || { echo "không tạo được $(bk_dir)"; return 1; }
  fi
  url="${IZI_BACKUP_REMOTE:-https://github.com/$repo.git}"
  git --git-dir="$(bk_dir)" config core.bare false
  git --git-dir="$(bk_dir)" config core.worktree "$ROOT"
  git --git-dir="$(bk_dir)" config user.name "izi-company backup"
  git --git-dir="$(bk_dir)" config user.email "backup@izi-company.invalid"
  git --git-dir="$(bk_dir)" symbolic-ref HEAD refs/heads/main
  if git --git-dir="$(bk_dir)" remote get-url origin >/dev/null 2>&1; then
    git --git-dir="$(bk_dir)" remote set-url origin "$url"
  else
    git --git-dir="$(bk_dir)" remote add origin "$url"
  fi
  # đẩy qua https bằng tài khoản gh đang đăng nhập (chỉ trong git riêng này, không đụng cấu hình git chung)
  case "$url" in https://github.com/*)
    ghp=$(command -v "${IZI_GH:-gh}" 2>/dev/null)
    if [ -n "$ghp" ]; then
      git --git-dir="$(bk_dir)" config --unset-all credential.https://github.com.helper 2>/dev/null
      git --git-dir="$(bk_dir)" config --add credential.https://github.com.helper ""
      git --git-dir="$(bk_dir)" config --add credential.https://github.com.helper "!'$ghp' auth git-credential"
    fi ;;
  esac
  bk_cfg_set BACKUP "bật"
  bk_cfg_set BACKUP_REPO "$repo"
  decision anh - "bật sao lưu → $repo (private)" "qua Trụ sở"
  state_log "anh bật sao lưu → $repo"
  echo "ĐÃ BẬT SAO LƯU: $repo · git riêng ${C#$ROOT/}/.backup.git"
  bk_run ${bg:+--bg}
}

# bk_stage — chọn file trong phạm vi, bỏ file > 5 MB / log > 1 MB / có bí mật, đưa vào index của git sao lưu.
# In các dòng `BỎ (…): <file>`; không bao giờ in giá trị bí mật.
bk_stage() {
  BK_ROOT="$ROOT" BK_GIT="$(bk_dir)" BK_SEC="$(secrets_path)" python3 -I - <<'PY'
import os, re, shlex, subprocess, sys
root, gdir, secf = os.environ["BK_ROOT"], os.environ["BK_GIT"], os.environ["BK_SEC"]
MAX, LOG_MAX = 5 * 1024 * 1024, 1024 * 1024
MEDIA = (".mp4", ".mov", ".webm")
BUILD = (".ipa", ".aab", ".apk")
def git(*a, inp=None):
    return subprocess.run(["git", "--git-dir=" + gdir, "--work-tree=" + root, "-c", "core.quotepath=off"] + list(a),
                          input=inp, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, cwd=root)
skipped = []
def walk(rel, skip_dir=None, skip_file=None):
    """Mọi file thường dưới rel (không theo symlink, không vào .git, bỏ .DS_Store)."""
    base = os.path.join(root, rel)
    if not os.path.isdir(base) or os.path.islink(base):
        return
    for dp, dns, fns in os.walk(base):
        r = os.path.relpath(dp, root)
        dns[:] = sorted(d for d in dns if d != ".git" and not os.path.islink(os.path.join(dp, d))
                        and not (skip_dir and skip_dir(r + "/" + d, d)))
        for f in sorted(fns):
            p = os.path.join(dp, f)
            rp = r + "/" + f
            if f == ".DS_Store" or os.path.islink(p) or not os.path.isfile(p) or (skip_file and skip_file(rp, f)):
                continue
            yield rp, p
def one(rel):
    p = os.path.join(root, rel)
    if os.path.isfile(p) and not os.path.islink(p):
        yield rel, p
want = []
def take(it, log_limit=False):
    for rp, p in it:
        try:
            sz = os.path.getsize(p)
        except OSError:
            continue
        if sz > MAX:
            skipped.append(("> 5 MB", rp)); continue
        if log_limit and rp.startswith("company/runs/") and rp.endswith(".log") and sz > LOG_MAX:
            skipped.append(("log > 1 MB", rp)); continue
        want.append(rp)
# company/ (trừ .jobs/, .backup.git/, bin/; log trong runs/ > 1 MB)
take(walk("company", skip_dir=lambda r, d: r in ("company/.jobs", "company/.backup.git", "company/bin")), log_limit=True)
# lab*/scout/ (trừ evidence/ và thư mục ẩn của lượt chạy: .agents, .pm-sessions…)
for lab in sorted(os.listdir(root)):
    if lab.startswith("lab") and os.path.isdir(os.path.join(root, lab)) and not os.path.islink(os.path.join(root, lab)):
        take(walk(lab + "/scout", skip_dir=lambda r, d: d == "evidence" or d.startswith(".")))
apps = os.path.join(root, "apps")
for slug in sorted(os.listdir(apps)) if os.path.isdir(apps) and not os.path.islink(apps) else []:
    a = "apps/" + slug
    if slug.startswith(".") or not os.path.isdir(os.path.join(root, a)) or os.path.islink(os.path.join(root, a)):
        continue
    take(one(a + "/CLAUDE.md"))
    take(walk(a + "/handoff"))
    qa = os.path.join(root, a, "qa")
    if os.path.isdir(qa) and not os.path.islink(qa):
        take((a + "/qa/" + f, os.path.join(qa, f)) for f in sorted(os.listdir(qa))
             if f.endswith(".md") and os.path.isfile(os.path.join(qa, f)) and not os.path.islink(os.path.join(qa, f)))
    for sub in ("bugs", "features", "release"):
        take(walk(a + "/qa/" + sub, skip_dir=lambda r, d: d.lower().endswith(".xcarchive"),
                  skip_file=lambda r, f: f.lower().endswith(BUILD)))
    take(walk(a + "/mkt", skip_dir=lambda r, d: d in ("evidence", "runs"),
              skip_file=lambda r, f: f.lower().endswith(MEDIA) and "/mkt/videos/" in r))
want_set = set(want)
have = set(x for x in git("ls-files", "-z").stdout.decode("utf-8", "surrogateescape").split("\0") if x)
git("update-index", "-q", "--refresh")
changed = set(x for x in git("diff-files", "--name-only", "-z").stdout.decode("utf-8", "surrogateescape").split("\0") if x)
cand = [p for p in want if p not in have or p in changed]
# chặn bí mật: mọi giá trị ≥ 8 ký tự của file bí mật + mẫu khoá phổ biến (như secret-guard / Masker)
vals = set()
try:
    with open(secf, encoding="utf-8", errors="replace") as f:
        for ln in f:
            m = re.match(r"^\s*(?:export\s+)?[A-Za-z_][A-Za-z0-9_]*\s*=(.*)$", ln.rstrip("\n"))
            if not m:
                continue
            v = m.group(1).strip()
            if v[:1] in "\"'":
                try:
                    parts = shlex.split(v)
                    if len(parts) == 1:
                        v = parts[0]
                except ValueError:
                    v = v[1:-1] if len(v) >= 2 and v[0] == v[-1] else v
            if len(v) >= 8:
                vals.add(v.encode("utf-8"))
except OSError:
    pass
rx_vals = re.compile(b"|".join(re.escape(v) for v in sorted(vals, key=len, reverse=True))) if vals else None
rx_pat = re.compile(rb"\b[A-Z][A-Z0-9_]*(PASSWORD|PASSWD|SECRET|SECRET_KEY|TOKEN|API_KEY|PRIVATE_KEY|WEBHOOK_URL)\s*[=:]\s*['\"]?(?!\$|<|\(|\.\.\.|\xe2\x80\xa6|\xe2\x80\xa2)[^\s'\"|`]{8,}"
                    rb"|\b(ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{30,}|\bgithub_pat_[A-Za-z0-9_]{30,}|\bsk-ant-[A-Za-z0-9_-]{20,}"
                    rb"|\bAKIA[0-9A-Z]{16}\b|\bxox[abpr]-[A-Za-z0-9-]{10,}|-----BEGIN [A-Z ]*PRIVATE KEY-----")
drop = set()
for rp in cand:
    try:
        with open(os.path.join(root, rp), "rb") as f:
            data = f.read()
    except OSError:
        continue
    if (rx_vals is not None and rx_vals.search(data)) or rx_pat.search(data):
        drop.add(rp)
add = [p for p in cand if p not in drop]
rm = sorted((have - want_set) | (drop & have))
if add:
    git("update-index", "--add", "-z", "--stdin", inp="\0".join(add).encode("utf-8", "surrogateescape") + b"\0")
if rm:
    git("update-index", "--force-remove", "-z", "--stdin", inp="\0".join(rm).encode("utf-8", "surrogateescape") + b"\0")
for rp in sorted(drop):
    print("BỎ (có bí mật): " + rp)
for why, rp in skipped[:40]:
    print("BỎ (%s): %s" % (why, rp))
if len(skipped) > 40:
    print("… và %d file lớn khác" % (len(skipped) - 40))
PY
}

# bk_last RC FILES COMMIT PUSHED — ghi $J/.backup-last
bk_last() {
  printf 'ts=%s\nrc=%s\nfiles=%s\ncommit=%s\npushed=%s\n' "$(date +%s)" "$1" "$2" "$3" "$4" | write_atomic "$J/.backup-last"
}

bk_run_locked() {
  local n head commit out pushed rc
  [ -d "$(bk_dir)" ] || { echo "chưa có ${C#$ROOT/}/.backup.git — chạy backup init"; bk_last 1 0 "" no; return 1; }
  bk_stage || { echo "LỖI: không chọn được file để sao lưu"; bk_last 1 0 "" no; return 1; }
  if head=$(bk_git rev-parse -q --verify HEAD 2>/dev/null); then
    n=$(bk_git diff --cached --name-only HEAD -- 2>/dev/null | wc -l | tr -d ' ')
  else
    head=""; n=$(bk_git ls-files 2>/dev/null | wc -l | tr -d ' ')
  fi
  if [ "${n:-0}" = 0 ]; then
    # không có gì mới — nhưng commit lần trước chưa đẩy thì đẩy lại
    if [ -n "$head" ] && [ "$(bk_git rev-parse -q --verify refs/remotes/origin/main 2>/dev/null)" != "$head" ]; then
      if bk_git push -q origin main >/dev/null 2>&1; then
        echo "KHÔNG CÓ GÌ MỚI · đã đẩy commit còn treo ${head:0:7}"; bk_last 0 0 "${head:0:12}" yes; return 0
      fi
      echo "KHÔNG CÓ GÌ MỚI · commit ${head:0:7} vẫn chưa đẩy được (lỗi push) — lần sau thử lại"; bk_last 1 0 "${head:0:12}" no; return 1
    fi
    echo "KHÔNG CÓ GÌ MỚI"; bk_last 0 0 "${head:0:12}" yes; return 0
  fi
  if ! out=$(bk_git commit -q --no-verify -m "sao lưu $(date '+%Y-%m-%d %H:%M') ($n file)" 2>&1); then
    echo "LỖI: commit sao lưu không được — $(printf '%s' "$out" | tail -1 | cut -c1-160)"; bk_last 1 "$n" "" no; return 1
  fi
  commit=$(bk_git rev-parse --short=7 HEAD 2>/dev/null)
  if bk_git push -q origin main >/dev/null 2>&1; then pushed=yes; rc=0; else pushed=no; rc=1; fi
  bk_last "$rc" "$n" "$commit" "$pushed"
  if [ "$rc" = 0 ]; then
    echo "ĐÃ SAO LƯU: $n file · $commit · đã đẩy"
  else
    echo "ĐÃ SAO LƯU: $n file · $commit · CHƯA ĐẨY ĐƯỢC (lỗi push — giữ commit, lần sau đẩy lại)"
  fi
  return "$rc"
}

bk_run() {
  local lock="$J/.backup.lock" lt rc
  if [ "${1:-}" = --bg ]; then
    [ "$(cfg BACKUP "")" = "bật" ] || { echo "SAO LƯU ĐANG TẮT"; return 0; }
    [ -d "$lock" ] && { echo "ĐANG SAO LƯU — đợi lần đang chạy xong"; return 3; }
    mkdir -p "$C/runs"
    ( cd "$ROOT" && IZI_COMPANY_ROOT="$ROOT" exec nohup bash "$SELF" backup run ) >> "$C/runs/backup.log" 2>&1 </dev/null &
    echo "ĐANG SAO LƯU NỀN — kết quả ở Cài đặt › Sao lưu (log: ${C#$ROOT/}/runs/backup.log)"
    return 0
  fi
  [ "$(cfg BACKUP "")" = "bật" ] || { echo "SAO LƯU ĐANG TẮT"; return 0; }
  if ! mkdir "$lock" 2>/dev/null; then
    lt=$(cat "$lock/at" 2>/dev/null || echo 0)
    if [ $(( $(date +%s) - lt )) -gt 7200 ]; then rm -rf "$lock"; mkdir "$lock" 2>/dev/null || { echo "ĐANG SAO LƯU — đợi lần đang chạy xong"; return 3; }
    else echo "ĐANG SAO LƯU — đợi lần đang chạy xong"; return 3; fi
  fi
  date +%s > "$lock/at"
  bk_run_locked; rc=$?
  rm -rf "$lock"
  return "$rc"
}

bk_status() {
  local repo ts files commit pushed f="$J/.backup-last" when
  repo=$(cfg BACKUP_REPO "")
  if [ "$(cfg BACKUP "")" != "bật" ]; then echo "tắt${repo:+ · $repo}"; return 0; fi
  if [ -f "$f" ]; then
    ts=$(grep -m1 '^ts=' "$f" | cut -d= -f2-); files=$(grep -m1 '^files=' "$f" | cut -d= -f2-)
    commit=$(grep -m1 '^commit=' "$f" | cut -d= -f2-); pushed=$(grep -m1 '^pushed=' "$f" | cut -d= -f2-)
    case "$ts" in ''|*[!0-9]*) when="?" ;; *) when="$(ago $(( $(date +%s) - ts ))) trước" ;; esac
    [ "$pushed" = yes ] && pushed=có || pushed=không
    echo "bật · ${repo:-?} · lần cuối $when · ${files:-0} file · ${commit:--} · đẩy: $pushed"
  else
    echo "bật · ${repo:-?} · chưa sao lưu lần nào"
  fi
}

ext_backup() {
  local op="${1:-status}"
  [ $# -gt 0 ] && shift
  case "$op" in
    init) bk_init "$@" ;;
    run) bk_run "$@" ;;
    status) bk_status ;;
    *) echo "dùng: company.sh backup init [owner/tên] | run | status"; return 1 ;;
  esac
}

# móc tick: mỗi ngày một lần sau GIỜ_BÁO_CÁO (lần cuối cũ hơn 20 giờ)
ontick_backup() {
  local ts rh
  [ "$(cfg BACKUP "")" = "bật" ] || return 0
  ts=$(grep -m1 '^ts=' "$J/.backup-last" 2>/dev/null | cut -d= -f2-)
  case "$ts" in ''|*[!0-9]*) ts=0 ;; esac
  [ $(( $(date +%s) - ts )) -gt 72000 ] || return 0
  rh=$(cfg GIỜ_BÁO_CÁO 08); rh="${rh#0}"
  [ "$(bk_hour)" -ge "${rh:-0}" ] 2>/dev/null || return 0
  echo "$(date '+%H:%M') sao lưu hằng ngày:"
  bk_run
}

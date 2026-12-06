# cs-config.sh — mảng Cài đặt của Trụ sở điều khiển (docs/hq/CONTROL-SPEC.md §6.1). company.sh nạp file này (`. cs-*.sh`);
# file CHỈ định nghĩa hàm, không chạy gì khi nạp. Tương thích bash 3.2; phần đọc/sửa CONFIG làm bằng python3 (khoá tiếng Việt).
#
#   company.sh config get [KHOÁ]          in `KHOÁ: giá trị` (bỏ chú thích; khoá có KEY|TOKEN|SECRET|PASSWORD|AUD → •••)
#   company.sh config schema              JSON bảng khoá sửa được: [{key,type,options|min|max,editable,…}] (hq_settings.py đọc)
#   company.sh config set <KHOÁ> <giá trị> kiểm theo bảng rồi sửa đúng dòng `KHOÁ:` đầu tiên, giữ chú thích `(…)` cuối dòng
#                                         mã 1 giá trị sai · mã 2 khoá không cho sửa · `KHÔNG ĐỔI` mã 0
#   company.sh config cron <phút>         5–240 → install-cron <phút>
#
# Bảng khoá cho phép trong cfgx_table là NGUỒN DUY NHẤT: Trụ sở (hq_settings.py) lấy qua `config schema`, không chép lại luật.

# cfgx_table — mỗi dòng `KHOÁ|kiểu|miền|cờ`
#   kiểu: list (tập con của miền a,b,c) · choice (một trong a,b,c) · number (miền min-max) · hour (2 chữ số, min-max)
#   cờ (cách nhau `;`): unit=<chữ sau số> · min_items=<n> · always=<giá trị luôn giữ, nối bằng +> · if_present (Trụ sở chỉ
#   hiện khi khoá đã có trong CONFIG; `config set` vẫn thêm được dòng mới)
cfgx_table() {
  cat <<'EOF'
TRACK|list|sub,ads,vn|min_items=1
THỊ TRƯỜNG|choice|vn,global,both|
NỀN TẢNG|choice|ios,android,cả hai|
MVP TỐI ĐA|number|1-8|unit=tuần
NGÂN SÁCH UA|number|0-100000|
NGÂN SÁCH MARKETING|number|0-100000|
MAX_APPS|number|1-5|
MAX_BUILDS|number|1-4|
MAX_JOB_HOURS|number|1-48|
MỨC FIX|choice|quick,mặc định,all|
CỔNG|list|G1,G4,G5,G6|always=G5
ĐIỂM TỰ DUYỆT|number|50-100|
T0|choice|bỏ qua,chạy trước|
SCOUT_MỖI|number|1-60|
SCOUT_TỰ_XOAY|number|0-50|
TỰ_CHỌN_SAU|number|0-72|
TỰ_CHỌN_MỖI_NGÀY|number|0-20|
GIỜ_BÁO_CÁO|hour|0-23|
TICK_MAX_GAP_HOURS|number|1-24|
TICK_KHI_VIỆC_XONG|choice|bật,tắt|
TICK_GOM_PHÚT|number|0-60|unit=phút
KHI_RẢNH|choice|bật,tắt|
BACKUP|choice|bật,tắt|if_present
CEO|choice|tự quyết,hỏi anh|
BRAND_MODE|choice|chung+riêng,chung,riêng|
HR_TỐI_ĐA_TUẦN|number|0-10|if_present
EOF
}

# cfgx_py <get|schema|set> … — phần đọc/kiểm/sửa company/CONFIG.md. set: mã 0 đã đổi (dòng cuối `@@CFGX@@<TAB>KHOÁ<TAB>cũ<TAB>mới`),
# 10 không đổi, 1 giá trị sai, 2 khoá không cho sửa
cfgx_py() {
  CFGX_TABLE="$(cfgx_table)" CFGX_FILE="$C/CONFIG.md" python3 -I - "$@" <<'PY'
import json, os, re, sys, unicodedata

mode, args = sys.argv[1], sys.argv[2:]
PATH = os.environ["CFGX_FILE"]
SECRET_NAME = re.compile(r"KEY|TOKEN|SECRET|PASSWORD|AUD")
KEY_LINE = re.compile(r"^([^\s#|>*`\-\[][^:]{0,59}):(.*)$")


def nfc(s):
    return unicodedata.normalize("NFC", s)


def table():
    out = []
    for ln in os.environ.get("CFGX_TABLE", "").splitlines():
        if not ln.strip() or ln.startswith("#"):
            continue
        key, typ, dom, flags = (ln.split("|") + ["", "", ""])[:4]
        e = {"key": nfc(key), "type": typ, "editable": True}
        if typ in ("list", "choice"):
            e["options"] = [nfc(x) for x in dom.split(",")]
        else:
            lo, hi = dom.split("-")
            e["min"], e["max"] = int(lo), int(hi)
        for f in filter(None, flags.split(";")):
            k, _, v = f.partition("=")
            if k == "unit":
                e["unit"] = nfc(v)
            elif k == "min_items":
                e["min_items"] = int(v)
            elif k == "always":
                e["always"] = v.split("+")
            elif k == "if_present":
                e["if_present"] = True
        out.append(e)
    return out


def read():
    try:
        with open(PATH, encoding="utf-8", errors="surrogateescape") as f:
            return f.read()
    except OSError:
        return ""


def split_line(ln):
    """Dòng `KHOÁ: giá trị   (chú thích)` → (khoá, phần đệm sau dấu :, giá trị, khoảng trắng trước chú thích, chú thích, đuôi);
    không phải dòng khoá → None. Giá trị như cfg của company.sh: bỏ `\\s+(…` tới cuối; bắt đầu bằng `(` = trống."""
    body = ln.rstrip("\r\n")
    m = KEY_LINE.match(body)
    if not m:
        return None
    key = nfc(m.group(1))
    if key != key.strip() or key.upper() != key or not any(c.isalpha() for c in key):
        return None
    rest = m.group(2)
    lead = rest[: len(rest) - len(rest.lstrip())]
    rest = rest[len(lead):]
    if rest.startswith("("):
        return key, lead, "", "", rest, ""
    m2 = re.search(r"\s+\(", rest)
    if m2:
        return key, lead, rest[: m2.start()], rest[m2.start(): m2.end() - 1], rest[m2.end() - 1:], ""
    val = rest.rstrip()
    return key, lead, val, "", "", rest[len(val):]


def entries(text):
    """[(chỉ số dòng, split_line)] — chỉ dòng ĐẦU TIÊN của mỗi khoá."""
    seen, out = set(), []
    for i, ln in enumerate(text.splitlines(True)):
        p = split_line(ln)
        if p and p[0] not in seen:
            seen.add(p[0])
            out.append((i, p))
    return out


def domain(e):
    if e["type"] == "list":
        d = "một hay nhiều trong {%s}" % ", ".join(e["options"])
        if e.get("min_items"):
            d += ", ít nhất %d" % e["min_items"]
        if e.get("always"):
            d += ", luôn có %s" % "+".join(e["always"])
        return d
    if e["type"] == "choice":
        return " | ".join(e["options"])
    if e["type"] == "hour":
        return "giờ %02d–%02d" % (e["min"], e["max"])
    return "số %d–%d%s" % (e["min"], e["max"], (" " + e["unit"]) if e.get("unit") else "")


def fold(s):
    return nfc(s).strip().casefold()


def normalize(e, raw, old):
    """Giá trị người nhập → (giá trị chuẩn để ghi, [cảnh báo]); sai → ValueError."""
    raw = nfc(raw).strip()
    if any(ord(c) < 32 or 127 <= ord(c) < 160 for c in raw) or len(raw) > 200:
        raise ValueError
    t = e["type"]
    if t == "list":
        opts = {fold(o): o for o in e["options"]}
        got = []
        for x in re.split(r"[\s,;/|]+", raw):
            if not x:
                continue
            if fold(x) not in opts:
                raise ValueError
            if opts[fold(x)] not in got:
                got.append(opts[fold(x)])
        warn = []
        for a in e.get("always") or []:
            if a not in got:
                got.append(a)
                warn.append("(%s luôn bật — đã tự thêm %s)" % (a, a))
        if len(got) < (e.get("min_items") or 0):
            raise ValueError
        return ", ".join(o for o in e["options"] if o in got), warn
    if t == "choice":
        for o in e["options"]:
            if fold(o) == fold(raw):
                return o, []
        raise ValueError
    unit = e.get("unit") or ""
    m = re.match(r"^(\d{1,7})(?:\s*(\S.*))?$", raw)
    if not m:
        raise ValueError
    n, tail = int(m.group(1)), (m.group(2) or "").strip()
    keep = ""   # chữ đơn vị sau số của giá trị cũ (vd `50 USD`) được giữ khi người nhập chỉ đưa số
    if not unit:
        mo = re.match(r"^\d+(\s+\D.*)$", old or "")
        keep = mo.group(1).rstrip() if mo else ""
    if tail and fold(tail) not in (fold(unit) if unit else "", fold(keep) if keep else ""):
        raise ValueError
    if t == "hour":
        if unit or tail or not (e["min"] <= n <= e["max"]) or len(m.group(1)) > 2:
            raise ValueError
        return "%02d" % n, []
    if not (e["min"] <= n <= e["max"]):
        raise ValueError
    return str(n) + ((" " + unit) if unit else keep), []


def masked(key, val):
    return "•••" if val and SECRET_NAME.search(key) else val


tab = table()
by_key = {e["key"]: e for e in tab}

if mode == "schema":
    print(json.dumps(tab, ensure_ascii=False))
    sys.exit(0)

text = read()

if mode == "get":
    want = fold(args[0]).upper() if args and args[0].strip() else None
    found = False
    for _, p in entries(text):
        if want is None or p[0] == want or fold(p[0]).upper() == want:
            print("%s: %s" % (p[0], masked(p[0], p[2].strip())))
            found = True
    sys.exit(0 if found else 1)

if mode == "set":
    key_in, raw = args[0], args[1]
    key = nfc(key_in).strip().upper()
    e = by_key.get(key)
    if e is None:
        print("khoá không cho sửa từ Trụ sở: %s — sửa tay trong company/CONFIG.md (sửa được: %s)" % (key, ", ".join(by_key)))
        sys.exit(2)
    ents = dict((p[0], (i, p)) for i, p in entries(text))
    cur = ents.get(key)
    old = cur[1][2].strip() if cur else ""
    try:
        new, warn = normalize(e, raw, old)
    except ValueError:
        print("giá trị không hợp lệ cho %s: %s" % (key, domain(e)))
        sys.exit(1)
    for w in warn:
        print(w)
    # không đổi = giá trị cũ đã chuẩn và bằng giá trị mới (cũ thiếu G5 trong CỔNG → vẫn ghi để thêm G5)
    try:
        o_norm, o_warn = normalize(e, old, old)
        same = cur is not None and o_norm == new and not o_warn
    except ValueError:
        same = False
    if same:
        print("KHÔNG ĐỔI: %s = %s" % (key, new))
        sys.exit(10)
    lines = text.splitlines(True)
    if cur is None:
        if lines and not lines[-1].endswith("\n"):
            lines[-1] += "\n"
        lines.append("%s: %s\n" % (key, new))
    else:
        i, (_, lead, val, ws, comment, tail) = cur
        ln = lines[i]
        eol = ln[len(ln.rstrip("\r\n")):]
        k = ln[: ln.index(":")]   # khoá đúng như trong file (giữ nguyên dạng Unicode)
        if comment:
            if ws and "\t" not in ws:
                # giữ chú thích đúng cột cũ (ít nhất một dấu cách)
                ws = " " * max(1, len(val) + len(ws) - len(new))
            elif not ws:
                ws = " "
            lines[i] = "%s:%s%s%s%s%s" % (k, lead or " ", new, ws, comment, eol)
        else:
            lines[i] = "%s:%s%s%s%s" % (k, lead or " ", new, tail.rstrip("\r\n"), eol)
    tmp = os.path.join(os.path.dirname(os.path.abspath(PATH)), ".%s.tmp.%d" % (os.path.basename(PATH), os.getpid()))
    try:
        with open(tmp, "w", encoding="utf-8", errors="surrogateescape", newline="") as f:
            f.write("".join(lines))
        try:
            os.chmod(tmp, os.stat(PATH).st_mode & 0o7777)
        except OSError:
            pass
        os.replace(tmp, PATH)
    except OSError as ex:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        print("không ghi được company/CONFIG.md: %s" % ex.__class__.__name__)
        sys.exit(1)
    print("@@CFGX@@\t%s\t%s\t%s" % (key, old.replace("\t", " "), new))
    sys.exit(0)

sys.exit(1)
PY
}

cfgx_usage() {
  echo "dùng: company.sh config get [KHOÁ] | schema | set <KHOÁ> <giá trị> | cron <phút 5–240>"
}

cfgx_set() {
  local out rc mark key old new
  [ $# -eq 2 ] || { cfgx_usage; return 1; }
  out=$(cfgx_py set "$1" "$2"); rc=$?
  printf '%s\n' "$out" | grep -v '^@@CFGX@@' | grep -v '^$'
  case "$rc" in
    10) return 0 ;;
    0) ;;
    *) return "$rc" ;;
  esac
  mark=$(printf '%s\n' "$out" | grep '^@@CFGX@@' | tail -1)
  key=$(printf '%s' "$mark" | cut -f2); old=$(printf '%s' "$mark" | cut -f3); new=$(printf '%s' "$mark" | cut -f4)
  decision anh - "CONFIG $key: ${old:-(trống)} → $new" "qua Trụ sở"
  echo "ĐÃ ĐỔI: $key = $new"
}

# cfgx_from_hq — mã 0 khi lệnh do chính server Trụ sở gọi (hq.py chạy `bash company.sh …` → $PPID là pid trong .jobs/hq.pid)
cfgx_from_hq() {
  local p; p=$(hq_pid) || return 1
  [ -n "$p" ] && [ "$PPID" = "$p" ]
}
# cfgx_cron_hq PHÚT — `config cron` bấm từ Trụ sở trên macOS: install-cron tắt rồi bật lại Trụ sở (hq_kill) — tức là giết đúng
# server đang chờ kết quả lệnh này, anh chỉ thấy "mất kết nối". Nên: Trụ sở đã chạy qua launchd → chỉ cài lại agent tick
# (như install-cron, bỏ phần Trụ sở); chưa có agent Trụ sở → chạy install-cron đầy đủ ở nền sau 2 giây, trả lời ngay.
cfgx_cron_hq() {
  local m="$1" label plist
  label=$(cron_label)
  if [ "$(uname)" != Darwin ]; then ( cmd_install_cron "$m" ); return $?; fi
  [ -f "$C/bin/company.sh" ] || { echo "chưa có $C/bin/company.sh — chạy /company-setup (hoặc company.sh init) trước"; return 1; }
  if [ -f "$HOME/Library/LaunchAgents/$label.hq.plist" ]; then
    echo "$m" | write_atomic "$J/.cron-interval"
    mkdir -p "$C/runs" "$HOME/Library/LaunchAgents"
    plist="$HOME/Library/LaunchAgents/$label.plist"
    tick_plist "$label" "$C/bin/company.sh" "$m" > "$plist"
    la_load "$label" "$plist"
    echo "đã cài launchd $label: mỗi $m phút chạy company.sh tick · log company/runs/cron.log"
    echo "Trụ sở: giữ nguyên (đang chạy qua launchd)"
  else
    mkdir -p "$C/runs"
    ( sleep 2; cmd_install_cron "$m" ) >> "$C/runs/cron-install.log" 2>&1 </dev/null &
    echo "đang cài lịch tick mỗi $m phút và cho Trụ sở chạy qua launchd — trang sẽ mất kết nối vài giây rồi tự nối lại"
    echo "(kết quả: company/runs/cron-install.log)"
  fi
}

cfgx_cron() {
  local m="${1:-}" rc
  case "$m" in ''|*[!0-9]*) echo "số phút không hợp lệ: $m (5–240)"; return 1 ;; esac
  [ "${#m}" -le 3 ] || { echo "số phút không hợp lệ: $m (5–240)"; return 1; }
  m=$((10#$m))
  if [ "$m" -lt 5 ] || [ "$m" -gt 240 ]; then echo "số phút không hợp lệ: $m (5–240)"; return 1; fi
  if cfgx_from_hq; then cfgx_cron_hq "$m"; rc=$?
  else ( cmd_install_cron "$m" ); rc=$?; fi
  [ "$rc" = 0 ] && decision anh - "lịch tick mỗi $m phút" "qua Trụ sở"
  return "$rc"
}

ext_config() {
  local sub="${1:-}"
  [ $# -gt 0 ] && shift
  case "$sub" in
    get) cfgx_py get "${1:-}" ;;
    schema) cfgx_py schema ;;
    set) cfgx_set "$@" ;;
    cron) cfgx_cron "${1:-}" ;;
    *) cfgx_usage; return 1 ;;
  esac
}

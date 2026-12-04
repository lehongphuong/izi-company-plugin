"""Trụ sở điều khiển — mảng Chỉ mục + xu hướng + sao lưu (docs/hq/CONTROL-SPEC.md §7).

- SQLite `company/.jobs/hq-index.sqlite` (dẫn xuất, xoá được): bảng `snap(day, metric, scope, value)` giữ ảnh chụp số liệu
  MỖI NGÀY để vẽ xu hướng; `meta(k, v)`. File md vẫn là nguồn gốc.
- Luồng nền chụp số liệu hôm nay (INSERT OR REPLACE) lần đầu 60 giây sau khi Trụ sở được hỏi /api/state lần đầu, rồi mỗi
  30 phút. Không chạy khi HQ ở chế độ chỉ đọc (`--dump-state`) hoặc khi IZI_HQ_INDEX_BG=0 (test, server kiểm workspace thật).
  Test gọi thẳng `snapshot(hq)`.
- Không bao giờ chặn request: request chỉ đọc DB (mode=ro, chờ khoá tối đa 1 giây); DB hỏng → bỏ qua, ghi stderr một lần.
- GET /api/trends?metric=<tiền tố>&scope=&days=90 · GET /api/backup · hành động `backup` (op init|run, nặng → company.sh backup …).

Số liệu lấy từ hq.state() và tiện ích của lõi (md_table có cache theo mtime). Mảng khác muốn tự cung cấp số của mình thì
khai hàm `index_metrics(hq, now)` → [(metric, scope, value)] trong module của nó; có hàm đó thì phần đọc file tương ứng ở đây
(ideas / dev / mkt) bỏ qua.
"""
import os
import re
import sqlite3
import sys
import threading
import time
from datetime import date, datetime, timedelta

DB_NAME = "hq-index.sqlite"
FIRST_DELAY = 60          # giây: lần chụp đầu sau khi luồng nền bắt đầu
EVERY = 30 * 60           # giây giữa hai lần chụp
METRIC_RE = re.compile(r"^[a-z0-9_.]+$")
SCOPE_RE = re.compile(r"^[A-Za-z0-9_.-]{1,80}$")
REPO_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9-]{0,38}/[A-Za-z0-9._-]{1,100}$")
PRIS = ("urgent", "high", "medium", "low")
PRI_MAP = {"p0": "urgent", "urgent": "urgent", "p1": "high", "high": "high", "p2": "medium", "medium": "medium",
           "p3": "low", "low": "low"}
BUG_CLOSED = {"done", "closed", "wontfix", "cannot_reproduce", "duplicate"}

_lock = threading.Lock()
_started = set()          # id(hq) đã có luồng nền
_warned = set()           # (đường dẫn DB, loại lỗi) đã ghi stderr
_days = {}                # đường dẫn DB → (số ngày đã chụp, lúc chụp gần nhất)


# ---------------------------------------------------------------- tiện ích
def _warn(path, e):
    key = (path, e.__class__.__name__)
    with _lock:
        if key in _warned:
            return
        _warned.add(key)
    sys.stderr.write("hq_index: bỏ qua chỉ mục %s (%s)\n" % (path, e.__class__.__name__))


def db_path(hq):
    return os.path.join(hq.jobs_dir, DB_NAME)


def bg_enabled(hq):
    if getattr(hq, "readonly", False):
        return False
    return (os.environ.get("IZI_HQ_INDEX_BG", "1") or "1").strip().lower() not in ("0", "off", "no", "false", "tắt")


def _cell(row, *names):
    for n in names:
        v = row.get(n)
        if v is not None:
            return v
    return None


def _metric_part(s):
    """Từ trạng thái → phần tên metric (`handed-off` → handed_off); không hợp lệ → None."""
    s = re.sub(r"[^a-z0-9_]+", "_", str(s or "").lower()).strip("_")
    return s or None


def _num(s):
    """'1.234' / '1,2k' / '3 (ước)' → số; không có số → None."""
    s = str(s or "").strip().lower().replace(" ", " ")
    m = re.match(r"^~?\s*([0-9][0-9.,\s]*)(k|m)?\b", s)
    if not m:
        return None
    raw, mul = m.group(1).replace(" ", ""), {"k": 1000, "m": 1000000}.get(m.group(2) or "", 1)
    if mul > 1:
        raw = raw.replace(",", ".")
        try:
            return float(raw) * mul
        except ValueError:
            return None
    if re.match(r"^\d{1,3}([.,]\d{3})+$", raw):        # ngăn nghìn
        raw = re.sub(r"[.,]", "", raw)
    else:
        raw = raw.replace(",", ".")
    try:
        return float(raw)
    except ValueError:
        return None


def _rows(hq, path):
    t = hq.md_table(path) if os.path.isfile(path) else None
    return (t or {}).get("rows") or []


def _ext_metrics(hq, name, now):
    mod = hq.ext(name)
    fn = getattr(mod, "index_metrics", None) if mod is not None else None
    if not callable(fn):
        return None
    try:
        return [(str(m), str(s), float(v)) for m, s, v in (fn(hq, now) or [])]
    except Exception as e:
        _warn("mảng " + name, e)
        return None


# ---------------------------------------------------------------- thu số liệu
def ideas_metrics(hq, today):
    out = {}
    y, w = today.isocalendar()[:2]
    for lab in hq.labs():
        new = 0
        for r in _rows(hq, os.path.join(hq.root, lab, "scout", "IDEAS.md")):
            if not str(r.get("ID") or "").startswith("IDEA-"):
                continue
            st = _metric_part(hq.status_word(_cell(r, "Trạng thái", "Status")))
            if st:
                k = ("ideas." + st, lab)
                out[k] = out.get(k, 0) + 1
            m = re.match(r"^\s*(\d{4})-W(\d{1,2})", str(_cell(r, "Vòng", "Round") or ""))
            if m and (int(m.group(1)), int(m.group(2))) == (y, w):
                new += 1
        out[("ideas.new", lab)] = new
    return out


def _app_dirs(hq):
    for a in hq.apps():
        if a.get("slug") and a.get("dir"):
            yield a["slug"], hq.abs(a["dir"])


def dev_metrics(hq):
    out = {}
    for slug, d in _app_dirs(hq):
        bp = os.path.join(d, "qa", "BUGS.md")
        if os.path.isfile(bp):
            open_ = {p: 0 for p in PRIS}
            done = 0
            for r in _rows(hq, bp):
                if not str(r.get("ID") or "").startswith("BUG-"):
                    continue
                st = hq.status_word(_cell(r, "Status", "Trạng thái"))
                if st == "done":
                    done += 1
                if st in BUG_CLOSED:
                    continue
                pri = PRI_MAP.get(hq.status_word(_cell(r, "Pri", "Ưu tiên", "Priority")))
                if pri:
                    open_[pri] += 1
            for p in PRIS:
                out[("bugs.open." + p, slug)] = open_[p]
            out[("bugs.done", slug)] = done
        fp = os.path.join(d, "qa", "FEATURES.md")
        if os.path.isfile(fp):
            rows = [r for r in _rows(hq, fp) if str(r.get("ID") or "").startswith("FEAT-")]
            out[("features.total", slug)] = len(rows)
            out[("features.merged", slug)] = sum(1 for r in rows if hq.status_word(_cell(r, "Status", "Trạng thái")) == "merged")
    return out


def mkt_metrics(hq):
    out = {}
    for slug, d in _app_dirs(hq):
        pp = os.path.join(d, "mkt", "POSTS.md")
        if os.path.isfile(pp):
            for r in _rows(hq, pp):
                if not re.match(r"^[A-Z]{1,3}-\d+$", str(r.get("ID") or "")):
                    continue
                st = _metric_part(hq.status_word(_cell(r, "Status", "Trạng thái")))
                if st:
                    k = ("posts." + st, slug)
                    out[k] = out.get(k, 0) + 1
        mp = os.path.join(d, "mkt", "METRICS.md")
        tables = hq.md_tables(mp) if os.path.isfile(mp) else None
        t = next((x for x in tables or [] if "Tuần" in x["header"] and "View" in x["header"]), None)
        rows = [r for r in (t or {}).get("rows", []) if str(r.get("Tuần") or "").strip()]
        if rows:
            week = str(rows[-1]["Tuần"]).strip()
            for metric, cols in (("mkt.views", ("View", "Views")), ("mkt.follows", ("Follow mới", "Follow")),
                                 ("mkt.clicks", ("Click store", "Click"))):
                vals = [_num(_cell(r, *cols)) for r in rows if str(r.get("Tuần")).strip() == week]
                out[(metric, slug)] = sum(v for v in vals if v is not None)
    return out


def company_metrics(hq, st, now, today):
    out = {}
    jobs = st.get("jobs") or []
    out[("jobs.running", "all")] = sum(1 for j in jobs if j.get("status") in ("RUNNING", "STALE"))
    out[("tokens.out", "all")] = sum(int(((j.get("tokens") or {}).get("output")) or 0) for j in jobs)
    out[("inbox.open", "all")] = len(st.get("inbox") or [])
    failed = 0
    try:
        for f in os.listdir(hq.jobs_dir):
            if not f.endswith(".exit") or f.startswith("."):
                continue
            p = os.path.join(hq.jobs_dir, f)
            try:
                if now - os.path.getmtime(p) > 86400:
                    continue
                with open(p, encoding="utf-8", errors="replace") as fh:
                    code = fh.read(64).strip()
            except OSError:
                continue
            if code and code != "0":
                failed += 1
    except OSError:
        pass
    out[("jobs.failed24h", "all")] = failed
    ceo = anh = 0
    ds = today.isoformat()
    # đọc từng dòng `| ngày | ai | …` (bảng DECISIONS hay bị chen dòng lạ ở giữa → md_table chỉ thấy khúc đầu)
    try:
        with open(os.path.join(hq.C, "DECISIONS.md"), encoding="utf-8", errors="replace") as f:
            lines = f.read(8 * 1024 * 1024).splitlines()
    except OSError:
        lines = []
    for ln in lines:
        m = re.match(r"^\|\s*(\d{4}-\d{2}-\d{2})\s*\|([^|]*)\|", ln)
        if not m or m.group(1) != ds:
            continue
        who = m.group(2).strip().lower()
        if who.startswith("anh"):
            anh += 1
        elif who.startswith("ceo") or who.startswith("điều phối"):
            ceo += 1
    out[("decisions.ceo", "all")] = ceo
    out[("decisions.anh", "all")] = anh
    return out


def collect(hq, now=None):
    """Mọi số liệu của hôm nay → {(metric, scope): value}. Phần nào lỗi thì bỏ phần đó."""
    now = int(now or hq.now())
    today = date.fromtimestamp(now)
    out = {}
    try:
        st = hq.state() or {}
    except Exception as e:
        _warn("state", e)
        st = {}
    parts = [("ideas", lambda: ideas_metrics(hq, today)), ("dev", lambda: dev_metrics(hq)), ("mkt", lambda: mkt_metrics(hq))]
    for name, own in parts:
        got = _ext_metrics(hq, name, now)
        try:
            if got is not None:
                out.update({(m, s): v for m, s, v in got})
            else:
                out.update(own())
        except Exception as e:
            _warn(name, e)
    try:
        out.update(company_metrics(hq, st, now, today))
    except Exception as e:
        _warn("company", e)
    return {k: v for k, v in out.items() if METRIC_RE.match(k[0]) and SCOPE_RE.match(k[1]) and v is not None}


# ---------------------------------------------------------------- SQLite
SCHEMA = ("CREATE TABLE IF NOT EXISTS snap(day TEXT, metric TEXT, scope TEXT, value REAL, PRIMARY KEY(day, metric, scope))",
          "CREATE TABLE IF NOT EXISTS meta(k TEXT PRIMARY KEY, v TEXT)")


def _connect_rw(path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    con = sqlite3.connect(path, timeout=5)
    for s in SCHEMA:
        con.execute(s)
    return con


def _connect_ro(path):
    if not os.path.isfile(path):
        return None
    return sqlite3.connect("file:%s?mode=ro" % path.replace("?", "%3f").replace("#", "%23"), uri=True, timeout=1)


def snapshot(hq, now=None):
    """Chụp số liệu hôm nay vào DB (ghi đè cùng ngày). Trả số dòng đã ghi; DB hỏng / lỗi → None (không ném)."""
    now = int(now or hq.now())
    day = date.fromtimestamp(now).isoformat()
    path = db_path(hq)
    if not os.path.isdir(hq.C):          # workspace đã bị xoá / chưa dựng: không tạo gì
        return None
    try:
        data = collect(hq, now)
    except Exception as e:
        _warn(path, e)
        return None
    con = None
    try:
        con = _connect_rw(path)
        with con:
            con.executemany("INSERT OR REPLACE INTO snap(day, metric, scope, value) VALUES (?, ?, ?, ?)",
                            [(day, m, s, float(v)) for (m, s), v in sorted(data.items())])
            con.execute("INSERT OR REPLACE INTO meta(k, v) VALUES ('last_snap', ?)", (str(now),))
        n = con.execute("SELECT COUNT(DISTINCT day) FROM snap").fetchone()[0]
        with _lock:
            _days[path] = (n, now)
        return len(data)
    except Exception as e:
        _warn(path, e)
        return None
    finally:
        if con is not None:
            try:
                con.close()
            except Exception:
                pass


def _loop(hq):
    time.sleep(FIRST_DELAY)
    while True:
        try:
            snapshot(hq)
        except Exception as e:      # snapshot không ném, nhưng luồng nền không bao giờ được chết vì lỗi lạ
            _warn(db_path(hq), e)
        time.sleep(EVERY)


def ensure_thread(hq):
    """Mở luồng nền chụp số (một lần cho mỗi HQ). Không mở khi chỉ đọc / IZI_HQ_INDEX_BG=0. Trả True nếu luồng đang có."""
    if not bg_enabled(hq):
        return False
    with _lock:
        if id(hq) in _started:
            return True
        _started.add(id(hq))
    threading.Thread(target=_loop, args=(hq,), name="hq-index", daemon=True).start()
    return True


def series(hq, prefix="", scope=None, days=90, now=None):
    """[{"metric","scope","points":[[day, value]…]}] của các metric bắt đầu bằng prefix, trong `days` ngày gần nhất."""
    now = int(now or hq.now())
    since = (date.fromtimestamp(now) - timedelta(days=max(1, days) - 1)).isoformat()
    con = _connect_ro(db_path(hq))
    if con is None:
        return []
    try:
        q = "SELECT metric, scope, day, value FROM snap WHERE day >= ? AND substr(metric, 1, ?) = ?"
        args = [since, len(prefix), prefix]
        if scope:
            q += " AND scope = ?"
            args.append(scope)
        rows = con.execute(q + " ORDER BY metric, scope, day", args).fetchall()
    finally:
        con.close()
    out, cur = [], None
    for m, s, d, v in rows:
        if cur is None or (cur["metric"], cur["scope"]) != (m, s):
            cur = {"metric": m, "scope": s, "points": []}
            out.append(cur)
        cur["points"].append([d, int(v) if float(v).is_integer() else round(v, 3)])
    return out


# ---------------------------------------------------------------- API
def _q1(q, k, default=""):
    v = q.get(k)
    if isinstance(v, list):
        v = v[0] if v else default
    return default if v is None else str(v)


def api_trends(hq, q, path):
    ensure_thread(hq)
    metric = _q1(q, "metric").strip()
    scope = _q1(q, "scope").strip() or None
    days_s = _q1(q, "days", "90").strip() or "90"
    if metric and not METRIC_RE.match(metric):
        return 400, "metric sai (chỉ a-z 0-9 _ .)"
    if scope and not SCOPE_RE.match(scope):
        return 400, "scope sai"
    if not re.match(r"^\d{1,4}$", days_s) or not 1 <= int(days_s) <= 3660:
        return 400, "days sai (1–3660)"
    try:
        out = series(hq, metric, scope, int(days_s))
        return 200, {"series": out}
    except Exception as e:
        _warn(db_path(hq), e)
        return 200, {"series": [], "error": "chỉ mục không đọc được — bỏ qua (xoá company/.jobs/%s để làm lại)" % DB_NAME}


def _workspace_slug(hq):
    return re.sub(r"[^a-z0-9-]+", "-", os.path.basename(hq.root).lower()).strip("-") or "workspace"


def backup_info(hq):
    repo = (hq.cfg("BACKUP_REPO", "") or "").strip()
    repo = repo if REPO_RE.match(repo) else None
    enabled = (hq.cfg("BACKUP", "") or "").strip().lower() == "bật"
    last = None
    p = os.path.join(hq.jobs_dir, ".backup-last")
    try:
        with open(p, encoding="utf-8", errors="replace") as f:
            kv = dict(ln.rstrip("\n").split("=", 1) for ln in f.read(4096).splitlines() if "=" in ln)
        toi = lambda x: int(x) if re.match(r"^-?\d+$", str(x or "")) else None
        last = {"ts": toi(kv.get("ts")), "rc": toi(kv.get("rc")), "files": toi(kv.get("files")),
                "commit": kv.get("commit") if re.match(r"^[0-9a-f]{4,40}$", kv.get("commit") or "") else None,
                "pushed": (kv.get("pushed") or "").strip() in ("yes", "có", "1")}
    except OSError:
        pass
    owner = (hq.cfg("GITHUB_OWNER", "") or "").strip()
    owner = owner if re.match(r"^[A-Za-z0-9][A-Za-z0-9-]{0,38}$", owner) else None
    return {"enabled": enabled, "repo": repo, "last": last,
            "url": "https://github.com/%s" % repo if repo else None,
            "busy": os.path.isdir(os.path.join(hq.jobs_dir, ".backup.lock")),
            "initialized": os.path.isdir(os.path.join(hq.C, ".backup.git")),
            "default_repo": "%s/izi-%s-data" % (owner, _workspace_slug(hq)) if owner else None}


def api_backup(hq, q, path):
    return 200, backup_info(hq)


def validate_backup(body):
    op = body.get("op")
    if op == "run":
        return ["backup", "run", "--bg"], "sao lưu ngay"
    if op == "init":
        repo = body.get("repo")
        if repo in (None, ""):
            return ["backup", "init", "--bg"], "bật sao lưu (repo mặc định)"
        if not isinstance(repo, str) or not REPO_RE.match(repo.strip()):
            raise ValueError("repo phải dạng owner/tên")
        return ["backup", "init", repo.strip(), "--bg"], "bật sao lưu → " + repo.strip()
    raise ValueError("op phải là init hoặc run")


def summary(hq, now):
    """Tóm tắt cho state["summary"]["index"]; đồng thời là chỗ mở luồng nền (register không có hq)."""
    ensure_thread(hq)
    path = db_path(hq)
    with _lock:
        hit = _days.get(path)
    if hit is None and not getattr(hq, "readonly", False):
        n = last = None
        try:
            con = _connect_ro(path)
            if con is not None:
                try:
                    n = con.execute("SELECT COUNT(DISTINCT day) FROM snap").fetchone()[0]
                    r = con.execute("SELECT v FROM meta WHERE k = 'last_snap'").fetchone()
                    last = int(r[0]) if r and str(r[0]).isdigit() else None
                finally:
                    con.close()
        except Exception as e:
            _warn(path, e)
        hit = (n or 0, last)
        with _lock:
            _days[path] = hit
    n, last = hit or (0, None)
    return {"snapshots": n, "last_snap": last}


def register(reg):
    reg.get("/api/trends", api_trends)
    reg.get("/api/backup", api_backup)
    reg.action("backup", validate_backup, heavy=True)
    reg.summary(summary)
    reg.on_start(ensure_thread)          # luồng nền chụp số mở ngay khi server lên (60 giây sau lần chụp đầu)

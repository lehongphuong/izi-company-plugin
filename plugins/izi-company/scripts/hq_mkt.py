"""izi-company — Trụ sở, mảng Marketing (docs/hq/CONTROL-SPEC.md §5): đọc mkt/ của izi-marketing ở từng app, phục vụ tab
Marketing, hành động `mkt` (→ `company.sh mkt <slug> <op> …`, cs-mkt.sh).

  GET /api/mkt                              mọi app có <dir>/mkt/STATE.md: STATE, hàng chờ duyệt, bài, kênh, lịch, số liệu…
  GET /api/mkt/<slug>/post/<ID>             md của bài/video/ảnh/bài cộng đồng + media (ảnh, video, phụ đề)
  GET /api/mkt/<slug>/file?name=<TÊN>       STRATEGY|CALENDAR|CHANNELS|METRICS|WEEKLY_REPORT|PRODUCT_FEEDBACK|BLOCKERS|QUEUE
  GET /api/mkt/<slug>/media?path=<rel>      file thô trong mkt/ (Range cho video)

Lõi đọc GET của mảng theo thứ tự get → get_prefix → raw_prefix; slug nằm giữa đường dẫn nên mọi thứ dưới /api/mkt/ đi qua
một raw_prefix (JSON tự che bí mật bằng hq.masker rồi trả bytes). Chỉ dùng tiện ích của HQ + stdlib; chạy được với python3 -I.
"""
import json
import mimetypes
import os
import re
from urllib.parse import quote

SLUG_RE = re.compile(r"^[a-z0-9][a-z0-9-]*$")
ID_RE = re.compile(r"^[A-Z]{1,3}-\d+$")
ID_ANY = re.compile(r"(?<![A-Za-z0-9-])([A-Z]{1,3}-\d+)(?![0-9])")
LINE_ID = re.compile(r"^[\s#|*>`-]*([A-Z]{1,3}-\d+)(?![0-9])")
OPS = ("approve", "reject", "phase", "market", "mode", "tick", "week", "stop", "resume", "focus")
VALUES = {"phase": ("pre", "launch", "live"), "market": ("vn", "global", "both"), "mode": ("review-all", "auto")}
HEAVY_OPS = ("phase", "stop", "resume")
FILES = {"STRATEGY": "STRATEGY.md", "CALENDAR": "CALENDAR.md", "CHANNELS": "CHANNELS.md", "METRICS": "METRICS.md",
         "WEEKLY_REPORT": "WEEKLY_REPORT.md", "PRODUCT_FEEDBACK": "PRODUCT_FEEDBACK.md", "BLOCKERS": "BLOCKERS.md",
         "QUEUE": "community/QUEUE.md"}
MEDIA_KIND = {".png": "image", ".jpg": "image", ".jpeg": "image", ".webp": "image",
              ".mp4": "video", ".webm": "video", ".srt": "text"}
MEDIA_EXTS = tuple(MEDIA_KIND)
CTYPE = {".srt": "text/plain; charset=utf-8", ".mp4": "video/mp4", ".webm": "video/webm", ".webp": "image/webp"}
# trạng thái bài không còn chờ anh duyệt (TRACKER.md của izi-marketing)
FINAL = ("rejected", "published", "measured", "scheduled")
DONE_RE = re.compile(r"đã xong|\bdone\b|✅|\bresolved\b|đã giải quyết", re.I)
# dòng hàng chờ chỉ là ghi chú "→ rejected/published…" (không phải bài chờ duyệt)
INFO_LINE = re.compile(r"→\s*`?(rejected|published|scheduled|measured)\b", re.I)
MAX_MEDIA = 60
_CACHE = {}


# ---------------------------------------------------------------- đọc file
def _read(path, limit=4 * 1024 * 1024):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read(limit)
    except OSError:
        return None


def _stat(path):
    try:
        st = os.stat(path)
        return (st.st_mtime, st.st_size)
    except OSError:
        return None


def _clean(s, n=None):
    """Ô bảng → chữ trơn: bỏ **, `, khoảng trắng thừa."""
    s = re.sub(r"\s+", " ", re.sub(r"\*\*|`", "", str(s or ""))).strip()
    return s[:n] if n and len(s) > n else s


def _norm(h):
    return _clean(h).lower()


def _col(header, *names):
    """Tên cột thật đầu tiên trong header khớp một trong các tên (không phân biệt hoa thường; tên kết thúc bằng * = bắt đầu bằng)."""
    hs = [(x, _norm(x)) for x in header or []]
    for n in names:
        n = n.lower()
        for x, nx in hs:
            if (n.endswith("*") and nx.startswith(n[:-1])) or nx == n:
                return x
    return None


def _cell(row, key):
    return _clean(row.get(key)) if key and row.get(key) is not None else None


def _head_kv(text):
    """`Khoá: giá trị` ở phần đầu file (trước mục ## đầu tiên)."""
    out = {}
    for ln in (text or "").splitlines():
        if ln.startswith("## "):
            break
        m = re.match(r"^([^:#|\-][^:]{0,40}):\s*(.*)$", ln)
        if m and m.group(1).strip() not in out:
            out[m.group(1).strip()] = m.group(2).strip()
    return out


def _bullets(body):
    out = []
    for ln in (body or "").splitlines():
        if ln.startswith("- "):
            t = ln[2:].strip()
            if t and not re.match(r"^\(trống\)$", t):
                out.append(t)
    return out


def _section(secs, prefix):
    p = prefix.lower()
    for title, body in secs:
        if title and title.lower().startswith(p):
            return body
    return None


def _num(s):
    """'1.234' / '1,234' / '2,5k' / '12%' → số; 'n/a', '-' → None."""
    s = _clean(s)
    m = re.match(r"^[~≈]?\s*(\d[\d.,]*)\s*([kKmM])?", s)
    if not m:
        return None
    d, u = m.group(1), m.group(2)
    if re.match(r"^\d{1,3}([.,]\d{3})+$", d):
        d = re.sub(r"[.,]", "", d)
    else:
        d = d.replace(",", ".")
        if d.count(".") > 1:
            return None
    try:
        v = float(d)
    except ValueError:
        return None
    if u:
        v *= 1000 if u in "kK" else 1000000
    return int(v) if v == int(v) else round(v, 2)


def parse_needs(cell):
    """Cột needs_human: `yes (lý do)` → (True, lý do); `no …`, `rejected — …` → (False, None)."""
    s = _clean(cell)
    w = re.match(r"^\W*([^\s(—:-]+)", s)
    w = w.group(1).lower() if w else ""
    if w not in ("yes", "có", "true", "y"):
        return False, None
    rest = s[s.lower().find(w) + len(w):].strip()
    if rest.startswith("("):
        # phần trong ngoặc (cân ngoặc); chữ sau ngoặc đóng nối thêm sau " · "
        depth = 0
        for i, ch in enumerate(rest):
            depth += 1 if ch == "(" else -1 if ch == ")" else 0
            if depth == 0:
                inner, tail = rest[1:i].strip(), re.sub(r"^[\s·—:;,-]+", "", rest[i + 1:]).strip()
                rest = inner + (" · " + tail if tail else "")
                break
        else:
            rest = rest[1:].strip()
    else:
        rest = re.sub(r"^[\s—:-]+", "", rest).strip()
    return True, (rest or None)


# ---------------------------------------------------------------- app có marketing
def mkt_apps(hq):
    out = []
    for a in hq.apps():
        if not a.get("dir") or not SLUG_RE.match(a.get("slug") or ""):
            continue
        d = hq.abs(a["dir"])
        m = os.path.join(d, "mkt")
        if os.path.isfile(os.path.join(m, "STATE.md")):
            out.append((a, d, m))
    return out


def find_app(hq, slug):
    for a, d, m in mkt_apps(hq):
        if a["slug"] == slug:
            return a, d, m
    return None


# ---------------------------------------------------------------- từng phần
def read_state(m):
    text = _read(os.path.join(m, "STATE.md")) or ""
    kv = _head_kv(text)
    secs = [(t, b) for t, b in _sections(text)]
    first = lambda k: (kv.get(k) or "").split()[0] if kv.get(k) else None
    logs = _bullets(_section(secs, "Nhật ký"))
    app = kv.get("APP")
    return {
        "status": first("STATUS"), "phase": (first("GIAI ĐOẠN") or "").lower() or None, "phase_raw": kv.get("GIAI ĐOẠN") or None,
        "market": (first("THỊ TRƯỜNG") or "").lower() or None, "country": (first("NƯỚC") or "").lower() or None,
        "lang": (first("NGÔN NGỮ") or "").lower() or None, "review_mode": (first("REVIEW_MODE") or "").lower() or None,
        "week": first("TUẦN"), "trip": first("CHUYẾN"), "wait": kv.get("Chờ") or None,
        "launch_date": kv.get("NGÀY RA MẮT") or None, "budget": kv.get("NGÂN SÁCH") or None,
        "reason": kv.get("Lý do") or None, "todo": kv.get("Cần làm") or None,
        "last_log": logs[-1][:300] if logs else None, "app": app or None,
        "_secs": secs,
    }


def _sections(text):
    out, title, buf = [], None, []
    for ln in (text or "").splitlines():
        if ln.startswith("## "):
            if title is not None or "".join(buf).strip():
                out.append((title, "\n".join(buf)))
            title, buf = ln[3:].strip(), []
            continue
        buf.append(ln)
    if title is not None or "".join(buf).strip():
        out.append((title, "\n".join(buf)))
    return out


def read_posts(hq, m):
    t = hq.md_table(os.path.join(m, "POSTS.md")) or {"header": [], "rows": []}
    h = t["header"]
    k = {"id": _col(h, "id"), "channel": _col(h, "kênh", "channel", "nền tảng", "platform"),
         "format": _col(h, "định dạng", "format"), "topic": _col(h, "chủ đề", "topic"),
         "phase": _col(h, "giai đoạn", "phase"), "week": _col(h, "tuần", "week", "chuyến"),
         "status": _col(h, "status", "trạng thái"), "at": _col(h, "đăng lúc", "lúc đăng", "scheduled_at", "at"),
         "link": _col(h, "link"), "utm": _col(h, "utm"), "needs": _col(h, "needs_human", "cần người")}
    names = _listdir(os.path.join(m, "posts")) + _listdir(os.path.join(m, "videos"))
    rows = []
    for r in t["rows"]:
        pid = _cell(r, k["id"]) or ""
        if not ID_RE.match(pid):
            continue
        nh, why = parse_needs(r.get(k["needs"]) if k["needs"] else "")
        st_raw = _cell(r, k["status"])
        rows.append({"id": pid, "channel": _cell(r, k["channel"]), "format": _cell(r, k["format"]), "topic": _cell(r, k["topic"]),
                     "phase": _cell(r, k["phase"]), "week": _cell(r, k["week"]),
                     "status": hq.status_word(st_raw) or None, "status_raw": st_raw,
                     "at": _cell(r, k["at"]), "link": _cell(r, k["link"]), "utm": _cell(r, k["utm"]),
                     "needs_human": nh, "needs_reason": why,
                     "has_file": any(n == pid or n.startswith(pid + ".") or n.startswith(pid + "-") for n in names)})
    by_status, by_channel = {}, {}
    for r in rows:
        by_status[r["status"] or "?"] = by_status.get(r["status"] or "?", 0) + 1
        by_channel[r["channel"] or "?"] = by_channel.get(r["channel"] or "?", 0) + 1
    return {"rows": rows, "by_status": by_status, "by_channel": by_channel}


def _listdir(d):
    try:
        return sorted(x for x in os.listdir(d) if not x.startswith("."))
    except OSError:
        return []


def read_queue(secs, status_of):
    out = []
    for t in _bullets(_section(secs, "Hàng đợi duyệt")):
        ids = []
        if not INFO_LINE.search(t):
            for i in ID_ANY.findall(t):
                if i not in ids and status_of.get(i) not in FINAL:
                    ids.append(i)
        out.append({"text": t[:500], "ids": ids})
    return out


def read_channels(hq, m):
    tables = hq.md_tables(os.path.join(m, "CHANNELS.md")) or []
    pick = None
    for want in (("kênh", "channel", "tên kênh"), ("platform", "nền tảng", "kênh*")):
        for t in tables:
            if _col(t["header"], *want) and _col(t["header"], "trạng thái", "status", "trạng thái*"):
                pick = (t, _col(t["header"], *want))
                break
        if pick:
            break
    if not pick:
        return []
    t, kname = pick
    h = t["header"]
    k = {"role": _col(h, "vai", "role"), "lang": _col(h, "ngôn ngữ", "lang", "thị trường", "market"),
         "cadence": _col(h, "nhịp", "cadence", "tần suất"), "via": _col(h, "đăng qua", "via", "công cụ"),
         "status": _col(h, "trạng thái", "status", "trạng thái*")}
    live = pfm_accounts(m)
    out = []
    for r in t["rows"]:
        name = _cell(r, kname)
        if not name:
            continue
        st = _cell(r, k["status"]) or ""
        via = _cell(r, k["via"]) or ""
        state = channel_state(st, via)
        # Post for Me là nguồn thật: tài khoản đã `connected` thì kênh đăng qua Post for Me coi như đã nối, dù chữ trong CHANNELS.md còn cũ
        if state != "on" and live and re.search(r"post\s*for\s*me", via, re.I) and pfm_match(" ".join(str(v) for v in r.values() if v), name + " " + via, live):
            state = "on"
        out.append({"name": name[:200], "role": _clean(_cell(r, k["role"]), 80) or None, "lang": _cell(r, k["lang"]),
                    "cadence": _clean(_cell(r, k["cadence"]), 160) or None, "via": _clean(via, 200) or None,
                    "status": st[:300] or None, "state": state, "connected": state == "on"})
    return out


# Trạng thái kênh (mkt-playbook TRACKER: cột Trạng thái mở đầu bằng một từ khoá):
#   on     = đăng tự động được (đã nối Post for Me, hoặc agent đăng qua Chrome)
#   manual = chạy bằng tay người/console (ASO, cộng đồng nhóm người khác) — không phải "chưa nối"
#   wait   = chờ tài khoản/kênh/nối
#   off    = bỏ, tạm dừng, chờ duyệt chi
PFM_WORD = {"x": r"\bx\b|twitter", "youtube": r"youtube|shorts", "instagram": r"instagram|reels", "facebook": r"facebook"}


def channel_state(st, via=""):
    s = (st or "").strip().strip("*_` ").lower()
    if re.search(r"(chưa|not|dis|un)[\s-]*(connected|nối)", s):
        return "wait"
    if re.search(r"connected|đã nối|đăng qua chrome", s):
        return "on"
    if re.search(r"^(bỏ|tạm bỏ|tạm dừng|dừng|paused|held|chờ duyệt chi)", s) and not re.search(r"^bỏ\s+(tới|đến) khi", s) or "`held`" in (st or ""):
        return "off"
    if re.search(r"^(chờ|chưa|khi có|cần|bỏ\s+(tới|đến) khi)", s):
        return "wait"
    if re.search(r"^(người đăng|người thật|console|thủ công|tay)\b", s):
        return "manual"
    v = (via or "").lower()
    if not re.search(r"post\s*for\s*me|chrome|api", v) and re.search(r"người thật|người đăng|console|app store connect|play console|chủ công ty", v):
        return "manual"
    return "wait"


def pfm_match(row_text, kind_text, accounts):
    """Dòng kênh có khớp một tài khoản `connected` không — theo tài khoản, không theo nền tảng (izi-company 0.5.0:
    mỗi nước một bộ kênh, cùng nền tảng có nhiều tài khoản). Khớp khi dòng chứa id tài khoản hoặc @username;
    dòng không ghi handle/id nào thì chỉ khớp khi nền tảng đó có đúng một tài khoản (dự án độc lập, một kênh)."""
    low = (row_text or "").lower()
    kind = (kind_text or "").lower()
    same = [a for a in accounts if re.search(PFM_WORD.get(a["platform"], r"\b%s\b" % re.escape(a["platform"])), kind)]
    for a in same:
        if (a["id"] and a["id"].lower() in low) or (a["username"] and re.search(r"@%s(?![\w.])" % re.escape(a["username"].lower()), low)):
            return True
    has_ref = re.search(r"@[\w.]+|\b(spc|sa)_\w+", low)
    return not has_ref and len(same) == 1


def pfm_accounts(m):
    """Tài khoản `connected` trong lần `pfm.sh accounts` mới nhất: [{platform, username, id}]."""
    ev = os.path.join(m, "evidence")
    names = sorted(x for x in _listdir(ev) if x.startswith("accounts") and x.endswith(".json"))
    if not names:
        return []
    try:
        data = json.loads(_read(os.path.join(ev, names[-1]), 2 * 1024 * 1024) or "{}")
    except ValueError:
        return []
    rows = data.get("data") if isinstance(data, dict) else data
    return [{"platform": str(a.get("platform")).lower(), "username": str(a.get("username") or "").lstrip("@"),
             "id": str(a.get("id") or "")} for a in (rows or []) if isinstance(a, dict)
            and str(a.get("status") or "connected").lower() == "connected" and a.get("platform")]


def pfm_connected(m):
    """Nền tảng có tài khoản `connected` trong lần `pfm.sh accounts` mới nhất (mkt/evidence/accounts-*.json)."""
    ev = os.path.join(m, "evidence")
    names = sorted(x for x in _listdir(ev) if x.startswith("accounts") and x.endswith(".json"))
    if not names:
        return set()
    try:
        data = json.loads(_read(os.path.join(ev, names[-1]), 2 * 1024 * 1024) or "{}")
    except ValueError:
        return set()
    rows = data.get("data") if isinstance(data, dict) else data
    return {str(a.get("platform") or "").lower() for a in (rows or []) if isinstance(a, dict)
            and str(a.get("status") or "connected").lower() == "connected" and a.get("platform")}


def _drop_tables(body):
    """Dòng của body, bỏ bảng markdown đầu tiên và các bảng cùng hàng tiêu đề với nó (đã đưa vào rows);
    bảng khác cột (vd bảng con dưới ### W2…) giữ nguyên để md hiện đúng."""
    out, block, first = [], [], [None]

    def key(ln):
        return [c.strip() for c in ln.strip().strip("|").split("|")]

    def flush():
        if block:
            if first[0] is None:
                first[0] = key(block[0])
            elif key(block[0]) != first[0]:
                out.extend(block)
            block.clear()
    for ln in body.splitlines():
        if ln.lstrip().startswith("|"):
            block.append(ln)
        else:
            flush()
            out.append(ln)
    flush()
    return out


def read_calendar(hq, m):
    path = os.path.join(m, "CALENDAR.md")
    text = _read(path)
    if text is None:
        return None
    tables = hq.md_tables(path) or []
    miles = []
    for t in tables:
        if (t.get("title") or "").lower().startswith("mốc"):
            kd, kw = _col(t["header"], "ngày", "date"), _col(t["header"], "mốc", "việc", "what", "sự kiện")
            for r in t["rows"]:
                if _cell(r, kd) or _cell(r, kw):
                    miles.append({"date": _cell(r, kd), "what": _cell(r, kw)})
            break
    weeks, overview = [], None
    for title, body in _sections(text):
        tl = (title or "").lower()
        if tl.startswith("tuần") or tl.startswith("week"):
            # Bảng đầu của mục là bảng chính (hàng → rows); bảng khác cột (vd bảng con dưới ### W2…) giữ nguyên trong md,
            # không gộp vào rows — gộp thì cột lệch, Trụ sở hiện hàng loạt dòng "– – –"
            same = [t for t in tables if t.get("title") == title]
            head = same[0]["header"] if same else None
            rows = []
            for t in same:
                if t["header"] == head:
                    rows += t["rows"]
            prose = "\n".join(_drop_tables(body)).strip()
            weeks.append({"title": _clean(title), "rows": rows[:60], "md": prose[:6000]})
        elif tl.startswith("tổng quan") and overview is None:
            for t in tables:
                if t.get("title") == title:
                    overview = {"title": _clean(title), "header": t["header"], "rows": t["rows"][:60]}
                    break
    return {"milestones": miles[:60], "weeks": weeks[:30], "overview": overview}


def read_metrics(hq, m):
    path = os.path.join(m, "METRICS.md")
    tables = hq.md_tables(path)
    if tables is None:
        return None
    if not tables:
        return {"header": [], "rows": [], "by_week": [], "funnel": None}
    t = tables[0]
    h = t["header"]
    kw = _col(h, "tuần", "week")
    kv_ = _col(h, "view", "views", "lượt xem", "view*")
    kf = _col(h, "follow mới", "follow", "follows", "theo dõi", "follow*")
    kc = _col(h, "click store", "click", "clicks", "click*")
    weeks, order = {}, []
    for r in t["rows"]:
        w = _cell(r, kw) if kw else None
        if not w:
            continue
        if w not in weeks:
            weeks[w] = {"week": w, "views": None, "follows": None, "clicks": None}
            order.append(w)
        for key, col in (("views", kv_), ("follows", kf), ("clicks", kc)):
            v = _num(r.get(col)) if col else None
            if v is not None:
                weeks[w][key] = (weeks[w][key] or 0) + v
    funnel = None
    for x in tables[1:]:
        if "phễu" in (x.get("title") or "").lower():
            funnel = {"title": x["title"], "header": x["header"], "rows": x["rows"][:60]}
            break
    return {"header": h, "rows": t["rows"][-200:], "by_week": [weeks[w] for w in order], "funnel": funnel}


def read_head(m, name, n=40, root=None):
    p = os.path.join(m, name)
    t = _read(p, 256 * 1024)
    if t is None:
        return None
    return {"path": os.path.relpath(p, root) if root else name, "head": "\n".join(t.splitlines()[:n])}


def read_feedback(hq, m):
    t = hq.md_table(os.path.join(m, "PRODUCT_FEEDBACK.md"))
    if t is None:
        return None
    return {"header": t["header"], "rows": t["rows"][:200], "count": len(t["rows"])}


def read_blockers(hq, m):
    path = os.path.join(m, "BLOCKERS.md")
    text = _read(path)
    if text is None:
        return []
    out = []
    for t in hq.md_tables(path) or []:
        h = t["header"]
        kj, kr, kn, ks = (_col(h, "việc", "vấn đề", "blocker", "mục"), _col(h, "lý do", "why"),
                          _col(h, "cần làm", "cần", "todo"), _col(h, "trạng thái", "status"))
        kid = _col(h, "id", "mã")
        for r in t["rows"]:
            parts = [x for x in (_cell(r, kid), _cell(r, kj), _cell(r, kn)) if x]
            if not parts:
                parts = [_clean(v) for v in r.values() if _clean(v)]
            if not parts:
                continue
            st = _cell(r, ks)
            out.append({"text": " — ".join(parts)[:400], "status": (st or "")[:300] or None,
                        "open": not DONE_RE.search(st if st is not None else " ".join(parts))})
    for ln in text.splitlines():
        if ln.startswith("- "):
            t = ln[2:].strip()
            if t and t != "(trống)":
                out.append({"text": t[:400], "status": None, "open": not DONE_RE.search(t)})
    return out[:100]


def community_ids(m):
    """ID bài cộng đồng (đầu dòng, tiêu đề ###, hàng bảng) trong community/QUEUE.md, theo thứ tự, không trùng."""
    ids = []
    for ln in (_read(os.path.join(m, "community", "QUEUE.md")) or "").splitlines():
        mm = LINE_ID.match(ln)
        if mm and mm.group(1) not in ids:
            ids.append(mm.group(1))
    return ids


def queue_block(m, pid):
    """Khối của một ID trong community/QUEUE.md: từ dòng mở đầu bằng ID tới dòng ID khác / mục ##."""
    lines = (_read(os.path.join(m, "community", "QUEUE.md")) or "").splitlines()
    out, on = [], False
    for ln in lines:
        mm = LINE_ID.match(ln)
        if on and (ln.startswith("## ") or (mm and mm.group(1) != pid)):
            break
        if not on and mm and mm.group(1) == pid:
            on = True
            if ln.lstrip().startswith("|"):
                return ln
        if on:
            out.append(ln)
    return "\n".join(out).strip() or None


def find_md(m, pid):
    """mkt/posts/<ID>.md | posts/<ID>-*.md | videos/<ID>.md | videos/<ID>-*.md | assets/<ID>*.md → đường dẫn tuyệt đối."""
    for sub in ("posts", "videos", "assets"):
        d = os.path.join(m, sub)
        names = _listdir(d)
        for n in [pid + ".md"] + [x for x in names if x.startswith(pid + "-") and x.endswith(".md")]:
            p = os.path.join(d, n)
            if os.path.isfile(p):
                return p
    return None


def _walk(base, depth):
    """Các file (không ẩn) dưới base, sâu tối đa depth cấp."""
    out, stack = [], [(base, 0)]
    while stack and len(out) < 2000:
        d, lv = stack.pop()
        for n in _listdir(d):
            p = os.path.join(d, n)
            if os.path.isdir(p):
                if lv < depth:
                    stack.append((p, lv + 1))
            else:
                out.append(p)
    return out


def find_media(hq, m, pid, md_text, md_path=None):
    """Media của một bài: file trong videos/<ID>[-…]/ (và thư mục con 1 cấp), file assets/** tên bắt đầu bằng ID,
    ảnh/video nhắc trong md (đường dẫn tương đối mkt/ hoặc thư mục của file md). Trả [đường dẫn tương đối mkt/]."""
    found = []

    def add(rel):
        rel = rel.replace(os.sep, "/")
        if rel not in found and os.path.splitext(rel)[1].lower() in MEDIA_KIND and hq.safe_path(m, rel, MEDIA_EXTS):
            found.append(rel)

    vroot = os.path.join(m, "videos")
    for n in _listdir(vroot):
        p = os.path.join(vroot, n)
        if (n == pid or n.startswith(pid + "-")) and os.path.isdir(p):
            for f in sorted(_walk(p, 1)):
                add(os.path.relpath(f, m))
    aroot = os.path.join(m, "assets")
    if os.path.isdir(aroot):
        for f in sorted(_walk(aroot, 3)):
            b = os.path.basename(f)
            if b.startswith(pid + "-") or b.startswith(pid + "."):
                add(os.path.relpath(f, m))
    refs = re.findall(r"!\[[^\]]*\]\(([^)\s]+)\)", md_text or "")
    refs += re.findall(r"(?<![\w/.-])((?:mkt/)?[\w.-]+(?:/[\w.-]+)+\.(?:png|jpe?g|webp|mp4|webm|srt))\b", md_text or "", re.I)
    base_rel = os.path.relpath(os.path.dirname(md_path), m) if md_path else "."
    for r in refs:
        r = r.split("#")[0].split("?")[0]
        if re.match(r"^[a-z]+:", r, re.I):
            continue
        cands = [r[4:] if r.startswith("mkt/") else r]
        if base_rel != ".":
            cands.append(os.path.normpath(os.path.join(base_rel, r)))
        for c in cands:
            if not c.startswith("..") and hq.safe_path(m, c, MEDIA_EXTS):
                add(c)
                break
    # video trước, rồi ảnh (cover trước), rồi phụ đề
    rank = {"video": 0, "image": 1, "text": 2}
    found.sort(key=lambda x: (rank[MEDIA_KIND[os.path.splitext(x)[1].lower()]], "cover" not in x.lower(), x))
    return found[:MAX_MEDIA]


def media_items(slug, rels):
    return [{"name": os.path.basename(r), "path": r, "url": "/api/mkt/%s/media?path=%s" % (slug, quote(r)),
             "kind": MEDIA_KIND[os.path.splitext(r)[1].lower()]} for r in rels]


def _excerpt(md_text, n=320):
    if not md_text:
        return None
    t = md_text
    if t.startswith("---"):
        e = t.find("\n---", 3)
        if e > 0:
            t = t[e + 4:]
    body = None
    for title, b in _sections(t):
        if title and re.match(r"^(nội dung|content|kịch bản|script)", title, re.I):
            body = b
            break
    body = body if body is not None else t
    body = re.sub(r"!\[[^\]]*\]\([^)]*\)", "", body)
    s = re.sub(r"\s+", " ", re.sub(r"^#+ .*$|^```.*$|^\|.*$", "", body, flags=re.M)).strip()
    return (s[:n - 1] + "…") if len(s) > n else (s or None)


# ---------------------------------------------------------------- lõi của một app (cache theo mtime)
def _key(m):
    files = ["STATE.md", "POSTS.md", "CHANNELS.md", "CALENDAR.md", "METRICS.md", "WEEKLY_REPORT.md", "PRODUCT_FEEDBACK.md",
             "BLOCKERS.md", "community/QUEUE.md", "posts", "videos", "assets"]
    return tuple(_stat(os.path.join(m, f)) for f in files)


def app_core(hq, a, d, m, full):
    """Phần đọc từ file (không gồm việc chạy nền). full=False: chỉ STATE, bài, hàng chờ, kênh (cho summary)."""
    ck = (m, full)
    key = _key(m)
    hit = _CACHE.get(ck)
    if hit and hit[0] == key:
        return hit[1]
    st = read_state(m)
    secs = st.pop("_secs")
    posts = read_posts(hq, m)
    status_of = {r["id"]: r["status"] for r in posts["rows"]}
    queue = read_queue(secs, status_of)
    channels = read_channels(hq, m)
    cids = community_ids(m)
    # chờ anh duyệt: ID trong Hàng đợi duyệt → bài needs_human chưa xong → (review-all) bài approved chưa lên lịch
    pend, order = {}, []

    def put(pid, src, reason):
        if pid not in pend:
            pend[pid] = {"id": pid, "source": [], "reason": None}
            order.append(pid)
        if src not in pend[pid]["source"]:
            pend[pid]["source"].append(src)
        if reason and not pend[pid]["reason"]:
            pend[pid]["reason"] = reason[:400]

    for q in queue:
        for i in q["ids"]:
            put(i, "queue", q["text"])
    for r in posts["rows"]:
        if r["needs_human"] and r["status"] not in FINAL:
            put(r["id"], "needs_human", r["needs_reason"] or "cần người duyệt")
    if st.get("review_mode") == "review-all":
        for r in posts["rows"]:
            if r["status"] == "approved":
                put(r["id"], "review-all", "chế độ review-all: chờ anh duyệt trước khi đăng")
    rows_by_id = {r["id"]: r for r in posts["rows"]}
    pending = []
    for pid in order:
        p = pend[pid]
        r = rows_by_id.get(pid) or {}
        p.update({"channel": r.get("channel"), "format": r.get("format"), "topic": r.get("topic"), "status": r.get("status"),
                  "kind": "community" if pid in cids and pid not in rows_by_id else ("video" if pid.startswith("V-") else
                                                                                         "asset" if pid.startswith("A-") else "post")})
        pending.append(p)
    name = (st.get("app") or "").split("·")[0].strip() or a["slug"]
    core = {"slug": a["slug"], "name": name, "dir": hq.rel(d), "stage": a.get("stage"), "state": st, "queue": queue,
            "pending": pending, "posts": posts, "channels": channels, "community_queue": len(cids),
            "human": [{"text": t[:600]} for t in _bullets(_section(secs, "Việc người thật"))],
            "approved_unscheduled": sum(1 for r in posts["rows"] if r["status"] == "approved"),
            "channels_connected": sum(1 for c in channels if c["connected"])}
    if full:
        for p in pending:
            md_path = find_md(m, p["id"])
            md_text = _read(md_path, 512 * 1024) if md_path else (queue_block(m, p["id"]) if p["id"] in cids else None)
            rels = find_media(hq, m, p["id"], md_text, md_path)
            items = media_items(a["slug"], rels)
            img = next((x for x in items if x["kind"] == "image"), None)
            vid = next((x for x in items if x["kind"] == "video"), None)
            p["preview"] = {"image": img["url"] if img else None, "video": vid["url"] if vid else None,
                            "excerpt": _excerpt(md_text), "media": len(items)}
        core.update({"calendar": read_calendar(hq, m), "metrics": read_metrics(hq, m),
                     "weekly": read_head(m, "WEEKLY_REPORT.md", 40, hq.root), "feedback": read_feedback(hq, m),
                     "blockers": read_blockers(hq, m)})
    if len(_CACHE) > 64:
        _CACHE.clear()
    _CACHE[ck] = (key, core)
    return core


def jobs_of(hq, slug, now):
    out = []
    maxh = hq.max_hours() if hasattr(hq, "max_hours") else 12
    for n in (slug + ".mkt", slug + ".mkttick"):
        info = hq.job_info(n, now, maxh)
        if info:
            out.append({k: info.get(k) for k in ("name", "status", "exit", "start", "end", "elapsed_s", "log", "prompt")})
    return out


# ---------------------------------------------------------------- GET
def api_list(hq, q, path):
    now = hq.now()
    apps = []
    for a, d, m in mkt_apps(hq):
        x = dict(app_core(hq, a, d, m, True))
        x["jobs"] = jobs_of(hq, a["slug"], now)
        x["running"] = next((j["name"] for j in x["jobs"] if j["status"] in ("RUNNING", "STALE")), None)
        apps.append(x)
    return 200, {"apps": apps, "now": now}


def post_detail(hq, slug, m, pid):
    md_path = find_md(m, pid)
    md_text = _read(md_path, 512 * 1024) if md_path else None
    rel = os.path.relpath(md_path, hq.root) if md_path else None
    if md_text is None and pid in community_ids(m):
        md_text = queue_block(m, pid)
        rel = os.path.relpath(os.path.join(m, "community", "QUEUE.md"), hq.root)
    rels = find_media(hq, m, pid, md_text, md_path)
    row = next((r for r in read_posts(hq, m)["rows"] if r["id"] == pid), None)
    if md_text is None and not rels and row is None:
        return None
    return {"id": pid, "path": rel, "md": md_text or "", "media": media_items(slug, rels), "row": row}


def _json(hq, obj, code=200):
    body = json.dumps(hq.masker.obj(obj), ensure_ascii=False).encode("utf-8")
    return code, body, "application/json; charset=utf-8", None


SUB_RE = re.compile(r"^/api/mkt/([a-z0-9][a-z0-9-]*)/(?:(post)/([A-Z]{1,3}-\d+)|(media)|(file))$")


def api_sub(hq, q, path, headers):
    mm = SUB_RE.match(path)
    if not mm:
        return 404, None, None, None
    found = find_app(hq, mm.group(1))
    if not found:
        return 404, None, None, None
    a, d, m = found
    if mm.group(2):
        det = post_detail(hq, a["slug"], m, mm.group(3))
        return _json(hq, det) if det else (404, None, None, None)
    if mm.group(4):
        rel = q.get("path") or ""
        p = hq.safe_path(m, rel, MEDIA_EXTS)
        if not p:
            return 404, None, None, None
        ext = os.path.splitext(p)[1].lower()
        return 200, p, CTYPE.get(ext) or mimetypes.guess_type(p)[0] or "application/octet-stream", None
    name = q.get("name") or ""
    if name not in FILES:
        return 404, None, None, None
    p = os.path.join(m, FILES[name])
    t = _read(p, 400 * 1024) if os.path.isfile(p) else None
    if t is None:
        return 404, None, None, None
    return _json(hq, {"name": name, "path": os.path.relpath(p, hq.root), "md": t})


# ---------------------------------------------------------------- summary, hành động
def summary(hq, now):
    apps, tq, tu, tc = [], 0, 0, 0
    for a, d, m in mkt_apps(hq):
        c = app_core(hq, a, d, m, False)
        n = len(c["pending"])
        tq += n
        tu += c["approved_unscheduled"]
        tc += c["channels_connected"]
        apps.append({"slug": a["slug"], "name": c["name"], "status": c["state"]["status"], "phase": c["state"]["phase"],
                     "queue": n, "approved_unscheduled": c["approved_unscheduled"], "channels_connected": c["channels_connected"]})
    if not apps:
        return {}
    return {"queue": tq, "approved_unscheduled": tu, "channels_connected": tc, "apps": apps}


def _text(v, field, required, n=1000):
    if v is None or v == "":
        if required:
            raise ValueError("thiếu %s" % field)
        return ""
    if not isinstance(v, str):
        raise ValueError("%s phải là chuỗi" % field)
    s = re.sub(r"\s+", " ", re.sub(r"[\x00-\x1f\x7f]", " ", v)).strip()
    if required and not s:
        raise ValueError("thiếu %s" % field)
    if len(s) > n:
        raise ValueError("%s dài quá %d ký tự" % (field, n))
    return s


def validate(body):
    if not isinstance(body, dict):
        raise ValueError("thân phải là JSON object")
    slug, op = body.get("slug"), body.get("op")
    if not isinstance(slug, str) or not SLUG_RE.match(slug):
        raise ValueError("slug sai")
    if op not in OPS:
        raise ValueError("op sai (%s)" % "|".join(OPS))
    ids = body.get("ids") or []
    if isinstance(ids, str):
        ids = ids.replace(",", " ").split()
    if not isinstance(ids, list) or len(ids) > 30 or not all(isinstance(i, str) and ID_RE.match(i) for i in ids):
        raise ValueError("ids sai (tối đa 30, mẫu P-001)")
    ids = list(dict.fromkeys(ids))
    args = ["mkt", slug, op]
    if op == "approve":
        if not ids:
            raise ValueError("thiếu ids")
        args += ids
    elif op == "reject":
        if len(ids) != 1:
            raise ValueError("reject nhận đúng một ID")
        args += [ids[0], "--", _text(body.get("text"), "lý do", True)]
    elif op in VALUES:
        v = body.get("value")
        if v not in VALUES[op]:
            raise ValueError("value sai (%s)" % "|".join(VALUES[op]))
        args.append(v)
    elif op == "focus":
        args += ["--", _text(body.get("text"), "chủ đề", True)]
    s = " ".join(args[1:])
    return args, s


def register(reg):
    reg.tab("mkt", "Marketing", 30)
    reg.get("/api/mkt", api_list)
    reg.raw_prefix("/api/mkt/", api_sub)
    reg.action("mkt", validate, heavy=lambda b: b.get("op") in HEAVY_OPS)
    reg.summary(summary)

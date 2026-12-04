"""Trụ sở điều khiển — mảng Ý tưởng (docs/hq/CONTROL-SPEC.md §3).

Đọc thẻ ý tưởng của mọi lab izi-scout (<lab>/scout/IDEAS.md, ideas/, handoff/, reviews/, PAINS.md, SIGNALS.md,
STATE.md, CONFIG.md) và khai báo:
  GET /api/ideas                 danh sách thẻ + lọc + facets + dải lab
  GET /api/idea/<lab>/<IDEA-x>   chi tiết một thẻ
  GET /api/idea-file?path=       file .md trong <lab>/scout/{ideas,handoff,reviews}/
  action scout, idea             → company.sh scout … / idea … (cs-ideas.sh)
  summary ideas, tab ideas "Ý tưởng"
Chỉ dùng tiện ích của HQ (hq.md_tables, md_sections, read_masked, safe_path, labs, cfg, job_info, team_state,
inbox_blocks, resolve_refs, now) + stdlib. Không ghi file nào."""
import os
import re
import threading
import unicodedata

LAB_RE = re.compile(r"^lab(-[a-z0-9-]+)?$")
ID_RE = re.compile(r"^IDEA-\d+$")
REF_RE = re.compile(r"^(lab(?:-[a-z0-9-]+)?):(IDEA-\d+)$")
TRACKS = ("sub", "ads", "vn")
OPS = ("approve", "park", "kill", "revive")
APPROVED = {"approved", "handed-off", "building", "live", "scaled", "iterating"}
CAN_PARK = {"draft", "scored", "validated"}
CAN_KILL = {"draft", "scored", "validated", "parked"}
CAN_REVIVE = {"parked", "killed"}
COUNT_KEYS = ("killed", "parked", "scored", "validated", "approved", "handed-off")
FACETS = ("lab", "track", "verdict", "status", "round")
COLS = {"id": "ID", "name": "Tên", "track": "Track", "niche": "Ngách", "score": "Điểm", "verdict": "Verdict",
        "status": "Trạng thái", "round": "Vòng"}
HANDOFF_ORDER = ("REQUIREMENTS.md", "MARKETING_BRIEF.md", "REVIEW.md")
PAIN_MAX, VALID_MAX, FILE_MAX, SECTION_MAX = 3000, 20000, 200 * 1024, 30000

_cache = {}
_lock = threading.Lock()


# ---------------------------------------------------------------- tiện ích nhỏ
def _read(path, limit=4 * 1024 * 1024):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read(limit)
    except Exception:
        return None


def _cached(path, parse):
    """parse(text) theo (đường dẫn, mtime, cỡ) — PAINS.md/SIGNALS.md của lab lớn, đọc một lần."""
    try:
        st = os.stat(path)
    except Exception:
        return None
    key = (path, parse.__name__)
    sig = (st.st_mtime, st.st_size)
    with _lock:
        hit = _cache.get(key)
    if hit and hit[0] == sig:
        return hit[1]
    text = _read(path, 16 * 1024 * 1024)
    if text is None:
        return None
    val = parse(text)
    with _lock:
        if len(_cache) > 256:
            _cache.clear()
        _cache[key] = (sig, val)
    return val


def fold(s):
    """Chữ thường, bỏ dấu tiếng Việt (đ → d) để tìm."""
    s = unicodedata.normalize("NFD", str(s or "").lower().replace("đ", "d"))
    return "".join(ch for ch in s if unicodedata.category(ch) != "Mn")


def first_int(s):
    m = re.match(r"^\s*\**\s*(\d+)", str(s or ""))
    return int(m.group(1)) if m else None


def word(s, upper=False):
    m = re.match(r"^[\s*`~]*([^\s(*`~,;:]+)", str(s or ""))
    w = m.group(1) if m else ""
    return w.upper() if upper else w.lower()


def split_tracks(s):
    return [t for t in re.split(r"[\s,;/|]+", str(s or "").lower()) if t]


def kv(lines, key):
    """`KEY: giá trị` ở phần đầu file (trước ## đầu tiên), bỏ chú thích `(…)` cuối khi giá trị chỉ là chú thích."""
    for ln in lines:
        if ln.startswith("## "):
            break
        if ln.startswith(key + ":"):
            v = ln[len(key) + 1:].strip()
            return "" if re.match(r"^\(.*\)$", v) else v
    return None


def max_hours(hq):
    v = first_int(hq.cfg("MAX_JOB_HOURS", "12"))
    return v if v else 12


def lab_dir(hq, lab):
    return os.path.join(hq.root, lab, "scout")


def _rel(hq, p):
    return os.path.relpath(p, hq.root).replace(os.sep, "/")


# ---------------------------------------------------------------- đọc IDEAS.md và lab
def lab_rows(hq, lab):
    """Hàng IDEAS.md của lab → [dict]; bảng đầu tiên có cột ID; ô thiếu → None."""
    tables = hq.md_tables(os.path.join(lab_dir(hq, lab), "IDEAS.md")) or []
    out = []
    for t in tables:
        if "ID" not in t["header"]:
            continue
        for r in t["rows"]:
            iid = (r.get("ID") or "").strip()
            if not ID_RE.match(iid):
                continue
            g = lambda k: (r.get(COLS[k]) or "").strip() or None
            rnd = g("round")
            out.append({"ref": "%s:%s" % (lab, iid), "lab": lab, "id": iid, "name": g("name"), "track": (g("track") or "").lower() or None,
                        "niche": g("niche"), "score": first_int(g("score")), "verdict": word(g("verdict"), True) or None,
                        "status": word(g("status")) or None, "round": rnd.split()[0] if rnd else None, "round_raw": rnd})
        break
    return out


def card_path(hq, lab, iid):
    d = os.path.join(lab_dir(hq, lab), "ideas")
    try:
        names = sorted(os.listdir(d))
    except Exception:
        return None
    for n in names:
        if n == iid + ".md" or (n.startswith(iid + "-") and n.endswith(".md")):
            return os.path.join(d, n)
    return None


def lab_files(hq, lab):
    """(tên thẻ có trong ideas/, ID có VALIDATION, ID có bàn giao) — một lần listdir mỗi lab."""
    sd = lab_dir(hq, lab)
    cards, valid, hand = set(), set(), set()
    try:
        for n in os.listdir(os.path.join(sd, "ideas")):
            m = re.match(r"^(IDEA-\d+)(?:-.*)?\.md$", n)
            if m:
                cards.add(m.group(1))
    except Exception:
        pass
    try:
        for n in os.listdir(os.path.join(sd, "handoff")):
            if not ID_RE.match(n):
                continue
            p = os.path.join(sd, "handoff", n)
            if os.path.isfile(os.path.join(p, "VALIDATION.md")):
                valid.add(n)
            if os.path.isfile(os.path.join(p, "REQUIREMENTS.md")) or os.path.isfile(os.path.join(p, "MARKETING_BRIEF.md")):
                hand.add(n)
    except Exception:
        pass
    return cards, valid, hand


def inbox_open_blocks(hq):
    """Mục `### <mã> [MỞ] …` của company/INBOX.md → [(mã, chữ của cả khối)]."""
    out, cur = [], None
    for ln in (_read(os.path.join(hq.root, "company", "INBOX.md"), 2 * 1024 * 1024) or "").splitlines():
        m = re.match(r"^### ([A-Z][A-Z0-9]*-\d+) \[(.*?)\]\s*(.*)$", ln)
        if m:
            cur = [m.group(1), [m.group(3)]] if m.group(2).strip() == "MỞ" else None
            if cur:
                out.append(cur)
            continue
        if re.match(r"^#{1,3} ", ln):
            cur = None
            continue
        if cur is not None:
            cur[1].append(ln)
    return [(i, "\n".join(lines)) for i, lines in out]


def inbox_map(hq):
    """ref → mã mục [MỞ] của INBOX nhắc thẻ đó (G1 trước, rồi mục khác) — resolve_refs của lõi."""
    out = {}
    labs = hq.labs()
    blocks = sorted(inbox_open_blocks(hq), key=lambda b: 0 if b[0].startswith("G1-") else 1)
    for bid, text in blocks:
        try:
            refs = hq.resolve_refs(text, labs)
        except Exception:
            refs = []
        for r in refs:
            out.setdefault(r, bid)
    return out


def job_brief(hq, lab, now):
    """Việc <lab>.scout / <lab>.spec: cái đang chạy, không thì cái mới nhất."""
    best = None
    for kind in ("scout", "spec"):
        j = hq.job_info("%s.%s" % (lab, kind), now, max_hours(hq))
        if not j:
            continue
        d = {"name": j["name"], "status": j["status"], "exit": j["exit"], "start": j["start"], "end": j["end"]}
        if j["status"] != "EXITED":
            return d
        if best is None or (d["start"] or 0) > (best["start"] or 0):
            best = d
    return best


def busy_job(hq, lab, now):
    for kind in ("scout", "spec"):
        j = hq.job_info("%s.%s" % (lab, kind), now, max_hours(hq))
        if j and j["status"] != "EXITED":
            return j["name"]
    return None


def lab_info(hq, lab, rows, now):
    st = hq.team_state(os.path.join(lab_dir(hq, lab), "STATE.md")) or {}
    f = st.get("fields") or {}
    cfg_lines = (_read(os.path.join(lab_dir(hq, lab), "CONFIG.md"), 256 * 1024) or "").splitlines()
    track = kv(cfg_lines, "TRACK") or None
    if track:
        track = re.sub(r"\s+\(.*$", "", track).strip() or None
    tracks = split_tracks(track)
    counts = {k: 0 for k in COUNT_KEYS}
    rounds = set()
    for r in rows:
        if r["status"]:
            counts[r["status"]] = counts.get(r["status"], 0) + 1
        if r["round"]:
            rounds.add(r["round"])
    config = {}
    for k in ("NGÁCH ƯU TIÊN", "LOẠI THÊM", "THỊ TRƯỜNG"):
        v = kv(cfg_lines, k)
        if v is not None:
            config[k] = v
    return {"name": lab, "track": tracks[0] if tracks else None, "tracks": tracks, "status": st.get("status"),
            "step": f.get("BƯỚC") or f.get("Bước"), "round_now": f.get("VÒNG") or f.get("Vòng"), "reason": st.get("reason"),
            "todo": st.get("todo"), "last_log": st.get("last_log"),
            "last_round": max(rounds) if rounds else None, "rounds": len(rounds), "total": len(rows), "counts": counts,
            "job": job_brief(hq, lab, now), "config": config}


def all_items(hq):
    items = []
    inbox = inbox_map(hq)
    for lab in hq.labs():
        rows = lab_rows(hq, lab)
        cards, valid, hand = lab_files(hq, lab)
        for r in rows:
            r = dict(r)
            r.update({"has_card": r["id"] in cards, "has_validation": r["id"] in valid, "has_handoff": r["id"] in hand,
                      "in_inbox": inbox.get(r["ref"])})
            items.append(r)
    return items


def tracks_enabled(hq):
    return split_tracks(hq.cfg("TRACK", "") or "")


# ---------------------------------------------------------------- GET /api/ideas
def _match(it, k, v):
    if v in (None, ""):
        return True
    x = it.get(k)
    if k == "verdict":
        return (x or "") == str(v).upper()
    if k in ("status", "track"):
        return (x or "") == str(v).lower()
    return (x or "") == str(v)


def _id_num(it):
    m = re.search(r"(\d+)$", it["id"])
    return int(m.group(1)) if m else 0


def api_ideas(hq, q, path):
    now = hq.now()
    items = all_items(hq)
    want = {k: (q.get(k) or "").strip() for k in FACETS}
    hide = {x for x in re.split(r"[\s,]+", (q.get("hide") or "").lower()) if x}
    needle = fold(q.get("q") or "").strip()

    def ok_q(it):
        if not needle:
            return True
        hay = fold(" ".join(str(it.get(k) or "") for k in ("name", "niche", "id", "ref")))
        return all(w in hay for w in needle.split())

    base = [it for it in items if ok_q(it)]

    def passes(it, skip=None):
        for k in FACETS:
            if k != skip and not _match(it, k, want[k]):
                return False
        if skip != "status" and hide and (it.get("status") or "") in hide:
            return False
        return True

    facets = {}
    for k in FACETS:
        c = {}
        for it in base:
            if passes(it, k):
                v = it.get(k) or "—"
                c[v] = c.get(v, 0) + 1
        facets[k] = dict(sorted(c.items(), key=lambda kv_: (-kv_[1], kv_[0])))
    res = [it for it in base if passes(it)]
    sort = (q.get("sort") or "-score").strip()
    desc = sort.startswith("-")
    key = sort.lstrip("-")
    if key == "id":
        res.sort(key=lambda it: (_id_num(it), it["lab"]), reverse=desc)
    elif key == "round":
        res.sort(key=lambda it: (it.get("round") or "", _id_num(it)), reverse=desc)
    elif key == "name":
        res.sort(key=lambda it: fold(it.get("name") or ""), reverse=desc)
    else:   # score: thẻ không điểm luôn ở cuối
        res.sort(key=lambda it: (it["lab"], _id_num(it)))
        res.sort(key=lambda it: (it.get("score") is None, -(it.get("score") or 0) if desc else (it.get("score") or 0)))
    try:
        limit = max(1, min(1000, int(q.get("limit") or 200)))
        offset = max(0, int(q.get("offset") or 0))
    except ValueError:
        return 400, "limit/offset sai"
    rows_by_lab = {}
    for it in items:
        rows_by_lab.setdefault(it["lab"], []).append(it)
    labs = [lab_info(hq, lab, rows_by_lab.get(lab, []), now) for lab in hq.labs()]
    return 200, {"total": len(res), "items": res[offset:offset + limit], "facets": facets, "labs": labs,
                 "tracks_enabled": tracks_enabled(hq), "sort": sort}


# ---------------------------------------------------------------- GET /api/idea/<lab>/<ID>
def parse_pains(text):
    out, cur = {}, None
    for ln in text.splitlines():
        m = re.match(r"^###\s+(P-\d+)\b\s*[·:\-—]*\s*(.*)$", ln)
        if m:
            cur = m.group(1)
            if cur in out:   # trùng mã: giữ khối đầu
                cur = None
                continue
            out[cur] = {"id": cur, "title": m.group(2).strip() or None, "lines": [ln]}
            continue
        if ln.startswith("## ") or ln.startswith("### "):
            cur = None
            continue
        if cur:
            out[cur]["lines"].append(ln)
    return {k: {"id": v["id"], "title": v["title"], "md": "\n".join(v["lines"]).strip()} for k, v in out.items()}


def parse_signals(text):
    out = {}
    header = None
    for ln in text.splitlines():
        s = ln.strip()
        if not s.startswith("|"):
            header = None
            continue
        cells = [c.strip() for c in s.strip("|").split("|")]
        if all(re.match(r"^:?-+:?$", c or "-") for c in cells):
            continue
        if header is None and not re.match(r"^S-\d+$", cells[0] if cells else ""):
            header = cells
            continue
        sid = cells[0] if cells else ""
        if re.match(r"^S-\d+$", sid) and sid not in out:
            row = {header[i]: cells[i] for i in range(min(len(header or []), len(cells)))} if header else None
            out[sid] = {"id": sid, "line": s, "row": row}
    # dòng không phải bảng nhưng có mã (vd `- S-031 …`)
    for ln in text.splitlines():
        m = re.match(r"^\s*[-*]\s+\**(S-\d+)\b", ln)
        if m and m.group(1) not in out:
            out[m.group(1)] = {"id": m.group(1), "line": ln.strip(), "row": None}
    return out


def mentions(text, prefix):
    """Mọi mã P-xxx / S-xxx nhắc trong text, theo thứ tự xuất hiện; `S-001..S-004` mở thành dải (tối đa 20)."""
    seen = []
    for m in re.finditer(r"(?<![\w-])%s-(\d+)(?:\s*(?:\.\.|–|—)\s*(?:%s-)?(\d+))?" % (prefix, prefix), text):
        a = int(m.group(1))
        width = len(m.group(1))
        b = int(m.group(2)) if m.group(2) else a
        for n in (range(a, min(b, a + 19) + 1) if b >= a else [a]):
            k = "%s-%0*d" % (prefix, width, n)
            if k not in seen:
                seen.append(k)
    return seen


PART_RE = re.compile(r"^[-*]?\s*(.+?)\s*[:·]\s*(\d+)\s*/\s*(\d+)")


def score_parts(body):
    """Mục Chấm điểm → [{"name","score","max","why"}]: dòng `- Nhu cầu: 14/20` hoặc hàng bảng `| 1 Nỗi đau | 25/25 | lý do |`.
    Thẻ chấm lại nhiều lần (### Chấm lại …) → lấy khối cuối. Có bảng thì chỉ lấy bảng (dòng văn xuôi kiểu `…: 3/5 app` không tính);
    dòng gạch đầu chỉ tính khi tên ngắn (≤60 ký tự)."""
    tbl = _score_blocks(body, True)
    if tbl:
        return tbl[-1]
    lst = _score_blocks(body, False)
    return lst[-1] if lst else []


def _score_blocks(body, tables):
    blocks, cur = [], []
    for ln in (body or "").splitlines():
        s = ln.strip()
        part = None
        if s.startswith("|"):
            cells = [c.strip() for c in s.strip("|").split("|")]
            if len(cells) >= 2:
                # `25/25`, `8/20 (cũ 10)`, bảng chấm lại `3 → 5/20` (lấy điểm mới)
                cell = re.split(r"→|->", cells[1])[-1].strip()
                m = re.match(r"^\**(\d+)\s*/\s*(\d+)", cell)
                mx = re.search(r"\((\d+)\)\s*$", cells[0])   # `| 1 Nỗi đau (25) | 15 | … |`
                if not m and mx and re.match(r"^\**\d+\**$", cell):
                    m = re.match(r"^\**(\d+)()", cell)
                    cells[0] = cells[0][:mx.start()].strip()
                if m:
                    part = {"name": re.sub(r"^\d+[.)]?\s+", "", cells[0]).replace("**", "").strip(), "score": int(m.group(1)),
                            "max": int(m.group(2) or mx.group(1)), "why": (cells[2][:400] if len(cells) > 2 and cells[2] else None)}
            if part is None or not tables:
                part = None
                continue
        elif s:   # dòng văn xuôi: kết thúc khối (chế độ bảng) hoặc thử dạng `- Tên: a/b`
            m = None if tables else PART_RE.match(s.replace("**", ""))
            if m and len(m.group(1)) <= 60 and not re.match(r"^(tổng|total)\b", m.group(1).strip().lower()):
                part = {"name": re.sub(r"^\d+[.)]?\s+", "", m.group(1)).strip(), "score": int(m.group(2)), "max": int(m.group(3)), "why": None}
        else:
            continue
        if part:
            cur.append(part)
        elif cur:
            blocks.append(cur)
            cur = []
    if cur:
        blocks.append(cur)
    return blocks


def card_summary(text, sections):
    """(một câu, lý do mạnh nhất để KHÔNG làm — lần chấm cuối)."""
    pitch = against = None
    for title, body in sections:
        if title and title.lower().startswith("một câu"):
            pitch = next((x.strip() for x in body.split("\n\n") if x.strip()), None)
            break
    if pitch is None:
        for ln in text.splitlines():
            s = re.sub(r"^[-*>\s]*", "", ln).replace("**", "").strip()
            if s.lower().startswith("một câu:") and s.split(":", 1)[1].strip():
                pitch = s.split(":", 1)[1].strip()
                break
    for ln in text.splitlines():
        s = re.sub(r"^[-*>\s]*", "", ln).replace("**", "").strip()
        if s.lower().startswith("lý do mạnh nhất") and ":" in s and s.split(":", 1)[1].strip():
            against = s.split(":", 1)[1].strip()   # lấy dòng cuối (chấm lại ghi sau)
    if against is None:
        for title, body in sections:
            if title and ("không làm" in title.lower() or "lý do mạnh nhất" in title.lower()):
                against = next((x.strip() for x in body.split("\n\n") if x.strip()), None)
    return pitch, against


def card_log(sections):
    out = []
    for title, body in sections:
        if not title or not title.lower().startswith("nhật ký"):
            continue
        for ln in body.splitlines():
            if not ln.startswith("- "):
                continue
            s = ln[2:].strip()
            m = re.match(r"^(\d{4}-\d{2}-\d{2})(?:\s+\d{1,2}:\d{2})?\s+(.*)$", s)
            date, rest = (m.group(1), m.group(2)) if m else (None, s)
            m2 = re.match(r"^([^:]{1,60}?):\s+(.*)$", rest)
            who, what = (m2.group(1).strip(), m2.group(2).strip()) if m2 else (None, rest)
            out.append({"date": date, "who": who, "what": what, "src": "thẻ"})
    return out


def decisions_for(hq, ref, iid, labs):
    tables = hq.md_tables(os.path.join(hq.root, "company", "DECISIONS.md")) or []
    out = []
    rx = re.compile(r"(?<![\w-])%s(?!\d)" % re.escape(iid))
    for t in tables[:1]:
        for r in t["rows"]:
            what = " — ".join(x for x in ((r.get("Quyết định") or "").strip(), (r.get("Lý do") or "").strip()) if x)
            text = " ".join(str(v or "") for v in r.values())
            if not rx.search(text):
                continue
            try:
                refs = hq.resolve_refs(text, labs)
            except Exception:
                refs = []
            if refs and ref not in refs:
                continue
            app = (r.get("App") or "").strip()
            if app in labs and app != ref.split(":", 1)[0] and ref not in text:   # dòng của lab khác cùng mã thẻ
                continue
            out.append({"date": (r.get("Ngày") or "").strip() or None, "who": (r.get("Ai") or "").strip() or None, "what": what, "src": "DECISIONS"})
    return out


def actions_for(status, busy):
    st = status or ""
    a = {"approve": st not in APPROVED, "park": st in CAN_PARK, "kill": st in CAN_KILL, "revive": st in CAN_REVIVE,
         "busy": ("%s đang chạy" % busy) if busy else None}
    if busy:
        a.update({"park": False, "kill": False, "revive": False})
    return a


def api_idea(hq, q, path):
    rest = path[len("/api/idea/"):].strip("/").split("/")
    if len(rest) != 2 or not LAB_RE.match(rest[0]) or not ID_RE.match(rest[1]):
        return 404, "không có thẻ"
    lab, iid = rest
    labs = hq.labs()
    if lab not in labs:
        return 404, "không có lab %s" % lab
    ref = "%s:%s" % (lab, iid)
    row = next((r for r in lab_rows(hq, lab) if r["id"] == iid), None)
    cp = card_path(hq, lab, iid)
    if row is None and cp is None:
        return 404, "không có thẻ %s" % ref
    now = hq.now()
    sd = lab_dir(hq, lab)
    cards, valid, hand = lab_files(hq, lab)
    item = dict(row or {"ref": ref, "lab": lab, "id": iid, "name": None, "track": None, "niche": None, "score": None,
                        "verdict": None, "status": None, "round": None, "round_raw": None})
    item.update({"has_card": cp is not None, "has_validation": iid in valid, "has_handoff": iid in hand,
                 "in_inbox": inbox_map(hq).get(ref)})
    card = None
    parts, pains, signals, log = [], [], [], []
    pitch = against = None
    if cp:
        text = hq.read_masked(cp, 1024 * 1024) or ""
        secs = hq.md_sections(text)
        head = next((b for t, b in secs if t is None), "")
        title = None
        meta = []
        for ln in head.splitlines():
            s = ln.strip()
            if not s:
                continue
            if s.startswith("# ") and title is None:
                title = s[2:].strip()
                continue
            if re.match(r"^[^\s:]{1,20}( [^\s:]{1,20}){0,3}:\s", s) and not s.lower().startswith("một câu"):
                meta.append(s)
        sections = [{"title": t, "md": (b if len(b) <= SECTION_MAX else b[:SECTION_MAX] + "\n…(cắt bớt)")} for t, b in secs if t is not None]
        card = {"path": _rel(hq, cp), "title": title, "meta": "\n".join(meta) or None, "sections": sections}
        for t, b in secs:
            if t and t.lower().startswith("chấm điểm"):
                parts = score_parts(b)
        pitch, against = card_summary(text, secs)
        log = card_log(secs)
        pmap = _cached(os.path.join(sd, "PAINS.md"), parse_pains) or {}
        for pid in mentions(text, "P")[:30]:
            p = pmap.get(pid)
            if p:
                md = p["md"] if len(p["md"]) <= PAIN_MAX else p["md"][:PAIN_MAX] + "\n…(cắt bớt)"
                pains.append({"id": pid, "title": p["title"], "md": hq.masker.text(md)})
        smap = _cached(os.path.join(sd, "SIGNALS.md"), parse_signals) or {}
        for sid in mentions(text, "S")[:40]:
            s = smap.get(sid)
            if s:
                signals.append({"id": sid, "line": hq.masker.text(s["line"][:1500]), "row": s["row"]})
    validation = None
    vp = os.path.join(sd, "handoff", iid, "VALIDATION.md")
    if os.path.isfile(vp):
        vt = hq.read_masked(vp, VALID_MAX * 4) or ""
        verdict = None
        for ln in vt.splitlines():
            s = ln.replace("**", "").strip()
            if s.startswith("Kết luận:"):
                verdict = s.split(":", 1)[1].strip() or None
                break
        validation = {"path": _rel(hq, vp), "verdict": verdict, "md": vt[:VALID_MAX] + ("\n…(cắt bớt)" if len(vt) > VALID_MAX else "")}
    handoff = []
    hd = os.path.join(sd, "handoff", iid)
    try:
        names = [n for n in os.listdir(hd) if n.endswith(".md") and not n.startswith(".") and n != "VALIDATION.md"]
    except Exception:
        names = []
    names.sort(key=lambda n: (HANDOFF_ORDER.index(n) if n in HANDOFF_ORDER else 9, n))
    handoff += [{"name": n, "path": _rel(hq, os.path.join(hd, n))} for n in names if os.path.isfile(os.path.join(hd, n))]
    try:
        revs = sorted(n for n in os.listdir(os.path.join(sd, "reviews")) if n.startswith(iid + "-") and n.endswith(".md"))
    except Exception:
        revs = []
    handoff += [{"name": "reviews/" + n, "path": _rel(hq, os.path.join(sd, "reviews", n))} for n in revs]
    history = log + decisions_for(hq, ref, iid, labs)
    history.sort(key=lambda x: x["date"] or "")
    busy = busy_job(hq, lab, now)
    return 200, {"item": item, "pitch": pitch, "against": against, "card": card, "score_parts": parts, "pains": pains,
                 "signals": signals, "validation": validation, "handoff": handoff, "history": history,
                 "actions": actions_for(item.get("status"), busy), "tracks_enabled": tracks_enabled(hq)}


# ---------------------------------------------------------------- GET /api/idea-file?path=
def api_idea_file(hq, q, path):
    rel = q.get("path") or ""
    parts = rel.split("/")
    if len(parts) < 4 or parts[0] not in hq.labs() or parts[1] != "scout" or parts[2] not in ("ideas", "handoff", "reviews"):
        return 404, "không có file"
    p = hq.safe_path(os.path.join(hq.root, parts[0], "scout", parts[2]), "/".join(parts[3:]), ("md",))
    if not p:
        return 404, "không có file"
    try:
        size = os.path.getsize(p)
    except Exception:
        return 404, "không có file"
    text = hq.read_masked(p, FILE_MAX) or ""
    return 200, {"path": rel, "md": text, "truncated": size > FILE_MAX, "size": size}


# ---------------------------------------------------------------- hành động
def _clean(s, n, what):
    if s is None:
        return ""
    if not isinstance(s, str):
        raise ValueError("%s phải là chuỗi" % what)
    s = s.replace("\r\n", "\n").replace("\r", "\n").replace("\n", " ")
    s = "".join(ch for ch in s if not (ord(ch) < 32 or 127 <= ord(ch) < 160)).strip()
    if len(s) > n:
        raise ValueError("%s dài quá %d ký tự" % (what, n))
    return s


def _bool(body, k):
    v = body.get(k, False)
    if not isinstance(v, bool):
        raise ValueError("%s phải là true/false" % k)
    return v


def validate_scout(body):
    t = body.get("target")
    if not isinstance(t, str) or not (t in TRACKS or LAB_RE.match(t)):
        raise ValueError("target sai (sub|ads|vn hoặc tên lab)")
    quick, auto = _bool(body, "quick"), _bool(body, "auto")
    niche = _clean(body.get("niche"), 200, "ngách").replace('"', "")
    args = ["scout", t] + (["quick"] if quick else []) + (["auto"] if auto else [])
    if niche:
        args += ["--", niche]
    return args, " ".join(args[1:])


def validate_idea(body):
    op, ref = body.get("op"), body.get("ref")
    if op not in OPS:
        raise ValueError("op sai (approve|park|kill|revive)")
    if not isinstance(ref, str) or not REF_RE.match(ref):
        raise ValueError("ref sai (mẫu lab-ads:IDEA-007)")
    note = _clean(body.get("note"), 500, "ghi chú")
    force, excl = _bool(body, "force"), _bool(body, "exclude_niche")
    if op == "kill" and not note:
        raise ValueError("loại thẻ cần lý do")
    args = ["idea", op, ref] + (["--force"] if force and op == "approve" else []) + (["--exclude-niche"] if excl and op in ("park", "kill") else [])
    if note:
        args += ["--", note]
    return args, " ".join(args[1:])


# ---------------------------------------------------------------- tóm tắt cho /api/state
def summary(hq, now):
    worth = total = 0
    running = []
    for lab in hq.labs():
        for r in lab_rows(hq, lab):
            total += 1
            st = r["status"] or ""
            if (r["verdict"] == "KEEP" or st == "validated") and st not in APPROVED and st not in ("parked", "killed"):
                worth += 1
        for kind in ("scout", "spec"):
            j = hq.job_info("%s.%s" % (lab, kind), now, max_hours(hq))
            if j and j["status"] != "EXITED":
                running.append(j["name"])
    return {"worth": worth, "total": total, "running": running}


def register(reg):
    reg.get("/api/ideas", api_ideas)
    reg.get("/api/idea-file", api_idea_file)
    reg.get_prefix("/api/idea/", api_idea)
    reg.action("scout", validate_scout, heavy=True)
    reg.action("idea", validate_idea, heavy=False)   # approve là nặng theo SPEC — lõi chưa cho đặt "nặng" theo op
    reg.summary(summary)
    reg.tab("ideas", "Ý tưởng", 10)

"""Trụ sở điều khiển — mảng Dev (docs/hq/CONTROL-SPEC.md §4).

Đọc qa/ của izi-team (BUGS.md, FEATURES.md, STATE.md, BLOCKERS.md, STORE.md, bugs/, features/, release/) và handoff/{OPS,INFRA}.md
của từng app trong PORTFOLIO; hành động `team` / `devnote` gọi `company.sh team …` (cs-dev.sh). Chỉ dùng tiện ích của HQ + stdlib.

API:
  GET /api/dev                                   mọi app có qa/
  GET /api/dev/<slug>/bug/<BUG-n>                file bug + ảnh bằng chứng
  GET /api/dev/<slug>/feat/<FEAT-n>              file tính năng
  GET /api/dev/<slug>/file?name=<TÊN>            FINAL_REPORT|STORE|RELEASE_NOTES|BLOCKERS|OPS|INFRA|STORE_REVIEW
  GET /api/dev/<slug>/media?path=<rel trong qa/> file bằng chứng (Range do lõi lo)
Ba đường chi tiết cùng đi qua raw_prefix("/api/dev/"): get_prefix("/api/dev/") của Registry được xét TRƯỚC raw_prefix nên sẽ
che mất …/media; một bộ điều phối raw trả JSON (đã che bí mật) cho chi tiết và đường dẫn file cho media.
"""
import glob
import json
import os
import re
from urllib.parse import quote

SLUG_RE = re.compile(r"^[a-z0-9][a-z0-9-]*$")
BUG_RE = re.compile(r"^BUG-\d+$")
FEAT_RE = re.compile(r"^FEAT-\d+$")
PRI = {"p0": "urgent", "urgent": "urgent", "critical": "urgent", "blocker": "urgent",
       "p1": "high", "high": "high", "p2": "medium", "medium": "medium", "p3": "low", "p4": "low", "low": "low"}
PRIS = ("urgent", "high", "medium", "low")
CLOSED = {"done", "closed", "wontfix", "cannot_reproduce", "duplicate"}
STORE_WORDS = ("WAITING_FOR_REVIEW", "IN_REVIEW", "PENDING_DEVELOPER_RELEASE", "READY_FOR_SALE", "REJECTED")
STORE_RE = re.compile(r"(?<![A-Z_])(" + "|".join(STORE_WORDS) + r")(?![A-Z_])")
FILES = {"FINAL_REPORT": "qa/FINAL_REPORT.md", "STORE": "qa/STORE.md", "RELEASE_NOTES": "qa/release/RELEASE_NOTES.md",
         "BLOCKERS": "qa/BLOCKERS.md", "OPS": "handoff/OPS.md", "INFRA": "handoff/INFRA.md", "STORE_REVIEW": "qa/STORE_REVIEW.md"}
IMG_EXT = ("png", "jpg", "jpeg", "webp", "gif")
MEDIA_EXT = ("png", "jpg", "jpeg", "webp", "gif", "mp4", "webm", "txt", "log")
IMG_MD_RE = re.compile(r"!\[[^\]]*\]\(\s*<?([^)\s>]+)>?(?:\s+\"[^\"]*\")?\s*\)")
IMG_BARE_RE = re.compile(r"[A-Za-z0-9_./@%+-]+\.(?:png|jpe?g|webp|gif)\b", re.I)
BLOCKER_ID_RE = re.compile(r"\b([A-Z][A-Z0-9]*-[A-Z0-9]+(?:/\d+)?)\b")
BLOCKER_DONE_RE = re.compile(r"đã xong|\bdone\b|✅|resolved|^\s*-\s*\[x\]", re.I)
OPS_DONE = {"xong", "đã có", "bỏ", "done", "ok", "không cần"}
MAX_MD = 200 * 1024
TEXT_LIMIT = 4 * 1024 * 1024


# ---------------------------------------------------------------- tiện ích nhỏ
def _read(path, limit=TEXT_LIMIT):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read(limit)
    except OSError:
        return None


def _kv(text, key):
    """`KEY: giá trị` (đầu dòng, hoặc sau `- ` / giữa các mục `·`) → giá trị đến `·`/cuối dòng; không có → None."""
    m = re.search(r"(?m)(?:^|^-\s+|·\s*)" + re.escape(key) + r":[ \t]*([^·\n]*)", text or "")
    v = m.group(1).strip() if m else ""
    return v or None


def _cut(s, n):
    s = " ".join(str(s or "").split())
    return s if len(s) <= n else s[: n - 1].rstrip() + "…"


def _col(row, *names):
    """Ô theo tên cột (không phân biệt hoa thường, thử nhiều tên); ô rỗng / `-` → None."""
    low = {str(k).strip().lower(): v for k, v in row.items() if k is not None}
    for n in names:
        v = low.get(n.lower())
        if v is not None:
            v = str(v).strip()
            return None if v in ("", "-", "—") else v
    return None


def _rows(hq, path, id_re):
    """Hàng của mọi bảng trong file có cột đầu khớp id_re (BUGS.md / FEATURES.md có thể có nhiều bảng); trùng ID giữ hàng đầu."""
    out, seen = [], set()
    for t in hq.md_tables(path) or []:
        if not t["header"]:
            continue
        first = t["header"][0]
        for r in t["rows"]:
            rid = str(r.get(first) or "").strip().strip("*`")
            if id_re.match(rid) and rid not in seen:
                seen.add(rid)
                out.append((rid, r))
    return out


def norm_pri(cell):
    w = (str(cell or "").strip().strip("*`").split() or [""])[0].lower()
    return PRI.get(w, w or None)


def app_name(d, slug):
    """Tên app: tiêu đề `# …` của CLAUDE.md (bỏ phần sau ` — ` và `(IDEA-n)`), không có thì slug."""
    for ln in (_read(os.path.join(d, "CLAUDE.md"), 4096) or "").splitlines():
        if ln.startswith("# "):
            n = re.split(r"\s+[—–-]\s+", ln[2:].strip(), 1)[0]
            n = re.sub(r"\s*\(IDEA-\d+\)\s*", " ", n).strip()
            return n or slug
    return slug


def dev_apps(hq):
    """[(hàng PORTFOLIO, thư mục tuyệt đối)] cho app có thư mục qa/."""
    out = []
    for a in hq.apps():
        d = hq.abs(a.get("dir")) if a.get("dir") else None
        if d and os.path.isdir(os.path.join(d, "qa")) and SLUG_RE.match(a.get("slug") or ""):
            out.append((a, d))
    return out


def app_by_slug(hq, slug):
    if not isinstance(slug, str) or not SLUG_RE.match(slug):
        return None
    for a, d in dev_apps(hq):
        if a["slug"] == slug:
            return a, d
    return None


# ---------------------------------------------------------------- từng phần của một app
def features(hq, q):
    rows, by_status, by_wave = [], {}, {}
    for fid, r in _rows(hq, os.path.join(q, "FEATURES.md"), FEAT_RE):
        raw = _col(r, "Status", "Trạng thái")
        st = hq.status_word(raw) or None
        wave = _col(r, "Wave", "Đợt") or "-"
        rows.append({"id": fid, "pri": _col(r, "Pri", "Ưu tiên"), "wave": wave, "comp": _col(r, "Comp", "Thành phần"),
                     "status": st, "status_raw": raw, "title": _col(r, "Title", "Tên"),
                     "assignee": _col(r, "Assignee", "Người làm"), "depends": _col(r, "Depends", "Phụ thuộc")})
        by_status[st or "?"] = by_status.get(st or "?", 0) + 1
        if st != "dropped":   # tính năng bỏ khỏi phạm vi không tính vào tổng
            w = by_wave.setdefault(wave, {"merged": 0, "total": 0})
            w["total"] += 1
            w["merged"] += 1 if st == "merged" else 0
    return {"rows": rows, "by_status": by_status, "by_wave": by_wave}


def bugs(hq, q):
    rows, by_status, opn = [], {}, {p: 0 for p in PRIS}
    for bid, r in _rows(hq, os.path.join(q, "BUGS.md"), BUG_RE):
        st = hq.status_word(_col(r, "Status", "Trạng thái")) or None
        pri = norm_pri(_col(r, "Pri", "Priority", "Ưu tiên"))
        is_open = st not in CLOSED
        rows.append({"id": bid, "pri": pri, "type": _col(r, "Type", "Loại"), "comp": _col(r, "Comp", "Component", "Thành phần"),
                     "status": st, "title": _col(r, "Title", "Tên"), "assignee": _col(r, "Assignee", "Người làm"), "open": is_open})
        by_status[st or "?"] = by_status.get(st or "?", 0) + 1
        if is_open and pri in opn:
            opn[pri] += 1
    return {"rows": rows, "open": opn, "by_status": by_status}


def blockers(text):
    """Dòng `- …` (không thụt lề) và hàng bảng (trừ hàng tiêu đề) của BLOCKERS.md."""
    out, in_table = [], False
    for ln in (text or "").splitlines():
        s = ln.rstrip()
        if s.startswith("|"):
            cells = [c.strip() for c in s.strip().strip("|").split("|")]
            if all(re.match(r"^:?-+:?$", c or "-") for c in cells):
                continue
            if not in_table:      # hàng đầu của bảng = tiêu đề
                in_table = True
                continue
            item = " | ".join(c for c in cells if c)
        else:
            in_table = False
            if not s.startswith("- "):
                continue
            item = s[2:].strip()
        if not item:
            continue
        m = BLOCKER_ID_RE.search(item)
        out.append({"id": m.group(1) if m else None, "text": _cut(item, 600),
                    "open": not BLOCKER_DONE_RE.search(item if s.startswith("|") else s)})
    return out


def store(hq, d, q, st_fields):
    text = _read(os.path.join(q, "STORE.md"))
    if text is None:
        return None
    secs = hq.md_sections(text)
    upd = [(t, b) for t, b in secs if t and t.lower().startswith("cập nhật")]
    stat = [(t, b) for t, b in secs if t and t.lower().startswith("trạng thái store")]
    picked = []
    for t, b in (upd[-1:] + stat[-1:]):
        picked.append("## " + t)
        picked += [x for x in b.splitlines() if x.strip()]
    if not picked:   # STORE.md văn bản tự do: phần đầu file
        picked = [x for x in text.splitlines() if x.strip()]
    lines = [hq.masker.text(x)[:400] for x in picked[:40]]
    guess = None
    for x in lines:
        for m in STORE_RE.finditer(x):
            guess = m.group(1)
    dates = re.findall(r"\b(20\d\d-\d\d-\d\d)\b", "\n".join(t or "" for t, _ in secs) + "\n" + text[:600])
    plat = _kv(text, "Nền tảng") or _kv(text, "Nền tảng phát hành") or st_fields.get("PHÁT HÀNH") or None
    return {"platforms": _cut(hq.masker.text(plat), 200) if plat else None, "lines": lines,
            "updated": max(dates) if dates else None, "status_guess": guess}


def handoff(hq, d):
    out = []
    p = os.path.join(d, "handoff", "OPS.md")
    if os.path.isfile(p):
        opn = []
        for t in hq.md_tables(p) or []:
            hd = [x.lower() for x in t["header"]]
            if "trạng thái" not in hd:
                continue
            for r in t["rows"]:
                st = (_col(r, "Trạng thái") or "").strip()
                if not st or st.lower() in OPS_DONE:
                    continue
                code = str(r.get(t["header"][0]) or "").strip()
                note = _col(r, "Ghi chú") or _col(r, "Việc") or ""
                opn.append(_cut("%s %s: %s" % (code, st, note), 240).rstrip(": "))
            break
        out.append({"name": "OPS.md", "open": [hq.masker.text(x) for x in opn]})
    p = os.path.join(d, "handoff", "INFRA.md")
    if os.path.isfile(p):
        opn = []
        for t, b in hq.md_sections(_read(p) or ""):
            tl = (t or "").lower()
            if tl.startswith("thiếu"):
                for ln in b.splitlines():
                    s = ln.strip()
                    if s.startswith("- ") and not re.match(r"^-\s*\(?\s*không\s*\)?\s*$", s, re.I):
                        opn.append(_cut(s[2:], 240))
            elif tl.startswith("cần ceo quyết") and b.strip():
                opn.append(_cut("Cần CEO quyết: " + (_kv(b, "Lý do") or b.strip().splitlines()[0]), 240))
        out.append({"name": "INFRA.md", "open": [hq.masker.text(x) for x in opn]})
    return out


def app_jobs(hq, slug, now):
    out = []
    maxh = hq.max_hours() if hasattr(hq, "max_hours") else 12
    for f in sorted(glob.glob(os.path.join(hq.jobs_dir, glob.escape(slug) + ".*.job"))):
        name = os.path.basename(f)[:-4]
        if name.rsplit(".", 1)[0] != slug:
            continue
        try:
            i = hq.job_info(name, now, maxh)
        except Exception:
            i = None
        if i:
            out.append({"name": name, "kind": i.get("kind"), "status": i.get("status"), "exit": i.get("exit"),
                        "start": i.get("start"), "end": i.get("end")})
    out.sort(key=lambda j: (j["status"] == "EXITED", -(j["end"] or j["start"] or 0)))
    return out


def app_info(hq, a, d, now):
    q = os.path.join(d, "qa")
    st = hq.team_state(os.path.join(q, "STATE.md")) or {"status": None, "fields": {}, "reason": None, "todo": None, "last_log": None}
    fields = st.get("fields") or {}
    state_text = _read(os.path.join(q, "STATE.md"), 64 * 1024) or ""
    claude = _read(os.path.join(d, "CLAUDE.md"), 256 * 1024) or ""
    rn = os.path.join(q, "release", "RELEASE_NOTES.md")
    rn_text = _read(rn, 64 * 1024)
    bl = _read(os.path.join(q, "BLOCKERS.md"))
    return {
        "slug": a["slug"], "name": app_name(d, a["slug"]), "stage": a.get("stage"), "dir": hq.rel(d),
        "release": a.get("release"), "next": a.get("next"),
        "state": {k: st.get(k) for k in ("status", "fields", "reason", "todo", "last_log")},
        "features": features(hq, q),
        "bugs": bugs(hq, q),
        "blockers": blockers(bl) if bl is not None else [],
        "store": store(hq, d, q, fields),
        "release_notes": {"path": hq.rel(rn), "head": "\n".join(rn_text.splitlines()[:20])} if rn_text is not None else None,
        "handoff": handoff(hq, d),
        "final_report": "qa/FINAL_REPORT.md" if os.path.isfile(os.path.join(q, "FINAL_REPORT.md")) else None,
        "store_review": "qa/STORE_REVIEW.md" if os.path.isfile(os.path.join(q, "STORE_REVIEW.md")) else None,
        "jobs": app_jobs(hq, a["slug"], now),
        "mức_fix": fields.get("MỨC FIX") or _kv(claude, "MỨC FIX"),
        "env_mode": _kv(state_text, "ENV_MODE") or _kv(claude, "ENV_MODE"),
    }


# ---------------------------------------------------------------- GET
def get_dev(hq, q, path):
    now = hq.now()
    return 200, {"apps": [app_info(hq, a, d, now) for a, d in dev_apps(hq)]}


def _find_md(base, ident):
    for p in [os.path.join(base, ident + ".md")] + sorted(glob.glob(os.path.join(base, glob.escape(ident) + "-*.md"))):
        if os.path.isfile(p) and not os.path.basename(p).startswith("."):
            return p
    return None


def bug_images(hq, slug, q, text, bid):
    """Ảnh nhắc trong file bug (`![…](x)` hoặc chữ đuôi ảnh) có thật trong qa/ + ảnh trong evidence/<ID>/."""
    rq = os.path.realpath(q)
    cands = IMG_MD_RE.findall(text or "") + IMG_BARE_RE.findall(text or "")
    out, seen = [], set()

    def push(p):
        rel = os.path.relpath(p, rq)
        if rel not in seen and len(out) < 60:
            seen.add(rel)
            out.append({"name": rel, "url": "/api/dev/%s/media?path=%s" % (slug, quote(rel))})

    for c in cands:
        c = c.strip("`'\"<>").split("?")[0].split("#")[0]
        if re.match(r"^[a-z]+://", c, re.I):
            continue
        c = re.sub(r"^\./", "", c)
        for rel in (re.sub(r"^qa/", "", c), os.path.normpath(os.path.join("bugs", c))):
            if rel.startswith("../"):
                continue
            p = hq.safe_path(q, rel, IMG_EXT)
            if p:
                push(p)
                break
    ev = os.path.join(q, "evidence", bid)
    if os.path.isdir(ev):
        for p in sorted(glob.glob(os.path.join(glob.escape(ev), "*"))):
            rel = os.path.relpath(p, q)
            sp = hq.safe_path(q, rel, IMG_EXT)
            if sp:
                push(sp)
    return out


def detail(hq, q, path):
    """(code, obj|None) cho /api/dev/<slug>/(bug|feat)/<ID> và /api/dev/<slug>/file?name=."""
    parts = path[len("/api/dev/"):].split("/")
    found = app_by_slug(hq, parts[0]) if parts else None
    if not found:
        return 404, None
    a, d = found
    qa = os.path.join(d, "qa")
    if len(parts) == 3 and parts[1] == "bug" and BUG_RE.match(parts[2]):
        p = _find_md(os.path.join(qa, "bugs"), parts[2])
        if not p:
            return 404, None
        text = hq.read_masked(p, MAX_MD) or ""
        return 200, {"id": parts[2], "path": hq.rel(p), "md": text, "images": bug_images(hq, a["slug"], qa, text, parts[2])}
    if len(parts) == 3 and parts[1] == "feat" and FEAT_RE.match(parts[2]):
        p = _find_md(os.path.join(qa, "features"), parts[2])
        if not p:
            return 404, None
        return 200, {"id": parts[2], "path": hq.rel(p), "md": hq.read_masked(p, MAX_MD) or ""}
    if len(parts) == 2 and parts[1] == "file":
        name = q.get("name", "")
        rel = FILES.get(name)
        p = os.path.join(d, rel) if rel else None
        if not p or not os.path.isfile(p):
            return 404, None
        return 200, {"name": name, "path": hq.rel(p), "md": hq.read_masked(p, MAX_MD) or ""}
    return 404, None


def raw_dev(hq, q, path, headers):
    """Bộ điều phối /api/dev/…: media → đường dẫn file (lõi gửi kèm Range); chi tiết → JSON đã che bí mật."""
    parts = path[len("/api/dev/"):].split("/")
    if len(parts) == 2 and parts[1] == "media":
        found = app_by_slug(hq, parts[0])
        if not found:
            return 404, None, None, None
        p = hq.safe_path(os.path.join(found[1], "qa"), q.get("path", ""), MEDIA_EXT)
        return (200, p, None, None) if p else (404, None, None, None)
    code, obj = detail(hq, q, path)
    if code != 200:
        return code, None, None, None
    body = json.dumps(hq.masker.obj(obj), ensure_ascii=False).encode("utf-8")
    return 200, body, "application/json; charset=utf-8", None


# ---------------------------------------------------------------- tóm tắt cho /api/state
def summary(hq, now):
    total = hot = 0
    apps = []
    for a, d in dev_apps(hq):
        q = os.path.join(d, "qa")
        b = bugs(hq, q)["open"]
        f = features(hq, q)["by_wave"]
        n = sum(b.values())
        h = b["urgent"] + b["high"]
        total += n
        hot += h
        merged, tot = sum(w["merged"] for w in f.values()), sum(w["total"] for w in f.values())
        apps.append({"slug": a["slug"], "stage": a.get("stage"), "features": "%d/%d" % (merged, tot) if tot else None,
                     "bugs_open": n, "bugs_hot": h})
    return {"bugs_open": total, "bugs_hot": hot, "apps": apps}


# ---------------------------------------------------------------- hành động
def _clean(s, keep_newline):
    s = str(s).replace("\r\n", "\n").replace("\r", "\n")
    if not keep_newline:
        s = s.replace("\n", " ")
    return "".join(ch for ch in s if ch == "\n" or not (ord(ch) < 32 or 127 <= ord(ch) < 160)).strip()


def _slug(body):
    s = body.get("slug")
    if not isinstance(s, str) or not SLUG_RE.match(s):
        raise ValueError("slug sai")
    return s


def validate_team(body):
    slug = _slug(body)
    op = body.get("op")
    if op not in ("test", "release", "feedback", "storecheck"):
        raise ValueError("op sai (test|release|feedback|storecheck)")
    level = body.get("level") or ""
    if level not in ("", "quick", "all"):
        raise ValueError("level sai (quick|all)")
    note = body.get("note") or ""
    if not isinstance(note, str):
        raise ValueError("note sai")
    note = _clean(note, True)
    if len(note) > 1000:
        raise ValueError("note dài quá 1000 ký tự")
    args = ["team", slug, op] + ([level] if level else []) + (["--", note] if note else [])
    return args, " ".join(x for x in (slug, op, level, note) if x)


def validate_devnote(body):
    slug = _slug(body)
    text = body.get("text")
    if not isinstance(text, str):
        raise ValueError("thiếu text")
    text = _clean(text, True)
    if not text or len(text) > 2000:
        raise ValueError("text rỗng hoặc dài quá 2000 ký tự")
    bug, pri = body.get("bug") or "", body.get("pri") or ""
    if bug and (not isinstance(bug, str) or not BUG_RE.match(bug)):
        raise ValueError("bug sai")
    if pri and pri not in PRIS:
        raise ValueError("pri sai (urgent|high|medium|low)")
    if pri and not bug:
        raise ValueError("đổi ưu tiên cần mã bug")
    args = ["team", slug, "note"] + (["--bug", bug] if bug else []) + (["--pri", pri] if pri else []) + ["--", text]
    return args, " ".join(x for x in (slug, bug, pri, text) if x)


def register(reg):
    reg.get("/api/dev", get_dev)
    reg.raw_prefix("/api/dev/", raw_dev)
    reg.summary(summary)
    reg.tab("dev", "Dev", 20)
    reg.action("team", validate_team, heavy=lambda b: b.get("op") != "storecheck")
    reg.action("devnote", validate_devnote)

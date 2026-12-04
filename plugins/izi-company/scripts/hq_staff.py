"""Mảng Nhân sự của Trụ sở (docs/hq/CONTROL-SPEC.md §8).

Đọc lại dữ liệu HR đã có trong lõi (hq.staff_members, hq.staff_reqs — docs/hr/SPEC.md §4, §9) và thêm:
  GET /api/staff  → {"members": [...+ việc đang/đã chạy], "reqs": [mọi REQ, kèm file chạy thử], "g7": [mục G7 đang mở]}
  summary staff   → {"pending_g7", "trial", "members", "hiring"}
  tab staff       → "Nhân sự"
Không có lệnh CLI mới: tuyển/thử việc đi qua HR (company.sh staff, hire) và cổng G7 (answer).
"""
import glob
import os
import re

REQ_FILE_RE = re.compile(r"^REQ-(\d+)\.md$")
TRIAL_EXT = (".md", ".json", ".csv", ".txt")
ACTIVE = ("thử việc", "chính thức")
ENDED = re.compile(r"^(đã tuyển\b|dùng\b|không tuyển)")   # như REQ_ENDED_RE của hq.py


def _rel(hq, p):
    return os.path.relpath(p, hq.root).replace(os.sep, "/")


def _req_files(hq, rid):
    """File trong company/hr/REQ-nnn/ (bản nháp, chạy thử) mà /api/file?path= mở được."""
    base = os.path.join(hq.C, "hr", rid)
    out = []
    if not os.path.isdir(base):
        return out
    for dirpath, dirs, files in os.walk(base):
        dirs[:] = sorted(d for d in dirs if not d.startswith("."))
        for f in sorted(files):
            if f.startswith(".") or not f.lower().endswith(TRIAL_EXT):
                continue
            p = os.path.join(dirpath, f)
            out.append({"name": os.path.relpath(p, base).replace(os.sep, "/"), "path": _rel(hq, p),
                        "trial": "/trial/" in ("/" + os.path.relpath(p, base).replace(os.sep, "/") + "/")})
            if len(out) >= 60:
                return out
    return out


def all_reqs(hq):
    """Mọi REQ (không chỉ 5 cái gần nhất như /api/state): mới nhất trước."""
    by_id = {r["id"]: r for r in (hq.staff_reqs() or [])}
    out = []
    for p in glob.glob(os.path.join(hq.C, "hr", "REQ-*.md")):
        m = REQ_FILE_RE.match(os.path.basename(p))
        if not m:
            continue
        rid = "REQ-" + m.group(1)
        item = dict(by_id.get(rid) or {"id": rid, "title": None, "status": None, "app": None, "g7": None, "conclusion": None})
        if rid not in by_id:   # REQ kết thúc cũ mà lõi không trả: đọc tiêu đề/trạng thái tối thiểu
            for ln in (hq_read_lines(p)[:40]):
                if ln.startswith("# ") and not item.get("title"):
                    item["title"] = re.sub(r"\s+—\s+\d{4}-\d{2}-\d{2}.*$", "", re.sub(r"^REQ-\d+\s*", "", ln[2:].strip())) or None
                mm = re.match(r"^Trạng thái:\s*(.+)$", ln.strip())
                if mm and not item.get("status"):
                    item["status"] = mm.group(1).strip()
        item["path"] = _rel(hq, p)
        item["files"] = _req_files(hq, rid)
        item["mtime"] = int(os.path.getmtime(p))
        out.append(item)
    out.sort(key=lambda r: int(r["id"].split("-")[1]), reverse=True)
    return out


def hq_read_lines(p):
    try:
        with open(p, encoding="utf-8", errors="replace") as f:
            return f.read(256 * 1024).splitlines()
    except OSError:
        return []


def member_jobs(hq, st, role):
    out = []
    for j in (st.get("jobs") or []):
        name = j.get("name") or ""
        if name.rsplit(".", 1)[-1] == role:
            out.append({"name": name, "status": j.get("status"), "exit": j.get("exit"), "start": j.get("start"), "end": j.get("end")})
    return out


def api_staff(hq, q, path):
    st = hq.state()
    members = []
    for m in (hq.staff_members() or []):
        x = dict(m)
        x["jobs_list"] = member_jobs(hq, st, m.get("role") or "")
        members.append(x)
    g7 = [i for i in (st.get("inbox") or []) if i.get("kind") == "G7"]
    return 200, {"members": members, "reqs": all_reqs(hq), "g7": g7}


def summary(hq, now):
    members = hq.staff_members() or []
    st_inbox = hq.inbox(now)[0]   # (mục [MỞ], mục xong)
    reqs = hq.staff_reqs() or []
    return {
        "pending_g7": sum(1 for i in (st_inbox or []) if i.get("kind") == "G7"),
        "trial": sum(1 for m in members if m.get("status") == "thử việc"),
        "members": sum(1 for m in members if m.get("status") in ACTIVE),
        "hiring": sum(1 for r in reqs if not ENDED.match(str(r.get("status") or ""))),
    }


def register(reg):
    reg.tab("staff", "Nhân sự", 40)
    reg.get("/api/staff", api_staff)
    reg.summary(summary)

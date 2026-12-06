#!/usr/bin/env python3
"""izi-company — Trụ sở (HQ): server cục bộ cho chủ công ty xem và điều khiển công ty.

Python 3 stdlib, một file, chạy được bằng `python3 -I`. Chỉ nghe 127.0.0.1.
Hợp đồng: docs/hq/SPEC.md mục 3. Truy cập từ xa (mục 8): Cloudflare Tunnel nối HQ_PUBLIC_HOST về đây;
mọi yêu cầu mang Host đó phải có JWT Cloudflare Access hợp lệ (RS256, đúng aud/iss) của email trong HQ_ALLOW_EMAIL.

  hq.py --root <workspace> [--port 7710] [--claude-dir ~/.claude]
  hq.py --root <workspace> --dump-state      in JSON của /api/state rồi thoát (chỉ đọc, không mở cổng)

GET  /  /ui/<file>  /api/ping  /api/state  /api/feed  /api/log  /api/inbox/<id>  /api/file?name=|path=  (path: company/STAFF.md, company/hr/**)
POST /api/action   → gọi `company.sh <lệnh>` (không bao giờ tự sửa file của công ty)

Trụ sở điều khiển (docs/hq/CONTROL-SPEC.md §2.2): mỗi mảng là một file hq_<mảng>.py cạnh hq.py (danh sách cố định EXT) có hàm
`register(reg)`; reg (Registry) cho mảng khai báo GET, file thô, hành động, ô số tóm tắt và tab. Thiếu file → mảng đó không có;
lỗi khi nạp → state["ext_errors"], lõi và các mảng khác chạy tiếp. Trang: hq.html (vỏ) + hq-ui/*.js|css (chèn vào <!--HQ_UI-->).

Không bao giờ in hay trả giá trị bí mật: mọi chuỗi trả ra đi qua bộ che (Masker).
"""
import argparse
import base64
import glob
import hashlib
import hmac
import importlib.util
import mimetypes
import json
import os
import re
import unicodedata
import secrets as _secrets
import shlex
import subprocess
import sys
import threading
import time
import traceback
import urllib.request
from collections import deque
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

VERSION = "0.4.0"
HERE = os.path.dirname(os.path.abspath(__file__))
UI_DIR = os.path.join(HERE, "hq-ui")
# mảng nạp theo đúng thứ tự này (không quét thư mục: file lạ cạnh hq.py không bao giờ được chạy)
EXT = ["hq_ideas", "hq_dev", "hq_mkt", "hq_staff", "hq_settings", "hq_index"]
# thứ tự chèn tài nguyên trang; *.js khác trong hq-ui/ xếp theo tên, sau cùng
UI_ORDER = ["core", "home", "ideas", "dev", "mkt", "staff", "history", "settings", "backup", "trends"]
UI_RE = re.compile(r"^[a-z0-9-]+\.(js|css)$")
POST_LIMIT = 30                  # POST mỗi phút mỗi nguồn (máy / email từ xa)
SEND_MAX = 200 * 1024 * 1024     # send_file: tối đa 200 MB

STATE_FIELDS = ["BƯỚC", "Bước", "VÒNG", "Vòng", "Đợt", "GIAI ĐOẠN", "TUẦN", "CHUYẾN", "MỨC FIX", "PHÁT HÀNH", "NGÀY RA MẮT"]
# ops/infra/brand/hr: vai của izi-company (app `company` = việc cấp công ty ở gốc workspace); store: việc nhẹ kiểm trạng thái
# store của app (STATE ở qa/) — khớp JOB_KINDS của company.sh
JOB_RE = re.compile(r"^[a-z0-9][a-z0-9-]*\.(scout|spec|review|setup|build|qa|release|feedback|mkt|mkttick|ops|infra|brand|hr|store)$")
COMPANY_ROLES = {"ops": "Platform Ops", "infra": "Hạ tầng", "brand": "Thương hiệu", "hr": "Nhân sự"}
# loại việc gốc (company.sh JOB_KINDS); loại khác = vai nhân viên izi-staff (docs/hr/SPEC.md §2, §7.1)
BASE_KINDS = ("scout", "spec", "review", "setup", "build", "qa", "release", "feedback", "mkt", "mkttick", "ops", "infra", "brand", "hr", "store")
STAFF_ROLE_RE = re.compile(r"^[a-z][a-z0-9-]{1,30}$")
STAFF_JOB_RE = re.compile(r"^[a-z0-9][a-z0-9-]*\.([a-z][a-z0-9-]{1,30})$")
STAFF_STATUSES = ("thử việc", "chính thức", "tạm nghỉ", "nghỉ")
REQ_ENDED_RE = re.compile(r"^(đã tuyển\b|dùng\b|không tuyển)")
INBOX_ID_RE = re.compile(r"^(G1|G4|G5|G6|G7|H)-[0-9]+$")
# /api/file?path=…: chỉ STAFF.md và hồ sơ tuyển trong company/hr/ (docs/hr/SPEC.md §9)
FILE_PATH_RE = re.compile(r"^company/(STAFF\.md|hr/(?:[A-Za-z0-9][A-Za-z0-9._-]*/)*[A-Za-z0-9][A-Za-z0-9._-]*\.(?:md|json|csv|txt))$")
SLUG_RE = re.compile(r"^[a-z0-9][a-z0-9-]*$")
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
MAX_BODY = 64 * 1024
READ_CHUNK = 16 * 1024 * 1024   # đọc tối đa mỗi lần mỗi file transcript
FIRST_TAIL = 4 * 1024 * 1024    # file quá lớn lúc mở lần đầu: chỉ đọc 4 MB cuối
MAX_EVENTS = 3000


# ---------------------------------------------------------------- tiện ích chung
def read_text(path, limit=2 * 1024 * 1024):
    """Nội dung file (utf-8, lỗi thì thay ký tự) hoặc None."""
    try:
        with open(path, "rb") as f:
            data = f.read(limit)
        return data.decode("utf-8", "replace")
    except Exception:
        return None


def read_lines(path, limit=2 * 1024 * 1024):
    t = read_text(path, limit)
    return t.splitlines() if t is not None else []


def tail_text(path, n, maxbytes=512 * 1024):
    try:
        size = os.path.getsize(path)
        with open(path, "rb") as f:
            if size > maxbytes:
                f.seek(size - maxbytes)
            data = f.read(maxbytes)
        lines = data.decode("utf-8", "replace").splitlines()
        if size > maxbytes and lines:
            lines = lines[1:]   # dòng đầu có thể bị cắt giữa chừng
        return "\n".join(lines[-n:])
    except Exception:
        return None


def to_int(v, default=None):
    try:
        return int(str(v).strip())
    except Exception:
        return default


def mtime(path):
    try:
        return int(os.path.getmtime(path))
    except Exception:
        return None


def pid_alive(pid):
    try:
        pid = int(pid)
        if pid <= 0:
            return False
        os.kill(pid, 0)
        return True
    except PermissionError:
        return True
    except Exception:
        return False


def short(v, n=160):
    """Gộp khoảng trắng, cắt ≤ n ký tự (dấu … ở cuối khi bị cắt)."""
    if v is None:
        return ""
    v = " ".join(str(v).split())
    return v if len(v) <= n else v[: n - 1] + "…"


def iso_ts(s):
    """'2026-12-02T16:14:16.608Z' → epoch (float) hoặc None."""
    if not isinstance(s, str) or len(s) < 19:
        return None
    try:
        t = datetime.strptime(s[:19], "%Y-%m-%dT%H:%M:%S").replace(tzinfo=timezone.utc).timestamp()
        m = re.match(r"\.(\d+)", s[19:])
        if m:
            t += float("0." + m.group(1))
        return t
    except Exception:
        return None


def strip_prefix_type(t):
    """'izi-scout:pain-miner' → 'pain-miner'."""
    t = str(t or "")
    return t.split(":", 1)[1] if ":" in t else t


def table_rows(lines):
    """Các dòng bảng markdown → danh sách cột (đã strip), bỏ dòng phân cách |---|."""
    out = []
    for ln in lines:
        s = ln.strip()
        if not s.startswith("|"):
            continue
        cols = [c.strip() for c in s.split("|")]
        # cols[0] là phần trước dấu | đầu tiên (rỗng); bỏ phần sau dấu | cuối
        cols = cols[1:-1] if s.endswith("|") else cols[1:]
        if cols and all(re.match(r"^:?-{2,}:?$", c or "-") for c in cols):
            continue
        out.append(cols)
    return out


def section(lines, title_prefix):
    """Các dòng dưới tiêu đề '## <title_prefix>…' tới tiêu đề ## kế tiếp."""
    out, on = [], False
    for ln in lines:
        if ln.startswith("## "):
            if on:
                break
            on = ln[3:].strip().startswith(title_prefix)
            continue
        if on:
            out.append(ln)
    return out


def kv_lines(lines, key):
    """Như `kv` của company.sh: giá trị `KEY: …` trong phần đầu (tới dòng ## đầu tiên, gồm cả nó)."""
    for i, ln in enumerate(lines):
        if ln.startswith(key + ":"):
            return ln[len(key) + 1:].strip()[:220]
        if i > 0 and ln.startswith("## "):
            break
    return None


def safe(fn, default=None):
    try:
        return fn()
    except Exception:
        return default


CELL_SPLIT = re.compile(r"(?<!\\)\|")


def md_cells(line):
    """Một dòng bảng markdown → các ô (đã strip, `\\|` thành `|`), hoặc None nếu không phải dòng bảng / là dòng |---|."""
    s = line.strip()
    if not s.startswith("|"):
        return None
    parts = CELL_SPLIT.split(s)
    cells = parts[1:-1] if s.endswith("|") and len(parts) > 2 else parts[1:]
    cells = [c.strip().replace("\\|", "|") for c in cells]
    if cells and all(re.match(r"^:?-{1,}:?$", c or "-") for c in cells):
        return []
    return cells


def parse_md_tables(text):
    """Mọi bảng markdown trong text → [{"title": tiêu đề ## gần nhất | None, "header": [...], "rows": [dict theo tên cột]}].
    Ô thiếu → None; ô thừa bỏ. Cột trùng tên: giữ ô đầu tiên."""
    out, cur, title = [], None, None
    for ln in (text or "").splitlines():
        if ln.startswith("## "):
            title = ln[3:].strip()
        c = md_cells(ln)
        if c is None:
            cur = None
            continue
        if c == []:
            continue
        if cur is None:
            cur = {"title": title, "header": c, "rows": []}
            out.append(cur)
            continue
        row = {}
        for i, k in enumerate(cur["header"]):
            if k not in row:
                row[k] = c[i] if i < len(c) else None
        cur["rows"].append(row)
    return out


def status_word(cell):
    """Từ đầu tiên viết thường của ô trạng thái: `merged (758fc9e)` → merged, `**Done** ✅` → done; rỗng → ""."""
    s = re.sub(r"^[\s*`~]+", "", str(cell or ""))
    m = re.match(r"[^\s(*`~,;:]+", s)
    return m.group(0).lower() if m else ""


def md_sections(text):
    """Các mục `## ` → [(tiêu đề, thân)]; phần trước mục đầu (nếu không rỗng) có tiêu đề None."""
    out, title, buf = [], None, []
    for ln in (text or "").splitlines():
        if ln.startswith("## "):
            if title is not None or "".join(buf).strip():
                out.append((title, "\n".join(buf).strip("\n")))
            title, buf = ln[3:].strip(), []
            continue
        buf.append(ln)
    if title is not None or "".join(buf).strip():
        out.append((title, "\n".join(buf).strip("\n")))
    return out


# ---------------------------------------------------------------- Registry: mảng của Trụ sở điều khiển
class Registry:
    """Mảng khai báo qua register(reg) (CONTROL-SPEC §2.2):
      reg.get(path, fn)            GET khớp đúng đường dẫn; fn(hq, q, path) -> (code, obj)  (obj → JSON, đã che bí mật)
      reg.get_prefix(prefix, fn)   GET bắt đầu bằng prefix (prefix dài được xét trước)
      reg.raw_prefix(prefix, fn)   GET trả file: fn(hq, q, path, headers) -> (code, bytes|đường dẫn, ctype, extra_headers)
      reg.action(name, validate, heavy=False)   validate(body) -> (args cho company.sh, tóm tắt); ném ValueError → 400
                                                heavy: bool hoặc hàm heavy(body) -> bool (vd chỉ vài op là nặng)
      reg.summary(fn)              fn(hq, now) -> dict, gộp vào state["summary"][<tên mảng>]
      reg.tab(id, title, order)    tab cho state["tabs"]
      reg.on_start(fn)             fn(hq) khi server đã mở cổng
    Thứ tự GET: route lõi → get → get_prefix → raw_prefix → 404. Hành động: bảng lõi trước, rồi reg.action."""

    def __init__(self, name=None):
        self.name = name
        self.gets, self.prefixes, self.raws = {}, [], []
        self.actions, self.summaries, self.tabs = {}, [], []
        self.starts = []
        self.mods, self.errors = {}, []

    @staticmethod
    def _path(p):
        if not isinstance(p, str) or not p.startswith("/"):
            raise ValueError("đường dẫn phải bắt đầu bằng /: %r" % (p,))
        return p

    def get(self, path, fn):
        self.gets[self._path(path)] = (self.name, fn)

    def get_prefix(self, prefix, fn):
        self.prefixes.append((self._path(prefix), self.name, fn))

    def raw_prefix(self, prefix, fn):
        self.raws.append((self._path(prefix), self.name, fn))

    def action(self, name, validate, heavy=False):
        if not isinstance(name, str) or not re.match(r"^[a-z][a-z0-9_-]*$", name) or name in CORE_ACTIONS:
            raise ValueError("tên hành động sai hoặc trùng hành động lõi: %r" % (name,))
        self.actions[name] = (self.name, validate, heavy if callable(heavy) else bool(heavy))

    def summary(self, fn):
        self.summaries.append((self.name, fn))

    def on_start(self, fn):
        """fn(hq) gọi một lần khi server đã mở cổng (vd luồng nền của chỉ mục); lỗi → stderr, server vẫn chạy."""
        self.starts.append((self.name, fn))

    def tab(self, id, title, order):
        self.tabs.append({"id": str(id), "title": str(title), "order": order})

    def _merge(self, sub):
        self.gets.update(sub.gets)
        self.prefixes += sub.prefixes
        self.raws += sub.raws
        self.actions.update(sub.actions)
        self.summaries += sub.summaries
        self.starts += sub.starts
        self.tabs = [t for t in self.tabs if t["id"] not in {x["id"] for x in sub.tabs}] + sub.tabs
        self.prefixes.sort(key=lambda x: -len(x[0]))
        self.raws.sort(key=lambda x: -len(x[0]))

    def load(self, ext_dir, names=None):
        """Nạp hq_<mảng>.py trong ext_dir theo danh sách cố định; thiếu file → bỏ qua; lỗi → self.errors + stderr."""
        if ext_dir not in sys.path:
            sys.path.insert(0, ext_dir)   # python3 -I không tự thêm thư mục của script
        for mod_name in names or EXT:
            path = os.path.join(ext_dir, mod_name + ".py")
            if not os.path.isfile(path):
                continue
            short_name = mod_name[3:] if mod_name.startswith("hq_") else mod_name
            try:
                spec = importlib.util.spec_from_file_location(mod_name, path)
                mod = importlib.util.module_from_spec(spec)
                sys.modules[mod_name] = mod
                spec.loader.exec_module(mod)
                if not callable(getattr(mod, "register", None)):
                    raise AttributeError("thiếu hàm register(reg)")
                sub = Registry(short_name)
                mod.register(sub)
            except Exception as e:
                sys.modules.pop(mod_name, None)
                self.errors.append({"ext": mod_name, "error": e.__class__.__name__})
                sys.stderr.write("hq: không nạp được mảng %s: %s\n%s" % (mod_name, e.__class__.__name__, traceback.format_exc()))
                continue
            self._merge(sub)
            self.mods[short_name] = mod

    def find_get(self, path):
        """Hàm JSON cho path: đúng đường dẫn; không thì get_prefix — trừ khi một raw_prefix dài hơn cũng khớp
        (prefix dài nhất thắng giữa hai loại, để mảng dùng get_prefix cho chi tiết và raw_prefix cho …/media)."""
        if path in self.gets:
            return self.gets[path][1]
        kind, fn = self._longest(path)
        return fn if kind == "get" else None

    def find_raw(self, path):
        if path in self.gets:
            return None
        kind, fn = self._longest(path)
        return fn if kind == "raw" else None

    def _longest(self, path):
        best = (-1, None, None)
        for kind, lst in (("get", self.prefixes), ("raw", self.raws)):
            for prefix, _, fn in lst:
                if path.startswith(prefix) and len(prefix) > best[0]:
                    best = (len(prefix), kind, fn)
        return best[1], best[2]

    def tab_list(self):
        tabs = [{"id": "home", "title": "Tổng quan", "order": 0}] + [t for t in self.tabs if t["id"] != "home"]
        return sorted(tabs, key=lambda t: (t["order"] if isinstance(t["order"], (int, float)) else 999, t["id"]))


# ---------------------------------------------------------------- che bí mật
class Masker:
    PAT = re.compile(r"([A-Z][A-Z0-9_]*(PASSWORD|SECRET|SECRET_KEY|TOKEN|API_KEY|PRIVATE_KEY|WEBHOOK_URL)\s*[=:]\s*)\S{6,}")

    def __init__(self, path_fn):
        self.path_fn = path_fn
        self.lock = threading.Lock()
        self.sig = None
        self.rx = None

    def _load(self):
        path = self.path_fn()
        try:
            st = os.stat(path)
            sig = (path, st.st_mtime, st.st_size)
        except Exception:
            sig = (path, None, None)
        if sig == self.sig:
            return
        vals = set()
        for ln in read_lines(path) if sig[1] is not None else []:
            m = re.match(r"^\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=(.*)$", ln)
            if not m:
                continue
            v = m.group(2).strip()
            if v[:1] in "\"'":
                # giá trị có nháy (secret-set bọc nháy đơn, ' thành '\''): đọc như shell để che đúng nguyên văn
                try:
                    parts = shlex.split(v)
                    if len(parts) == 1 and len(parts[0]) >= 6:
                        vals.add(parts[0])
                except ValueError:
                    pass
                if len(v) >= 2 and v[0] == v[-1]:
                    v = v[1:-1]
            if len(v) >= 6:
                vals.add(v)
        self.rx = re.compile("|".join(re.escape(v) for v in sorted(vals, key=len, reverse=True))) if vals else None
        self.sig = sig

    def text(self, s):
        if not isinstance(s, str) or not s:
            return s
        with self.lock:
            try:
                self._load()
            except Exception:
                pass
            rx = self.rx
        if rx is not None:
            s = rx.sub("•••", s)
        return self.PAT.sub(lambda m: m.group(1) + "•••", s)

    def obj(self, o):
        if isinstance(o, str):
            return self.text(o)
        if isinstance(o, dict):
            return {k: self.obj(v) for k, v in o.items()}
        if isinstance(o, (list, tuple)):
            return [self.obj(v) for v in o]
        return o


# ---------------------------------------------------------------- tóm tắt tool
def short_path(p, root):
    p = str(p or "")
    if root and p.startswith(root.rstrip("/") + "/"):
        p = p[len(root.rstrip("/")) + 1:]
    parts = [x for x in p.split("/") if x]
    return "/".join(parts[-3:]) if parts else p


def first_str(ti):
    for v in ti.values():
        if isinstance(v, str) and v.strip():
            return v
    return ""


def tool_what(name, ti, root):
    ti = ti if isinstance(ti, dict) else {}
    if name == "Bash":
        cmd = str(ti.get("command") or "").strip()
        summ = cmd.splitlines()[0] if cmd else ""
    elif name in ("Read", "Write", "Edit", "MultiEdit", "NotebookEdit"):
        summ = short_path(ti.get("file_path") or ti.get("notebook_path"), root)
    elif name in ("Grep", "Glob"):
        summ = ti.get("pattern") or ""
    elif name == "WebFetch":
        summ = ti.get("url") or ""
    elif name == "WebSearch":
        summ = ti.get("query") or ""
    elif name == "Skill":
        summ = ti.get("skill") or ti.get("command") or ""
    elif name.startswith("mcp__"):
        name = name.split("__")[-1]
        summ = first_str(ti)
    else:
        summ = ""
        for k, v in ti.items():
            summ = v if isinstance(v, (str, int, float)) and str(v).strip() else k
            break
    return short("%s · %s" % (name, summ) if str(summ).strip() else name, 160)


def content_text(c):
    """Nội dung chữ của tool_result / message content (chuỗi hoặc danh sách khối text)."""
    if isinstance(c, str):
        return c
    if isinstance(c, list):
        return " ".join(x.get("text", "") for x in c if isinstance(x, dict) and x.get("type") == "text")
    return ""


# ---------------------------------------------------------------- transcript của một việc
class JobFeed:
    """Đọc tăng dần transcript phiên chính + agent con của một việc, sinh sự kiện cho /api/feed,
    tính agent đang chạy và tổng token."""

    def __init__(self, hq, name, team, wdir, sid, start, end=None):
        self.hq, self.name, self.team, self.dir, self.sid = hq, name, team, wdir, sid
        self.start, self.end = start, end
        self.main_who = {"izi-team": "pm", "izi-scout": "scout", "izi-marketing": "mkt", "điều phối": "điều phối"}.get(team, "pm")
        if team == "izi-company":
            self.main_who = COMPANY_ROLES.get(str(name).rsplit(".", 1)[-1], "izi-company")
        elif team == "izi-staff":
            kind = str(name).rsplit(".", 1)[-1]
            self.main_who = (safe(hq.staff_names, {}) or {}).get(kind) or kind
        self.lock = threading.Lock()
        self.base = os.path.join(hq.claude_dir, "projects", re.sub(r"[^A-Za-z0-9]", "-", wdir or ""))
        self.files = {}        # path -> {"off": int|None}
        self.mains = []        # đường dẫn transcript phiên chính đã theo
        self.metas = {}        # aid -> {"mt", "type", "desc", "tuid", "finished", "first_ts", "last_text", "path"}
        self.tools = {}        # tool_use_id -> tên tool
        self.agent_tu = {}     # tool_use_id của Agent/Task -> {"type", "desc", "label", "ts", "ended"}
        self.events = deque(maxlen=MAX_EVENTS)
        self.seq = 0
        self.tokens = {"input": 0, "output": 0, "cache_read": 0}
        self.msg_ids = set()
        self.msg_seen, self.done_seen = set(), set()
        self.found = False
        self.last_ts = None

    # ----- tìm file
    def _main_path(self):
        if self.sid:
            p = os.path.join(self.base, self.sid + ".jsonl")
            if os.path.isfile(p):
                return p
        if not os.path.isdir(self.base) or not self.start:
            return None
        best, best_mt = None, None
        for p in glob.glob(os.path.join(self.base, "*.jsonl")):
            mt = mtime(p)
            if mt is None or mt < self.start - 60:
                continue
            if self.end and mt > self.end + 600:   # việc đã thoát: bỏ phiên mở sau đó
                continue
            if best_mt is None or mt > best_mt:
                best, best_mt = p, mt
        return best

    def _read(self, path, st):
        try:
            size = os.path.getsize(path)
        except Exception:
            return []
        if st["off"] is None:
            st["off"] = 0
            if size > READ_CHUNK:
                st["off"] = size - FIRST_TAIL
                st["skip_partial"] = True
        if size < st["off"]:
            st["off"] = 0
        if size == st["off"]:
            return []
        try:
            with open(path, "rb") as f:
                f.seek(st["off"])
                data = f.read(READ_CHUNK)
        except Exception:
            return []
        cut = data.rfind(b"\n") + 1
        if cut == 0:
            return []
        st["off"] += cut
        lines = data[:cut].splitlines()
        if st.pop("skip_partial", False) and lines:
            lines = lines[1:]
        out = []
        for raw in lines:
            if not raw.strip():
                continue
            try:
                e = json.loads(raw)
            except Exception:
                continue
            if isinstance(e, dict):
                out.append(e)
        return out

    # ----- nhãn agent
    def _label_for(self, atype):
        busy = {a["label"] for a in self.agent_tu.values() if a["type"] == atype and not a["ended"]}
        if atype not in busy:
            return atype
        k = 2
        while "%s#%d" % (atype, k) in busy:
            k += 1
        return "%s#%d" % (atype, k)

    def _agent_label(self, aid):
        m = self.metas.get(aid) or {}
        a = self.agent_tu.get(m.get("tuid") or "")
        if a:
            return a["label"]
        t = strip_prefix_type(m.get("type")) or "agent"
        if aid in self.metas:
            # agent không thấy lệnh giao (phiên chính bị cắt đầu): tự đăng ký
            lab = self._label_for(t)
            tu = m.get("tuid") or ("aid:" + aid)
            self.agent_tu[tu] = {"type": t, "desc": m.get("desc") or "", "label": lab, "ts": m.get("first_ts"), "ended": bool(m.get("finished"))}
            m["tuid"] = tu
            return lab
        return t

    def _end_agent(self, tuid, ts, text, out):
        a = self.agent_tu.get(tuid)
        if not a or a["ended"]:
            return
        a["ended"] = True
        out.append({"ts": ts, "who": a["label"], "kind": "agent_end", "what": "nộp báo cáo: " + short(text, 160)})

    # ----- phân tích một dòng transcript
    def _parse(self, e, who, is_main, out, aid=None):
        t = e.get("type")
        if t not in ("assistant", "user"):
            return
        if is_main and e.get("isSidechain"):
            return
        ts = iso_ts(e.get("timestamp"))
        if ts is None:
            ts = self.last_ts or time.time()
        self.last_ts = ts
        if aid is not None:
            m = self.metas.get(aid)
            if m is not None:
                m["first_ts"] = m.get("first_ts") or ts
                m["last_ts"] = ts
        msg = e.get("message") if isinstance(e.get("message"), dict) else {}
        content = msg.get("content")
        if t == "assistant":
            mid = msg.get("id") or e.get("requestId")
            u = msg.get("usage")
            if isinstance(u, dict) and (not mid or mid not in self.msg_ids):
                if mid:
                    self.msg_ids.add(mid)
                self.tokens["input"] += to_int(u.get("input_tokens"), 0) or 0
                self.tokens["output"] += to_int(u.get("output_tokens"), 0) or 0
                self.tokens["cache_read"] += to_int(u.get("cache_read_input_tokens"), 0) or 0
            if not isinstance(content, list):
                return
            for c in content:
                if not isinstance(c, dict):
                    continue
                ct = c.get("type")
                if ct == "text":
                    txt = c.get("text") or ""
                    if aid is not None and aid in self.metas:
                        self.metas[aid]["last_text"] = txt
                    if is_main and len(txt.strip()) >= 20:
                        out.append({"ts": ts, "who": who, "kind": "text", "what": short(txt, 200)})
                elif ct == "tool_use":
                    name, ti, tid = str(c.get("name") or ""), c.get("input"), str(c.get("id") or "")
                    ti = ti if isinstance(ti, dict) else {}
                    self.tools[tid] = name
                    if len(self.tools) > 5000:
                        self.tools.pop(next(iter(self.tools)))
                    if name in ("Agent", "Task"):
                        atype = strip_prefix_type(ti.get("subagent_type")) or "general-purpose"
                        desc = str(ti.get("description") or "")
                        if tid not in self.agent_tu:
                            self.agent_tu[tid] = {"type": atype, "desc": desc, "label": self._label_for(atype), "ts": ts, "ended": False}
                        out.append({"ts": ts, "who": who, "kind": "agent_start", "what": short("giao %s: %s" % (atype, desc), 160)})
                    else:
                        out.append({"ts": ts, "who": who, "kind": "tool", "what": tool_what(name, ti, self.hq.root)})
            return
        # t == "user"
        if isinstance(content, str):
            self._notification(content, ts, out)
            return
        if not isinstance(content, list):
            return
        for c in content:
            if not isinstance(c, dict):
                continue
            if c.get("type") == "text":
                self._notification(c.get("text") or "", ts, out)
            elif c.get("type") == "tool_result":
                tid = str(c.get("tool_use_id") or "")
                txt = content_text(c.get("content"))
                if tid in self.agent_tu:
                    if txt.lstrip().startswith("Async agent launched"):
                        continue   # agent nền vừa được mở, chưa phải báo cáo
                    self._end_agent(tid, ts, txt, out)
                elif c.get("is_error") is True:
                    out.append({"ts": ts, "who": who, "kind": "error", "what": short(txt or "lỗi", 160)})
                # nội dung tool_result thường: không bao giờ trả ra

    def _notification(self, s, ts, out):
        if "<task-notification>" not in s:
            return
        m = re.search(r"<tool-use-id>\s*([^<\s]+)\s*</tool-use-id>", s)
        if not m or m.group(1) not in self.agent_tu:
            return
        r = re.search(r"<result>(.*?)(?:</result>|$)", s, re.S)
        sm = re.search(r"<summary>(.*?)</summary>", s, re.S)
        txt = (r.group(1) if r else "") or (sm.group(1) if sm else "") or "xong"
        self._end_agent(m.group(1), ts, txt, out)

    # ----- lời nhắn của anh
    def _msgs(self, out):
        j = self.hq.jobs_dir
        for ln in read_lines(os.path.join(j, self.name + ".msgs")):
            try:
                d = json.loads(ln)
            except Exception:
                continue
            mid = str(d.get("id") or "")
            if not mid or mid in self.msg_seen:
                continue
            self.msg_seen.add(mid)
            out.append({"ts": to_int(d.get("ts"), int(time.time())), "who": "anh", "kind": "msg", "what": "lời nhắn: " + short(d.get("text"), 300)})
        for ln in read_lines(os.path.join(j, self.name + ".msgs.done")):
            try:
                d = json.loads(ln)
            except Exception:
                continue
            mid = str(d.get("id") or "")
            if not mid or mid in self.done_seen:
                continue
            self.done_seen.add(mid)
            ag = str(d.get("agent") or "")
            what = {"resume": "đã giao: dừng rồi chạy tiếp kèm lời nhắn", "next": "đã ghi cho lượt sau"}.get(ag) or ("đã giao cho " + (ag or "chính"))
            out.append({"ts": to_int(d.get("ts"), int(time.time())), "who": "anh", "kind": "msg", "what": what})

    # ----- cập nhật
    def update(self):
        with self.lock:
            out = []
            try:
                self._update(out)
            except Exception:
                pass
            try:
                self._msgs(out)
            except Exception:
                pass
            out.sort(key=lambda ev: ev["ts"] or 0)
            for ev in out:
                self.seq += 1
                ev["seq"] = self.seq
                ev["ts"] = int(ev["ts"] or 0)
                self.events.append({"seq": ev["seq"], "ts": ev["ts"], "who": ev["who"], "kind": ev["kind"], "what": ev["what"]})

    def _update(self, out):
        p = self._main_path()
        if p and p not in self.mains:
            self.mains.append(p)
            self.files[p] = {"off": None}
        self.found = bool(self.mains)
        for p in self.mains:
            for e in self._read(p, self.files[p]):
                self._parse(e, self.main_who, True, out)
        for p in self.mains:
            sd = os.path.join(p[:-len(".jsonl")], "subagents")
            if not os.path.isdir(sd):
                continue
            for mp in sorted(glob.glob(os.path.join(sd, "agent-*.meta.json"))):
                m = re.match(r"agent-([A-Za-z0-9_-]+)\.meta\.json$", os.path.basename(mp))
                if not m:
                    continue
                aid = m.group(1)
                mt = None
                try:
                    mt = os.path.getmtime(mp)
                except Exception:
                    continue
                a = self.metas.get(aid)
                if a is None or a["mt"] != mt:
                    try:
                        with open(mp, "rb") as f:
                            meta = json.loads(f.read().decode("utf-8", "replace"))
                    except Exception:
                        continue
                    if not isinstance(meta, dict):
                        continue
                    if a is None:
                        a = self.metas[aid] = {"first_ts": None, "last_text": "", "path": os.path.join(sd, "agent-%s.jsonl" % aid)}
                        self.files[a["path"]] = {"off": None}
                    a.update({"mt": mt, "type": meta.get("agentType") or "", "desc": meta.get("description") or "",
                              "tuid": a.get("tuid") if str(a.get("tuid") or "").startswith("aid:") else (meta.get("toolUseId") or ""),
                              "finished": bool(meta.get("finished"))})
                who = self._agent_label(aid)
                for e in self._read(a["path"], self.files[a["path"]]):
                    self._parse(e, who, False, out, aid)
                if a["finished"]:
                    self._end_agent(a["tuid"], a.get("last_ts") or self.last_ts or time.time(), a.get("last_text") or "xong", out)

    # ----- kết quả
    def agents(self):
        out = []
        with self.lock:
            for aid, m in self.metas.items():
                if m.get("finished"):
                    continue
                a = self.agent_tu.get(m.get("tuid") or "") or {}
                since = m.get("first_ts") or a.get("ts")
                out.append({"id": aid, "type": strip_prefix_type(m.get("type")) or a.get("type") or "agent",
                            "label": a.get("label") or strip_prefix_type(m.get("type")),
                            "desc": short(m.get("desc") or a.get("desc") or "", 160), "since": int(since) if since else None})
        out.sort(key=lambda x: x["since"] or 0)
        return out

    def tokens_copy(self):
        with self.lock:
            return dict(self.tokens)

    def feed(self, after, limit):
        with self.lock:
            evs = list(self.events)
            cur = self.seq
        if after is None or after > cur:
            sel = evs[-limit:] if limit else []
            seq = cur
        else:
            sel = [e for e in evs if e["seq"] > after][:limit]
            seq = sel[-1]["seq"] if sel else cur
        return sel, seq


# ---------------------------------------------------------------- truy cập từ xa (Cloudflare Access)
_SHA256_PREFIX = bytes.fromhex("3031300d060960864801650304020105000420")


def b64url(s):
    s = s.encode("ascii") if isinstance(s, str) else s
    return base64.urlsafe_b64decode(s + b"=" * (-len(s) % 4))


def rsa_verify_sha256(n, e, sig, data):
    """RSASSA-PKCS1-v1_5 + SHA-256 (RS256) thuần Python: so khối giải mã với khối mong đợi."""
    k = (n.bit_length() + 7) // 8
    if k < 256 or len(sig) != k:     # khoá dưới 2048 bit hoặc chữ ký sai độ dài → không nhận
        return False
    s = int.from_bytes(sig, "big")
    if s >= n:
        return False
    em = pow(s, e, n).to_bytes(k, "big")
    want = b"\x00\x01" + b"\xff" * (k - 3 - len(_SHA256_PREFIX) - 32) + b"\x00" + _SHA256_PREFIX + hashlib.sha256(data).digest()
    return hmac.compare_digest(em, want)


class AccessVerifier:
    """Xác minh JWT `Cf-Access-Jwt-Assertion` theo khoá công khai của đội Access (có cache)."""
    TTL = 3600
    MIN_REFETCH = 60

    def __init__(self):
        self.lock = threading.Lock()
        self.keys = {}          # team → {kid: (n, e)}
        self.fetched = {}       # team → epoch lần lấy gần nhất

    def certs_url(self, team):
        return os.environ.get("IZI_HQ_CERTS_URL") or "https://%s/cdn-cgi/access/certs" % team

    def _fetch(self, team):
        with urllib.request.urlopen(self.certs_url(team), timeout=5) as r:
            d = json.loads(r.read(256 * 1024).decode("utf-8"))
        keys = {}
        for k in d.get("keys") or []:
            if k.get("kty") == "RSA" and k.get("kid") and k.get("n") and k.get("e"):
                keys[k["kid"]] = (int.from_bytes(b64url(k["n"]), "big"), int.from_bytes(b64url(k["e"]), "big"))
        return keys

    def key(self, team, kid):
        with self.lock:
            now = time.time()
            got = self.keys.get(team) or {}
            age = now - self.fetched.get(team, 0)
            if (kid not in got and age > self.MIN_REFETCH) or age > self.TTL:
                try:
                    got = self._fetch(team)
                    self.keys[team] = got
                    self.fetched[team] = now
                except Exception:
                    self.fetched[team] = now - self.TTL + self.MIN_REFETCH   # lỗi mạng: thử lại sau 1 phút, giữ khoá cũ
            return got.get(kid)

    def verify(self, token, team, aud, allow):
        """→ email (chữ thường) nếu hợp lệ, không thì ném ValueError(lý do)."""
        parts = (token or "").split(".")
        if len(parts) != 3:
            raise ValueError("thiếu JWT Access")
        try:
            head = json.loads(b64url(parts[0]))
            body = json.loads(b64url(parts[1]))
            sig = b64url(parts[2])
        except Exception:
            raise ValueError("JWT hỏng")
        if head.get("alg") != "RS256":
            raise ValueError("JWT sai thuật toán")
        k = self.key(team, head.get("kid"))
        if not k or not rsa_verify_sha256(k[0], k[1], sig, (parts[0] + "." + parts[1]).encode("ascii")):
            raise ValueError("chữ ký JWT không hợp lệ")
        now = time.time()
        if to_int(body.get("exp"), 0) < now - 30 or to_int(body.get("nbf"), 0) > now + 30:
            raise ValueError("JWT hết hạn")
        if body.get("iss") != "https://" + team:
            raise ValueError("JWT sai iss")
        auds = body.get("aud") if isinstance(body.get("aud"), list) else [body.get("aud")]
        if aud not in auds:
            raise ValueError("JWT sai aud")
        email = str(body.get("email") or "").strip().lower()
        if not email or email not in allow:
            raise ValueError("email không được phép")
        return email


ACCESS = AccessVerifier()


# ---------------------------------------------------------------- đọc workspace
class HQ:
    def __init__(self, root, port=None, claude_dir=None, readonly=False, ext_dir=None):
        self.root = os.path.abspath(root)
        self.C = os.path.join(self.root, "company")
        self.jobs_dir = os.path.join(self.C, ".jobs")
        self.port = port
        self.readonly = readonly
        self.claude_dir = os.path.abspath(os.path.expanduser(claude_dir or os.environ.get("CLAUDE_CONFIG_DIR") or "~/.claude"))
        self.company_sh = os.environ.get("IZI_COMPANY_SH") or os.path.join(self.C, "bin", "company.sh")
        self.html_path = os.path.join(HERE, "hq.html")
        self.masker = Masker(self.secrets_path)
        self.feeds = {}
        self.feeds_lock = threading.Lock()
        self.state_lock = threading.Lock()
        self.state_cache = (0.0, None)
        self.chrome_cache = (0.0, None)
        self.token = None if readonly else self._token()
        self.table_cache = {}
        self.table_lock = threading.Lock()
        self.post_limit = POST_LIMIT
        self.post_hits = {}
        self.post_lock = threading.Lock()
        self.ui_dir = UI_DIR
        self.ext_dir = os.path.abspath(ext_dir or os.environ.get("IZI_HQ_EXT_DIR") or HERE)
        self.reg = Registry()
        self.reg.load(self.ext_dir)

    # ----- tiện ích cho mảng (CONTROL-SPEC §2.2): mảng chỉ dùng những hàm này + stdlib
    @staticmethod
    def now():
        return int(time.time())

    def ext(self, name):
        """Module của mảng đã nạp (`ideas` hoặc `hq_ideas`), hoặc None."""
        name = str(name or "")
        return self.reg.mods.get(name[3:] if name.startswith("hq_") else name)

    status_word = staticmethod(status_word)
    md_sections = staticmethod(md_sections)

    def _tables(self, path, cache=True):
        try:
            st = os.stat(path)
        except Exception:
            return None
        key = (path, st.st_mtime, st.st_size)
        if cache:
            with self.table_lock:
                hit = self.table_cache.get(path)
            if hit and hit[0] == key:
                return hit[1]
        text = read_text(path, 8 * 1024 * 1024)
        if text is None:
            return None
        tables = parse_md_tables(text)
        if cache:
            with self.table_lock:
                if len(self.table_cache) > 512:
                    self.table_cache.clear()
                self.table_cache[path] = (key, tables)
        return tables

    def md_table(self, path, cache=True):
        """Bảng markdown ĐẦU TIÊN của file → {"header": [...], "rows": [dict theo tên cột]}; không có file → None.
        Cache theo (đường dẫn, mtime, cỡ) — không sửa kết quả trả về (dùng chung giữa các yêu cầu)."""
        t = self._tables(path, cache)
        if t is None:
            return None
        return {"header": t[0]["header"], "rows": t[0]["rows"]} if t else {"header": [], "rows": []}

    def md_tables(self, path, cache=True):
        """Mọi bảng của file → [{"title": tiêu đề ## gần nhất, "header", "rows"}]; không có file → None."""
        return self._tables(path, cache)

    def read_masked(self, path, limit=2 * 1024 * 1024):
        t = read_text(path, limit)
        return self.masker.text(t) if t is not None else None

    @staticmethod
    def safe_path(base, rel, exts):
        """Đường dẫn tuyệt đối của file `rel` trong `base` nếu: realpath nằm trong realpath(base), đuôi thuộc exts
        (không phân biệt hoa thường, có hay không dấu chấm), không thành phần nào bắt đầu bằng `.`, là file có thật. Không thì None."""
        if not isinstance(rel, str) or not rel or "\x00" in rel or rel.startswith("/") or "\\" in rel:
            return None
        parts = rel.split("/")
        if any((not x) or x.startswith(".") for x in parts):
            return None
        want = {("." + str(e).lstrip(".")).lower() for e in (exts or ())}
        if os.path.splitext(parts[-1])[1].lower() not in want:
            return None
        rb = os.path.realpath(base)
        p = os.path.realpath(os.path.join(rb, *parts))
        if not p.startswith(rb + os.sep) or not os.path.isfile(p):
            return None
        return p

    def send_file(self, handler, path, ctype=None, extra=None):
        """Gửi file cho mảng (raw_prefix): Range `bytes=a-b` một khoảng → 206 + Content-Range; Accept-Ranges: bytes;
        Cache-Control: private, max-age=300; tối đa 200 MB. Chữ (text/*, json) thì đọc cả file và che bí mật."""
        return handler.send_file(path, ctype, extra)

    def post_allowed(self, who):
        """Giới hạn POST: post_limit lần / 60 giây mỗi nguồn."""
        now = time.time()
        with self.post_lock:
            q = self.post_hits.setdefault(who or "local", deque())
            while q and now - q[0] >= 60:
                q.popleft()
            if len(q) >= self.post_limit:
                return False
            q.append(now)
            return True

    def summaries(self, now):
        out = {}
        for name, fn in self.reg.summaries:
            try:
                d = fn(self, now)
                if isinstance(d, dict):
                    out.setdefault(name, {}).update(d)
            except Exception as e:
                sys.stderr.write("hq: summary của %s lỗi: %s\n" % (name, e.__class__.__name__))
        return out

    # ----- token
    def _token(self):
        p = os.path.join(self.jobs_dir, "hq.token")
        t = (read_text(p) or "").strip()
        if re.match(r"^[0-9a-fA-F]{16,}$", t):
            return t
        t = _secrets.token_hex(16)
        os.makedirs(self.jobs_dir, exist_ok=True)
        tmp = p + ".%d.tmp" % os.getpid()
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w") as f:
            f.write(t + "\n")
        os.chmod(tmp, 0o600)
        os.replace(tmp, p)
        return t

    # ----- CONFIG
    def cfg(self, key, default=None):
        for ln in read_lines(os.path.join(self.C, "CONFIG.md")):
            if not ln.startswith(key + ":"):
                continue
            v = ln[len(key) + 1:].strip()
            if v.startswith("("):
                v = ""
            v = re.sub(r"\s+\(.*$", "", v).rstrip()
            return v if v else default
        return default

    def remote_cfg(self):
        """(host công khai, [email được phép], aud, đội Access) — thiếu gì thì truy cập từ xa bị chặn."""
        host = (self.cfg("HQ_PUBLIC_HOST", "") or "").strip().lower()
        allow = [e for e in re.split(r"[,;\s]+", (self.cfg("HQ_ALLOW_EMAIL", "") or "").lower()) if "@" in e]
        aud = (self.cfg("HQ_ACCESS_AUD", "") or "").strip()
        team = (self.cfg("HQ_ACCESS_TEAM", "") or "").strip().lower()
        team = re.sub(r"^https?://", "", team).rstrip("/")
        return host, allow, aud, team

    def secrets_path(self):
        s = self.cfg("SECRETS", "") or os.path.join(os.path.expanduser("~"), ".izi-company", os.path.basename(self.root), "secrets.env")
        if s.startswith("~/"):
            s = os.path.join(os.path.expanduser("~"), s[2:])
        return s

    def rel(self, p):
        if not p:
            return p
        r = self.root.rstrip("/") + "/"
        return p[len(r):] if p.startswith(r) else p

    def abs(self, p):
        if not p:
            return p
        return p if p.startswith("/") else os.path.join(self.root, p)

    # ----- STATE của team con
    def team_state(self, path):
        lines = read_lines(path)
        if not lines:
            return None
        fields = {}
        for k in STATE_FIELDS:
            v = kv_lines(lines, k)
            if v:
                fields[k] = v
        last = None
        for ln in lines:
            if ln.startswith("- "):
                last = ln[2:]
        return {"status": kv_lines(lines, "STATUS") or None, "fields": fields,
                "reason": kv_lines(lines, "Lý do") or None, "todo": kv_lines(lines, "Cần làm") or None,
                # khối câu hỏi dưới công ty (SPEC §2): Loại QUYẾT|TAY, Phương án, Khuyên, Dự phòng
                "ask_kind": kv_lines(lines, "Loại") or None, "ask_options": kv_lines(lines, "Phương án") or None,
                "ask_recommend": kv_lines(lines, "Khuyên") or None, "ask_fallback": kv_lines(lines, "Dự phòng") or None,
                "last_log": short(last, 200) if last else None}

    # ----- INBOX
    def inbox_blocks(self):
        lines = read_lines(os.path.join(self.C, "INBOX.md"))
        blocks, cur = [], None
        for ln in lines:
            m = re.match(r"^### ([A-Z][A-Z0-9]*-\d+) \[(.*?)\]\s*(.*)$", ln)
            if m:
                cur = {"id": m.group(1), "status": m.group(2).strip(), "rest": m.group(3).strip(), "lines": []}
                blocks.append(cur)
                continue
            if re.match(r"^#{1,3} ", ln):
                cur = None
                continue
            if cur is not None:
                cur["lines"].append(ln)
        return blocks

    def labs(self):
        out = []
        if os.path.isdir(os.path.join(self.root, "lab")):
            out.append("lab")
        for d in sorted(glob.glob(os.path.join(self.root, "lab-*"))):
            if os.path.isdir(os.path.join(d, "scout")):
                out.append(os.path.basename(d))
        return out

    def lab_track(self, lab):
        for ln in read_lines(os.path.join(self.root, lab, "scout", "CONFIG.md")):
            if ln.startswith("TRACK:"):
                v = re.sub(r"\s+\(.*$", "", ln[6:].strip()).strip()
                return v or None
        return None

    def lab_ideas(self, lab):
        """Dòng IDEAS.md của lab → danh sách dict (đúng cột như awk của cmd_status)."""
        out = []
        for ln in read_lines(os.path.join(self.root, lab, "scout", "IDEAS.md")):
            f = ln.split("|")
            if len(f) <= 9:   # awk NF>8
                continue
            f = [x.strip() for x in f]
            if not f[1].startswith("IDEA-"):
                continue
            out.append({"id": f[1], "name": f[2], "score": to_int(f[5]), "verdict": f[6] or None, "status": f[7] or None, "round": f[8] or None})
        return out

    def resolve_refs(self, text, labs=None):
        labs = labs if labs is not None else self.labs()
        paths = [p for p in dict.fromkeys(re.findall(r"(?<![\w-])(lab(?:-[a-z0-9]+)*)/", text)) if p in labs]
        ideas_by_lab = {}
        out = []
        for m in re.finditer(r"(?<![\w-])(?:([A-Za-z][\w-]*):)?(IDEA-\d+)(?![\d{])", text):
            pre, iid = m.group(1), m.group(2)
            if pre:
                if pre in labs:
                    cands = [pre]
                elif "lab-" + pre in labs:
                    cands = ["lab-" + pre]
                else:
                    tr = [lb for lb in labs if (self.lab_track(lb) or "") == pre]
                    cands = tr[:1] or labs[:1]
            else:
                cands = []
                for lb in (paths or labs):
                    if lb not in ideas_by_lab:
                        ideas_by_lab[lb] = {x["id"] for x in self.lab_ideas(lb)}
                    if iid in ideas_by_lab[lb]:
                        cands.append(lb)
            for lb in cands:
                ref = "%s:%s" % (lb, iid)
                if ref not in out:
                    out.append(ref)
        return out

    def inbox_item(self, b, now, labs=None):
        rest = b["rest"]
        title, date = rest, None
        if " — " in rest:
            t, d = rest.rsplit(" — ", 1)
            if re.match(r"^\d{4}-\d{2}-\d{2}", d.strip()):
                title, date = t.strip(), d.strip()
        app = team = None
        options, recommended, rec_text, hint, answer, body = [], None, None, None, None, []
        meanwhile = None   # `Trong lúc chờ: <dự phòng CEO đã cho chạy>` → mục TAY không chặn công ty
        detail = None      # `Chi tiết: company/hr/REQ-nnn.md` (G7) → mở được qua /api/file?path=
        for ln in b["lines"]:
            s = ln.strip()
            m = re.match(r"^App:\s*(.*?)\s*(?:·\s*Team:\s*(.*))?$", s)
            if m and app is None and team is None:
                app, team = (m.group(1) or None), (m.group(2) or None)
                continue
            if re.match(r"^→\s*Trả lời:", s):
                answer = s.split(":", 1)[1].strip()
                continue
            if s.startswith("Trả lời:"):
                hint = s.split(":", 1)[1].strip()
                continue
            body.append(ln)
            if meanwhile is None and s.startswith("Trong lúc chờ:"):
                meanwhile = s.split(":", 1)[1].strip() or None
            if detail is None and s.startswith("Chi tiết:"):
                for tok in re.findall(r"company/[^\s`'\"),;·]+", s):
                    tok = tok.rstrip(".")
                    if FILE_PATH_RE.match(tok):
                        detail = tok
                        break
            m = re.match(r"^\s*([a-h])\)\s+(.+)", ln)
            if m:
                options.append({"key": m.group(1), "label": m.group(2).strip()})
            if s.startswith("Em khuyên:"):
                rec_text = s.split(":", 1)[1].strip()
                m = re.search(r"(?<![A-Za-z0-9])([a-h])\)", rec_text)
                recommended = m.group(1) if m else None
        while body and not body[0].strip():
            body.pop(0)
        while body and not body[-1].strip():
            body.pop()
        age = None
        if date:
            try:
                mid = time.mktime(time.strptime(date[:10], "%Y-%m-%d"))
                age = max(0, int(now - mid))
            except Exception:
                age = None
        text = "\n".join([b["rest"]] + b["lines"])
        return {"id": b["id"], "kind": b["id"].split("-")[0], "title": title, "date": date, "app": app, "team": team,
                "body": "\n".join(body), "options": options, "recommended": recommended, "recommend_text": rec_text,
                "reply_hint": hint, "answer": answer or None, "ideas": safe(lambda: self.resolve_refs(text, labs), []), "age_s": age,
                "meanwhile": meanwhile, "nonblocking": bool(meanwhile), "detail": detail}

    def inbox(self, now):
        labs = self.labs()
        opened, done = [], []
        for b in self.inbox_blocks():
            if b["status"] == "MỞ":
                opened.append(safe(lambda b=b: self.inbox_item(b, now, labs)))
            elif b["status"].startswith("XONG"):
                m = re.match(r"^XONG\s+(\S+?):\s*(.*)$", b["status"])
                title = re.sub(r"\s+—\s+\d{4}-\d{2}-\d{2}.*$", "", b["rest"]).strip()
                done.append({"id": b["id"], "title": title, "date": m.group(1) if m else None,
                             "result": (m.group(2) if m else b["status"][4:].strip()) or None})
        return [x for x in opened if x], done[:5]

    # ----- ORDERS
    def orders(self):
        out, cur = [], None
        for ln in read_lines(os.path.join(self.C, "ORDERS.md")):
            m = re.match(r"^### (O-\d+) \[(.*?)\]\s*(.*)$", ln)
            if m:
                cur = None
                if m.group(2).strip() != "MỞ":
                    continue
                rest = m.group(3).strip()
                job, date = rest, None
                if " — " in rest:
                    job, date = [x.strip() for x in rest.rsplit(" — ", 1)]
                cur = {"id": m.group(1), "job": job, "date": date, "lines": []}
                out.append(cur)
                continue
            if re.match(r"^#{1,3} ", ln):
                cur = None
                continue
            if cur is not None:
                cur["lines"].append(ln)
        return [{"id": o["id"], "job": o["job"], "date": o["date"], "text": "\n".join(o["lines"]).strip()} for o in out]

    def ceo_orders(self, limit=8):
        """Lời anh giao thẳng CEO (mục ORDERS của việc `company`), mới nhất trước — cả mục đã xong để Trụ sở hiện câu
        trả lời. Tiêu đề có thể có nhiều nhãn: `### O-2 [HẾT HIỆU LỰC …] [XONG 2026-12-06: …] company — 2026-12-06 00:30`."""
        out, cur = [], None
        for ln in read_lines(os.path.join(self.C, "ORDERS.md")):
            m = re.match(r"^### (O-\d+) ((?:\[[^\]]*\]\s*)+)(.*)$", ln)
            if m:
                cur = None
                rest = m.group(3).strip()
                job, date = rest, None
                if " — " in rest:
                    job, date = [x.strip() for x in rest.rsplit(" — ", 1)]
                if job != "company":
                    continue
                tags = [t.strip() for t in re.findall(r"\[([^\]]*)\]", m.group(2))]
                status, result, rdate = "open", None, None
                for t in tags:
                    if t == "MỞ":
                        continue
                    x = re.match(r"^(XONG|HẾT HIỆU LỰC)\s*(\d{4}-\d{2}-\d{2}(?: \d{1,2}:\d{2})?)?\s*(?::\s*(.*))?$",
                                 unicodedata.normalize("NFC", t))
                    st = "void" if x and x.group(1) != "XONG" else "done"
                    if status == "open" or st == "void":   # HẾT HIỆU LỰC thắng XONG
                        status = st
                        rdate = x.group(2) if x else None
                        result = ((x.group(3) if x else t) or "").strip() or None
                cur = {"id": m.group(1), "date": date, "status": status, "result": result, "result_date": rdate, "lines": []}
                out.append(cur)
                continue
            if re.match(r"^#{1,3} ", ln):
                cur = None
                continue
            if cur is not None:
                cur["lines"].append(ln)
        res = []
        for o in out[:limit]:
            o["text"] = "\n".join(o.pop("lines")).strip()
            res.append(o)
        return res

    # ----- PORTFOLIO
    def apps(self):
        out = []
        for ln in read_lines(os.path.join(self.C, "PORTFOLIO.md")):
            f = ln.split("|")
            if len(f) <= 6:   # awk NF>6
                continue
            f = [x.strip() for x in f]
            slug = f[1]
            if not slug or slug == "App" or re.match(r"^-+$", slug):
                continue
            g = lambda i: (f[i] if i < len(f) and f[i] else None)
            out.append({"slug": slug, "idea": g(2), "stage": g(3), "marketing": g(4), "dir": g(5),
                        "release": g(6), "next": g(7), "updated": g(8)})
        return out

    @staticmethod
    def count_col(path, n, rx):
        """Như count_col của company.sh: đếm hàng có ô thứ n khớp rx — so cả ô lẫn status_word của ô (`merged (abc)` → merged)."""
        lines = read_lines(path)
        if not lines:
            return None
        r = re.compile("^(" + rx + ")$")
        c = 0
        for ln in lines[2:]:
            f = ln.split("|")
            # awk -F'|' $(n+1) = phần tử thứ n sau khi tách (phần tử 0 là chuỗi rỗng trước dấu | đầu)
            if len(f) > 3 and len(f) > n and (r.match(f[n].strip()) or r.match(status_word(f[n]))):
                c += 1
        return c

    def portfolio(self):
        out = []
        for a in self.apps():
            d = self.abs(a["dir"]) if a["dir"] else None
            q = os.path.join(d, "qa") if d else None
            feats = bugs = None
            if q and os.path.isfile(os.path.join(q, "FEATURES.md")):
                fp = os.path.join(q, "FEATURES.md")
                feats = {"merged": self.count_col(fp, 5, "merged"), "doing": self.count_col(fp, 5, "in_progress|in_review|approved"),
                         "todo": self.count_col(fp, 5, "todo"), "dropped": self.count_col(fp, 5, "dropped")}
            if q and os.path.isfile(os.path.join(q, "BUGS.md")):
                bp = os.path.join(q, "BUGS.md")
                bugs = {p: 0 for p in ("urgent", "high", "medium", "low")}
                for ln in read_lines(bp)[2:]:
                    f = ln.split("|")
                    if len(f) <= 6:
                        continue
                    pr, st = f[2].strip(), f[5].strip()
                    if pr in bugs and re.match(r"^(open|reopened|in_progress|in_review)$", st):
                        bugs[pr] += 1
                bugs["done"] = self.count_col(bp, 5, "done")
            item = dict(a)
            item.update({"features": feats, "bugs": bugs, "office": bool(q and os.path.isdir(q)),
                         "state": safe(lambda: self.team_state(os.path.join(q, "STATE.md"))) if q else None,
                         "mkt_state": safe(lambda: self.team_state(os.path.join(d, "mkt", "STATE.md"))) if d else None})
            out.append(item)
        return out

    def labs_state(self):
        out = []
        for lab in self.labs():
            ideas = safe(lambda: self.lab_ideas(lab), [])
            cnt = {k: 0 for k in ("validated", "approved", "parked", "killed")}
            for i in ideas:
                if i["status"] in cnt:
                    cnt[i["status"]] += 1
            top = sorted(ideas, key=lambda i: -(i["score"] or 0))[:3]
            out.append({"name": lab, "track": safe(lambda: self.lab_track(lab)),
                        "state": safe(lambda: self.team_state(os.path.join(self.root, lab, "scout", "STATE.md"))),
                        "ideas": cnt if ideas else {k: 0 for k in cnt}, "top": top})
        return out

    # ----- nhân sự (company/STAFF.md, company/hr/REQ-*.md — docs/hr/SPEC.md §4.1, §4.2, §9)
    def staff_members(self):
        """Dòng NV-<nnn> của company/STAFF.md (cột như awk -F'|': $2 Mã … $11 Ghi chú)."""
        out = []
        for ln in read_lines(os.path.join(self.C, "STAFF.md"), 512 * 1024):
            f = ln.split("|")
            if len(f) < 4:
                continue
            f = [x.strip() for x in f]
            if not re.match(r"^NV-\d+$", f[1]):
                continue
            g = lambda i: (f[i] if i < len(f) and f[i] else None)
            pf = re.match(r"^(\d+)\s*/\s*(\d+)$", g(9) or "")
            out.append({"id": f[1], "role": g(2), "name": g(3), "plugin": g(4), "hired": g(5), "req": g(6),
                        "status": g(7), "jobs": to_int(g(8), 0), "pass": int(pf.group(1)) if pf else 0,
                        "fail": int(pf.group(2)) if pf else 0, "note": g(10)})
        return out

    def staff_names(self):
        """vai → Tên (mọi dòng của STAFF.md; dòng đang làm thắng dòng đã nghỉ cùng vai)."""
        out = {}
        for m in self.staff_members():
            r = m["role"] or ""
            if not STAFF_ROLE_RE.match(r) or r in BASE_KINDS:
                continue
            if r not in out or m["status"] in ("thử việc", "chính thức"):
                out[r] = m["name"] or r
        return out

    def staff_reqs(self):
        """REQ chưa kết thúc (mã tăng dần) + 5 REQ kết thúc gần nhất."""
        opened, ended = [], []
        for p in glob.glob(os.path.join(self.C, "hr", "REQ-*.md")):
            m = re.match(r"^(REQ-(\d+))\.md$", os.path.basename(p))
            if not m or not os.path.isfile(p):
                continue
            lines = read_lines(p, 256 * 1024)
            title = None
            for ln in lines[:5]:
                if ln.startswith("# "):
                    title = re.sub(r"^REQ-\d+\s*", "", ln[2:].strip())
                    title = re.sub(r"\s+—\s+\d{4}-\d{2}-\d{2}.*$", "", title).strip() or None
                    break

            def field(k):
                v = kv_lines(lines, k)
                if not v:
                    return None
                return re.sub(r"\s+\(hoặc:.*$", "", v).strip() or None
            src = field("Nguồn") or ""
            app = re.search(r"(?:^|·)\s*App:\s*([^·]+?)\s*(?:·|$)", src)
            g7 = re.search(r"\bG7:\s*(G7-\d+)", src)
            st = field("Trạng thái")
            item = {"id": m.group(1), "title": title, "status": st, "app": app.group(1).strip() if app else None,
                    "g7": g7.group(1) if g7 else None, "conclusion": field("Kết luận")}
            key = (mtime(p) or 0, int(m.group(2)))
            (ended if st and REQ_ENDED_RE.match(st) else opened).append((key, item))
        opened.sort(key=lambda x: x[0][1])
        ended.sort(key=lambda x: x[0], reverse=True)
        return [x[1] for x in opened] + [x[1] for x in ended[:5]]

    def staff(self):
        return {"members": safe(self.staff_members, []) or [], "reqs": safe(self.staff_reqs, []) or []}

    def job_name_ok(self, j):
        """Tên việc hợp lệ: loại gốc, hoặc <app>.<vai> với vai có trong company/STAFF.md."""
        if not isinstance(j, str):
            return False
        if JOB_RE.match(j):
            return True
        m = STAFF_JOB_RE.match(j)
        return bool(m and m.group(1) not in BASE_KINDS and m.group(1) in (safe(self.staff_names, {}) or {}))

    # ----- việc chạy nền
    @staticmethod
    def team_of(kind):
        """loại việc → (team, thư mục STATE con | vai). Vai izi-company không có STATE riêng: thư mục `.izi-company`
        (không có STATE.md) để không hiện nhầm STATE của team code — khớp job_state_dir của company.sh.
        Loại ngoài danh sách gốc = vai nhân viên do HR tuyển (company/STAFF.md) → ("izi-staff", vai)."""
        if kind in ("scout", "spec", "review"):
            return "izi-scout", "scout"
        if kind in ("mkt", "mkttick"):
            return "izi-marketing", "mkt"
        if kind in COMPANY_ROLES:
            return "izi-company", kind
        if kind not in BASE_KINDS and STAFF_ROLE_RE.match(str(kind or "")):
            return "izi-staff", kind
        return "izi-team", "qa"

    def job_file(self, name):
        d = {}
        for ln in read_lines(os.path.join(self.jobs_dir, name + ".job")):
            if "=" in ln:
                k, v = ln.split("=", 1)
                if k and k not in d:
                    d[k] = v
        return d

    def job_info(self, name, now, maxh, slugs=()):
        d = self.job_file(name)
        if not d:
            return None
        pid, start = to_int(d.get("pid")), to_int(d.get("start"))
        kind = name.rsplit(".", 1)[-1]
        app = name.rsplit(".", 1)[0]
        team, sub = self.team_of(kind)
        role = sub if team in ("izi-company", "izi-staff") else None
        if role:
            sub = ".izi-company"
        if team == "izi-staff":
            role_label = (safe(self.staff_names, {}) or {}).get(kind) or kind
        else:
            role_label = COMPANY_ROLES.get(role) if role else None
        wdir = d.get("dir") or ""
        exit_code = end = None
        if pid and pid_alive(pid):
            status = "STALE" if start and now - start > maxh * 3600 else "RUNNING"
        else:
            status = "EXITED"
            ef = os.path.join(self.jobs_dir, name + ".exit")
            exit_code = to_int(read_text(ef, 64))
            end = mtime(ef)
        elapsed = (now - start) if (start and status != "EXITED") else ((end - start) if (start and end) else None)
        return {"name": name, "app": app, "kind": kind, "team": team, "status": status, "exit": exit_code,
                "start": start, "end": end, "elapsed_s": elapsed, "pid": pid, "dir": self.rel(wdir) or None,
                "log": d.get("log") or None, "prompt": d.get("prompt") or None, "sid": d.get("sid") or None,
                "resumed": d.get("resumed") == "1", "role": role, "role_label": role_label,
                "_absdir": wdir, "_statedir": os.path.join(wdir, sub) if wdir else None,
                "office": bool(app in slugs and wdir and os.path.isdir(os.path.join(wdir, "qa")))}

    def tick_info(self):
        d = {}
        for ln in read_lines(os.path.join(self.jobs_dir, ".tick-last")):
            if "=" in ln:
                k, v = ln.split("=", 1)
                d[k.strip()] = v.strip()
        if not d:
            return None
        pid = to_int(d.get("pid"))
        running = os.path.isdir(os.path.join(self.jobs_dir, ".tick.lock")) and bool(pid) and pid_alive(pid)
        return {"running": running, "start": to_int(d.get("start")), "end": to_int(d.get("end")), "rc": to_int(d.get("rc")),
                "reason": d.get("reason") or None, "sid": d.get("sid") or None, "log": d.get("log") or None, "pid": pid}

    def feed_for(self, name, info=None):
        """JobFeed của việc (tạo lại khi việc được mở lại: start/sid/dir đổi)."""
        if name == "tick":
            t = self.tick_info() or {}
            key = ("tick", t.get("start"), t.get("sid"), self.root)
            args = (name, "điều phối", self.root, t.get("sid"), t.get("start"), t.get("end"))
        else:
            if info is None:
                info = self.job_info(name, int(time.time()), self.max_hours())
            if not info:
                return None
            end = info["end"] if info["status"] == "EXITED" else None
            key = (name, info["start"], info["sid"], info["_absdir"])
            args = (name, info["team"], info["_absdir"], info["sid"], info["start"], end)
        with self.feeds_lock:
            f = self.feeds.get(name)
            if f is None or f._key != key:
                f = JobFeed(self, *args)
                f._key = key
                self.feeds[name] = f
        return f

    def max_hours(self):
        return to_int(self.cfg("MAX_JOB_HOURS", "12"), 12) or 12

    def job_msgs(self, name):
        done = {}
        for ln in read_lines(os.path.join(self.jobs_dir, name + ".msgs.done")):
            try:
                d = json.loads(ln)
                done[str(d.get("id"))] = d
            except Exception:
                pass
        out = []
        for ln in read_lines(os.path.join(self.jobs_dir, name + ".msgs")):
            try:
                d = json.loads(ln)
            except Exception:
                continue
            if not isinstance(d, dict):
                continue
            dn = done.get(str(d.get("id"))) or {}
            out.append({"id": d.get("id"), "ts": to_int(d.get("ts")), "mode": d.get("mode"), "text": d.get("text"),
                        "delivered_ts": to_int(dn.get("ts")), "delivered_to": dn.get("agent")})
        return out

    def dot_agents(self, statedir, now):
        out = []
        for a in sorted(glob.glob(os.path.join(statedir or "", ".agents", "*"))):
            if not os.path.isfile(a):
                continue
            d = {}
            for ln in read_lines(a, 64 * 1024):
                if "=" in ln:
                    k, v = ln.split("=", 1)
                    d.setdefault(k, v)
            t = strip_prefix_type(d.get("agent_type")) or "agent"
            out.append({"id": os.path.basename(a), "type": t, "label": t, "desc": d.get("description") or "",
                        "since": to_int(d.get("started"))})
        return out

    def jobs(self, now):
        maxh = self.max_hours()
        slugs = {a["slug"] for a in safe(self.apps, [])}
        live, dead = [], []
        for f in sorted(glob.glob(os.path.join(self.jobs_dir, "*.job"))):
            name = os.path.basename(f)[:-4]
            if name.startswith("."):
                continue
            info = safe(lambda: self.job_info(name, now, maxh, slugs))
            if not info:
                continue
            (dead if info["status"] == "EXITED" else live).append(info)
        live.sort(key=lambda j: -(j["start"] or 0))
        dead.sort(key=lambda j: -(j["end"] or j["start"] or 0))
        out = []
        for info in live + dead[:12]:
            running = info["status"] != "EXITED"
            info["state"] = safe(lambda: self.team_state(os.path.join(info["_statedir"], "STATE.md"))) if info["_statedir"] else None
            feed = safe(lambda: self.feed_for(info["name"], info))
            if feed is not None:
                safe(feed.update)
            if running:
                info["agents"] = (feed.agents() if feed is not None and feed.found else safe(lambda: self.dot_agents(info["_statedir"], now), [])) or []
            else:
                info["agents"] = []
            info["tokens"] = feed.tokens_copy() if feed is not None and feed.found else None
            info["msgs"] = safe(lambda: self.job_msgs(info["name"]), [])
            out.append({k: v for k, v in info.items() if not k.startswith("_")})
        return out

    # ----- phần còn lại của state
    def company_state(self):
        st = read_lines(os.path.join(self.C, "STATE.md"))
        return {"name": self.cfg("TÊN", os.path.basename(self.root)), "status": kv_lines(st, "STATUS"),
                "root": self.root, "workspace": os.path.basename(self.root),
                "last_turn": kv_lines(st, "Lượt gần nhất"), "last_report": kv_lines(st, "Báo cáo gần nhất"),
                "max_job_hours": self.max_hours()}

    def launchd_label(self):
        b = os.path.basename(self.root).encode("utf-8")
        return "io.izisoft.company." + "".join(chr(c) if (48 <= c <= 57 or 65 <= c <= 90 or 97 <= c <= 122) else "-" for c in b)

    def schedule(self):
        plist = os.path.join(os.path.expanduser("~"), "Library", "LaunchAgents", self.launchd_label() + ".plist")
        interval = to_int(read_text(os.path.join(self.jobs_dir, ".cron-interval"), 64))
        seen = to_int(read_text(os.path.join(self.jobs_dir, ".tick-seen"), 64))
        return {"cron": os.path.isfile(plist), "interval_min": interval, "last_seen": seen,
                "next_eta": (seen + interval * 60) if (seen and interval) else None, "tick": safe(self.tick_info)}

    def chrome(self):
        t, v = self.chrome_cache
        if v is None or time.time() - t > 5:
            try:
                v = subprocess.run(["pgrep", "-x", "Google Chrome"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=3).returncode == 0
            except Exception:
                v = None
            self.chrome_cache = (time.time(), v)
        return {"profile": self.cfg("CHROME_PROFILE_DIR") or None, "paired": bool(self.cfg("CHROME_DEVICE_ID")), "running": v}

    def state_log(self):
        out = []
        for ln in section(read_lines(os.path.join(self.C, "STATE.md")), "Nhật ký"):
            if not ln.startswith("- "):
                continue
            s = ln[2:].strip()
            m = re.match(r"^(\d{4}-\d{2}-\d{2}|\d{2}-\d{2})(?:\s+(\d{1,2}:\d{2}))?\s+(.*)$", s) or re.match(r"^()(\d{1,2}:\d{2})\s+(.*)$", s)
            if m:
                t = " ".join(x for x in (m.group(1), m.group(2)) if x)
                text = m.group(3)
            else:
                t, text = None, s
            text = re.sub(r"^tick\s*[:·]\s*", "", text)
            out.append({"t": t, "text": text})
        return list(reversed(out[-30:]))

    def state_next(self):
        return [ln[2:].strip() for ln in section(read_lines(os.path.join(self.C, "STATE.md")), "Việc kế tiếp") if ln.startswith("- ")]

    def decisions(self):
        rows = []
        for c in table_rows(read_lines(os.path.join(self.C, "DECISIONS.md"))):
            if len(c) < 4 or c[0] in ("Ngày", ""):
                continue
            g = lambda i: c[i] if i < len(c) else None
            # cột 6 `Mã` (D-<n>, chỉ dòng của CEO / điều phối tự chọn); dòng 5 ô cũ hoặc ô trống → None
            code = g(5) or None
            if code and not re.match(r"^D-\d+$", code):
                code = None
            rows.append({"date": g(0), "who": g(1), "app": g(2), "what": g(3), "why": g(4), "code": code})
        return list(reversed(rows[-20:]))

    def latest_report(self, date=None):
        rd = os.path.join(self.C, "reports")
        if date:
            p = os.path.join(rd, date + ".md")
            return p if os.path.isfile(p) else None
        files = sorted(f for f in glob.glob(os.path.join(rd, "*.md")) if os.path.isfile(f))
        return files[-1] if files else None

    def report(self):
        p = self.latest_report()
        if not p:
            return None
        return {"date": os.path.basename(p)[:-3], "path": self.rel(p), "head": "\n".join(read_lines(p, 64 * 1024)[:12])}

    def build_state(self):
        now = int(time.time())
        inbox, done = safe(lambda: self.inbox(now), ([], []))
        return {
            "now": now, "version": VERSION,
            "company": safe(self.company_state, {"name": os.path.basename(self.root), "status": None, "root": self.root,
                                                  "workspace": os.path.basename(self.root), "last_turn": None, "last_report": None}),
            "schedule": safe(self.schedule),
            "chrome": safe(self.chrome),
            "hq": {"port": self.port},
            "inbox": inbox, "inbox_done": done,
            "orders": safe(self.orders, []),
            "ceo": safe(self.ceo_orders, []),
            "portfolio": safe(self.portfolio, []),
            "labs": safe(self.labs_state, []),
            "jobs": safe(lambda: self.jobs(now), []),
            "next": safe(self.state_next, []),
            "log": safe(self.state_log, []),
            "decisions": safe(self.decisions, []),
            "report": safe(self.report),
            "staff": safe(self.staff, {"members": [], "reqs": []}),
            "summary": safe(lambda: self.summaries(now), {}),
            "tabs": self.reg.tab_list(),
            "ext_errors": list(self.reg.errors),
        }

    def state(self):
        with self.state_lock:
            t, s = self.state_cache
            if s is None or time.time() - t >= 1.0:
                s = self.build_state()
                self.state_cache = (time.time(), s)
            return s

    def invalidate(self):
        with self.state_lock:
            self.state_cache = (0.0, None)

    # ----- chi tiết mục chờ
    def idea_detail(self, ref):
        lab, iid = ref.split(":", 1)
        row = next((x for x in self.lab_ideas(lab) if x["id"] == iid), {})
        sd = os.path.join(self.root, lab, "scout")
        cards = sorted(glob.glob(os.path.join(sd, "ideas", iid + "-*.md")) + glob.glob(os.path.join(sd, "ideas", iid + ".md")))
        card = cards[0] if cards else None
        pitch = against = None
        if card:
            pitch, against = self.card_lines(read_lines(card))
        validation = None
        for ln in read_lines(os.path.join(sd, "handoff", iid, "VALIDATION.md")):
            s = ln.replace("**", "").strip()
            if s.startswith("Kết luận:"):
                validation = s.split(":", 1)[1].strip() or None
                break
        return {"ref": ref, "lab": lab, "id": iid, "name": row.get("name"), "score": row.get("score"), "verdict": row.get("verdict"),
                "status": row.get("status"), "round": row.get("round"), "pitch": short(pitch, 400) if pitch else None,
                "against": short(against, 600) if against else None, "validation": validation, "card": self.rel(card) if card else None}

    @staticmethod
    def card_lines(lines):
        def next_nonempty(i):
            for ln in lines[i + 1:]:
                if ln.strip().startswith("#"):
                    return None
                if ln.strip():
                    return re.sub(r"^[-*]\s+", "", ln.strip())
            return None

        def clean(s):
            return re.sub(r"^[-*>\s]*(\*\*)?", "", s).replace("**", "").strip()

        pitch = against = None
        for i, ln in enumerate(lines):
            s = clean(ln)
            if pitch is None:
                if s.startswith("Một câu:") and s.split(":", 1)[1].strip():
                    pitch = s.split(":", 1)[1].strip()
                elif ln.startswith("#") and "một câu" in ln.lower():
                    pitch = next_nonempty(i)
        if pitch is None:   # dòng không rỗng đầu tiên sau tiêu đề # (bỏ dòng thuộc tính `Khoá: giá trị`)
            h = next((i for i, ln in enumerate(lines) if ln.startswith("# ")), None)
            if h is not None:
                for ln in lines[h + 1:]:
                    s = ln.strip()
                    if not s or s.startswith("#"):
                        if s.startswith("#"):
                            break
                        continue
                    if re.match(r"^[\wÀ-ỹ ]{1,30}:", s):
                        continue
                    pitch = s
                    break
        # tiêu đề chứa KHÔNG làm / Lý do mạnh nhất → dòng không rỗng đầu tiên dưới nó; không có thì dòng `Lý do mạnh nhất…: …`
        for i, ln in enumerate(lines):
            if ln.startswith("#") and ("không làm" in ln.lower() or "lý do mạnh nhất" in ln.lower()):
                against = next_nonempty(i)
                if against:
                    break
        if not against:
            for ln in lines:
                s = clean(ln)
                if s.lower().startswith("lý do mạnh nhất") and ":" in s:
                    against = s.split(":", 1)[1].strip() or None
                    if against:
                        break
        return pitch, against

    def inbox_detail(self, iid):
        now = int(time.time())
        labs = self.labs()
        for b in self.inbox_blocks():
            if b["id"] == iid and b["status"] == "MỞ":
                item = self.inbox_item(b, now, labs)
                ideas = [d for d in (safe(lambda r=r: self.idea_detail(r)) for r in item["ideas"]) if d]
                return {"item": item, "ideas": ideas}
        return None

    # ----- log và file
    def job_log_path(self, name):
        if name == "tick":
            t = self.tick_info() or {}
            p = t.get("log")
            if not p:   # bản company.sh chưa ghi .tick-last: lấy log lượt mới nhất
                logs = sorted(glob.glob(os.path.join(self.C, "runs", "*", "tick-*.log")))
                p = logs[-1] if logs else None
        else:
            p = self.job_file(name).get("log")
        if not p:
            return None
        p = os.path.realpath(self.abs(p))
        rr = os.path.realpath(self.root)
        return p if p.startswith(rr + os.sep) else None

    def safe_file(self, rel):
        """Đường dẫn tương đối được phép (FILE_PATH_RE) → đường dẫn thật nằm trong company/ (không theo symlink ra ngoài), hoặc None."""
        if not isinstance(rel, str) or not FILE_PATH_RE.match(rel) or "/../" in "/" + rel + "/" or "/./" in "/" + rel + "/":
            return None
        p = os.path.realpath(os.path.join(self.root, rel))
        cr = os.path.realpath(self.C)
        hr = os.path.join(cr, "hr")
        if not (p == os.path.join(cr, "STAFF.md") or p.startswith(hr + os.sep)):
            return None
        if not FILE_PATH_RE.match(os.path.relpath(p, os.path.realpath(self.root)).replace(os.sep, "/")):
            return None
        return p if os.path.isfile(p) else None

    def file_path(self, name, date=None):
        m = {"inbox": "INBOX.md", "decisions": "DECISIONS.md", "state": "STATE.md", "orders": "ORDERS.md"}
        if name == "report":
            return self.latest_report(date)
        return os.path.join(self.C, m[name]) if name in m else None

    # ----- hành động
    def run_cs(self, args):
        env = dict(os.environ)
        env["IZI_COMPANY_ROOT"] = self.root
        try:
            r = subprocess.run(["bash", self.company_sh] + list(args), cwd=self.root, env=env, stdin=subprocess.DEVNULL,
                               stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=60)
            return r.returncode, r.stdout.decode("utf-8", "replace")
        except subprocess.TimeoutExpired as e:
            out = e.output.decode("utf-8", "replace") if e.output else ""
            return 124, out + "\n(quá 60 giây — đã dừng chờ)"
        except Exception as e:
            return 127, "không chạy được company.sh: %s" % e.__class__.__name__

    def log_action(self, action, summary, rc, who=None, heavy=False):
        """company/runs/hq-actions.log: `YYYY-MM-DD HH:MM:SS <action> <tóm tắt ≤120> rc=<rc>[ nặng][ từ xa: <email>]`."""
        try:
            d = os.path.join(self.C, "runs")
            os.makedirs(d, exist_ok=True)
            line = "%s %s %s rc=%s%s%s\n" % (time.strftime("%Y-%m-%d %H:%M:%S"), action, self.masker.text(short(summary, 120)), rc,
                                            " nặng" if heavy else "", " từ xa: %s" % who if who else "")
            with open(os.path.join(d, "hq-actions.log"), "a", encoding="utf-8") as f:
                f.write(line)
        except Exception:
            pass


def clean_ctrl(s, keep_newline):
    s = str(s).replace("\r\n", "\n").replace("\r", "\n")
    if not keep_newline:
        s = s.replace("\n", " ")
    return "".join(ch for ch in s if ch == "\n" or not (ord(ch) < 32 or 127 <= ord(ch) < 160))


CORE_ACTIONS = ("pause", "resume", "kick", "answer", "stop", "restart", "msg", "office", "ceo")


def validate_action(body, job_ok=None):
    """Thân POST → (action, args cho company.sh, tóm tắt) hoặc ném ValueError(lý do).
    job_ok: hàm kiểm tên việc (mặc định chỉ loại gốc; HQ.job_name_ok nhận thêm vai nhân viên trong STAFF.md)."""
    if not isinstance(body, dict):
        raise ValueError("thân phải là JSON object")
    a = body.get("action")

    def job():
        j = body.get("job")
        if not isinstance(j, str) or not (job_ok(j) if job_ok else JOB_RE.match(j)):
            raise ValueError("job sai")
        return j

    if a in ("pause", "resume"):
        return a, [a, "anh"], ""
    if a == "kick":
        return a, ["kick"], ""
    if a == "answer":
        i, ans = body.get("id"), body.get("answer")
        if not isinstance(i, str) or not INBOX_ID_RE.match(i):
            raise ValueError("id sai")
        if not isinstance(ans, str):
            raise ValueError("thiếu answer")
        ans = clean_ctrl(ans, False).strip()
        if not ans or len(ans) > 1000:
            raise ValueError("answer rỗng hoặc dài quá 1000 ký tự")
        return a, ["answer", i, ans], "%s %s" % (i, ans)
    if a in ("stop", "restart"):
        j = job()
        return a, [a, j], j
    if a == "msg":
        j, mode, text = job(), body.get("mode"), body.get("text")
        if mode not in ("inject", "resume", "next"):
            raise ValueError("mode sai")
        if not isinstance(text, str):
            raise ValueError("thiếu text")
        text = clean_ctrl(text, True).strip()
        if not text or len(text) > 2000:
            raise ValueError("text rỗng hoặc dài quá 2000 ký tự")
        return a, ["msg", j, mode, text], "%s %s %s" % (j, mode, text)
    if a == "ceo":
        text = body.get("text")
        if not isinstance(text, str):
            raise ValueError("thiếu text")
        text = clean_ctrl(text, True).strip()
        if not text or len(text) > 2000:
            raise ValueError("text rỗng hoặc dài quá 2000 ký tự")
        return a, ["ceo", text], text
    if a == "office":
        s = body.get("slug")
        if not isinstance(s, str) or not SLUG_RE.match(s):
            raise ValueError("slug sai")
        return a, ["office", s], s
    raise ValueError("action không hợp lệ")


# ---------------------------------------------------------------- HTTP
MISSING_HTML = """<!doctype html><html lang="vi"><head><meta charset="utf-8"><title>Trụ sở</title>
<meta name="viewport" content="width=device-width,initial-scale=1"></head>
<body style="background:#0F1218;color:#E8ECF4;font:15px system-ui,sans-serif;padding:24px">
<h1 style="font-size:18px">Trụ sở izi-company</h1>
<p>Server đang chạy nhưng thiếu hq.html cạnh hq.py. Chạy lại <code>/company-setup check</code> để chép trang.</p>
<p>API: <a style="color:#9DBBFF" href="/api/state">/api/state</a></p></body></html>"""


def ui_tags(ui_dir):
    """Thẻ thay cho <!--HQ_UI-->: app.css rồi các *.js có thật theo UI_ORDER (+ *.js khác theo tên, sau cùng)."""
    try:
        files = set(f for f in os.listdir(ui_dir) if UI_RE.match(f) and os.path.isfile(os.path.join(ui_dir, f)))
    except Exception:
        files = set()
    out = []
    if "app.css" in files:
        out.append('<link rel="stylesheet" href="/ui/app.css">')
    js = [n + ".js" for n in UI_ORDER if n + ".js" in files]
    js += sorted(f for f in files if f.endswith(".js") and f not in js)
    out += ['<script src="/ui/%s"></script>' % f for f in js]
    return "\n".join(out)


class Handler(BaseHTTPRequestHandler):
    server_version = "izi-hq/" + VERSION
    sys_version = ""

    def log_message(self, *a):
        pass

    @property
    def hq(self):
        return self.server.hq

    def _port(self):
        return self.server.server_address[1]

    def _host_ok(self):
        """Cục bộ (127.0.0.1/localhost đúng cổng) → True; Host công khai có JWT Access hợp lệ → True (ghi self.remote).
        Còn lại → False, lý do ở self.deny_reason."""
        self.remote = None
        self.deny_reason = "Host không hợp lệ"
        h = (self.headers.get("Host", "") or "").strip().lower()
        p = self._port()
        if h in ("127.0.0.1:%d" % p, "localhost:%d" % p):
            return True
        host, allow, aud, team = self.hq.remote_cfg()
        if not host or h not in (host, host + ":443"):
            return False
        if not (allow and aud and team):
            self.deny_reason = "chưa cấu hình truy cập từ xa (HQ_ALLOW_EMAIL, HQ_ACCESS_AUD, HQ_ACCESS_TEAM)"
            return False
        tok = self.headers.get("Cf-Access-Jwt-Assertion", "")
        if not tok:
            m = re.search(r"(?:^|;\s*)CF_Authorization=([^;\s]+)", self.headers.get("Cookie", "") or "")
            tok = m.group(1) if m else ""
        try:
            self.remote = ACCESS.verify(tok, team, aud, allow)
        except ValueError as e:
            self.deny_reason = "từ xa: %s" % e
            return False
        return True

    def _origins(self):
        p = self._port()
        if self.remote:
            return ("https://%s" % self.hq.remote_cfg()[0],)
        return ("http://127.0.0.1:%d" % p, "http://localhost:%d" % p)

    def _sec_headers(self, cache, extra=None):
        self.send_header("Cache-Control", cache)
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("Referrer-Policy", "no-referrer")
        for k, v in (extra or {}).items():
            if isinstance(k, str) and re.match(r"^[A-Za-z][A-Za-z0-9-]*$", k) and k.lower() not in (
                    "cache-control", "content-length", "content-type", "set-cookie", "access-control-allow-origin"):
                self.send_header(k, re.sub(r"[\r\n]", " ", str(v)))

    def _send(self, code, body, ctype, extra=None, cache="no-store"):
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self._sec_headers(cache, extra)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def json(self, obj, code=200):
        body = json.dumps(self.hq.masker.obj(obj), ensure_ascii=False).encode("utf-8")
        self._send(code, body, "application/json; charset=utf-8")

    def err(self, code, msg):
        self.json({"ok": False, "error": msg}, code)

    def do_GET(self):
        try:
            if not self._host_ok():
                return self.err(403, self.deny_reason)
            u = urlparse(self.path)
            q = {k: v[-1] for k, v in parse_qs(u.query).items()}
            path = u.path
            if path in ("/", "/index.html"):
                html = read_text(self.hq.html_path, 8 * 1024 * 1024)
                html = html.replace("__HQ_TOKEN__", self.hq.token or "").replace("__HQ_REMOTE__", self.remote or "") if html is not None else MISSING_HTML
                html = html.replace("<!--HQ_UI-->", ui_tags(self.hq.ui_dir), 1)
                return self._send(200, html.encode("utf-8"), "text/html; charset=utf-8")
            if path.startswith("/ui/"):
                return self.ui(path[4:])
            if path == "/api/ping":
                d = {"ok": True, "version": VERSION, "name": self.hq.cfg("TÊN", os.path.basename(self.hq.root))}
                if self.remote:
                    d["remote"] = self.remote
                return self.json(d)
            if path == "/api/state":
                return self.json(self.hq.state())
            if path == "/api/feed":
                return self.feed(q)
            if path == "/api/log":
                return self.log(q)
            if path.startswith("/api/inbox/"):
                iid = path[len("/api/inbox/"):]
                if not INBOX_ID_RE.match(iid):
                    return self.err(404, "không có mục")
                d = self.hq.inbox_detail(iid)
                return self.json(d) if d else self.err(404, "không có mục %s đang mở" % iid)
            if path == "/api/file":
                return self.file(q)
            # mảng: get (đúng đường dẫn) → get_prefix (dài trước) → raw_prefix → 404
            fn = self.hq.reg.find_get(path)
            if fn is not None:
                code, obj = fn(self.hq, q, path)
                if isinstance(obj, str):
                    obj = {"ok": code < 400, "error": obj} if code >= 400 else {"ok": True, "text": obj}
                return self.json(obj if obj is not None else {}, code)
            fn = self.hq.reg.find_raw(path)
            if fn is not None:
                return self.raw(fn(self.hq, q, path, self.headers))
            return self.err(404, "không có")
        except Exception as e:
            try:
                self.err(500, "lỗi server: %s" % e.__class__.__name__)
            except Exception:
                pass

    do_HEAD = do_GET

    def ui(self, name):
        """/ui/<tên>: file js/css của trang trong hq-ui/ (tên khớp UI_RE, không đường dẫn con)."""
        if not UI_RE.match(name or ""):
            return self.err(404, "không có")
        p = os.path.join(self.hq.ui_dir, name)
        try:
            with open(p, "rb") as f:
                body = f.read(4 * 1024 * 1024)
        except Exception:
            return self.err(404, "không có")
        ctype = "text/css; charset=utf-8" if name.endswith(".css") else "text/javascript; charset=utf-8"
        return self._send(200, body, ctype)

    def raw(self, res):
        """Kết quả của raw_prefix: (code, bytes|đường dẫn, ctype, extra_headers)."""
        res = tuple(res) + (None,) * (4 - len(res))
        code, body, ctype, extra = res[:4]
        if code != 200 or body is None:
            return self.err(code if code and code >= 400 else 404, "không có file")
        if isinstance(body, str):
            return self.send_file(body, ctype, extra)
        self._send(200, bytes(body), ctype or "application/octet-stream", extra, cache="private, max-age=300")

    def send_file(self, path, ctype=None, extra=None):
        try:
            st = os.stat(path)
        except Exception:
            return self.err(404, "không có file")
        if not os.path.isfile(path):
            return self.err(404, "không có file")
        size = st.st_size
        if size > SEND_MAX:
            return self.err(413, "file lớn quá 200 MB")
        ctype = ctype or mimetypes.guess_type(path)[0] or "application/octet-stream"
        if ctype.startswith("text/") or ctype in ("application/json",):
            # chữ: che bí mật, gửi cả file (không Range — che làm đổi độ dài)
            t = self.hq.read_masked(path, SEND_MAX) or ""
            if ctype.startswith("text/") and "charset" not in ctype:
                ctype += "; charset=utf-8"
            return self._send(200, t.encode("utf-8"), ctype, extra, cache="private, max-age=300")
        start, end = 0, size - 1
        rng = (self.headers.get("Range") or "").strip()
        partial = False
        if rng:
            m = re.match(r"^bytes=(\d*)-(\d*)$", rng)
            if m and (m.group(1) or m.group(2)):
                if m.group(1):
                    start = int(m.group(1))
                    end = min(int(m.group(2)), size - 1) if m.group(2) else size - 1
                else:
                    n = int(m.group(2))
                    start, end = max(size - n, 0), size - 1
                if start > end or start >= size:
                    self.send_response(416)
                    self.send_header("Content-Range", "bytes */%d" % size)
                    self.send_header("Content-Length", "0")
                    self.end_headers()
                    return
                partial = True
        n = end - start + 1 if size else 0
        self.send_response(206 if partial else 200)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(n))
        self.send_header("Accept-Ranges", "bytes")
        if partial:
            self.send_header("Content-Range", "bytes %d-%d/%d" % (start, end, size))
        self._sec_headers("private, max-age=300", extra)
        self.end_headers()
        if self.command == "HEAD" or not n:
            return
        with open(path, "rb") as f:
            f.seek(start)
            left = n
            while left > 0:
                chunk = f.read(min(1024 * 1024, left))
                if not chunk:
                    break
                self.wfile.write(chunk)
                left -= len(chunk)

    def _job_param(self, q):
        j = q.get("job", "")
        if j == "tick" or self.hq.job_name_ok(j):
            return j
        return None

    def feed(self, q):
        j = self._job_param(q)
        if not j:
            return self.err(400, "job sai")
        if j != "tick" and not os.path.isfile(os.path.join(self.hq.jobs_dir, j + ".job")):
            return self.err(404, "không có việc %s" % j)
        limit = min(max(to_int(q.get("limit"), 200) or 200, 1), 500)
        after = to_int(q.get("after")) if "after" in q else None
        f = self.hq.feed_for(j)
        if f is None:
            return self.json({"job": j, "seq": 0, "events": [], "agents": [], "tokens": None})
        f.update()
        evs, seq = f.feed(after, limit)
        running = True
        if j != "tick":
            info = self.hq.job_info(j, int(time.time()), self.hq.max_hours())
            running = bool(info and info["status"] != "EXITED")
        else:
            running = bool((self.hq.tick_info() or {}).get("running"))
        return self.json({"job": j, "seq": seq, "events": evs, "agents": f.agents() if running else [],
                          "tokens": f.tokens_copy() if f.found else None})

    def log(self, q):
        j = self._job_param(q)
        if not j:
            return self.err(400, "job sai")
        n = min(max(to_int(q.get("lines"), 80) or 80, 1), 200)
        p = self.hq.job_log_path(j)
        return self.json({"job": j, "path": self.hq.rel(p) if p else None, "text": tail_text(p, n) if p else None})

    def file(self, q):
        if "path" in q:
            rel = q.get("path", "")
            p = self.hq.safe_file(rel)
            if not p:
                return self.err(404, "không có file")
            return self.json({"name": None, "path": rel, "text": read_text(p)})
        name, date = q.get("name", ""), q.get("date")
        if name not in ("report", "inbox", "decisions", "state", "orders"):
            return self.err(404, "không có file")
        if date is not None and (name != "report" or not DATE_RE.match(date)):
            return self.err(404, "ngày sai")
        p = self.hq.file_path(name, date)
        text = read_text(p) if p else None
        return self.json({"name": name, "path": self.hq.rel(p) if p else None, "text": text})

    def do_POST(self):
        try:
            if not self._host_ok():
                return self.err(403, self.deny_reason)
            tok = self.headers.get("X-HQ-Token", "")
            if not self.hq.token or not _secrets.compare_digest(tok.encode("utf-8", "replace"), self.hq.token.encode()):
                return self.err(403, "thiếu hoặc sai token")
            origin = self.headers.get("Origin")
            if (origin is not None or self.remote) and origin not in self._origins():
                return self.err(403, "Origin không hợp lệ")
            if "application/json" not in (self.headers.get("Content-Type") or "").lower():
                return self.err(403, "Content-Type phải là application/json")
            n = to_int(self.headers.get("Content-Length"), -1)
            if n is None or n < 0 or n > MAX_BODY:
                return self.err(403, "thân quá lớn hoặc thiếu Content-Length")
            if urlparse(self.path).path != "/api/action":
                return self.err(404, "không có")
            raw = self.rfile.read(n)
            if not self.hq.post_allowed(self.remote):
                return self.err(429, "bấm nhanh quá — đợi một phút")
            heavy = False
            try:
                body = json.loads(raw.decode("utf-8"))
                a = body.get("action") if isinstance(body, dict) else None
                ext = self.hq.reg.actions.get(a) if isinstance(a, str) and a not in CORE_ACTIONS else None
                if ext is None:
                    action, args, summary = validate_action(body, self.hq.job_name_ok)
                else:
                    _, validate, heavy = ext
                    res = validate(body)
                    if callable(heavy):
                        try:
                            heavy = bool(heavy(body))
                        except Exception:
                            heavy = True
                    if not (isinstance(res, (tuple, list)) and len(res) == 2 and isinstance(res[0], (list, tuple))
                            and all(isinstance(x, str) for x in res[0]) and res[0]):
                        raise RuntimeError("validate của mảng trả sai kiểu")
                    action, args, summary = a, list(res[0]), str(res[1] or "")
            except ValueError as e:
                return self.err(400, str(e))
            except RuntimeError:
                raise
            except Exception:
                return self.err(400, "JSON sai")
            return self.action(action, args, summary, heavy)
        except Exception as e:
            try:
                self.err(500, "lỗi server: %s" % e.__class__.__name__)
            except Exception:
                pass

    def action(self, action, args, summary, heavy=False):
        hq = self.hq
        if self.remote and action in ("pause", "resume"):
            args = [args[0], "anh (từ xa)"]
        rc, out = hq.run_cs(args)
        res = {"rc": rc}
        if action in ("answer", "ceo") and rc == 0:
            krc, kout = hq.run_cs(["kick"])
            out = out.rstrip("\n") + "\n" + kout
            res["kick_rc"] = krc
            hq.log_action("kick", "sau " + action + (" " + args[1] if action == "answer" else ""), krc, self.remote)
        if action == "office":
            m = re.search(r"VĂN PHÒNG:\s*(\S+)", out)
            res["url"] = m.group(1) if m and re.match(r"^https?://", m.group(1)) else None
        hq.log_action(action, summary, rc, self.remote, heavy)
        hq.invalidate()
        res["ok"] = rc == 0
        res["output"] = hq.masker.text(out)[-4000:]
        return self.json(res)


class HQServer(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True

    def __init__(self, hq, port):
        self.hq = hq
        super().__init__(("127.0.0.1", port), Handler)
        hq.port = self.server_address[1]
        for name, fn in getattr(hq.reg, "starts", []):
            try:
                fn(hq)
            except Exception as e:
                sys.stderr.write("hq: on_start của %s lỗi: %s\n" % (name, e.__class__.__name__))


def make_server(root, port=0, claude_dir=None, ext_dir=None):
    hq = HQ(root, port=port, claude_dir=claude_dir, ext_dir=ext_dir)
    return HQServer(hq, port)


def main(argv=None):
    ap = argparse.ArgumentParser(description="Trụ sở izi-company (server cục bộ)")
    ap.add_argument("--root", required=True, help="thư mục workspace công ty (có company/CONFIG.md)")
    ap.add_argument("--port", type=int, default=7710)
    ap.add_argument("--claude-dir", default=None, help="mặc định $CLAUDE_CONFIG_DIR hoặc ~/.claude")
    ap.add_argument("--dump-state", action="store_true", help="in JSON của /api/state rồi thoát (chỉ đọc)")
    a = ap.parse_args(argv)
    if not os.path.isfile(os.path.join(a.root, "company", "CONFIG.md")):
        print("không thấy company/CONFIG.md trong %s" % a.root, file=sys.stderr)
        return 1
    if a.dump_state:
        hq = HQ(a.root, port=a.port, claude_dir=a.claude_dir, readonly=True)
        sys.stdout.write(json.dumps(hq.masker.obj(hq.build_state()), ensure_ascii=False, indent=1) + "\n")
        return 0
    srv = make_server(a.root, a.port, a.claude_dir)
    print("TRỤ SỞ: http://127.0.0.1:%d/" % srv.hq.port, flush=True)
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        srv.server_close()
    return 0


if __name__ == "__main__":
    sys.exit(main())

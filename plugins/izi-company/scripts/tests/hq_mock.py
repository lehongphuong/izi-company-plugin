#!/usr/bin/env python3
"""Server giả của Trụ sở (izi-company) — để làm và kiểm trang hq.html mà không cần workspace thật.

Chạy:  python3 plugins/izi-company/scripts/tests/hq_mock.py --port 7799
Mở:    http://127.0.0.1:7799/

- Phục vụ ../hq.html (thay __HQ_TOKEN__ bằng "mock", <!--HQ_UI--> bằng thẻ của ../hq-ui/ đúng như hq.py; đọc lại file
  mỗi lần tải nên sửa trang là thấy ngay) và /ui/<tên>.js|css từ ../hq-ui/.
- Trả JSON trong fixtures/hq_api/ theo đúng đường dẫn của SPEC mục 3:
  /api/ping, /api/state, /api/feed?job=&after=&limit=, /api/log?job=&lines=, /api/inbox/<mã>, /api/file?name=,
  /api/file?path=company/STAFF.md|company/hr/… (fixture file-path-<đường dẫn, / → __>.json).
- GET /api/<đường dẫn> khác (API của các tab, CONTROL-SPEC §2.4) → fixtures/hq_api/<đường dẫn bỏ "/api/", "/" → "__">.json
  (vd /api/idea/lab-ads/IDEA-007 → idea__lab-ads__IDEA-007.json; bỏ qua tham số ?…); không có → 404.
  File thô /api/<…>/media?path=<x> → fixtures/hq_api/media/<tên file của x> (có Range).
- Mọi mốc thời gian trong fixture được dời cho khớp giờ máy lúc khởi động.
- /api/feed thêm 1 sự kiện giả mỗi lần gọi cho việc đang chạy (để thấy dòng chảy).
- POST /api/action trả {"ok":true,"rc":0,"output":"(mock) …"} và đổi trạng thái trong bộ nhớ:
  pause/resume, kick (lượt điều phối chạy ~8 giây), answer (mục rời inbox sau ~6 giây),
  stop/restart, msg (inject giao sau ~8 giây; resume mở lại; next ghi lời dặn), office (trả url giả);
  hành động khác (của các tab) → {"ok":true,"rc":0,"output":"(mock) <action> <tham số>"}.
Chỉ dùng thư viện chuẩn. Chỉ nghe 127.0.0.1.
"""
import argparse
import copy
import datetime as dt
import importlib.util
import json
import mimetypes
import os
import random
import re
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

HERE = os.path.dirname(os.path.abspath(__file__))
FIX = os.path.join(HERE, "fixtures", "hq_api")
HTML = os.path.normpath(os.path.join(HERE, "..", "hq.html"))
UI_DIR = os.path.normpath(os.path.join(HERE, "..", "hq-ui"))
MEDIA = os.path.join(FIX, "media")
TOKEN = "mock"

# dùng đúng hàm chèn thẻ trang của hq.py (nạp module, không chạy server thật)
_spec = importlib.util.spec_from_file_location("hq_real", os.path.normpath(os.path.join(HERE, "..", "hq.py")))
HQ_REAL = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(HQ_REAL)
API_PATH_RE = re.compile(r"^[A-Za-z0-9_-][A-Za-z0-9._-]*(/[A-Za-z0-9_-][A-Za-z0-9._-]*)*$")

# loại gốc + vai nhân viên izi-staff (docs/hr/SPEC.md §2): mock nhận mọi <app>.<vai> có việc trong state
JOB_RE = re.compile(r"^[a-z0-9][a-z0-9-]*\.(scout|spec|review|setup|build|qa|release|feedback|mkt|mkttick|ops|infra|brand|hr|store|[a-z][a-z0-9-]{1,30})$")
ID_RE = re.compile(r"^(G1|G4|G5|G6|G7|H)-[0-9]+$")
FILE_PATH_RE = re.compile(r"^company/(STAFF\.md|hr/(?:[A-Za-z0-9][A-Za-z0-9._-]*/)*[A-Za-z0-9][A-Za-z0-9._-]*\.(?:md|json|csv|txt))$")
SLUG_RE = re.compile(r"^[a-z0-9][a-z0-9-]*$")
TIME_KEYS = {"now", "last_seen", "next_eta", "start", "end", "since", "ts", "delivered_ts"}

LOCK = threading.Lock()


def load(name):
    with open(os.path.join(FIX, name), encoding="utf-8") as f:
        return json.load(f)


def shift_times(obj, delta):
    """Dời mọi trường epoch (theo tên khoá) đi delta giây."""
    if isinstance(obj, dict):
        for k, v in obj.items():
            if k in TIME_KEYS and isinstance(v, int) and v > 1_000_000_000:
                obj[k] = v + delta
            else:
                shift_times(v, delta)
    elif isinstance(obj, list):
        for v in obj:
            shift_times(v, delta)


def shift_text_time(s, delta):
    """'12-03 08:02' / '2026-12-03 08:02' / '2026-12-03' → dời delta giây, giữ dạng."""
    for fmt, out in (("%Y-%m-%d %H:%M", "%Y-%m-%d %H:%M"), ("%m-%d %H:%M", "%m-%d %H:%M"), ("%Y-%m-%d", "%Y-%m-%d")):
        try:
            t = dt.datetime.strptime(s, fmt)
        except ValueError:
            continue
        if "%Y" not in fmt:
            t = t.replace(year=2026)
        return (t + dt.timedelta(seconds=delta)).strftime(out)
    return s


def hm(ts=None):
    return time.strftime("%H:%M", time.localtime(ts or time.time()))


class World:
    """Trạng thái trong bộ nhớ của server giả."""

    def __init__(self):
        state = load("state.json")
        self.delta = int(time.time()) - state["now"]
        shift_times(state, self.delta)
        for row in state["log"]:
            row["t"] = shift_text_time(row["t"], self.delta)
        for row in state["decisions"]:
            row["date"] = shift_text_time(row["date"], self.delta)
        for row in state["orders"]:
            row["date"] = shift_text_time(row["date"], self.delta)
        for row in state.get("ceo", []):
            row["date"] = shift_text_time(row["date"], self.delta)
        self.state = state
        self.feeds = {}  # job → {"seq": n, "events": [...]}
        self.timers = []  # (khi, hàm) — việc hẹn giờ, chạy lúc đọc state
        self.fake_i = 0

    # ---- hẹn giờ lười: chạy khi có yêu cầu ----
    def later(self, secs, fn):
        self.timers.append((time.time() + secs, fn))

    def run_timers(self):
        now = time.time()
        due = [t for t in self.timers if t[0] <= now]
        self.timers = [t for t in self.timers if t[0] > now]
        for _, fn in due:
            fn()

    def job(self, name):
        for j in self.state["jobs"]:
            if j["name"] == name:
                return j
        return None

    def add_log(self, text):
        self.state["log"].insert(0, {"t": time.strftime("%m-%d %H:%M"), "text": text})
        del self.state["log"][30:]

    def add_decision(self, app, what):
        self.state["decisions"].insert(0, {"date": time.strftime("%Y-%m-%d"), "who": "anh", "app": app, "what": what, "why": "qua Trụ sở", "code": None})
        del self.state["decisions"][20:]

    # ---- GET /api/state ----
    def snapshot(self):
        self.run_timers()
        s = self.state
        now = int(time.time())
        s["now"] = now
        for j in s["jobs"]:
            if j["status"] in ("RUNNING", "STALE"):
                j["elapsed_s"] = now - j["start"]
            elif j.get("end"):
                j["elapsed_s"] = j["end"] - j["start"]
        for it in s["inbox"]:
            it.setdefault("_born", now - it["age_s"])
            it["age_s"] = now - it["_born"]
        sch = s["schedule"]
        if s["company"]["status"] == "PAUSED":
            pass
        elif sch.get("next_eta") and sch["next_eta"] < now:
            sch["last_seen"] = now
            sch["next_eta"] = now + sch["interval_min"] * 60
        out = copy.deepcopy(s)
        for it in out["inbox"]:
            it.pop("_born", None)
        return out

    # ---- GET /api/feed ----
    def feed_for(self, name):
        if name not in self.feeds:
            try:
                f = load("feed-%s.json" % name)
                shift_times(f, self.delta)
            except FileNotFoundError:
                f = {"job": name, "seq": 0, "events": [], "agents": [], "tokens": {"input": 0, "output": 0, "cache_read": 0}}
            self.feeds[name] = f
        return self.feeds[name]

    def push_event(self, name, who, kind, what, ts=None):
        f = self.feed_for(name)
        f["seq"] += 1
        f["events"].append({"seq": f["seq"], "ts": int(ts or time.time()), "who": who, "kind": kind, "what": what[:200]})
        del f["events"][:-3000]

    FAKE = {
        "izi-team": [
            ("dev", "tool", "Bash · flutter test test/stamp_list_test.dart"),
            ("dev#2", "tool", "Edit · lib/services/excel_exporter.dart"),
            ("dev", "tool", "Read · lib/models/stamp.dart"),
            ("reviewer", "tool", "Bash · git diff develop...fix/FEAT-004 --stat"),
            ("dev#2", "tool", "Bash · flutter analyze"),
            ("dev", "error", "Exit code 1 · lib/screens/stamp_list.dart:88: The getter 'workerName' isn't defined"),
            ("dev", "tool", "Edit · lib/screens/stamp_list.dart"),
            ("pm", "text", "dev#2 báo FEAT-005 xong phần xuất, còn định dạng ngày theo vi_VN; chờ reviewer."),
        ],
        "izi-scout": [
            ("pain-miner", "tool", "WebFetch · https://play.google.com/store/apps/details?id=com.misa.sme"),
            ("pain-miner#2", "tool", "WebSearch · \"ghi sổ bán hàng\" app lỗi đồng bộ"),
            ("pain-miner", "tool", "Edit · lab-vn/scout/PAINS.md"),
            ("pain-miner#2", "tool", "WebFetch · https://www.facebook.com/groups/hokinhdoanh/posts/2209"),
        ],
        "izi-marketing": [("writer", "tool", "Write · mkt/posts/W1-03.md")],
        "tick": [("điều phối", "tool", "Read · company/STATE.md"), ("điều phối", "tool", "Bash · bash company/bin/company.sh live")],
    }

    def feed(self, name, after, limit):
        self.run_timers()
        f = self.feed_for(name)
        j = self.job(name)
        running = (j and j["status"] in ("RUNNING", "STALE")) or (name == "tick" and self.state["schedule"]["tick"]["running"])
        if running and time.time() - f.get("_fake_at", 0) >= 3:
            f["_fake_at"] = time.time()
            team = "tick" if name == "tick" else j["team"]
            lst = self.FAKE.get(team, self.FAKE["izi-team"])
            who, kind, what = lst[self.fake_i % len(lst)]
            self.fake_i += 1
            self.push_event(name, who, kind, what)
            if j and isinstance(j.get("tokens"), dict):   # việc chưa có transcript (tokens null) thì thôi
                j["tokens"]["input"] += random.randint(800, 4000)
                j["tokens"]["output"] += random.randint(50, 600)
                j["tokens"]["cache_read"] += random.randint(5000, 40000)
        evs = f["events"]
        if after is None:
            out = evs[-limit:]
        else:
            out = [e for e in evs if e["seq"] > after][-limit:]
        agents = j["agents"] if j else []
        tokens = j["tokens"] if j else f.get("tokens", {"input": 0, "output": 0, "cache_read": 0})
        return {"job": name, "seq": f["seq"], "events": out, "agents": agents, "tokens": tokens}

    # ---- POST /api/action ----
    def action(self, body):
        self.run_timers()
        a = body.get("action")
        s = self.state
        now = int(time.time())

        def bad(msg):
            return 400, {"ok": False, "error": msg}

        def res(rc, out, **extra):
            d = {"ok": rc == 0, "rc": rc, "output": "(mock) " + out}
            d.update(extra)
            return 200, d

        if a in ("pause", "resume"):
            want = "PAUSED" if a == "pause" else "RUNNING"
            if s["company"]["status"] == want:
                return res(0, "ĐÃ Ở TRẠNG THÁI %s" % want)
            s["company"]["status"] = want
            self.add_log("anh %s (Trụ sở)" % ("tạm dừng công ty" if a == "pause" else "cho công ty chạy tiếp"))
            self.add_decision("-", "tạm dừng công ty" if a == "pause" else "chạy tiếp công ty")
            return res(0, "ĐÃ TẠM DỪNG" if a == "pause" else "ĐÃ CHẠY TIẾP")

        if a == "kick":
            return res(*self.kick())

        if a == "answer":
            iid, ans = body.get("id", ""), str(body.get("answer", ""))
            if not ID_RE.match(iid):
                return bad("id sai")
            ans = re.sub(r"[\x00-\x1f\x7f]+", " ", ans).strip()
            if not ans or len(ans) > 1000:
                return bad("answer rỗng hoặc quá 1000 ký tự")
            item = next((x for x in s["inbox"] if x["id"] == iid), None)
            if not item:
                return res(1, "không có mục %s" % iid)
            item["answer"] = ans
            self.add_decision(item.get("app") or "-", "trả lời %s: %s" % (iid, ans[:100]))
            rc, out = self.kick()

            def finish(item=item, ans=ans):
                if item in s["inbox"]:
                    s["inbox"].remove(item)
                    s["inbox_done"].insert(0, {"id": item["id"], "title": item["title"], "result": ans})
                    del s["inbox_done"][5:]
                    self.add_log("anh trả lời %s: %s → điều phối đã xử lý" % (item["id"], ans[:80]))
            self.later(6, finish)
            return res(0, "ĐÃ GHI: %s → %s\n%s" % (iid, ans, out))

        if a == "ceo":
            text = str(body.get("text", ""))
            text = re.sub(r"[\x00-\x09\x0b-\x1f\x7f]+", " ", text).strip()
            if not text or len(text) > 2000:
                return bad("text rỗng hoặc quá 2000 ký tự")
            n = 1 + max([int(o["id"][2:]) for o in s["orders"] + s.setdefault("ceo", [])] or [0])
            o = {"id": "O-%d" % n, "date": time.strftime("%Y-%m-%d %H:%M"), "status": "open", "result": None, "result_date": None, "text": text}
            s["ceo"].insert(0, o)
            del s["ceo"][8:]
            self.add_decision("company", "giao CEO O-%d: %s" % (n, text[:120].replace("|", "/")))
            krc, kout = self.kick()

            def reply(o=o):
                o.update(status="done", result_date=time.strftime("%Y-%m-%d"),
                         result="(mock) đã đọc lời giao, mở việc phù hợp và ghi DECISIONS")
                self.add_log("CEO xử lý lời giao %s" % o["id"])
            self.later(8, reply)
            return res(0, "ĐÃ GIAO CEO O-%d\n%s" % (n, kout), kick_rc=krc)

        if a in ("stop", "restart"):
            name = body.get("job", "")
            if not JOB_RE.match(name):
                return bad("job sai")
            j = self.job(name)
            if not j:
                return res(1, "không có việc %s" % name)
            if a == "stop":
                if j["status"] not in ("RUNNING", "STALE"):
                    return res(1, "%s không chạy" % name)
                j.update(status="EXITED", exit=143, end=now, agents=[])
                self.add_log("anh dừng %s (Trụ sở)" % name)
                self.push_event(name, "anh", "msg", "anh dừng việc từ Trụ sở")
                return res(0, "ĐÃ DỪNG: %s" % name)
            j.update(status="RUNNING", exit=None, end=None, start=now, elapsed_s=0, pid=random.randint(40000, 60000))
            self.add_log("anh mở lại %s (Trụ sở)" % name)
            self.push_event(name, {"izi-team": "pm", "izi-scout": "scout"}.get(j["team"]) or j.get("role_label") or j["team"], "text", "Mở lại phiên, đọc STATE của team rồi làm tiếp việc đang dở.")
            return res(0, "ĐÃ MỞ: %s (pid %d)" % (name, j["pid"]))

        if a == "msg":
            name, mode, text = body.get("job", ""), body.get("mode", ""), str(body.get("text", ""))
            if not JOB_RE.match(name):
                return bad("job sai")
            if mode not in ("inject", "resume", "next"):
                return bad("mode sai")
            text = re.sub(r"[\x00-\x09\x0b-\x1f\x7f]+", " ", text).strip()
            if not text or len(text) > 2000:
                return bad("text rỗng hoặc quá 2000 ký tự")
            j = self.job(name)
            if not j:
                return res(1, "không có việc %s" % name)
            if mode == "inject" and j["status"] != "RUNNING":
                return res(2, "việc không chạy — dùng resume hoặc next")
            mid = "M-%d-%04d" % (now, random.randint(0, 9999))
            m = {"id": mid, "ts": now, "mode": mode, "text": text, "delivered_ts": None, "delivered_to": None}
            j.setdefault("msgs", []).append(m)
            self.add_decision(j["app"], "nhắn %s (%s): %s" % (name, mode, text[:120].replace("|", "/")))
            self.push_event(name, "anh", "msg", "lời nhắn: " + text)
            if mode == "inject":
                def deliver(m=m, name=name):
                    if m["delivered_ts"] is None and (self.job(name) or {}).get("status") == "RUNNING":
                        m.update(delivered_ts=int(time.time()), delivered_to="chính")
                        self.push_event(name, "anh", "msg", "đã giao cho chính")
                self.later(8, deliver)
                return res(0, "ĐÃ GỬI: chờ team dùng công cụ kế tiếp")
            if mode == "resume":
                j.update(status="RUNNING", exit=None, end=None, start=now, elapsed_s=0, resumed=True, pid=random.randint(40000, 60000))
                m.update(delivered_ts=now, delivered_to="resume")
                self.push_event(name, "anh", "msg", "đã giao cho resume")
                return res(0, "ĐÃ MỞ: %s (--resume %s)" % (name, (j.get("sid") or "-")[:8]))
            n = 1 + max([int(o["id"][2:]) for o in s["orders"]] or [0])
            s["orders"].insert(0, {"id": "O-%d" % n, "job": name, "date": time.strftime("%Y-%m-%d %H:%M"), "text": text})
            m.update(delivered_ts=now, delivered_to="next")
            return res(0, "ĐÃ GHI LỜI DẶN O-%d cho lượt sau" % n)

        if a == "office":
            slug = body.get("slug", "")
            if not SLUG_RE.match(slug):
                return bad("slug sai")
            return res(0, "VĂN PHÒNG: http://localhost:7777/office/", url="http://localhost:7777/office/")

        if not isinstance(a, str) or not re.match(r"^[a-z][a-z0-9_-]*$", a):
            return bad("action lạ")
        # hành động của các tab (ideas, dev, mkt, config, backup…): mock chỉ trả lại đối số
        params = " ".join("%s=%s" % (k, json.dumps(v, ensure_ascii=False)) for k, v in body.items() if k != "action")
        self.add_decision("-", "(mock) %s %s" % (a, params[:100]))
        return res(0, ("%s %s" % (a, params)).strip())

    def kick(self):
        s = self.state
        if s["company"]["status"] == "PAUSED":
            return 5, "CÔNG TY ĐANG TẠM DỪNG — bấm Chạy tiếp trước"
        t = s["schedule"]["tick"]
        if t["running"]:
            return 3, "ĐANG CÓ LƯỢT — đợi lượt này xong"
        now = int(time.time())
        t.update(running=True, start=now, end=None, rc=None, reason="anh bấm chạy ngay", log="company/runs/%s/tick-%s.log" % (time.strftime("%Y-%m-%d"), time.strftime("%H%M")))
        self.feeds.pop("tick", None)
        f = self.feed_for("tick")
        f["events"] = []
        self.push_event("tick", "điều phối", "text", "Lượt chạy ép: anh bấm chạy ngay từ Trụ sở. Đọc STATE, INBOX, .jobs.")
        self.add_log("anh bấm Chạy lượt ngay (Trụ sở)")

        def done():
            end = int(time.time())
            t.update(running=False, end=end, rc=0)
            sch = s["schedule"]
            sch["last_seen"] = end
            sch["next_eta"] = end + sch["interval_min"] * 60
            s["company"]["last_turn"] = time.strftime("%Y-%m-%d %H:%M") + " · mở 0 việc · inbox %d mở" % len(s["inbox"])
            self.push_event("tick", "điều phối", "text", "Xong lượt chạy ép: không mở việc mới.")
            self.add_log("tick (chạy ép): xong, mở 0 việc")
        self.later(8, done)
        return 0, "ĐÃ GỌI LƯỢT ĐIỀU PHỐI"


WORLD = World()


class Handler(BaseHTTPRequestHandler):
    server_version = "hq-mock/0.4.0"

    def log_message(self, fmt, *args):
        if os.environ.get("HQ_MOCK_VERBOSE"):
            super().log_message(fmt, *args)

    def send_json(self, code, obj):
        data = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def send_bytes(self, code, data, ctype, extra=None):
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        for k, v in (extra or {}).items():
            self.send_header(k, v)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(data)

    def media(self, name):
        """fixtures/hq_api/media/<tên>: Range một khoảng → 206 (video phát được trên Safari)."""
        if not re.match(r"^[A-Za-z0-9_-][A-Za-z0-9._-]*$", name or ""):
            return self.send_json(404, {"ok": False, "error": "không có file"})
        try:
            with open(os.path.join(MEDIA, name), "rb") as f:
                data = f.read()
        except OSError:
            return self.send_json(404, {"ok": False, "error": "không có file"})
        ctype = mimetypes.guess_type(name)[0] or "application/octet-stream"
        hdr = {"Accept-Ranges": "bytes", "Cache-Control": "private, max-age=300"}
        m = re.match(r"^bytes=(\d*)-(\d*)$", self.headers.get("Range") or "")
        if m and (m.group(1) or m.group(2)):
            size = len(data)
            if m.group(1):
                a, b = int(m.group(1)), min(int(m.group(2)) if m.group(2) else size - 1, size - 1)
            else:
                a, b = max(size - int(m.group(2)), 0), size - 1
            if a > b or a >= size:
                return self.send_bytes(416, b"", ctype, {"Content-Range": "bytes */%d" % size})
            hdr["Content-Range"] = "bytes %d-%d/%d" % (a, b, size)
            return self.send_bytes(206, data[a:b + 1], ctype, hdr)
        return self.send_bytes(200, data, ctype, hdr)

    def do_GET(self):
        u = urlparse(self.path)
        q = parse_qs(u.query)
        p = u.path
        with LOCK:
            if p.startswith("/ui/"):
                name = p[4:]
                if not HQ_REAL.UI_RE.match(name):
                    return self.send_json(404, {"ok": False, "error": "không có"})
                try:
                    with open(os.path.join(UI_DIR, name), "rb") as f:
                        data = f.read()
                except OSError:
                    return self.send_json(404, {"ok": False, "error": "không có"})
                ctype = "text/css; charset=utf-8" if name.endswith(".css") else "text/javascript; charset=utf-8"
                return self.send_bytes(200, data, ctype, {"Cache-Control": "no-store"})
            if p in ("/", "/index.html"):
                try:
                    with open(HTML, encoding="utf-8") as f:
                        html = f.read().replace("__HQ_TOKEN__", TOKEN).replace("<!--HQ_UI-->", HQ_REAL.ui_tags(UI_DIR), 1)
                except FileNotFoundError:
                    html = "<!doctype html><meta charset=utf-8><p>Chưa có hq.html</p>"
                data = html.encode("utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "text/html; charset=utf-8")
                self.send_header("Cache-Control", "no-store")
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)
                return
            if p == "/favicon.ico":
                self.send_response(204)
                self.end_headers()
                return
            if p == "/api/ping":
                return self.send_json(200, {"ok": True, "version": "0.4.0", "name": WORLD.state["company"]["name"]})
            if p == "/api/state":
                return self.send_json(200, WORLD.snapshot())
            if p == "/api/feed":
                job = (q.get("job") or [""])[0]
                if job != "tick" and not JOB_RE.match(job):
                    return self.send_json(400, {"ok": False, "error": "job sai"})
                try:
                    after = int(q["after"][0]) if "after" in q else None
                    limit = max(1, min(500, int((q.get("limit") or ["200"])[0])))
                except ValueError:
                    return self.send_json(400, {"ok": False, "error": "số sai"})
                return self.send_json(200, WORLD.feed(job, after, limit))
            if p == "/api/log":
                try:
                    n = max(1, min(200, int((q.get("lines") or ["80"])[0])))
                except ValueError:
                    n = 80
                text = load("log.json")["text"]
                job = (q.get("job") or [""])[0]
                j = WORLD.job(job)
                if job == "tick" or (j and j["status"] == "RUNNING"):
                    text += "\n[%s] (mock) %s vẫn đang chạy…" % (time.strftime("%H:%M:%S"), job)
                return self.send_json(200, {"text": "\n".join(text.splitlines()[-n:])})
            m = re.match(r"^/api/inbox/([A-Z0-9-]+)$", p)
            if m:
                iid = m.group(1)
                WORLD.run_timers()
                item = next((x for x in WORLD.state["inbox"] if x["id"] == iid), None)
                if not item:
                    return self.send_json(404, {"ok": False, "error": "không có mục %s đang mở" % iid})
                try:
                    d = load("inbox-%s.json" % iid)
                except FileNotFoundError:
                    d = {"ideas": []}
                snap = copy.deepcopy(item)
                snap.pop("_born", None)
                d["item"] = snap
                return self.send_json(200, d)
            if p == "/api/file" and "path" in q:
                rel = (q.get("path") or [""])[0]
                if not FILE_PATH_RE.match(rel):
                    return self.send_json(404, {"ok": False, "error": "không có file"})
                try:
                    return self.send_json(200, load("file-path-%s.json" % rel.replace("/", "__")))
                except FileNotFoundError:
                    return self.send_json(404, {"ok": False, "error": "không có file"})
            if p == "/api/file":
                name = (q.get("name") or [""])[0]
                if name not in ("report", "inbox", "decisions", "state", "orders"):
                    return self.send_json(404, {"ok": False, "error": "không có"})
                try:
                    return self.send_json(200, load("file-%s.json" % name))
                except FileNotFoundError:
                    return self.send_json(200, {"name": name, "path": "company/%s.md" % name.upper(), "text": "(mock) chưa có fixture cho %s" % name})
            # API của các tab: file thô …/media?path= → fixtures/hq_api/media/<tên>; còn lại → fixture JSON theo đường dẫn
            if p.startswith("/api/") and p.endswith("/media"):
                return self.media(os.path.basename((q.get("path") or [""])[0]))
            rest = p[len("/api/"):] if p.startswith("/api/") else ""
            if rest and API_PATH_RE.match(rest) and ".." not in rest:
                try:
                    d = load(rest.replace("/", "__") + ".json")
                    shift_times(d, WORLD.delta)
                    return self.send_json(200, d)
                except FileNotFoundError:
                    pass
        self.send_json(404, {"ok": False, "error": "không có đường dẫn này"})

    def do_POST(self):
        if urlparse(self.path).path != "/api/action":
            return self.send_json(404, {"ok": False, "error": "không có đường dẫn này"})
        if self.headers.get("X-HQ-Token") != TOKEN:
            return self.send_json(403, {"ok": False, "error": "token sai"})
        if "application/json" not in (self.headers.get("Content-Type") or ""):
            return self.send_json(403, {"ok": False, "error": "Content-Type phải là application/json"})
        n = int(self.headers.get("Content-Length") or 0)
        if n > 65536:
            return self.send_json(403, {"ok": False, "error": "thân quá lớn"})
        try:
            body = json.loads(self.rfile.read(n) or b"{}")
            assert isinstance(body, dict)
        except Exception:
            return self.send_json(400, {"ok": False, "error": "JSON sai"})
        time.sleep(0.4)  # cho thấy trạng thái "đang gửi" của nút
        with LOCK:
            code, out = WORLD.action(body)
        self.send_json(code, out)


def main():
    ap = argparse.ArgumentParser(description="Server giả của Trụ sở izi-company")
    ap.add_argument("--port", type=int, default=7799)
    args = ap.parse_args()
    srv = ThreadingHTTPServer(("127.0.0.1", args.port), Handler)
    print("TRỤ SỞ (mock): http://127.0.0.1:%d/" % args.port, flush=True)
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()

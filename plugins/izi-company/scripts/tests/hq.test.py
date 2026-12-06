#!/usr/bin/env python3
"""Kiểm thử hq.py (Trụ sở) bằng workspace giả, thư mục claude giả và company.sh giả.
Chạy: python3 plugins/izi-company/scripts/tests/hq.test.py   (SPEC §3.9)"""
import contextlib
import glob
import http.client
import io
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.dirname(HERE)
FX = os.path.join(HERE, "fixtures", "hq")
HQ_PY = os.path.join(SCRIPTS, "hq.py")

SECRET = "hqtest-FAKE-secret-7c1e9"            # có trong lệnh Bash của transcript
SECRET2 = "https://hooks.example.invalid/hqtest-fake-hook"   # có trong log của việc
REGEX_SECRET = "ghp_hqtestFAKEtoken0001"        # che bằng regex (DECISIONS.md)
SID = "11111111-2222-4333-8444-555555555555"
LEAKS = ["RESULT-BODY-SHOULD-NOT-LEAK", "PRIVATE-FILE-CONTENT-XYZ", "AGENT-RESULT-SHOULD-NOT-LEAK",
         "SIDECHAIN-SHOULD-SKIP", "BLOB-SHOULD-SKIP", "PROMPT-OF-AGENT"]

spec = importlib.util.spec_from_file_location("hq", HQ_PY)
hq = importlib.util.module_from_spec(spec)
spec.loader.exec_module(hq)


def page_text():
    """Mã trang: vỏ hq.html + mọi file trong hq-ui/ (sau khi tách, CONTROL-SPEC §2.3)."""
    parts = []
    for p in [os.path.join(SCRIPTS, "hq.html")] + sorted(glob.glob(os.path.join(SCRIPTS, "hq-ui", "*"))):
        with open(p, encoding="utf-8") as f:
            parts.append(f.read())
    return "\n".join(parts)


def enc(p):
    return re.sub(r"[^A-Za-z0-9]", "-", p)


def dead_pid():
    p = subprocess.Popen(["true"])
    p.wait()
    return p.pid


class HQTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp(prefix="hqtest-")
        T = cls.tmp
        cls.root = root = os.path.join(T, "ws")
        shutil.copytree(os.path.join(FX, "workspace"), root)
        home = os.path.join(T, "home")
        os.makedirs(os.path.join(home, "Library", "LaunchAgents"))
        os.environ["HOME"] = home
        open(os.path.join(home, "Library", "LaunchAgents", "io.izisoft.company.ws.plist"), "w").close()

        # file bí mật giả
        sec = os.path.join(T, "secrets", "secrets.env")
        os.makedirs(os.path.dirname(sec))
        with open(sec, "w") as f:
            f.write("# giả\nPOST_FOR_ME_API_KEY=%s\nexport LARK_WEBHOOK_URL=\"%s\"\nSHORT=abc\nEMPTY=\n" % (SECRET, SECRET2))
        cfg = os.path.join(root, "company", "CONFIG.md")
        with open(cfg) as f:
            s = f.read()
        with open(cfg, "w") as f:
            f.write(s.replace("__SECRETS__", sec))

        # .jobs: một việc đang chạy (pid của test), một việc scout đang chạy không có transcript, một việc đã thoát
        now = int(time.time())
        cls.now = now
        J = os.path.join(root, "company", ".jobs")
        os.makedirs(J)
        demo = os.path.join(root, "apps", "demo")
        lab_ads = os.path.join(root, "lab-ads")
        os.makedirs(os.path.join(root, "company", "runs", "2026-12-02"))
        log = os.path.join(root, "company", "runs", "2026-12-02", "demo.build-0900.log")
        with open(log, "w") as f:
            f.write("".join("dòng %d\n" % i for i in range(1, 121)))
            f.write("gửi lark %s\nAPI GITHUB_TOKEN=%s\ndòng cuối\n" % (SECRET2, REGEX_SECRET))

        def job(name, lines):
            with open(os.path.join(J, name + ".job"), "w") as f:
                f.write("".join("%s=%s\n" % kv for kv in lines))

        job("demo.build", [("pid", os.getpid()), ("start", now - 600), ("dir", demo), ("log", "company/runs/2026-12-02/demo.build-0900.log"),
                           ("prompt", "/izi-team:team"), ("sid", SID)])
        job("lab-ads.scout", [("pid", os.getpid()), ("start", now - 300), ("dir", lab_ads), ("log", "company/runs/2026-12-02/lab-ads.scout-0910.log"),
                              ("prompt", "/izi-scout:scout ads")])
        job("lab-ads.spec", [("pid", dead_pid()), ("start", now - 7200), ("dir", lab_ads), ("log", "company/runs/2026-12-02/lab-ads.spec-0700.log"),
                             ("prompt", "validator")])
        with open(os.path.join(J, "lab-ads.spec.exit"), "w") as f:
            f.write("1\n")
        os.utime(os.path.join(J, "lab-ads.spec.exit"), (now - 3600, now - 3600))
        with open(os.path.join(J, ".hidden.job"), "w") as f:
            f.write("pid=1\n")
        os.makedirs(os.path.join(lab_ads, "scout", ".agents"))
        with open(os.path.join(lab_ads, "scout", ".agents", "aX1"), "w") as f:
            f.write("agent_type=izi-scout:pain-miner\nsession_id=x\nstarted=%d\n" % (now - 100))
        with open(os.path.join(J, "demo.build.msgs"), "w") as f:
            f.write(json.dumps({"id": "M-1-0001", "ts": now - 200, "mode": "inject", "text": "ưu tiên BUG-002"}, ensure_ascii=False) + "\n")
            f.write(json.dumps({"id": "M-2-0002", "ts": now - 50, "mode": "next", "text": "lượt sau làm tiếp"}, ensure_ascii=False) + "\n")
        with open(os.path.join(J, "demo.build.msgs.done"), "w") as f:
            f.write(json.dumps({"id": "M-1-0001", "ts": now - 150, "agent": "chính", "sid": SID}) + "\n")
        with open(os.path.join(J, ".cron-interval"), "w") as f:
            f.write("30\n")
        with open(os.path.join(J, ".tick-seen"), "w") as f:
            f.write("%d\n" % (now - 60))
        with open(os.path.join(J, ".tick-last"), "w") as f:
            f.write("pid=%d\nsid=99999999-0000-4000-8000-000000000000\nstart=%d\nlog=company/runs/2026-12-02/tick-0900.log\nreason=trạng thái đổi\nend=%d\nrc=0\n"
                    % (dead_pid(), now - 900, now - 800))
        cls.token = "0123456789abcdef0123456789abcdef"
        with open(os.path.join(J, "hq.token"), "w") as f:
            f.write(cls.token + "\n")

        # thư mục claude giả: transcript phiên chính + 3 agent con
        cls.claude = os.path.join(T, "claude")
        pd = os.path.join(cls.claude, "projects", enc(demo))
        sd = os.path.join(pd, SID, "subagents")
        os.makedirs(sd)
        cls.main_path = os.path.join(pd, SID + ".jsonl")
        cls.a111_path = os.path.join(sd, "agent-a111.jsonl")

        def cp(src, dst):
            with open(os.path.join(FX, "transcript", src), encoding="utf-8") as f:
                s = f.read().replace("__DIR__", demo)
            with open(dst, "w", encoding="utf-8") as f:
                f.write(s)
        cp("main.jsonl", cls.main_path)
        for a in ("a111", "a222", "a333"):
            cp("agent-%s.jsonl" % a, os.path.join(sd, "agent-%s.jsonl" % a))
            cp("agent-%s.meta.json" % a, os.path.join(sd, "agent-%s.meta.json" % a))

        # company.sh giả: ghi lại đối số
        cls.calls = os.path.join(T, "calls.jsonl")
        fake = os.path.join(T, "company.sh")
        with open(fake, "w") as f:
            f.write("#!/bin/bash\n"
                    "python3 -c 'import json,sys,os; open(os.environ[\"HQ_FAKE_CALLS\"],\"a\").write(json.dumps({\"args\":sys.argv[1:],\"root\":os.environ.get(\"IZI_COMPANY_ROOT\"),\"cwd\":os.getcwd()},ensure_ascii=False)+\"\\n\")' \"$@\"\n"
                    "case \"$1\" in\n"
                    "  office) echo \"🏢 đang mở\"; echo \"VĂN PHÒNG: http://localhost:7777/office/\" ;;\n"
                    "  answer) echo \"ĐÃ GHI: $2 → $3\" ;;\n"
                    "  kick) echo \"ĐÃ GỌI LƯỢT ĐIỀU PHỐI\" ;;\n"
                    "  stop) echo \"key %s\"; exit 2 ;;\n"
                    "  *) echo \"ok $1\" ;;\n"
                    "esac\n" % SECRET)
        os.environ["HQ_FAKE_CALLS"] = cls.calls
        os.environ["IZI_COMPANY_SH"] = fake

        cls.srv = hq.make_server(root, 0, cls.claude)
        cls.port = cls.srv.server_address[1]
        cls.th = threading.Thread(target=cls.srv.serve_forever, daemon=True)
        cls.th.start()
        cls.bodies = []
        cls.appended = False

    @classmethod
    def tearDownClass(cls):
        cls.srv.shutdown()
        cls.srv.server_close()
        shutil.rmtree(cls.tmp, ignore_errors=True)

    # ----- trợ giúp HTTP
    def req(self, method, path, body=None, headers=None, host=None):
        c = http.client.HTTPConnection("127.0.0.1", self.port, timeout=10)
        h = {"Host": host or "127.0.0.1:%d" % self.port}
        h.update(headers or {})
        data = None
        if body is not None:
            data = body if isinstance(body, bytes) else json.dumps(body, ensure_ascii=False).encode("utf-8")
        c.request(method, path, body=data, headers=h)
        r = c.getresponse()
        raw = r.read().decode("utf-8")
        hdrs = dict((k.lower(), v) for k, v in r.getheaders())
        c.close()
        self.bodies.append(raw)
        return r.status, raw, hdrs

    def get(self, path, **kw):
        st, raw, h = self.req("GET", path, **kw)
        return st, (json.loads(raw) if raw.startswith("{") else raw), h

    def post(self, body, token=True, origin=None, ctype="application/json", host=None):
        h = {"Content-Type": ctype}
        if token:
            h["X-HQ-Token"] = self.token if token is True else token
        if origin:
            h["Origin"] = origin
        st, raw, _ = self.req("POST", "/api/action", body=body, headers=h, host=host)
        return st, json.loads(raw)

    def calls_log(self):
        try:
            with open(self.calls) as f:
                return [json.loads(x) for x in f if x.strip()]
        except FileNotFoundError:
            return []

    def assert_clean(self, text):
        for s in (SECRET, SECRET2, REGEX_SECRET):
            self.assertNotIn(s, text)

    # ----- tài nguyên
    def test_ping_and_page(self):
        st, d, h = self.get("/api/ping")
        self.assertEqual(st, 200)
        self.assertEqual(d, {"ok": True, "version": "0.4.0", "name": "Công ty Thử"})
        self.assertNotIn("access-control-allow-origin", h)
        st, raw, h = self.req("GET", "/")
        self.assertEqual(st, 200)
        self.assertEqual(h.get("cache-control"), "no-store")
        self.assertIn("text/html", h.get("content-type"))
        if os.path.isfile(os.path.join(SCRIPTS, "hq.html")):
            self.assertNotIn("__HQ_TOKEN__", raw)
        else:
            self.assertIn("thiếu hq.html", raw)

    # ----- state
    def test_state(self):
        st, s, _ = self.get("/api/state")
        self.assertEqual(st, 200)
        self.assertEqual(s["version"], "0.4.0")
        c = s["company"]
        self.assertEqual((c["name"], c["status"], c["workspace"], c["last_report"]), ("Công ty Thử", "RUNNING", "ws", "2026-12-02"))
        self.assertTrue(c["last_turn"].startswith("2026-12-02 23:14"))
        sc = s["schedule"]
        self.assertTrue(sc["cron"])
        self.assertEqual(sc["interval_min"], 30)
        self.assertEqual(sc["next_eta"], sc["last_seen"] + 1800)
        self.assertEqual(sc["tick"]["rc"], 0)
        self.assertFalse(sc["tick"]["running"])
        self.assertEqual(sc["tick"]["reason"], "trạng thái đổi")
        self.assertEqual(s["chrome"]["profile"], "Profile 9")
        self.assertFalse(s["chrome"]["paired"])
        self.assertEqual(s["hq"]["port"], self.port)

        # inbox
        ids = [i["id"] for i in s["inbox"]]
        self.assertEqual(ids, ["G1-003", "H-004", "G7-001"])
        g = s["inbox"][0]
        self.assertEqual((g["kind"], g["title"], g["date"], g["app"]), ("G1", "Chọn ý tưởng ads sau kiểm chứng", "2026-12-02", "(chưa có)"))
        self.assertEqual(g["team"], "scout (lab-ads/, track ads)")
        self.assertEqual([o["key"] for o in g["options"]], ["a", "b", "c"])
        self.assertEqual(g["options"][2]["label"], "dừng cả hai, chưa mở vòng mới")
        self.assertEqual(g["recommended"], "c")
        self.assertTrue(g["recommend_text"].startswith("c) hoặc b)"))
        self.assertTrue(g["reply_hint"].startswith("/company approve G1-003 a|b|c"))
        self.assertIsNone(g["answer"])
        self.assertEqual(g["ideas"], ["lab-ads:IDEA-001", "lab-ads:IDEA-007"])
        self.assertNotIn("App:", g["body"])
        self.assertNotIn("Trả lời:", g["body"])
        self.assertIn("Em khuyên:", g["body"])
        self.assertTrue(g["body"].startswith("- ads:IDEA-001"))
        self.assertIsInstance(g["age_s"], int)
        h4 = s["inbox"][1]
        self.assertEqual(h4["answer"], "đã đăng nhập")
        self.assertIsNone(h4["recommended"])        # Em khuyên nêu mã ý tưởng, không có chữ cái
        self.assertEqual((h4["app"], h4["team"]), ("demo", "release"))
        self.assertEqual(s["inbox_done"], [{"id": "H-002", "title": "Hai lab scout xong, không có KEEP", "date": "2026-12-02",
                                            "result": "a — vòng ads mới ở lab-ads (ph,mx), tạm dừng sub"}])
        # orders
        self.assertEqual([o["id"] for o in s["orders"]], ["O-4", "O-2"])
        self.assertEqual(s["orders"][1], {"id": "O-2", "job": "demo.build", "date": "2026-12-02 08:20",
                                          "text": "Ưu tiên bug thanh toán trước.\nRồi mới tới giao diện."})
        # lời giao CEO (việc `company`): cả mục đã xong, kèm câu trả lời; HẾT HIỆU LỰC thắng XONG
        self.assertEqual(s["ceo"], [
            {"id": "O-4", "date": "2026-12-02 09:30", "status": "open", "result": None, "result_date": None,
             "text": "Sao demo chưa có video nào?\nKiểm tra rồi cho chạy marketing."},
            {"id": "O-3", "date": "2026-12-02 00:30", "status": "void", "result": "anh bảo chạy lại", "result_date": "2026-12-02 11:02",
             "text": "Gần hết hạn mức, chỉ làm việc store."},
            {"id": "O-0", "date": "2026-11-30 21:00", "status": "done", "result": "đã mở lab-vn.scout, ghi D-9", "result_date": "2026-11-30 21:05",
             "text": "Tìm ý tưởng cho VN."}])
        # portfolio
        p = s["portfolio"][0]
        self.assertEqual((p["slug"], p["idea"], p["stage"], p["marketing"], p["dir"], p["updated"]),
                         ("demo", "IDEA-007", "build", "pre", "apps/demo", "2026-12-02"))
        self.assertEqual(p["features"], {"merged": 1, "doing": 2, "todo": 1, "dropped": 1})
        self.assertEqual(p["bugs"], {"urgent": 1, "high": 1, "medium": 1, "low": 0, "done": 2})
        self.assertTrue(p["office"])
        # labs
        labs = {l["name"]: l for l in s["labs"]}
        self.assertEqual(sorted(labs), ["lab", "lab-ads"])
        la = labs["lab-ads"]
        self.assertEqual(la["track"], "ads")
        self.assertEqual(la["state"]["status"], "NEED_HUMAN")
        self.assertEqual(la["state"]["fields"], {"BƯỚC": "5 chờ duyệt", "VÒNG": "2026-W49c"})
        self.assertEqual(la["state"]["reason"], "chờ chọn ý tưởng sau kiểm chứng")
        self.assertEqual(la["state"]["last_log"], "13:08 validator IDEA-007 OK: CẦN TEST TRẢ PHÍ")
        self.assertEqual(la["ideas"], {"validated": 1, "approved": 0, "parked": 2, "killed": 2})
        self.assertEqual([t["id"] for t in la["top"]], ["IDEA-008", "IDEA-007", "IDEA-001"])
        self.assertEqual(la["top"][1], {"id": "IDEA-007", "name": "Lịch Mùa Thử", "score": 61, "verdict": "PARK", "status": "parked", "round": "W49c"})
        # jobs
        names = [(j["name"], j["status"]) for j in s["jobs"]]
        self.assertEqual(names, [("lab-ads.scout", "RUNNING"), ("demo.build", "RUNNING"), ("lab-ads.spec", "EXITED")])
        jb = {j["name"]: j for j in s["jobs"]}
        d = jb["demo.build"]
        self.assertEqual((d["app"], d["kind"], d["team"], d["dir"], d["sid"], d["resumed"], d["exit"]),
                         ("demo", "build", "izi-team", "apps/demo", SID, False, None))
        self.assertTrue(590 <= d["elapsed_s"] <= 700)
        self.assertTrue(d["office"])
        self.assertEqual(d["state"]["status"], "RUNNING")
        self.assertEqual(d["state"]["fields"], {"VÒNG": "2", "CHUYẾN": "1", "MỨC FIX": "mặc định"})
        self.assertEqual([(a["id"], a["type"], a["desc"]) for a in d["agents"]], [("a111", "dev", "Sửa BUG-001")])
        # test_feed có thể đã nối thêm 2 dòng (input +15, output +2) trước khi test này chạy
        extra = (15, 2) if HQTest.appended else (0, 0)
        self.assertEqual(d["tokens"], {"input": 147 + extra[0], "output": 116 + extra[1], "cache_read": 4109})
        self.assertEqual(d["msgs"][0]["delivered_to"], "chính")
        self.assertEqual(d["msgs"][0]["delivered_ts"], self.now - 150)
        self.assertIsNone(d["msgs"][1]["delivered_ts"])
        sc = jb["lab-ads.scout"]
        self.assertEqual(sc["team"], "izi-scout")
        self.assertFalse(sc["office"])
        self.assertIsNone(sc["tokens"])
        self.assertEqual([(a["id"], a["type"], a["since"]) for a in sc["agents"]], [("aX1", "pain-miner", self.now - 100)])
        ex = jb["lab-ads.spec"]
        self.assertEqual((ex["exit"], ex["end"], ex["agents"]), (1, self.now - 3600, []))
        self.assertEqual(ex["elapsed_s"], 3600)
        # STATE: kế tiếp, nhật ký (tách giờ, mới nhất trước), quyết định, báo cáo
        self.assertEqual(s["next"], ["demo.build đang chạy chuyến fix 1", "chờ anh trả lời G1-003"])
        self.assertEqual(s["log"][0], {"t": "12-02 23:14", "text": "mở demo.build (/izi-team:team)"})
        self.assertEqual(s["log"][1], {"t": "2026-12-02 01:57", "text": "lab-ads.scout xong, mở INBOX G1-003"})
        self.assertEqual(s["log"][2], {"t": "2026-12-02 00:25", "text": "lab-ads.scout RUNNING 45m, để yên"})
        self.assertEqual(s["log"][3], {"t": "12-01", "text": "setup xong (company-setup)"})
        self.assertEqual(len(s["decisions"]), 3)
        # cột 6 `Mã`: dòng của CEO có D-<n>; ô trống và dòng 5 ô cũ → None
        self.assertEqual((s["decisions"][0]["who"], s["decisions"][0]["code"]), ("CEO", "D-14"))
        self.assertEqual(s["decisions"][0]["why"], "không tốn tiền, giữ ngày ra mắt")
        self.assertEqual(s["decisions"][1]["who"], "anh")
        self.assertEqual(s["decisions"][1]["why"], "GITHUB_TOKEN=••• dán nhầm")
        self.assertIsNone(s["decisions"][1]["code"])
        self.assertEqual((s["decisions"][2]["what"], s["decisions"][2]["why"], s["decisions"][2]["code"]),
                         ("mở vòng scout đầu tiên", "chưa có ý tưởng", None))
        self.assertEqual(s["report"]["date"], "2026-12-02")
        self.assertEqual(s["report"]["path"], "company/reports/2026-12-02.md")
        self.assertTrue(s["report"]["head"].startswith("# Báo cáo ngày 2026-12-02"))

    # ----- feed
    def test_feed(self):
        st, f, _ = self.get("/api/feed?job=demo.build")
        self.assertEqual(st, 200)
        evs = f["events"]
        kinds = {e["kind"] for e in evs}
        self.assertTrue({"tool", "agent_start", "agent_end", "error", "text", "msg"} <= kinds, kinds)
        seqs = [e["seq"] for e in evs]
        self.assertEqual(seqs, sorted(seqs))
        self.assertEqual(f["seq"], seqs[-1])
        by = lambda k: [(e["who"], e["what"]) for e in evs if e["kind"] == k]
        self.assertEqual(by("agent_start"), [("pm", "giao dev: Sửa BUG-001"), ("pm", "giao dev: Sửa BUG-002"), ("pm", "giao reviewer: Duyệt chuyến 1")])
        self.assertEqual(by("agent_end"), [("dev#2", "nộp báo cáo: BUG-002 đã sửa, commit abc123 trên fix/bug-002"),
                                           ("reviewer", "nộp báo cáo: APPROVE cả chuyến 1, không có xung đột")])
        self.assertEqual(by("error"), [("pm", "Exit code 1 flutter test failed: 2 tests")])
        self.assertEqual(by("text"), [("pm", "Bắt đầu chuyến fix 1: hai dev sửa BUG-001 và BUG-002 song song.")])
        tools = by("tool")
        self.assertIn(("pm", "Bash · curl -s -H 'Authorization: Bearer •••' https://api.example.invalid/ping"), tools)
        self.assertIn(("pm", "Read · demo/qa/BUGS.md"), tools)
        self.assertIn(("pm", "browser_navigate · http://localhost:3000/admin"), tools)
        self.assertIn(("dev", "Bash · flutter analyze lib/"), tools)
        self.assertIn(("dev", "Edit · features/stamp/stamp_screen.dart"), tools)
        self.assertIn(("dev#2", "Grep · BUG-002"), tools)
        self.assertIn(("reviewer", "Bash · git diff main...fix/bug-001"), tools)
        msgs = by("msg")
        self.assertIn(("anh", "lời nhắn: ưu tiên BUG-002"), msgs)
        self.assertIn(("anh", "đã giao cho chính"), msgs)
        ts = [e["ts"] for e in evs if e["kind"] == "agent_start"]
        self.assertEqual(ts[0], 1796176820)   # 2026-12-02T02:00:20Z
        self.assertTrue(all(isinstance(e["ts"], int) for e in evs))
        self.assertEqual([a["id"] for a in f["agents"]], ["a111"])
        self.assertEqual(f["tokens"]["input"], 147)
        raw = self.bodies[-1]
        for s in LEAKS:
            self.assertNotIn(s, raw)
        self.assert_clean(raw)

        # limit
        st, f2, _ = self.get("/api/feed?job=demo.build&limit=3")
        self.assertEqual([e["seq"] for e in f2["events"]], seqs[-3:])

        # nối thêm dòng → after chỉ nhận cái mới
        last = f["seq"]
        HQTest.appended = True
        with open(self.main_path, "a") as fh:
            fh.write(json.dumps({"type": "assistant", "isSidechain": False, "timestamp": "2026-12-02T02:05:00.000Z",
                                 "message": {"id": "msg_new1", "role": "assistant", "content": [{"type": "tool_use", "id": "tu_n1", "name": "Glob", "input": {"pattern": "**/*.dart"}}],
                                             "usage": {"input_tokens": 10, "output_tokens": 1, "cache_read_input_tokens": 0}}}) + "\n")
            fh.write('{"type": "assistant", "timestamp": "2026-12-02T02:05:0')   # dòng chưa ghi xong: chưa được đọc
        with open(self.a111_path, "a") as fh:
            fh.write(json.dumps({"type": "assistant", "isSidechain": True, "timestamp": "2026-12-02T02:05:01.000Z",
                                 "message": {"id": "msg_new2", "role": "assistant", "content": [{"type": "tool_use", "id": "tu_n2", "name": "Bash", "input": {"command": "flutter test test/new_test.dart"}}],
                                             "usage": {"input_tokens": 5, "output_tokens": 1, "cache_read_input_tokens": 0}}}) + "\n")
        st, f3, _ = self.get("/api/feed?job=demo.build&after=%d" % last)
        self.assertEqual([(e["who"], e["kind"], e["what"]) for e in f3["events"]],
                         [("pm", "tool", "Glob · **/*.dart"), ("dev", "tool", "Bash · flutter test test/new_test.dart")])
        self.assertTrue(all(e["seq"] > last for e in f3["events"]))
        self.assertEqual(f3["seq"], last + 2)
        self.assertEqual(f3["tokens"]["input"], 162)
        # gọi lại: không có gì mới
        st, f4, _ = self.get("/api/feed?job=demo.build&after=%d" % f3["seq"])
        self.assertEqual(f4["events"], [])
        self.assertEqual(f4["seq"], f3["seq"])
        # hoàn tất dòng dở → được đọc
        with open(self.main_path, "a") as fh:
            fh.write('2.000Z", "message": {"id": "msg_new3", "role": "assistant", "content": [{"type": "text", "text": "Chuyến 1 xong phần test, chờ dev còn lại."}]}}\n')
        st, f5, _ = self.get("/api/feed?job=demo.build&after=%d" % f3["seq"])
        self.assertEqual([(e["kind"], e["what"]) for e in f5["events"]], [("text", "Chuyến 1 xong phần test, chờ dev còn lại.")])

    def test_feed_other_jobs(self):
        st, f, _ = self.get("/api/feed?job=lab-ads.spec")
        self.assertEqual(st, 200)
        self.assertEqual((f["events"], f["agents"], f["tokens"]), ([], [], None))
        st, f, _ = self.get("/api/feed?job=tick")
        self.assertEqual(st, 200)
        self.assertEqual(f["events"], [])
        st, _, _ = self.get("/api/feed?job=nope.build")
        self.assertEqual(st, 404)
        st, _, _ = self.get("/api/feed?job=../../etc")
        self.assertEqual(st, 400)

    # ----- log, file
    def test_log_and_file(self):
        st, d, _ = self.get("/api/log?job=demo.build&lines=5")
        self.assertEqual(st, 200)
        self.assertEqual(d["text"].split("\n"), ["dòng 119", "dòng 120", "gửi lark •••", "API GITHUB_TOKEN=•••", "dòng cuối"])
        st, d, _ = self.get("/api/log?job=demo.build&lines=999")
        self.assertEqual(len(d["text"].split("\n")), 123)   # cả file (123 dòng < 200)
        st, d, _ = self.get("/api/log?job=tick")
        self.assertEqual((st, d["text"]), (200, None))
        st, d, _ = self.get("/api/file?name=report")
        self.assertEqual((d["name"], d["path"]), ("report", "company/reports/2026-12-02.md"))
        st, d, _ = self.get("/api/file?name=report&date=2026-12-01")
        self.assertIn("2026-12-01", d["text"])
        st, d, _ = self.get("/api/file?name=decisions")
        self.assertIn("GITHUB_TOKEN=•••", d["text"])
        st, d, _ = self.get("/api/file?name=inbox")
        self.assertIn("### G1-003 [MỞ]", d["text"])
        for bad in ("/api/file?name=CONFIG", "/api/file?name=../company/CONFIG.md", "/api/file?name=report&date=../../x"):
            st, _, _ = self.get(bad)
            self.assertEqual(st, 404, bad)

    # ----- inbox chi tiết
    def test_inbox_detail(self):
        st, d, _ = self.get("/api/inbox/G1-003")
        self.assertEqual(st, 200)
        self.assertEqual(d["item"]["id"], "G1-003")
        ideas = {i["ref"]: i for i in d["ideas"]}
        self.assertEqual(list(ideas), ["lab-ads:IDEA-001", "lab-ads:IDEA-007"])
        a, b = ideas["lab-ads:IDEA-001"], ideas["lab-ads:IDEA-007"]
        self.assertEqual((a["name"], a["score"], a["verdict"], a["status"], a["round"]), ("Máy Tính Thử", 58, "PARK", "parked", "W49b"))
        self.assertEqual(a["validation"], "KHÔNG ĐỦ")
        self.assertEqual(a["pitch"], "Người lao động dùng để tính phụ cấp ngay, không phải xem quảng cáo trước.")
        self.assertEqual(a["against"], "trần doanh thu thấp, đối thủ chép được trong một bản cập nhật.")
        self.assertEqual(a["card"], "lab-ads/scout/ideas/IDEA-001-may-tinh-thu.md")
        self.assertEqual(b["validation"], "CẦN TEST TRẢ PHÍ")
        self.assertEqual(b["pitch"], "Xem giờ theo mùa của đúng huyện mình, không quảng cáo che đồng hồ.")
        self.assertEqual(b["against"], "Chỉ có phiên trong một tháng mỗi năm.")
        for path in ("/api/inbox/H-002", "/api/inbox/G1-999", "/api/inbox/X-1"):
            st, _, _ = self.get(path)
            self.assertEqual(st, 404, path)

    def test_ref_resolution(self):
        h = self.srv.hq
        self.assertEqual(h.resolve_refs("IDEA-001 và IDEA-008"), ["lab:IDEA-001", "lab-ads:IDEA-001", "lab-ads:IDEA-008"])
        self.assertEqual(h.resolve_refs("xem lab-ads/scout: IDEA-001"), ["lab-ads:IDEA-001"])
        self.assertEqual(h.resolve_refs("sub:IDEA-005 lab-ads:IDEA-002"), ["lab:IDEA-005", "lab-ads:IDEA-002"])

    # ----- bảo vệ
    def test_guards(self):
        st, d, _ = self.get("/api/state", host="evil.example:%d" % self.port)
        self.assertEqual((st, d["ok"]), (403, False))
        st, _, _ = self.get("/api/ping", host="127.0.0.1:1")
        self.assertEqual(st, 403)
        st, d, _ = self.get("/api/ping", host="localhost:%d" % self.port)
        self.assertEqual(st, 200)
        n = len(self.calls_log())
        st, d = self.post({"action": "kick"}, token=False)
        self.assertEqual((st, d["ok"]), (403, False))
        st, d = self.post({"action": "kick"}, token="deadbeef" * 4)
        self.assertEqual(st, 403)
        st, d = self.post({"action": "kick"}, origin="http://evil.example")
        self.assertEqual(st, 403)
        st, d = self.post({"action": "kick"}, ctype="text/plain")
        self.assertEqual(st, 403)
        st, d = self.post({"action": "kick"}, host="evil.example:%d" % self.port)
        self.assertEqual(st, 403)
        st, d = self.post({"action": "kick", "pad": "x" * (70 * 1024)})
        self.assertEqual(st, 403)
        for bad in ({"action": "stop", "job": "demo"}, {"action": "stop", "job": "demo.build; rm -rf /"}, {"action": "msg", "job": "demo.build", "mode": "x", "text": "a"},
                    {"action": "msg", "job": "demo.build", "mode": "inject", "text": "x" * 2001}, {"action": "answer", "id": "G2-1", "answer": "a"},
                    {"action": "answer", "id": "G1-003", "answer": "  "}, {"action": "office", "slug": "../x"},
                    {"action": "ceo", "text": " \n "}, {"action": "ceo", "text": "x" * 2001}, {"action": "ceo"}, {"action": "rm"}, ["kick"]):
            st, d = self.post(bad)
            self.assertEqual(st, 400, bad)
        st, raw, _ = self.req("POST", "/api/action", body=b"{nope", headers={"Content-Type": "application/json", "X-HQ-Token": self.token})
        self.assertEqual(st, 400)
        self.assertEqual(len(self.calls_log()), n, "không lệnh nào được gọi khi bị chặn")

    # ----- hành động
    def test_actions(self):
        n = len(self.calls_log())
        st, d = self.post({"action": "msg", "job": "demo.build", "mode": "inject", "text": "xin chào\x07\nđọc lại BUG-002"}, origin="http://127.0.0.1:%d" % self.port)
        self.assertEqual(st, 200)
        self.assertEqual((d["ok"], d["rc"]), (True, 0))
        calls = self.calls_log()[n:]
        self.assertEqual(calls[0]["args"], ["msg", "demo.build", "inject", "xin chào\nđọc lại BUG-002"])
        self.assertEqual(os.path.realpath(calls[0]["root"]), os.path.realpath(self.root))
        self.assertEqual(os.path.realpath(calls[0]["cwd"]), os.path.realpath(self.root))

        n = len(self.calls_log())
        st, d = self.post({"action": "answer", "id": "G1-003", "answer": "c\nvì doanh thu thấp"})
        self.assertTrue(d["ok"])
        self.assertEqual([c["args"] for c in self.calls_log()[n:]], [["answer", "G1-003", "c vì doanh thu thấp"], ["kick"]])
        self.assertIn("ĐÃ GHI: G1-003", d["output"])
        self.assertIn("ĐÃ GỌI LƯỢT ĐIỀU PHỐI", d["output"])

        n = len(self.calls_log())
        st, d = self.post({"action": "ceo", "text": "  tuần này dồn sức cho store\x07\nhỏi: sao chưa có video?  "})
        self.assertEqual((st, d["ok"], d["kick_rc"]), (200, True, 0))
        self.assertEqual([c["args"] for c in self.calls_log()[n:]], [["ceo", "tuần này dồn sức cho store\nhỏi: sao chưa có video?"], ["kick"]])
        self.assertIn("ĐÃ GỌI LƯỢT ĐIỀU PHỐI", d["output"])

        n = len(self.calls_log())
        for body, args in (({"action": "pause"}, ["pause", "anh"]), ({"action": "resume"}, ["resume", "anh"]), ({"action": "kick"}, ["kick"]),
                           ({"action": "restart", "job": "lab-ads.spec"}, ["restart", "lab-ads.spec"])):
            st, d = self.post(body)
            self.assertEqual((st, d["ok"]), (200, True), body)
            self.assertEqual(self.calls_log()[-1]["args"], args)
        st, d = self.post({"action": "office", "slug": "demo"})
        self.assertEqual(d["url"], "http://localhost:7777/office/")
        st, d = self.post({"action": "stop", "job": "demo.build"})
        self.assertEqual((st, d["ok"], d["rc"]), (200, False, 2))
        self.assertIn("key •••", d["output"])
        self.assert_clean(json.dumps(d))

        with open(os.path.join(self.root, "company", "runs", "hq-actions.log")) as f:
            log = f.read()
        self.assertRegex(log, r"(?m)^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2} msg demo\.build inject xin chào đọc lại BUG-002 rc=0$")
        self.assertRegex(log, r"(?m) answer G1-003 c vì doanh thu thấp rc=0$")
        self.assertRegex(log, r"(?m) kick sau ceo rc=0$")
        self.assertRegex(log, r"(?m) stop demo\.build rc=2$")

    # ----- bí mật: không phản hồi nào chứa giá trị bí mật
    def test_zz_no_secret_anywhere(self):
        for p in ("/api/state", "/api/feed?job=demo.build", "/api/log?job=demo.build&lines=200", "/api/file?name=decisions",
                  "/api/inbox/G1-003", "/api/file?name=state"):
            self.get(p)
        self.assertGreater(len(self.bodies), 5)
        for b in self.bodies:
            self.assert_clean(b)
        self.assertTrue(any("•••" in b for b in self.bodies))

    def test_masker_reload(self):
        m = self.srv.hq.masker
        self.assertEqual(m.text("a %s b" % SECRET), "a ••• b")
        self.assertEqual(m.text("SHORT=abc ok"), "SHORT=abc ok")
        self.assertEqual(m.text("MY_API_KEY: abcdef123"), "MY_API_KEY: •••")
        sec = self.srv.hq.secrets_path()
        with open(sec, "a") as f:
            f.write("NEW_ONE=brand-new-value-42\n")
        st = os.stat(sec)
        os.utime(sec, (st.st_atime, st.st_mtime + 5))
        self.assertEqual(m.text("x brand-new-value-42"), "x •••")

    # ----- dòng lệnh
    def test_dump_state_cli(self):
        r = subprocess.run([sys.executable, "-I", HQ_PY, "--root", self.root, "--claude-dir", self.claude, "--dump-state"],
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=60)
        self.assertEqual(r.returncode, 0, r.stderr)
        out = r.stdout.decode("utf-8")
        s = json.loads(out)
        self.assertEqual(s["inbox"][0]["recommended"], "c")
        self.assert_clean(out)
        # workspace chưa có token: dump-state không tạo gì
        bare = os.path.join(self.tmp, "bare")
        os.makedirs(os.path.join(bare, "company"))
        with open(os.path.join(bare, "company", "CONFIG.md"), "w") as f:
            f.write("TÊN: Trống\n")
        r = subprocess.run([sys.executable, "-I", HQ_PY, "--root", bare, "--claude-dir", self.claude, "--dump-state"],
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=60)
        self.assertEqual(r.returncode, 0, r.stderr)
        s = json.loads(r.stdout.decode("utf-8"))
        self.assertEqual((s["inbox"], s["jobs"], s["labs"], s["portfolio"], s["report"]), ([], [], [], [], None))
        self.assertEqual(s["staff"], {"members": [], "reqs": []})   # chưa có STAFF.md / company/hr: không lỗi
        self.assertEqual(s["company"]["name"], "Trống")
        self.assertEqual(os.listdir(os.path.join(bare, "company")), ["CONFIG.md"])

    # ----- vai mới của izi-company (SPEC §5, §6.9)
    def test_company_roles(self):
        for ok in ("demo.ops", "demo.infra", "demo.brand", "company.brand", "lab-ads.scout"):
            self.assertTrue(hq.JOB_RE.match(ok), ok)
        for bad in ("demo.opsx", "demo.ceo", "company", ".brand"):
            self.assertFalse(hq.JOB_RE.match(bad), bad)
        self.assertEqual(hq.HQ.team_of("ops"), ("izi-company", "ops"))
        self.assertEqual(hq.HQ.team_of("brand"), ("izi-company", "brand"))
        self.assertEqual(hq.HQ.team_of("build"), ("izi-team", "qa"))
        h = self.srv.hq
        J = h.jobs_dir
        demo = os.path.join(self.root, "apps", "demo")
        try:
            for name, d in (("demo.ops", demo), ("company.brand", self.root)):
                with open(os.path.join(J, name + ".job"), "w") as f:
                    f.write("pid=%d\nstart=%d\ndir=%s\nlog=x\nprompt=/izi-company:%s\n" % (dead_pid(), self.now - 60, d, name.split(".")[1]))
            i = h.job_info("demo.ops", self.now, 12, {"demo"})
            self.assertEqual((i["team"], i["role"], i["role_label"], i["app"], i["kind"]), ("izi-company", "ops", "Platform Ops", "demo", "ops"))
            # không có STATE riêng: không được đọc nhầm qa/STATE.md của team code
            self.assertEqual(i["_statedir"], os.path.join(demo, ".izi-company"))
            b = h.job_info("company.brand", self.now, 12, {"demo"})
            self.assertEqual((b["app"], b["role_label"], b["office"]), ("company", "Thương hiệu", False))
            self.assertIsNone(h.job_info("demo.build", self.now, 12, {"demo"})["role"])
            jb = {j["name"]: j for j in h.jobs(self.now)}
            self.assertIsNone(jb["demo.ops"]["state"])
            self.assertEqual(jb["company.brand"]["role_label"], "Thương hiệu")
            self.assertEqual(hq.JobFeed(h, "demo.ops", "izi-company", demo, None, self.now).main_who, "Platform Ops")
            self.assertEqual(hq.JobFeed(h, "demo.infra", "izi-company", demo, None, self.now).main_who, "Hạ tầng")
            self.assertEqual(hq.JobFeed(h, "company.brand", "izi-company", self.root, None, self.now).main_who, "Thương hiệu")
            n = len(self.calls_log())
            st, d = self.post({"action": "restart", "job": "company.brand"})
            self.assertEqual((st, d["ok"]), (200, True))
            self.assertEqual(self.calls_log()[n]["args"], ["restart", "company.brand"])
            st, _, _ = self.get("/api/feed?job=demo.ops")
            self.assertEqual(st, 200)
        finally:
            for name in ("demo.ops", "company.brand"):
                try:
                    os.remove(os.path.join(J, name + ".job"))
                except FileNotFoundError:
                    pass
            h.feeds.pop("demo.ops", None)
            h.feeds.pop("company.brand", None)

    def test_need_human_block_and_nonblocking(self):
        st, s, _ = self.get("/api/state")
        p = {a["slug"]: a for a in s["portfolio"]}["need"]
        self.assertEqual((p["state"]["status"], p["state"]["ask_kind"], p["state"]["ask_fallback"]), ("NEED_HUMAN", "QUYẾT", "b"))
        self.assertTrue(p["state"]["ask_options"].startswith("a) chờ anh cấp server"))
        self.assertEqual(p["state"]["ask_recommend"], "b — miễn phí, giữ được ngày ra mắt")
        self.assertIsNone(s["portfolio"][0]["state"]["ask_kind"])
        inbox = {i["id"]: i for i in s["inbox"]}
        self.assertEqual(inbox["H-004"]["meanwhile"], "release chạy tới bước nộp iOS; Android đứng yên")
        self.assertTrue(inbox["H-004"]["nonblocking"])
        self.assertIn("Trong lúc chờ:", inbox["H-004"]["body"])
        self.assertEqual((inbox["G1-003"]["meanwhile"], inbox["G1-003"]["nonblocking"]), (None, False))
        st, d, _ = self.get("/api/inbox/H-004")
        self.assertTrue(d["item"]["nonblocking"])

    def test_page_knows_roles(self):
        page = page_text()
        for s in ("Platform Ops", "Hạ tầng", "Thương hiệu", "không chặn", "teamLabel(j)", "it.meanwhile"):
            self.assertIn(s, page)

    def test_page_shows_decision_code(self):
        # quyết định của CEO hiện mã D-<n> cạnh dòng, kèm gợi ý đảo lại bằng /company reject D-<n>
        page = page_text()
        for s in ("d.code", "r.code ? h('span', { class: 'code', text: r.code", "/company reject ' + r.code", "who === 'CEO'"):
            self.assertIn(s, page)

    def test_masker_shell_quoted(self):
        m = self.srv.hq.masker
        sec = self.srv.hq.secrets_path()
        with open(sec, "a") as f:
            f.write("QUOTED='it'\\''s-a-$ecret v'\nDQ=\"dq-secret-123\"\n")
        st = os.stat(sec)
        os.utime(sec, (st.st_atime, st.st_mtime + 7))
        self.assertEqual(m.text("x it's-a-$ecret v y"), "x ••• y")
        self.assertEqual(m.text("dq-secret-123"), "•••")

    # ----- Bộ phận Nhân sự (docs/hr/SPEC.md §9)
    def test_g7_inbox(self):
        st, s, _ = self.get("/api/state")
        g = {i["id"]: i for i in s["inbox"]}["G7-001"]
        self.assertEqual((g["kind"], g["title"], g["date"], g["app"], g["team"]),
                         ("G7", "Tuyển Soát tiếng Hàn (ko-proofreader)", "2026-12-03", "demo", "hr"))
        self.assertEqual([o["key"] for o in g["options"]], ["a", "b", "c"])
        self.assertEqual(g["options"][1]["label"], "tuyển nhưng sửa — ghi điều cần sửa trong trả lời")
        self.assertEqual(g["recommended"], "a")
        self.assertEqual(g["detail"], "company/hr/REQ-001.md")
        self.assertTrue(g["reply_hint"].startswith("/company approve G7-001 a"))
        self.assertIn("Phỏng vấn: 20 mục", g["body"])
        self.assertIsNone({i["id"]: i for i in s["inbox"]}["G1-003"]["detail"])   # Chi tiết ngoài company/hr: không gắn link
        self.assertTrue(hq.INBOX_ID_RE.match("G7-001"))
        st, d, _ = self.get("/api/inbox/G7-001")
        self.assertEqual((st, d["item"]["id"], d["ideas"]), (200, "G7-001", []))
        # trả lời G7 (b kèm ghi chú) đi qua company.sh answer như mọi cổng
        n = len(self.calls_log())
        st, d = self.post({"action": "answer", "id": "G7-001", "answer": "b — chỉ nhận lô ≤ 50 mục"})
        self.assertEqual((st, d["ok"]), (200, True))
        self.assertEqual([c["args"] for c in self.calls_log()[n:]], [["answer", "G7-001", "b — chỉ nhận lô ≤ 50 mục"], ["kick"]])
        st, d = self.post({"action": "answer", "id": "G8-001", "answer": "a"})
        self.assertEqual(st, 400)

    def test_staff_state(self):
        st, s, _ = self.get("/api/state")
        sf = s["staff"]
        self.assertEqual(sf["members"], [
            {"id": "NV-001", "role": "content-editor", "name": "Biên tập nội dung", "plugin": "izi-staff", "hired": "2026-12-01",
             "req": "trực tiếp", "status": "thử việc", "jobs": 0, "pass": 0, "fail": 0, "note": "N3 demo"},
            {"id": "NV-002", "role": "data-entry", "name": "Nhập liệu", "plugin": "izi-staff", "hired": "2026-11-20",
             "req": "REQ-002", "status": "chính thức", "jobs": 3, "pass": 3, "fail": 0, "note": None}])
        self.assertEqual(sf["reqs"], [
            {"id": "REQ-001", "title": "Soát tiếng Hàn (ko-proofreader)", "status": "chờ G7", "app": "demo", "g7": "G7-001", "conclusion": "ĐỀ XUẤT TUYỂN"},
            {"id": "REQ-002", "title": "Nhập liệu (data-entry)", "status": "đã tuyển NV-002", "app": "demo", "g7": "G7-000", "conclusion": "ĐỀ XUẤT TUYỂN"}])
        self.assertEqual(self.srv.hq.staff_names(), {"content-editor": "Biên tập nội dung", "data-entry": "Nhập liệu"})

    def test_staff_reqs_limit_and_broken(self):
        # 7 REQ kết thúc + 1 đang mở → đang mở trước, rồi 5 REQ kết thúc gần nhất; file hỏng không làm hỏng state
        tmp = os.path.join(self.tmp, "ws-reqs")
        os.makedirs(os.path.join(tmp, "company", "hr"))
        with open(os.path.join(tmp, "company", "CONFIG.md"), "w") as f:
            f.write("TÊN: R\n")
        for i in range(1, 8):
            p = os.path.join(tmp, "company", "hr", "REQ-%03d.md" % i)
            with open(p, "w") as f:
                f.write("# REQ-%03d Vai %d (vai-%d) — 2026-12-01\nTrạng thái: không tuyển\nNguồn: H-1 · App: x\n" % (i, i, i))
            os.utime(p, (1000 + i, 1000 + i))
        with open(os.path.join(tmp, "company", "hr", "REQ-010.md"), "w") as f:
            f.write("# REQ-010 Mới (moi) — 2026-12-05\nTrạng thái: phỏng vấn\n")
        with open(os.path.join(tmp, "company", "hr", "REQ-011.md"), "wb") as f:
            f.write(b"\xff\xfe\x00garbage")
        with open(os.path.join(tmp, "company", "STAFF.md"), "wb") as f:
            f.write(b"| NV-x | \xff |\n| NV-009 | ok-role |\n")
        h = hq.HQ(tmp, port=1, claude_dir=self.claude, readonly=True)
        sf = h.build_state()["staff"]
        self.assertEqual([r["id"] for r in sf["reqs"]], ["REQ-010", "REQ-011", "REQ-007", "REQ-006", "REQ-005", "REQ-004", "REQ-003"])
        self.assertEqual((sf["reqs"][0]["status"], sf["reqs"][0]["app"], sf["reqs"][0]["g7"]), ("phỏng vấn", None, None))
        self.assertIsNone(sf["reqs"][1]["status"])
        self.assertEqual([(m["id"], m["role"], m["name"], m["jobs"]) for m in sf["members"]], [("NV-009", "ok-role", None, 0)])

    def test_file_path(self):
        st, d, _ = self.get("/api/file?path=company/hr/REQ-001.md")
        self.assertEqual((st, d["path"]), (200, "company/hr/REQ-001.md"))
        self.assertIn("Trạng thái: chờ G7", d["text"])
        st, d, _ = self.get("/api/file?path=company/STAFF.md")
        self.assertEqual(st, 200)
        self.assertIn("| NV-001 | content-editor |", d["text"])
        st, d, _ = self.get("/api/file?path=company/hr/REQ-001/trial/sample.json")
        self.assertEqual((st, json.loads(d["text"])["ok"]), (200, 19))
        hrd = os.path.join(self.root, "company", "hr")
        outside = os.path.join(self.tmp, "outside.md")
        with open(outside, "w") as f:
            f.write("PRIVATE-FILE-CONTENT-XYZ\n")
        os.symlink(outside, os.path.join(hrd, "leak.md"))
        os.symlink(os.path.join(self.root, "company", "CONFIG.md"), os.path.join(hrd, "cfg.md"))
        os.symlink(self.tmp, os.path.join(hrd, "dirlink"))
        try:
            for bad in ("company/CONFIG.md", "company/INBOX.md", "company/hr/REQ-001/trial/run.sh", "company/hr/../CONFIG.md",
                        "company/hr/%2e%2e/CONFIG.md", "company/hr/./REQ-001.md", "../outside.md", "/etc/passwd", "company/hr/nope.md",
                        "company/hr/leak.md", "company/hr/cfg.md", "company/hr/dirlink/outside.md", "company/hr", "company/STAFF.md/",
                        "company//STAFF.md", "Company/STAFF.md", "company/hr/.hidden.md", ""):
                st, d, _ = self.get("/api/file?path=" + bad)
                self.assertEqual(st, 404, bad)
            for b in self.bodies[-18:]:
                self.assertNotIn("PRIVATE-FILE-CONTENT-XYZ", b)
                self.assertNotIn("__SECRETS__", b)
        finally:
            for n in ("leak.md", "cfg.md", "dirlink"):
                os.remove(os.path.join(hrd, n))
            os.remove(outside)
        # name= cũ vẫn như trước
        st, d, _ = self.get("/api/file?name=inbox")
        self.assertIn("### G7-001 [MỞ]", d["text"])

    def test_staff_jobs(self):
        self.assertEqual(hq.HQ.team_of("content-editor"), ("izi-staff", "content-editor"))
        self.assertEqual(hq.HQ.team_of("hr"), ("izi-company", "hr"))
        self.assertTrue(hq.JOB_RE.match("company.hr"))
        self.assertEqual(hq.COMPANY_ROLES["hr"], "Nhân sự")
        h = self.srv.hq
        self.assertTrue(h.job_name_ok("demo.content-editor"))
        for bad in ("demo.ko-proofreader", "demo.ceo", "demo", "demo.content-editor; rm", "../x.content-editor"):
            self.assertFalse(h.job_name_ok(bad), bad)
        J = h.jobs_dir
        demo = os.path.join(self.root, "apps", "demo")
        try:
            for name, d in (("demo.content-editor", demo), ("company.hr", self.root)):
                with open(os.path.join(J, name + ".job"), "w") as f:
                    f.write("pid=%d\nstart=%d\ndir=%s\nlog=x\nprompt=/izi-staff:%s\n" % (dead_pid(), self.now - 60, d, name.split(".")[1]))
            i = h.job_info("demo.content-editor", self.now, 12, {"demo"})
            self.assertEqual((i["team"], i["role"], i["role_label"], i["app"], i["kind"]),
                             ("izi-staff", "content-editor", "Biên tập nội dung", "demo", "content-editor"))
            self.assertEqual(i["_statedir"], os.path.join(demo, ".izi-company"))
            c = h.job_info("company.hr", self.now, 12, {"demo"})
            self.assertEqual((c["team"], c["role"], c["role_label"], c["office"]), ("izi-company", "hr", "Nhân sự", False))
            h.invalidate()
            st, s, _ = self.get("/api/state")
            jb = {j["name"]: j for j in s["jobs"]}
            self.assertEqual((jb["demo.content-editor"]["team"], jb["demo.content-editor"]["role_label"]), ("izi-staff", "Biên tập nội dung"))
            self.assertIsNone(jb["demo.content-editor"]["state"])
            self.assertEqual(hq.JobFeed(h, "demo.content-editor", "izi-staff", demo, None, self.now).main_who, "Biên tập nội dung")
            self.assertEqual(hq.JobFeed(h, "company.hr", "izi-company", self.root, None, self.now).main_who, "Nhân sự")
            n = len(self.calls_log())
            st, d = self.post({"action": "restart", "job": "demo.content-editor"})
            self.assertEqual((st, d["ok"]), (200, True))
            st, d = self.post({"action": "msg", "job": "demo.content-editor", "mode": "next", "text": "lô sau 50 mục"})
            self.assertEqual((st, d["ok"]), (200, True))
            self.assertEqual([c["args"] for c in self.calls_log()[n:]],
                             [["restart", "demo.content-editor"], ["msg", "demo.content-editor", "next", "lô sau 50 mục"]])
            st, _ = self.post({"action": "restart", "job": "demo.ko-proofreader"})   # vai không có trong STAFF.md
            self.assertEqual(st, 400)
            for path in ("/api/feed?job=demo.content-editor", "/api/feed?job=company.hr", "/api/log?job=demo.content-editor"):
                st, _, _ = self.get(path)
                self.assertEqual(st, 200, path)
            st, _, _ = self.get("/api/feed?job=demo.ko-proofreader")
            self.assertEqual(st, 400)
        finally:
            for name in ("demo.content-editor", "company.hr"):
                try:
                    os.remove(os.path.join(J, name + ".job"))
                except FileNotFoundError:
                    pass
                h.feeds.pop(name, None)

    def test_page_knows_staff(self):
        page = page_text()
        for s in ("G7: 'Cổng G7 · Tuyển nhân sự'", "hr: 'Nhân sự'", "izi-staff", "needsNote(it, o.key)", "noteBox(id, u.note)",
                  "'/api/file?path=' + encodeURIComponent(path)", "staffVM(st)", "renderStaff", "'Chưa có nhân viên.'",
                  "fileHref(it.detail)", "'Mở ' + r.g7", "'chính thức' ? 't-run'", "'thử việc' ? 't-human'"):
            self.assertIn(s, page)

    def test_token_created(self):
        bare = os.path.join(self.tmp, "bare2")
        os.makedirs(os.path.join(bare, "company"))
        with open(os.path.join(bare, "company", "CONFIG.md"), "w") as f:
            f.write("TÊN: X\n")
        h = hq.HQ(bare, port=1, claude_dir=self.claude)
        p = os.path.join(bare, "company", ".jobs", "hq.token")
        self.assertRegex(h.token, r"^[0-9a-f]{32}$")
        self.assertEqual(oct(os.stat(p).st_mode & 0o777), "0o600")
        self.assertEqual(hq.HQ(bare, port=1, claude_dir=self.claude).token, h.token)



# ================================================================ lõi Trụ sở điều khiển (CONTROL-SPEC §2.2, §2.5)
FAKE_EXT_OK = r"""
# mảng giả (tên trong danh sách cố định EXT): get, get_prefix, raw_prefix, action nặng, summary, tab
import os

def zz_get(hq, q, path):
    t = hq.md_table(os.path.join(hq.root, "zz", "T.md"))
    return 200, {"ok": True, "x": q.get("x"), "leak": "khoá là " + os.environ.get("ZZ_SECRET", ""), "rows": t["rows"] if t else None,
                 "has_ext": hq.ext("ideas") is not None, "no_ext": hq.ext("dev") is None, "now": hq.now()}

def zz_raw(hq, q, path, headers):
    p = hq.safe_path(os.path.join(hq.root, "zz", "media"), q.get("path", ""), ("bin", ".TXT", "mp4"))
    return (200, p, "video/mp4" if p and p.endswith(".mp4") else None, {"X-Zz": "1"}) if p else (404, None, None, None)

def zz_validate(body):
    n = body.get("n")
    if not isinstance(n, int) or n < 0:
        raise ValueError("n sai")
    return ["zz", str(n)], "zz %d" % n

def register(reg):
    reg.get("/api/zz", zz_get)
    reg.get_prefix("/api/zz/", lambda hq, q, p: (200, {"tail": p[len("/api/zz/"):]}))
    reg.get_prefix("/api/zz/long/", lambda hq, q, p: (200, {"long": p[len("/api/zz/long/"):]}))
    reg.get("/api/zz-missing", lambda hq, q, p: (404, "không có thẻ"))
    reg.raw_prefix("/api/zzraw/", zz_raw)
    reg.raw_prefix("/api/zz/long/media", zz_raw)        # raw dài hơn get_prefix /api/zz/long/ → raw thắng
    reg.action("zzmix", lambda b: (["zz", "mix"], "mix"), heavy=lambda b: b.get("big") is True)
    reg.action("zz", zz_validate, heavy=True)
    reg.action("zzlight", lambda b: (["zz", "nhẹ"], "nhẹ"))
    reg.summary(lambda hq, now: {"worth": 3, "total": 9})
    reg.tab("ideas", "Ý tưởng", 10)
"""
FAKE_EXT_IMPORT_ERR = "raise ImportError('mảng hỏng khi nạp')\n"
FAKE_EXT_REGISTER_ERR = r"""
def register(reg):
    reg.get("/api/half", lambda hq, q, p: (200, {"ok": True}))
    reg.tab("mkt", "Marketing", 30)
    raise KeyError("register hỏng giữa chừng")
"""


class HQCoreTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = T = tempfile.mkdtemp(prefix="hqcore-")
        cls.root = root = os.path.join(T, "ws")
        shutil.copytree(os.path.join(FX, "workspace"), root)
        os.environ["HOME"] = os.path.join(T, "home")
        sec = os.path.join(T, "secrets.env")
        with open(sec, "w") as f:
            f.write("ZZ_SECRET=%s\n" % SECRET)
        os.environ["ZZ_SECRET"] = SECRET
        cfg = os.path.join(root, "company", "CONFIG.md")
        with open(cfg) as f:
            s = f.read()
        with open(cfg, "w") as f:
            f.write(s.replace("__SECRETS__", sec))
        os.makedirs(os.path.join(root, "zz", "media", "sub"))
        os.makedirs(os.path.join(root, "zz", "media", ".an"))
        with open(os.path.join(root, "zz", "T.md"), "w") as f:
            f.write("# zz\n\n| ID | Status |\n|---|---|\n| FEAT-1 | merged (abc) |\n")
        cls.blob = bytes(range(256)) * 4      # 1024 byte
        with open(os.path.join(root, "zz", "media", "sub", "a.mp4"), "wb") as f:
            f.write(cls.blob)
        with open(os.path.join(root, "zz", "media", "log.txt"), "w") as f:
            f.write("token %s\n" % SECRET)
        with open(os.path.join(root, "zz", "media", ".an", "x.bin"), "wb") as f:
            f.write(b"x")
        with open(os.path.join(root, "zz", "outside.bin"), "wb") as f:
            f.write(b"ngoai")
        os.symlink(os.path.join(root, "zz", "outside.bin"), os.path.join(root, "zz", "media", "link.bin"))
        cls.ext = ext = os.path.join(T, "ext")
        os.makedirs(ext)
        for name, src in (("hq_ideas", FAKE_EXT_OK), ("hq_dev", FAKE_EXT_IMPORT_ERR), ("hq_mkt", FAKE_EXT_REGISTER_ERR)):
            with open(os.path.join(ext, name + ".py"), "w") as f:
                f.write(src)
        with open(os.path.join(ext, "hq_lạ.py"), "w") as f:   # không có trong EXT → không bao giờ chạy
            f.write("raise SystemExit('không được nạp')\n")
        cls.calls = os.path.join(T, "calls.txt")
        fake = os.path.join(T, "company.sh")
        with open(fake, "w") as f:
            f.write('#!/bin/bash\necho "$*" >> "%s"\necho "chạy $*"\n' % cls.calls)
        cls.token = "fedcba9876543210fedcba9876543210"
        os.makedirs(os.path.join(root, "company", ".jobs"))
        with open(os.path.join(root, "company", ".jobs", "hq.token"), "w") as f:
            f.write(cls.token + "\n")
        cls.ext_log = io.StringIO()   # traceback của mảng hỏng (hq.py ghi stderr) — không làm rối đầu ra test
        with contextlib.redirect_stderr(cls.ext_log):
            cls.srv = hq.make_server(root, 0, os.path.join(T, "claude"), ext_dir=ext)
        cls.srv.hq.company_sh = fake
        cls.port = cls.srv.server_address[1]
        threading.Thread(target=cls.srv.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.srv.shutdown()
        cls.srv.server_close()
        os.environ.pop("ZZ_SECRET", None)
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def req(self, method, path, body=None, headers=None, port=None):
        port = port or self.port
        c = http.client.HTTPConnection("127.0.0.1", port, timeout=10)
        h = {"Host": "127.0.0.1:%d" % port}
        h.update(headers or {})
        c.request(method, path, body=json.dumps(body).encode() if body is not None else None, headers=h)
        r = c.getresponse()
        raw = r.read()
        hdrs = dict((k.lower(), v) for k, v in r.getheaders())
        c.close()
        return r.status, raw, hdrs

    def get(self, path, **kw):
        st, raw, h = self.req("GET", path, **kw)
        return st, json.loads(raw.decode("utf-8")), h

    def post(self, body, port=None, token=None):
        st, raw, _ = self.req("POST", "/api/action", body=body, port=port,
                              headers={"Content-Type": "application/json", "X-HQ-Token": token or self.token})
        return st, json.loads(raw.decode("utf-8"))

    def test_state_has_summary_tabs_errors(self):
        st, s, _ = self.get("/api/state")
        self.assertEqual(st, 200)
        self.assertEqual(s["version"], "0.4.0")
        self.assertEqual(s["summary"], {"ideas": {"worth": 3, "total": 9}})
        self.assertEqual([t["id"] for t in s["tabs"]], ["home", "ideas"])
        self.assertEqual(s["tabs"][1], {"id": "ideas", "title": "Ý tưởng", "order": 10})
        errs = {e["ext"]: e["error"] for e in s["ext_errors"]}
        self.assertEqual(errs, {"hq_dev": "ImportError", "hq_mkt": "KeyError"})
        self.assertIn("không nạp được mảng hq_dev: ImportError", self.ext_log.getvalue())
        self.assertIn("company", s)   # lõi vẫn trả state đủ

    def test_ext_get_and_prefix(self):
        st, d, _ = self.get("/api/zz?x=1")
        self.assertEqual(st, 200)
        self.assertEqual((d["ok"], d["x"], d["has_ext"], d["no_ext"]), (True, "1", True, True))
        self.assertEqual(d["rows"], [{"ID": "FEAT-1", "Status": "merged (abc)"}])
        self.assertNotIn(SECRET, json.dumps(d))
        self.assertIn("•••", d["leak"])
        self.assertEqual(self.get("/api/zz/abc")[1], {"tail": "abc"})
        self.assertEqual(self.get("/api/zz/long/x")[1], {"long": "x"})     # prefix dài được xét trước
        st, raw, _ = self.req("GET", "/api/zz/long/media?path=sub/a.mp4")    # raw_prefix dài hơn thắng get_prefix
        self.assertEqual((st, raw), (200, self.blob))
        st, d, _ = self.get("/api/zz-missing")
        self.assertEqual((st, d["ok"], d["error"]), (404, False, "không có thẻ"))
        self.assertEqual(self.get("/api/half")[0], 404)                    # register hỏng → không giữ gì của mảng đó
        self.assertEqual(self.get("/api/nope")[0], 404)
        self.assertEqual(self.get("/api/state")[0], 200)                   # route lõi trước mảng

    def test_raw_and_range(self):
        base = "/api/zzraw/media?path="
        st, raw, h = self.req("GET", base + "sub/a.mp4")
        self.assertEqual((st, raw, h.get("accept-ranges"), h.get("content-type")), (200, self.blob, "bytes", "video/mp4"))
        self.assertEqual(h.get("cache-control"), "private, max-age=300")
        self.assertEqual(h.get("x-zz"), "1")
        st, raw, h = self.req("GET", base + "sub/a.mp4", headers={"Range": "bytes=10-19"})
        self.assertEqual((st, raw, h.get("content-range"), h.get("content-length")), (206, self.blob[10:20], "bytes 10-19/1024", "10"))
        st, raw, h = self.req("GET", base + "sub/a.mp4", headers={"Range": "bytes=1000-"})
        self.assertEqual((st, raw, h.get("content-range")), (206, self.blob[1000:], "bytes 1000-1023/1024"))
        st, raw, h = self.req("GET", base + "sub/a.mp4", headers={"Range": "bytes=-4"})
        self.assertEqual((st, raw), (206, self.blob[-4:]))
        st, raw, h = self.req("GET", base + "sub/a.mp4", headers={"Range": "bytes=5000-"})
        self.assertEqual((st, h.get("content-range")), (416, "bytes */1024"))
        st, raw, h = self.req("GET", base + "log.txt")
        self.assertEqual(st, 200)
        self.assertNotIn(SECRET.encode(), raw)                             # file chữ đi qua bộ che
        for bad in ("../T.md", "../outside.bin", "link.bin", ".an/x.bin", "sub/../../outside.bin", "/etc/hosts", "sub/a.exe", ""):
            self.assertEqual(self.req("GET", base + bad)[0], 404, bad)

    def test_safe_path_and_helpers(self):
        h = self.srv.hq
        media = os.path.join(self.root, "zz", "media")
        self.assertEqual(h.safe_path(media, "sub/a.mp4", ["mp4"]), os.path.realpath(os.path.join(media, "sub", "a.mp4")))
        for bad in ("sub/a.mp4/", "sub//a.mp4", "./sub/a.mp4", "sub/a.MP3", "link.bin"):
            self.assertIsNone(h.safe_path(media, bad, ["mp4", "bin"]), bad)
        self.assertEqual(hq.HQ.count_col(os.path.join(self.root, "zz", "T.md"), 2, "merged"), 1)   # merged (abc) → merged
        self.assertEqual(h.status_word("**Done** ✅"), "done")
        self.assertEqual(h.status_word("merged (758fc9e)"), "merged")
        self.assertEqual(h.md_sections("a\n## X\nb\n## Y\nc"), [(None, "a"), ("X", "b"), ("Y", "c")])
        t = h.md_tables(os.path.join(self.root, "zz", "T.md"))
        self.assertEqual((t[0]["title"], t[0]["header"]), (None, ["ID", "Status"]))
        self.assertIsNone(h.md_table(os.path.join(self.root, "zz", "none.md")))
        self.assertIsNone(h.ext("lạ"))

    def test_ext_action(self):
        st, d = self.post({"action": "zz", "n": 5})
        self.assertEqual((st, d["ok"], d["rc"]), (200, True, 0))
        self.assertIn("chạy zz 5", d["output"])
        st, d = self.post({"action": "zzlight"})
        self.assertEqual(st, 200)
        with open(self.calls) as f:
            self.assertEqual(f.read().splitlines()[-2:], ["zz 5", "zz nhẹ"])
        with open(os.path.join(self.root, "company", "runs", "hq-actions.log")) as f:
            log = f.read().splitlines()
        self.assertRegex(log[-2], r"^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d zz zz 5 rc=0 nặng$")
        self.assertRegex(log[-1], r" zzlight nhẹ rc=0$")
        self.assertEqual(self.post({"action": "zz", "n": "x"}), (400, {"ok": False, "error": "n sai"}))
        self.post({"action": "zzmix", "big": True}); self.post({"action": "zzmix"})
        with open(os.path.join(self.root, "company", "runs", "hq-actions.log")) as f:
            log = f.read().splitlines()
        self.assertRegex(log[-2], r" zzmix mix rc=0 nặng$")               # heavy là hàm theo thân
        self.assertRegex(log[-1], r" zzmix mix rc=0$")
        self.assertEqual(self.post({"action": "lạ"})[0], 400)
        self.assertEqual(self.post({"action": "kick"})[0], 200)          # hành động lõi vẫn chạy

    def test_ui_files(self):
        st, raw, h = self.req("GET", "/ui/core.js")
        self.assertEqual(st, 200)
        self.assertIn("javascript", h.get("content-type"))
        self.assertEqual(h.get("cache-control"), "no-store")
        self.assertIn(b"window.HQ", raw)
        self.assertIn("text/css", self.req("GET", "/ui/app.css")[2].get("content-type"))
        for bad in ("/ui/../hq.py", "/ui/%2e%2e/hq.py", "/ui/hq.py", "/ui/Core.js", "/ui/nope.js", "/ui/sub/x.js", "/ui/"):
            self.assertEqual(self.req("GET", bad)[0], 404, bad)
        st, raw, h = self.req("GET", "/")
        page = raw.decode("utf-8")
        self.assertNotIn("<!--HQ_UI-->", page)
        self.assertIn('<link rel="stylesheet" href="/ui/app.css">', page)
        self.assertLess(page.index('<script src="/ui/core.js"></script>'), page.index('<script src="/ui/home.js"></script>'))
        tags = hq.ui_tags(self.tmp)   # thư mục không có file trang → không chèn gì
        self.assertEqual(tags, "")
        d = os.path.join(self.tmp, "ui")
        os.makedirs(d)
        for n in ("zeta.js", "core.js", "trends.js", "home.js", "app.css", "x.txt", "Bad.js"):
            open(os.path.join(d, n), "w").close()
        self.assertEqual(hq.ui_tags(d).splitlines(), ['<link rel="stylesheet" href="/ui/app.css">', '<script src="/ui/core.js"></script>',
                                                      '<script src="/ui/home.js"></script>', '<script src="/ui/trends.js"></script>',
                                                      '<script src="/ui/zeta.js"></script>'])

    def test_zz_post_rate_limit(self):
        with contextlib.redirect_stderr(io.StringIO()):
            srv = hq.make_server(self.root, 0, os.path.join(self.tmp, "claude"), ext_dir=self.ext)
        srv.hq.company_sh = os.path.join(self.tmp, "company.sh")
        threading.Thread(target=srv.serve_forever, daemon=True).start()
        port = srv.server_address[1]
        try:
            for i in range(30):
                self.assertEqual(self.post({"action": "nope"}, port=port)[0], 400, i)
            st, d = self.post({"action": "kick"}, port=port)
            self.assertEqual((st, d["error"]), (429, "bấm nhanh quá — đợi một phút"))
            self.assertEqual(self.post({"action": "kick"}, port=port, token="sai" * 8)[0], 403)   # token sai bị chặn trước, không tính
            self.assertEqual(self.get("/api/state")[0], 200)                                    # GET không bị giới hạn
        finally:
            srv.shutdown()
            srv.server_close()


if __name__ == "__main__":
    unittest.main(verbosity=2)

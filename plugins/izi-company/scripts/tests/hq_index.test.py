#!/usr/bin/env python3
"""Kiểm thử hq_index.py (Chỉ mục, xu hướng, /api/backup — CONTROL-SPEC §7.1, §7.3).
Chạy: python3 -I plugins/izi-company/scripts/tests/hq_index.test.py"""
import contextlib
import http.client
import importlib.util
import io
import json
import os
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from datetime import date, timedelta

os.environ["IZI_HQ_INDEX_BG"] = "0"          # test gọi thẳng snapshot(); không mở luồng nền

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.dirname(HERE)
FX = os.path.join(HERE, "fixtures", "hq")
HQ_PY = os.path.join(SCRIPTS, "hq.py")
SECRET = "idxtest-FAKE-secret-5b2a7"

spec = importlib.util.spec_from_file_location("hq", HQ_PY)
hq = importlib.util.module_from_spec(spec)
spec.loader.exec_module(hq)


def w(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


class IndexTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = T = tempfile.mkdtemp(prefix="hqidx-")
        cls.root = root = os.path.join(T, "ws")
        shutil.copytree(os.path.join(FX, "workspace"), root)
        os.environ["HOME"] = os.path.join(T, "home")
        sec = os.path.join(T, "secrets.env")
        w(sec, "GITHUB_TOKEN=%s\n" % SECRET)
        cfg = os.path.join(root, "company", "CONFIG.md")
        with open(cfg, encoding="utf-8") as f:
            s = f.read().replace("__SECRETS__", sec)
        w(cfg, s + "GITHUB_OWNER: me\nBACKUP: bật   (bật | tắt)\nBACKUP_REPO: me/izi-ws-data\n")
        today = date.today()
        y, wk = today.isocalendar()[:2]
        cls.today = today.isoformat()
        cls.week = "%d-W%02d" % (y, wk)
        # thẻ ý tưởng: 2 thẻ vòng tuần này ở lab-ads, 1 handed-off
        w(os.path.join(root, "lab-ads", "scout", "IDEAS.md"),
          "| ID | Tên | Track | Ngách | Điểm | Verdict | Trạng thái | Vòng |\n|---|---|---|---|---|---|---|---|\n"
          "| IDEA-001 | A | ads | n | 40 | KILL | killed | 2026-W01 |\n"
          "| IDEA-002 | B | ads | n | 70 | KEEP | validated | %sb |\n"
          "| IDEA-003 | C | ads | n | 80 | KEEP | handed-off | %sc (rescore) |\n" % (cls.week, cls.week))
        demo = os.path.join(root, "apps", "demo")
        w(os.path.join(demo, "qa", "BUGS.md"),
          "# BUGS\n\n| ID | Pri | Type | Comp | Status | Title | Assignee |\n|---|---|---|---|---|---|---|\n"
          "| BUG-001 | P1 | bug | web | in_progress | a | dev |\n| BUG-002 | urgent | bug | m | open | b | - |\n"
          "| BUG-003 | P2 | ux | web | **Reopened** | c | - |\n| BUG-004 | medium | bug | web | done | d | dev |\n"
          "| BUG-005 | low | bug | web | wontfix | e | dev |\n| BUG-006 | high | bug | web | done (abc) | f | dev |\n")
        w(os.path.join(demo, "qa", "FEATURES.md"),
          "# FEATURES\nghi chú\n\n| ID | Pri | Wave | Comp | Status | Title |\n|---|---|---|---|---|---|\n"
          "| FEAT-000 | must | B0 | all | merged (758fc9e) | n |\n| FEAT-001 | must | B1 | m | merged | n |\n| FEAT-002 | must | B1 | m | todo | n |\n")
        w(os.path.join(demo, "mkt", "POSTS.md"),
          "# POSTS\n\n| ID | Kênh | Định dạng | Chủ đề | Giai đoạn | Tuần | Status | Đăng lúc |\n|---|---|---|---|---|---|---|---|\n"
          "| P-001 | fb | bài | a | pre | 1 | posted | x |\n| V-002 | tiktok | video | b | pre | 1 | posted | x |\n"
          "| A-001 | fb | ảnh | c | pre | 1 | approved | |\n")
        w(os.path.join(demo, "mkt", "METRICS.md"),
          "# METRICS\n\n| Tuần | Kênh | Định dạng | Số bài | View | Follow mới | Click store |\n|---|---|---|---|---|---|---|\n"
          "| W1 | fb | bài | 2 | 100 | 1 | 0 |\n| W2 | fb | bài | 3 | 1.200 | 4 | 2 |\n| W2 | tiktok | video | 1 | 1,5k | 6 | 3 |\n")
        w(os.path.join(root, "company", "DECISIONS.md"),
          "# DECISIONS\n\n| Ngày | Ai | App | Quyết định | Lý do | Mã |\n|---|---|---|---|---|---|\n"
          "| %s | anh | demo | x | y | |\n- dòng lạ chen giữa bảng\n| %s | anh (Trụ sở) | demo | x | y | |\n| %s | điều phối | - | x | y | D-1 |\n"
          "| %s | CEO | - | x | y | D-2 |\n| 2020-01-01 | anh | - | cũ | y | |\n" % ((cls.today,) * 4))
        J = os.path.join(root, "company", ".jobs")
        os.makedirs(J, exist_ok=True)
        now = int(time.time())
        for name, code, age in (("demo.qa", "1", 600), ("demo.build", "0", 600), ("lab.scout", "2", 3 * 86400)):
            w(os.path.join(J, name + ".job"), "pid=999999\nstart=%d\ndir=%s\n" % (now - age - 60, root))
            w(os.path.join(J, name + ".exit"), code + "\n")
            os.utime(os.path.join(J, name + ".exit"), (now - age, now - age))
        w(os.path.join(J, "hq.token"), "abcdefabcdefabcdefabcdefabcdef12\n")
        cls.calls = os.path.join(T, "calls.txt")
        fake = os.path.join(T, "company.sh")
        w(fake, '#!/bin/bash\necho "$*" >> "%s"\necho "chạy $*"\n' % cls.calls)
        cls.srv = hq.make_server(root, 0, os.path.join(T, "claude"), ext_dir=SCRIPTS)
        cls.srv.hq.company_sh = fake
        cls.H = cls.srv.hq
        cls.idx = cls.H.ext("index")
        cls.port = cls.srv.server_address[1]
        threading.Thread(target=cls.srv.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.srv.shutdown()
        cls.srv.server_close()
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def req(self, method, path, body=None):
        c = http.client.HTTPConnection("127.0.0.1", self.port, timeout=10)
        h = {"Host": "127.0.0.1:%d" % self.port}
        if body is not None:
            h.update({"Content-Type": "application/json", "X-HQ-Token": self.H.token})
        c.request(method, path, body=json.dumps(body).encode() if body is not None else None, headers=h)
        r = c.getresponse()
        raw = r.read().decode("utf-8")
        c.close()
        return r.status, json.loads(raw) if raw.startswith("{") else raw, raw

    def db(self):
        return os.path.join(self.root, "company", ".jobs", "hq-index.sqlite")

    def rows(self, day=None):
        con = sqlite3.connect(self.db())
        try:
            return {(m, s): v for m, s, v in con.execute("SELECT metric, scope, value FROM snap WHERE day = ?", (day or self.today,))}
        finally:
            con.close()

    # ---------------------------------------------------------------- chụp
    def test_a_snapshot_writes_today(self):
        self.assertIsNotNone(self.idx, "hq_index phải nạp được")
        n = self.idx.snapshot(self.H)
        self.assertGreater(n, 10)
        r = self.rows()
        self.assertEqual(r[("bugs.open.urgent", "demo")], 1)
        self.assertEqual(r[("bugs.open.high", "demo")], 1)       # P1
        self.assertEqual(r[("bugs.open.medium", "demo")], 1)     # P2 **Reopened**
        self.assertEqual(r[("bugs.open.low", "demo")], 0)        # wontfix không mở
        self.assertEqual(r[("bugs.done", "demo")], 2)            # done + done (abc)
        self.assertEqual(r[("features.merged", "demo")], 2)
        self.assertEqual(r[("features.total", "demo")], 3)
        self.assertEqual(r[("ideas.new", "lab-ads")], 2)
        self.assertEqual(r[("ideas.handed_off", "lab-ads")], 1)
        self.assertEqual(r[("ideas.killed", "lab-ads")], 1)
        self.assertIn(("ideas.new", "lab"), r)
        self.assertEqual(r[("posts.posted", "demo")], 2)
        self.assertEqual(r[("posts.approved", "demo")], 1)
        self.assertEqual(r[("mkt.views", "demo")], 2700)          # tuần mới nhất W2: 1.200 + 1,5k
        self.assertEqual(r[("mkt.follows", "demo")], 10)
        self.assertEqual(r[("mkt.clicks", "demo")], 5)
        self.assertEqual(r[("jobs.failed24h", "all")], 1)         # demo.qa (lab.scout quá 24h, demo.build mã 0)
        self.assertEqual(r[("jobs.running", "all")], 0)
        self.assertEqual(r[("decisions.anh", "all")], 2)
        self.assertEqual(r[("decisions.ceo", "all")], 2)
        self.assertIn(("inbox.open", "all"), r)
        self.assertIn(("tokens.out", "all"), r)
        con = sqlite3.connect(self.db())
        self.assertTrue(con.execute("SELECT v FROM meta WHERE k = 'last_snap'").fetchone()[0].isdigit())
        con.close()

    def test_b_snapshot_overwrites_same_day(self):
        self.idx.snapshot(self.H)
        before = len(self.rows())
        p = os.path.join(self.root, "apps", "demo", "qa", "BUGS.md")
        with open(p, encoding="utf-8") as f:
            s = f.read()
        w(p, s + "| BUG-007 | urgent | bug | web | open | g | - |\n")
        st = os.stat(p)
        os.utime(p, (st.st_atime, st.st_mtime + 2))
        self.idx.snapshot(self.H)
        r = self.rows()
        self.assertEqual(r[("bugs.open.urgent", "demo")], 2)
        self.assertEqual(len(r), before)
        con = sqlite3.connect(self.db())
        self.assertEqual(con.execute("SELECT COUNT(*) FROM snap WHERE day = ? AND metric = 'bugs.open.urgent'", (self.today,)).fetchone()[0], 1)
        con.close()
        w(p, s)

    # ---------------------------------------------------------------- xu hướng
    def test_c_trends_prefix_scope_days(self):
        self.idx.snapshot(self.H)
        con = sqlite3.connect(self.db())
        with con:
            for i in range(1, 40):
                d = (date.today() - timedelta(days=i)).isoformat()
                con.execute("INSERT OR REPLACE INTO snap VALUES (?, 'bugs.open.high', 'demo', ?)", (d, i % 5))
                con.execute("INSERT OR REPLACE INTO snap VALUES (?, 'bugs.open.high', 'other', 1)", (d,))
        con.close()
        st, d, _ = self.req("GET", "/api/trends?metric=bugs.open&days=90")
        self.assertEqual(st, 200)
        metrics = {(s["metric"], s["scope"]) for s in d["series"]}
        self.assertIn(("bugs.open.high", "demo"), metrics)
        self.assertIn(("bugs.open.urgent", "demo"), metrics)
        self.assertTrue(all(m.startswith("bugs.open") for m, _ in metrics))
        self.assertNotIn(("bugs.done", "demo"), metrics)
        high = next(s for s in d["series"] if s["metric"] == "bugs.open.high" and s["scope"] == "demo")
        self.assertEqual(len(high["points"]), 40)
        self.assertEqual(high["points"][-1][0], self.today)
        days = [p[0] for p in high["points"]]
        self.assertEqual(days, sorted(days))
        st, d, _ = self.req("GET", "/api/trends?metric=bugs.open.high&scope=demo&days=30")
        self.assertEqual([(s["metric"], s["scope"]) for s in d["series"]], [("bugs.open.high", "demo")])
        self.assertEqual(len(d["series"][0]["points"]), 30)
        st, d, _ = self.req("GET", "/api/trends?metric=khong.co")
        self.assertEqual((st, d["series"]), (200, []))
        for bad in ("/api/trends?metric=BUGS", "/api/trends?metric=a;drop", "/api/trends?days=0", "/api/trends?days=x",
                    "/api/trends?scope=../x"):
            self.assertEqual(self.req("GET", bad)[0], 400, bad)

    def test_d_state_summary(self):
        self.idx.snapshot(self.H)
        self.H.invalidate()
        st, s, _ = self.req("GET", "/api/state")
        self.assertEqual(st, 200)
        self.assertGreaterEqual(s["summary"]["index"]["snapshots"], 1)
        self.assertEqual(s["ext_errors"], [])

    # ---------------------------------------------------------------- sao lưu
    def test_e_backup_api_and_action(self):
        J = os.path.join(self.root, "company", ".jobs")
        w(os.path.join(J, ".backup-last"), "ts=1796000000\nrc=0\nfiles=12\ncommit=abc1234\npushed=yes\n")
        st, d, raw = self.req("GET", "/api/backup")
        self.assertEqual(st, 200)
        self.assertEqual((d["enabled"], d["repo"], d["url"]), (True, "me/izi-ws-data", "https://github.com/me/izi-ws-data"))
        self.assertEqual(d["last"], {"ts": 1796000000, "rc": 0, "files": 12, "commit": "abc1234", "pushed": True})
        self.assertEqual(d["default_repo"], "me/izi-ws-data")
        self.assertFalse(d["busy"])
        self.assertNotIn(SECRET, raw)
        st, d, _ = self.req("POST", "/api/action", {"action": "backup", "op": "run"})
        self.assertEqual((st, d["ok"]), (200, True))
        st, d, _ = self.req("POST", "/api/action", {"action": "backup", "op": "init", "repo": "me/x-data"})
        self.assertEqual(st, 200)
        for bad in ({"action": "backup", "op": "init", "repo": "me/x; rm -rf /"}, {"action": "backup", "op": "push"},
                    {"action": "backup", "op": "init", "repo": "khong-co-gach"}):
            self.assertEqual(self.req("POST", "/api/action", bad)[0], 400, bad)
        with open(self.calls) as f:
            calls = f.read().splitlines()
        self.assertEqual(calls[-2:], ["backup run --bg", "backup init me/x-data --bg"])
        with open(os.path.join(self.root, "company", "runs", "hq-actions.log"), encoding="utf-8") as f:
            self.assertIn(" nặng", f.read())

    # ---------------------------------------------------------------- DB hỏng, chỉ đọc
    def test_f_broken_db_server_keeps_running(self):
        p = self.db()
        with open(p, "wb") as f:
            f.write(b"day la rac khong phai sqlite " * 200)
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            self.assertIsNone(self.idx.snapshot(self.H))
            st, d, _ = self.req("GET", "/api/trends?metric=bugs")
            self.assertEqual((st, d["series"]), (200, []))
            self.H.invalidate()
            st, s, _ = self.req("GET", "/api/state")
            self.assertEqual(st, 200)
            st, d, _ = self.req("GET", "/api/backup")
            self.assertEqual(st, 200)
            self.assertIsNone(self.idx.snapshot(self.H))
        self.assertEqual(err.getvalue().count("hq_index: bỏ qua chỉ mục"), 1, err.getvalue())   # ghi stderr một lần
        os.remove(p)
        self.assertGreater(self.idx.snapshot(self.H), 0)                                          # xoá file → làm lại được

    def test_g_no_thread_when_readonly_or_disabled(self):
        ro = hq.HQ(self.root, port=1, claude_dir=os.path.join(self.tmp, "claude"), readonly=True, ext_dir=SCRIPTS)
        idx = ro.ext("index")
        self.assertFalse(idx.bg_enabled(ro))
        self.assertFalse(idx.ensure_thread(ro))
        self.assertFalse(idx.ensure_thread(self.H))           # IZI_HQ_INDEX_BG=0
        os.environ["IZI_HQ_INDEX_BG"] = "1"
        try:
            self.assertTrue(idx.bg_enabled(self.H))
        finally:
            os.environ["IZI_HQ_INDEX_BG"] = "0"
        self.assertFalse(any(t.name == "hq-index" for t in threading.enumerate()))

    def test_h_dump_state_creates_nothing(self):
        bare = os.path.join(self.tmp, "bare")
        os.makedirs(os.path.join(bare, "company"))
        w(os.path.join(bare, "company", "CONFIG.md"), "TÊN: Trống\n")
        env = dict(os.environ, IZI_HQ_INDEX_BG="1")
        r = subprocess.run([sys.executable, "-I", HQ_PY, "--root", bare, "--dump-state"], env=env,
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=60)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("index", json.loads(r.stdout.decode("utf-8"))["summary"])
        self.assertEqual(os.listdir(os.path.join(bare, "company")), ["CONFIG.md"])


if __name__ == "__main__":
    unittest.main(verbosity=1)

#!/usr/bin/env python3
"""Test mảng Nhân sự của Trụ sở (hq_staff.py — docs/hq/CONTROL-SPEC.md §8)."""
import http.client
import importlib.util
import json
import os
import shutil
import tempfile
import threading
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.dirname(HERE)
FX = os.path.join(HERE, "fixtures", "hq")

spec = importlib.util.spec_from_file_location("hq", os.path.join(SCRIPTS, "hq.py"))
hq = importlib.util.module_from_spec(spec)
spec.loader.exec_module(hq)


class StaffTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp(prefix="hqstaff-")
        root = cls.root = os.path.join(cls.tmp, "ws")
        shutil.copytree(os.path.join(FX, "workspace"), root)
        cfg = os.path.join(root, "company", "CONFIG.md")
        with open(cfg) as f:
            s = f.read()
        with open(cfg, "w") as f:
            f.write(s.replace("__SECRETS__", os.path.join(cls.tmp, "none.env")))
        os.environ["HOME"] = os.path.join(cls.tmp, "home")
        J = os.path.join(root, "company", ".jobs")
        os.makedirs(J, exist_ok=True)
        with open(os.path.join(J, "demo.content-editor.job"), "w") as f:
            f.write("pid=%d\nstart=%d\ndir=%s\nlog=x.log\nprompt=/izi-staff:content-editor\n" % (os.getpid(), int(time.time()) - 60, os.path.join(root, "apps", "demo")))
        # REQ kết thúc cũ (lõi chỉ trả 5 cái gần nhất) + file nháp ngoài trial
        with open(os.path.join(root, "company", "hr", "REQ-009.md"), "w") as f:
            f.write("# REQ-009 Dịch Nhật — 2026-11-01\nTrạng thái: không tuyển (anh chọn c)\nNguồn: H-009\n")
        with open(os.path.join(root, "company", "hr", "REQ-001", "agent.md"), "w") as f:
            f.write("---\nname: x\n---\n")
        cls.srv = hq.make_server(root, 0, os.path.join(cls.tmp, "claude"), ext_dir=SCRIPTS)
        cls.port = cls.srv.server_address[1]
        threading.Thread(target=cls.srv.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.srv.shutdown()
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def get(self, path):
        c = http.client.HTTPConnection("127.0.0.1", self.port, timeout=10)
        c.request("GET", path, headers={"Host": "127.0.0.1:%d" % self.port})
        r = c.getresponse()
        body = r.read().decode("utf-8")
        return r.status, (json.loads(body) if body.startswith("{") else body)

    def test_tab_and_summary(self):
        st, d = self.get("/api/state")
        self.assertEqual(st, 200)
        self.assertNotIn("hq_staff", json.dumps(d.get("ext_errors")))
        self.assertIn("staff", [t["id"] for t in d["tabs"]])
        s = d["summary"]["staff"]
        self.assertEqual(s["trial"], 1)
        self.assertEqual(s["members"], 2)
        self.assertEqual(s["pending_g7"], sum(1 for i in d["inbox"] if i["kind"] == "G7"))
        self.assertIsInstance(s["hiring"], int)

    def test_api_staff(self):
        st, d = self.get("/api/staff")
        self.assertEqual(st, 200)
        ids = [m["id"] for m in d["members"]]
        self.assertEqual(ids, ["NV-001", "NV-002"])
        nv1 = d["members"][0]
        self.assertEqual(nv1["role"], "content-editor")
        self.assertEqual([j["name"] for j in nv1["jobs_list"]], ["demo.content-editor"])
        self.assertEqual(nv1["jobs_list"][0]["status"], "RUNNING")
        reqs = {r["id"]: r for r in d["reqs"]}
        self.assertIn("REQ-009", reqs)                    # REQ cũ vẫn có
        self.assertTrue(reqs["REQ-009"]["status"].startswith("không tuyển"))
        self.assertEqual([r["id"] for r in d["reqs"]][0], "REQ-009")   # mới nhất (số lớn) trước
        files = {f["name"]: f for f in reqs["REQ-001"]["files"]}
        self.assertIn("agent.md", files)
        self.assertFalse(files["agent.md"]["trial"])
        self.assertTrue(files["trial/sample.json"]["trial"])
        self.assertNotIn("trial/run.sh", files)           # đuôi không mở được qua /api/file
        self.assertTrue(all(f["path"].startswith("company/hr/REQ-001/") for f in files.values()))
        # file liệt kê mở được qua /api/file?path=
        st, x = self.get("/api/file?path=" + files["trial/sample.json"]["path"])
        self.assertEqual(st, 200)
        self.assertIsInstance(d["g7"], list)

    def test_ui_served(self):
        st, page = self.get("/")
        self.assertEqual(st, 200)
        self.assertIn('/ui/staff.js', page)
        st, js = self.get("/ui/staff.js")
        self.assertEqual(st, 200)
        self.assertIn("HQ.tab(", js)


if __name__ == "__main__":
    unittest.main()

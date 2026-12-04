#!/usr/bin/env python3
"""Kiểm mảng Dev của Trụ sở (hq_dev.py, docs/hq/CONTROL-SPEC.md §4.1–§4.2) bằng workspace giả + company.sh giả.
Chạy: python3 -I plugins/izi-company/scripts/tests/hq_dev.test.py"""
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
SECRET = "devtest-FAKE-secret-41b7"

spec = importlib.util.spec_from_file_location("hq", os.path.join(SCRIPTS, "hq.py"))
hq = importlib.util.module_from_spec(spec)
spec.loader.exec_module(hq)


def w(path, text, mode="w"):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, mode, **({} if "b" in mode else {"encoding": "utf-8"})) as f:
        f.write(text)


class DevTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = T = tempfile.mkdtemp(prefix="hqdev-")
        cls.root = root = os.path.join(T, "ws")
        shutil.copytree(os.path.join(FX, "workspace"), root)
        sec = os.path.join(T, "secrets.env")
        w(sec, "ASC_KEY=%s\n" % SECRET)
        cfg = os.path.join(root, "company", "CONFIG.md")
        with open(cfg, encoding="utf-8") as f:
            s = f.read()
        w(cfg, s.replace("__SECRETS__", sec))
        # app thứ hai kiểu geomsu-jlpt: P1..P4, `merged (hash)`, cột thừa, STORE.md văn bản tự do, CLAUDE.md có ENV_MODE
        w(os.path.join(root, "company", "PORTFOLIO.md"),
          "| geo | IDEA-039 | store-wait | launch | apps/geo | - | chờ duyệt | 2026-12-05 |\n"
          "| noqa | IDEA-040 | idea | - | apps/noqa | - | - | 2026-12-05 |\n", "a")
        os.makedirs(os.path.join(root, "apps", "noqa"))
        g = os.path.join(root, "apps", "geo")
        w(os.path.join(g, "CLAUDE.md"), "# Geo App (IDEA-039) — phiên do izi-company mở\n\n## Trả lời sẵn\n- ENV_MODE: local · DEPLOY_PERMISSION: yes · MỨC FIX: mặc định\n")
        w(os.path.join(g, "qa", "STATE.md"), "GIAI ĐOẠN: TEST\nĐợt: 4\nSTATUS: DONE\nENV_MODE: server-live\nMỨC FIX: urgent, high\n\n## Nhật ký\n- 00:10 xong đợt 4\n")
        w(os.path.join(g, "qa", "FEATURES.md"),
          "# FEATURES\nNguồn: SPEC.\n\n| ID | Pri | Wave | Comp | Status | Title | Depends | Assignee | File chính |\n|---|---|---|---|---|---|---|---|---|\n"
          "| FEAT-000 | must | B0 | all | merged (758fc9e) | Nền | - | - | prisma/** |\n"
          "| FEAT-001 | must | B1 | backend | **Merged** | Kho | FEAT-000 | dev#1 | x |\n"
          "| FEAT-002 | must | B1 | web | in_review | Báo lỗi | FEAT-000 | dev#2 | y |\n"
          "| FEAT-003 | optional | B1 | web | dropped | Bỏ | - | - | z |\n")
        w(os.path.join(g, "qa", "BUGS.md"),
          "# BUGS — bảng tổng\n\n| ID | Pri | Type | Comp | Status | Title | Assignee |\n|---|---|---|---|---|---|---|\n"
          "| BUG-001 | P0 | security | backend | open | a | dev |\n"
          "| BUG-002 | P1 | ui | mobile | in_progress | b | dev | deployed: T1 |\n"
          "| BUG-003 | P2 | ui | mobile | reopened | c | - |\n"
          "| BUG-004 | P3 | ui | web | open | d | - |\n"
          "| BUG-005 | P4 | ui | web | in_review | e | - |\n"
          "| BUG-006 | P4 | ui | web | done | f | dev |\n"
          "| BUG-007 | High | ui | web | wontfix | g | - |\n"
          "| BUG-008 | P1 | ui | web | cannot_reproduce | h | - |\n"
          "| BUG-009 | P1 | ui | web | duplicate | i | - |\n"
          "| BUG-010 | P1 | ui | web | closed | j | - |\n")
        w(os.path.join(g, "qa", "STORE.md"),
          "# STORE\nCập nhật 2026-12-04\n\n- Nền tảng: chỉ iOS (KR). Android không làm.\n- khoá %s\n- lần 1: REJECTED vì thiếu demo\n- lần 2: READY_FOR_SALE\n" % SECRET)
        w(os.path.join(g, "qa", "bugs", "BUG-002-bong.md"), "# BUG-002\nkhoá lộ: %s\n" % SECRET)
        w(os.path.join(g, "handoff", "OPS.md"),
          "# OPS\n\n| Mã việc | Việc | Trạng thái | Kết quả | Ghi chú |\n|---|---|---|---|---|\n"
          "| asc.app | app record | xong | 1 | |\n| asc.subs | gói | chưa xong | | MISSING_METADATA |\n| play.app | Play | bỏ | | chỉ iOS |\n")
        w(os.path.join(g, "handoff", "INFRA.md"), "# INFRA\n\n## Thiếu\n- vướng TAY (không chặn): token thiếu quyền Pages\n")
        # video giả cho Range
        cls.blob = bytes(range(256)) * 40
        w(os.path.join(root, "apps", "demo", "qa", "evidence", "BUG-001", "rec.mp4"), cls.blob, "wb")
        w(os.path.join(root, "apps", "demo", "qa", "evidence", ".an", "x.png"), b"x", "wb")
        # việc: geo.qa đang chạy (pid của test), geo.store đã thoát
        J = os.path.join(root, "company", ".jobs")
        os.makedirs(J)
        now = int(time.time())
        w(os.path.join(J, "geo.qa.job"), "pid=%d\nstart=%d\ndir=%s\nprompt=/izi-team:team no-release\n" % (os.getpid(), now - 60, g))
        w(os.path.join(J, "geo.store.job"), "pid=999999\nstart=%d\ndir=%s\nprompt=x\n" % (now - 900, g))
        w(os.path.join(J, "geo.store.exit"), "0\n")
        w(os.path.join(J, "geolab.scout.job"), "pid=999999\nstart=%d\ndir=%s\nprompt=x\n" % (now - 900, g))
        cls.token = "0123456789abcdef0123456789abcdef"
        w(os.path.join(J, "hq.token"), cls.token + "\n")
        # company.sh giả: ghi đối số
        cls.calls = os.path.join(T, "calls.jsonl")
        fake = os.path.join(T, "company.sh")
        w(fake, "#!/bin/bash\npython3 -c 'import json,sys; open(sys.argv[1],\"a\").write(json.dumps(sys.argv[2:],ensure_ascii=False)+\"\\n\")' \"%s\" \"$@\"\necho \"ĐÃ MỞ: giả $1 $2 $3\"\n" % cls.calls)
        cls.srv = hq.make_server(root, 0, os.path.join(T, "claude"), ext_dir=SCRIPTS)
        cls.srv.hq.company_sh = fake
        cls.port = cls.srv.server_address[1]
        threading.Thread(target=cls.srv.serve_forever, daemon=True).start()
        cls.bodies = []

    @classmethod
    def tearDownClass(cls):
        cls.srv.shutdown()
        cls.srv.server_close()
        shutil.rmtree(cls.tmp, ignore_errors=True)

    # ----- HTTP
    def req(self, method, path, body=None, headers=None):
        c = http.client.HTTPConnection("127.0.0.1", self.port, timeout=10)
        h = {"Host": "127.0.0.1:%d" % self.port}
        h.update(headers or {})
        c.request(method, path, body=json.dumps(body, ensure_ascii=False).encode("utf-8") if body is not None else None, headers=h)
        r = c.getresponse()
        raw = r.read()
        hdrs = dict((k.lower(), v) for k, v in r.getheaders())
        c.close()
        self.bodies.append(raw)
        return r.status, raw, hdrs

    def get(self, path):
        st, raw, h = self.req("GET", path)
        return st, json.loads(raw.decode("utf-8")), h

    def post(self, body):
        st, raw, _ = self.req("POST", "/api/action", body, {"Content-Type": "application/json", "X-HQ-Token": self.token})
        return st, json.loads(raw.decode("utf-8"))

    def apps(self):
        st, d, _ = self.get("/api/dev")
        self.assertEqual(st, 200)
        return {a["slug"]: a for a in d["apps"]}

    def calls_log(self):
        try:
            with open(self.calls, encoding="utf-8") as f:
                return [json.loads(x) for x in f if x.strip()]
        except FileNotFoundError:
            return []

    # ----- /api/dev
    def test_apps_with_qa_only(self):
        st, d, _ = self.get("/api/dev")
        self.assertEqual([a["slug"] for a in d["apps"]], ["demo", "need", "geo"])   # theo PORTFOLIO; noqa không có qa/
        geo = self.apps()["geo"]
        self.assertEqual((geo["name"], geo["stage"], geo["dir"], geo["next"]), ("Geo App", "store-wait", "apps/geo", "chờ duyệt"))
        self.assertEqual((geo["mức_fix"], geo["env_mode"]), ("urgent, high", "server-live"))   # STATE trước CLAUDE.md
        demo = self.apps()["demo"]
        self.assertEqual((demo["name"], demo["mức_fix"], demo["env_mode"], demo["state"]["status"]), ("demo", "mặc định", None, "RUNNING"))

    def test_features_merged_hash(self):
        f = self.apps()["geo"]["features"]
        rows = {r["id"]: r for r in f["rows"]}
        self.assertEqual((rows["FEAT-000"]["status"], rows["FEAT-000"]["status_raw"]), ("merged", "merged (758fc9e)"))
        self.assertEqual(rows["FEAT-001"]["status"], "merged")
        self.assertEqual((rows["FEAT-001"]["assignee"], rows["FEAT-001"]["depends"], rows["FEAT-000"]["assignee"]), ("dev#1", "FEAT-000", None))
        self.assertEqual(f["by_status"], {"merged": 2, "in_review": 1, "dropped": 1})
        self.assertEqual(f["by_wave"], {"B0": {"merged": 1, "total": 1}, "B1": {"merged": 1, "total": 2}})   # dropped không tính

    def test_bug_pri_and_open(self):
        b = self.apps()["geo"]["bugs"]
        rows = {r["id"]: r for r in b["rows"]}
        self.assertEqual([rows["BUG-%03d" % i]["pri"] for i in range(1, 8)], ["urgent", "high", "medium", "low", "low", "low", "high"])
        self.assertEqual(b["open"], {"urgent": 1, "high": 1, "medium": 1, "low": 2})
        for i in (6, 7, 8, 9, 10):
            self.assertFalse(rows["BUG-%03d" % i]["open"], i)
        self.assertEqual(b["by_status"]["done"], 1)
        self.assertEqual(self.apps()["demo"]["bugs"]["open"], {"urgent": 1, "high": 1, "medium": 1, "low": 0})

    def test_blockers(self):
        bl = self.apps()["demo"]["blockers"]
        self.assertEqual([(x["id"], x["open"]) for x in bl],
                         [("BLK-01", True), ("BLK-02", False), ("BLK-03", False), ("BLK-04", True), ("BLK-05", False)])
        self.assertIn("Thiếu APNs key", bl[0]["text"])

    def test_store_status_guess(self):
        s = self.apps()["demo"]["store"]
        self.assertEqual((s["status_guess"], s["updated"], s["platforms"]), ("WAITING_FOR_REVIEW", "2026-12-05", "iOS + Android"))
        self.assertEqual(s["lines"][0], "## Cập nhật 2026-12-04 (release)")
        self.assertIn("## Trạng thái store", s["lines"])
        self.assertNotIn("- Bundle id: io.izisoft.demo · Play package io.izisoft.demo", s["lines"])
        g = self.apps()["geo"]["store"]
        self.assertEqual(g["status_guess"], "READY_FOR_SALE")      # từ khoá xuất hiện cuối cùng
        self.assertEqual(g["platforms"], "chỉ iOS (KR). Android không làm.")
        self.assertTrue(any("khoá •••" in x for x in g["lines"]))
        self.assertIsNone(self.apps()["need"]["store"])

    def test_release_handoff_jobs(self):
        a = self.apps()
        self.assertEqual(a["demo"]["release_notes"]["path"], "apps/demo/qa/release/RELEASE_NOTES.md")
        self.assertIn("version 1.0 (build 3)", a["demo"]["release_notes"]["head"])
        self.assertIsNone(a["demo"]["final_report"])
        ops = {h["name"]: h["open"] for h in a["need"]["handoff"]}
        self.assertEqual([x.split()[0] for x in ops["OPS.md"]], ["play.sa", "pfm.key", "play.content"])
        self.assertIn("vướng TAY: xác minh số điện thoại", ops["OPS.md"][0])
        self.assertEqual(ops["INFRA.md"], ["Cần CEO quyết: app cần backend lưu ảnh nhưng server chỉ còn 2 GB đĩa"])
        g = {h["name"]: h["open"] for h in a["geo"]["handoff"]}
        self.assertEqual(g, {"OPS.md": ["asc.subs chưa xong: MISSING_METADATA"], "INFRA.md": ["vướng TAY (không chặn): token thiếu quyền Pages"]})
        self.assertEqual([(j["name"], j["status"]) for j in a["geo"]["jobs"]], [("geo.qa", "RUNNING"), ("geo.store", "EXITED")])
        self.assertEqual(a["geo"]["jobs"][1]["exit"], 0)

    # ----- chi tiết
    def test_bug_detail_images(self):
        st, d, _ = self.get("/api/dev/demo/bug/BUG-001")
        self.assertEqual(st, 200)
        self.assertEqual(d["path"], "apps/demo/qa/bugs/BUG-001-dang-nhap-bam-2-lan.md")
        self.assertIn("Bấm Đăng nhập 2 lần", d["md"])
        self.assertEqual(d["images"], [
            {"name": "evidence/BUG-001/01-form.png", "url": "/api/dev/demo/media?path=evidence/BUG-001/01-form.png"},
            {"name": "evidence/BUG-001/02-sau-khi-bam.png", "url": "/api/dev/demo/media?path=evidence/BUG-001/02-sau-khi-bam.png"}])
        st, raw, h = self.req("GET", d["images"][0]["url"])
        self.assertEqual((st, h["content-type"]), (200, "image/png"))
        self.assertTrue(raw.startswith(b"\x89PNG"))
        st, d, _ = self.get("/api/dev/demo/bug/BUG-002")       # tên file không có đuôi mô tả
        self.assertEqual((st, d["images"]), (200, []))
        st, d, _ = self.get("/api/dev/geo/bug/BUG-002")
        self.assertIn("khoá lộ: •••", d["md"])

    def test_detail_404(self):
        for p in ("/api/dev/demo/bug/BUG-999", "/api/dev/demo/bug/BUG-1x", "/api/dev/nope/bug/BUG-001", "/api/dev/demo/bug/../STATE",
                  "/api/dev/demo/feat/FEAT-777", "/api/dev/demo/file?name=CONFIG", "/api/dev/demo/file?name=FINAL_REPORT",
                  "/api/dev/noqa/feat/FEAT-001", "/api/dev/demo", "/api/dev/demo/x/BUG-001", "/api/dev/Demo/bug/BUG-001"):
            self.assertEqual(self.req("GET", p)[0], 404, p)

    def test_feat_and_file(self):
        st, d, _ = self.get("/api/dev/demo/feat/FEAT-001")
        self.assertEqual((st, d["id"], d["path"]), (200, "FEAT-001", "apps/demo/qa/features/FEAT-001-dat-don.md"))
        self.assertIn("AC-01", d["md"])
        st, d, _ = self.get("/api/dev/demo/file?name=STORE")
        self.assertEqual((st, d["name"], d["path"]), (200, "STORE", "apps/demo/qa/STORE.md"))
        st, d, _ = self.get("/api/dev/need/file?name=OPS")
        self.assertEqual(d["path"], "apps/need/handoff/OPS.md")
        st, d, _ = self.get("/api/dev/geo/file?name=STORE")
        self.assertNotIn(SECRET, d["md"])

    def test_media_range_and_escape(self):
        url = "/api/dev/demo/media?path=evidence/BUG-001/rec.mp4"
        st, raw, h = self.req("GET", url, headers={"Range": "bytes=100-199"})
        self.assertEqual((st, h["content-range"], h["accept-ranges"]), (206, "bytes 100-199/%d" % len(self.blob), "bytes"))
        self.assertEqual(raw, self.blob[100:200])
        st, raw, h = self.req("GET", url)
        self.assertEqual((st, len(raw), h["content-type"]), (200, len(self.blob), "video/mp4"))
        for bad in ("../STATE.md", "../../../company/CONFIG.md", "evidence/../../CLAUDE.md", "evidence/.an/x.png", "/etc/hosts",
                    "BUGS.md", "evidence/BUG-001/nope.png", "evidence%2F..%2F..%2Fx.png", ""):
            self.assertEqual(self.req("GET", "/api/dev/demo/media?path=" + bad)[0], 404, bad)
        self.assertEqual(self.req("GET", "/api/dev/nope/media?path=evidence/BUG-001/01-form.png")[0], 404)
        self.assertEqual(self.req("GET", "/api/dev/noqa/media?path=x.png")[0], 404)

    # ----- /api/state
    def test_summary_and_tab(self):
        st, s, _ = self.get("/api/state")
        self.assertIn({"id": "dev", "title": "Dev", "order": 20}, s["tabs"])
        self.assertEqual(s["ext_errors"], [])
        d = s["summary"]["dev"]
        self.assertEqual((d["bugs_open"], d["bugs_hot"]), (3 + 5, 2 + 2))
        self.assertEqual(d["apps"], [
            {"slug": "demo", "stage": "build", "features": "1/4", "bugs_open": 3, "bugs_hot": 2},
            {"slug": "need", "stage": "release", "features": None, "bugs_open": 0, "bugs_hot": 0},
            {"slug": "geo", "stage": "store-wait", "features": "2/3", "bugs_open": 5, "bugs_hot": 2}])

    # ----- hành động
    def test_actions(self):
        n0 = len(self.calls_log())
        st, d = self.post({"action": "team", "slug": "demo", "op": "test", "level": "quick", "note": "sửa\x07 màn chủ\ntrước"})
        self.assertEqual((st, d["ok"], d["rc"]), (200, True, 0))
        st, d = self.post({"action": "team", "slug": "demo", "op": "storecheck"})
        self.assertEqual(st, 200)
        st, d = self.post({"action": "team", "slug": "geo", "op": "release", "level": ""})
        st, d = self.post({"action": "devnote", "slug": "demo", "text": "làm trước", "bug": "BUG-002", "pri": "urgent"})
        self.assertEqual(st, 200)
        st, d = self.post({"action": "devnote", "slug": "demo", "text": "nhắn chung"})
        calls = self.calls_log()[n0:]
        self.assertEqual(calls, [["team", "demo", "test", "quick", "--", "sửa màn chủ\ntrước"],
                                 ["team", "demo", "storecheck"],
                                 ["team", "geo", "release"],
                                 ["team", "demo", "note", "--bug", "BUG-002", "--pri", "urgent", "--", "làm trước"],
                                 ["team", "demo", "note", "--", "nhắn chung"]])
        with open(os.path.join(self.root, "company", "runs", "hq-actions.log"), encoding="utf-8") as f:
            log = f.read()
        self.assertRegex(log, r"(?m) team demo test quick sửa màn chủ trước rc=0 nặng$")
        self.assertRegex(log, r"(?m) devnote demo BUG-002 urgent làm trước rc=0$")

    def test_actions_invalid(self):
        n0 = len(self.calls_log())
        for body in ({"action": "team", "slug": "demo", "op": "deploy"}, {"action": "team", "slug": "Demo", "op": "test"},
                     {"action": "team", "slug": "demo; rm", "op": "test"}, {"action": "team", "op": "test"},
                     {"action": "team", "slug": "demo", "op": "test", "level": "fast"},
                     {"action": "team", "slug": "demo", "op": "test", "note": "x" * 1001},
                     {"action": "team", "slug": "demo", "op": "test", "note": 5},
                     {"action": "devnote", "slug": "demo", "text": "  "}, {"action": "devnote", "slug": "demo"},
                     {"action": "devnote", "slug": "demo", "text": "x" * 2001},
                     {"action": "devnote", "slug": "demo", "text": "x", "bug": "BUG-x"},
                     {"action": "devnote", "slug": "demo", "text": "x", "bug": "BUG-1", "pri": "gấp"},
                     {"action": "devnote", "slug": "demo", "text": "x", "pri": "high"}):
            self.assertEqual(self.post(body)[0], 400, body)
        self.assertEqual(len(self.calls_log()), n0)

    def test_zz_no_secret_leak(self):
        for p in ("/api/dev", "/api/dev/geo/bug/BUG-002", "/api/dev/geo/file?name=STORE", "/api/state"):
            self.req("GET", p)
        for b in self.bodies:
            self.assertNotIn(SECRET.encode(), b)


if __name__ == "__main__":
    unittest.main(verbosity=1)

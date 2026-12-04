#!/usr/bin/env python3
"""Kiểm thử mảng Ý tưởng của Trụ sở (hq_ideas.py) — CONTROL-SPEC §3.1, §3.2, §3.5.
Chạy: python3 -I plugins/izi-company/scripts/tests/hq_ideas.test.py"""
import http.client
import importlib.util
import json
import os
import shutil
import subprocess
import tempfile
import threading
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.dirname(HERE)
FX = os.path.join(HERE, "fixtures", "hq")
SECRET = "hqideas-FAKE-secret-51c0e"

spec = importlib.util.spec_from_file_location("hq", os.path.join(SCRIPTS, "hq.py"))
hq = importlib.util.module_from_spec(spec)
spec.loader.exec_module(hq)


class IdeasTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = T = tempfile.mkdtemp(prefix="hqideas-")
        cls.root = root = os.path.join(T, "ws")
        shutil.copytree(os.path.join(FX, "workspace"), root)
        os.environ["HOME"] = os.path.join(T, "home")
        sec = os.path.join(T, "secrets.env")
        with open(sec, "w") as f:
            f.write("POST_FOR_ME_API_KEY=%s\n" % SECRET)
        cfg = os.path.join(root, "company", "CONFIG.md")
        with open(cfg) as f:
            s = f.read()
        with open(cfg, "w") as f:
            f.write(s.replace("__SECRETS__", sec))
        cls.ads = os.path.join(root, "lab-ads", "scout")
        # bí mật dán nhầm vào bàn giao → phải bị che
        with open(os.path.join(cls.ads, "handoff", "IDEA-009", "MARKETING_BRIEF.md"), "a") as f:
            f.write("- khoá: %s\n" % SECRET)
        # file ngoài vùng cho phép + symlink trỏ ra ngoài
        with open(os.path.join(root, "company", "secret.md"), "w") as f:
            f.write("NGOAI-VUNG\n")
        os.symlink(os.path.join(root, "company", "secret.md"), os.path.join(cls.ads, "ideas", "IDEA-099-link.md"))
        with open(os.path.join(cls.ads, "ideas", "note.txt"), "w") as f:
            f.write("txt\n")
        # DECISIONS nhắc thẻ (bản tạm — không sửa fixture)
        with open(os.path.join(root, "company", "DECISIONS.md"), "a") as f:
            f.write("| 2026-12-04 | anh | lab-ads | gác lab-ads:IDEA-009 | chờ số | |\n| 2026-12-04 | anh | lab | IDEA-009 của lab khác | x | |\n")
        cls.J = J = os.path.join(root, "company", ".jobs")
        os.makedirs(J)
        cls.token = "0123456789abcdef0123456789abcdef"
        with open(os.path.join(J, "hq.token"), "w") as f:
            f.write(cls.token + "\n")
        cls.calls = os.path.join(T, "calls.txt")
        fake = os.path.join(T, "company.sh")
        with open(fake, "w") as f:
            f.write('#!/bin/bash\nfor a in "$@"; do printf "%%s\\n" "$a"; done > "%s"\necho "chạy $1"\n[ "$3" = lab-ads:IDEA-001 ] && exit 3\nexit 0\n' % cls.calls)
        cls.srv = hq.make_server(root, 0, os.path.join(T, "claude"))
        cls.srv.hq.company_sh = fake
        cls.port = cls.srv.server_address[1]
        threading.Thread(target=cls.srv.serve_forever, daemon=True).start()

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
        c.request(method, path, body=json.dumps(body).encode() if body is not None else None, headers=h)
        r = c.getresponse()
        raw = r.read()
        c.close()
        return r.status, raw

    def get(self, path):
        st, raw = self.req("GET", path)
        return st, json.loads(raw.decode("utf-8"))

    def post(self, body):
        st, raw = self.req("POST", "/api/action", body, {"Content-Type": "application/json", "X-HQ-Token": self.token})
        return st, json.loads(raw.decode("utf-8"))

    def job(self, name, alive):
        p = os.path.join(self.J, name + ".job")
        if alive is None:
            os.remove(p)
            return
        pid = os.getpid()
        if not alive:
            x = subprocess.Popen(["true"])
            x.wait()
            pid = x.pid
        with open(p, "w") as f:
            f.write("pid=%d\nstart=%d\ndir=%s\nlog=x\nprompt=/izi-scout:scout ads\n" % (pid, int(time.time()) - 60, os.path.dirname(self.ads)))
        self.srv.hq.invalidate()

    # ----- /api/ideas
    def test_list_defaults_and_shape(self):
        st, d = self.get("/api/ideas")
        self.assertEqual(st, 200)
        self.assertEqual(d["total"], 9)
        ids = [i["ref"] for i in d["items"]]
        self.assertEqual(ids[:3], ["lab-ads:IDEA-008", "lab:IDEA-002", "lab-ads:IDEA-007"])   # mặc định -score
        self.assertEqual(ids[-1], "lab-ads:IDEA-010")   # không điểm ở cuối
        it = next(i for i in d["items"] if i["ref"] == "lab-ads:IDEA-009")
        self.assertEqual({k: it[k] for k in ("lab", "id", "name", "track", "score", "verdict", "status", "round", "has_card", "has_validation", "has_handoff")},
                         {"lab": "lab-ads", "id": "IDEA-009", "name": "Đổi Tiền Nhanh", "track": "ads", "score": 52, "verdict": "PARK",
                          "status": "scored", "round": "W49d", "has_card": True, "has_validation": True, "has_handoff": True})
        self.assertEqual(it["round_raw"], "W49d (chấm lại 12-03)")
        inbox = {i["ref"]: i["in_inbox"] for i in d["items"]}
        self.assertEqual((inbox["lab-ads:IDEA-007"], inbox["lab-ads:IDEA-001"], inbox["lab-ads:IDEA-009"]), ("G1-003", "G1-003", None))
        self.assertEqual(d["facets"]["lab"], {"lab-ads": 7, "lab": 2})
        self.assertEqual(d["facets"]["status"]["killed"], 3)
        self.assertEqual(d["tracks_enabled"], ["sub", "ads"])
        labs = {l["name"]: l for l in d["labs"]}
        self.assertEqual(sorted(labs), ["lab", "lab-ads"])
        la = labs["lab-ads"]
        self.assertEqual((la["track"], la["tracks"], la["status"], la["step"], la["last_round"], la["rounds"], la["total"]),
                         ("ads", ["ads"], "NEED_HUMAN", "5 chờ duyệt", "W49d", 3, 7))
        self.assertEqual(la["counts"]["killed"], 2)
        self.assertEqual(la["counts"]["scored"], 1)
        self.assertEqual(la["counts"]["draft"], 1)
        self.assertEqual(labs["lab"]["config"]["NGÁCH ƯU TIÊN"], "công cụ cho thợ, nhật ký nghề")
        self.assertEqual(labs["lab"]["config"]["LOẠI THÊM"], "chấm công; sổ nợ")
        self.assertEqual(labs["lab"]["track"], "sub")

    def test_filters_and_facets_exclude_own_dimension(self):
        st, d = self.get("/api/ideas?lab=lab-ads&verdict=kill")
        self.assertEqual(d["total"], 2)
        self.assertEqual({i["ref"] for i in d["items"]}, {"lab-ads:IDEA-002", "lab-ads:IDEA-003"})
        # facets.lab: lọc verdict nhưng bỏ chiều lab → thấy cả lab (1 thẻ KILL)
        self.assertEqual(d["facets"]["lab"], {"lab-ads": 2, "lab": 1})
        # facets.verdict: lọc lab nhưng bỏ chiều verdict
        self.assertEqual(d["facets"]["verdict"], {"KILL": 2, "PARK": 3, "KEEP": 1, "—": 1})
        st, d = self.get("/api/ideas?hide=killed")
        self.assertEqual(d["total"], 6)
        self.assertEqual(d["facets"]["status"]["killed"], 3)   # chip "Hiện thẻ đã loại (3)"
        st, d = self.get("/api/ideas?status=parked&track=ADS")
        self.assertEqual([i["id"] for i in d["items"]], ["IDEA-007", "IDEA-001"])
        st, d = self.get("/api/ideas?round=W49d&sort=id")
        self.assertEqual([i["id"] for i in d["items"]], ["IDEA-009", "IDEA-010"])
        st, d = self.get("/api/ideas?sort=-id&limit=2&offset=1")
        self.assertEqual((d["total"], [i["ref"] for i in d["items"]]), (9, ["lab-ads:IDEA-009", "lab-ads:IDEA-008"]))
        st, d = self.get("/api/ideas?limit=abc")
        self.assertEqual(st, 400)

    def test_search_folds_vietnamese(self):
        for q in ("doi%20tien", "%C4%90%E1%BB%94I", "DOI", "cho%20den", "idea-009"):
            st, d = self.get("/api/ideas?q=" + q)
            self.assertEqual([i["ref"] for i in d["items"]], ["lab-ads:IDEA-009"], q)
        st, d = self.get("/api/ideas?q=lang%20duong")   # "Sổ Ổ Gà Đường Làng": mọi từ phải khớp, không cần đúng thứ tự
        self.assertEqual([i["ref"] for i in d["items"]], ["lab:IDEA-002"])
        st, d = self.get("/api/ideas?q=khong-co-gi")
        self.assertEqual((d["total"], d["items"]), (0, []))
        self.assertEqual(d["facets"]["lab"], {})

    # ----- /api/idea/<lab>/<ID>
    def test_detail_full_card(self):
        st, d = self.get("/api/idea/lab-ads/IDEA-009")
        self.assertEqual(st, 200)
        self.assertEqual(d["item"]["ref"], "lab-ads:IDEA-009")
        c = d["card"]
        self.assertEqual(c["path"], "lab-ads/scout/ideas/IDEA-009-doi-tien-nhanh.md")
        self.assertEqual(c["title"], "IDEA-009 · Đổi Tiền Nhanh")
        self.assertTrue(c["meta"].startswith("Track: ads · Nền tảng: android"))
        self.assertEqual([s["title"] for s in c["sections"]],
                         ["Một câu", "Người dùng và việc cần làm", "Nỗi đau giải quyết", "Tín hiệu thị trường", "Đối thủ", "Rủi ro",
                          "Chấm điểm (critic ghi)", "Nhật ký"])
        self.assertTrue(d["pitch"].startswith("Người đi chợ ở Caracas"))
        self.assertEqual(d["against"], "Al Cambio đã miễn phí và đứng top từ khoá, app mới không có lý do để người ta đổi.")   # lần chấm cuối
        # điểm từng phần: bảng của lần chấm lại (khối cuối)
        self.assertEqual(len(d["score_parts"]), 6)
        self.assertEqual(d["score_parts"][1], {"name": "Có tiền trong ngách", "score": 10, "max": 20, "why": "Al Cambio đo lại"})
        self.assertEqual(sum(p["score"] for p in d["score_parts"]), 62)
        self.assertEqual([p["id"] for p in d["pains"]], ["P-003", "P-004"])
        self.assertEqual(d["pains"][0]["title"], "App tỷ giá cập nhật chậm, giá sai khi đang trả tiền")
        self.assertIn('"la app tarda mucho en actualizar"', d["pains"][0]["md"])
        self.assertNotIn("P-004", d["pains"][0]["md"])
        self.assertEqual([s["id"] for s in d["signals"]], ["S-011", "S-012"])   # S-011..S-012 mở thành dải
        self.assertIn("Al Cambio vào top 50 Finance VE", d["signals"][0]["line"])
        self.assertEqual(d["signals"][1]["row"]["Loại"], "app mới có doanh thu")
        v = d["validation"]
        self.assertEqual((v["path"], v["verdict"]), ("lab-ads/scout/handoff/IDEA-009/VALIDATION.md", "CẦN TEST NỘI DUNG"))
        self.assertIn("LUNG LAY", v["md"])
        self.assertEqual([h["name"] for h in d["handoff"]], ["MARKETING_BRIEF.md", "reviews/IDEA-009-D14.md"])
        self.assertEqual(d["handoff"][1]["path"], "lab-ads/scout/reviews/IDEA-009-D14.md")
        hist = [(x["date"], x["who"], x["src"]) for x in d["history"]]
        self.assertEqual(hist, [("2026-12-02", "idea-maker", "thẻ"), ("2026-12-03", "critic", "thẻ"), ("2026-12-04", "anh", "DECISIONS")])
        self.assertEqual(d["actions"], {"approve": True, "park": True, "kill": True, "revive": False, "busy": None})

    def test_score_parts_variants(self):
        sp = self.srv.hq.ext("ideas").score_parts
        self.assertEqual(sp("- Nhu cầu: 14/20\n- **Kênh** · 6/15\nTổng: 20/35"), [
            {"name": "Nhu cầu", "score": 14, "max": 20, "why": None}, {"name": "Kênh", "score": 6, "max": 15, "why": None}])
        # bảng chấm lại `cũ → mới`, và bảng ghi tối đa trong tên `(25)`
        self.assertEqual([(p["name"], p["score"], p["max"]) for p in sp("| Tiêu chí | Điểm cũ → mới | Lý do |\n|---|---|---|\n| 1 Nỗi đau | 25 → 25/25 | a |\n| 2 Tiền | 3 → 5/20 | b |")],
                         [("Nỗi đau", 25, 25), ("Tiền", 5, 20)])
        self.assertEqual([(p["name"], p["score"], p["max"]) for p in sp("| Tiêu chí | Điểm | Lý do |\n|---|---|---|\n| 1 Nỗi đau (25) | 15 | a |\n| 2 Tiền (20) | 9 | b |")],
                         [("Nỗi đau", 15, 25), ("Tiền", 9, 20)])
        # có bảng thì dòng văn xuôi `…: 3/5 app` không tính
        self.assertEqual(len(sp("| T | Điểm | L |\n|---|---|---|\n| 1 A | 3/25 | x |\nPhủ quyết: có · 0/3 app đạt\n")), 1)
        self.assertEqual(sp("Không có điểm."), [])

    def test_detail_short_card_and_actions(self):
        st, d = self.get("/api/idea/lab-ads/IDEA-007")
        self.assertEqual(st, 200)
        self.assertEqual(d["pitch"], "Xem giờ theo mùa của đúng huyện mình, không quảng cáo che đồng hồ.")
        self.assertEqual(d["against"], "Chỉ có phiên trong một tháng mỗi năm.")
        self.assertEqual((d["score_parts"], d["pains"], d["signals"], d["handoff"]), ([], [], [], []))
        self.assertEqual(d["validation"]["verdict"], "CẦN TEST TRẢ PHÍ")
        self.assertEqual(d["item"]["in_inbox"], "G1-003")
        self.assertEqual(d["actions"], {"approve": True, "park": False, "kill": True, "revive": True, "busy": None})
        st, d = self.get("/api/idea/lab-ads/IDEA-002")   # killed, không có thẻ
        self.assertEqual(st, 200)
        self.assertIsNone(d["card"])
        self.assertEqual(d["actions"], {"approve": True, "park": False, "kill": False, "revive": True, "busy": None})
        st, d = self.get("/api/idea/lab/IDEA-002")
        self.assertEqual(d["actions"]["park"], True)
        # lab đang chạy scout → chỉ còn duyệt
        self.job("lab-ads.scout", True)
        try:
            st, d = self.get("/api/idea/lab-ads/IDEA-009")
            self.assertEqual(d["actions"], {"approve": True, "park": False, "kill": False, "revive": False, "busy": "lab-ads.scout đang chạy"})
            st, s = self.get("/api/state")
            self.assertEqual(s["summary"]["ideas"]["running"], ["lab-ads.scout"])
            st, l = self.get("/api/ideas")
            la = next(x for x in l["labs"] if x["name"] == "lab-ads")
            self.assertEqual((la["job"]["name"], la["job"]["status"]), ("lab-ads.scout", "RUNNING"))
        finally:
            self.job("lab-ads.scout", None)
        self.job("lab-ads.spec", False)
        try:
            st, d = self.get("/api/idea/lab-ads/IDEA-009")
            self.assertIsNone(d["actions"]["busy"])
            st, l = self.get("/api/ideas")
            la = next(x for x in l["labs"] if x["name"] == "lab-ads")
            self.assertEqual((la["job"]["name"], la["job"]["status"]), ("lab-ads.spec", "EXITED"))
        finally:
            self.job("lab-ads.spec", None)

    def test_detail_404(self):
        for p in ("/api/idea/lab-ads/IDEA-999", "/api/idea/lab-zz/IDEA-001", "/api/idea/lab-ads", "/api/idea/lab-ads/IDEA-007/x",
                  "/api/idea/../company/IDEA-001", "/api/idea/lab-ads/idea-007", "/api/idea/company/IDEA-001"):
            st, d = self.get(p)
            self.assertEqual(st, 404, p)
            self.assertFalse(d["ok"])

    # ----- /api/idea-file
    def test_idea_file(self):
        st, d = self.get("/api/idea-file?path=lab-ads/scout/handoff/IDEA-009/MARKETING_BRIEF.md")
        self.assertEqual(st, 200)
        self.assertEqual(d["path"], "lab-ads/scout/handoff/IDEA-009/MARKETING_BRIEF.md")
        self.assertIn("Chân dung", d["md"])
        self.assertNotIn(SECRET, json.dumps(d))
        self.assertIn("•••", d["md"])
        st, d = self.get("/api/idea-file?path=lab-ads/scout/reviews/IDEA-009-D14.md")
        self.assertEqual((st, d["truncated"]), (200, False))
        for bad in ("lab-ads/scout/ideas/../../../company/CONFIG.md", "lab-ads/scout/ideas/../../../company/secret.md",
                    "lab-ads/scout/STATE.md", "lab-ads/scout/ideas/IDEA-099-link.md", "lab-ads/scout/ideas/note.txt",
                    "lab-zz/scout/ideas/IDEA-001.md", "/etc/passwd", "lab-ads/scout/.agents/aX1.md", "company/STATE.md", ""):
            st, d = self.get("/api/idea-file?path=" + bad)
            self.assertEqual(st, 404, bad)
            self.assertNotIn("NGOAI-VUNG", json.dumps(d))

    # ----- hành động
    def args(self):
        with open(self.calls) as f:
            return f.read().splitlines()

    def test_action_scout(self):
        for bad in ({"action": "scout"}, {"action": "scout", "target": "b2b"}, {"action": "scout", "target": "../lab"},
                    {"action": "scout", "target": "ads", "quick": "yes"}, {"action": "scout", "target": "ads", "niche": "x" * 201}):
            st, d = self.post(bad)
            self.assertEqual(st, 400, bad)
        st, d = self.post({"action": "scout", "target": "ads", "quick": True, "auto": False, "niche": 'app "chấm công"\ncho tiệm nail'})
        self.assertEqual((st, d["ok"], d["rc"]), (200, True, 0))
        self.assertEqual(self.args(), ["scout", "ads", "quick", "--", "app chấm công cho tiệm nail"])
        st, d = self.post({"action": "scout", "target": "lab-ads", "auto": True})
        self.assertEqual(self.args(), ["scout", "lab-ads", "auto"])
        with open(os.path.join(self.root, "company", "runs", "hq-actions.log")) as f:
            log = f.read()
        self.assertIn(" scout lab-ads auto rc=0 nặng", log)

    def test_action_idea(self):
        for bad in ({"action": "idea", "op": "delete", "ref": "lab-ads:IDEA-009"}, {"action": "idea", "op": "park", "ref": "IDEA-009"},
                    {"action": "idea", "op": "park", "ref": "lab-ads:IDEA-9x"}, {"action": "idea", "op": "kill", "ref": "lab-ads:IDEA-009"},
                    {"action": "idea", "op": "kill", "ref": "lab-ads:IDEA-009", "note": "   "},
                    {"action": "idea", "op": "approve", "ref": "lab-ads:IDEA-009", "note": "x" * 501},
                    {"action": "idea", "op": "approve", "ref": "lab-ads:IDEA-009", "force": 1}):
            st, d = self.post(bad)
            self.assertEqual(st, 400, bad)
        st, d = self.post({"action": "idea", "op": "approve", "ref": "lab-ads:IDEA-002", "force": True, "note": "thử lại"})
        self.assertEqual((st, d["ok"]), (200, True))
        self.assertEqual(self.args(), ["idea", "approve", "lab-ads:IDEA-002", "--force", "--", "thử lại"])
        st, d = self.post({"action": "idea", "op": "kill", "ref": "lab-ads:IDEA-009", "exclude_niche": True, "note": "nhỏ"})
        self.assertEqual(self.args(), ["idea", "kill", "lab-ads:IDEA-009", "--exclude-niche", "--", "nhỏ"])
        st, d = self.post({"action": "idea", "op": "revive", "ref": "lab:IDEA-001"})
        self.assertEqual(self.args(), ["idea", "revive", "lab:IDEA-001"])
        st, d = self.post({"action": "idea", "op": "park", "ref": "lab-ads:IDEA-001"})
        self.assertEqual((st, d["ok"], d["rc"]), (200, False, 3))   # mã của company.sh đi thẳng ra trang

    # ----- state
    def test_state_summary_and_tab(self):
        st, s = self.get("/api/state")
        self.assertEqual(st, 200)
        self.assertEqual(s["summary"]["ideas"], {"worth": 2, "total": 9, "running": []})   # IDEA-008 validated + lab IDEA-002 KEEP
        self.assertIn({"id": "ideas", "title": "Ý tưởng", "order": 10}, s["tabs"])
        self.assertEqual(s["ext_errors"], [])


if __name__ == "__main__":
    unittest.main()

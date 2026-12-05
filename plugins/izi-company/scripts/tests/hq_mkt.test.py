#!/usr/bin/env python3
"""Kiểm thử mảng Marketing của Trụ sở (hq_mkt.py, CONTROL-SPEC §5.1–5.2, §5.5) trên workspace fixture
(tests/fixtures/hq/workspace, app demo có mkt/) với company.sh giả ghi lại đối số.
Chạy: python3 -I plugins/izi-company/scripts/tests/hq_mkt.test.py"""
import http.client
import importlib.util
import json
import os
import shutil
import sys
import tempfile
import threading
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.dirname(HERE)
FX = os.path.join(HERE, "fixtures", "hq")
SECRET = "mkttest-FAKE-secret-41b7"

spec = importlib.util.spec_from_file_location("hq", os.path.join(SCRIPTS, "hq.py"))
hq = importlib.util.module_from_spec(spec)
spec.loader.exec_module(hq)
sys.path.insert(0, SCRIPTS)
import hq_mkt  # noqa: E402


class MktTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = T = tempfile.mkdtemp(prefix="hqmkt-")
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
        cls.m = os.path.join(root, "apps", "demo", "mkt")
        # file bài có giá trị bí mật nguyên văn (phải bị che), và một file ngoài mkt/ để thử thoát đường dẫn
        with open(os.path.join(cls.m, "posts", "P-005-hoi-y.md"), "w") as f:
            f.write("---\nid: P-005\n---\n## Nội dung\nkhoá lỡ dán: %s\n" % SECRET)
        with open(os.path.join(root, "apps", "demo", "secret.png"), "wb") as f:
            f.write(b"\x89PNG not-in-mkt")
        os.makedirs(os.path.join(cls.m, ".hidden"))
        with open(os.path.join(cls.m, ".hidden", "x.png"), "wb") as f:
            f.write(b"\x89PNG")
        J = os.path.join(root, "company", ".jobs")
        os.makedirs(J, exist_ok=True)
        cls.token = "fedcba9876543210fedcba9876543210"
        with open(os.path.join(J, "hq.token"), "w") as f:
            f.write(cls.token + "\n")
        # việc marketing đang chạy (pid của test)
        with open(os.path.join(J, "demo.mkt.job"), "w") as f:
            f.write("pid=%d\nstart=%d\ndir=%s\nlog=company/runs/x.log\nprompt=/izi-marketing:mkt\n"
                    % (os.getpid(), hq.HQ.now() - 60, os.path.join(root, "apps", "demo")))
        cls.calls = os.path.join(T, "calls.jsonl")
        fake = os.path.join(T, "company.sh")
        with open(fake, "w") as f:
            f.write("#!/bin/bash\npython3 -c 'import json,sys,os; open(os.environ[\"HQ_FAKE_CALLS\"],\"a\").write(json.dumps(sys.argv[1:],ensure_ascii=False)+\"\\n\")' \"$@\"\necho \"ok $1\"\n")
        os.environ["HQ_FAKE_CALLS"] = cls.calls
        os.environ["IZI_COMPANY_SH"] = fake
        cls.srv = hq.make_server(root, 0, os.path.join(T, "claude"), ext_dir=SCRIPTS)
        cls.port = cls.srv.server_address[1]
        threading.Thread(target=cls.srv.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.srv.shutdown()
        cls.srv.server_close()
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def req(self, method, path, body=None, headers=None):
        c = http.client.HTTPConnection("127.0.0.1", self.port, timeout=10)
        h = {"Host": "127.0.0.1:%d" % self.port}
        h.update(headers or {})
        data = json.dumps(body, ensure_ascii=False).encode("utf-8") if body is not None else None
        c.request(method, path, body=data, headers=h)
        r = c.getresponse()
        raw = r.read()
        hdrs = dict((k.lower(), v) for k, v in r.getheaders())
        c.close()
        return r.status, raw, hdrs

    def get(self, path, **kw):
        st, raw, h = self.req("GET", path, **kw)
        return st, (json.loads(raw.decode("utf-8")) if raw[:1] == b"{" else raw), h

    def act(self, body):
        st, raw, _ = self.req("POST", "/api/action", body=body, headers={"Content-Type": "application/json", "X-HQ-Token": self.token})
        return st, json.loads(raw.decode("utf-8"))

    def last_call(self):
        with open(self.calls) as f:
            return json.loads(f.read().splitlines()[-1])

    def app(self):
        st, d, _ = self.get("/api/mkt")
        self.assertEqual(st, 200)
        return next(a for a in d["apps"] if a["slug"] == "demo")

    # ----- /api/mkt
    def test_state_header(self):
        s = self.app()["state"]
        self.assertEqual((s["status"], s["phase"], s["market"], s["review_mode"], s["week"], s["trip"]),
                         ("NEED_HUMAN", "launch", "vn", "review-all", "3", "C3"))
        self.assertTrue(s["phase_raw"].startswith("launch (đổi"))
        self.assertEqual(s["launch_date"], "2026-12-20 (dự kiến)")
        self.assertEqual(s["wait"], "anh duyệt V-001 và A-001 trước khi đăng")
        self.assertIn("reviewer: V-001 84", s["last_log"])
        self.assertEqual(self.app()["name"], "Demo App")

    def test_posts_needs_human_reason(self):
        rows = {r["id"]: r for r in self.app()["posts"]["rows"]}
        self.assertEqual(len(rows), 6)
        self.assertTrue(rows["V-001"]["needs_human"])
        self.assertEqual(rows["V-001"]["needs_reason"], "giá gói Pro 49k — cần anh xác nhận")
        self.assertEqual(rows["V-001"]["status"], "approved")   # ô **approved** → approved
        self.assertEqual(rows["P-005"]["needs_reason"], "so sánh đối thủ bằng tên")
        self.assertFalse(rows["P-002"]["needs_human"])          # "rejected — hết hạn" không phải yes
        self.assertIsNone(rows["P-003"]["needs_reason"])
        self.assertTrue(rows["P-003"]["has_file"] and rows["V-001"]["has_file"] and rows["P-005"]["has_file"])
        self.assertFalse(rows["P-001"]["has_file"])
        by = self.app()["posts"]["by_status"]
        self.assertEqual(by, {"published": 1, "rejected": 1, "approved": 2, "scheduled": 1, "review": 1})

    def test_parse_needs(self):
        self.assertEqual(hq_mkt.parse_needs("yes (a (b) c)"), (True, "a (b) c"))
        self.assertEqual(hq_mkt.parse_needs("**yes**"), (True, None))
        self.assertEqual(hq_mkt.parse_needs("no (đã kiểm)"), (False, None))
        self.assertEqual(hq_mkt.parse_needs(""), (False, None))
        self.assertEqual(hq_mkt.parse_needs("yes (người thật đăng; như P-007) · v3 đã sửa"), (True, "người thật đăng; như P-007 · v3 đã sửa"))
        self.assertEqual(hq_mkt.parse_needs("yes (thiếu ngoặc đóng"), (True, "thiếu ngoặc đóng"))
        self.assertEqual(hq_mkt.parse_needs("yes: chạm giá"), (True, "chạm giá"))

    def test_queue_ids_and_pending(self):
        a = self.app()
        self.assertEqual(a["queue"][0]["ids"], ["V-001", "A-001"])
        self.assertEqual(a["queue"][1]["ids"], [])             # dòng ghi chú "→ rejected" không phải bài chờ
        pend = {p["id"]: p for p in a["pending"]}
        self.assertEqual(list(pend), ["V-001", "A-001", "P-005", "P-003"])
        self.assertEqual(pend["V-001"]["source"], ["queue", "needs_human", "review-all"])
        self.assertEqual(pend["A-001"]["kind"], "asset")
        self.assertEqual(pend["V-001"]["preview"]["video"], "/api/mkt/demo/media?path=videos/V-001/out.mp4")
        self.assertEqual(pend["V-001"]["preview"]["image"], "/api/mkt/demo/media?path=videos/V-001/cover.png")
        self.assertIn("Ghi chép 3 giây", pend["V-001"]["preview"]["excerpt"])
        self.assertTrue(pend["A-001"]["preview"]["image"].endswith("A-001-card-1080x1350.png"))
        self.assertNotIn("![", pend["P-003"]["preview"]["excerpt"])
        self.assertEqual(a["approved_unscheduled"], 2)

    def test_channels_connected(self):
        ch = {c["name"]: c for c in self.app()["channels"]}
        self.assertEqual(list(ch), ["Facebook Page", "TikTok", "Threads", "Nhóm Facebook"])   # bảng có cột Kênh + Trạng thái
        self.assertTrue(ch["Facebook Page"]["connected"])
        self.assertFalse(ch["TikTok"]["connected"])            # chưa nối
        self.assertFalse(ch["Threads"]["connected"])           # not connected
        self.assertEqual((ch["TikTok"]["cadence"], ch["TikTok"]["via"], ch["TikTok"]["lang"], ch["TikTok"]["role"]),
                         ("4/tuần", "Post for Me", "vn", "Chính"))
        self.assertEqual(self.app()["channels_connected"], 2)
        self.assertEqual([c["state"] for c in ch.values()], ["on", "wait", "wait", "on"])

    def test_channel_state(self):
        cs = hq_mkt.channel_state
        # kênh chạy bằng tay/console không phải "chưa nối"
        self.assertEqual(cs("1.0(2) WAITING_FOR_REVIEW", "aso soạn; người thật nộp trên App Store Connect"), "manual")
        self.assertEqual(cs("nội quy chưa đọc", "**chỉ người thật** — community/QUEUE.md"), "manual")
        self.assertEqual(cs("người đăng — QUEUE"), "manual")
        self.assertEqual(cs("đăng qua Chrome (profile công ty)"), "on")
        self.assertEqual(cs("chờ tài khoản — H-016 mục 3"), "wait")
        self.assertEqual(cs("bỏ tới khi có tài khoản (CEO 01:17)", "người thật (không có API)"), "wait")
        self.assertEqual(cs("chưa có; cần Advanced features", "tay trên YouTube Studio"), "wait")
        self.assertEqual(cs("`held` (QUYẾT G5)", "người thật"), "off")
        self.assertEqual(cs("bỏ"), "off")

    def test_channels_pfm_evidence(self):
        # Post for Me có youtube `connected` → kênh đăng qua Post for Me hiện đã nối dù CHANNELS.md còn ghi "chờ"
        import tempfile, json as _j
        d = tempfile.mkdtemp()
        os.makedirs(os.path.join(d, "evidence"))
        with open(os.path.join(d, "evidence", "accounts-2026-12-06.json"), "w") as f:
            _j.dump({"data": [{"platform": "youtube", "status": "connected", "id": "spc_1"}]}, f)
        self.assertEqual(hq_mkt.pfm_connected(d), {"youtube"})
        with open(os.path.join(d, "CHANNELS.md"), "w") as f:
            f.write("| Kênh | Đăng qua | Trạng thái |\n|---|---|---|\n"
                    "| YouTube Shorts | Post for Me `youtube` | chờ người tạo kênh |\n"
                    "| YouTube 게시물 | tay trên YouTube Studio | chưa có |\n")
        ch = {c["name"]: c["state"] for c in hq_mkt.read_channels(self.srv.hq, d)}
        self.assertEqual(ch, {"YouTube Shorts": "on", "YouTube 게시물": "wait"})

    def test_channels_pfm_match_by_account(self):
        # Hai tài khoản TikTok (bộ vn và bộ kr): kênh chỉ "đã nối" khi đúng handle/id, không vì cùng nền tảng
        import tempfile, json as _j
        d = tempfile.mkdtemp()
        os.makedirs(os.path.join(d, "evidence"))
        with open(os.path.join(d, "evidence", "accounts-2026-12-06.json"), "w") as f:
            _j.dump({"data": [{"platform": "tiktok", "status": "connected", "id": "spc_vn", "username": "izisoftware"},
                              {"platform": "tiktok", "status": "connected", "id": "spc_kr", "username": "izisoftware.kr"},
                              {"platform": "instagram", "status": "connected", "id": "spc_ig", "username": "izi.vn"}]}, f)
        with open(os.path.join(d, "CHANNELS.md"), "w") as f:
            f.write("| Kênh | Tài khoản | Đăng qua | Trạng thái |\n|---|---|---|---|\n"
                    "| TikTok KR | @izisoftware.kr | Post for Me `tiktok` | chờ nối |\n"
                    "| TikTok JP | @izisoftware.jp | Post for Me `tiktok` | chờ tài khoản |\n"
                    "| TikTok (không ghi handle) | — | Post for Me `tiktok` | chờ nối |\n"
                    "| Instagram Reels KR | @izi.kr | Post for Me `instagram` | chờ tài khoản |\n"
                    "| Instagram Reels | — | Post for Me `instagram` | chờ nối |\n")
        ch = {c["name"]: c["state"] for c in hq_mkt.read_channels(self.srv.hq, d)}
        self.assertEqual(ch, {"TikTok KR": "on", "TikTok JP": "wait", "TikTok (không ghi handle)": "wait",
                              "Instagram Reels KR": "wait", "Instagram Reels": "on"})

    def test_calendar_subtables(self):
        # Mục tuần có bảng tổng 3 cột và bảng con 4 cột dưới ### W2: rows chỉ lấy bảng cùng cột, bảng con nằm trong md
        import tempfile
        d = tempfile.mkdtemp()
        with open(os.path.join(d, "CALENDAR.md"), "w") as f:
            f.write("# Lịch\n\n## Tuần 2–5 chi tiết\n| Tuần | Blog | ASO |\n|---|---|---|\n| W2 | b1 | a1 |\n| W3 | b2 | a2 |\n\n"
                    "### W2 · 12-10\n| ID | Kênh | Ngày | Chủ đề |\n|---|---|---|---|\n| V-1 | yt | 12-10 | x |\n\nghi chú W2\n")
        c = hq_mkt.read_calendar(self.srv.hq, d)
        w = c["weeks"][0]
        self.assertEqual(len(w["rows"]), 2)
        self.assertIn("| V-1 | yt | 12-10 | x |", w["md"])
        self.assertNotIn("| W2 | b1 | a1 |", w["md"])
        self.assertIn("ghi chú W2", w["md"])

    def test_calendar(self):
        c = self.app()["calendar"]
        self.assertEqual(c["milestones"], [{"date": "2026-12-06", "what": "Mở bản thử"}, {"date": "2026-12-20", "what": "Ra mắt"}])
        self.assertEqual([w["title"] for w in c["weeks"]], ["Tuần 1 chi tiết (C1)", "Tuần 2 chi tiết (C2)"])
        self.assertEqual([r["ID dự kiến"] for r in c["weeks"][0]["rows"]], ["P-001", "P-002"])
        self.assertIn("### W2", c["weeks"][1]["md"])
        self.assertNotIn("|", c["weeks"][0]["md"])
        self.assertEqual(c["overview"]["header"][0], "Tuần")

    def test_metrics_by_week(self):
        mt = self.app()["metrics"]
        self.assertEqual(mt["by_week"], [{"week": "W1", "views": 2000, "follows": 16, "clicks": 5},
                                         {"week": "W2", "views": 2500, "follows": 22, "clicks": 14}])
        self.assertEqual(len(mt["rows"]), 3)
        self.assertEqual(mt["funnel"]["rows"][0]["Lượt cài"], "35")

    def test_other_parts(self):
        a = self.app()
        self.assertEqual(a["feedback"]["count"], 2)
        self.assertEqual([b["open"] for b in a["blockers"]], [True, False])
        self.assertIn("Nối TikTok", a["blockers"][0]["text"])
        self.assertEqual(a["community_queue"], 2)
        self.assertEqual([x["text"][:7] for x in a["human"]], ["Đăng C-", "Nối kên"])
        self.assertIn("Báo cáo tuần 2", a["weekly"]["head"])
        self.assertEqual(a["weekly"]["path"], "apps/demo/mkt/WEEKLY_REPORT.md")
        self.assertEqual(a["running"], "demo.mkt")
        self.assertEqual([j["name"] for j in a["jobs"]], ["demo.mkt"])

    def test_summary_and_tab(self):
        st, s, _ = self.get("/api/state")
        self.assertEqual(st, 200)
        self.assertEqual(s["ext_errors"], [])
        self.assertIn({"id": "mkt", "title": "Marketing", "order": 30}, s["tabs"])
        sm = s["summary"]["mkt"]
        self.assertEqual((sm["queue"], sm["approved_unscheduled"], sm["channels_connected"]), (4, 2, 2))
        self.assertEqual(sm["apps"][0]["slug"], "demo")
        self.assertEqual(sm["apps"][0]["queue"], 4)

    # ----- chi tiết bài + media
    def test_post_detail_video(self):
        st, d, _ = self.get("/api/mkt/demo/post/V-001")
        self.assertEqual(st, 200)
        self.assertEqual(d["path"], "apps/demo/mkt/videos/V-001.md")
        self.assertIn("gói Pro 49k", d["md"])
        kinds = {x["name"]: x["kind"] for x in d["media"]}
        self.assertEqual(kinds, {"out.mp4": "video", "cover.png": "image", "out.srt": "text"})
        self.assertEqual(d["media"][0]["url"], "/api/mkt/demo/media?path=videos/V-001/out.mp4")
        self.assertEqual(d["row"]["channel"], "tiktok")

    def test_post_detail_masks_and_refs(self):
        st, d, _ = self.get("/api/mkt/demo/post/P-003")
        self.assertEqual(st, 200)
        self.assertNotIn("fakefake-mkt-token-123", d["md"])          # khoá dạng TÊN_TOKEN: giá trị
        self.assertEqual([x["path"] for x in d["media"]], ["assets/mockups/A-001-card-1080x1350.png"])   # ảnh nhắc trong md
        st, raw, _ = self.req("GET", "/api/mkt/demo/post/P-005")
        self.assertEqual(st, 200)
        self.assertNotIn(SECRET.encode(), raw)                         # giá trị trong file bí mật
        self.assertIn("posts/P-005-hoi-y.md", json.loads(raw)["path"])
        st, raw, _ = self.req("GET", "/api/mkt")
        self.assertNotIn(SECRET.encode(), raw)

    def test_post_detail_asset_and_community(self):
        st, d, _ = self.get("/api/mkt/demo/post/A-001")
        self.assertEqual((st, d["md"], [x["kind"] for x in d["media"]]), (200, "", ["image"]))
        st, d, _ = self.get("/api/mkt/demo/post/C-001")
        self.assertEqual(st, 200)
        self.assertTrue(d["md"].startswith("C-001 · Nhóm Facebook"))
        self.assertIn("mất 3 giây", d["md"])
        self.assertNotIn("C-002", d["md"])
        st, d, _ = self.get("/api/mkt/demo/post/C-002")
        self.assertTrue(d["md"].startswith("### C-002"))
        self.assertEqual(d["path"], "apps/demo/mkt/community/QUEUE.md")

    def test_post_detail_404(self):
        for p in ("/api/mkt/demo/post/P-999", "/api/mkt/demo/post/p-1", "/api/mkt/demo/post/../STATE", "/api/mkt/nope/post/V-001",
                  "/api/mkt/demo/postx/V-001", "/api/mkt/demo/post/V-001/x"):
            st, _, _ = self.get(p)
            self.assertEqual(st, 404, p)

    def test_media_and_range(self):
        size = os.path.getsize(os.path.join(self.m, "videos", "V-001", "out.mp4"))
        st, raw, h = self.req("GET", "/api/mkt/demo/media?path=videos/V-001/out.mp4")
        self.assertEqual((st, h["content-type"], h["accept-ranges"], len(raw)), (200, "video/mp4", "bytes", size))
        st, raw, h = self.req("GET", "/api/mkt/demo/media?path=videos/V-001/out.mp4", headers={"Range": "bytes=0-99"})
        self.assertEqual((st, len(raw), h["content-range"]), (206, 100, "bytes 0-99/%d" % size))
        st, raw, h = self.req("GET", "/api/mkt/demo/media?path=videos/V-001/out.srt")
        self.assertEqual(st, 200)
        self.assertTrue(h["content-type"].startswith("text/plain"))
        st, _, h = self.req("GET", "/api/mkt/demo/media?path=assets/mockups/A-001-card-1080x1350.png")
        self.assertEqual((st, h["content-type"]), (200, "image/png"))

    def test_media_escape_404(self):
        for rel in ("../secret.png", "videos/../../secret.png", "/etc/hosts", ".hidden/x.png", "STATE.md", "POSTS.md",
                    "videos/V-001/nope.mp4", "", "videos/V-001/out.mp4%00.png"):
            st, _, _ = self.req("GET", "/api/mkt/demo/media?path=" + rel)
            self.assertEqual(st, 404, rel)
        st, _, _ = self.req("GET", "/api/mkt/nope/media?path=videos/V-001/out.mp4")
        self.assertEqual(st, 404)

    def test_file(self):
        st, d, _ = self.get("/api/mkt/demo/file?name=CALENDAR")
        self.assertEqual((st, d["path"]), (200, "apps/demo/mkt/CALENDAR.md"))
        self.assertIn("## Mốc", d["md"])
        st, d, _ = self.get("/api/mkt/demo/file?name=QUEUE")
        self.assertEqual(d["path"], "apps/demo/mkt/community/QUEUE.md")
        for n in ("STATE", "../CONFIG", "STRATEGY", ""):     # STRATEGY không có trong fixture
            st, _, _ = self.get("/api/mkt/demo/file?name=" + n)
            self.assertEqual(st, 404, n)

    # ----- hành động
    def test_action_ok(self):
        cases = [
            ({"op": "approve", "ids": ["V-001", "A-001", "V-001"]}, ["mkt", "demo", "approve", "V-001", "A-001"]),
            ({"op": "approve", "ids": "P-003, V-001"}, ["mkt", "demo", "approve", "P-003", "V-001"]),
            ({"op": "reject", "ids": ["P-005"], "text": "so sánh\nđối thủ\x07"}, ["mkt", "demo", "reject", "P-005", "--", "so sánh đối thủ"]),
            ({"op": "phase", "value": "live"}, ["mkt", "demo", "phase", "live"]),
            ({"op": "market", "value": "both"}, ["mkt", "demo", "market", "both"]),
            ({"op": "mode", "value": "auto"}, ["mkt", "demo", "mode", "auto"]),
            ({"op": "focus", "text": "Tết"}, ["mkt", "demo", "focus", "--", "Tết"]),
            ({"op": "tick"}, ["mkt", "demo", "tick"]),
            ({"op": "week"}, ["mkt", "demo", "week"]),
            ({"op": "stop"}, ["mkt", "demo", "stop"]),
            ({"op": "resume"}, ["mkt", "demo", "resume"]),
        ]
        for extra, want in cases:
            body = dict({"action": "mkt", "slug": "demo"}, **extra)
            st, r = self.act(body)
            self.assertEqual((st, r["ok"], r["rc"]), (200, True, 0), extra)
            self.assertEqual(self.last_call(), want)
        with open(os.path.join(self.root, "company", "runs", "hq-actions.log")) as f:
            log = f.read()
        self.assertIn("mkt demo phase live rc=0 nặng", log)
        self.assertIn("mkt demo approve V-001 A-001 rc=0", log)

    def test_action_bad(self):
        bad = [
            {"slug": "Demo", "op": "week"}, {"slug": "demo", "op": "publish"}, {"slug": "demo", "op": "approve"},
            {"slug": "demo", "op": "approve", "ids": ["p-1"]}, {"slug": "demo", "op": "approve", "ids": ["P-%03d" % i for i in range(31)]},
            {"slug": "demo", "op": "reject", "ids": ["P-005"]}, {"slug": "demo", "op": "reject", "ids": ["P-005"], "text": "  "},
            {"slug": "demo", "op": "reject", "ids": ["P-005", "P-003"], "text": "x"}, {"slug": "demo", "op": "phase", "value": "t1"},
            {"slug": "demo", "op": "market"}, {"slug": "demo", "op": "mode", "value": "manual"}, {"slug": "demo", "op": "focus"},
            {"slug": "demo", "op": "focus", "text": "x" * 1001}, {"slug": "demo", "op": "approve", "ids": [5]},
        ]
        n0 = sum(1 for _ in open(self.calls)) if os.path.exists(self.calls) else 0
        for b in bad:
            st, r = self.act(dict({"action": "mkt"}, **b))
            self.assertEqual(st, 400, b)
            self.assertFalse(r["ok"])
        n1 = sum(1 for _ in open(self.calls)) if os.path.exists(self.calls) else 0
        self.assertEqual(n0, n1)


if __name__ == "__main__":
    unittest.main(verbosity=1)

#!/usr/bin/env python3
"""Kiểm thử mảng Cài đặt + Nhật ký của Trụ sở (hq_settings.py — docs/hq/CONTROL-SPEC.md §6, §6.3).
Workspace giả trong thư mục tạm (chép fixtures/hq/workspace), company.sh thật (qua một vỏ ghi lại lệnh), server thật cổng ngẫu nhiên.
Chạy: python3 -I plugins/izi-company/scripts/tests/hq_settings.test.py"""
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
FX = os.path.join(HERE, "fixtures", "hq", "workspace")

SECRET = "hqset-FAKE-secret-4b2d8e"          # giá trị trong file bí mật → Masker che
AUD = "aud-hqset-0123456789abcdef"           # khoá tên có AUD → hq_settings che theo tên
REGEX_SECRET = "ghp_hqtestFAKEtoken0001"     # có sẵn trong DECISIONS.md của fixture → Masker che theo mẫu

spec = importlib.util.spec_from_file_location("hq", os.path.join(SCRIPTS, "hq.py"))
hq = importlib.util.module_from_spec(spec)
spec.loader.exec_module(hq)

CONFIG = """TÊN: Công ty Thử
TRACK: sub, ads                 (sub | ads | vn)
THỊ TRƯỜNG: both                (vn | global | both — cho marketing)
MAX_BUILDS: 1                   (số việc nặng cùng lúc)
MAX_JOB_HOURS: 12
CỔNG: G1, G5
CHILD_MODEL: (trống)
SECRETS: {sec}
HQ_ACCESS_AUD: {aud}
GHI_CHÚ: dán nhầm {secret} vào đây
CHROME_PROFILE_DIR: Profile 9     (profile riêng)
"""

STATE = """STATUS: RUNNING

## Việc kế tiếp
- x

## Nhật ký
- 12-01 setup xong (company-setup)
- 2026-12-02 00:25 tick: lab-ads.scout RUNNING 45m, để yên
- 12-02 23:14 mở demo.build (/izi-team:team)
- 23:50 anh nhắn demo.build qua Trụ sở
- ghi chú không có giờ
"""

ACTIONS = """2026-12-02 09:00:01 pause  rc=0
2026-12-03 10:01:02 config set MAX_BUILDS = 2 rc=0 nặng
rác không đúng dạng
2026-12-03 11:30:00 team demo test rc=3 nặng từ xa: anh@vidu.test
"""


class SettingsTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = T = tempfile.mkdtemp(prefix="hqset-")
        cls.root = root = os.path.join(T, "ws")
        shutil.copytree(FX, root)
        os.environ["HOME"] = os.path.join(T, "home")
        os.makedirs(os.environ["HOME"])
        cls.sec = sec = os.path.join(T, "secrets.env")
        with open(sec, "w") as f:
            f.write("POST_FOR_ME_API_KEY=%s\n" % SECRET)
        C = os.path.join(root, "company")
        with open(os.path.join(C, "CONFIG.md"), "w", encoding="utf-8") as f:
            f.write(CONFIG.format(sec=sec, aud=AUD, secret=SECRET))
        with open(os.path.join(C, "STATE.md"), "w", encoding="utf-8") as f:
            f.write(STATE)
        os.makedirs(os.path.join(C, "runs"))
        with open(os.path.join(C, "runs", "hq-actions.log"), "w", encoding="utf-8") as f:
            f.write(ACTIONS)
        # 25 dòng quyết định thêm (API trả mọi hàng, không chỉ 20 như /api/state)
        with open(os.path.join(C, "DECISIONS.md"), "a", encoding="utf-8") as f:
            for i in range(25):
                f.write("| 2026-11-%02d | điều phối | need | việc cũ số %d | lý do %d | |\n" % (i + 1, i, i))
            f.write("| 2026-12-03 | izi-team | demo | team chọn đăng nhập bằng số điện thoại | nhanh | |\n")
        with open(os.path.join(C, "reports", "ghi-chu.md"), "w") as f:
            f.write("không phải báo cáo ngày\n")
        # mảng: chỉ hq_settings.py (không phụ thuộc mảng khác có hay không)
        cls.ext = ext = os.path.join(T, "ext")
        os.makedirs(ext)
        os.symlink(os.path.join(SCRIPTS, "hq_settings.py"), os.path.join(ext, "hq_settings.py"))
        # vỏ company.sh: ghi lệnh rồi chạy company.sh thật (cs-config.sh nạp theo thư mục của script thật)
        cls.calls = os.path.join(T, "calls.txt")
        cls.wrap = os.path.join(T, "company.sh")
        with open(cls.wrap, "w") as f:
            f.write('#!/bin/bash\necho "$*" >> "%s"\nexec bash "%s" "$@"\n' % (cls.calls, os.path.join(SCRIPTS, "company.sh")))
        cls.srv = hq.make_server(root, 0, os.path.join(T, "claude"), ext_dir=ext)
        cls.srv.hq.company_sh = cls.wrap
        cls.port = cls.srv.server_address[1]
        cls.token = cls.srv.hq.token
        threading.Thread(target=cls.srv.serve_forever, daemon=True).start()
        cls.mod = cls.srv.hq.ext("settings")

    @classmethod
    def tearDownClass(cls):
        cls.srv.shutdown()
        cls.srv.server_close()
        shutil.rmtree(cls.tmp, ignore_errors=True)

    # ----- trợ giúp
    def req(self, method, path, body=None, headers=None):
        c = http.client.HTTPConnection("127.0.0.1", self.port, timeout=30)
        h = {"Host": "127.0.0.1:%d" % self.port}
        h.update(headers or {})
        c.request(method, path, body=json.dumps(body, ensure_ascii=False).encode("utf-8") if body is not None else None, headers=h)
        r = c.getresponse()
        raw = r.read().decode("utf-8")
        c.close()
        for leak in (SECRET, AUD, REGEX_SECRET):
            self.assertNotIn(leak, raw, "lộ bí mật ở %s" % path)
        return r.status, raw

    def get(self, path):
        st, raw = self.req("GET", path)
        return st, json.loads(raw)

    def post(self, body):
        st, raw = self.req("POST", "/api/action", body, {"Content-Type": "application/json", "X-HQ-Token": self.token})
        return st, json.loads(raw)

    def calls_log(self):
        try:
            with open(self.calls) as f:
                return f.read().splitlines()
        except OSError:
            return []

    def hist(self, qs=""):
        st, d = self.get("/api/history" + ("?" + qs if qs else ""))
        self.assertEqual(st, 200, d)
        return d

    # ----- tab, nạp mảng
    def test_tabs(self):
        st, s = self.get("/api/state")
        self.assertEqual(st, 200)
        tabs = {t["id"]: t for t in s["tabs"]}
        self.assertEqual(tabs["history"], {"id": "history", "title": "Nhật ký", "order": 50})
        self.assertEqual(tabs["settings"], {"id": "settings", "title": "Cài đặt", "order": 60})
        self.assertEqual(s["ext_errors"], [])
        self.assertIsNotNone(self.mod)

    # ----- /api/config
    def test_config_items_and_masking(self):
        st, d = self.get("/api/config")
        self.assertEqual(st, 200)
        self.assertIsNone(d["schema_error"])
        it = {x["key"]: x for x in d["items"]}
        self.assertEqual([x["key"] for x in d["items"]][:3], ["TÊN", "TRACK", "THỊ TRƯỜNG"], "giữ thứ tự file")
        t = it["TRACK"]
        self.assertEqual((t["value"], t["comment"], t["editable"], t["type"], t["options"]),
                         ("sub, ads", "sub | ads | vn", True, "list", ["sub", "ads", "vn"]))
        self.assertEqual((it["MAX_BUILDS"]["min"], it["MAX_BUILDS"]["max"], it["MAX_BUILDS"]["comment"]), (1, 4, "số việc nặng cùng lúc"))
        self.assertEqual(it["CỔNG"]["always"], ["G5"])
        self.assertEqual(it["THỊ TRƯỜNG"]["comment"], "vn | global | both — cho marketing")
        # khoá chỉ đọc; khoá tên bí mật → •••
        self.assertFalse(it["TÊN"]["editable"])
        self.assertEqual((it["SECRETS"]["value"], it["SECRETS"]["editable"], it["SECRETS"]["secret"]), ("•••", False, True))
        self.assertEqual(it["HQ_ACCESS_AUD"]["value"], "•••")
        self.assertEqual(it["GHI_CHÚ"]["value"], "dán nhầm ••• vào đây", "giá trị trong file bí mật bị che")
        self.assertEqual((it["CHILD_MODEL"]["value"], it["CHILD_MODEL"]["comment"]), ("", "trống"))
        self.assertEqual(it["CHROME_PROFILE_DIR"]["value"], "Profile 9")
        # khoá sửa được mà CONFIG chưa có: hiện trống; khoá if_present (HR_TỐI_ĐA_TUẦN, BACKUP) chưa có thì không hiện
        self.assertTrue(it["KHI_RẢNH"]["missing"])
        self.assertIsNone(it["KHI_RẢNH"]["value"])
        self.assertTrue(it["KHI_RẢNH"]["editable"])
        self.assertNotIn("HR_TỐI_ĐA_TUẦN", it)
        self.assertNotIn("BACKUP", it)
        self.assertEqual(d["secrets_path"], self.sec)
        self.assertEqual(d["workspace"], "ws")
        self.assertEqual(set(d["cron"]), {"installed", "interval_min", "last_seen", "next_eta"})

    def test_schema_cached_by_mtime(self):
        self.get("/api/config")
        n = sum(1 for c in self.calls_log() if c == "config schema")
        self.get("/api/config")
        self.get("/api/config")
        self.assertEqual(sum(1 for c in self.calls_log() if c == "config schema"), n, "schema chỉ chạy lại khi script đổi")
        st = os.stat(self.wrap)
        os.utime(self.wrap, (st.st_atime, st.st_mtime + 5))
        self.get("/api/config")
        self.assertEqual(sum(1 for c in self.calls_log() if c == "config schema"), n + 1)

    def test_schema_error_read_only(self):
        bad = os.path.join(self.tmp, "bad.sh")
        with open(bad, "w") as f:
            f.write("#!/bin/bash\necho ok\n")
        h2 = hq.HQ(self.root, readonly=True, ext_dir=self.ext)
        h2.company_sh = bad
        code, d = self.mod.api_config(h2, {}, "/api/config")
        self.assertEqual(code, 200)
        self.assertIn("không trả JSON", d["schema_error"])
        self.assertTrue(all(not x["editable"] for x in d["items"]))

    # ----- hành động config (company.sh thật trên workspace tạm)
    def test_action_config(self):
        # chạy company.sh thật: CONFIG, DECISIONS, hq-actions.log đổi → khôi phục sau để các test Nhật ký đếm đúng
        C = os.path.join(self.root, "company")
        keep = {}
        for p in ("CONFIG.md", "DECISIONS.md", os.path.join("runs", "hq-actions.log")):
            with open(os.path.join(C, p), "rb") as f:
                keep[p] = f.read()
        try:
            self._action_config()
        finally:
            for p, b in keep.items():
                with open(os.path.join(C, p), "wb") as f:
                    f.write(b)

    def _action_config(self):
        cfg = os.path.join(self.root, "company", "CONFIG.md")
        st, r = self.post({"action": "config", "op": "set", "key": "MAX_JOB_HOURS", "value": 24})
        self.assertEqual(st, 200, r)
        self.assertTrue(r["ok"], r)
        self.assertIn("ĐÃ ĐỔI: MAX_JOB_HOURS = 24", r["output"])
        with open(cfg, encoding="utf-8") as f:
            self.assertIn("\nMAX_JOB_HOURS: 24\n", f.read())
        self.assertIn("config set MAX_JOB_HOURS 24", self.calls_log())
        with open(os.path.join(self.root, "company", "runs", "hq-actions.log"), encoding="utf-8") as f:
            last = f.read().splitlines()[-1]
        self.assertRegex(last, r" config set MAX_JOB_HOURS = 24 rc=0 nặng$")
        st, r = self.post({"action": "config", "op": "set", "key": "SECRETS", "value": "/tmp/x"})
        self.assertEqual((st, r["ok"], r["rc"]), (200, False, 2))
        self.assertIn("khoá không cho sửa", r["output"])
        st, r = self.post({"action": "config", "op": "set", "key": "MAX_BUILDS", "value": "9"})
        self.assertEqual((r["ok"], r["rc"]), (False, 1))
        self.assertIn("giá trị không hợp lệ cho MAX_BUILDS", r["output"])
        st, r = self.post({"action": "config", "op": "set", "key": "THỊ TRƯỜNG", "value": "both"})
        self.assertTrue(r["ok"])
        self.assertIn("KHÔNG ĐỔI", r["output"])
        for bad in ({"op": "set", "key": "A\nB", "value": "1"}, {"op": "set", "key": "TRACK", "value": "sub\nTÊN: x"},
                    {"op": "set", "key": "", "value": "1"}, {"op": "set", "key": "TRACK"}, {"op": "cron", "value": 4},
                    {"op": "cron", "value": 241}, {"op": "cron", "value": "x"}, {"op": "cron", "value": True},
                    {"op": "rm", "key": "TRACK"}, {"op": "set", "key": "TRACK", "value": "x" * 201}):
            st, r = self.post(dict(bad, action="config"))
            self.assertEqual(st, 400, (bad, r))

    def test_validate_config(self):
        v = self.mod.validate_config
        self.assertEqual(v({"op": "set", "key": " thị trường ", "value": " vn "})[0], ["config", "set", "thị trường", "vn"])
        self.assertEqual(v({"op": "set", "key": "MAX_BUILDS", "value": 3})[0], ["config", "set", "MAX_BUILDS", "3"])
        self.assertEqual(v({"op": "cron", "value": "30"}), (["config", "cron", "30"], "cron 30 phút"))
        with self.assertRaises(ValueError):
            v({"op": "set", "key": "-x", "value": "1"})

    # ----- /api/history
    def test_history_all_merged_sorted(self):
        d = self.hist("src=all&limit=500")
        srcs = {x["src"] for x in d["items"]}
        self.assertEqual(srcs, {"decisions", "actions", "log"})
        n_dec = sum(1 for x in d["items"] if x["src"] == "decisions")
        self.assertEqual(n_dec, 3 + 25 + 1, "mọi hàng DECISIONS (không chỉ 20)")
        self.assertEqual(d["total"], len(d["items"]))
        keys = [(x["date"] or "", x["time"] or "") for x in d["items"]]
        self.assertEqual(keys, sorted(keys, reverse=True), "mới nhất trước")
        self.assertEqual(d["items"][0]["src"], "actions")
        self.assertEqual(d["items"][0]["what"], "team demo test")
        self.assertEqual(d["facets"]["src"], {"decisions": 29, "actions": 3, "log": 5})

    def test_history_actions(self):
        d = self.hist("src=actions")
        it = d["items"]
        self.assertEqual(d["total"], 3, "dòng rác bị bỏ")
        self.assertEqual([x["date"] + " " + x["time"] for x in it], ["2026-12-03 11:30", "2026-12-03 10:01", "2026-12-02 09:00"])
        a = it[0]
        self.assertEqual((a["who"], a["remote"], a["rc"], a["heavy"], a["app"], a["action"]),
                         ("anh (từ xa)", "anh@vidu.test", 3, True, "demo", "team"))
        self.assertEqual(a["ts"], int(time.mktime(time.strptime("2026-12-03 11:30:00", "%Y-%m-%d %H:%M:%S"))))
        self.assertEqual((it[2]["what"], it[2]["heavy"], it[2]["remote"]), ("pause", False, None))

    def test_history_log(self):
        it = self.hist("src=log")["items"]
        by = {x["what"]: x for x in it}
        self.assertIn("lab-ads.scout RUNNING 45m, để yên", by, "bỏ tiền tố tick:")
        x = by["mở demo.build (/izi-team:team)"]
        self.assertEqual((x["time"], x["app"], x["who"]), ("23:14", "demo", "điều phối"))
        self.assertTrue(x["date"].endswith("-12-02"))
        y = by["anh nhắn demo.build qua Trụ sở"]
        self.assertEqual((y["date"], y["time"], y["who"], y["who_cat"]), (x["date"], "23:50", "anh", "anh"), "giờ không ngày → ngày của dòng trước")
        self.assertEqual(by["lab-ads.scout RUNNING 45m, để yên"]["app"], "lab-ads")
        self.assertIsNone(by["ghi chú không có giờ"]["time"])

    def test_history_log_year(self):
        from datetime import date
        it = self.mod.history_log(self.srv.hq, set(), today=date(2027, 1, 2))
        dates = [x["date"] for x in it]
        self.assertEqual(dates[0], "2026-12-01", "MM-DD sau hôm nay → năm trước")
        self.assertEqual(dates[1], "2026-12-02")

    def test_history_filters(self):
        d = self.hist("src=decisions&who=ceo")
        self.assertEqual(d["total"], 1)
        self.assertEqual(d["items"][0]["code"], "D-14")
        self.assertEqual(self.hist("src=decisions&who=dieuphoi")["total"], 26)
        self.assertEqual(self.hist("src=decisions&who=team")["total"], 1)
        self.assertEqual(self.hist("src=decisions&who=" + "%C4%91i%E1%BB%81u%20ph%E1%BB%91i")["total"], 26, "nhận cả 'điều phối'")
        anh = self.hist("who=anh&limit=500")
        self.assertTrue(anh["items"] and all(x["who_cat"] == "anh" for x in anh["items"]))
        self.assertEqual({x["src"] for x in anh["items"]}, {"decisions", "actions", "log"})
        # tìm bỏ dấu, không phân biệt hoa thường
        q = self.hist("q=DANG%20NHAP")
        self.assertEqual(q["total"], 2, [x["what"] for x in q["items"]])
        # app
        need = self.hist("app=need&limit=500")
        self.assertEqual(need["total"], 25)
        self.assertTrue(all(x["app"] == "need" for x in need["items"]))
        self.assertGreaterEqual(need["facets"]["app"]["demo"], 3, "facet app tính khi bỏ lọc app")
        # khoảng ngày
        r = self.hist("src=decisions&from=2026-11-10&to=2026-11-12")
        self.assertEqual([x["date"] for x in r["items"]], ["2026-11-12", "2026-11-11", "2026-11-10"])
        self.assertEqual(self.hist("src=all&from=2026-12-03&limit=500")["total"], 1 + 2)
        st, e = self.get("/api/history?src=xyz")
        self.assertEqual(st, 400)

    def test_history_paging(self):
        full = self.hist("src=decisions&limit=500")["items"]
        p1 = self.hist("src=decisions&limit=10&offset=0")
        p2 = self.hist("src=decisions&limit=10&offset=10")
        self.assertEqual((p1["total"], p1["limit"], p2["offset"]), (29, 10, 10))
        self.assertEqual(p1["items"] + p2["items"], full[:20])
        self.assertEqual(self.hist("src=decisions&offset=1000")["items"], [])
        self.assertEqual(self.hist("limit=abc")["limit"], 100)
        self.assertEqual(self.hist("limit=99999")["limit"], 500)

    def test_history_masks_secret(self):
        d = self.hist("src=decisions&app=demo")
        what = [x["why"] for x in d["items"] if x["what"] == "build demo"]
        self.assertEqual(len(what), 1)
        self.assertIn("•••", what[0])

    # ----- /api/reports
    def test_reports(self):
        st, d = self.get("/api/reports")
        self.assertEqual(st, 200)
        self.assertEqual(d, {"dates": ["2026-12-02", "2026-12-01"]})


if __name__ == "__main__":
    unittest.main(verbosity=1)

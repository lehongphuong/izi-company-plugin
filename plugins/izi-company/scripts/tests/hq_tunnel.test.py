#!/usr/bin/env python3
"""Kiểm thử hq_tunnel.py với API Cloudflare giả (IZI_CF_API). Chạy: python3 plugins/izi-company/scripts/tests/hq_tunnel.test.py"""
import importlib.util
import io
import json
import os
import re
import shutil
import tempfile
import threading
import unittest
from contextlib import redirect_stdout
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("hq_tunnel", os.path.join(os.path.dirname(HERE), "hq_tunnel.py"))
ht = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ht)

ACC = "a" * 32
TOK = "cf-test-token-xyz"


class World:
    def reset(self, org=True):
        self.org = org
        self.zones = [{"id": "z1", "name": "example.com"}]
        self.tunnels, self.idps, self.apps, self.policies, self.dns, self.configs = [], [], [], {}, [], {}
        self.calls = []
        self.n = 0

    def nid(self):
        self.n += 1
        return "id%d" % self.n


W = World()


class FakeCF(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def reply(self, result, ok=True, code=200, errors=None):
        b = json.dumps({"success": ok, "result": result, "errors": errors or []}).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def handle_any(self):
        if self.headers.get("Authorization") != "Bearer " + TOK:
            return self.reply(None, False, 403, [{"code": 10000, "message": "Authentication error"}])
        n = int(self.headers.get("Content-Length") or 0)
        body = json.loads(self.rfile.read(n)) if n else None
        path, _, q = self.path.partition("?")
        qs = dict(x.split("=", 1) for x in q.split("&") if "=" in x)
        W.calls.append((self.command, path))
        A = "/accounts/%s" % ACC
        m = self.command
        if path == "/zones":
            return self.reply([z for z in W.zones if z["name"] == qs.get("name")])
        if path == A + "/access/organizations":
            return self.reply({"auth_domain": "team.cloudflareaccess.com"}) if W.org else \
                self.reply(None, False, 403, [{"code": 10000, "message": "Authentication error"}])
        if path == A + "/access/identity_providers":
            if m == "POST":
                W.idps.append(dict(body, id=W.nid()))
                return self.reply(W.idps[-1])
            return self.reply(W.idps)
        if path == A + "/access/apps":
            if m == "POST":
                W.apps.append(dict(body, id=W.nid(), aud="aud-" + str(W.n)))
                return self.reply(W.apps[-1])
            return self.reply(W.apps)
        mm = re.match(r"^%s/access/apps/([^/]+)(/policies(?:/([^/]+))?)?$" % A, path)
        if mm:
            aid, pol, pid = mm.groups()
            app = [a for a in W.apps if a["id"] == aid][0]
            if not pol:
                app.update(body)
                return self.reply(app)
            ps = W.policies.setdefault(aid, [])
            if m == "GET":
                return self.reply(ps)
            if m == "POST":
                ps.append(dict(body, id=W.nid()))
                return self.reply(ps[-1])
            [p for p in ps if p["id"] == pid][0].update(body)
            return self.reply({})
        if path == A + "/cfd_tunnel":
            if m == "POST":
                W.tunnels.append(dict(body, id=W.nid()))
                return self.reply(W.tunnels[-1])
            return self.reply([t for t in W.tunnels if t["name"] == qs.get("name")])
        mm = re.match(r"^%s/cfd_tunnel/([^/]+)/(configurations|token)$" % A, path)
        if mm:
            if mm.group(2) == "token":
                return self.reply("TUNNEL-TOKEN-" + mm.group(1))
            W.configs[mm.group(1)] = body
            return self.reply({})
        mm = re.match(r"^/zones/z1/dns_records(?:/([^/]+))?$", path)
        if mm:
            if m == "GET":
                return self.reply([r for r in W.dns if r["name"] == qs.get("name")])
            if m == "POST":
                W.dns.append(dict(body, id=W.nid()))
                return self.reply(W.dns[-1])
            [r for r in W.dns if r["id"] == mm.group(1)][0].update(body)
            return self.reply({})
        return self.reply(None, False, 404, [{"code": 7000, "message": "no route " + path}])

    do_GET = do_POST = do_PUT = handle_any


class TunnelTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.srv = ThreadingHTTPServer(("127.0.0.1", 0), FakeCF)
        threading.Thread(target=cls.srv.serve_forever, daemon=True).start()
        ht.API = "http://127.0.0.1:%d" % cls.srv.server_address[1]
        os.environ["CF_API_TOKEN"] = TOK
        os.environ["CF_ACCOUNT_ID"] = ACC

    @classmethod
    def tearDownClass(cls):
        cls.srv.shutdown()
        cls.srv.server_close()

    def setUp(self):
        W.reset()
        self.tmp = tempfile.mkdtemp(prefix="hqtun-")
        self.cfg = os.path.join(self.tmp, "CONFIG.md")
        with open(self.cfg, "w") as f:
            f.write("TÊN: X\nHQ_PORT: 7711                 (cổng)\n")

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def run_cmd(self, *args):
        out = io.StringIO()
        with redirect_stdout(out):
            rc = ht.main(list(args))
        return rc, out.getvalue()

    def setup_cmd(self, emails="Boss@Example.com"):
        return self.run_cmd("setup", "--config", self.cfg, "--host", "hq.example.com", "--emails", emails,
                            "--port", "7710", "--name", "izi-hq-ws")

    def test_setup_creates_all_and_is_idempotent(self):
        rc, out = self.setup_cmd()
        self.assertEqual(rc, 0, out)
        self.assertIn("XONG CLOUDFLARE: https://hq.example.com/", out)
        self.assertNotIn(TOK, out)
        self.assertEqual(len(W.apps), 1)
        app = W.apps[0]
        self.assertEqual(app["domain"], "hq.example.com")
        self.assertEqual(app["allowed_idps"], [W.idps[0]["id"]])
        self.assertEqual(W.idps[0]["type"], "onetimepin")
        pol = W.policies[app["id"]][0]
        self.assertEqual(pol["include"], [{"email": {"email": "boss@example.com"}}])
        self.assertEqual(pol["decision"], "allow")
        tid = W.tunnels[0]["id"]
        ing = W.configs[tid]["config"]["ingress"]
        self.assertEqual(ing[0], {"hostname": "hq.example.com", "service": "http://127.0.0.1:7710"})
        self.assertEqual(ing[-1], {"service": "http_status:404"})
        self.assertEqual(W.dns[0]["content"], tid + ".cfargotunnel.com")
        self.assertTrue(W.dns[0]["proxied"])
        # Access dựng xong TRƯỚC khi trỏ DNS
        order = [c for c in W.calls if c[0] == "POST"]
        self.assertLess(order.index(("POST", "/accounts/%s/access/apps" % ACC)), order.index(("POST", "/zones/z1/dns_records")))
        with open(self.cfg) as f:
            c = f.read()
        self.assertIn("HQ_PUBLIC_HOST: hq.example.com\n", c)
        self.assertIn("HQ_ALLOW_EMAIL: boss@example.com\n", c)
        self.assertIn("HQ_ACCESS_AUD: %s\n" % app["aud"], c)
        self.assertIn("HQ_ACCESS_TEAM: team.cloudflareaccess.com\n", c)
        self.assertIn("HQ_PORT: 7710                 (cổng)\n", c)
        # chạy lại: không tạo trùng, đổi email thì cập nhật policy
        rc, out = self.setup_cmd("a@x.com, b@y.com")
        self.assertEqual(rc, 0, out)
        self.assertEqual((len(W.apps), len(W.tunnels), len(W.dns), len(W.idps), len(W.policies[app["id"]])), (1, 1, 1, 1, 1))
        self.assertEqual(len(W.policies[app["id"]][0]["include"]), 2)

    def test_token(self):
        self.setup_cmd()
        rc, out = self.run_cmd("token", "--name", "izi-hq-ws")
        self.assertEqual((rc, out), (0, "TUNNEL-TOKEN-%s\n" % W.tunnels[0]["id"]))
        rc, out = self.run_cmd("token", "--name", "khong-co")
        self.assertEqual(rc, 2)

    def test_no_zero_trust_is_manual(self):
        W.reset(org=False)
        rc, out = self.setup_cmd()
        self.assertEqual(rc, 3)
        self.assertIn("TAY", out)
        self.assertEqual((W.tunnels, W.dns, W.apps), ([], [], []))

    def test_dns_conflict_not_overwritten(self):
        W.dns.append({"id": "r1", "type": "A", "name": "hq.example.com", "content": "1.2.3.4"})
        rc, out = self.setup_cmd()
        self.assertEqual(rc, 3)
        self.assertIn("không ghi đè", out)
        self.assertEqual(W.dns[0]["content"], "1.2.3.4")

    def test_bad_args(self):
        self.assertEqual(self.run_cmd("setup", "--config", self.cfg, "--host", "hq", "--emails", "a@b.co", "--name", "n")[0], 2)
        self.assertEqual(self.run_cmd("setup", "--config", self.cfg, "--host", "hq.example.com", "--emails", "x", "--name", "n")[0], 2)
        self.assertEqual(self.run_cmd("setup", "--config", self.cfg, "--host", "hq.example.com", "--emails", "a@b.co", "--name", "A B")[0], 2)
        os.environ["CF_API_TOKEN"] = "sai"
        try:
            rc, out = self.setup_cmd()
            self.assertEqual(rc, 4)
        finally:
            os.environ["CF_API_TOKEN"] = TOK


if __name__ == "__main__":
    unittest.main(verbosity=2)

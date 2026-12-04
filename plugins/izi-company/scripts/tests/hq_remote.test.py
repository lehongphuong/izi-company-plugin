#!/usr/bin/env python3
"""Kiểm thử truy cập từ xa của hq.py (Cloudflare Access): JWT RS256 thật ký bằng openssl, khoá công khai phục vụ
qua file:// (IZI_HQ_CERTS_URL). Chạy: python3 plugins/izi-company/scripts/tests/hq_remote.test.py   (SPEC §8)"""
import base64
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
HQ_PY = os.path.join(os.path.dirname(HERE), "hq.py")
spec = importlib.util.spec_from_file_location("hq", HQ_PY)
hq = importlib.util.module_from_spec(spec)
spec.loader.exec_module(hq)

HOST = "hq.example.test"
TEAM = "izitest.cloudflareaccess.com"
AUD = "aud-tag-0123456789abcdef"
EMAIL = "boss@example.test"


def b64u(b):
    return base64.urlsafe_b64encode(b).rstrip(b"=").decode("ascii")


def have_openssl():
    return shutil.which("openssl") is not None


@unittest.skipUnless(have_openssl(), "cần openssl để tạo khoá RSA thử")
class RemoteTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp(prefix="hqremote-")
        T = cls.tmp
        cls.key = os.path.join(T, "k.pem")
        cls.key2 = os.path.join(T, "k2.pem")
        for k in (cls.key, cls.key2):
            subprocess.run(["openssl", "genrsa", "-out", k, "2048"], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        mod = subprocess.run(["openssl", "rsa", "-in", cls.key, "-noout", "-modulus"], check=True, stdout=subprocess.PIPE).stdout
        n = int(mod.decode().strip().split("=", 1)[1], 16)
        certs = os.path.join(T, "certs.json")
        with open(certs, "w") as f:
            json.dump({"keys": [{"kty": "RSA", "kid": "kid1", "alg": "RS256",
                                 "n": b64u(n.to_bytes((n.bit_length() + 7) // 8, "big")), "e": b64u((65537).to_bytes(3, "big"))}]}, f)
        os.environ["IZI_HQ_CERTS_URL"] = "file://" + certs

        cls.root = root = os.path.join(T, "ws")
        os.makedirs(os.path.join(root, "company", ".jobs"))
        with open(os.path.join(root, "company", "CONFIG.md"), "w") as f:
            f.write("TÊN: Thử từ xa\nSECRETS: %s/none.env\nHQ_PUBLIC_HOST: %s   (ghi chú)\nHQ_ALLOW_EMAIL: %s, other@example.test\n"
                    "HQ_ACCESS_AUD: %s\nHQ_ACCESS_TEAM: %s\n" % (T, HOST, EMAIL.upper(), AUD, TEAM))
        fake = os.path.join(T, "company.sh")
        cls.calls = os.path.join(T, "calls.log")
        with open(fake, "w") as f:
            f.write('#!/bin/bash\nprintf "%%s\\n" "$*" >> "%s"\necho "ok $1"\n' % cls.calls)
        os.environ["IZI_COMPANY_SH"] = fake
        cls.srv = hq.make_server(root, 0, os.path.join(T, "claude"))
        cls.port = cls.srv.server_address[1]
        threading.Thread(target=cls.srv.serve_forever, daemon=True).start()
        cls.token = cls.srv.hq.token

    @classmethod
    def tearDownClass(cls):
        cls.srv.shutdown()
        cls.srv.server_close()
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def jwt(self, key=None, kid="kid1", alg="RS256", **over):
        now = int(time.time())
        body = {"aud": [AUD], "email": EMAIL, "exp": now + 600, "iat": now, "nbf": now, "iss": "https://" + TEAM, "sub": "x"}
        body.update(over)
        body = {k: v for k, v in body.items() if v is not None}
        si = b64u(json.dumps({"alg": alg, "kid": kid, "typ": "JWT"}).encode()) + "." + b64u(json.dumps(body).encode())
        sig = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key or self.key], input=si.encode(),
                             check=True, stdout=subprocess.PIPE).stdout
        return si + "." + b64u(sig)

    def req(self, method, path, host=HOST, jwt=None, cookie=None, body=None, origin=None, token=True):
        c = http.client.HTTPConnection("127.0.0.1", self.port, timeout=10)
        h = {"Host": host}
        if jwt:
            h["Cf-Access-Jwt-Assertion"] = jwt
        if cookie:
            h["Cookie"] = cookie
        data = None
        if body is not None:
            data = json.dumps(body).encode()
            h["Content-Type"] = "application/json"
            if token:
                h["X-HQ-Token"] = self.token
            if origin:
                h["Origin"] = origin
        c.request(method, path, body=data, headers=h)
        r = c.getresponse()
        raw = r.read().decode("utf-8")
        c.close()
        return r.status, raw

    # ----- RSA thuần Python
    def test_rsa_verify(self):
        mod = subprocess.run(["openssl", "rsa", "-in", self.key, "-noout", "-modulus"], stdout=subprocess.PIPE).stdout
        n = int(mod.decode().strip().split("=", 1)[1], 16)
        sig = subprocess.run(["openssl", "dgst", "-sha256", "-sign", self.key], input=b"abc", stdout=subprocess.PIPE).stdout
        self.assertTrue(hq.rsa_verify_sha256(n, 65537, sig, b"abc"))
        self.assertFalse(hq.rsa_verify_sha256(n, 65537, sig, b"abd"))
        self.assertFalse(hq.rsa_verify_sha256(n, 65537, sig[:-1] + bytes([sig[-1] ^ 1]), b"abc"))

    # ----- cục bộ không đổi
    def test_local_unchanged(self):
        st, raw = self.req("GET", "/api/ping", host="127.0.0.1:%d" % self.port)
        self.assertEqual(st, 200)
        self.assertNotIn("remote", json.loads(raw))

    # ----- từ xa
    def test_remote_ok(self):
        st, raw = self.req("GET", "/api/ping", jwt=self.jwt())
        self.assertEqual(st, 200, raw)
        self.assertEqual(json.loads(raw)["remote"], EMAIL)
        st, raw = self.req("GET", "/api/ping", host=HOST + ":443", cookie="a=b; CF_Authorization=" + self.jwt())
        self.assertEqual(st, 200, raw)

    def test_remote_denied(self):
        cases = {
            "không JWT": None,
            "JWT rác": "a.b.c",
            "khoá lạ": self.jwt(key=self.key2),
            "kid lạ": self.jwt(kid="nope"),
            "alg none": self.jwt(alg="none"),
            "hết hạn": self.jwt(exp=int(time.time()) - 120),
            "sai aud": self.jwt(aud=["khac"]),
            "sai iss": self.jwt(iss="https://evil.cloudflareaccess.com"),
            "email lạ": self.jwt(email="stranger@example.test"),
        }
        for name, tok in cases.items():
            st, raw = self.req("GET", "/api/state", jwt=tok)
            self.assertEqual(st, 403, name)
            self.assertIn("từ xa", json.loads(raw)["error"], name)
        st, _ = self.req("GET", "/api/ping", host="evil.example.test", jwt=self.jwt())
        self.assertEqual(st, 403)

    def test_remote_page_and_action(self):
        st, raw = self.req("GET", "/", jwt=self.jwt())
        self.assertEqual(st, 200)
        self.assertIn('<meta name="hq-remote" content="%s">' % EMAIL, raw)
        self.assertNotIn("__HQ_REMOTE__", raw)
        st, raw = self.req("GET", "/", host="127.0.0.1:%d" % self.port)
        self.assertIn('<meta name="hq-remote" content="">', raw)
        open(self.calls, "w").close()
        ok = {"action": "pause"}
        st, raw = self.req("POST", "/api/action", jwt=self.jwt(), body=ok)                     # thiếu Origin
        self.assertEqual(st, 403)
        st, raw = self.req("POST", "/api/action", jwt=self.jwt(), body=ok, origin="http://127.0.0.1:%d" % self.port)
        self.assertEqual(st, 403)
        st, raw = self.req("POST", "/api/action", jwt=self.jwt(), body=ok, origin="https://" + HOST, token=False)
        self.assertEqual(st, 403)
        st, raw = self.req("POST", "/api/action", jwt=self.jwt(), body=ok, origin="https://" + HOST)
        self.assertEqual(st, 200, raw)
        with open(self.calls) as f:
            self.assertEqual(f.read().strip(), "pause anh (từ xa)")
        with open(os.path.join(self.root, "company", "runs", "hq-actions.log")) as f:
            self.assertIn("từ xa: " + EMAIL, f.read())

    def test_unconfigured_fails_closed(self):
        h = hq.HQ(self.root, port=1, claude_dir=self.tmp)
        cfg = os.path.join(self.root, "company", "CONFIG.md")
        with open(cfg) as f:
            s = f.read()
        try:
            with open(cfg, "w") as f:
                f.write(s.replace("HQ_ACCESS_AUD: " + AUD, "HQ_ACCESS_AUD:"))
            self.assertEqual(h.remote_cfg()[2], "")
            st, raw = self.req("GET", "/api/ping", jwt=self.jwt())
            self.assertEqual(st, 403)
            self.assertIn("chưa cấu hình", json.loads(raw)["error"])
        finally:
            with open(cfg, "w") as f:
                f.write(s)


if __name__ == "__main__":
    unittest.main(verbosity=2)

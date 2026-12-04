#!/usr/bin/env python3
"""izi-company — dựng đường vào Trụ sở từ xa trên Cloudflare (Tunnel + DNS + Access), chỉ dùng API, stdlib.

  CF_API_TOKEN=… CF_ACCOUNT_ID=… hq_tunnel.py setup --config company/CONFIG.md --host hq.example.com \
        --emails a@x.com,b@y.com --port 7710 --name izi-hq-company1
  CF_API_TOKEN=… CF_ACCOUNT_ID=… hq_tunnel.py token --name izi-hq-company1      in token chạy cloudflared (chỉ stdout)
  hq_tunnel.py check --host hq.example.com                                       Access có đang chặn người lạ không

Thứ tự `setup` cố ý "đóng trước, mở sau": Access (cửa đăng nhập) có rồi mới trỏ DNS về đường hầm, nên không có lúc
nào Trụ sở lộ ra mạng mà không có cửa. hq.py còn tự xác minh JWT Access (hai lớp).
Không bao giờ in token. Mã thoát: 0 xong · 2 sai tham số/thiếu khoá · 3 cần anh làm tay trên dashboard · 4 lỗi API.
"""
import argparse
import json
import os
import re
import sys
import urllib.error
import urllib.request

API = os.environ.get("IZI_CF_API") or "https://api.cloudflare.com/client/v4"
APP_NAME = "Trụ sở izi-company"
POLICY_NAME = "Chủ công ty"


class CFError(Exception):
    def __init__(self, msg, code=4):
        super().__init__(msg)
        self.code = code


def cf(method, path, body=None):
    tok = os.environ.get("CF_API_TOKEN", "")
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(API + path, data=data, method=method,
                                 headers={"Authorization": "Bearer " + tok, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            d = json.loads(r.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        try:
            d = json.loads(e.read().decode("utf-8"))
        except Exception:
            raise CFError("%s %s → HTTP %s" % (method, path.split("?")[0], e.code))
    except urllib.error.URLError as e:
        raise CFError("không gọi được Cloudflare: %s" % e.reason)
    if not d.get("success"):
        errs = "; ".join("%s %s" % (x.get("code"), x.get("message", "")) for x in d.get("errors") or []) or "không rõ"
        raise CFError("%s %s → %s" % (method, path.split("?")[0], errs))
    return d.get("result")


def say(msg):
    print(msg, flush=True)


def acc():
    a = os.environ.get("CF_ACCOUNT_ID", "")
    if not re.match(r"^[0-9a-f]{32}$", a):
        raise CFError("thiếu hoặc sai CLOUDFLARE_ACCOUNT_ID", 2)
    return "/accounts/" + a


def zone_for(host):
    parts = host.split(".")
    for i in range(len(parts) - 1):
        name = ".".join(parts[i:])
        r = cf("GET", "/zones?name=%s" % name)
        if r:
            return r[0]["id"], name
    raise CFError("tên miền của %s chưa có trên tài khoản Cloudflare này" % host, 3)


def find_tunnel(name):
    for t in cf("GET", acc() + "/cfd_tunnel?is_deleted=false&name=%s" % name) or []:
        if t.get("name") == name:
            return t
    return None


def team_domain():
    try:
        org = cf("GET", acc() + "/access/organizations")
    except CFError as e:
        raise CFError("chưa bật Cloudflare Zero Trust (hoặc token thiếu quyền Access: Organizations) — %s\n"
                      "TAY: vào https://one.dash.cloudflare.com → chọn tài khoản → đặt tên đội (team name) và chọn gói Free,"
                      " rồi chạy lại lệnh này" % e, 3)
    d = (org or {}).get("auth_domain") if isinstance(org, dict) else None
    if not d:
        raise CFError("Zero Trust chưa có tên đội (auth_domain) — TAY: đặt team name ở https://one.dash.cloudflare.com", 3)
    return d.lower()


def ensure_otp():
    for p in cf("GET", acc() + "/access/identity_providers") or []:
        if p.get("type") == "onetimepin":
            return p["id"]
    p = cf("POST", acc() + "/access/identity_providers", {"name": "Mã gửi qua email", "type": "onetimepin", "config": {}})
    say("  + đăng nhập bằng mã gửi qua email (One-time PIN)")
    return p["id"]


def ensure_access(host, emails, otp_id):
    app = None
    for a in cf("GET", acc() + "/access/apps") or []:
        if (a.get("domain") or "").lower().rstrip("/") == host:
            app = a
            break
    spec = {"name": APP_NAME, "domain": host, "type": "self_hosted", "session_duration": "24h",
            "allowed_idps": [otp_id], "auto_redirect_to_identity": True, "app_launcher_visible": False,
            "http_only_cookie_attribute": True, "same_site_cookie_attribute": "lax", "skip_interstitial": True}
    if app:
        app = cf("PUT", acc() + "/access/apps/%s" % app["id"], spec)
        say("  = ứng dụng Access cho %s (cập nhật)" % host)
    else:
        app = cf("POST", acc() + "/access/apps", spec)
        say("  + ứng dụng Access cho %s" % host)
    pol = {"name": POLICY_NAME, "decision": "allow", "precedence": 1,
           "include": [{"email": {"email": e}} for e in emails], "session_duration": "24h"}
    olds = cf("GET", acc() + "/access/apps/%s/policies" % app["id"]) or []
    mine = [p for p in olds if p.get("name") == POLICY_NAME]
    if mine:
        cf("PUT", acc() + "/access/apps/%s/policies/%s" % (app["id"], mine[0]["id"]), pol)
    else:
        cf("POST", acc() + "/access/apps/%s/policies" % app["id"], pol)
    say("  = chỉ cho: %s" % ", ".join(emails))
    if not app.get("aud"):
        raise CFError("Cloudflare không trả aud của ứng dụng Access")
    return app["aud"]


def ensure_tunnel(name, host, port):
    t = find_tunnel(name)
    if not t:
        t = cf("POST", acc() + "/cfd_tunnel", {"name": name, "config_src": "cloudflare"})
        say("  + đường hầm %s" % name)
    else:
        say("  = đường hầm %s" % name)
    cf("PUT", acc() + "/cfd_tunnel/%s/configurations" % t["id"],
       {"config": {"ingress": [{"hostname": host, "service": "http://127.0.0.1:%d" % port},
                               {"service": "http_status:404"}]}})
    say("  = %s → http://127.0.0.1:%d" % (host, port))
    return t["id"]


def ensure_dns(zone_id, host, tunnel_id):
    target = "%s.cfargotunnel.com" % tunnel_id
    recs = cf("GET", "/zones/%s/dns_records?name=%s" % (zone_id, host)) or []
    rec = {"type": "CNAME", "name": host, "content": target, "proxied": True, "ttl": 1, "comment": "izi-company Trụ sở"}
    if not recs:
        cf("POST", "/zones/%s/dns_records" % zone_id, rec)
        say("  + DNS %s → đường hầm" % host)
        return
    r = recs[0]
    if r.get("type") != "CNAME" or len(recs) > 1:
        raise CFError("%s đã có bản ghi DNS khác (%s) — không ghi đè; xoá hoặc chọn tên khác" % (host, r.get("type")), 3)
    if r.get("content") != target or not r.get("proxied"):
        if not (r.get("content") or "").endswith(".cfargotunnel.com"):
            raise CFError("%s đang trỏ tới %s — không ghi đè; xoá hoặc chọn tên khác" % (host, r.get("content")), 3)
        cf("PUT", "/zones/%s/dns_records/%s" % (zone_id, r["id"]), rec)
    say("  = DNS %s → đường hầm" % host)


def set_cfg(path, values):
    with open(path, encoding="utf-8") as f:
        lines = f.read().split("\n")
    for k, v in values.items():
        new = "%s: %s" % (k, v)
        for i, ln in enumerate(lines):
            if ln.startswith(k + ":"):
                m = re.search(r"\s{2,}\(.*$", ln)          # giữ ghi chú `   (…)` cuối dòng
                lines[i] = new + (m.group(0) if m else "")
                break
        else:
            while lines and lines[-1] == "":
                lines.pop()
            lines.append(new)
            lines.append("")
    tmp = path + ".tmp.%d" % os.getpid()
    with open(tmp, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    os.replace(tmp, path)


def check(host):
    """Gọi https://host/api/ping KHÔNG có đăng nhập: phải bị Access chặn (chuyển sang trang đăng nhập hoặc 401/403)."""
    class NoRedirect(urllib.request.HTTPRedirectHandler):
        def redirect_request(self, *a, **k):
            return None
    op = urllib.request.build_opener(NoRedirect)
    req = urllib.request.Request("https://%s/api/ping" % host, headers={"User-Agent": "Mozilla/5.0 (izi-company hq check)"})
    try:
        r = op.open(req, timeout=15)
        code, loc = r.status, ""
    except urllib.error.HTTPError as e:
        code, loc = e.code, e.headers.get("Location") or ""
    except Exception as e:
        return 1, "chưa vào được https://%s (%s) — DNS mới có thể mất vài phút" % (host, e.__class__.__name__)
    if code in (301, 302, 303, 307) and "cloudflareaccess.com" in loc:
        return 0, "Access đang chặn người lạ ✓ (chưa đăng nhập → trang nhập email)"
    if code in (401, 403):
        return 0, "Access đang chặn người lạ ✓ (HTTP %d)" % code
    if code == 200:
        return 2, "NGUY HIỂM: https://%s trả 200 khi chưa đăng nhập — Access chưa che; tắt đường hầm ngay" % host
    return 1, "https://%s trả HTTP %d (đường hầm chưa chạy hoặc Trụ sở tắt?)" % (host, code)


def main(argv=None):
    ap = argparse.ArgumentParser(description="Đường vào Trụ sở từ xa (Cloudflare)")
    ap.add_argument("cmd", choices=["setup", "token", "check"])
    ap.add_argument("--config")
    ap.add_argument("--host", default="")
    ap.add_argument("--emails", default="")
    ap.add_argument("--port", type=int, default=7710)
    ap.add_argument("--name", default="")
    a = ap.parse_args(argv)
    host = a.host.strip().lower()
    try:
        if a.cmd == "check":
            if not host:
                raise CFError("thiếu --host", 2)
            rc, msg = check(host)
            say(msg)
            return rc
        if not os.environ.get("CF_API_TOKEN"):
            raise CFError("thiếu CLOUDFLARE_API_TOKEN trong file bí mật", 2)
        if not re.match(r"^[a-z0-9][a-z0-9-]{0,62}$", a.name or ""):
            raise CFError("tên đường hầm sai: %r" % a.name, 2)
        if a.cmd == "token":
            t = find_tunnel(a.name)
            if not t:
                raise CFError("chưa có đường hầm %s — chạy setup trước" % a.name, 2)
            tok = cf("GET", acc() + "/cfd_tunnel/%s/token" % t["id"])
            sys.stdout.write(str(tok) + "\n")
            return 0
        # setup
        if not re.match(r"^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$", host):
            raise CFError("tên miền sai: %r" % a.host, 2)
        emails = [e for e in re.split(r"[,;\s]+", a.emails.lower()) if e]
        if not emails or not all(re.match(r"^[^@\s]+@[^@\s]+\.[^@\s]+$", e) for e in emails):
            raise CFError("cần ít nhất một email hợp lệ (--emails)", 2)
        if not (a.config and os.path.isfile(a.config)):
            raise CFError("thiếu --config company/CONFIG.md", 2)
        if not (1 <= a.port <= 65535):
            raise CFError("cổng sai", 2)
        say("Cloudflare: dựng đường vào %s" % host)
        zone_id, zname = zone_for(host)
        say("  = tên miền %s" % zname)
        team = team_domain()
        say("  = Zero Trust: %s" % team)
        otp = ensure_otp()
        aud = ensure_access(host, emails, otp)
        set_cfg(a.config, {"HQ_PUBLIC_HOST": host, "HQ_ALLOW_EMAIL": ",".join(emails),
                           "HQ_ACCESS_AUD": aud, "HQ_ACCESS_TEAM": team, "HQ_PORT": str(a.port)})
        say("  = CONFIG: HQ_PUBLIC_HOST, HQ_ALLOW_EMAIL, HQ_ACCESS_AUD, HQ_ACCESS_TEAM, HQ_PORT")
        tid = ensure_tunnel(a.name, host, a.port)
        ensure_dns(zone_id, host, tid)
        say("XONG CLOUDFLARE: https://%s/" % host)
        return 0
    except CFError as e:
        say("LỖI: %s" % e)
        return e.code


if __name__ == "__main__":
    sys.exit(main())

"""izi-company — mảng Cài đặt + Nhật ký của Trụ sở điều khiển (docs/hq/CONTROL-SPEC.md §6).

hq.py nạp file này (Registry) và gọi register(reg). Chỉ dùng tiện ích của HQ + stdlib.

GET  /api/config     cấu hình company/CONFIG.md: mỗi khoá giá trị + chú thích + có sửa được không (theo `company.sh config schema`,
                     cache theo mtime của company.sh và cs-config.sh — không chép luật ở đây); khoá có tên KEY|TOKEN|SECRET|
                     PASSWORD|AUD → •••; lịch tick (cron), đường dẫn file bí mật, tên workspace
GET  /api/history    DECISIONS.md (mọi hàng) + company/runs/hq-actions.log + Nhật ký STATE.md; lọc src/q/who/app/from/to, phân trang
GET  /api/reports    ngày có báo cáo (company/reports/YYYY-MM-DD.md), mới nhất trước
POST action `config` (nặng): op=set key value → `config set`, op=cron value → `config cron`
Tab: history (Nhật ký, 50), settings (Cài đặt, 60).
"""
import glob
import json
import os
import re
import threading
import time
import unicodedata
from datetime import date, timedelta

# Tên khoá CONFIG coi là bí mật khi hiện (lớp che thứ hai — giá trị trong file bí mật còn được Masker của hq.py che)
SECRET_NAME = re.compile(r"KEY|TOKEN|SECRET|PASSWORD|AUD")
KEY_LINE = re.compile(r"^([^\s#|>*`\-\[][^:]{0,59}):(.*)$")
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
CTRL_RE = re.compile(r"[\x00-\x1f\x7f-\x9f]")
SCHEMA_RETRY = 30          # giây: schema lỗi thì không chạy lại company.sh trước khoảng này
SOURCES = ("decisions", "actions", "log")
WHO_CATS = ("anh", "ceo", "dieuphoi", "team")
ACTIONS_MAX = 4 * 1024 * 1024

_schema = {"sig": None, "data": None, "err": None, "at": 0.0}
_schema_lock = threading.Lock()


def nfc(s):
    return unicodedata.normalize("NFC", s or "")


def fold(s):
    """So khớp không phân biệt hoa thường, bỏ dấu tiếng Việt."""
    s = unicodedata.normalize("NFD", str(s or "")).replace("đ", "d").replace("Đ", "D")
    return "".join(c for c in s if not unicodedata.combining(c)).casefold()


def read_text(path, limit=2 * 1024 * 1024):
    try:
        with open(path, "rb") as f:
            return f.read(limit).decode("utf-8", "replace")
    except OSError:
        return None


# ---------------------------------------------------------------- cấu hình
def _schema_sig(hq):
    real = os.path.realpath(hq.company_sh)
    out = []
    for p in (real, os.path.join(os.path.dirname(real), "cs-config.sh")):
        try:
            st = os.stat(p)
            out.append((p, st.st_mtime, st.st_size))
        except OSError:
            out.append((p, None, None))
    return tuple(out)


def schema(hq):
    """Bảng khoá sửa được (list dict) từ `company.sh config schema`, cache theo mtime script; lỗi → ([], lý do)."""
    sig = _schema_sig(hq)
    with _schema_lock:
        if _schema["sig"] == sig and (_schema["data"] is not None or time.time() - _schema["at"] < SCHEMA_RETRY):
            return _schema["data"] or [], _schema["err"]
    rc, out = hq.run_cs(["config", "schema"])
    data, err = None, None
    if rc != 0:
        err = "company.sh config schema lỗi (mã %s)" % rc
    else:
        try:
            s = (out or "").strip()
            d = json.loads(s[s.index("["):])
            if not isinstance(d, list) or not all(isinstance(x, dict) and isinstance(x.get("key"), str) for x in d):
                raise ValueError
            data = [dict(x, key=nfc(x["key"])) for x in d]
        except ValueError:
            err = "company.sh config schema không trả JSON (cs-config.sh thiếu hoặc cũ?)"
    with _schema_lock:
        _schema.update(sig=sig, data=data, err=err, at=time.time())
    return data or [], err


def parse_config(text):
    """Dòng `KHOÁ: giá trị   (chú thích)` → [{key, value, comment}] theo thứ tự file, mỗi khoá lấy dòng đầu tiên.
    Giá trị như cfg của company.sh: bỏ từ `\\s+(` tới cuối; giá trị bắt đầu bằng `(` = trống."""
    out, seen = [], set()
    for ln in (text or "").splitlines():
        m = KEY_LINE.match(ln)
        if not m:
            continue
        key = nfc(m.group(1))
        if key != key.strip() or key.upper() != key or not any(c.isalpha() for c in key) or key in seen:
            continue
        seen.add(key)
        rest = m.group(2).strip()
        if rest.startswith("("):
            value, comment = "", rest
        else:
            m2 = re.search(r"\s+\(", rest)
            value, comment = (rest[:m2.start()].strip(), rest[m2.end() - 1:].strip()) if m2 else (rest, "")
        if comment.startswith("(") and comment.endswith(")"):
            comment = comment[1:-1].strip()
        out.append({"key": key, "value": value, "comment": comment or None})
    return out


SCHEMA_FIELDS = ("type", "options", "min", "max", "unit", "min_items", "always", "if_present")


def api_config(hq, q, path):
    sch, err = schema(hq)
    by_key = {e["key"]: e for e in sch}
    items = []
    for it in parse_config(read_text(os.path.join(hq.C, "CONFIG.md"))):
        e = by_key.get(it["key"])
        secret = bool(SECRET_NAME.search(it["key"]))
        d = {"key": it["key"], "value": ("•••" if secret and it["value"] else it["value"]), "comment": it["comment"],
             "editable": bool(e and e.get("editable", True)) and not secret, "secret": secret, "missing": False}
        for f in SCHEMA_FIELDS:
            d[f] = e.get(f) if e else None
        items.append(d)
    have = {it["key"] for it in items}
    for e in sch:
        # khoá sửa được nhưng CONFIG chưa có (workspace cũ): hiện trống để anh đặt; khoá if_present thì chỉ hiện khi đã có
        if e["key"] in have or e.get("if_present"):
            continue
        d = {"key": e["key"], "value": None, "comment": None, "editable": bool(e.get("editable", True)), "secret": False,
             "missing": True}
        for f in SCHEMA_FIELDS:
            d[f] = e.get(f)
        items.append(d)
    sch_info = hq.schedule() or {}
    return 200, {"items": items,
                 "cron": {"installed": bool(sch_info.get("cron")), "interval_min": sch_info.get("interval_min"),
                          "last_seen": sch_info.get("last_seen"), "next_eta": sch_info.get("next_eta")},
                 "secrets_path": hq.secrets_path(), "workspace": os.path.basename(hq.root), "root": hq.root,
                 "schema_error": err}


def validate_config(body):
    if not isinstance(body, dict):
        raise ValueError("thân phải là JSON object")
    op = body.get("op")
    if op == "set":
        key, value = body.get("key"), body.get("value")
        if isinstance(value, (int, float)) and not isinstance(value, bool):
            value = str(int(value)) if float(value).is_integer() else str(value)
        if not isinstance(key, str) or not key.strip() or len(key) > 60 or CTRL_RE.search(key) or key.strip().startswith("-"):
            raise ValueError("khoá sai")
        if not isinstance(value, str) or len(value) > 200 or CTRL_RE.search(value):
            raise ValueError("giá trị sai (một dòng, ≤200 ký tự)")
        key, value = nfc(key).strip(), nfc(value).strip()
        return ["config", "set", key, value], "set %s = %s" % (key, value)
    if op == "cron":
        v = body.get("value")
        try:
            n = int(str(v).strip())
        except (TypeError, ValueError):
            raise ValueError("số phút sai")
        if isinstance(v, bool) or not 5 <= n <= 240:
            raise ValueError("số phút phải từ 5 tới 240")
        return ["config", "cron", str(n)], "cron %d phút" % n
    raise ValueError("op sai (set | cron)")


# ---------------------------------------------------------------- nhật ký
ANH_RE = re.compile(r"(^|[^\w])anh(?=$|[^\w])", re.I)


def who_cat(who):
    w = (who or "").strip()
    if w.lower().startswith("anh"):
        return "anh"
    if w.upper() == "CEO":
        return "ceo"
    if fold(w).startswith("dieu phoi"):
        return "dieuphoi"
    return "team"


def known_names(hq):
    names = set()
    try:
        names.update(a["slug"] for a in hq.apps() if a.get("slug"))
    except Exception:
        pass
    try:
        names.update(hq.labs())
    except Exception:
        pass
    names.add("company")
    return names


TOKEN_RE = re.compile(r"[a-z0-9][a-z0-9-]*")


def guess_app(text, names):
    for t in TOKEN_RE.findall(text or ""):
        if t in names:
            return t
    return None


def history_decisions(hq):
    out = []
    tables = hq.md_tables(os.path.join(hq.C, "DECISIONS.md")) or []
    i = 0
    for t in tables:
        hdr = t.get("header") or []
        if not hdr or hdr[0] != "Ngày":
            continue
        for r in t.get("rows") or []:
            v = [r.get(k) for k in hdr] + [None] * 6
            d = (v[0] or "").strip()
            if not DATE_RE.match(d):
                continue
            code = (v[5] or "").strip()
            i += 1
            app = (v[2] or "").strip()
            out.append({"date": d, "time": None, "ts": None, "src": "decisions", "who": (v[1] or "").strip() or None,
                        "app": app if app and app != "-" else None, "what": v[3] or "", "why": v[4] or None,
                        "code": code if re.match(r"^D-\d+$", code) else None, "rc": None, "_i": i})
    return out


ACT_RE = re.compile(r"^(\d{4}-\d{2}-\d{2}) (\d{2}:\d{2}):(\d{2}) (\S+)(?: (.*?))? rc=(-?\d+)( nặng)?(?: từ xa: (.+))?\s*$")


def history_actions(hq, names):
    p = os.path.join(hq.C, "runs", "hq-actions.log")
    try:
        size = os.path.getsize(p)
        with open(p, "rb") as f:
            if size > ACTIONS_MAX:
                f.seek(size - ACTIONS_MAX)
                f.readline()
            text = f.read().decode("utf-8", "replace")
    except OSError:
        return []
    out = []
    for i, ln in enumerate(text.splitlines(), 1):
        m = ACT_RE.match(ln)
        if not m:
            continue
        d, hm, ss, action, summary, rc, heavy, remote = m.groups()
        try:
            ts = int(time.mktime(time.strptime("%s %s:%s" % (d, hm, ss), "%Y-%m-%d %H:%M:%S")))
        except (ValueError, OverflowError):
            ts = None
        summary = summary or ""
        out.append({"date": d, "time": hm, "ts": ts, "src": "actions", "who": "anh (từ xa)" if remote else "anh",
                    "app": guess_app(summary, names), "what": ("%s %s" % (action, summary)).strip(), "why": None,
                    "code": None, "rc": int(rc), "action": action, "heavy": bool(heavy), "remote": remote or None, "_i": i})
    return out


LOG_RE = re.compile(r"^(?:(\d{4})-)?(\d{1,2})-(\d{1,2})(?:\s+(\d{1,2}):(\d{2}))?\s+(.*)$")
LOG_TIME_RE = re.compile(r"^(\d{1,2}):(\d{2})\s+(.*)$")


def history_log(hq, names, today=None):
    text = read_text(os.path.join(hq.C, "STATE.md")) or ""
    today = today or date.today()
    out, on, cur_date, i = [], False, None, 0
    for ln in text.splitlines():
        if ln.startswith("## "):
            on = ln[3:].strip().startswith("Nhật ký")
            continue
        if not on or not ln.startswith("- "):
            continue
        s = ln[2:].strip()
        hm = None
        m = LOG_RE.match(s)
        if m:
            y, mo, dd, hh, mi, body = m.groups()
            try:
                if y:
                    dt = date(int(y), int(mo), int(dd))
                else:
                    # MM-DD không có năm: năm nay, trừ khi rơi vào tương lai (> mai) thì năm trước
                    dt = date(today.year, int(mo), int(dd))
                    if dt > today + timedelta(days=1):
                        dt = date(today.year - 1, int(mo), int(dd))
                cur_date = dt.isoformat()
                hm = "%02d:%s" % (int(hh), mi) if hh else None
                s = body
            except ValueError:
                pass
        else:
            m = LOG_TIME_RE.match(s)
            if m:
                hm, s = "%02d:%s" % (int(m.group(1)), m.group(2)), m.group(3)
        s = re.sub(r"^tick\s*[:·]\s*", "", s)
        i += 1
        ts = None
        if cur_date and hm:
            try:
                ts = int(time.mktime(time.strptime("%s %s" % (cur_date, hm), "%Y-%m-%d %H:%M")))
            except (ValueError, OverflowError):
                ts = None
        who = "anh" if ANH_RE.search(s) else "điều phối"
        out.append({"date": cur_date, "time": hm, "ts": ts, "src": "log", "who": who, "app": guess_app(s, names),
                    "what": s, "why": None, "code": None, "rc": None, "_i": i})
    return out


SRC_RANK = {"log": 0, "decisions": 1, "actions": 2}


def _int(v, default, lo, hi):
    try:
        n = int(v)
    except (TypeError, ValueError):
        return default
    return max(lo, min(hi, n))


def norm_who(v):
    v = fold(v).replace(" ", "")
    return {"anh": "anh", "ceo": "ceo", "dieuphoi": "dieuphoi", "team": "team"}.get(v)


def history(hq, q):
    src = q.get("src") or "all"
    if src not in SOURCES + ("all",):
        raise ValueError("src sai")
    names = known_names(hq)
    items = []
    if src in ("all", "decisions"):
        items += history_decisions(hq)
    if src in ("all", "actions"):
        items += history_actions(hq, names)
    if src in ("all", "log"):
        items += history_log(hq, names)
    for it in items:
        it["who_cat"] = who_cat(it["who"])
    qq = fold(q.get("q") or "").strip()
    who = norm_who(q.get("who")) if q.get("who") else None
    app = (q.get("app") or "").strip() or None
    d_from = q.get("from") if DATE_RE.match(q.get("from") or "") else None
    d_to = q.get("to") if DATE_RE.match(q.get("to") or "") else None

    def keep(it, skip=None):
        if qq and qq not in fold(" ".join(str(it.get(k) or "") for k in ("what", "why", "who", "app", "code"))):
            return False
        if skip != "who" and who and it["who_cat"] != who:
            return False
        if skip != "app" and app and it["app"] != app:
            return False
        if (d_from or d_to) and not it["date"]:
            return False
        if d_from and it["date"] < d_from:
            return False
        if d_to and it["date"] > d_to:
            return False
        return True

    rows = [it for it in items if keep(it)]
    rows.sort(key=lambda it: (it["date"] or "", it["time"] or "", SRC_RANK[it["src"]], it["_i"]), reverse=True)
    facets = {"src": {}, "who": {}, "app": {}}
    for it in rows:
        facets["src"][it["src"]] = facets["src"].get(it["src"], 0) + 1
    for it in items:
        if keep(it, "who"):
            facets["who"][it["who_cat"]] = facets["who"].get(it["who_cat"], 0) + 1
        if keep(it, "app") and it["app"]:
            facets["app"][it["app"]] = facets["app"].get(it["app"], 0) + 1
    limit = _int(q.get("limit"), 100, 1, 500)
    offset = _int(q.get("offset"), 0, 0, 10 ** 7)
    page = [{k: v for k, v in it.items() if k != "_i"} for it in rows[offset:offset + limit]]
    return {"total": len(rows), "offset": offset, "limit": limit, "items": page, "facets": facets}


def api_history(hq, q, path):
    try:
        return 200, history(hq, q)
    except ValueError as e:
        return 400, str(e)


def api_reports(hq, q, path):
    dates = []
    for p in glob.glob(os.path.join(hq.C, "reports", "*.md")):
        d = os.path.basename(p)[:-3]
        if DATE_RE.match(d) and os.path.isfile(p):
            dates.append(d)
    return 200, {"dates": sorted(dates, reverse=True)}


def register(reg):
    reg.get("/api/config", api_config)
    reg.get("/api/history", api_history)
    reg.get("/api/reports", api_reports)
    reg.action("config", validate_config, heavy=True)
    reg.tab("history", "Nhật ký", 50)
    reg.tab("settings", "Cài đặt", 60)

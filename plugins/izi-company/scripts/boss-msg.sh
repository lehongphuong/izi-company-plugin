#!/usr/bin/env bash
# izi-company boss-msg — PostToolUse (matcher *): giao lời nhắn "inject" của chủ công ty (gửi từ Trụ sở bằng
# `company.sh msg <việc> inject …`) vào ngữ cảnh của phiên team con đang chạy, qua `additionalContext`.
#   Nguồn: $IZI_J/$IZI_NAME.msgs (mỗi dòng {"id","ts","mode","text"}); đã giao ghi vào $IZI_J/$IZI_NAME.msgs.done.
#   Chỉ giao ở phiên chính (stdin không có agent_id/agent_type — xem docs/hq/SPIKE-hook.md); lời nhắn đã chờ
#   > 10 phút thì giao ở cả agent con (phiên chính có thể đang đợi agent con rất lâu).
# Không bao giờ chặn: luôn exit 0, không in gì trừ JSON giao lời nhắn.
# Tốc độ: hook bắn sau MỌI tool call của mọi phiên Claude Code có cài plugin, nên lọc bằng bash + một lần awk
# (vài ms) trước; python (~40 ms) chỉ chạy khi thật sự còn lời nhắn inject chưa giao.
[ "${IZI_COMPANY:-}" = 1 ] || exit 0
[ -n "${IZI_J:-}" ] && [ -n "${IZI_NAME:-}" ] || exit 0
BM_M="$IZI_J/$IZI_NAME.msgs"
[ -f "$BM_M" ] || exit 0
BM_D="$IZI_J/$IZI_NAME.msgs.done"; [ -f "$BM_D" ] || BM_D=/dev/null
# lọc nhanh: còn dòng mode=inject nào có id chưa nằm trong .done không (lọc thô; python mới là chỗ quyết)
awk 'function gid(s) { if (!match(s, /"id": *"[^"]*"/)) return ""; s = substr(s, RSTART, RLENGTH); sub(/^"id": *"/, "", s); sub(/"$/, "", s); return s }
  FILENAME == ARGV[1] { i = gid($0); if (i != "") done[i] = 1; next }
  /"mode": *"inject"/ { i = gid($0); if (i != "" && !(i in done)) { found = 1; exit } }
  END { exit !found }' "$BM_D" "$BM_M" 2>/dev/null || exit 0
command -v python3 >/dev/null 2>&1 || exit 0
export BM_M
read -r -d '' BM_PY <<'PY'
import sys, os, json, time
NOW = time.time()
WAIT_ANY = 600      # lời nhắn chờ quá 10 phút thì giao ở bất kỳ phiên nào
LOCK_STALE = 60     # khoá cũ hơn 60 giây coi như của hook đã chết
M = os.environ["BM_M"]; D = M + ".done"; L = M + ".lock"

def is_subagent(d):
    # spike 2026-12 (Claude Code 2.1.332): tool chạy trong agent con có thêm agent_id + agent_type;
    # session_id và transcript_path giống hệt phiên chính
    return bool(d.get("agent_id") or d.get("agent_type"))

def lines(p):
    out = []
    try:
        with open(p, "rb") as f:
            for raw in f:
                try: x = json.loads(raw.decode("utf-8", "replace"))
                except Exception: continue
                if isinstance(x, dict): out.append(x)
    except Exception: pass
    return out

def ts(m):
    try: return float(m.get("ts") or 0)
    except Exception: return 0.0

def pending(d):
    done = set(str(x.get("id")) for x in lines(D) if x.get("id"))
    ms = [m for m in lines(M) if m.get("mode") == "inject" and m.get("id") and str(m.get("text") or "").strip()
          and str(m.get("id")) not in done]
    if is_subagent(d):
        ms = [m for m in ms if NOW - ts(m) > WAIT_ANY]
    seen = set(); out = []
    for m in sorted(ms, key=ts):  # cũ trước; trùng id thì giữ dòng đầu
        if str(m["id"]) in seen: continue
        seen.add(str(m["id"])); out.append(m)
    return out

def lock():
    for _ in range(2):
        try:
            os.mkdir(L); return True
        except FileExistsError:
            try:
                if NOW - os.path.getmtime(L) > LOCK_STALE:
                    for n in os.listdir(L): os.remove(os.path.join(L, n))
                    os.rmdir(L); continue
            except Exception: pass
            return False
        except Exception:
            return False
    return False

def main():
    try: d = json.loads(sys.stdin.buffer.read().decode("utf-8", "replace") or "{}")
    except Exception: d = {}
    if not isinstance(d, dict): d = {}
    if not pending(d): return
    if not lock(): return   # hook khác đang giao; lần dùng công cụ kế tiếp sẽ thử lại
    try:
        ms = pending(d)     # đọc lại .done trong khoá để không giao trùng
        if not ms: return
        body = "\n".join("LỜI NHẮN CỦA CHỦ CÔNG TY (gửi qua Trụ sở lúc %s): %s"
                         % (time.strftime("%H:%M", time.localtime(ts(m) or NOW)), str(m.get("text")).strip()) for m in ms)
        body += ("\nÁp dụng ngay cho phần việc còn lại. Nếu bạn đang điều phối team: chuyển lời nhắn cho agent liên quan "
                 "khi giao việc tiếp, và ghi một dòng vào Nhật ký STATE của team: \"nhận lời nhắn của anh: <tóm tắt>\". "
                 "Nếu bạn là agent con: làm theo trong phạm vi việc của mình và nêu lời nhắn này trong báo cáo trả về.")
        out = {"hookSpecificOutput": {"hookEventName": "PostToolUse", "additionalContext": body}}
        sys.stdout.buffer.write(json.dumps(out, ensure_ascii=False).encode("utf-8")); sys.stdout.flush()
        who = (str(d.get("agent_type") or "") or "con") if is_subagent(d) else "chính"
        sid = str(d.get("session_id") or os.environ.get("IZI_SID") or "")
        rec = "".join(json.dumps({"id": m["id"], "ts": int(NOW), "agent": who, "sid": sid}, ensure_ascii=False) + "\n" for m in ms)
        fd = os.open(D, os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o644)
        try: os.write(fd, rec.encode("utf-8"))
        finally: os.close(fd)
    finally:
        try: os.rmdir(L)
        except Exception: pass

try: main()
except Exception: pass
PY
python3 -I -S -c "$BM_PY" 2>/dev/null
exit 0

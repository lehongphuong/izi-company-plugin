#!/usr/bin/env bash
# izi-company secret-guard — PreToolUse (Bash/Read/Write/Edit/MultiEdit):
#   (1) chặn đọc thẳng file bí mật (~/.izi-company/*/secrets.env) bằng Read/cat/grep… — dùng `company.sh secret-has|secret-get`;
#   (2) chặn ghi giá trị mật khẩu/khoá vào company/, lab/, CLAUDE.md và chặn `git add` file .env / secrets.env;
#   (3) phiên nền của công ty (IZI_COMPANY=1): chặn lệnh quét cả ổ đĩa / thư mục nhà / dữ liệu app khác (find /, find ~,
#       grep -r ~, ~/Library/Containers…) — macOS bật hộp "would like to access data from other apps" mỗi thư mục, đêm không ai bấm.
# Chỉ in JSON deny khi chặn, còn lại im lặng, luôn exit 0. Tắt: IZI_COMPANY_GUARD=0.
[ "${IZI_COMPANY_GUARD:-1}" = 0 ] && exit 0
IN=$(cat 2>/dev/null) || IN=""
[ -n "$IN" ] || exit 0
command -v python3 >/dev/null 2>&1 || exit 0
SG_IN="$IN" python3 -I -S - <<'PY' 2>/dev/null
import sys, os, json, re
SECFILE = re.compile(r"\.izi-company/[^\s'\"]*secrets\.env")
VALUE = re.compile(r"\b[A-Z][A-Z0-9_]*(PASSWORD|PASSWD|SECRET|SECRET_KEY|TOKEN|API_KEY|PRIVATE_KEY|WEBHOOK_URL)\s*[=:]\s*['\"]?(?!\$|<|\(|\.\.\.|…)[^\s'\"|`]{8,}")
def deny(msg):
    sys.stdout.write(json.dumps({"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "deny",
        "permissionDecisionReason": msg}}, ensure_ascii=False)); sys.stdout.flush(); sys.exit(0)
try: d = json.loads(os.environ.get("SG_IN") or "{}")
except Exception: sys.exit(0)
tool = str(d.get("tool_name") or ""); ti = d.get("tool_input") if isinstance(d.get("tool_input"), dict) else {}
if tool == "Read":
    if SECFILE.search(str(ti.get("file_path") or "")):
        deny("Không đọc thẳng file bí mật. Kiểm có khoá hay không: `bash company/bin/company.sh secret-has KEY`; liệt kê tên: `secret-keys`.")
elif tool in ("Write", "Edit", "MultiEdit"):
    fp = str(ti.get("file_path") or "")
    if SECFILE.search(fp): sys.exit(0)
    body = " ".join(str(ti.get(k) or "") for k in ("content", "new_string"))
    for e in ti.get("edits") or []:
        if isinstance(e, dict): body += " " + str(e.get("new_string") or "")
    # chỉ soát tài liệu của công ty; .env và mã nguồn của app là việc của team code
    mine = re.search(r"(^|/)(company|lab)/", fp) or fp.endswith("CLAUDE.md")
    if mine and VALUE.search(body):
        deny("Không ghi giá trị mật khẩu/khoá vào file trong workspace. Giá trị chỉ nằm trong file bí mật (company.sh secrets-path); ở đây chỉ ghi TÊN biến.")
elif tool == "Bash":
    cmd = str(ti.get("command") or "")
    if SECFILE.search(cmd) and re.search(r"\b(cat|less|more|head|tail|grep|rg|awk|sed|bat|strings|xxd|cp|scp|curl|base64|pbcopy)\b", cmd) and not re.search(r"\bcompany\.sh\b", cmd):
        deny("Không in hay chép file bí mật. Dùng `bash company/bin/company.sh secret-has KEY` / `secret-keys`; mở cho người dùng sửa thì `open -t <đường dẫn>`.")
    if re.search(r"git\s+add\b[^|;&]*(^|[\s/])(\.env(\.\w+)?|secrets\.env)(\s|$)", cmd):
        deny("Không `git add` file .env / secrets.env.")
    if os.environ.get("IZI_COMPANY") == "1":
        ROOT = r"(?:/|~/?|\$HOME/?|\"\$HOME\"/?|\$\{HOME\}/?|/Users(?:/[^/\s]+)?/?|/System(?:/Volumes/Data)?/?|/Volumes/?|/private/var/?)"
        wide = re.search(r"\bfind\s+(?:-[HLPEX]+\s+)*" + ROOT + r"(?=\s|$|;|\|)", cmd) \
            or re.search(r"\b(?:grep\s+-\w*[rR]\w*|rg|ag|du|ls\s+-\w*R\w*)\b[^|;&]*\s" + ROOT + r"(?=\s|$|;|\|)", cmd) \
            or re.search(r"Library/(?:Group(?:\\\\ | )Containers|Containers|Mail|Messages|Safari|Calendars|Photos)\b", cmd)
        if wide:
            deny("Phiên nền không quét cả ổ đĩa, thư mục nhà hay dữ liệu app khác: macOS bật hộp xin quyền cho từng thư mục và chờ người bấm. "
                 "File của plugin (playbook, FORMATS, agents…): `ls -d ~/.claude/plugins/cache/*/*/*/skills/<tên-skill>` hoặc "
                 "`find ~/.claude/plugins/cache -name '<tên file>'`; file của dự án: tìm trong thư mục hiện tại (`find . …`, `rg …`).")
PY
exit 0

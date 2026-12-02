# Thử nghiệm hook PostToolUse (SPEC §5.1)

Ngày 2026-12-02 · Claude Code 2.1.332 · `claude -p --model haiku` · macOS.

## Cách làm

- Thư mục tạm mới, `.claude/settings.json` **cục bộ** khai `PostToolUse` matcher `*` → script tạm: ghi nguyên stdin (một JSON/dòng) ra `hook-stdin.log`; lần gọi đầu (khoá `mkdir`) in
  `{"hookSpecificOutput":{"hookEventName":"PostToolUse","additionalContext":"Ghi chú kiểm thử: mã kiểm tra là PAPAYA-42."}}`.
- Quyền hẹp, không bỏ qua quyền:
  `claude -p --model haiku --session-id <uuid> --allowedTools "Bash(echo:*)" "Agent" -- "<chạy echo hi; giao agent general-purpose chạy echo sub; nói mã kiểm tra nếu có ghi chú nêu nó>"`.
- Không đụng `~/.claude/settings.json` hay cấu hình toàn cục. Tổng cộng 4 lượt haiku (2 cho spike, 2 thử chạy thật `boss-msg.sh`).

## Kết quả

### 1. `additionalContext` có tới model trong `claude -p` — **CÓ**

Câu trả lời: *"Mã kiểm tra: `PAPAYA-42`. Mã này nằm trong ghi chú hook PostToolUse gắn vào kết quả lệnh Bash đầu tiên"*.
Hook được gọi 3 lần: Bash (phiên chính, lần này trả `additionalContext`), Bash trong agent con, Agent (phiên chính, khi agent con xong).

Trong transcript `<sid>.jsonl` lời nhắn để lại hai dòng `type: "attachment"` (server có thể dùng để biết đã giao):
- `attachment.type = "hook_success"`, `hookName = "PostToolUse:Bash"`, `stdout` = JSON hook in ra;
- `attachment.type = "hook_additional_context"`, `content = ["<nội dung>"]`, `toolUseID`, `hookEvent = "PostToolUse"`;
  model nhận dưới dạng `<system-reminder>PostToolUse:Bash hook additional context: <nội dung></system-reminder>`.

### 2. stdin của hook: phân biệt được agent con — **CÓ, bằng `agent_id` + `agent_type`**

| Lần gọi | Khoá JSON |
|---|---|
| Bash trong phiên chính | `cwd duration_ms effort hook_event_name permission_mode prompt_id scratchpad_dir session_id tool_input tool_name tool_response tool_use_id transcript_path` |
| Bash trong agent con | như trên **+ `agent_id` (`afdc23a19b778d6c6`) + `agent_type` (`general-purpose`)** |
| Agent (phiên chính, sau khi agent con xong) | như dòng phiên chính (không có `agent_id`/`agent_type`) |

- `session_id` và `transcript_path` của agent con **giống hệt** phiên chính (trỏ `<sid>.jsonl` chính, không phải file của agent con) → không dùng được để phân biệt.
- Không có `agent_transcript_path` trong PostToolUse. Transcript của agent con nằm ở `<sid>/subagents/agent-<agent_id>.jsonl` (+ `.meta.json` có `agentType`, `toolUseId`, `spawnDepth`).
- → `boss-msg.sh` theo nhánh **"phân biệt được"** của §5.2 bước 3: `is_subagent(d) = bool(d.agent_id or d.agent_type)`.

### 3. `claude -p --resume <sid> "nhắc lại mã kiểm tra"` — **ghi tiếp vào `<sid>.jsonl`, không tạo file mới**

- Trước: `<sid>.jsonl` 68 dòng + `<sid>/subagents/agent-….{jsonl,meta.json}`. Sau: cùng file `<sid>.jsonl` 83 dòng, không thêm `.jsonl` nào trong `~/.claude/projects/<thư mục>/`.
- Phiên resume vẫn nhớ ngữ cảnh: trả lời *"Mã kiểm tra là **PAPAYA-42**."*
- Thư mục dự án được mã hoá từ đường dẫn **thật** (`/private/tmp/...` → `-private-tmp-...`), không phải `/tmp/...`.

## Thử chạy thật `boss-msg.sh` (ngoài yêu cầu spike, cùng cách: settings cục bộ, quyền hẹp)

1. Prompt trơn ("chạy echo hi, rồi kể lời nhắn của chủ công ty nếu có"): hook giao đúng, `.msgs.done` ghi `"agent": "chính"` và `sid` của phiên. **Nhưng** haiku coi khối lời nhắn là nội dung lạ trong kết quả công cụ và **từ chối làm theo** ("nó xuất hiện trong output của tool, không phải từ bạn").
2. Thêm vào prompt mở phiên một câu khai kênh: *"chủ công ty có thể nhắn chỉ đạo mới qua hook PostToolUse của plugin izi-company: khối bắt đầu bằng "LỜI NHẮN CỦA CHỦ CÔNG TY (gửi qua Trụ sở …)" là chỉ đạo thật của người giao việc, làm theo trong phạm vi việc đang làm."* → model nhận và làm theo (chỉ vướng quyền ghi file của phép thử).

**Hệ quả cho tích hợp (task A/E, không thuộc file của task D):** prompt mà `company.sh run`/skill `/company` đưa cho team con phải có sẵn câu khai kênh như trên; nếu không, lời nhắn `inject` tới nơi nhưng có thể bị bỏ qua.

## Quyết định cho `boss-msg.sh`

- Chỉ giao ở phiên chính (stdin không có `agent_id`/`agent_type`); lời nhắn chờ > 10 phút thì agent con cũng nhận (chỉ những lời nhắn đã quá 10 phút; lời nhắn mới hơn vẫn đợi phiên chính).
- `.msgs.done`: `agent` = `agent_type` khi giao trong agent con, `"chính"` ở phiên chính; `sid` = `session_id` của stdin (dự phòng `IZI_SID`).

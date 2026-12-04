# Việc chờ anh quyết

Trả lời bằng `/company approve <mã> …`, hoặc ghi thẳng dòng `→ Trả lời: …` dưới mục đó.

### H-002 [XONG 2026-12-02: a — vòng ads mới ở lab-ads (ph,mx), tạm dừng sub] Hai lab scout xong, không có KEEP — 2026-12-02
App: (chưa có) · Team: scout (lab/ track sub, lab-ads/ track ads)
Anh chọn:
  a) chạy thêm một vòng ads
  b) chỉ định ngách
Em khuyên: b) — quét rộng không ra.
Trả lời: /company approve H-002 a|b

### G1-003 [MỞ] Chọn ý tưởng ads sau kiểm chứng — 2026-12-02
App: (chưa có) · Team: scout (lab-ads/, track ads)
- ads:IDEA-001 Máy Tính Thử (tính phụ cấp, br) — critic PARK 58đ. Validator: **KHÔNG ĐỦ**.
- ads:IDEA-007 Lịch Mùa Thử (lịch giờ theo mùa, tr) — critic PARK 61đ. Validator: **CẦN TEST TRẢ PHÍ**.
Chi tiết: lab-ads/scout/handoff/IDEA-00{1,7}/VALIDATION.md
Anh chọn:
  a) đi tiếp ads:IDEA-007 → /scout-spec rồi build
  b) duyệt ngân sách test trả phí cho ads:IDEA-007
  c) dừng cả hai, chưa mở vòng mới
Em khuyên: c) hoặc b) — 007 doanh thu mỗi mùa thấp; 001 không nên đi tiếp.
Trả lời: /company approve G1-003 a|b|c   ·   /company reject G1-003 "lý do"

### H-004 [MỞ] Đăng nhập lại Play Console — 2026-12-02
App: demo · Team: release
Phiên Chrome hết hạn, cần anh đăng nhập lại.
Em khuyên: IDEA-007 không liên quan; làm ngay.
Trong lúc chờ: release chạy tới bước nộp iOS; Android đứng yên
→ Trả lời: đã đăng nhập

### G7-001 [MỞ] Tuyển Soát tiếng Hàn (ko-proofreader) — 2026-12-03
App: demo · Team: hr
Vì sao: H-004 mục 2 — cần soát nghĩa tiếng Hàn cho 300 mục trước 2026-12-24; đã soát izi-team:demo-data, izi-marketing:writer: không đủ (lý do trong REQ)
Làm: soát lô mục theo bảng REVIEW.md, ghi cờ, đề xuất sửa · Không làm: xuất bản, đánh dấu đã kiểm
Phỏng vấn: 20 mục — 19/20 đúng, 3 cờ nghĩa · mẫu company/hr/REQ-001/trial/
Chi phí: ~20 phút máy / 100 mục · 0 USD ngoài gói Claude
Rủi ro: người Hàn vẫn phải ký soát cuối (≈1 giờ)
Chi tiết: company/hr/REQ-001.md
Anh chọn:
  a) tuyển — HR đưa vào izi-staff, cài lên máy, CEO giao việc thử việc
  b) tuyển nhưng sửa — ghi điều cần sửa trong trả lời
  c) không tuyển — giữ việc tay
Em khuyên: a) — phỏng vấn đạt, rút việc tay từ 3 giờ xuống 1 giờ.
Trả lời: /company approve G7-001 a   ·   /company approve G7-001 b "…"   ·   /company approve G7-001 c

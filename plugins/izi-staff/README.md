# izi-staff — nhân viên agent của izi-company

Nhân viên là một agent + một skill làm **một vai cụ thể** mà các team có sẵn (izi-scout, izi-team, izi-marketing, ops/infra/brand) không làm: viết, biên tập, soát, nhập liệu, nghiên cứu…

## Ai tuyển
Bộ phận Nhân sự (HR) của izi-company (`/izi-company:hr`). Khi CEO gặp việc thiếu người làm, HR viết JD, phỏng vấn bản nháp trên một mẫu nhỏ, rồi đề xuất anh duyệt ở cổng **G7**. Anh duyệt xong, `company.sh hire REQ-<nnn>` đưa agent vào plugin này (nhánh `hr/REQ-<nnn>`, PR, merge), tăng patch version và cài lại trên máy.

## Cài
Cùng marketplace với izi-company (HR và `company.sh hire` tự cài/cập nhật):
```
/plugin marketplace add lehongphuong/izi-company-plugin
/plugin install izi-staff@izi-company
```
(Claude Code 2.1.275 trở lên cài một bước: `/plugin install izi-staff --marketplace lehongphuong/izi-company-plugin`.)

## Cách gọi
- CEO giao việc `<app>.<vai>` trong thư mục app: `/izi-staff:<vai> <tham số>` (vai đang làm được ghi ở `company/STAFF.md`).
- Kết quả: `apps/<slug>/handoff/STAFF-<vai>.md` (việc của app) hoặc `company/hr/out/STAFF-<vai>.md` (việc cấp công ty), dòng cuối phiên `KẾT QUẢ: …`.
- Nhân viên không bao giờ ghi rằng người viết hay người kiểm, không đánh dấu "đã kiểm" thay người, không chi tiền, không tạo danh tính mới.

## Đừng sửa tay
Thư mục này do HR ghi. Sửa tay sẽ bị lần tuyển/sửa kế tiếp ghi đè. Muốn đổi cách một nhân viên làm việc: `/izi-company:hr revise NV-<nnn> "<lý do>"`.

## Nhân viên hiện có
Xem [ROSTER.md](ROSTER.md).

| Vai | Tên | Lệnh |
|---|---|---|
| content-editor | Biên tập nội dung | `/izi-staff:content-editor [số mục \| lô <n>] [thử \| đủ \| phỏng vấn --out <dir>]` |

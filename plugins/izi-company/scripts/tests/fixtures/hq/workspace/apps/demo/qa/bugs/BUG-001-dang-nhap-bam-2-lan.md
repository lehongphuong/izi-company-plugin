---
id: BUG-001
title: "[Bug][Web][Đăng nhập] Bấm Đăng nhập 2 lần tạo 2 phiên"
type: bug
component: web
priority: high
status: in_progress
found_by: qa-web
found_at: 2026-12-02 09:10
assignee: dev
---

## Các bước tái hiện
1. [Web] Mở /login, nhập tài khoản admin
2. [Web] Bấm **Đăng nhập** hai lần thật nhanh

## Kết quả thực tế
Hai request POST /auth/login, hai phiên.

## Kết quả mong đợi
Nút khoá sau lần bấm đầu, chỉ một phiên.

## Bằng chứng
- ![form trước khi bấm](../evidence/BUG-001/01-form.png)
- qa/evidence/BUG-001/02-sau-khi-bam.png — 2 toast hiện ra
- evidence/BUG-001/khong-co-that.png — ảnh đã xoá
- ../../../../company/CONFIG.png — đường dẫn thoát ra ngoài, không được hiện

## Nhật ký
- 2026-12-02 09:10 qa-web: tạo
- 2026-12-02 09:40 dev: nhận

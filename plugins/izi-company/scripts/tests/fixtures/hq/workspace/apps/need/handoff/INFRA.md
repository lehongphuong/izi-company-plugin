# Hạ tầng production — need
Kiểm lần cuối: 2026-12-04 10:05 · INFRA: trang tĩnh https://need-legal.pages.dev · backend https://api.need.izisoft.app · vướng TAY: không

| Thứ | URL production | Nơi chạy | Deploy lại | Healthcheck | Ngày kiểm |
|---|---|---|---|---|---|
| Trang tĩnh: chính sách quyền riêng tư | https://need-legal.pages.dev/legal/privacy | Cloudflare Pages `need-legal` | `npx --yes wrangler@4 pages deploy infra/site --project-name need-legal` | `curl -fsS -o /dev/null -w '%{http_code}' <url>` = 200 | 2026-12-04 |
| Trang tĩnh: hỗ trợ | https://need-legal.pages.dev/support | như trên | như trên | như trên | 2026-12-04 |
| Backend API | https://api.need.izisoft.app | server `/srv/izi/need/`, docker compose | `bash infra/bin/srv.sh 'cd /srv/izi/need && docker compose up -d --build'` | `curl -fsS https://api.need.izisoft.app/health` | 2026-12-04 |
| Web admin | không cần | — | — | — | 2026-12-04 |

## Khoá public (không bí mật)
- RevenueCat public SDK key: (không có — track ads)

## Thiếu
- (không)

## Cần CEO quyết
Loại: QUYẾT
Lý do: app cần backend lưu ảnh nhưng server chỉ còn 2 GB đĩa
Phương án: a) nén ảnh trên máy, giữ server · b) Firebase Storage gói miễn phí · c) chờ server lớn hơn (thuê = G5)
Khuyên: b — miễn phí, giữ được ngày ra mắt

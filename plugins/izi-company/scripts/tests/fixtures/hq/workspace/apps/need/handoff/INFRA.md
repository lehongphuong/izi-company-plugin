# Hạ tầng — need

| Thứ | URL production | Nơi chạy | Deploy lại | Healthcheck | Ngày kiểm |
|---|---|---|---|---|---|
| Trang tĩnh (legal, support) | https://need-legal.pages.dev | Cloudflare Pages | npx wrangler pages deploy site | 200 | 2026-12-04 |
| API | https://api.need.izisoft.app | server /srv/izi/need | docker compose up -d | /health 200 | 2026-12-04 |

API_BASE_URL: https://api.need.izisoft.app

# WAY landing page (way-app.it)

Static site, no build step. Served by a Cloudflare Worker with static assets: configuration in `/wrangler.jsonc` (assets.directory = `landing`), deploy with `npx wrangler deploy`.

- `index.html` / `en/` — IT/EN landing page
- `privacy/` — privacy notice (fill in the fields highlighted in yellow before launch)
- `blue/`, `neon/` — redirects to `/` from the old variants
- `assets/` — Manrope font (OFL) and images. The logo (`logo_w.png`), favicon, apple-touch-icon and og.png come from the app's W icon (`FRONTEND/assets/icon`). The colors are the tokens from `FRONTEND/lib/theme/way_colors.dart`.

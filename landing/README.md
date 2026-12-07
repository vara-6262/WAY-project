# Landing WAY (way-app.it)

Sito statico, nessuna build. Servito da un Cloudflare Worker con static assets: configurazione in `/wrangler.jsonc` (assets.directory = `landing`), deploy con `npx wrangler deploy`.

- `index.html` / `en/` — landing IT/EN
- `privacy/` — informativa (completare i campi evidenziati in giallo prima del lancio)
- `blue/`, `neon/` — redirect verso `/` dalle vecchie varianti
- `assets/` — font Manrope (OFL) e immagini. Logo, favicon e og.png sono provvisori, generati dall'icona dell'app.

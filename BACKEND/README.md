# Sabus hub (server.js)

Sync bridge between Sabus desktop and the phone. Node.js, **zero
dependencies** (built-in modules only): you can run it without `npm install`.

## Running
```bash
SABUS_TOKEN="a-long-secret-string" node server.js
# optional: PORT=8787  DATA_DIR=./data
```
Data is stored as JSON files inside `DATA_DIR` (`today.json`, `calendar.json`, etc.):
you can open and edit them by hand with any editor while the server is stopped.

## Model
Local-first: the clients (desktop = authority, phone) keep their own state and
send it to the server. The server acts as a **shared store** with safe concurrency.
- **`today`** (the day's state): written through an **atomic server-side merge**
  (per-field LWW with timestamps), so there are no races and no 409s: two devices
  writing different tasks always coexist.
- **`calendar`** and generic documents: **versioned PUT** with `If-Match` (409 if
  the version does not match), for the publishing authority.

## Endpoints
All of them require the `Authorization: Bearer <SABUS_TOKEN>` header (except `/health`).

| Method | Route            | Purpose |
|-------:|------------------|-----|
| GET    | `/health`        | server status (no token) |
| GET    | `/today`         | `{ version, updatedAt, data }` of the day's state |
| POST   | `/today/merge`   | send your full or partial state → the server **merges** it and returns the result |
| GET    | `/calendar`      | the published calendar |
| PUT    | `/calendar`      | publish the calendar (optional `If-Match: <version>`) |
| GET    | `/doc/<name>`    | generic versioned document (backup of tasks/history…) |
| PUT    | `/doc/<name>`    | write a generic document (optional `If-Match`) |

`ETag` in the response = current version; use it as `If-Match` in the next PUT.

### `today` schema
```json
{ "date":"YYYY-MM-DD",
  "completions": { "taskId": { "count":0, "reqs":[true], "done":false, "ts":1737000000000, "dev":"phone" } },
  "flessioni": 100, "flexTs": 1737000000000 }
```
`ts` = epoch milliseconds of the last change; `dev` = device id (tie-break).

## Integration with the Flutter clients
It is almost identical to the GitHub client you already have:
- **pushing completions**: `POST /today/merge` with your `today` (or only the
  changed part). The server replies with the merged state → apply it locally.
  No more sha/409 handling for the day's state.
- **calendar**: the desktop does `PUT /calendar`; the phone does `GET /calendar` and
  reschedules its notifications.
Replace the base URL and the GitHub token with the server URL and `SABUS_TOKEN`.

## Low-cost hosting
- **Home + Tailscale** (recommended, free and private): run `server.js` on your
  PC or on a Raspberry Pi; install Tailscale on the PC and the phone; the clients use the
  server's Tailscale IP. It also works away from home, encrypted, without opening ports.
- **Fly.io / Render / Railway** (free tiers): simple, but they may "sleep" and —
  careful — on some of them the filesystem is **ephemeral**: mount a **persistent
  volume** and point `DATA_DIR` at it, otherwise data is lost on redeploy.
- **Small VPS** (a few €/month): always on, `DATA_DIR` on disk. Put the
  server behind HTTPS (reverse proxy) if you expose it publicly.

## Notes / next steps
- The **push-ups** (`flessioni`) here are LWW on the timestamp: to make them truly robust
  (concurrent sums), switch to the **delta log** (already in FIXLIST): the merge
  would become the union of transactions with ids.
- Authentication: a single shared token (personal use). Multiple users would need
  one token per device and one data space per user.

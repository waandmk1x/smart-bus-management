# Code review: backend app quan ly + frontend edits (2026-12-07)

Scope: backend/*.js, Dockerfile(+.dockerignore), test/api.test.js, frontend index.html/login.html scripts, compose `app`, init-users.sh APP_SQL. No files edited.
Verdict: no critical/high. SQLi/authz core is sound. 0 critical, 0 high, 6 medium, 9 low.

## Verified OK (no finding)
- SQL injection: table/col/pk only from resources.js; values via `?`; `pick()` rejects arrays/objects so mysql2 object/array expansion unreachable; `:id(\d+)`; LIMIT numeric const. Infinity (JSON 1e999) -> literal `Infinity` -> errno 1054 -> 500, not injectable.
- Authz: role from DB per request; create/write/remove matrices correct; passenger review owner override applied after pick() (user_id "" / null / [x] all neutralised); drivers/tickets 403 for passenger.
- Session: HMAC-SHA256, timingSafeEqual with length guard, exp checked, JSON.parse in try; fake cookie test present.
- Docker image: only COPY backend/*.js, package*.json, frontend; no .env/node_modules/test/docs in image; runs as `node`. Dockerfile.dockerignore adjacent to Dockerfile is the correct BuildKit name.
- init-users.sh: quoting/backticks/heredoc fine; APP_USER + 9 tables exist in schema; no first-init break found (see L8 for password quoting).
- XSS: table cells, badge class, toast (textContent), form options (static), onclick ids (DB ints) are safe.

## MEDIUM

### M1 Login throttle bypassable (burst race + per-IP only + spoofable header)
auth.js:64,75-77,83-91. Limit checked at handler entry, failure recorded only after DB query + scrypt. Attacker fires ~500 parallel login requests (one HTTP/2 connection through CF): all pass the `n >= 10` check before the first noteFail -> 500 guesses. Also keyed only by IP: botnet / IPv6 /64 rotation guesses `admin` forever; no per-username counter. `cf-connecting-ip` is trusted unconditionally: if the origin is reachable without CF (APP_BIND=0.0.0.0 for a cloudflared on another host, LAN), anyone sets random header -> unlimited attempts.
Fix: reserve attempt before work (`f.n++` at entry, `fails.delete(ip)` on success), add a second map keyed by lowercase username (e.g. 20/15 min), serialise scrypt (see M2). Only trust cf-connecting-ip when remote address is the tunnel (or bind 127.0.0.1 + cloudflared host network); else use socket address.

### M2 Memory/threadpool DoS from login (scrypt 16 MB each vs mem_limit 128m)
auth.js:26,85 ; docker-compose.yml app `mem_limit: 128m`. Each scrypt (N=16384,r=8) allocates ~16 MB; libuv pool runs 4 at once = 64 MB on top of Node baseline ~50 MB -> OOM-kill under a modest unauthenticated burst (M1 lets one IP queue many); also starves fs/crypto in the pool. Container restarts = outage.
Fix: semaphore limiting concurrent scrypt to 1-2 (reject 429/503 beyond queue), raise mem_limit to 256m.

### M3 Session cookie Secure flag defaults off
auth.js:59 ; compose `APP_COOKIE_SECURE:-0` ; .env.example. Forgetting the env var on the public deployment ships the session cookie without Secure (sent on any http:// hit if CF "Always HTTPS" is off; no HSTS either). 
Fix: `secure: process.env.COOKIE_SECURE !== "0"` (default on; Dockerfile already sets NODE_ENV=production) or fail startup in production without explicit value; set HSTS at CF.

### M4 GET /api/stats runs 4 COUNT(*) incl. GPS_LOG on every call, any role
server.js:24-27 ; index.html renderStats (called on load, reload, after every write). GPS_LOG grows continuously from the simulator (millions of rows); InnoDB COUNT(*) is a full index scan. Pool is 5 connections: a few concurrent users/refreshes, or a passenger account looping, saturates it and every other API call (requireLogin also needs a connection) stalls.
Fix: cache result in memory 30-60 s (one promise shared), or use `information_schema.TABLES.TABLE_ROWS` / `MAX(gps_id)` approximation for GPS_LOG. Also set pool `queueLimit`.

### M5 Leaflet loaded from unpkg without SRI, on an admin page
index.html:9-16. CDN/supply-chain compromise = arbitrary JS in an admin session (HttpOnly protects cookie, but script can call every API incl. DELETE, create tickets). No CSP to contain it.
Fix: self-host leaflet 1.9.4 under frontend/ (also removes third-party dependency), or add `integrity` hashes (from Leaflet docs; verify) and a CSP (`script-src 'self'`, `img-src 'self' https://*.tile.openstreetmap.org data:`).

### M6 Referrer-Policy same-origin breaks OSM tiles (functional) 
server.js:14 vs index.html tile layer `https://{s}.tile.openstreetmap.org`. Cross-origin tile requests carry no Referer; OSM tile policy blocks/serves error tiles for missing Referer. Map shows blank/"access blocked" tiles.
Fix: `Referrer-Policy: strict-origin-when-cross-origin`.

(Also medium: M7 below.)

### M7 Password reset / lock does not invalidate issued cookies for reset
create-user.js:49-52, auth.js:40-45,105. Token = {id, exp} only. Admin resets a compromised account's password; attacker's cookie stays valid up to 8 h (is_active/role are re-read, password is not). Distinct from the accepted "logout doesn't revoke" limit.
Fix (no schema change): put `sha256(password_hash).slice(0,16)` in token, select password_hash in requireLogin and compare. Gives revocation on every password change and also makes server-side "logout everywhere" possible.

## LOW

### L1 Prototype-key tab names cause 500 + stack log
crud-router.js:14-16. `GET /api/__proto__|constructor|toString|hasOwnProperty` (authenticated, any role): `RESOURCES[tab]` hits Object.prototype -> `r[action].includes` TypeError (reproduced: 500 `Cannot read properties of undefined`). Not an authz bypass, but unintended 500s and log noise; fragile if a role array ever existed on a prototype key.
Fix: `Object.hasOwn(RESOURCES, tab) ? RESOURCES[tab] : null` or build RESOURCES with `Object.create(null)`.

### L2 DB error text echoed to client (schema/constraint/value leakage)
server.js:58-61. sqlMessage returned verbatim: FK errors give `` `smart_bus_db`.`REVIEW`, CONSTRAINT `fk_review_trip` FOREIGN KEY ... REFERENCES `TRIP` `` ; 1062 gives the existing duplicate value; 1451 names child table. Passengers can trigger this via POST /api/reviews with a bad trip_id. 
Fix: for non-staff return only the generic mapped text; for staff strip to column name (regex `column '(\w+)'`) rather than full message.

### L3 Reviews: unlimited writes + all reviews readable by every passenger
resources.js:43, crud-router.js:50. No unique (user_id, trip_id) in schema and no write throttle: one passenger account floods REVIEW (20 KB comment per request) or stuffs ratings; read returns every user's user_id+comments. 
Fix: per-user write rate limit (e.g. 20/h) and/or app-level check of existing review for (user,trip); decide whether passengers should see others' user_id (omit column for non-staff).

### L4 No security headers beyond 3; API responses lack Cache-Control
server.js:13-16. No CSP, HSTS, `Cache-Control: no-store` on /api. A CF "Cache Everything" rule or shared proxy could cache authenticated JSON. 
Fix: `app.use("/api", (q,s,n)=>{s.set("Cache-Control","no-store");n()})`; add CSP (see M5).

### L5 Unbounded `fails` Map key from header
auth.js:64-71. Key is attacker-supplied header (up to ~16 KB); cleanup only evicts expired entries, so within 15 min entries are unbounded when origin is directly reachable -> OOM at 128 MB. 
Fix: cap key length (e.g. 64) and hard-evict oldest when size > 10000.

### L6 GPS popup interpolates raw fields into HTML
index.html ~382. `pt.id/bus_id/trip_id/speed` unescaped into bindPopup HTML. Safe today only because DB columns are numeric; any column type change or the simulator writing text would become stored XSS. 
Fix: wrap in `esc()` (defense in depth) or build with textContent.

### L7 Timing leak for seed accounts
auth.js:24-25. `$2b$` placeholder hashes from data.sql return false instantly (no scrypt) -> response ~50 ms faster than other users, enumerating admin/dieuhanh01/etc. 
Fix: on non-scrypt hash run verify against DUMMY_HASH, or delete seed users in prod.

### L8 init-users.sh: password interpolated into SQL string
init-users.sh:16 (same pattern lines 25,27). A `'` or `\` in APP_DB_PASSWORD breaks init (or injects SQL as root) and the whole first-time init aborts, leaving DB without sim_writer. Also runs only on an empty volume: an already-deployed DB will not get app_admin (needs manual CREATE USER/GRANT; document). 
Fix: generate passwords as hex/base64url, or escape `${v//\\/\\\\}` + `${v//\'/\\\'}`; add note in readme.

### L9 Row limit 500 hides older records; test comment wrong user
resources.js:21,32 ; api.test.js:2. STOP/BUS/DRIVER lists cut to newest 500 with no pagination: older stops cannot be viewed/edited/deleted from UI (real bus network > 500 stops). Test header says run as `app_admin` on `smart_bus_test`, but init-users.sh grants app_admin only on MARIADB_DATABASE -> Access denied; document the extra GRANT.
Fix: raise/limit per resource (stops 5000) or add `?before=<id>` paging; fix comment.

## Test gaps (suggest, small)
`GET /api/__proto__` 500 (L1); passenger GET /api/reviews scope; PUT with `user_id` on reviews as moderator; concurrent login burst; expired token; passenger POST ticket 403 explicitly; stats as passenger.

## Positive
Whitelisted columns, DB-enforced constraints, errno (not code) mapping with MariaDB 4025 note, dummy-hash timing equalisation, per-request role/is_active re-read, 20 KB body cap, cookie HttpOnly+SameSite=Strict, esc() consistently applied, minimal image + dockerignore allow-list, loopback default bind, DB user with table-level grants, real-DB integration tests.

## Unresolved questions
- Is cloudflared on the same host (APP_BIND=127.0.0.1) or another LXC/host (then origin reachable on LAN, M1/L5 real)?
- Should passengers see other users' reviews and user_id (L3)?
- Public hostname: plan says smartbus-admin.lethuc.io.vn, memory says smartbus.sahus.io.vn; sibling subdomains on same registrable domain defeat SameSite=Strict as CSRF defense (JSON-only POST mitigates today).

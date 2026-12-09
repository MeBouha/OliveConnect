# OliveConnect - Nginx deployment (Windows, local)

Production-style deployment: Nginx serves the built Angular SPA and reverse-proxies
`/api` to Spring Boot. Nginx writes real `access.log` / `error.log` files.

## Why a separate config

The machine already has Nginx at `C:\nginx` with a student config on port 8080
(PHP/FastCGI). This deployment uses **its own config, own pid and own logs**, so it
never touches `C:\nginx\conf\nginx.conf`.

| Item | Value |
| --- | --- |
| Nginx binary | `C:\nginx\nginx.exe` (1.30.6) |
| Prefix | `C:\Users\marwe\OliveConnect\deploy` |
| Config | `deploy\oliveconnect-nginx.conf` |
| Public URL | http://localhost:8088 |
| Backend upstream | http://127.0.0.1:8082 |
| Static root | `frontend\dist\frontend\browser` |

## Log files

All under `deploy\logs\`:

| File | Format | Contents |
| --- | --- | --- |
| `access.log` | `main` | Every request: IP, timestamp, request line, status, bytes, referer, user-agent, `rt=` total time, `urt=` upstream time |
| `api_access.log` | `api` | Only `/api/` calls, with upstream address and upstream response time |
| `error.log` | nginx default, `info` level | Startup notices, worker events, and any `[error]` / `[crit]` |

`/healthz` is excluded from logging on purpose, so health probes do not flood the log.

Sample lines from a verified run:

```
# api_access.log
127.0.0.1 [2026-12-08T17:23:09+01:00] "POST /api/auth/login HTTP/1.1" 200 bytes=287 rt=1.069 upstream=127.0.0.1:8082 urt=1.069 cache=-
127.0.0.1 [2026-12-08T17:23:09+01:00] "GET /api/dashboard/kpis HTTP/1.1" 200 bytes=2628 rt=0.239 upstream=127.0.0.1:8082 urt=0.239 cache=-

# access.log
127.0.0.1 - - [2026-12-08T17:21:55+01:00] "GET /chunk-2ZBLBPGJ.js HTTP/1.1" 200 9829 "http://localhost:8088/main-225JLSFV.js" "Mozilla/5.0 ..." rt=0.000 urt=-
```

## Start / stop

```powershell
# start
Start-Process "C:\nginx\nginx.exe" -ArgumentList '-p','C:\Users\marwe\OliveConnect\deploy','-c','oliveconnect-nginx.conf' -WindowStyle Hidden

# test config
C:\nginx\nginx.exe -p C:\Users\marwe\OliveConnect\deploy -c oliveconnect-nginx.conf -t

# reload after editing the config
C:\nginx\nginx.exe -p C:\Users\marwe\OliveConnect\deploy -c oliveconnect-nginx.conf -s reload

# stop
C:\nginx\nginx.exe -p C:\Users\marwe\OliveConnect\deploy -c oliveconnect-nginx.conf -s stop
```

Or use `deploy\start-oliveconnect.ps1` and `deploy\stop-oliveconnect.ps1`.

## Full stack start order

1. **MongoDB** on 27017
   ```powershell
   & "C:\Program Files\MongoDB\Server\8.3\bin\mongod.exe" --dbpath "C:\Users\marwe\OliveConnect\.localdb\data" --logpath "C:\Users\marwe\OliveConnect\.localdb\log\mongod.log" --bind_ip 127.0.0.1 --port 27017
   ```
2. **Backend** on 8082, with the Nginx origin allowed by CORS
   ```powershell
   $env:JAVA_HOME="C:\Users\marwe\tools\jdk21\jdk-21.0.13.1+2"
   $env:SERVER_PORT="8082"
   $env:SPRING_PROFILES_ACTIVE="dev"
   $env:APP_CORS_ALLOWED_ORIGINS="http://localhost:8088,http://127.0.0.1:8088,http://localhost:4200,http://127.0.0.1:4200"
   java -jar backend\target\oliveconnect.jar
   ```
3. **Nginx** on 8088 (serves the pre-built SPA, so no Node needed at runtime)

## Build the SPA for deployment

```powershell
cd frontend
npx ng build --configuration production
```

Output: `frontend\dist\frontend\browser`. Nginx serves that directory directly.

## Port notes on this machine

Port 80 is taken by Apache (`httpd`), 8080 by eXist-db, 8081 by Oracle TNS listener.
That is why this deployment listens on **8088** and the backend on **8082**.

## Security

Defence in depth, split between nginx (edge) and Spring Boot (application):

| Layer | Control | Where |
| --- | --- | --- |
| Edge | **Reverse proxy** — backend `:8082` is never exposed; only `/api`, `/swagger-ui`, `/api-docs` are forwarded | nginx |
| Edge | **Rate limiting** — `10 r/s` per IP on `/api` (burst 20), **`5 r/min`** on `/api/auth/login` (burst 3), max 20 concurrent conns; excess returns **429** | `limit_req` / `limit_conn` |
| Edge | `server_tokens off` — hides nginx version | nginx |
| Edge | `client_max_body_size 16m` — caps request bodies | nginx |
| Edge | Real client IP/proto forwarded (`X-Real-IP`, `X-Forwarded-For`, `X-Forwarded-Proto`) | nginx |
| Edge | Request/error logging for auditing (`access.log`, `api_access.log`, `error.log`) | nginx |
| Edge | **Security headers** — `X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy`, `Permissions-Policy`, `Content-Security-Policy` (HSTS in the HTTPS template) | nginx `add_header` |
| Edge | **Timeouts** 10s/60s/60s (anti-slowloris); `proxy_hide_header` avoids duplicate upstream headers | nginx |
| App | **JWT authentication** (stateless) + `@PreAuthorize` role checks | Spring Security |
| App | `BCrypt` password hashing | Spring Security |
| App | Public-only: `/api/auth/**`, `/api/orchards/map`, Swagger, `/actuator/health` | `SecurityConfig` |
| App | **CORS** restricted to configured origins (moot in prod: same-origin via proxy) | `SecurityConfig` |

### Performance (nginx)
- **Compression**: `gzip` for JS/CSS/JSON/XML/SVG.
- **Kernel/IO**: `sendfile`, `tcp_nopush`, `tcp_nodelay`.
- **Connection reuse**: upstream `keepalive 16` + `keepalive_requests 1000`.
- **Static caching**: `open_file_cache` (metadata) and `expires 30d` + `Cache-Control immutable` for hashed assets; `index.html` `no-store`.
- **Concurrency**: max 20 simultaneous connections per IP; API capped at 10 req/s (burst 20).

### Optional IP allow-list
Disabled by default (commented in `oliveconnect-nginx.conf`). To restrict the API
to this machine/LAN, uncomment inside `location /api/`:

```nginx
allow 127.0.0.1;        # localhost (this PC) — always keep this
allow ::1;              # localhost IPv6
allow 192.168.1.0/24;   # your private LAN
deny  all;              # everyone else -> 403
```

> Keep a `127.0.0.1` allow line, or you lock yourself out.

## Verified

- `GET /healthz` -> 200
- `GET /` -> 200, Angular index served
- `GET /api/orchards/map` -> 200, proxied to 8082 (public endpoint, no auth)
- `POST /api/auth/login` -> 200, token issued, dashboard KPIs loaded through the proxy
- `error.log` contains no `[error]` or `[crit]` entries

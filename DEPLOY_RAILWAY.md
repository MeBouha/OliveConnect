# OliveConnect on Railway (2 services + MongoDB)

This repo is ready for a **2-service Railway setup** from the same GitHub repo:
1. **oliveconnect-api** (backend) -> Root Directory `/backend` (uses `backend/Dockerfile`)
2. **oliveconnect-web** (frontend) -> Root Directory `/frontend` (uses `frontend/Dockerfile`)
3. **MongoDB** -> Railway MongoDB plugin, or a MongoDB Atlas URI

> Why 2 services: the Angular SPA is static files. nginx serves it and proxies `/api` to the backend so the browser stays same-origin (no CORS/JWT issues). Railway doesn't do Render-style path rewrites on a static site.

## Current deployment (created via CLI)

| Resource | Value |
|---|---|
| Project | `oliveconnect` (`793dadef-9489-4dad-a4d3-7846a06c5a78`) |
| Environment | `production` (`fd2f7852-9cf1-4881-9309-48e016693c23`) |
| API service | `oliveconnect-api` (`22d8e421-c2dc-490f-9853-f3fe077aecea`) |
| Web service | `oliveconnect-web` (`e2a8b0ba-b8ff-4933-90dc-36c0ddf27b7c`) |
| MongoDB service | `MongoDB` (`da976e46-cb8c-47fe-a1dc-8a2521f2f6f6`) |
| API URL | https://oliveconnect-api-production.up.railway.app |
| Web URL | https://oliveconnect-web-production.up.railway.app |

**Live status: deployed and verified** (2026-12-08).

- `GET /actuator/health` -> `{"status":"UP"}` on both the API and the web proxy.
- Login `admin@oliveconnect.tn` / `Admin@123` -> `role=ADMIN` + JWT (works direct and via web proxy).
- Authenticated API calls return real data: `/api/dashboard/kpis`, `/api/orchards`
  (500 orchards), `/api/notifications`.
- Backend logs: `Seed completed: 10 users, 500 orchards, 625 readings, 100 harvests,
  20 tours, 75 receipts`.

Backend variables: `SPRING_DATA_MONGODB_URI=${{MongoDB.MONGO_URL}}/oliveconnect?authSource=admin`,
`JWT_SECRET` (generated), `SPRING_PROFILES_ACTIVE=docker`, `IMPORTS_ENABLED=true`,
`JAVA_TOOL_OPTIONS` (small-container JVM), `APP_CORS_ALLOWED_ORIGINS=<web URL>`.

> The Railway MongoDB plugin creates its root user in the `admin` database, so the
> `?authSource=admin` suffix is required. Without it the URI's `/oliveconnect`
> database is used as the auth source and startup fails with `Authentication failed`.

> **Trial volume gotcha:** a trial workspace gets a 500 MB volume. MongoDB 7/8 refuses
> index builds while free space is below 500 MB (`OutOfDiskSpace`, code 14031), so the
> 2dsphere index on `orchards.geometry` fails and the app exits during startup. The
> MongoDB service in this project overrides its start command to lower the threshold:
>
> ```
> mongod ... --setParameter indexBuildMinAvailableDiskSpaceMB=100
> ```
>
> Set it with `railway environment edit --service-config MongoDB deploy.startCommand "..."`,
> or upgrade the workspace/volume size instead.

Frontend variable: `BACKEND_URL=https://oliveconnect-api-production.up.railway.app`.

Redeploy from the repo root (CLI uploads, no Git link):

```powershell
railway up ./backend  --path-as-root -s oliveconnect-api -e production -p 793dadef-9489-4dad-a4d3-7846a06c5a78 --detach -m "backend update"
railway up ./frontend --path-as-root -s oliveconnect-web -e production -p 793dadef-9489-4dad-a4d3-7846a06c5a78 --detach -m "frontend update"
```

## 1) Create project + MongoDB
1. Railway dashboard -> **New Project** -> add a **MongoDB** database (plugin).
2. Open the MongoDB service -> **Variables** and copy the connection URL (`MONGO_URL`).
   - The app uses DB name `oliveconnect`. If your URL has no db name, append `/oliveconnect` before `?`
     (e.g. `mongodb://.../oliveconnect?authSource=admin`).

(You can also use MongoDB Atlas; same idea: paste the Atlas URI.)

## 2) Deploy the backend (API)
1. **New -> GitHub Repo** -> select this repo.
2. **Settings -> Service Name:** `oliveconnect-api`.
3. **Settings -> Source -> Root Directory:** `backend` (Railway builds `backend/Dockerfile`).
4. **Settings -> Networking -> Generate Domain** (e.g. `https://oliveconnect-api.up.railway.app`).
5. **Variables:**
   - `SPRING_DATA_MONGODB_URI` = `<Mongo URL from step 1>` (app also accepts `MONGO_URL`)
   - `JWT_SECRET`              = a long random secret (**>= 32 chars**). Example: `openssl rand -base64 48`
   - `SPRING_PROFILES_ACTIVE`  = `docker`
   - `APP_CORS_ALLOWED_ORIGINS`= `https://<your-frontend-domain>` (set after step 3; `*` is ok temporarily)
   - `JAVA_TOOL_OPTIONS`       = `-Xmx256m -Xss512k -XX:MaxMetaspaceSize=112m -XX:ReservedCodeCacheSize=32m -XX:+UseSerialGC -XX:TieredStopAtLevel=1`
   - `IMPORTS_ENABLED`         = `true`
   - Do **NOT** set `PORT` (Railway injects it; the container honors it).
6. Deploy. Check: `https://<api-domain>/actuator/health` -> `{"status":"UP"}`.
   First boot on an empty DB logs: `Seed completed: ...` (demo data is auto-seeded once).

## 3) Deploy the frontend (web)
1. **New -> GitHub Repo** -> select the SAME repo again.
2. **Settings -> Service Name:** `oliveconnect-web`.
3. **Settings -> Source -> Root Directory:** `frontend` (builds `frontend/Dockerfile`).
4. **Settings -> Networking -> Generate Domain** (e.g. `https://oliveconnect-web.up.railway.app`).
5. **Variables:**
   - `BACKEND_URL` = `https://<your-api-domain>`  (**no trailing slash**)
     nginx proxies `/api` (and `/actuator`) to this, so the browser stays same-origin.
6. Deploy. Open the frontend domain.

## 4) Finish CORS
Set backend `APP_CORS_ALLOWED_ORIGINS` to `https://<your-frontend-domain>` and redeploy the backend.
(With the nginx proxy CORS is mostly moot, but keep it correct.)

## Verify
- `https://<frontend-domain>` -> login page
- `https://<frontend-domain>/api/actuator/health` -> proxied, `UP`
- Login: `admin@oliveconnect.tn` / `Admin@123` (also farmer/manager/leader/logistics/press @oliveconnect.tn, see README)

## Notes / gotchas
- Backend refuses to start without `JWT_SECRET` >= 32 bytes (by design).
- Demo data seeds only when the DB is empty. To reseed, drop the DB and redeploy.
- SPA calls relative `/api` (`frontend/src/environments/environment.prod.ts`) and nginx proxies to `BACKEND_URL` — changing the backend URL means updating `BACKEND_URL` + redeploying frontend (no frontend rebuild needed).
- Angular deep links work (nginx falls back to `index.html`).
- Health endpoints `/actuator/health` are already permitted in `SecurityConfig`.

## Files for Railway
- `backend/Dockerfile` — PORT-aware, small-container JVM
- `frontend/Dockerfile` — multi-stage Angular build -> nginx
- `frontend/nginx.conf.template` — proxies `/api` & `/actuator` to `$BACKEND_URL`, serves SPA
- `DEPLOY_RAILWAY.md` — this guide

## Alternative (direct API, no proxy)
Build frontend with `apiUrl` pointing at the backend public URL and set `APP_CORS_ALLOWED_ORIGINS` to the frontend origin. The proxy approach above is simpler operationally.

# OliveConnect frontend - production image for Railway
# Builds the Angular SPA, serves via nginx, and proxies /api to the backend.
# Required env var:
#   BACKEND_URL = backend public URL (no trailing slash), e.g. https://oliveconnect-api.up.railway.app
# Railway injects PORT automatically.

# ---- build stage -----------------------------------------------------------
FROM node:22-alpine AS build
WORKDIR /app

COPY package*.json ./
RUN npm ci

COPY . .
RUN npm run build -- --configuration production

# ---- runtime stage ---------------------------------------------------------
FROM nginx:1.27-alpine
# nginx:alpine entrypoint auto-envsubst's templates -> /etc/nginx/conf.d/
COPY nginx.conf.template /etc/nginx/templates/default.conf.template
COPY --from=build /app/dist/frontend/browser /usr/share/nginx/html

ENV PORT=8080 \
    BACKEND_URL=http://localhost:8080
EXPOSE 8080

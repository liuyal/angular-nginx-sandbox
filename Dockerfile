# syntax=docker/dockerfile:1
# Generic Angular build + Nginx static hosting. The build context is the Angular project.

ARG NODE_IMAGE=node:24-alpine
ARG NGINX_IMAGE=nginx:alpine

FROM ${NODE_IMAGE} AS build

# Angular project directory, relative to the build context
ARG APP_DIR=.
# URL path the app is served from; must start and end with "/"
ARG BASE_PATH=/
ARG CONFIGURATION=production
# Project name, only needed for multi-project workspaces
ARG PROJECT=

WORKDIR /app

COPY ${APP_DIR}/package*.json ${APP_DIR}/.npmrc* ./
RUN npm ci

COPY ${APP_DIR}/ .

RUN case "$BASE_PATH" in \
        /|/*/) ;; \
        *) echo "BASE_PATH must start and end with '/', got '$BASE_PATH'" >&2; exit 1 ;; \
    esac
RUN npm run build -- $PROJECT \
        --configuration="$CONFIGURATION" \
        --base-href="$BASE_PATH" \
        --output-path=dist/docker

# The application builder nests files under browser/, the legacy builder does not
RUN out=dist/docker; \
    if [ -d "$out/browser" ]; then out="$out/browser"; fi; \
    if [ ! -f "$out/index.html" ] && [ -f "$out/index.csr.html" ]; then \
        mv "$out/index.csr.html" "$out/index.html"; \
    fi; \
    test -f "$out/index.html" || { echo "No index.html in build output" >&2; exit 1; }; \
    mv "$out" /site

FROM ${NGINX_IMAGE}

ARG BASE_PATH=/

RUN apk add --no-cache openssl && rm -rf /usr/share/nginx/html/*

# Generates a self-signed cert at startup when none is mounted at /etc/nginx/ssl
COPY <<'EOF' /docker-entrypoint.d/05-generate-certs.sh
#!/bin/sh
set -e
mkdir -p /etc/nginx/ssl
if [ ! -s /etc/nginx/ssl/ca.crt ] || [ ! -s /etc/nginx/ssl/ca.key ]; then
    echo "No SSL certs found in /etc/nginx/ssl, generating self-signed certs"
    openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
        -keyout /etc/nginx/ssl/ca.key -out /etc/nginx/ssl/ca.crt \
        -subj "/C=US/ST=State/L=City/O=Organization/CN=localhost" \
        -addext "subjectAltName=DNS:localhost,IP:127.0.0.1"
fi
EOF
RUN chmod +x /docker-entrypoint.d/05-generate-certs.sh
COPY --from=build /site/ /usr/share/nginx/html${BASE_PATH}

# nginx config is mounted at /etc/nginx/conf.d/default.conf by docker compose

EXPOSE 80 443
HEALTHCHECK --interval=30s --timeout=3s CMD wget -q -O /dev/null http://127.0.0.1/healthz || exit 1

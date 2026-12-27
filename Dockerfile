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
ENV BASE_PATH=${BASE_PATH}
# Keeps envsubst from touching nginx variables such as $uri
ENV NGINX_ENVSUBST_FILTER=^BASE_PATH$

RUN rm -rf /usr/share/nginx/html/*
COPY --from=build /site/ /usr/share/nginx/html${BASE_PATH}

# Rendered to /etc/nginx/conf.d/default.conf by the nginx image at startup
COPY <<'EOF' /etc/nginx/templates/default.conf.template
server {
    listen 80;
    server_name _;
    root /usr/share/nginx/html;
    absolute_redirect off;

    location ${BASE_PATH} {
        try_files $uri $uri/index.html ${BASE_PATH}index.html;
    }

    location = /healthz {
        access_log off;
        default_type text/plain;
        return 200 'ok';
    }

    gzip on;
    gzip_vary on;
    gzip_min_length 1024;
    gzip_types text/plain text/css text/xml text/javascript application/javascript application/json application/xml+rss image/svg+xml;
}
EOF

EXPOSE 80
HEALTHCHECK --interval=30s --timeout=3s CMD wget -q -O /dev/null http://127.0.0.1/healthz || exit 1

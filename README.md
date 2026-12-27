# angular-nginx-docker

Reusable Docker build for Angular apps: builds with Node, serves static files with Nginx on port 80.

## Requirements

- Docker with BuildKit (the default in current releases)
- An Angular project with `package-lock.json` and a `build` script running `ng build`

## Usage

Add to your project:

```sh
git submodule add <repo-url> angular-nginx-docker
```

Build from your project root:

```sh
docker build -f angular-nginx-docker/Dockerfile --build-arg APP_DIR=frontend -t my-frontend .
docker run --rm -p 8080:80 my-frontend
```

Omit `APP_DIR` if the Angular project is the root. For Compose, see `docker-compose.example.yml`.

## Build args

| Arg | Default | Purpose |
| --- | --- | --- |
| `APP_DIR` | `.` | Angular project directory, relative to the build context |
| `BASE_PATH` | `/` | URL path to serve from, e.g. `/tm/`. Overrides `baseHref` in `angular.json` |
| `CONFIGURATION` | `production` | Angular build configuration |
| `PROJECT` | empty | Project name in multi-project workspaces |
| `NODE_IMAGE` | `node:24-alpine` | Build image; must satisfy your Angular version |
| `NGINX_IMAGE` | `nginx:alpine` | Runtime image |

## Notes

- `GET /healthz` returns `ok`.
- No TLS or API proxy; put a gateway in front. A gateway must forward the `BASE_PATH` prefix unchanged.
- SSR server output is not run; only static and prerendered files are served.
- To customise Nginx, mount a file at `/etc/nginx/templates/default.conf.template`.
- `Dockerfile.dockerignore` takes precedence over your project's `.dockerignore`.

## Example: Orbit test management

```sh
docker build -f angular-nginx-docker/Dockerfile \
  --build-arg APP_DIR=frontend --build-arg BASE_PATH=/tm/ -t tm-frontend .
```

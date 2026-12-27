# 🐋 Speedtest Tracker Docker

This [Speedtest Tracker](https://github.com/alexjustesen/speedtest-tracker) image is based on [ServerSideUp's Docker PHP](https://serversideup.net/open-source/docker-php/). It supports `linux/amd64` and `linux/arm64`.

## Using Docker Compose

Save this example as `compose.yaml`:

```yaml
services:
  app:
    image: ghcr.io/alexjustesen/docker-speedtest-tracker:latest
    ports:
      - "80:8080"
    environment:
      APP_KEY: ${APP_KEY:?Set APP_KEY in .env}
      APP_URL: ${APP_URL:-http://localhost}
      DB_CONNECTION: pgsql
      DB_HOST: db
      DB_PORT: "5432"
      DB_DATABASE: speedtest
      DB_USERNAME: speedtest
      DB_PASSWORD: ${DB_PASSWORD:?Set DB_PASSWORD in .env}
    depends_on:
      db:
        condition: service_healthy

  db:
    image: postgres:18-alpine
    environment:
      POSTGRES_DB: speedtest
      POSTGRES_USER: speedtest
      POSTGRES_PASSWORD: ${DB_PASSWORD:?Set DB_PASSWORD in .env}
    volumes:
      - db:/var/lib/postgresql
    healthcheck:
      test: ["CMD", "pg_isready", "-h", "127.0.0.1", "-d", "speedtest", "-U", "speedtest"]
      interval: 5s
      timeout: 5s
      retries: 12

volumes:
  db:
```

Create a `.env` next to the Compose file with `APP_KEY` and `DB_PASSWORD`. Use the output of `openssl rand -base64 32` for `APP_KEY` and add the `base64:` prefix. Keep the key when recreating the container. Choose a database password, then run `docker compose up -d`.

The database volume path in this example is for PostgreSQL 18. If you're already running PostgreSQL, back up your data and check the [PostgreSQL image upgrade instructions](https://hub.docker.com/_/postgres) before changing the mount or major version.

### Reverse proxies

Two layers decide which client IP the app sees:

- **nginx** uses ServerSideUp's [`TRUSTED_PROXY`](https://serversideup.net/open-source/docker-php/docs/guide/configuring-trusted-proxies) setting. The default, `cloudflare`, trusts Cloudflare, private networks and loopback, and reads the `CF-Connecting-IP` header. Set `TRUSTED_PROXY=local` to read `X-Forwarded-For` from a proxy on a private network instead, such as Traefik, Nginx Proxy Manager, Caddy or SWAG. nginx's access logs then show the real client IP instead of the proxy's.
- **Speedtest Tracker** uses `TRUSTED_PROXIES`, which defaults to private ranges. Behind a proxy on a private network, the app sees real client IPs without changing either setting.

If users connect directly without a proxy, set `TRUSTED_PROXY=off` and `TRUSTED_PROXIES: ""` in the app's Compose environment so neither layer trusts forwarded headers.

Set `APP_URL` to the public address when using a reverse proxy, including `https://` if it terminates TLS.

### Image tags

- `latest`, `X`, and `X.Y` are updated for the latest stable upstream release. `X.Y.Z` identifies a specific release. Older releases and pre-releases can be built without moving the stable aliases.
- `dev` builds the latest stable Speedtest Tracker release using this repository's current build configuration. `dev-amd64` and `dev-arm64` are also available.
- The scheduled rebuild refreshes the latest stable release with patched base images and system packages.
- Stable tags are kept indefinitely. Pre-release tags such as `1.18.0-beta.1` are removed about a month after they're published.

### Verifying images

Published images have a signed [GitHub artifact attestation](https://docs.github.com/en/actions/security-for-github-actions/using-artifact-attestations/using-artifact-attestations-to-establish-provenance-for-builds). It records which workflow, commit and run built them. Verify one with the [GitHub CLI](https://cli.github.com/):

```bash
gh attestation verify oci://ghcr.io/alexjustesen/docker-speedtest-tracker:latest \
  --repo alexjustesen/docker-speedtest-tracker \
  --signer-workflow alexjustesen/docker-speedtest-tracker/.github/workflows/build.yml \
  --source-ref refs/heads/main
```

Each image also includes unsigned BuildKit provenance and an SBOM for each architecture. Vulnerability scanners such as Docker Scout, Grype and Trivy can read them from the registry. To view them yourself:

```bash
docker buildx imagetools inspect ghcr.io/alexjustesen/docker-speedtest-tracker:latest --format '{{json .Provenance}}'
docker buildx imagetools inspect ghcr.io/alexjustesen/docker-speedtest-tracker:latest --format '{{json .SBOM}}'
```

## Building locally

Use Docker with Buildx. `./build.sh latest` also requires `curl` and `jq`. The script loads the resulting image into your local Docker engine.

The Ookla CLI version comes from the `OOKLA_CLI_VERSION` repository variable in CI. Locally, `build.sh` uses `OOKLA_CLI_VERSION` from your environment. Otherwise it reads the repository variable with the [GitHub CLI](https://cli.github.com/), which only works if you have access to the repository's settings.

```bash
export OOKLA_CLI_VERSION=1.3.0
./build.sh                            # Build current upstream main
./build.sh latest                     # Build the latest upstream release
./build.sh v1.16.2                    # Build a specific upstream release
./build.sh --platform linux/amd64 v1.16.2
```

When calling `docker buildx build` directly, pass both build args. `RELEASE_TAG` is a branch, release tag, or commit SHA and defaults to `main`. `OOKLA_CLI_VERSION` is required.

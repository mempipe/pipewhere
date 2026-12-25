# Auth, API, Worker, and Web in one image, copied from the four service images
# Compose builds, behind Caddy on one port. Compose passes them in as named
# contexts; see the `app` service in infra/standalone/compose.yaml. PostgreSQL,
# Restate, and RustFS run as their own containers.
FROM caddy:2.11.9 AS caddy

FROM node:26.10.0-slim

ARG TARGETARCH
ARG PROCESS_COMPOSE_VERSION=v1.124.0
ARG PROCESS_COMPOSE_SHA256_AMD64=487ce011d5324b4578d3ec1860aaa1dd3a95bd4b2b433e03791f73a23d215fd3
ARG PROCESS_COMPOSE_SHA256_ARM64=98e02400a05d1da74a6506a4ffb2682b1205b18f02ecfbfdea1005f9389fc52d

# start.sh sets the database up with psql.
RUN apt-get update \
    && apt-get install --yes --no-install-recommends ca-certificates curl postgresql-client tini \
    && case "$TARGETARCH" in \
        amd64) sha="$PROCESS_COMPOSE_SHA256_AMD64" ;; \
        arm64) sha="$PROCESS_COMPOSE_SHA256_ARM64" ;; \
        *) echo "no process-compose checksum for $TARGETARCH" >&2; exit 1 ;; \
    esac \
    && curl -fsSL -o /tmp/pc.tar.gz \
        "https://github.com/F1bonacc1/process-compose/releases/download/$PROCESS_COMPOSE_VERSION/process-compose_linux_$TARGETARCH.tar.gz" \
    && echo "$sha  /tmp/pc.tar.gz" | sha256sum --check \
    && tar -xzf /tmp/pc.tar.gz -C /usr/local/bin process-compose \
    && rm /tmp/pc.tar.gz \
    && apt-get purge --yes curl \
    && apt-get autoremove --yes \
    && rm -rf /var/lib/apt/lists/*

COPY --from=caddy /usr/bin/caddy /usr/local/bin/caddy
COPY --from=api /usr/local/bin/api /usr/local/bin/api
COPY --from=worker /usr/local/bin/worker /usr/local/bin/worker
COPY --from=auth /app /opt/pipewhere/auth
COPY --from=web /app /opt/pipewhere/web
COPY infra/postgres/setup.sql infra/standalone/process-compose.yaml infra/standalone/Caddyfile infra/standalone/start.sh /opt/pipewhere/

# start.sh and process-compose run as root, and process-compose starts each
# service as its own user, so no service can read another's secrets.
RUN useradd auth && useradd api && useradd web && useradd --create-home caddy
VOLUME /data
# Browsers and clients use 8080. Restate calls Worker at 9080.
EXPOSE 8080 9080
HEALTHCHECK --interval=10s --timeout=5s --start-period=60s \
    CMD worker health && node -e "Promise.all(['', 'api/auth/ok', 'v1/openapi.json'].map((p) => fetch('http://127.0.0.1:8080/' + p))).then((r) => process.exit(r.every((x) => x.ok) ? 0 : 1), () => process.exit(1))"
ENTRYPOINT ["tini", "--", "/opt/pipewhere/start.sh"]

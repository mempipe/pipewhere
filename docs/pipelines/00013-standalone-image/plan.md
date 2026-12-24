# Plan 00013 — Pipewhere standalone, in one container

Builds [#62](https://github.com/mempipe/pipewhere/issues/62). It continues the closed [#64](https://github.com/mempipe/pipewhere/pull/64).

- [x] `infra/standalone/Dockerfile`: the four services copied from their images, with process-compose checked against its release checksum, Caddy from its official image, `psql`, and `tini`. D1, D5.
- [x] `infra/standalone/process-compose.yaml`: the app's order and checks. D2.
- [x] `infra/standalone/start.sh`: the app's secrets, its address, and where PostgreSQL and Restate are. D3, D4, D5.
- [x] `infra/standalone/Caddyfile`: one address for Web, Auth, and API. D5.
- [x] `infra/standalone/compose.yaml`: the `secrets` step, PostgreSQL, Restate, RustFS, and the app, on Compose 5.1 as well as later versions. D1, D3, D4.
- [x] README: how to run it, host it, and point it at managed services.

## Verified

On 2026-12-25, on macOS on Apple silicon, so the image is `linux/arm64`. The app image is 722 MB.

- **An end-to-end script on fresh volumes.** `WEB_URL` was `http://localhost:3000/`, with a trailing slash to check that it is removed. Every check passed:
  - `docker compose up --wait` reports every container healthy, after about 10 seconds.
  - The app publishes only 8080, at `127.0.0.1:3000`. Web, Auth, and API answer there, and `/health` falls through to Web's 404.
  - Sign-up, organization creation, and reading the organization through API with the session's token.
  - A publication on a disconnected channel ends `failed`, which takes Worker's poller, Restate, and a run, per 00003 D3. The scheduler reports `stalled: false`.
  - After `docker compose restart`, the secrets are unchanged, the account signs in, and the publication is still there.
- **A browser.** In Chrome, a new person signed up, created an organization, and opened its page, which listed its channels. That run had the same address.
- **MCP at one address.** With both of its URLs set to `http://localhost:3000`, `list_channels` and `list_publications` answered.
- **The Caddyfile's rules,** run from the image with upstreams that echo their request. Only Auth receives the `Cookie` header. A client's own `x-forwarded-for` is replaced.
- **Failures.** A wrong `POSTGRES_PASSWORD` stops the container with "password authentication failed", and a missing `WEB_URL` with a message that names it. Both exit 2. `docker compose stop` exits 0.
- **Secrets.** `/data/secrets.env` has mode 600, and no generated value appears in the containers' logs.
- **Compose versions.** Compose 2.40.3, 5.1.0, 5.1.1, and 5.1.3 refused the file while the four services used a profile. With `scale: 0` they accept it. Compose 5.1.0 also built the image. The end-to-end script ran on 5.6.0.

## Not verified

- `linux/amd64`. Its process-compose checksum is the release's, but the image was not built for it.
- A public HTTPS address, through a proxy or a tunnel.
- A managed PostgreSQL or Restate. Restate Cloud would have to reach Worker at a public `WORKER_URL`.
- Connecting a real Mastodon or Threads account.
- Upgrading over existing volumes.

# Plan 00013 — Pipewhere standalone, in one container

Builds [#62](https://github.com/mempipe/pipewhere/issues/62). It continues the closed [#64](https://github.com/mempipe/pipewhere/pull/64).

- [x] `infra/standalone/Dockerfile`: the four services copied from their images, with process-compose checked against its release checksum, Caddy from its official image, `psql`, and `tini`. D1, D5.
- [x] `infra/standalone/process-compose.yaml`: the app's order and checks. D2.
- [x] `infra/standalone/start.sh`: the app's secrets, its address, and where PostgreSQL and Restate are. D3, D4, D5.
- [x] `infra/standalone/Caddyfile`: one address for Web, Auth, and API. D5.
- [x] `infra/standalone/compose.yaml`: the `secrets` step, PostgreSQL, Restate, RustFS, and the app, on Compose 5.1 as well as later versions. D1, D3, D4.
- [x] `infra/standalone/check.sh`: the intent's outcome, checked on fresh volumes. No CI job runs it, because the intent leaves one out of scope.
- [x] README: how to run it, host it, back it up, and use another PostgreSQL or Restate.

## Verified

On 2026-12-25, on macOS on Apple silicon, so the image is `linux/arm64`. The app image is 722 MB.

- **`infra/standalone/check.sh`, on fresh volumes, with Compose 5.6.0.** It builds the image and starts the setup in a Compose project of its own, whose containers and volumes it removes afterwards. `WEB_URL` has a trailing slash, to check that it is removed. Every check passed:
  - `docker compose up --wait` succeeds: PostgreSQL, Restate, and the app are healthy, and RustFS, which has no health check, is running.
  - Web, Auth, and API answer at `http://localhost:3000`.
  - The users Web and Caddy run as can read none of the secrets, in files or in any process's environment.
  - Sign-up, organization creation, and reading the organization through API with the session's token.
  - A publication on a channel with no access ends `failed`, which takes Worker's poller, Restate, and a run, per 00003 D3.
  - After a restart, the account signs in, the publication is still there, and the secrets are the same.
- **A browser, at `b8f1ddf`.** In Chrome, a new person signed up, created an organization, and opened its page, which listed its channels.
- **MCP at one address.** With both of its URLs set to `http://localhost:3000`, `list_channels` and `list_publications` answered.
- **The Caddyfile's rules,** run from the image with upstreams that echo their request. Only Auth receives the `Cookie` header. A client's own `x-forwarded-for` is replaced.
- **Failures.** Each was started by hand from the same image:
  - With no `WEB_URL`, the container exits 2 with a message that names it.
  - With a password PostgreSQL does not accept, `up -d` succeeds and the app's container keeps restarting. Its log says "password authentication failed". Removing the `postgres-secrets` volume and keeping `postgres` causes this, as an incomplete backup would.
  - With Worker suspended, `worker health` fails, so the container's health check does too.
- **Secrets.** Auth's user can read only Auth's secrets, and API's user only API's. RustFS's container sees only its own two keys. With `THREADS_APP_ID` and `THREADS_APP_SECRET` set, API starts, which it refuses to do with only one of them.
- **A PostgreSQL outside the Compose file, with TLS.** The image ran against a `postgres:18.6` that refuses plain connections and has a certificate from a private authority. With `PGSSLMODE=require` and `NODE_EXTRA_CA_CERTS`, the app became healthy and `pg_stat_ssl` showed both roles on TLS. Without `NODE_EXTRA_CA_CERTS`, Auth refused the certificate. Without `PGSSLMODE`, Auth connected without TLS and was refused.
- **A PostgreSQL user that is not a superuser.** The image ran against a separate `postgres:18.6`, as a `CREATEROLE` user that owns the database. Sign-up, organization creation, and reading the organization through API worked, and the app became healthy again after a restart. Before `setup.sql` granted that user the two roles, it stopped with `must be able to SET ROLE "pipewhere_auth"`. No automated test covers this. The tests share one server, and a second such user there could not alter roles it did not create.
- **Compose versions.** Compose 2.40.3, 5.1.0, 5.1.1, and 5.1.3 refused the file while the four services used a profile. With `scale: 0` they accept it. Compose 5.1.0 also built the image, at `b8f1ddf`.

## Not verified

- `linux/amd64`. Its process-compose checksum is the release's, but the image was not built for it.
- A public HTTPS address, through a proxy or a tunnel.
- A PostgreSQL from a managed service, or a Restate outside the Compose file. A Restate that requires a token, such as Restate Cloud, cannot work until [#80](https://github.com/mempipe/pipewhere/issues/80).
- Connecting a real Mastodon or Threads account.
- Upgrading over existing volumes.

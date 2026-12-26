# Spec 00013 — Pipewhere standalone, in one container

## Decisions

### D1 — The app image copies the four service images; its own Compose file builds them

Proposed: awaiting operator approval.

`infra/standalone/Dockerfile` copies API's and Worker's binaries, Auth's install, and Web's standalone build out of the images their own Dockerfiles build. Compose passes them in as named build contexts, so each build step lives in one place. The four services appear in the Compose file with `scale: 0`, so they are built and never run. A profile would hide them too, but Compose 2.40 and 5.1 then refuse the file.

`infra/standalone/compose.yaml` builds it and runs it beside PostgreSQL, Restate, and RustFS, with the images and versions the main stack uses. It is separate from the main `compose.yaml` because Compose interpolates a whole file before building any service in it, and the main file requires every secret in `.env`.

### D2 — process-compose runs the app's processes in Compose's order

Proposed: awaiting operator approval.

`infra/standalone/process-compose.yaml` mirrors the main `compose.yaml`'s `depends_on` for the app:

- Auth's migrations, then API's;
- Worker healthy, then its registration with Restate;
- API after its migrations, Auth's start, and the registration.

`start.sh` runs the database setup before process-compose starts, so no process is given the superuser's password.

Caddy, per D5, has no counterpart there and waits for nothing. Until the services behind it are up it answers 502, and the container reports unhealthy.

Compose starts the app container only once PostgreSQL and Restate are healthy, so process-compose does not wait for them.

A one-off step that fails stops the container. Docker then starts it again, and repeats this until the step succeeds. After a host reboot, Docker does not wait for PostgreSQL to be healthy, so the app has to try again. `docker compose up -d` can therefore succeed while the app keeps failing, and the container's logs show why. A long-running process that exits is restarted. On stop, process-compose shuts processes down in reverse order. `tini` is the first process and starts it, so signals reach it and exited children are reaped. `start.sh` and process-compose run as root, so that process-compose can start each service as a user of its own, per D3. Neither listens on the network, and every service that does is unprivileged.

### D3 — Secrets are generated once, without an `.env`

Proposed: awaiting operator approval.

Overturns: 00001 D7, for the standalone deployment only. The main Compose stack still reads every secret from `.env`.

There are two kinds:

- **Shared with infrastructure.** PostgreSQL's superuser password, and RustFS's access and secret keys. A one-off `secrets` step generates them into two volumes before those containers start. PostgreSQL and RustFS read them through their images' `_FILE` settings. Each file is readable only by the user its image runs as. PostgreSQL and the app mount one volume, and only RustFS mounts the other.
- **The app's own.** The two database roles' passwords, `BETTER_AUTH_SECRET`, and `CREDENTIALS_KEY`. The app generates each on first start into `/data/secrets.env` in its own volume, readable only by root.

The files are the only source of these secrets. The app does not read them from its environment, so a host must give it a volume that lasts.

Sharing a container does not mean sharing secrets, so [infrastructure D2 and D8](../00001-infrastructure/spec.md) still hold. Each service runs as its own user and is given only its own secrets:

- Auth has its database URL and `BETTER_AUTH_SECRET`.
- API and Worker share a user, as they share a database role. They have their database URL, `CREDENTIALS_KEY`, and the Threads app's secret, which only API uses.
- Web and Caddy have none. Someone who can run code in either cannot read the others' secrets, or PostgreSQL's superuser password.

This meets the condition 00001 D7 named for overturning it: a bring-up that generates the secrets itself, without a second copy. No installation shares a secret with another, which is the risk D7 guards against. OpenPost does the same when its secrets are not set.

Losing the app's volume loses `CREDENTIALS_KEY`, which means connecting every channel again, as the README says for `.env`. PostgreSQL keeps the password its volume was created with, so that password's volume has to be backed up with it.

### D4 — PostgreSQL, Restate, and RustFS run as their own containers

The operator chose this on 2026-12-05.

The app reads where they are from `POSTGRES_HOST`, `POSTGRES_PORT`, `POSTGRES_USER`, `POSTGRES_DB`, `RESTATE_INGRESS_URL`, `RESTATE_ADMIN_URL`, and `WORKER_URL`. The defaults name the containers in `infra/standalone/compose.yaml`, so setting these replaces them:

- **PostgreSQL, managed or your own.** The database must exist, as it does in the Compose file's PostgreSQL. The app runs the main stack's `setup.sql` in it as the user it is given. That user is a superuser, or can create roles and owns the database.
- **A Restate that takes no token.** Restate Cloud requires one, and Worker cannot send it. That is [#80](https://github.com/mempipe/pipewhere/issues/80).

The operator approved these limits on 2026-12-26.

RustFS runs, but nothing reads or writes objects until media, in [intent 00005](../00005-media-capabilities/intent.md).

### D5 — Caddy inside the image gives the app one address

Proposed: awaiting operator approval.

[00014](../00014-public-addresses/spec.md) documents one domain behind a reverse proxy that the operator runs, and left a proxy inside this image to this pipeline. The image includes one. `infra/standalone/Caddyfile` has the paths of 00014 D1 and removes the `Cookie` header from requests to Web and API, as D1 says.

- **One port.** The container serves browsers and clients at 8080, which Compose publishes at `127.0.0.1:3000`. Hosts that run a single image route one port to it, and a tunnel needs one hostname. Without Caddy, every operator would have to add a proxy with these rules before hosting it.
- **One setting.** `WEB_URL` is the address, and the app gives Auth and API the same one. `AUTH_URL` and `API_URL` are not read. The subdomain layout stays with the main stack.
- **No TLS.** Caddy speaks plain HTTP. The host's proxy or tunnel holds the certificate.

It costs a 47 MB binary and one more process. Web cannot do this job itself: under [infrastructure D8](../00001-infrastructure/spec.md) it has no route that forwards to Auth.

Caddy replaces a client's `x-forwarded-for` with the address that connected to it. So a client cannot choose the address Auth's rate limits see. Behind a published port or an outer proxy that address is the same for everyone, so all clients share one limit. This is worse than the main stack behind one proxy, where Auth sees each client's own address. Separate limits here need Caddy to trust the outer proxy. Which proxies to trust is [#67](https://github.com/mempipe/pipewhere/issues/67)'s decision.

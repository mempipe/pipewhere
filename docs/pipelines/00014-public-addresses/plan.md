# Plan 00014 — Serving Pipewhere from subdomains or from one domain

Builds [#72](https://github.com/mempipe/pipewhere/issues/72).

- [x] API serves its schema at `/v1/openapi.json`, and `/openapi.json` answers 404. D2.
- [x] A test checks that every public API path is under `/v1`. D1.
- [x] README: "Choose your addresses", with the subdomain layout, the one-domain layout and its path table, and a Caddy example.
- [x] Run a stack at one origin behind Caddy, and sign up, create an organization, and list its channels in Web.

## Verified

- `cargo test -p pipewhere-api --test access`: 11 tests, including `the_schema_is_served_under_v1_without_a_token`. It failed with 404 before the route moved.
- `cargo test -p pipewhere-api --lib`: 17 tests, including `every_public_path_is_under_v1`.
- `cargo test -p pipewhere-api`: every suite passes.
- `cargo clippy --workspace --all-targets -- -D warnings` and `cargo fmt --check`: clean. `pnpm exec oxfmt --check` on the README and this pipeline's files: clean.
- **The one-domain layout, on 2026-12-23.** A throwaway Compose project ran the main `compose.yaml` from this branch, with an override that removed Web's, Auth's, and API's host ports and added `caddy:2.10.2` on `127.0.0.1:8088`. Its Caddyfile was the README's example, with the Compose service names in place of `127.0.0.1`. All three URL settings were `http://localhost:8088`.
  - `curl`: `/` answered 200 from Web, `/api/auth/ok` 200 from Auth, `/v1/openapi.json` 200 from API, and `POST /api-key/token` 401 `API_KEY_MISSING` from Auth. `/openapi.json` and `/health` fell through to Web's 404.
  - In Chrome, a new person signed up, created an organization, and opened its page. The page listed its channels ("No channels yet"). On a reload, every request went to `localhost:8088` and answered 200: Web's pages and chunks, `/api/auth/get-session`, `/api/auth/token`, `/api/auth/organization/get-full-organization`, `/api/auth/api-key/list`, and API's channels, publications, and scheduler.
  - The project was removed afterwards with its volumes.
- The subdomain layout: the existing API suites run it, with Auth and API on separate ports.

## Not verified

- The one-domain layout over HTTPS, and behind Cloudflare. The check ran over `http://localhost`.
- The README's Caddyfile exactly as written. The check used Compose service names instead of `127.0.0.1`.
- MCP at one origin. It joins paths onto its settings the same way Web does, but was not run.

# Plan 00014 — Serving Pipewhere from subdomains or from one domain

Builds [#72](https://github.com/mempipe/pipewhere/issues/72).

- [x] API serves its schema at `/v1/openapi.json`, and `/openapi.json` answers 404. D2.
- [x] README: "Choose your addresses", with the subdomain layout, the one-domain layout and its path table, and a Caddy example that keeps Auth's cookie away from Web and API. D1.
- [x] Run a stack at one origin behind Caddy, and sign up, create an organization, and list its channels in Web.

API's side of D1 needs no test of its own. `the_schema_lists_every_endpoint` already fails on any change to API's documented paths, and `the_schema_is_served_under_v1_without_a_token` covers the schema route, which the schema does not list.

## Verified

- `cargo test -p pipewhere-api --test access`: every test passes, including `the_schema_is_served_under_v1_without_a_token`. It failed with 404 before the route moved.
- `cargo test -p pipewhere-api`: every suite passes.
- `cargo clippy --workspace --all-targets -- -D warnings` and `cargo fmt --check`: clean. `pnpm exec oxfmt --check` on the README and this pipeline's files: clean.
- **The one-domain layout, on 2026-12-23.** A throwaway Compose project ran the main `compose.yaml` from this branch, with an override that removed Web's, Auth's, and API's host ports and added `caddy:2.10.2` on `127.0.0.1:8088`. Its Caddyfile had the README's path rules, with the Compose service names in place of `127.0.0.1`. All three URL settings were `http://localhost:8088`.
  - `curl`: `/` answered 200 from Web, `/api/auth/ok` 200 from Auth, `/v1/openapi.json` 200 from API, and `POST /api-key/token` 401 `API_KEY_MISSING` from Auth. `/openapi.json` and `/health` fell through to Web's 404.
  - In Chrome, a new person signed up, created an organization, and opened its page. The page listed its channels ("No channels yet"). On a reload, every request went to `localhost:8088` and answered 200: Web's pages and chunks, `/api/auth/get-session`, `/api/auth/token`, `/api/auth/organization/get-full-organization`, `/api/auth/api-key/list`, and API's channels, publications, and scheduler.
  - The project was removed afterwards with its volumes.
- **The README's Caddyfile as written, cookie removal included.** It ran in `caddy:2.10.2`, with its three upstreams replaced by Caddy sites that echo the `Cookie` header and the path. A request with a cookie to `/api/auth/ok` and `/api-key/token` reached Auth's port with the cookie. `/v1/orgs`, `/dashboard`, and `/health` reached API's and Web's ports without it. Every path arrived unchanged.

## Not verified

- The subdomain layout in a browser. The only runtime change is the schema's route, which neither Web nor the MCP server requests. The API suites run Auth and API on separate ports, but start no Web and no browser.
- The browser run with cookie removal. It ran before the Caddyfile removed the `Cookie` header. Neither Web nor API reads a cookie: Web's only use of Auth's session is through credentialed requests to Auth, and API reads only the `authorization` header.
- The one-domain layout over HTTPS, and behind Cloudflare. The checks ran over `http://localhost`.
- MCP at one origin. It joins paths onto its settings the same way Web does, but was not run.

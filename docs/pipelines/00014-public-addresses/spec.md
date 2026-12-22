# Spec 00014 — Serving Pipewhere from subdomains or from one domain

## Decisions

### D1 — Each service owns fixed public paths, so one domain can route by path

Binding: later pipelines that add a route to Web, Auth, or API, such as connecting X, which adds a callback page to Web and routes to API.

Proposed: awaiting operator approval.

| Paths                          | Service |
| ------------------------------ | ------- |
| `/api/auth/*` and `/api-key/*` | Auth    |
| `/v1/*`                        | API     |
| every other path               | Web     |

Auth and API each also serve `/health`, which is for the deployment's own checks and stays off a public proxy.

With these paths, Pipewhere runs behind one domain with no code of its own changed:

- `WEB_URL`, `AUTH_URL`, and `API_URL` all name the same origin.
- A reverse proxy sends each path to its service, passing the path through unchanged.
- Every client builds its addresses from those settings. Web and the MCP server call `${authUrl}/api/auth/token`, `${authUrl}/api-key/token`, and `${apiUrl}/v1/…`. API checks a token's issuer against `AUTH_URL`. The Mastodon and Threads callbacks are `connect/…` on `WEB_URL`.

A shared origin keeps [infrastructure D8](../00001-infrastructure/spec.md): Web and Auth are then the same site, so Auth's `SameSite=Lax` cookie travels with Web's calls. D8's subdomain layout keeps working, and stays the Compose stack's layout.

On one origin, the browser also sends Auth's cookie to Web and to API. Under subdomains neither receives it. Neither reads a cookie: Web holds no session, per [infrastructure D8](../00001-infrastructure/spec.md), and API reads none, per [provider delivery D6](../00004-provider-delivery/spec.md). So the proxy removes the `Cookie` header from requests to them, and Auth's session token still reaches only Auth.

`/api/auth` is Better Auth's default base path. Moving Auth under `/auth` would mean setting Better Auth's `basePath` and changing the paths Web and the MCP server call. Better Auth 1.7.12 uses a base URL that has a path as it is, without adding `/api/auth` (`withPath` in `better-auth/dist/utils/url.mjs`). So `AUTH_URL=https://example.com/auth` alone would send Web's sign-in to `/auth/sign-in/email`, which Auth does not serve. The existing paths already keep the three services apart, so they stay.

A later pipeline is in violation if it:

- serves a Web page or route under `/v1`, `/api/auth`, or `/api-key`;
- serves an Auth route outside `/api/auth` and `/api-key`, other than `/health`;
- serves an API route outside `/v1`, other than `/health`;
- makes Web or API read a cookie, which the one-domain proxy removes.

What would overturn this: a service that must serve a path its prefix cannot hold, such as a provider callback at a fixed address, or a deployment target that cannot route by path.

### D2 — API's schema keeps no alias at its old address

Proposed: awaiting operator approval.

The intent moves the schema to `/v1/openapi.json`. `/openapi.json` now answers 404, with no redirect or alias. The README was its only published address, and no test or client requested it over HTTP.

Mounting API under `/api/v1` stays out of scope. A proxy that strips `/api` could add it without changing API's routes. The schema would then also need a `servers` entry naming that address, or a client generated from it would call `/v1/…` without the prefix.

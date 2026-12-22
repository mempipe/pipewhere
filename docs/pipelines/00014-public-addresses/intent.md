---
status: in-progress
---

# Intent 00014 — Serving Pipewhere from subdomains or from one domain

## Problem

Web, Auth, and API each need a public address. The README documents one layout: a port each on a local stack, or a subdomain each when hosted, such as `app.example.com`, `auth.example.com`, and `api.example.com`.

A staging or standalone server is simpler to run behind one domain, with a reverse proxy sending each path to its service. Nothing says whether Pipewhere works that way, which paths belong to which service, or what `WEB_URL`, `AUTH_URL`, and `API_URL` should be set to.

The services' paths do not overlap today. Auth serves `/api/auth/*` and `/api-key/*`, and API serves `/v1/*` and `/openapi.json`. Web serves everything else. API's schema sits outside `/v1`, so API owns two prefixes where one would do. Nothing stops a later change from making the paths overlap.

The operator asked on 2026-12-23 for both layouts to be supported and documented, with API's schema under `/v1`.

## Proposed outcome

- API serves its schema at `/v1/openapi.json`, so every public API path is under `/v1`.
- The README documents both layouts: a subdomain for each service, and one domain behind a reverse proxy. For each, it gives the three URL settings and which paths go to which service.

This is true when:

- a stack served at one origin through a reverse proxy, with all three URL settings set to that origin, lets a new person sign up, create an organization, and list its channels in Web;
- the subdomain layout still works as it does today.

## Affected users and systems

Operators deploying Pipewhere; API and the README.

## Constraints

- Choosing a layout is configuration only.
- The Compose stack stays the reference deployment, with a port for each service.
- Mounting API under `/api/v1` is out of scope. A proxy that strips `/api` could add it later.
- Shipping a reverse proxy in Compose or in the standalone image is out of scope. The standalone image is [#62](https://github.com/mempipe/pipewhere/issues/62).
- Auth's per-client rate limits behind a proxy are out of scope. They are [#67](https://github.com/mempipe/pipewhere/issues/67).

## Open questions

None.

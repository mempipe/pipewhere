#!/bin/bash
# Runs the standalone setup on fresh volumes in a Compose project of its own,
# checks intent 00013's outcome, and removes that project. Needs port 3000 free,
# and curl and jq:
#   infra/standalone/check.sh
set -euo pipefail
cd "$(dirname "$0")"

url=http://localhost:3000
cookies=$(mktemp)
email=check@example.com password=$(openssl rand -hex 12)

compose() { WEB_URL="$url/" docker compose -p pipewhere-standalone-check "$@"; }
cleanup() { compose down --volumes >/dev/null 2>&1; rm -f "$cookies"; }
trap cleanup EXIT

is() {
    [ "$2" = "$3" ] || { echo "FAIL $1: got '$2', want '$3'"; compose logs --tail 40 app; exit 1; }
    echo "ok   $1"
}
status() { curl -s -o /dev/null -w '%{http_code}' "$@"; }
auth() { curl -s -b "$cookies" -c "$cookies" -H "origin: $url" -H 'content-type: application/json' "$@"; }
sql() { compose exec -T postgres psql -qAt -U postgres -d pipewhere -c "$1"; }

compose up -d --build --wait
is "Web answers" "$(status $url/)" 200
is "Auth answers" "$(status $url/api/auth/ok)" 200
is "API answers" "$(status $url/v1/openapi.json)" 200
is "Auth serves /api-key" "$(curl -s -X POST $url/api-key/token | jq -r .code)" API_KEY_MISSING
is "processes other than Auth, API, and Worker hold no secret" "$(compose exec -T app sh -c '
    for p in /proc/[0-9]*; do
        grep -qE "(PASSWORD|SECRET|_KEY|DATABASE_URL)=[[:alnum:]]" "$p/environ" 2>/dev/null && tr "\0" " " <"$p/cmdline" && echo
    done | sort')" "$(printf 'api serve \nnode src/server.ts \nworker serve ')"

name=check-$RANDOM
auth $url/api/auth/sign-up/email -d "{\"name\":\"Check\",\"email\":\"$email\",\"password\":\"$password\"}" >/dev/null
org=$(auth $url/api/auth/organization/create -d "{\"name\":\"Check\",\"slug\":\"$name\"}" | jq -r .id)
bearer="authorization: Bearer $(auth $url/api/auth/token | jq -r .token)"
is "API reads the new organization" "$(curl -s -H "$bearer" $url/v1/orgs/$org | jq -r .slug)" "$name"

# The channel holds no access, so its publication ends as failed without a call
# to a provider. Reaching failed still takes Worker's poller, Restate, and a run.
channel=chn_${org#*_}
sql "INSERT INTO pipewhere.channel (id, organization_id, provider) VALUES ('$channel', '$org', 'mastodon')"
publications=$url/v1/orgs/$org/publications
publication=$(curl -s "$publications" -H "$bearer" -H 'content-type: application/json' \
    -H "idempotency-key: $(openssl rand -hex 16)" -d "{\"channel_id\":\"$channel\",\"body\":\"Check\"}" | jq -r .id)
state() { curl -s -H "$bearer" "$publications/$publication" | jq -r .state; }
for _ in $(seq 30); do [ "$(state)" = failed ] && break; sleep 1; done
is "a publication runs to its outcome" "$(state)" failed

compose restart >/dev/null 2>&1
compose up -d --wait >/dev/null 2>&1
: >"$cookies"
is "the account signs in after a restart" "$(auth $url/api/auth/sign-in/email -d "{\"email\":\"$email\",\"password\":\"$password\"}" | jq -r .user.email)" "$email"
is "the publication is still there" "$(state)" failed

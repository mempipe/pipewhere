#!/bin/bash
# Runs the standalone setup on fresh volumes in a Compose project of its own,
# checks intent 00013's outcome, and removes its containers and volumes. It keeps
# the images, so the next run is fast, and does not read .env. Needs port 3000
# free, and curl and jq:
#   infra/standalone/check.sh
set -euo pipefail
cd "$(dirname "$0")"

url=http://localhost:3000
cookies=$(mktemp)
email=check@example.com password=$(openssl rand -hex 12)

compose() { WEB_URL="$url/" docker compose -p pipewhere-standalone-check --env-file /dev/null "$@"; }
cleanup() { compose down --volumes >/dev/null 2>&1; rm -f "$cookies"; }
[ -z "$(compose ps -aq)" ] || { echo "The project pipewhere-standalone-check exists. Another check is running, or one was killed."; exit 1; }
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
secrets() { compose exec -T app sh -c 'cat /secrets/password; echo; sed "s/.*=//" /data/secrets.env'; }
secrets=$(secrets)
is "the app has its five secrets" "$(echo "$secrets" | grep -c .)" 5
# The one line expected is the user's name, printed last, which shows that the
# command ran to its end.
for user in web caddy; do
    is "$user can read none of them" "$(compose exec -T -u $user app sh -c \
        'cat /secrets/* /data/* /tmp/*.env /proc/[0-9]*/environ 2>/dev/null; echo; echo "user=$(id -un)"' |
        grep -acFf <(echo "user=$user"; echo "$secrets"))" 1
done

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

compose restart
compose up -d --wait
: >"$cookies"
is "the account signs in after a restart" "$(auth $url/api/auth/sign-in/email -d "{\"email\":\"$email\",\"password\":\"$password\"}" | jq -r .user.email)" "$email"
is "the publication is still there" "$(state)" failed
is "the secrets are the same" "$([ "$(secrets)" = "$secrets" ] && echo yes)" yes

#!/bin/sh
# Reads the app's settings, sets the database up, and hands the container to
# process-compose. process-compose passes its environment to every process, so
# the secrets go into files that only root reads: one for Auth, and one for API
# and Worker.
set -eu

secrets=/data/secrets.env
umask 077

random() { od -An -N"$1" -tx1 /dev/urandom | tr -d ' \n'; }

# The app's own secrets, per 00013 D3: generated once, and kept in its volume.
# CREDENTIALS_KEY decrypts stored channel access, so losing this file means
# connecting every channel again.
if [ ! -f "$secrets" ]; then
    cat > "$secrets.new" <<END
AUTH_DB_PASSWORD=$(random 24)
API_DB_PASSWORD=$(random 24)
BETTER_AUTH_SECRET=$(random 24)
CREDENTIALS_KEY=$(random 32)
END
    mv "$secrets.new" "$secrets"
fi
. "$secrets"

# Caddy serves Web, Auth, and API at one address. Clients join paths onto it as
# strings, so it must not end in a slash.
: "${WEB_URL:?set WEB_URL to the address a browser uses to reach Pipewhere}"
export WEB_URL="${WEB_URL%/}"
export AUTH_URL="$WEB_URL" API_URL="$WEB_URL"

# The defaults name the containers in infra/standalone/compose.yaml.
export RESTATE_INGRESS_URL="${RESTATE_INGRESS_URL:-http://restate:8080}"
export RESTATE_ADMIN_URL="${RESTATE_ADMIN_URL:-http://restate:9070}"
# Where Restate reaches Worker in this container.
export WORKER_URL="${WORKER_URL:-http://app:9080}"
database="${POSTGRES_HOST:-postgres}:${POSTGRES_PORT:-5432}/${POSTGRES_DB:-pipewhere}"

if [ -z "${POSTGRES_PASSWORD:-}" ] && [ -n "${POSTGRES_PASSWORD_FILE:-}" ]; then
    POSTGRES_PASSWORD=$(cat "$POSTGRES_PASSWORD_FILE")
fi
: "${POSTGRES_PASSWORD:?set POSTGRES_PASSWORD or POSTGRES_PASSWORD_FILE to the password of the database superuser}"
PGPASSWORD="$POSTGRES_PASSWORD" psql "postgres://${POSTGRES_USER:-postgres}@$database" \
    -v auth_password="$AUTH_DB_PASSWORD" -v api_password="$API_DB_PASSWORD" \
    -f /opt/pipewhere/setup.sql

cat > /tmp/auth.env <<END
DATABASE_URL=postgres://pipewhere_auth:$AUTH_DB_PASSWORD@$database
BETTER_AUTH_SECRET=$BETTER_AUTH_SECRET
END
cat > /tmp/api.env <<END
DATABASE_URL=postgres://pipewhere_api:$API_DB_PASSWORD@$database
CREDENTIALS_KEY=$CREDENTIALS_KEY
THREADS_APP_SECRET=${THREADS_APP_SECRET:-}
END
# An operator may have set any of these on the container, which exports it.
unset POSTGRES_PASSWORD THREADS_APP_SECRET AUTH_DB_PASSWORD API_DB_PASSWORD BETTER_AUTH_SECRET CREDENTIALS_KEY

exec process-compose up --config=/opt/pipewhere/process-compose.yaml \
    --tui=false --no-server --ordered-shutdown

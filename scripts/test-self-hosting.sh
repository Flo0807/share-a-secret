#!/usr/bin/env bash
# Exercise the release image and the published Compose files in a disposable project.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
export TEST_IMAGE=${1:?Pass a locally built release image tag}
docker image inspect "$TEST_IMAGE" >/dev/null
unset COMPOSE_FILE COMPOSE_ENV_FILES POSTGRES_PASSWORD MIGRATOR_PASSWORD APP_PASSWORD SECRET_KEY_BASE
export COMPOSE_PROJECT_NAME="sas-test-$(openssl rand -hex 8)"
export APP_PORT=0 PHX_HOST=localhost
work=$(mktemp -d)
cd "$work"
cleanup() {
  docker compose down --volumes --remove-orphans >/dev/null 2>&1 || true
  rm -rf "$work"
}
trap cleanup EXIT
cp "$root/compose.example.yml" compose.yaml
cp "$root"/docs/self-hosting/docker-compose/*.sh .
sh configure.sh localhost
if sh configure.sh localhost 2>/dev/null; then echo 'Replaced existing credentials' >&2; exit 1; fi

cat > compose.override.yaml <<'YAML'
services:
  app:
    image: ${TEST_IMAGE}
    pull_policy: never
  migrate:
    image: ${TEST_IMAGE}
    pull_policy: never
  proxy:
    image: caddy:2.11
    ports:
      - "127.0.0.1::443"
    volumes:
      - ./Caddyfile:/etc/caddy/Caddyfile:ro
YAML
# Caddy automatically issues a local certificate for localhost.
sed 's/secrets.example.com/localhost/g; s/127.0.0.1:4000/app:4000/' \
  "$root/docs/self-hosting/proxies/Caddyfile" > Caddyfile

docker compose config --quiet
docker compose up -d
db() {
  docker compose exec -T database psql -XAt -U postgres -d share_a_secret -v ON_ERROR_STOP=1 "$@"
}
http="http://$(docker compose port app 4000)"
https="https://localhost:$(docker compose port proxy 443 | awk -F: '{print $NF}')"
expect_status() {
  local url=$1 expected=$2 status
  for i in {1..30}; do
    status=$(curl --silent --max-time 3 -o /dev/null -w '%{http_code}' "$url" || true)
    if [[ "$status" == "$expected" ]]; then return 0; fi
    sleep 1
  done
  echo "Expected HTTP $expected from $url, got $status" >&2
  docker compose ps --all
  exit 1
}

expect_status "$http/livez" 200
expect_status "$http/readyz" 200
expect_status "$http/" 301
[[ $(db -c "SELECT pg_get_userbyid(relowner) FROM pg_class WHERE oid='public.secrets'::regclass") == share_migrator ]]
[[ $(db -c "SELECT NOT rolsuper AND NOT rolcreatedb AND NOT rolcreaterole FROM pg_roles WHERE rolname='share_app'") == t ]]
[[ $(db -c "SELECT has_schema_privilege('share_app','public','CREATE') OR has_table_privilege('share_app','schema_migrations','DELETE')") == f ]]
db -c 'SET ROLE share_app; SELECT id FROM public.secrets LIMIT 0 FOR UPDATE' >/dev/null
node "$root/scripts/self-hosting-browser.mjs" "$https"

# A database outage must withdraw traffic without restarting a healthy process.
# Docker can allocate a new ephemeral port on container restart.
http="http://$(docker compose port app 4000)"
docker compose stop database
expect_status "$http/readyz" 503
expect_status "$http/livez" 200
docker compose start database
expect_status "$http/readyz" 200
# Exercise verified TLS against a real PostgreSQL server and a disposable CA.
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj '/CN=Compose test CA' \
  -keyout ca.key -out ca.pem 2>/dev/null
openssl req -new -newkey rsa:2048 -nodes -subj '/CN=database' \
  -keyout db.key -out db.csr 2>/dev/null
printf 'subjectAltName=DNS:database\nextendedKeyUsage=serverAuth\n' > extensions
openssl x509 -req -in db.csr -CA ca.pem -CAkey ca.key -CAcreateserial \
  -out db.pem -days 1 -extfile extensions
chmod 644 ca.pem
docker compose cp db.pem database:/tmp/db.pem
docker compose cp db.key database:/tmp/db.key
docker compose exec -T -u root database sh -ec '
  chown postgres:postgres /tmp/db.pem /tmp/db.key
  chmod 600 /tmp/db.pem /tmp/db.key'
db -c "ALTER SYSTEM SET ssl_cert_file = '/tmp/db.pem'" \
   -c "ALTER SYSTEM SET ssl_key_file = '/tmp/db.key'" \
   -c "ALTER SYSTEM SET ssl = 'on'" -c 'SELECT pg_reload_conf()' >/dev/null
docker compose run --rm --no-deps -v "$PWD/ca.pem:/tmp/ca.pem:ro" \
  -e DATABASE_CA_CERT_FILE=/tmp/ca.pem migrate sh -ec '
    DATABASE_URL="$DATABASE_URL?sslmode=require" /app/bin/share_secret eval "$1"
  ' sh 'Application.load(:share_secret)
    Ecto.Migrator.with_repo(ShareSecret.Repo, fn repo ->
      [[true]] = repo.query!("SELECT ssl FROM pg_stat_ssl WHERE pid = pg_backend_pid()").rows
    end)'
if docker compose run --rm --no-deps migrate sh -ec '
    DATABASE_URL="$DATABASE_URL?ssl=true" /app/bin/migrate
  ' > untrusted-ca.log 2>&1; then
  echo 'An unknown database CA was accepted' >&2
  exit 1
fi
grep -Eiq 'unknown.ca' untrusted-ca.log

# Check privacy backups, a controlled full backup and refusal on a populated target.
db -c "INSERT INTO public.secrets (id, secret, inserted_at, expires_at)
       VALUES (gen_random_uuid(), 'disposable legacy fixture', now(), now() + interval '1 hour')" >/dev/null
sh backup.sh private.dump
if sh backup.sh --full unsafe.dump 2>/dev/null; then exit 1; fi
docker compose stop app proxy
sh backup.sh --full migration.dump
if sh restore.sh private.dump 2>/dev/null; then exit 1; fi
for archive in private.dump migration.dump; do
  # Only the randomly named project created for this invocation is removed.
  docker compose down --volumes
  docker compose up -d --wait database
  sh restore.sh "$archive"
  expected=0
  if [[ "$archive" == migration.dump ]]; then expected=1; fi
  [[ $(db -c 'SELECT count(*) FROM public.secrets') == "$expected" ]]
  [[ $(db -c "SELECT pg_get_userbyid(relowner) FROM pg_class WHERE oid='public.secrets'::regclass") == share_migrator ]]
done
docker compose up -d --wait app
expect_status "http://$(docker compose port app 4000)/readyz" 200

# Exercise the old database name, PostgreSQL 17 mount and pre-0.9 schema.
docker compose down --volumes
cat > legacy.yaml <<'YAML'
services:
  database:
    image: postgres:17-alpine
    environment:
      POSTGRES_DB: postgres
      POSTGRES_USER: postgres
      POSTGRES_PASSWORD: ${POSTGRES_PASSWORD}
    volumes:
      - old_data:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD", "pg_isready", "-h", "127.0.0.1", "-U", "postgres"]
      interval: 2s
      retries: 15
volumes:
  old_data:
YAML
export COMPOSE_FILE=legacy.yaml
docker compose up -d --wait database
docker compose exec -T database psql -X -U postgres -v ON_ERROR_STOP=1 <<'SQL'
CREATE TABLE schema_migrations (version bigint PRIMARY KEY, inserted_at timestamp);
INSERT INTO schema_migrations VALUES (20231009145233, now());
CREATE TABLE secrets (id uuid PRIMARY KEY, secret text NOT NULL,
  expires_at timestamp NOT NULL, inserted_at timestamp NOT NULL);
INSERT INTO secrets VALUES (gen_random_uuid(), 'legacy row', now() + interval '1 hour', now());
SQL
sh backup.sh --full pg17.dump
docker compose down --volumes
unset COMPOSE_FILE
docker compose up -d --wait database
sh restore.sh pg17.dump
docker compose up -d --wait app
[[ $(db -c "SELECT count(*) FROM secrets WHERE format_version = 0 AND secret = 'legacy row'") == 1 ]]
expect_status "http://$(docker compose port app 4000)/readyz" 200
echo 'Compose release checks passed.'

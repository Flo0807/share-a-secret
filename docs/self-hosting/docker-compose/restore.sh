#!/bin/sh
# Run only in a freshly initialized target Compose project.
set -eu
if [ "$#" -ne 1 ] || [ ! -f "$1" ] || [ ! -s "$1" ] || [ -L "$1" ]; then
  echo "Usage: $0 BACKUP.dump (non-empty regular file)" >&2
  exit 2
fi
services=$(docker compose ps --status running --services)
if [ "$services" != database ]; then
  echo 'Start only the fresh database with docker compose up -d --wait database' >&2
  exit 1
fi

# Use the new table owner's login even if the source used a different name.
# The restore has no administrative connection and cannot create roles.
state=$(docker compose exec -T database sh -eu -c '
  export PGPASSWORD="$MIGRATOR_PASSWORD"
  exec psql -XAt -v ON_ERROR_STOP=1 -h 127.0.0.1 -U share_migrator -d "$POSTGRES_DB"
' <<'SQL'
SELECT has_schema_privilege('share_migrator', 'public', 'CREATE')
  AND has_database_privilege('share_app', current_database(), 'CONNECT')
  AND NOT EXISTS (
    SELECT FROM pg_namespace
    WHERE nspname NOT IN ('information_schema', 'public') AND nspname !~ '^pg_'
  )
  AND NOT EXISTS (SELECT FROM pg_class WHERE relnamespace = 'public'::regnamespace)
  AND NOT EXISTS (SELECT FROM pg_proc WHERE pronamespace = 'public'::regnamespace)
  AND NOT EXISTS (SELECT FROM pg_type WHERE typnamespace = 'public'::regnamespace);
SQL
)
if [ "$state" != t ]; then
  echo 'Refusing to restore into a non-empty or incorrectly initialized database' >&2
  exit 1
fi
docker compose exec -T database sh -eu -c '
  export PGPASSWORD="$MIGRATOR_PASSWORD"
  exec pg_restore --exit-on-error --single-transaction --no-owner --no-acl \
    -h 127.0.0.1 -U share_migrator -d "$POSTGRES_DB"
' < "$1"
echo 'Restore complete. The application remains stopped.'

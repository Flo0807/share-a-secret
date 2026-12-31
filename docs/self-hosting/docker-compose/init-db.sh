#!/bin/sh
# Called by the PostgreSQL image only when initializing an empty data directory.
(
  set -eu
  psql -X -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<'SQL'
\getenv migrator_password MIGRATOR_PASSWORD
\getenv app_password APP_PASSWORD
BEGIN;
CREATE ROLE share_migrator LOGIN PASSWORD :'migrator_password';
CREATE ROLE share_app LOGIN PASSWORD :'app_password';
REVOKE ALL ON DATABASE share_a_secret FROM PUBLIC;
GRANT CONNECT ON DATABASE share_a_secret TO share_migrator, share_app;
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
GRANT USAGE, CREATE ON SCHEMA public TO share_migrator;
GRANT USAGE ON SCHEMA public TO share_app;
COMMIT;
SQL
)

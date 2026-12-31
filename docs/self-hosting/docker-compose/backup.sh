#!/bin/sh
# Run in the source Compose directory. The default omits all secret rows.
set -eu
umask 077

full=no
if [ "${1:-}" = --full ]; then
  full=yes
  shift
fi
if [ "$#" -gt 1 ]; then
  echo "Usage: $0 [--full] [OUTPUT.dump]" >&2
  exit 2
fi
output=${1:-"./share-a-secret-$(date -u +%Y%m%dT%H%M%SZ).dump"}
case "$output" in /*) ;; *) output="./$output" ;; esac
if [ -e "$output" ] || [ -L "$output" ]; then
  echo 'Refusing to overwrite an existing backup' >&2
  exit 1
fi

services=$(docker compose ps --status running --services)
if [ "$full" = yes ] && printf '%s\n' "$services" | grep -Eq '^(app|migrate|permissions)$'; then
  echo 'Stop the application and migration jobs before a full backup' >&2
  exit 1
fi

tmp=$(mktemp "$output.partial.XXXXXX")
trap 'rm -f "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
set --
if [ "$full" = no ]; then set -- --exclude-table-data=public.secrets; fi
docker compose exec -T database sh -eu -c '
  exec pg_dump --format=custom --no-owner --no-acl "$@" \
    --username="$POSTGRES_USER" --dbname="$POSTGRES_DB"
' sh "$@" > "$tmp"

# Read the entire archive and publish without overwriting an existing file.
docker compose exec -T database pg_restore --file=/dev/null < "$tmp"
ln "$tmp" "$output"
printf 'Backup written to %s\n' "$output"

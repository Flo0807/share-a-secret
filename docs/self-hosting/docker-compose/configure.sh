#!/bin/sh
# Run in a private deployment directory. Never replace an existing signing key.
set -euC
umask 077
host=${1:-}
case "$host" in
  ""|*[!a-zA-Z0-9.-]*|.*|*.|*..*) echo "Usage: sh configure.sh secrets.example.com" >&2; exit 1 ;;
esac
if [ -e .env ] || [ -L .env ]; then
  echo 'Refusing to overwrite an existing .env' >&2
  exit 1
fi

admin=$(openssl rand -hex 32)
migrator=$(openssl rand -hex 32)
app=$(openssl rand -hex 32)
key=$(openssl rand -hex 64)
cat > .env <<EOF_ENV
POSTGRES_PASSWORD=$admin
MIGRATOR_PASSWORD=$migrator
APP_PASSWORD=$app
SECRET_KEY_BASE=$key
PHX_HOST=$host
APP_PORT=4000
EOF_ENV

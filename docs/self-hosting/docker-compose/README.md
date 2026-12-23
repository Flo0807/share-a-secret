# Docker Compose

This example runs Share a Secret and PostgreSQL on one Linux `amd64` host.
You need Docker Engine with Compose v2, OpenSSL, a public DNS record and an
HTTPS reverse proxy. The application port is bound to `127.0.0.1`, so put the
proxy in front of it before making the service available on the internet.

## Install

Create a fresh private directory outside any Git checkout. Download the raw
[compose.example.yml](../../../compose.example.yml) file there as
`compose.yaml`, then run all commands below in that directory. The database
password uses hexadecimal characters so it can be embedded safely in
`DATABASE_URL`.

```bash
(
    set -euC
    umask 077
    if [ -e .env ] || [ -L .env ]; then
        printf '%s\n' 'Refusing to overwrite an existing .env' >&2
        exit 1
    fi
    cat > .env <<EOF
POSTGRES_USER=share_a_secret
POSTGRES_PASSWORD=$(openssl rand -hex 32)
POSTGRES_DB=share_a_secret
SECRET_KEY_BASE=$(openssl rand -hex 64)
PHX_HOST=secrets.example.com
APP_PORT=4000
EOF
)
```

Replace `secrets.example.com` with the public hostname you will use. Keep
`.env` private. The Compose file deliberately fails when one of the required
values is missing. `SECRET_KEY_BASE` must remain stable for the lifetime of an
installation because it signs the application's cookies.

Validate the rendered configuration before starting anything:

```bash
docker compose config --quiet
```

Start PostgreSQL, run the release migrations, and then start the application:

```bash
docker compose up -d
docker compose ps
docker compose logs --tail=100 migrate app
```

The `app` service waits for PostgreSQL's health check and for the one-shot
`migrate` service to exit successfully. The application listens on
`127.0.0.1:4000` by default. Check the local endpoint with
`curl --fail http://127.0.0.1:4000/` while setting up the proxy.

## HTTPS reverse proxy

Terminate TLS at a reverse proxy on the same host and forward requests to
`http://127.0.0.1:4000`. Keep WebSocket upgrade headers enabled because Phoenix
LiveView uses WebSockets. For example, Caddy can handle certificates and
WebSocket forwarding with:

```text
secrets.example.com {
    reverse_proxy 127.0.0.1:4000
}
```

Only publish the HTTPS listener from the proxy. Do not expose the container's
plain HTTP port directly to the internet.

## Data and updates

PostgreSQL data lives in the named `postgres_data` volume. `docker compose
down` keeps that volume. Do not use `docker compose down -v` unless you intend
to delete the database. Before running the backup command, create a private
directory with mode `700` such as `$HOME/share-a-secret-backups` outside the
deployment directory:

```bash
(
    set -eu
    umask 077
    backup_file="$(mktemp "$HOME/share-a-secret-backups/share-a-secret-XXXXXX.sql")"
    docker compose exec -T database sh -c 'pg_dump -U "$POSTGRES_USER" "$POSTGRES_DB"' \
      > "$backup_file"
    printf 'Backup written to %s\n' "$backup_file"
)
```

To update the application, change the tag for both `app` and `migrate` in
`compose.yaml`, pull both images, stop the application and bring the stack up.
Compose recreates the changed one-shot `migrate` service and starts `app` only
after it exits successfully:

```bash
docker compose pull app migrate
docker compose stop app
docker compose up -d
docker compose ps
```

Review release notes before changing the PostgreSQL major version. The
included example pins the application to `0.8.0`; change that tag deliberately
when upgrading.

See the other deployment examples and the [self-hosting overview](../../../README.md#self-hosted).

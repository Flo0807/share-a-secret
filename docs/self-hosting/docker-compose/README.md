# Docker Compose

This guide installs Share a Secret 0.9.0 with PostgreSQL 18 on one Linux
AMD64 or ARM64 host. Use Docker Engine with Compose v2.24.4 or newer, OpenSSL,
curl, a DNS record and an HTTPS proxy. Only the proxy should be publicly
reachable. Review [security and access](../security.md) first.

**Existing deployment?** Follow [the upgrade procedure](../backup-and-restore.md)
before changing the Compose project, passwords or volume. PostgreSQL 18 uses a
different data layout. Starting a new project can silently select a new volume.

## Install

From a checkout of this release, copy the following files into a **new private
directory** outside Git. Alternatively, download the raw [Compose file](../../../compose.example.yml)
as `compose.yaml` and the four scripts linked below into the same directory.

```bash
install -d -m 700 "$HOME/share-a-secret"
cp compose.example.yml "$HOME/share-a-secret/compose.yaml"
cp docs/self-hosting/docker-compose/*.sh "$HOME/share-a-secret/"
cd "$HOME/share-a-secret"
chmod 644 init-db.sh
sh configure.sh secrets.example.com
docker compose config --quiet
```

Replace `secrets.example.com` with your hostname. [configure.sh](configure.sh)
writes a private `.env` once. It generates independent hexadecimal passwords for
the administrator, migrator and web login, plus a signing key. Keep the file
private and stable. Shell variables override values in `.env`. Avoid running
`docker compose config` without `--quiet` because its output includes secrets.

## Start and verify

For a containerized proxy, follow [the Traefik instructions](../proxies/README.md#dockerized-traefik-proxy)
**before** starting the stack. Keep using the overlay for updates. For a proxy
running on the host, use the base configuration below.

```bash
docker compose up -d
docker compose ps --all
docker compose logs --tail=50 migrate permissions
curl --fail --retry 10 --retry-connrefused --retry-delay 2 http://127.0.0.1:4000/readyz
```

- `database` runs [init-db.sh](init-db.sh) on an empty volume. The file
  contains no credentials and must be readable by the container's PostgreSQL user.
- `migrate` waits for PostgreSQL, then runs the release migrations as
  `share_migrator`. The `permissions` service grants [runtime access](../database.md#grant-access-after-migration).
  Both should exit with code zero.
- `app` starts with restricted credentials and binds to `127.0.0.1:4000`.
  To change the host port, update `APP_PORT` in `.env`, the proxy upstream and
  the test URL. PostgreSQL has no published port.

Configure [Caddy or nginx](../proxies/README.md#host-proxy) on the host,
then [verify the deployment](../README.md#verify-the-deployment) through
HTTPS. The default `TRUST_PROXY_HEADERS=true` requires a trusted local host and
a proxy that replaces forwarded headers. Limit access to Docker and the host.

## Maintain the installation

Data is in the project's `postgres_data` volume mounted at `/var/lib/postgresql`.
`docker compose down` keeps it. Adding `-v` deletes the database.
Use [backup.sh](backup.sh) and [restore.sh](restore.sh) according to the
[recovery guide](../backup-and-restore.md). Default backups omit secret rows.

For a subsequent **application-only** upgrade, read the release notes, update
the single `x-release` image in `compose.yaml` and allow downtime. Pull first.
Stop all writers before a full migration backup. Use a new backup file each time.

```bash
set -e
docker compose config --quiet
docker compose pull app migrate
docker compose stop app
install -d -m 700 "$HOME/share-a-secret-backups"
sh backup.sh --full "$HOME/share-a-secret-backups/before-$(date -u +%Y%m%dT%H%M%SZ).dump"
docker compose up -d
docker compose ps --all
```

Verify the new deployment and dispose of the full backup under your retention
policy. If migration or grants fail, leave the app stopped. Check the failed
service's logs, resolve the issue and rerun `docker compose up -d`. Recover
forward after schema changes. Never start a legacy writer on the new schema.

### Rotate credentials

Changing `.env` alone does not change passwords on an initialized volume.
Stop the app, prepare new hexadecimal passwords in a private password manager
and run `docker compose exec database psql -U postgres -d share_a_secret`.
Use `\password share_app`, `\password share_migrator` or `\password postgres`
for the role being rotated. Update the matching `APP_PASSWORD`,
`MIGRATOR_PASSWORD` or `POSTGRES_PASSWORD` in `.env`. Run `docker compose up -d`
to recreate affected containers and verify the service. Rotate
`SECRET_KEY_BASE` separately if compromised. This ends existing sessions.

[Troubleshooting](../troubleshooting.md) · [Self-hosting overview](../README.md)

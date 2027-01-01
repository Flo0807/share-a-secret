# Backup, restore and upgrades

A database restore can **reactivate a used link**. A backup taken before the
claim still contains the row. Someone with the original complete link could
claim it again before its expiry. The same risk applies to point-in-time
recovery, replicas promoted with lost writes and storage snapshots. Rotating
`SECRET_KEY_BASE` only invalidates sessions.

Choose a recovery policy **before** accepting secrets.

| Policy | What survives recovery | Trade-off |
| --- | --- | --- |
| Default, omit all rows of `public.secrets` | Schema and migration history | All outstanding links stop working. A restore cannot revive a claimed row. |
| Full, for a controlled migration | Encrypted rows, timestamps and claim verifiers | A stale copy can undo deletions. Stop all writers until cutover. |

On managed PostgreSQL, review automated snapshots and WAL retention separately.
To retain one-time semantics after an uncertain recovery, keep the restored
database isolated and start with an empty secrets table. Do not reconnect a
historical copy to live traffic. Treat both legacy and browser-encrypted data as
confidential. Keep backups encrypted, store keys separately, restrict access
and set the shortest retention your recovery policy allows. Test restores in a
separate project and remove temporary full copies after verification.

## Back up a Compose project

Run [backup.sh](docker-compose/backup.sh) in the source deployment directory.
It uses PostgreSQL tools inside `database` and the container's existing
`POSTGRES_USER` and `POSTGRES_DB`. It validates each custom-format archive
before publishing it with private permissions. It never replaces an existing
file. Store archives on a private filesystem that supports hard links.

```bash
install -d -m 700 "$HOME/share-a-secret-backups"
sh backup.sh "$HOME/share-a-secret-backups/metadata-$(date -u +%Y%m%dT%H%M%SZ).dump"
```

By default the script uses [`--exclude-table-data=public.secrets`](https://www.postgresql.org/docs/18/app-pgdump.html).
Check that your provider's backups follow the same policy if required.
A full migration backup needs the explicit `--full` opt-in shown below.
Stop any additional writers outside Compose yourself.

## Upgrade from 0.8.0 or migrate a PostgreSQL 17 volume

1. Record the original Compose directory, project name, volume mounts,
   PostgreSQL version, database name, image, hostname and private credentials.
   Preserve the old directory and volume. PostgreSQL 18 uses
   [a different mount point](https://github.com/docker-library/docs/blob/master/postgres/README.md#pgdata).
   Do not attach a PostgreSQL 17 data directory to a PostgreSQL 18 container.
   If your old server will not start, use the matching original major version
   and data directory on an isolated copy or recover a known good dump.
2. Copy the new `backup.sh` into the **old** deployment directory. Block incoming
   traffic, stop writers and leave the old database running. For installations
   with the original two services, run the following there.

   ```bash
   set -e
   install -d -m 700 "$HOME/share-a-secret-backups"
   docker compose stop app
   sh backup.sh --full "$HOME/share-a-secret-backups/before-090.dump"
   ```

3. In a **different project**, follow [Install](docker-compose/README.md#install)
   up to `docker compose config --quiet`. Use a fresh project name and volume.
   Keep the hostname and an existing private signing key if safe. Replace
   published defaults, weak or exposed values. The new roles use fresh
   passwords. Do not start the app or migration service yet.
4. Restore the just-created dump using the procedure below. Verify the new
   deployment through a private test route before switching the proxy. The old
   instance must stay stopped. Never let both copies accept claims.

## Restore into an empty database

In the newly configured deployment, start only PostgreSQL. Set `archive` to
the selected private archive, for example the full dump from step 2.

```bash
set -e
archive="$HOME/share-a-secret-backups/before-090.dump"
docker compose up -d --wait database
sh restore.sh "$archive"
docker compose up -d
docker compose ps --all
docker compose logs --tail=50 migrate permissions
```

[restore.sh](docker-compose/restore.sh) refuses other running services and
checks the target roles and empty application schema. It uses the restricted
`share_migrator` login and `pg_restore --single-transaction --exit-on-error
--no-owner --no-acl`. Restore only trusted archives. The subsequent Compose
startup migrates the schema and reapplies web permissions. Check the
[verification steps](docker-compose/README.md#start-and-verify) before allowing traffic.

If restoration fails, keep traffic off, inspect the error and retry on an
empty target. Before cutover, the original installation can resume on its own
untouched volume if no new writes or claims were accepted. After cutover,
[recover forward](../client-encryption.md#legacy-migration). Starting 0.8.0
against the migrated database or reverting to an old snapshot can lose new
links and undo claims. Old query-string links may remain valid for up to 14
days after the last legacy writer stopped.

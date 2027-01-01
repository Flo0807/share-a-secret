# PostgreSQL for Swarm, Kubernetes and other platforms

[Compose](docker-compose/README.md) creates a private PostgreSQL 18 instance and
roles automatically. Use the steps below for an external database. Make it
reachable only from the deployment and its administrators. Allow ten connections
per running web instance by default, plus migration and administrative headroom.
Use a direct connection for migrations so the migration lock stays on one session.

## Create roles once

On a **new, dedicated database**, connect with an administrative account using
`psql`. Adapt the database name and role names to the provider. Use separate
random passwords, stored in a secret manager. The two `\password` prompts keep
them out of command history. Managed services may require creating the database
or roles through their control panel.

```sql
\set ON_ERROR_STOP on
CREATE ROLE share_migrator LOGIN;
CREATE ROLE share_app LOGIN;
\password share_migrator
\password share_app
CREATE DATABASE share_a_secret;
\connect share_a_secret
REVOKE ALL ON DATABASE share_a_secret FROM PUBLIC;
GRANT CONNECT ON DATABASE share_a_secret TO share_migrator, share_app;
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
GRANT USAGE, CREATE ON SCHEMA public TO share_migrator;
GRANT USAGE ON SCHEMA public TO share_app;
```

For an existing database, retain the account that owns the existing tables for
migrations or transfer their ownership under administrator supervision first.
Do not recreate the database. Review custom grants and other clients before
changing privileges.

## Connect over TLS

Use separate URLs for migration and web processes. Percent-encode reserved
characters in the username and password. Use the DNS name on the server certificate.

```text
ecto://share_migrator:PASSWORD@db.example.org:5432/share_a_secret?ssl=true
ecto://share_app:PASSWORD@db.example.org:5432/share_a_secret?ssl=true
```

The image includes system CA certificates. For a private issuer, mount a readable
PEM CA bundle into **both** processes and set `DATABASE_CA_CERT_FILE` to its
absolute path. Keep `ssl=true` in both URLs. The driver checks the certificate
chain and server name. Fix the trust chain or hostname if verification fails.

In 0.9.0, `sslmode=require` and `sslmode=verify-full` also select verified TLS.
Prefer `ssl=true` for Ecto. Older images could ignore `sslmode=require`. An
absent TLS setting, `ssl=false` or `sslmode=disable` uses plaintext. The Compose
example uses this only on a private single-host network. Duplicate or unsupported
TLS modes stop startup.

## Grant access after migration

Run `/app/bin/migrate` with the migration URL. **After it succeeds**, connect to
the same database as the table owner and run this grant before starting the app.
Repeat it after a restore that discards permissions.

```sql
GRANT SELECT, INSERT, DELETE, UPDATE (format_version)
ON public.secrets TO share_app;
```

The app deletes claimed and expired rows. The legacy reader uses
[`SELECT FOR UPDATE`](https://www.postgresql.org/docs/18/sql-select.html),
which requires update permission on at least one column. The constrained format
discriminator is sufficient. The app needs no schema creation privileges,
superuser privileges or access to the migration table.

Use the web URL for `/app/bin/server`. From an administrative connection,
check the [TLS status](https://www.postgresql.org/docs/18/monitoring-stats.html#MONITORING-PG-STAT-SSL-VIEW)
of the **app connections**. Expect rows with `ssl = true` on external databases.
A connection pooler has two separate network hops. Check both.

```sql
SELECT a.usename, s.ssl, s.version, count(*)
FROM pg_stat_activity AS a JOIN pg_stat_ssl AS s USING (pid)
WHERE a.usename IN ('share_app', 'share_migrator')
GROUP BY a.usename, s.ssl, s.version;
```

## Rotate access

Stop writers or arrange overlapping credentials with your provider. Change the
role password with `\password share_app`, replace its URL in the secret store,
recreate the web process and verify readiness and link creation. Repeat for
`share_migrator` and verify it with a migration run during maintenance. Retire
the old credentials once the new ones work. If using a replacement migration
role, transfer table ownership as well.

[Self-hosting overview](README.md) · [Recovery](backup-and-restore.md)

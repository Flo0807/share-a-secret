# Self-hosting UnfoldOnce

Run `ghcr.io/flo0807/unfoldonce:0.9.0` on Linux AMD64 or ARM64. Each guide
starts one web instance, keeps the database private and terminates HTTPS at a
trusted proxy. The app requires a dedicated hostname, WebSockets and a browser
with Web Crypto. It has no built-in accounts. Decide who may reach it before
opening the proxy to the internet.

| Start here | You provide | The guide sets up |
| --- | --- | --- |
| [Docker Compose](docker-compose/README.md) | One Docker host and DNS | PostgreSQL 18, roles, migrations, app and a choice of proxies |
| [Docker Swarm](docker-swarm/README.md) | A Swarm, external PostgreSQL and HTTPS proxy | Versioned secrets, private overlay, migration task and web service |
| [Kubernetes](kubernetes/README.md) | A cluster, external PostgreSQL, Ingress controller and certificate | Secrets, migration Job, Deployment, Service, Ingress and network isolation |

**Upgrading an existing Share a Secret installation?** Read [backup and recovery](backup-and-restore.md)
before changing volumes or starting a new image. The [browser encryption migration](../client-encryption.md#legacy-migration)
is forward-only. Stop old writers before migrating and keep them offline once
the new version starts. Restoring an old database can reactivate used links.

## Plan the deployment

- Review [security and access](security.md), select a [reverse proxy](proxies/README.md)
  and decide whether the service should be reachable only over a VPN or behind SSO.
- For an external database, set up [PostgreSQL roles and verified TLS](database.md).
  The migration process owns the tables. The server uses a restricted login.
- For a small installation, start with 1 vCPU and 1 GiB RAM for a dedicated
  Compose host, then measure under load. Budget 256–512 MiB for the app, plus
  PostgreSQL, the proxy and the OS. These are starting estimates. Monitor disk,
  WAL, free connections and memory. Each link stores a separate encrypted copy
  of up to 65,536 bytes of input, plus overhead. Deleting a row does not
  immediately shrink database files or erase snapshots.
- Pin a release for both processes. Check [release notes](https://github.com/Flo0807/unfoldonce/releases)
  before upgrading. Use the immutable `0.9.0` tag for this migration and do not
  switch a running deployment to an unreviewed moving tag. The legacy
  `share-a-secret:latest` image remains on the pre-0.9 release for installations
  that have not opted into the forward-only migration.

## Runtime settings

These settings also apply to other container platforms. Use the same hostname
and signing key for both processes. Supply exactly one source for each secret,
either a value or a path to a mounted file readable by UID 65534. Values are
loaded at startup. Do not paste rendered configurations into support requests.

| Setting | Meaning |
| --- | --- |
| `PHX_HOST` | Public hostname such as `secrets.example.com`, without scheme, path or port. Serve at `/` on HTTPS port 443. |
| `SECRET_KEY_BASE` or `SECRET_KEY_BASE_FILE` | Stable, private signing key. Generate once with `openssl rand -hex 64`. Rotation invalidates sessions. |
| `DATABASE_URL` or `DATABASE_URL_FILE` | PostgreSQL URL for the process's own role. Use `?ssl=true` for a remote database. |
| `DATABASE_CA_CERT_FILE` | Optional path to a private PEM CA bundle for TLS. The default uses the image's system CA certificates. |
| `TRUST_PROXY_HEADERS` | Off by default. Set to `true` only behind an isolated proxy that overwrites `X-Forwarded-Proto` and `X-Forwarded-For`. |
| `PORT` | Internal HTTP listener, default `4000`. Changing Compose's `APP_PORT` changes only the host binding. |
| `POOL_SIZE` | Connections per instance, default `10`. Allow capacity for other clients and migrations. |
| `ECTO_IPV6` | Set to `true` or `1` for IPv6 database connections. Defaults to IPv4. |
| `STATIC_PAGES_DIR` | Optional directory containing Markdown pages. The app reads the files at startup. |

On another platform, provision the database, run `/app/bin/migrate` to completion,
[grant the runtime role access](database.md#grant-access-after-migration) and start
`/app/bin/server` with the web URL. Route HTTPS and `/live/websocket` through the
trusted proxy. A direct HTTP request for a browser page redirects to HTTPS.

### Optional Markdown pages

Set `STATIC_PAGES_DIR` to a directory readable by the app process. Add one
Markdown file per page using a name such as `privacy.md` or
`terms-of-service.md`. Names must use lowercase ASCII letters and digits, with
optional single hyphens between those characters. The first line must be a
level-one heading such as `# Privacy`. The plain text after `# ` supplies the page
title and link label. The app renders the remaining Markdown at
`/pages/<slug>`, for example `/pages/terms-of-service`.
Pages are sorted by filename and appear in a separate row at the very bottom of
the page. When `STATIC_PAGES_DIR` is unset or empty, no page links are shown.

Restart the app after editing the files. A missing configured directory or a
matching file without a title prevents startup. Only mount files intended for
public access.

For Docker Compose, add a read-only mount and the setting to the existing
`app` service in a Compose override.

```yaml
services:
  app:
    environment:
      STATIC_PAGES_DIR: /app/pages
    volumes:
      - type: bind
        source: ./pages
        target: /app/pages
        read_only: true
```

The public image does not contain the demo pages. The Fly demo selects a
separate Docker build target and includes its repository pages at
`/app/pages`.

## Verify the deployment

1. On the private app port, check `GET /livez` and `GET /readyz` for status
   **200**. Liveness needs no database. Readiness checks connectivity and the
   browser-encryption columns. A busy or unavailable pool or missing schema
   returns **503**. Only readiness should control routing during a DB outage.
2. Visit the public hostname. Confirm HTTP redirects to HTTPS, the certificate
   is valid and the browser connects to `wss://<host>/live/websocket`. The app
   has no long-poll fallback.
3. Create two links using disposable text. Both must start with the correct
   HTTPS origin and include distinct `#v2.` fragments. Keep the complete links.
4. Open the first in a private window. The fragment disappears before LiveView
   connects. Reveal once, then reopen the **original complete link** and verify
   that a second reveal is refused.
5. Restart the web instance and reveal the second link. Verify no test plaintext,
   fragment keys, query strings or WebSocket payloads appear in logs. Never
   send a real link to monitoring or support tools.

A claim consumes the row before delivery. A connection loss during reveal can
permanently lose the secret. See [troubleshooting](troubleshooting.md) for
startup, proxy, recovery and upgrade problems.

## Compatibility and migration notes

UnfoldOnce keeps the database name `share_a_secret`, the `share_app` and
`share_migrator` roles, and the existing migration history so that a 0.9.0
deployment can be upgraded from Share a Secret. Links generated by 0.8.0 and
earlier use server-side decryption with the `?key=` query string. Some
pre-release browser-encryption builds used the legacy `#v1.` fragment. New
UnfoldOnce 0.9.0 links use the `#v2.` format. The v1 protocol identifiers are
deliberately kept in the browser implementation for compatibility.

The old `ghcr.io/flo0807/share-a-secret:latest` image is intentionally not
retagged to 0.9.0. The browser-encryption migration is forward-only. Make a
backup, stop old writers, restore into a fresh PostgreSQL 18 volume when
needed, run the 0.9.0 migration, and switch traffic only after verification.

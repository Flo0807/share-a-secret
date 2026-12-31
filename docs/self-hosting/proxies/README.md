# Reverse proxy examples

These examples serve Share a Secret 0.9.0 from the root of
`https://secrets.example.com/`. Replace that hostname everywhere, and use the
same value for `PHX_HOST`. Each example terminates TLS, redirects HTTP to
HTTPS, preserves WebSocket upgrades for `/live/websocket`, sets the original
host explicitly, disables caching, and sends HSTS and `no-referrer` headers.

Read the [security and access guide](../security.md) first. It explains the
0.9.0 browser-encryption trust model, legacy query-string links, forwarding
header requirements, access controls, and HTTP-versus-WebSocket limits. Keep
the [backup and restore procedure](../backup-and-restore.md) available during
deployment.

## Host proxy

The host-proxy examples assume the base Compose application is published only
on `127.0.0.1:4000`.

- [Caddyfile](Caddyfile) uses Caddy-managed certificates. Caddy handles the
  WebSocket upgrade automatically. Request access logs are discarded so a
  query string or `Referer` cannot be retained by this example.
- [nginx.conf](nginx.conf) targets nginx 1.25.1+ in `/etc/nginx/conf.d/`. It expects
  certificates already present on the host. Its access log records method,
  path without a query string, status and timing. Tune the 10 requests/second
  per IP and burst of 30 for your traffic. Check error logs separately for
  query strings before accepting legacy links.

For either host proxy, replace the hostname and certificate paths, validate the
configuration, reload the proxy, and check the public HTTPS URL. Do not expose
the app's 4000/tcp listener separately.

## Dockerized Traefik proxy

The [Traefik files](traefik/) use the file provider only. There is deliberately
no Docker provider and no `/var/run/docker.sock` mount. The proxy and app share
one external network. PostgreSQL remains on the base Compose project's default
network only.

1. Copy `traefik/` to a private deployment directory. Put the certificate and
   private key at `certs/fullchain.pem` and `certs/privkey.pem`, readable by
   the Traefik container only. Replace `secrets.example.com` in `dynamic.yml`.
2. Create the one shared network. It is the only network Traefik needs.

   ```bash
   docker network create share-a-secret-proxy
   ```

3. From the directory containing the downloaded base `compose.yaml` (the
   repository's `compose.example.yml`), copy [`compose.proxy.yaml`](compose.proxy.yaml)
   to `compose.override.yaml`. Compose loads this file automatically, including
   during upgrades and restores. This overlay removes the base
   loopback port publication, keeps the app on the database's default network,
   and adds only the app to the private proxy network.

   ```bash
   docker compose config --quiet
   docker compose up -d
   ```

   Compose v2.24.4 or newer is required for the `!reset` merge tag. Confirm that
   `docker compose ps` shows no published app or database port. Check readiness
   with `docker compose exec app curl --fail http://127.0.0.1:4000/readyz`.
4. In the directory containing the Traefik files, install the proxy.

   ```bash
   docker compose -f compose.yaml config --quiet
   docker compose -f compose.yaml up -d
   docker compose -f compose.yaml logs --tail=50 traefik
   ```

   The proxy publishes only 80/443. The file provider's `passHostHeader` and
   fixed request headers preserve the expected `Host` and sanitized HTTPS
   forwarding information. The config has no buffering middleware, so WebSocket
   upgrades are not buffered. Traefik's access log is intentionally not
   enabled. Keep it off unless query strings and `Referer` are removed first.

The Compose overlay is intentionally separate from the proxy stack so the
database never joins the external network. Stop the proxy with
`docker compose down`. Keep the external network while the app is
running.

For private deployments, put the proxy listener behind a VPN or add an edge
authentication layer. Test that the authentication policy permits both the
initial HTTP request and the LiveView WebSocket connection.

# Security and access

Serve UnfoldOnce on its own HTTPS hostname at `/`. Set `PHX_HOST` to
the hostname alone. Review the [proxy examples](proxies/README.md) before
enabling traffic.

## What the host can see

New links use [browser-side encryption](../client-encryption.md#legacy-migration). The root
key travels in the `#v2.` fragment. The browser removes it before connecting
to LiveView. The server stores ciphertext, an opaque ID, a claim verifier and
metadata. It can observe sizes, addresses and timing. A database copy alone
does not contain the key required to decrypt a new record. The browser
continues to read the legacy `#v1.` format so existing links survive the
UnfoldOnce rebrand.

The operator controls the JavaScript sent to browsers. A compromised host
could change it to capture secrets. Protect the build and deployment pipeline,
pin reviewed releases and avoid third-party scripts and analytics. Treat the
complete link as a credential. Browser extensions, history, clipboard managers
and messaging previews can expose it.

Older links have a key in the query string and use server-side decryption.
Keep queries, full URLs, cookies, request bodies, WebSocket frames and
`Referer` out of logs and traces. Review **error logs** as well as access logs
on proxies, CDNs, load balancers and monitoring systems. Trigger an upstream
error with a disposable query marker and check that every sink omits it.
Disable collection or redact before storage where necessary. Review
[backup retention and recovery](backup-and-restore.md) before accepting secrets.

## Isolate the proxy

- Publish only HTTP and HTTPS on the edge. Bind the app to loopback for a
  trusted host proxy or use a private network for a containerized proxy.
  Prevent untrusted local processes and other workloads from reaching port
  4000. Keep PostgreSQL private.
- Set `TRUST_PROXY_HEADERS=true` only after isolation. Discard client-supplied
  forwarding headers. Preserve the expected public `Host`, set
  `X-Forwarded-Proto` to `https` and derive `X-Forwarded-For` from the client
  connection. Self-hosted deployments use the last address for rate limiting.
  With multiple hops, trust only the exact addresses of controlled upstreams
  and verify the resulting client address.
- Redirect HTTP to HTTPS. Send HSTS on HTTPS, `Referrer-Policy: no-referrer`
  and `Cache-Control: no-store`. Disable caching. Preserve the path and forward
  HTTP/1.1 upgrades for `/live/websocket`. LiveView requires WebSockets.

## Restrict access and abuse

The app has no user accounts. For a private installation bind the edge to a
VPN interface or require an identity-aware proxy. Apply the same policy to
WebSockets and every page. Check that unauthenticated clients cannot connect
and that an authorized recipient can open the original link after sign-in.
Some SSO redirects lose fragments. Reopen the original link after signing in
if necessary. Keep admin dashboards and probes private where possible.

Each app process limits creation to 50 records per client IP per 60 seconds
and 10 per request. Shared NATs share this budget. Multiple replicas each
have their own limit. Monitor active sockets, creation volume and PostgreSQL
growth. Set connection and HTTP request limits at the edge and alert before
storage runs out. An HTTP rate limit only covers the WebSocket handshake.
The app caps WebSocket messages at 1,000,000 bytes. Restrict access or add
shared quotas if you need a single budget across instances.

Keep signing keys and database credentials private. Replace historical demo
values before deployment. Review [rotation](database.md#rotate-access) and
[verify the deployment](README.md#verify-the-deployment) after each change.

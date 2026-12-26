# Troubleshooting

Start with the failed stage. Inspect the migration or permission job before
debugging browser traffic. Redact database URLs, query strings, cookies, secret
links and request bodies from any shared diagnostics.

| Symptom | Check |
| --- | --- |
| The page loads but the controls stay disabled | Open the public HTTPS URL in a modern browser with JavaScript and Web Crypto. Check that `/live/websocket` upgrades with status 101. There is no long-poll fallback. Verify the origin and `PHX_HOST`. |
| Redirect loop or 403 during connection | Match DNS, certificate, `PHX_HOST` and the original `Host`. At an isolated TLS proxy overwrite `X-Forwarded-Proto` with `https` and enable `TRUST_PROXY_HEADERS=true`. |
| HTTP 502 or 504 | Check the upstream address and internal port 4000. A container's loopback points to itself. For a containerized proxy use [a private network](proxies/README.md). |
| `/livez` succeeds but `/readyz` returns 503 | Check PostgreSQL DNS, network, TLS, the connection budget, schema migrations and grants. A healthy process can still lack a database connection. |
| Migration fails or the Job stays pending | Inspect the migration logs, role ownership, certificate trust, node architecture and resource limits. A successful scheduled task alone does not prove a successful migration. |
| Login fails after a password change | Update both the PostgreSQL role and its stored URL, percent-encode credentials, then recreate the process. Changing the container environment alone does not update an existing database. |
| A TLS connection fails | Use `?ssl=true`, the certificate DNS name, the complete CA chain and a readable PEM file in both containers. Check [database settings](database.md). |
| Links disappeared after an upgrade | Stop writes. Inspect the Compose project name, previous mounts, PostgreSQL major version and database name. Preserve the old volume. Follow [recovery](backup-and-restore.md). |
| A valid link stops working on reload | Reopen the original complete link including its fragment. Reloading the scrubbed URL loses the key. An already claimed or expired link cannot be recovered through the app. |
| Everyone is rate limited | Confirm the trusted proxy replaces `X-Forwarded-For` with the correct client address. Shared NAT addresses also share a quota. |
| Swarm tasks remain pending | Check `docker service ps --no-trunc`, node availability, platform and reservations. Zero replicas are intentional before the migration gate. |
| Kubernetes has no reachable endpoint | Check the IngressClass, certificate Secret, controller logs, NetworkPolicy namespace, Service endpoints and pod readiness. |

## Inspect one platform

```sh
# Compose
docker compose ps --all
docker compose logs --tail=50 database migrate permissions app

# Swarm manager
docker stack ps share-a-secret --no-trunc
docker service logs --tail 50 share-a-secret_migrate
docker service logs --tail 50 share-a-secret_app

# Kubernetes
kubectl -n share-a-secret get jobs,pods,svc,ingress,endpointslices
kubectl -n share-a-secret logs job/share-a-secret-migrate-0-9-0
kubectl -n share-a-secret logs deployment/share-a-secret
kubectl -n share-a-secret get events --sort-by=.metadata.creationTimestamp
```

After fixing the cause, repeat the [verification checklist](README.md#verify-the-deployment).

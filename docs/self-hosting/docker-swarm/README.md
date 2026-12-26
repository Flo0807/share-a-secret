# Docker Swarm

Run these commands on a Linux Swarm manager from this directory. The
[stack](stack.yml) uses one web replica, a separate one-shot migration service
and an external PostgreSQL database. Both services start at zero replicas.
Every stack deploy resets the replica counts, so plan a maintenance window.

## Prepare the deployment

1. Set up [database roles and verified TLS](../database.md). Provide a route
   from the Swarm nodes to the database and restrict its firewall accordingly.
2. Replace both occurrences of `secrets.example.com` in `stack.yml`. Configure a
   [trusted HTTPS proxy](../proxies/README.md) as a Swarm service. Attach it
   to the dedicated overlay below and use `http://share-a-secret_app:4000`
   as the upstream, with `/readyz` for traffic checks. The stack publishes no
   ports. Only trusted workloads should be able to reach the app since it
   accepts forwarded headers. Review [security and access](../security.md).
3. Store the two connection URLs and one stable signing key in separate private
   files outside Git. Generate the key once with `openssl rand -hex 64` or
   retain the existing private key on upgrade. Set `secret_dir` to that directory.

```bash
set -e
test -n "${secret_dir:?Set secret_dir to the directory containing the three secret files}"
docker network create --driver overlay share-a-secret-proxy
docker secret create share_a_secret_app_database_url_v1 "$secret_dir/app-url"
docker secret create share_a_secret_migration_database_url_v1 "$secret_dir/migration-url"
docker secret create share_a_secret_secret_key_base_v1 "$secret_dir/signing-key"
```

For a private CA, create a fourth external secret, declare it under top-level
`secrets` and mount it with target `db-ca.pem` in both services. Set
`DATABASE_CA_CERT_FILE=/run/secrets/db-ca.pem` in both environments.

## Migrate and start

**On upgrades**, block traffic, stop all other writers and run
`docker service scale --detach=false share-a-secret_app=0` first. Confirm the
old tasks have stopped, take a [backup](../backup-and-restore.md) and update
both image references. Keep old writers offline after migration.

```bash
set -e
docker stack config -c stack.yml >/dev/null
docker stack deploy -c stack.yml share-a-secret
sh migrate.sh
```

[migrate.sh](migrate.sh) stops both services, starts a fresh migration task
and requires a successful exit within 15 minutes. A scheduled task alone does
not indicate success. On failure or timeout, leave the web service stopped.
Inspect `docker service ps --no-trunc share-a-secret_migrate` and
`docker service logs --tail 50 share-a-secret_migrate`. Check for a still-running
migration before fixing the cause and retrying.

After success, [grant the web role access](../database.md#grant-access-after-migration).
Then start the web service and identify its node.

```bash
docker service scale --detach=false share-a-secret_app=1
docker service ps share-a-secret_app
```

On that node, check readiness inside the container.

```bash
web=$(docker ps -q --filter label=com.docker.swarm.service.name=share-a-secret_app)
docker exec "$web" curl --fail http://127.0.0.1:4000/readyz
```

The container health check uses `/livez` to avoid restart loops on database
outages. [Verify through the proxy](../README.md#verify-the-deployment) before
opening traffic. Review the CPU and memory reservations under real load.

## Rotate credentials

Swarm secrets are immutable. Create replacements with a new suffix such as
`_v2`, [rotate the database logins](../database.md#rotate-access) and update
the external names in the stack. Repeat the maintenance procedure and remove
unused old secrets after verification. A signing key rotation ends sessions.
Recover forward after schema changes. An image rollback cannot undo a migration.

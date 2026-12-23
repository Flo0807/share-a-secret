# Docker Swarm

Deploy [stack.yml](stack.yml) from a Swarm manager. The stack runs one app
replica on a Linux AMD64 node. It needs a reachable PostgreSQL database and
a database role that can create and alter tables and indexes.

## Configure the proxy

Replace `secrets.example.com` in `PHX_HOST` with your public hostname. Configure
your HTTPS reverse proxy to forward requests and WebSocket upgrades to
`share-a-secret_app:4000`. The app publishes no host port.

The proxy and app must share an overlay network. Set `networks.proxy.name`
in the stack to the proxy's existing overlay network, or create one and
attach your proxy to it before deploying.

```sh
docker network create --driver overlay --attachable proxy
```

## Create the secrets

Run these commands once in Bash. Enter your database URL at the prompt,
for example `ecto://USER:PASSWORD@HOST:5432/DATABASE`. URL-encode special
characters in credentials.

```bash
read -r -s -p 'DATABASE_URL: ' database_url
printf '\n'
printf '%s' "$database_url" | docker secret create share_a_secret_database_url -
unset database_url
openssl rand -hex 64 | docker secret create share_a_secret_secret_key_base -
```

The stack reads the [Swarm secrets](https://docs.docker.com/engine/swarm/secrets/)
from `/run/secrets` and exports the environment variables expected by the app.
Keep the signing key stable across deployments.

## Deploy and verify

Run these commands in the directory containing `stack.yml`. Keep the stack
name `share-a-secret` to match the proxy upstream above.

```sh
docker stack config -c stack.yml
docker stack deploy -c stack.yml share-a-secret
docker service ps share-a-secret_app
docker service logs --tail 50 share-a-secret_app
```

The task runs `/app/bin/migrate` before starting `/app/bin/server`. Wait for
the server to start, then open your public HTTPS URL and test a disposable
link. If no node matches the placement constraints, compare
`docker node inspect NODE --format '{{.Description.Platform}}'` with the
Linux AMD64 platform in the stack.

## Upgrade

Back up PostgreSQL, change the image tag in `stack.yml` and repeat the deploy
and verification steps. The `stop-first` update stops the old replica before
migrating, so expect a short outage. If the update pauses, check the task
logs. Only use `docker service update --rollback share-a-secret_app` if the
previous version can run against the migrated schema.

[Self-hosting overview](../../../README.md#self-hosted)

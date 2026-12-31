# Kubernetes

Use a Linux AMD64 or ARM64 cluster, an external PostgreSQL database and a
trusted Ingress controller. Run the commands in this directory after checking
`kubectl config current-context`. The [Deployment](deployment.yaml) starts
one non-root web pod with a read-only filesystem. The [Job](migration-job.yaml)
runs migrations separately. Both have a 512 MiB memory limit. Adjust requests
and limits using [measurements from your deployment](../README.md#plan-the-deployment).

## Prepare the namespace and edge

1. Run `kubectl apply -f namespace.yaml`. Provision a TLS Secret named
   `share-a-secret-tls` in namespace `share-a-secret` for the public hostname.
   Point DNS at the controller.
2. Replace `secrets.example.com` in `deployment.yaml`, `migration-job.yaml`
   and [ingress.yaml](ingress.yaml). Set `spec.ingressClassName` if the cluster
   has no suitable default. Configure HTTPS redirects, WebSocket upgrades,
   sanitized forwarding headers and safe logs at the controller, following
   [security and access](../security.md). A TLS entry alone cannot ensure this.
3. Set the controller namespace in [network-policy.yaml](network-policy.yaml)
   and run `kubectl apply -f network-policy.yaml` **before** starting the web
   pod. This trusts every pod in that namespace. Restrict its membership or
   add a matching pod selector. Verify enforcement by your network plugin and
   check for other additive policies. If the controller uses host networking
   or policies are unsupported, provide equivalent isolation first.
   `TRUST_PROXY_HEADERS=true` requires blocking direct untrusted access.
   Allow DNS and PostgreSQL egress for both workloads.

## Mount credentials

Follow [database setup](../database.md) for two roles and verified TLS. Use a
secret manager to provision the two Secrets in [secret.example.yaml](secret.example.yaml)
or create them once from a private copy. Restrict RBAC, enable encryption at
rest and keep credentials out of Git and shell history.

```bash
(
  set -eu
  umask 077
  secret_dir=$(mktemp -d)
  trap 'rm -f "$secret_dir/secret.yaml"; rmdir "$secret_dir"' EXIT
  cp secret.example.yaml "$secret_dir/secret.yaml"
  "${EDITOR:-vi}" "$secret_dir/secret.yaml"
  if grep -qE 'CHANGE_ME|postgres.example.internal' "$secret_dir/secret.yaml"; then
    echo 'Replace all example credentials and database hosts first' >&2
    exit 1
  fi
  kubectl create -f "$secret_dir/secret.yaml"
)
```

Set the same private `SECRET_KEY_BASE` in both Secrets. Generate it once with
`openssl rand -hex 64`. Keep the existing private key on upgrade. Use the
correct URL for each login. For a private CA, add a `ca.pem` key to each
Secret and set `DATABASE_CA_CERT_FILE` to `/run/secrets/app/ca.pem` in the
Deployment and `/run/secrets/migration/ca.pem` in the Job.

## Migrate and deploy

**On upgrades**, first block traffic, stop other writers and run the commands
below. Check for any remaining old pods and take a [backup](../backup-and-restore.md).
Update both images and use a unique Job name for this release. Keep old
writers offline after migration.

```bash
kubectl -n share-a-secret scale deployment/share-a-secret --replicas=0
kubectl -n share-a-secret wait --for=delete pod -l app.kubernetes.io/component=web --timeout=2m
```

For both new installations and upgrades, create a fresh Job. Use the same
name in the wait command as in the manifest.

```bash
set -e
kubectl create -f migration-job.yaml
kubectl -n share-a-secret wait --for=condition=complete job/share-a-secret-migrate-0-9-0 --timeout=15m
```

On error or timeout, keep the app offline. Inspect the Job using
`kubectl -n share-a-secret describe job/share-a-secret-migrate-0-9-0` and
`kubectl -n share-a-secret logs job/share-a-secret-migrate-0-9-0`. Resolve the
cause and confirm that no migration is running before retrying with a new
name. A completed Job from an older deployment cannot verify this migration.

After success, [grant the web role access](../database.md#grant-access-after-migration).
Then deploy and check the endpoints.

```bash
set -e
kubectl apply -f service.yaml -f deployment.yaml
kubectl -n share-a-secret rollout status deployment/share-a-secret --timeout=5m
kubectl -n share-a-secret get endpointslices -l kubernetes.io/service-name=share-a-secret
kubectl apply -f ingress.yaml
```

The Service selects only web pods. Startup and liveness use `/livez`, while
`/readyz` removes unhealthy backends from traffic. Confirm access from the
controller and denial from an unrelated pod. [Verify the public URL](../README.md#verify-the-deployment)
before opening traffic. Recover forward after incompatible schema changes.

For [credential rotation](../database.md#rotate-access), update the mounted
Secrets and run `kubectl -n share-a-secret rollout restart deployment/share-a-secret`.
Check rollout status again. The release reads files at startup. Verify new
migration credentials with a fresh Job during maintenance.

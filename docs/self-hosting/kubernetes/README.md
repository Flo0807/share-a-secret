# Kubernetes

Run one Share a Secret pod behind a ClusterIP Service and an HTTPS Ingress.
An [init container](https://kubernetes.io/docs/concepts/workloads/pods/init-containers/)
runs the database migrations before the web container starts.

## Prepare the cluster

Use the files in [this directory](./) together. Run the commands from
`docs/self-hosting/kubernetes` with `kubectl` configured for the intended cluster.

- Provide a Linux AMD64 node and a PostgreSQL database reachable from the pod.
  The database role must be able to create and alter tables and indexes.
- Use an Ingress controller that supports WebSocket upgrades and redirects
  HTTP to HTTPS. The example uses the default IngressClass. If needed, set
  `spec.ingressClassName` in [ingress.yaml](ingress.yaml).
- Point your DNS record at the controller. Replace `secrets.example.com` in
  [deployment.yaml](deployment.yaml) and [ingress.yaml](ingress.yaml) with the
  same hostname. Use the hostname alone for `PHX_HOST`.

## Configure secrets

In the temporary copy of [secret.example.yaml](secret.example.yaml), set
`DATABASE_URL` to your PostgreSQL URL. URL-encode special characters in the
credentials. Set `SECRET_KEY_BASE` to the output of `openssl rand -hex 64` and
keep the key stable across deployments. Use a secret manager or restrict
access to Kubernetes Secrets and enable encryption at rest.

```sh
kubectl apply -f namespace.yaml
(
  set -eu
  umask 077
  secret_dir="$(mktemp -d)"
  trap 'rm -rf "$secret_dir"' EXIT
  cp secret.example.yaml "$secret_dir/secret.yaml"
  "${EDITOR:-vi}" "$secret_dir/secret.yaml"
  kubectl create -f "$secret_dir/secret.yaml"
)
```

Provision a TLS Secret named `share-a-secret-tls` in the same namespace. If
you have a certificate and private key for your hostname, use their file paths
below. Skip this command if a certificate manager supplies the Secret.

```sh
kubectl -n share-a-secret create secret tls share-a-secret-tls \
  --cert=/path/to/fullchain.pem --key=/path/to/privkey.pem
```

## Deploy and verify

```sh
kubectl apply -f deployment.yaml -f service.yaml -f ingress.yaml
kubectl -n share-a-secret rollout status deployment/share-a-secret
kubectl -n share-a-secret get pods,service,ingress
```

Open your public HTTPS URL and create a disposable test link. If the pod
does not become ready, inspect the migration logs with
`kubectl -n share-a-secret logs deployment/share-a-secret -c migrate` and the
server logs with the same command using `-c app`.

## Upgrade

Back up PostgreSQL and set **both** image tags in `deployment.yaml` to the
same release. Apply the deployment again and check the rollout as above.
The `Recreate` strategy stops the old pod first, so expect a short outage.
Reverting the Deployment does not revert database changes. Check schema
compatibility before starting an older image.

[Self-hosting overview](../../../README.md#self-hosted)

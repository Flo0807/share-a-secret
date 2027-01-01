<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/header-dark.png">
    <img src="docs/images/header-light.png" alt="UnfoldOnce — Share a secret. Just once." width="100%">
  </picture>
</p>

<p align="center">
  <a href="https://unfoldonce.com/">Website</a> ·
  <a href="https://unfoldonce.fly.dev/">Live Demo</a> ·
  <a href="docs/self-hosting/README.md">Self-Hosting</a> ·
  <a href="docs/README.md">Documentation</a>
</p>

UnfoldOnce is an open-source, self-hosted app for sharing secrets through one-time links.

It lets you securely share information with trusted people through a link. This can be anything - a message, a password or a piece of information you want to share discreetly.

Once you have entered a secret, you can configure how many links you need and how long the secret will be available. This generates links that you can copy and give to trusted people. Once a link has been used, it is no longer valid.

New secrets are encrypted in the browser with AES-256-GCM before they cross the network. The server stores only an authenticated ciphertext and a one-way claim verifier. A random 256-bit root stays in the URL fragment, which browsers do not include in HTTP requests. The application removes the fragment from browser history before Phoenix LiveView establishes its connection.

The server atomically deletes a ciphertext when the recipient presents the independently derived claim capability, then the browser decrypts it. Existing links created by older releases remain temporarily compatible with the legacy server-side encryption format.

Client-side encryption protects plaintext from the application server, database, caches, and ordinary request logging. It cannot protect against compromised JavaScript served by the host, malicious browser extensions, compromised sender or recipient devices, or disclosure through browser history, clipboard contents, or link sharing. See [the encryption protocol and threat model](docs/client-encryption.md#legacy-migration) for the complete design and operational requirements.

Tech stack:

- Elixir, Phoenix, LiveView, TypeScript, Tailwind CSS, PostgreSQL

The idea for this project came from https://github.com/Luzifer/ots. I wanted to build something similar using Elixir and Phoenix. If you want to be able to share files as well, check out the linked project.

## Self-Hosted

Run [UnfoldOnce](https://github.com/Flo0807/unfoldonce/pkgs/container/unfoldonce)
on Linux AMD64 or ARM64 with PostgreSQL, HTTPS and WebSockets.

| Deployment | Infrastructure |
| --- | --- |
| [Docker Compose](docs/self-hosting/docker-compose/README.md) | One host with an included PostgreSQL database and a host or container proxy |
| [Docker Swarm](docs/self-hosting/docker-swarm/README.md) | Swarm with an external database and a proxy on a private overlay |
| [Kubernetes](docs/self-hosting/kubernetes/README.md) | Cluster with an external database, Ingress and TLS |

Start with the [self-hosting guide](docs/self-hosting/README.md) for sizing,
[runtime settings on other platforms](docs/self-hosting/README.md#runtime-settings)
and a verification checklist. Review [security and access](docs/self-hosting/security.md)
before publishing the service. Only enable trusted proxy headers when direct
access to the app is blocked and the proxy replaces incoming forwarding headers.

**Upgrading from server-side encryption?** The migration to browser encryption
is irreversible. Read [backup, restore and upgrades](docs/self-hosting/backup-and-restore.md)
before changing the deployment. Restoring old rows can make used links work again.

## Development

Setup and run PostgreSQL database, e.g. with Docker:

```bash
docker run --name postgres -e POSTGRES_PASSWORD=postgres -p 5432:5432 -d postgres
```

Configure credentials in `config/dev.exs`.

Use the Elixir, Erlang and Node.js versions in `.tool-versions`. Run `mix setup` to install Mix and npm dependencies, prepare PostgreSQL and build the assets.

### TypeScript and tests

The entry point is `assets/js/app.ts`. Esbuild bundles it as `app.js` for Phoenix. The Tailwind plugin in `assets/vendor/heroicons.ts` runs at build time. Node runs the TypeScript tests directly.

Run `mix precommit` for the Elixir suite, strict TypeScript checks, linting, formatting checks and Node tests. To format TypeScript, run `npm run format --prefix assets`.

For the browser suite, install Chromium with `npm exec --prefix assets -- playwright install chromium --only-shell`, then run `mix assets.build` and `mix test --warnings-as-errors --only playwright`.

### Self-hosting tests

After installing the project dependencies and Chromium, use Docker with
Compose v2.24.4+, OpenSSL, curl, Python 3 and kubeconform. The integration
suite starts a disposable Compose project with local HTTPS, tests browser
claims, database outages, TLS, backups and a PostgreSQL 17 to 18 upgrade,
then removes its containers and volumes.

```bash
scripts/check-self-hosting.sh
docker build --build-arg FLY_IO_RELEASE=false -t unfoldonce:local .
scripts/test-self-hosting.sh unfoldonce:local
```

### Development server

Start Phoenix endpoint with `mix phx.server` or inside IEx with `iex -S mix phx.server`.

Open [localhost:4000](http://localhost:4000/) to use the self-hosted app.

To preview the demo's [optional Markdown pages](docs/self-hosting/README.md#optional-markdown-pages),
run `STATIC_PAGES_DIR=demo/pages mix phx.server`. The public image ships without
these files.

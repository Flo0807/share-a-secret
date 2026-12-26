# Share a Secret

**Demo:** [share-a-secret.fly.dev](https://share-a-secret.fly.dev/)

Share a Secret is an open-source and self-hosted secret sharing platform.

It lets you securely share information with trusted people through a link. This can be anything - a message, a password or a piece of information you want to share discreetly.

Once you have entered a secret, you can configure how many links you need and how long the secret will be available. This generates links that you can copy and give to trusted people. Once a link has been used, it is no longer valid.

New secrets are encrypted in the browser with AES-256-GCM before they cross the network. The server stores only an authenticated ciphertext and a one-way claim verifier. A random 256-bit root stays in the URL fragment, which browsers do not include in HTTP requests. The application removes the fragment from browser history before Phoenix LiveView establishes its connection.

The server atomically deletes a ciphertext when the recipient presents the independently derived claim capability, then the browser decrypts it. Existing links created by older releases remain temporarily compatible with the legacy server-side encryption format.

Client-side encryption protects plaintext from the application server, database, caches, and ordinary request logging. It cannot protect against compromised JavaScript served by the host, malicious browser extensions, compromised sender or recipient devices, or disclosure through browser history, clipboard contents, or link sharing. See [the encryption protocol and threat model](docs/client-encryption.md) for the complete design and operational requirements.

Tech stack:

- Elixir, Phoenix, LiveView, TypeScript, TailwindCSS, daisyUI, PostgreSQL

The idea for this project came from https://github.com/Luzifer/ots. I wanted to build something similar using Elixir and Phoenix. If you want to be able to share files as well, check out the linked project.

## Self-Hosted

Run Share a Secret on your own domain with the [container image](https://github.com/Flo0807/share-a-secret/pkgs/container/share-a-secret) and PostgreSQL. Choose the guide that fits your infrastructure.

| Deployment guide | Use it when you have | PostgreSQL | HTTPS entry point |
| --- | --- | --- | --- |
| [Docker Compose](docs/self-hosting/docker-compose/README.md) | One Docker host | Included with a persistent volume | Reverse proxy on the host |
| [Docker Swarm](docs/self-hosting/docker-swarm/README.md) | An existing Swarm | Existing database | Reverse proxy on a shared overlay network |
| [Kubernetes](docs/self-hosting/kubernetes/README.md) | A Kubernetes cluster | Existing database | Ingress controller and TLS certificate |

The examples use a single app instance and pin `ghcr.io/flo0807/share-a-secret:0.8.0` for Linux on AMD64. To upgrade, review the [release notes](https://github.com/Flo0807/share-a-secret/releases), back up your database and update the image for both migrations and the server. The `latest` tag tracks the latest stable release and `main` tracks the development branch.

### Configuration for other platforms

You can also run the image on any compatible container platform. Configure these environment variables for both the migration and the web process.

| Variable | Value |
| --- | --- |
| `PHX_HOST` | Public hostname, such as `secrets.example.com`, without a scheme, port or path. |
| `DATABASE_URL` | Connection URL for an existing PostgreSQL database, e.g. `ecto://USER:PASSWORD@HOST:5432/DATABASE`. URL-encode special characters in credentials. The role needs permission to run schema migrations. |
| `SECRET_KEY_BASE` | Generate once with `openssl rand -hex 64`. Keep it private and stable across restarts and upgrades. |
| `PORT` | Internal HTTP port, default `4000`. |
| `POOL_SIZE` | Database connections per instance, default `10`. |

1. Keep database credentials and the signing key in your platform's secret store. Restrict access to PostgreSQL to trusted clients.
2. Run `/app/bin/migrate` against the database. Start the server with the image's default command, `/app/bin/server`, only after the migration succeeds.
3. Terminate HTTPS at your proxy, preserve the original `Host` header and forward WebSocket upgrades for `/live/websocket`. Keep the app's HTTP port private. Avoid logging secret URLs.
4. Open your HTTPS URL and create a link with disposable text. Reveal it once, then reopen the same link to check that it can no longer be used.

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

### Development server

Start Phoenix endpoint with `mix phx.server` or inside IEx with `iex -S mix phx.server`.

Now you can visit [`localhost:4000`](http://localhost:4000) from your browser.

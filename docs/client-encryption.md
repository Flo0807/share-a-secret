# Client encryption protocol

This document specifies version 2 of UnfoldOnce's browser encryption format. Version 1 links from the former Share a Secret release remain readable through an explicit legacy path. The `share-a-secret` strings used by version 1 are part of that protocol and must remain unchanged. New links use the `unfoldonce` domain separators documented below.

## Security properties

For new links, plaintext and the root encryption capability remain in the browser. The server receives and stores:

- an opaque UUID;
- a versioned authenticated ciphertext;
- a SHA-256 verifier for an independently derived, high-entropy claim capability;
- expiry and creation timestamps.

The server can observe record size, creation time, expiration, public ID, creation IP/network metadata, and reveal timing. It cannot decrypt a version 2 record from the stored values.

This design does not make a hosted web application fully trustless. Whoever controls the JavaScript delivered to a browser can change it to capture plaintext or the fragment root. Browser extensions, clipboard managers, browser history, link previews, and compromised endpoints can also disclose a link or plaintext. Production deployments therefore require HTTPS/HSTS, the checked-in Content Security Policy, no third-party scripts or analytics, pinned dependencies, reviewed builds, and prompt security updates.

The application trusts `X-Forwarded-Proto` only when `TRUST_PROXY_HEADERS=true`. Enable that setting solely behind a trusted proxy which strips client-supplied forwarding headers and prevents direct access to the application port. The limiter reads the last address in a sanitized `X-Forwarded-For` chain. On Fly.io it uses the penultimate address because [Fly Proxy appends the application address](https://docs.fly.io/networking/request-headers). Missing or invalid addresses fall back to the socket peer. The LiveView long-poll fallback is disabled. Both single frames and fragmented WebSocket messages are capped at 1,000,000 bytes.

Each application instance allows up to 50 records per client address per 60-second window, with up to ten records per request. Invalid batches also consume quota. Internet-facing deployments should also enforce distributed rate and storage quotas at their trusted edge; an in-process limiter cannot provide a global quota across a cluster or defend against a botnet.

## Cryptographic construction

The browser generates roots and IVs with `crypto.getRandomValues` and IDs with `crypto.randomUUID`. Encryption and key derivation use the native Web Crypto API.

1. Generate a 32-byte root and a lowercase canonical UUID per link.
2. Import the root as HKDF key material.
3. Use the UUID's UTF-8 bytes as the HKDF-SHA-256 salt.
4. Derive a 256-bit AES-GCM key with info `unfoldonce/v2/encryption`.
5. Derive a separate 256-bit claim key with info `unfoldonce/v2/claim`.
6. Generate a fresh 12-byte AES-GCM IV.
7. Encrypt the UTF-8 plaintext with a 128-bit tag. The authenticated additional data is `unfoldonce\0v2\0<uuid>`.
8. Encode the envelope as `0x01 || IV || ciphertext || tag`, using canonical unpadded base64url. The persisted envelope byte remains `0x01` for the database format. The link version and domain-separated keys prevent a version 1 link from being accepted as version 2.
9. Store `SHA-256(claim key)` as the claim verifier.

The maximum UTF-8 plaintext size is 65,536 bytes. A version 1 envelope is therefore 30 to 65,565 bytes. Both the server and PostgreSQL enforce the version byte and binary lengths. Both also restrict new client-encrypted records to the six supported lifetimes. PostgreSQL enforces a UUID primary key, version-specific column nullability and a positive lifetime. The application validates canonical UUID and base64url spelling and limits batch size.

The encryption and claim keys are domain-separated. A claim key authorizes only an atomic ciphertext retrieval; it cannot be used as the AES key.

## Link and request flow

The link is `https://host/<uuid>#v2.<base64url-root>`. Only the sender’s browser fills the read-only link fields after creation. They are outside the form. The application never puts the root in a query parameter, path, submitted form, LiveView assign, server-rendered markup or persistent browser storage.

Phoenix LiveView normally includes `window.location.href` in its WebSocket join payload. The application therefore captures every fragment into module memory and calls `history.replaceState` before constructing `LiveSocket`. The reveal hook consumes that captured value once. Reopening the complete link in the same tab also scrubs the new fragment before the next reveal. Reloading the scrubbed page loses the root by design.

Creation sends only `{id, payload, claim_verifier}` records plus the selected expiry. The server validates and inserts the whole batch transactionally. Links are assembled in the browser only after acknowledgement.

Reveal derives the claim key in the browser and sends it to the server. PostgreSQL performs one conditional `DELETE ... RETURNING` operation matching ID, version, verifier, and expiry. Exactly one claimant receives the ciphertext. The browser then authenticates and decrypts it and assigns plaintext through `textarea.value`; decrypted data is never interpreted as HTML.

The consume-before-return policy provides at-most-once delivery. A process crash, connection loss, or client decryption failure after the atomic delete can permanently lose the secret. Retrying delivery would weaken strict one-time semantics, so this tradeoff is intentional and must remain visible in product behavior.

## Protocol compatibility and legacy migration

Version 2 uses only the `unfoldonce` domain separators. The browser never silently retries a failed version 2 operation with version 1 parameters. A version prefix selects exactly one parameter set. Unknown versions are rejected.

Links with `#v1.<base64url-root>` use the original `share-a-secret/v1` parameters and can still be claimed while the server stores their version 1 envelope. New creation never emits a version 1 link. Version 1 and version 2 links use the same database envelope format and claim API, so no database migration is needed for this protocol rebrand.

Rows created by older releases are version 0. Their links use a query-string key and are decrypted server-side. Version 0 reveal is isolated to a row-locked legacy path and cannot reveal client-encrypted rows. New creation uses only version 2. Legacy CBC records have no authentication tag. Invalid padding or invalid UTF-8 aborts the transaction, but this cannot guarantee that an incorrect key will always be detected. Avoid logging query strings at the proxy while legacy links are active.

Run the migration before switching traffic. Keep old instances out of the serving pool once version 2 links can be generated, since they cannot handle the new format. Legacy support can be removed 14 days after the last version 0 writer stops.

The schema migration is intentionally forward-only. Rolling it back after a client-encrypted row exists would require either deleting active secrets or restoring a server-readable plaintext column, neither of which is a safe automatic operation. Roll application code forward if a deployment must be recovered.

## Required verification

Changes to this protocol must retain tests for:

- the independently reproduced deterministic test vector;
- Unicode round trips, size boundaries, wrong roots, changed IDs, tag corruption, and unknown versions;
- strict canonical base64url and UUID parsing;
- independent roots and IVs for multiple links;
- no plaintext or fragment root in outgoing WebSocket frames, submitted form fields, server-rendered HTML or database columns for new secrets;
- fragment removal before the LiveView socket join;
- wrong-claim preservation and exactly-once claim behavior;
- expiry, batch rollback, request size limits, database constraints, and legacy isolation;
- browser handling of HTML-like plaintext without DOM interpretation;
- restrictive CSP, no-store, and referrer headers.

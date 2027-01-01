# Privacy Policy

This policy covers the public demo at [unfoldonce.fly.dev](https://unfoldonce.fly.dev/).
You can try it without an account. Please use sample text and keep the full link private.

## Who is responsible?

Florian Arens\
Claus-Gabriel-Hof 4\
24937 Flensburg, Germany\
[info@farens.me](mailto:info@farens.me) · [+49 461 90019894](tel:+4946190019894)

## When you share a secret

For each new link, your browser encrypts the text before sending it.
The part of the link after `#` contains the key material. It stays in the browser.
Anyone with the complete link can reveal the text while the link is valid.

The database holds a random link ID, encrypted text, a value used to verify
the retrieval request, and timestamps. We use these data to deliver the
message once. When someone selects **Reveal** with a valid link, the app
deletes that copy from the live database before sending it to the browser
for decryption. Simply opening the link does not consume it.

Unused links expire after the period you select, from 10 minutes to 14 days.
The app checks for expired records every five seconds and removes them.
Each link has its own copy, so using one link leaves the others available.

## Hosting and security

Fly.io, Inc. (USA) hosts the app and its PostgreSQL database in Frankfurt,
Germany. The database uses an encrypted volume. Deleting a record from
the live database does not remove it from existing snapshots.
[Fly.io stores volume snapshots](https://fly.io/legal/security-questionnaire/)
in the US and retains them for five days by default. The configurable
retention period ranges from one to 60 days.

To deliver pages and maintain a live connection, the service processes your
IP address, request time, requested path and browser information. The path
can include a link ID. We need connection data to make the demo work.
To limit abuse, the app counts new links against a hash of the network
address in memory. It uses one-minute windows and clears expired entries
every minute.

Application logs can include request paths, timestamps and errors.
Fly.io makes logs available for seven days and keeps an archive in the US for
30 days. Sampled diagnostic traces can include IP addresses and are kept
in the US for up to 60 days. Fly.io relies on the EU–US Data Privacy
Framework for covered transfers and provides standard contractual clauses
for other restricted transfers.

## In your browser

The signed session cookie `_unfold_once_key` helps protect requests against
forgery. Your browser normally removes it when the session ends. The app
also uses browser storage to manage navigation and reconnects. If you choose
Light or Dark, your browser saves that preference under `theme` until you
choose System or clear site data. These functions use storage necessary
for the service you request (§ 25(2) no. 2 TDDDG). The demo uses no
advertising or analytics.

## Contact and legal basis

We process your contact details and the information you send to answer
your questions. Please leave secrets and complete links out of support
requests. We delete correspondence within 30 days of resolving an inquiry
unless legal obligations or claims require longer retention. Apple
Distribution International Ltd. (Ireland) provides iCloud Mail and may
process email in the US. You can [request a copy of Apple's standard
contractual clauses](https://www.apple.com/legal/privacy/contact/).

Our legitimate interests are providing a working one-time sharing demo,
preventing abuse, diagnosing faults and responding to inquiries
(Art. 6(1)(f) GDPR). You have no legal or contractual obligation to use
the demo or provide personal information.

## Your rights

You can contact [info@farens.me](mailto:info@farens.me) to request access,
correction, erasure, restriction or portability where applicable
(Arts. 15–20 GDPR). You can also lodge a complaint with a supervisory
authority such as [ULD Schleswig-Holstein](https://www.datenschutzzentrum.de/)
(Art. 77 GDPR).

## Right to object

Under Art. 21 GDPR, you may object at any time on grounds relating to your
particular situation to processing based on legitimate interests. We will
stop unless we can show compelling grounds that outweigh your interests,
rights and freedoms or we need the data for legal claims.

# ADR 0002: Tailscale Serve Over Loopback CouchDB (Zero Public Ingress)

- **Status**: Accepted

## Context
Obsidian mobile (Capacitor/Android) requires valid **HTTPS** to talk to CouchDB reliably and avoid mixed-content/cleartext restrictions. Exposing CouchDB directly to the public internet increases attack surface and requires managing reverse proxies (Caddy/Nginx), DNS, and ports 80/443 in OCI security lists.

## Decision
Bind CouchDB strictly to `127.0.0.1:5984` and expose it exclusively inside the private Tailscale tailnet using **`tailscale serve --bg 5984`** (automatic `*.ts.net` Let's Encrypt TLS on `:443`). Do **not** add any public ingress rules to OCI's VCN security list (TCP/22 from `allowed_ssh_cidr` only).

## Consequences
- CouchDB is unreachable from the public internet (verified by `make verify`).
- Zero certificate renewal cron jobs or public DNS records to maintain.
- Tradeoff: Both MacBook and Android must have Tailscale installed and connected; Tailscale requires a one-time manual click to enable HTTPS Certificates.

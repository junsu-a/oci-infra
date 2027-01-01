# ADR 0001: Self-hosted LiveSync + CouchDB 3.5 with Event-Based Sync

- **Status**: Accepted

## Context
We need reliable, private, E2EE note syncing between a MacBook and an Android phone on an OCI Always Free ARM64 VM (2 OCPU / 12 GB), without paying for Obsidian Sync or running Kubernetes.

## Decision
Use the **Obsidian Self-hosted LiveSync** plugin backed by **CouchDB 3.5** (official multi-arch ARM64 image) in Docker Compose, configured for **event-based sync only** (`Sync on Start`, `Sync on File Open`, `Sync on Save`; continuous LiveSync and Periodic sync disabled).

## Consequences
- Minimal memory/CPU overhead on the VM and zero persistent polling/WebSocket drain on Android battery.
- Built-in HKDF end-to-end encryption with path obfuscation ensures CouchDB never stores plaintext notes.
- Tradeoff: Changes appear on save/open/start rather than character-by-character live typing, and clients must share identical E2EE settings via Setup URI.

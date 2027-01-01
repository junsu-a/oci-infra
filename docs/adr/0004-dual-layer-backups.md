# ADR 0004: Dual-Layer Backups (CouchDB Snapshot + Plain Markdown)

- **Status**: Accepted

## Context
LiveSync stores encrypted, chunked documents in CouchDB. While great for privacy and syncing, a lost E2EE passphrase or corrupted LiveSync metadata would render a CouchDB-only backup unusable.

## Decision
`scripts/backup.sh` always captures two artifacts per backup timestamp (unless `--skip-vault` is explicitly passed):
1. Consistent **CouchDB data snapshot** (`_ensure_full_commit`, brief container stop, tar `data/` + `livesync.ini`, restart, save `doc_count` metadata).
2. Read-only archive of **plain Markdown files** and attachments from the MacBook local Obsidian vault (`OBSIDIAN_VAULT_PATH`), plus a SHA-256 manifest.

## Consequences
- Fast server recovery via CouchDB snapshot restoration **and** vendor-independent human-readable recovery even without LiveSync or the E2EE passphrase.
- Tradeoff: Backups contain plaintext notes on local disk (`backups/`, gitignored, `chmod 600`/`700`) and must be stored securely.

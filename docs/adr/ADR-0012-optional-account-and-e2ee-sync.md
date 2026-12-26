# ADR-0012 — Optional Account Identity & End-to-End Encrypted Incremental Sync (`REQ-ACC-01`)

- **Date:** 2026-12-26
- **Status:** Accepted (`B07`)
- **Related Requirements:** `REQ-ACC-01`, `REQ-NFR-05`

## Decision

1. **Zero Mandatory Account or Cloud Dependency:** The application remains strictly usable offline with `transportKind = unlinked` as default. No sign-in wall, proprietary SaaS relay, or background network telemetry is permitted.
2. **User-Controlled Open Transports:** When the user explicitly opts in via **Settings -> Optional Account & E2EE Sync (`/settings/sync`)**, delta synchronization uses one of:
   - `localFolder`: E2EE delta packet files in a user-chosen local or external cloud-synced directory (e.g., Nextcloud, Syncthing, OneDrive folder, USB drive),
   - `customHttps`: user-supplied open HTTPS sync endpoint (validated via `SafeUrlPolicy`),
   - `lanRelay`: explicit local-network relay endpoint.
3. **End-to-End Encrypted Delta Packets (`alt-sync-e2ee/v1`):**
   - Plaintext delta packets (`alt-sync-delta/v1`) collect canonical row mutations using monotonic per-device sequence numbers (`sequenceNumber`), UTC timestamps (`hlcTimestampMs`), and SHA-256 payload hashes.
   - Packets are encrypted client-side with `PBKDF2-HMAC-SHA256` (`210,000` iterations) + `AES-256-GCM` (`256-bit` key) before leaving the device.
   - Monotonic `SyncPeerCursors` reject replayed packets (`sequenceNumber <= lastReceivedSeq`), and wrong passphrases or tampered GCM tags/hashes fail closed.
4. **No Silent Overwrites on Conflict:** Concurrent offline edits on two devices that diverge are recorded in `sync_conflict_records` (`pending`) preserving both `localJson` and `remoteJson` until resolved cleanly in UI (`keepLocal`, `keepRemote`, or `keepBoth`).
5. **Strict Separation from Full Backups (`REQ-NFR-05`):** `device_sync_profiles`, `sync_peer_cursors`, and `sync_conflict_records` are excluded from `BackupBundleCodec.topologicalTableOrder` so `.altbak` / `.altbak.enc` restore snapshots never corrupt device sync cursors or overwrite local transport linkage.

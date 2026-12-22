# ADR-0005: Persistence, SQLite3MultipleCiphers Encryption, and Web Storage Strategy

- **Date:** 2026-12-13
- **Status:** Accepted
- **Evidence:** `POC-01`, `POC-02`, `POC-03` in [docs/testing/PHASE_01_POC_REPORT.md](../testing/PHASE_01_POC_REPORT.md)

## Decision

1. **ORM & Native Engine:** Lock `drift` (`^2.36.0`) with `package:sqlite3` (`^3.9.3`) using Dart Native Assets build hooks (`hooks.user_defines.sqlite3.source: sqlite3mc`), replacing EOL `sqlite3_flutter_libs` and `sqlcipher_flutter_libs`.
2. **Mandatory Native Connection Setup:** Every native connection must execute in order:
   - `PRAGMA cipher;` verification (abort if empty so silent fallback to unencrypted system SQLite is impossible when encryption is enabled)
   - `PRAGMA key` (hex raw 256-bit key stored in OS credential storage)
   - `PRAGMA busy_timeout = 5000;` **before** conditional `PRAGMA journal_mode = WAL;`
   - `PRAGMA foreign_keys = ON;`
   - Serialize app writes through a single `DriftIsolate` (`shareAcrossIsolates: true`).
3. **Migrations & Backup:** Use `VACUUM INTO` pre-migration verified backups prior to risky schema upgrades; support optional passphrase-encrypted backups via `PBKDF2-HMAC-SHA256` (`210,000` iterations) + `AES-256-GCM` (`package:cryptography`) with `plaintextSha256` manifest verification.
4. **Web Persistence & Honesty:** Use `WasmDatabase.open` (`opfsLocks` verified in Chrome 158 across reload and multi-tab writes). Check `chosenImplementation` on every startup; if `inMemory`, display a persistent non-dismissible warning and surface immediate JSON recovery export.
5. **Security Boundary Distinction:** Document explicitly that native DB encryption protects local disk files against casual/offline theft (with OS credential storage), whereas browser OPFS/IndexedDB relies on origin sandboxing and does not provide native-equivalent at-rest confidentiality.

## Consequences

- Compiling the Windows desktop app with Flutter C++ plugins (`flutter_secure_storage_windows`, `path_provider_windows`) requires enabling **Windows Developer Mode** for symlink creation on Windows build hosts.

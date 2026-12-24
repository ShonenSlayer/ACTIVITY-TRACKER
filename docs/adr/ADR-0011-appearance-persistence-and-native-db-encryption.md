# ADR-0011: Restart-Persistent Appearance Preferences and Native Database Key Lifecycle

- **Date:** 2026-12-23
- **Status:** Accepted
- **Supersedes / Amends:** `ADR-0005` (native key-lifecycle operationalization), `ADR-0007` (clarifying `dart:ffi` Win32 DPAPI without Flutter C++ plugin symlinks), `ADR-0008` (persisting `ThemeSettingsNotifier` via `AppDatabase` schema `v13`)
- **Evidence:** Batch `B01` (`REQ-SET-02`, `REQ-NFR-03`) implemented in `app_database.dart` (`v13`), `theme_settings_provider.dart`, `db_key_envelope_codec.dart`, `os_key_protector_io.dart`, and `db_key_lifecycle_io.dart`.

## Decision

1. **Schema `v13` & Appearance Persistence (`REQ-SET-02`):**
   - Add `appearance_preferences` singleton table inside canonical `AppDatabase` (`schemaVersion => 13`, 60 relational tables + `notes_fts`) rather than introducing a second settings database or `SharedPreferences`.
   - `StorageBootstrapNotifier.initialize()` loads persisted appearance settings into `StorageBootstrapState.hydratedAppearance` **before** emitting `StorageInitPhase.ready` (eliminating Riverpod dependency cycles and post-load theme flicker).
   - `DriftPreferencesRepository` validates corrupted/unknown enum tokens and non-finite or out-of-range `textScale` values (`NaN`/`Infinity` -> `1.0`, clamped `[0.85, 2.00]`), preserving accessible defaults cleanly.
   - `BackupBundleCodec` includes `appearance_preferences` in `BackupModuleCategory.preferences` with selective upsert support in `DriftBackupRepository`.

2. **Native Database Encryption Key Lifecycle (`REQ-NFR-03`):**
   - Keep `lib/domain/services/db_key_envelope_codec.dart` 100% pure Dart (`PBKDF2-HMAC-SHA256`, `210,000` iterations, `32`-byte random DEK, `AES-256-GCM` wrapping, SHA-256 key-check digests — never storing plaintext keys or passphrases).
   - On Windows hosts (`Platform.isWindows`), load OS user-bound **Windows DPAPI (`crypt32.dll` `CryptProtectData` / `CryptUnprotectData` with `CRYPTPROTECT_UI_FORBIDDEN`)** directly via `dart:ffi` inside `lib/infrastructure/security/os_key_protector_io.dart`, preserving plugin-free builds with Windows Developer Mode OFF (`ADR-0007`).
   - Store only wrapped ciphertext/KDF metadata in `<db>.keymeta.json` (`format: alt-db-key/v1`). On new Windows installations, initialize `osProtected` encryption automatically before opening SQLite; when OS keystore protection is unavailable, require interactive user passphrase setup (`StorageInitPhase.locked` + `DatabaseUnlockView`).
   - Detect legacy unencrypted Phase 14–25 databases explicitly (`SQLite format 3\0` header check) without destroying existing user data, offering atomic staged `VACUUM INTO` + `sqlite3mc` `PRAGMA rekey` upgrade in Settings while preserving `.pre_encrypt.*.sqlite` rollback snapshots.
   - Enforce zero silent plaintext fallback: `openPlatformDatabase` and `NativeDbKeyLifecycleManager` abort cleanly if `keymeta.json` exists or non-plaintext bytes exist without an unlocked key.

## Consequences

- `ThemeSettingsNotifier` retains Light/Dark/System/High-Contrast, Density, Accent, `0.85x`–`2.00x` text scale, and Reduce Motion across desktop/Web restarts and selective/full backups.
- Native production databases boot with active `sqlite3mc` encryption (`chacha20`), interactive lock/unlock, mode switching (`osProtected <-> passphrase`), recovery key export/unlock, and legacy DB encryption upgrade.
- Web/Wasm storage continues relying on origin-sandboxed OPFS/IndexedDB with explicit disclosure (`ADR-0005`).
- Non-Windows OS keychains (`libsecret`, Apple Keychain, Android Keystore) remain deferred to Batches `B04`/`B10`, cleanly bridged by user passphrase protection in the interim.

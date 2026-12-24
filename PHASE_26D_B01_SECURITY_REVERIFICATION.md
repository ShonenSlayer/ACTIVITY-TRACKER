# Phase 26D — Batch B01 Security Re-Verification Report

**Date:** 2026-12-23  
**Workspace:** `C:\Users\nkrna\.gemini\antigravity\scratch\activity-learning-tracker`  
**Reviewer Coverage:** Primary engineering inspection + independent `independent-reviewer` (`6736ff74`) security audit + Phase 26D security/encryption/DB/backup test execution (`26/26` passed, `SEC_TEST_EXIT=0`).

---

## 1. Executive Verdict

**VERDICT: RESOLVED & APPROVED AFTER OPTION B SECURITY REMEDIATION** (`SEC-B01-01` through `SEC-B01-04` fixed, verified by `98/98` passing tests and `independent-reviewer` `VERDICT: APPROVED`)

*(Note: Sections 2–3 below preserve the original Phase 26D Part 1 audit findings chronologically; Section 5 records the completed Option B fixes and post-remediation evidence.)*

Live native database encryption (`sqlite3mc`), Windows DPAPI key wrapping (`dart:ffi` `crypt32.dll`), PBKDF2-HMAC-SHA256 (`210,000` rounds) + AES-256-GCM passphrase wrapping, wrong-passphrase/corrupted-metadata rejection, zero silent plaintext fallback on live DB opens, and interrupted legacy-upgrade rollback are **solid and test-verified**.

However, independent re-verification exposed **two `[HIGH]` plaintext snapshot leaks** outside live DB open:
1. Permanently retained unencrypted `.pre_encrypt.<timestamp>.sqlite` recovery files after legacy encryption succeeds.
2. Unencrypted `VACUUM INTO` safety/export snapshots (`pre_restore_safety_*.sqlite` and `BackupKind.databaseSnapshot`, plus plaintext `encrypt: false` JSON fallback on non-snapshot adapters during `executeRestore`), even when the source database or restored bundle is encrypted.

---

## 2. Ten-Point Security Inspection Matrix

| # | Audit Focus | Observed Code / Test Evidence | Classification | Status / Remediation |
|---|---|---|---|---|
| **1** | `.pre_encrypt.*.sqlite` rollback snapshots | `lib/infrastructure/security/db_key_lifecycle_io.dart:441-497` (`encryptPlaintextDatabase`), `test/unit/b01_persistence_and_encryption_test.dart:548-551` | **`[HIGH]`** | Created atomically via `VACUUM INTO` before swap, **but never deleted or encrypted** after verified encrypted swap. Remains permanently on disk in plaintext. |
| **2** | Plaintext data in snapshots (`VACUUM INTO`, `.pre_encrypt`, migrations, backups) | `db_key_lifecycle_io.dart:451`, `db_connection_native.dart:119-133` (`createNativePreMigrationBackup`), `backup_file_native.dart:117-147`, `backup_recovery_service.dart:142-177, 527-564` | **`[HIGH]`** | `app_database.dart:1418-1985` does not emit plaintext copies during `onUpgrade`; `drift_backup_repository.dart:244-264` exports in-memory maps cleanly. **However**, `createNativePreMigrationBackup` runs `VACUUM INTO '$escaped';` with no cipher/key URI parameters, producing plaintext `.sqlite` files for `pre_restore_safety_*.sqlite` and `BackupKind.databaseSnapshot` even when `_db` is encrypted. Non-snapshot `executeRestore` fallback (`line 556`) calls `createBackup(..., encrypt: false)`. |
| **3** | Snapshot permissions, storage location, lifecycle, cleanup & recovery | `db_key_lifecycle_io.dart:61-65, 441-497`, `backup_file_native.dart:39-147`, `db_connection_native.dart:11-40` | **`[MEDIUM]`** | Stored in `%LOCALAPPDATA%\ActivityLearningTracker\` and `alt_backups\` with inherited user-profile ACLs only (no `0700`/`0600` POSIX tightening). Crash mid-upgrade can leave `.enc_stage.*.sqlite` orphans with no startup sweep. `resolveDefaultNativeDataDirectory()` falls back to `Directory.systemTemp.path` if all env vars are empty. |
| **4** | Whether backups/rollback files can bypass encryption | `backup_recovery_service.dart:142-177` (returns before line 185 `if (encrypt && ...)` check) & `527-564`; `.pre_encrypt.*.sqlite` | **`[HIGH]`** | An encrypted database restored via `executeRestore(..., rawPayload: encryptedBundle, passphrase: ...)` writes an unencrypted `pre_restore_safety_*.sqlite` copy on disk in `alt_backups/`. |
| **5** | Windows DPAPI key protection & error handling | `lib/infrastructure/security/os_key_protector_io.dart:102-277` | **`PASS`** | Uses `CryptProtectData`/`CryptUnprotectData` with `CRYPTPROTECT_UI_FORBIDDEN` (`0x1`) + domain entropy (`activity-learning-tracker:sqlite3mc-dek-v1`), checks all 5 `HeapAlloc` (`HEAP_ZERO_MEMORY`) pointers for `nullptr`, zeroes + `LocalFree`s DPAPI `pbData`, and zeroes + `HeapFree`s heap buffers in `finally`. Errors fail closed (`osKeyUnavailable`). |
| **6** | Passphrase-derived key envelope security | `lib/domain/services/db_key_envelope_codec.dart:145-355` | **`PASS`** | Uses `Random.secure()` for 256-bit DEK, 32-byte salt, 12-byte nonce, `PBKDF2-HMAC-SHA256` (`210,000` rounds enforced on unwrap), `AES-256-GCM`, and `alt-db-key-check-v1:` SHA-256 digest. Plaintext keys and passphrases are never persisted in `DbKeyMetadata` (`alt-db-key/v1`). |
| **7** | Incorrect-passphrase & corrupted-envelope handling | `db_key_envelope_codec.dart:88-132, 249-310`, `db_key_lifecycle_io.dart:78-174` | **`PASS`** | Wrong passphrases return `wrongPassphrase`; wrong 64-hex recovery keys fail integrity verification; malformed JSON returns `corruptedKeyMetadata`; weakened KDF rounds (`< 210,000`), missing `.keymeta.json`, or corrupted DPAPI blobs refuse unlock (`canOpenDatabase == false`). |
| **8** | Interrupted migration & upgrade recovery | `app_database.dart:1418-1985`, `db_key_lifecycle_io.dart:480-497`, `app_state_providers.dart:460-472` | **`PASS`** | Migrations `v1 -> v13`, `v11 -> v13`, and `v12 -> v13` use idempotent `_tableExists`/`_addColumnIfMissing` guards. `encryptPlaintextDatabase` captures `stagePlain` before touching `dbFile` and restores `dbFile` cleanly on swap error. `StorageBootstrapNotifier.enableEncryptionOnLegacyDatabase` re-runs `await initialize()` in `catch` so `state.database` never retains a closed handle. |
| **9** | Actual database encryption vs configuration-only checks | `db_connection_native.dart:75-92`, `db_key_lifecycle_io.dart:457-470, 520-532, 581-598`; runtime `task-5862` | **`PASS`** | Requires non-empty `PRAGMA cipher;`, applies `PRAGMA key`/`rekey = "x'<hex>'"`, validates `!_isPlaintextSqliteHeader` on disk, and runs `PRAGMA integrity_check;`. Confirmed against live standalone Windows EXE (`alt_main_db.sqlite` header `.s......9....Ca.`, not `SQLite format 3\0`). Minor Low note: `_verifyDatabaseOpensWithKey` (`line 581`) can also assert `PRAGMA cipher;` explicitly for consistency. |
| **10** | Accidental plaintext fallback | `db_key_lifecycle_io.dart:80-174`, `db_connection_native.dart:54-69`, `app_state_providers.dart:288-308` | **`PASS` (Live DB)** | Both `NativeDbKeyLifecycleManager` and `openPlatformDatabase` refuse keyless opening whenever `.keymeta.json` exists or non-plaintext bytes exist on disk; `StorageInitPhase.locked`/`error` closes `_activeDb` and wipes `_activeHexKey256` from RAM. Plaintext exposure exists only via Findings #1 & #2 above. |

---

## 3. Detailed Classification & Safe Non-Destructive Correction Proposals

### Issue SEC-B01-01 `[HIGH]`: Unencrypted `.pre_encrypt.<ts>.sqlite` Retained Permanently After Legacy Encryption
- **Locations:** `lib/infrastructure/security/db_key_lifecycle_io.dart:441-497`; asserted present in `test/unit/b01_persistence_and_encryption_test.dart:548-551`.
- **Risk:** Anyone reading `%LOCALAPPDATA%\ActivityLearningTracker\` post-upgrade finds an exact plaintext copy (`alt_main_db.sqlite.pre_encrypt.<ts>.sqlite`) containing all historical notes, journals, tasks, and activities.
- **Safe Non-Destructive Remediation (never delete the only recoverable copy prematurely):**
  1. Keep `stagePlain` during `encryptPlaintextDatabase` as an atomic rollback safety net.
  2. Immediately after `stageEnc.renameSync(dbFile.path)` **AND** a post-rename verified reopen (`_verifyDatabaseOpensWithKey(dbFile, hexKey)` confirming `PRAGMA integrity_check == 'ok'` AND key-check match) — OR only after `StorageBootstrapNotifier.initialize()` completes post-upgrade boot cleanly:
     - **Preferred safer option:** Encrypt `stagePlain` into a `.pre_encrypt.<ts>.altbak.enc` wrapped under the newly established recovery key / passphrase (or zero-fill / securely delete `stagePlain` once post-upgrade `AppDatabase` queries succeed AND give the user an explicit pre-upgrade encrypted `.altbak.enc` confirmation). Never delete `stagePlain` if `dbFile` verification has not succeeded first.

### Issue SEC-B01-02 `[HIGH]`: Plaintext `VACUUM INTO` Safety Snapshots & `databaseSnapshot` Exports on Encrypted Databases
- **Locations:**
  - `lib/infrastructure/database/connection/db_connection_native.dart:119-133` (`createNativePreMigrationBackup`)
  - `lib/infrastructure/backup/backup_file_native.dart:117-147` (`writeSqliteSnapshot`)
  - `lib/application/services/backup_recovery_service.dart:142-177` (`BackupKind.databaseSnapshot`) and `527-564` (`executeRestore`)
- **Risk:** Calling `VACUUM INTO '<path>'` on an encrypted `sqlite3mc` handle writes an **unencrypted** `.sqlite` copy (`isEncrypted: false`), causing `executeRestore` (even when restoring an `.altbak.enc` encrypted bundle!) to leave an unencrypted `pre_restore_safety_*.sqlite` copy on disk. Additionally, `createBackup(kind: BackupKind.databaseSnapshot, encrypt: true)` returns before line 185 encryption validation.
- **Safe Non-Destructive Remediation:**
  1. Thread an optional `isEncryptedDatabase` / `activeHexKey256` (or dedicated encrypted safety-bundle path) into `BackupRecoveryService.executeRestore`: when the live DB is encrypted (or the incoming bundle is encrypted), create the pre-restore safety snapshot as an encrypted `.altbak.enc` using either the restore passphrase or a recovery-key-derived wrapper — never silent `encrypt: false` plaintext `.sqlite` or `.altbak`.
  2. Reject `BackupKind.databaseSnapshot` with `encrypt == true` unless encrypted with `sqlite3mc` (`PRAGMA key`) or `.altbak.enc`, and display an explicit plaintext-file warning confirmation when exporting an unencrypted raw SQLite snapshot from an encrypted workspace.

### Issue SEC-B01-03 `[MEDIUM]`: Directory ACLs, Orphan Staging Cleanup, and `systemTemp` Fallback
- **Locations:** `db_connection_native.dart:11-40`, `db_key_lifecycle_io.dart:61-65, 441-497`.
- **Safe Remediation:** Restrict file permissions on POSIX targets (`chmod 700` dir / `chmod 600` `.keymeta.json` & `.sqlite`), refuse `Directory.systemTemp.path` fallback for production DBs without explicit test override, and prune confirmed-orphaned `.enc_stage.*.sqlite` files on verified encrypted boot.

### Issue SEC-B01-04 `[LOW]`: Minor Hardening & Cosmetic Items
- Assert non-empty `PRAGMA cipher;` inside `_verifyDatabaseOpensWithKey` (`db_key_lifecycle_io.dart:581-598`).
- `BackupPreferencesEntry.defaults` sets `defaultEncrypt: false` (`drift_backup_repository.dart:70`), mitigated because `autoBackupEnabled` defaults to `false` and `runAutoBackupIfDue` (`backup_recovery_service.dart:649-651`) skips unencrypted downgrade when `defaultEncrypt: true` lacks a session passphrase.

---

## 4. Security & Regression Tests Run in Phase 26D

Executed during initial Part 1 inspection (`BypassSandbox: true`, zero tests skipped or modified):
- **Command:** `flutter test --no-pub -r compact test/unit/b01_persistence_and_encryption_test.dart test/unit/security_hardening_test.dart test/database/drift_foundation_test.dart test/unit/backup_recovery_test.dart`
- **Observed Result:** **`+26: All tests passed!`** (`14s`, `SEC_TEST_EXIT=0`).

---

## 5. Option B Remediation Closure & Independent Verification

Following explicit user authorization for Option B:
1. **`SEC-B01-01` Resolved (`db_key_lifecycle_io.dart`, `db_connection_native.dart`):** `encryptPlaintextDatabase` performs post-swap verification (`!hasPlaintextSqliteHeader(dbFile)`, `_verifyDatabaseOpensWithKey` with `PRAGMA cipher;` + `PRAGMA integrity_check == 'ok'`, and `_verifyMetadataUnwrapsToKey`) before calling `secureDeleteFile(stagePlain)` and `_retireStagingArtifactsSafely`. Failure rollback preserves `stagePlain` unless rolled-back `dbFile` passes plaintext integrity verification. `resolveStartupOpen` recovers missing/interrupted mid-swap DBs from valid `.pre_encrypt.*.sqlite`, never deletes `.pre_encrypt` when locked, and retires orphaned `.pre_encrypt`/`.enc_stage` files only after verified unlock.
2. **`SEC-B01-02` Resolved (`db_connection_native.dart`, `backup_file_*.dart`, `backup_recovery_service.dart`, `app_state_providers.dart`, `data_management_controller.dart`, `data_management_screen.dart`):** Empirically confirmed `VACUUM INTO` under `sqlite3mc` inherits ChaCha20 key protection and verified every encrypted `createNativePreMigrationBackup` / `writeSqliteSnapshot` output passes `!hasPlaintextSqliteHeader` (deleting and aborting otherwise). Wired `isDatabaseEncrypted` and `databaseHexKey256Provider` in all production callers; `executeRestore` uses encrypted `sqlite3mc` snapshots or encrypted `.altbak.enc` safety backups (`never` falling back to `encrypt: false` when DB or incoming bundle is encrypted) and fails closed if protection is unavailable.
3. **`SEC-B01-03` & `SEC-B01-04` Resolved:** `resolveDefaultNativeDataDirectory()` refuses volatile `Directory.systemTemp` fallback (`PersistenceFailureException`), `restrictPrivatePathPermissions` sets POSIX `700`/`600` ACLs across data/backup/attachment dirs and key/snapshot files, `_verifyDatabaseOpensWithKey` asserts `PRAGMA cipher;`, and `runAutoBackupIfDue` never receives `_activeHexKey256`. *(Non-blocking note from independent reviewer: Dart's `FileMode.write` inside `secureDeleteFile` truncates prior to writing zeroes before `deleteSync()`.)*
4. **Post-Remediation Verification Gate (`task-6012`):**
   - `dart format --output=none --set-exit-if-changed lib test`: `156` files (`0` changed), `FMT=0`.
   - `flutter analyze --fatal-infos --fatal-warnings lib test`: `No issues found!`, `ANZ=0`.
   - Full `flutter test --no-pub -r compact`: **`+98: All tests passed!`** (`0` skipped, `0` failed), including Windows DPAPI end-to-end legacy DB upgrade -> restart -> encrypted snapshot -> encrypted restore disk sweep (`0` plaintext `.sqlite` files retained).
   - `flutter build web --release --no-pub`: `WEB_BUILD=0` (`build/web`).
   - `flutter build windows --release --no-pub`: `WIN_BUILD=0` (`build/windows/x64/runner/Release/activity_learning_tracker.exe`).
   - **Independent Security Review (`6736ff74`):** Re-audited all remediated files and returned **`VERDICT: APPROVED`**.

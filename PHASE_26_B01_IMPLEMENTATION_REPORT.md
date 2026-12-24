# Phase 26 — Batch B01 Implementation Report

**Project:** Activity & Learning Tracker  
**Workspace:** `C:\Users\nkrna\.gemini\antigravity\scratch\activity-learning-tracker`  
**Phase / Scope:** Phase 26C — Batch `B01` (Security, Persistence, Hygiene, CI Hardening & Safe Modularization)  
**Baseline Preserved:** `main` @ `12d7656f3fd91c547301fa827474d60756584d00`, initial commit `be6cabfdbe642043f8c102de944298bff15c7545`, tag `v1.0.0+1`, `dist/` Phase 14–17 archives, and `pubspec.lock`.

---

## 1. Executive Summary

Batch `B01` (`B01.1` through `B01.5`) has been implemented, audited by both `flutter_a11y_agent` (WCAG 2.2 AA UI audit) and `independent-reviewer` (final `VERDICT: APPROVED`), and verified after the final code edit via clean formatting (`156` files, `0` changed), static analysis (`0` issues), full test suite (`95/95` passing), and release builds for both **Web (`build/web`)** and **Windows x64 (`activity_learning_tracker.exe`)**.

---

## 2. Task Completion Details

### B01.1 — Theme & Accessibility Preference Persistence (`REQ-SET-02`, Schema `v13`)
- **Database Schema (`lib/infrastructure/database/app_database.dart`, `app_database.g.dart`):**
  - Incremented `AppDatabase.schemaVersion` from `12` to `13` (`60` relational tables + `notes_fts`).
  - Added singleton `AppearancePreferences` table (`appearance_preferences`: `theme_preference`, `density`, `accent`, `text_scale`, `reduce_motion`, `updated_at_utc_ms`).
  - Added idempotent `if (from < 13)` migration (`_tableExists('appearance_preferences')`), documented in `DATABASE_DESIGN.md` and `docs/adr/ADR-0011-appearance-persistence-and-native-db-encryption.md`.
- **Repository & Backup Integration (`lib/infrastructure/repositories/drift_preferences_repository.dart`, `lib/domain/services/backup_bundle_codec.dart`, `lib/infrastructure/repositories/drift_backup_repository.dart`):**
  - Added `AppearancePreferencesRecord`, `loadAppearancePreferences()`, `saveAppearancePreferences()`, and `resetAppearancePreferences()` with corruption safety (invalid enum names revert to safe defaults; non-finite `NaN`/`Infinity` `textScale` resets to `1.0`, out-of-range values clamp to `[0.85, 2.00]`).
  - Added `appearance_preferences` to `BackupModuleCategory.preferences` in topological backup/restore order with selective upsert support.
- **Flicker-Free Startup Hydration (`lib/app/bootstrap/theme_settings_provider.dart`, `lib/app/bootstrap/app_state_providers.dart`):**
  - Extracted `ThemeSettingsNotifier` into `theme_settings_provider.dart` (re-exported by `app_state_providers.dart`).
  - `StorageBootstrapNotifier.initialize()` preloads `hydratedAppearance` inside initialization before emitting `StorageInitPhase.ready`, avoiding Riverpod circular dependencies and post-launch theme flicker.

### B01.2 — Production Native `sqlite3mc` Encryption Key Lifecycle (`REQ-NFR-03`)
- **Pure-Dart Key Envelope (`lib/domain/services/db_key_envelope_codec.dart`):**
  - Implemented `DbKeyMetadata` (`alt-db-key/v1`), `DbProtectionMode` (`osProtected`, `passphrase`, `legacyUnencrypted`), and `DbKeyEnvelopeCodec` (`Random.secure()` 256-bit DEK, `PBKDF2-HMAC-SHA256` `210,000` rounds + `AES-256-GCM` key wrapping, SHA-256 key-check digests; minimum 8-char passphrase). Plaintext keys and passphrases are never persisted.
- **Win32 DPAPI FFI Key Protector (`lib/infrastructure/security/os_key_protector*.dart`):**
  - Implemented Windows DPAPI (`crypt32.dll` `CryptProtectData` / `CryptUnprotectData` with `CRYPTPROTECT_UI_FORBIDDEN`, `kernel32.dll` `HeapAlloc`/`HeapFree`/`LocalFree`) using `dart:ffi`, keeping `pubspec.yaml` free of Windows C++ plugin symlinks while Windows Developer Mode is OFF.
  - Native heap and DPAPI output buffers are explicitly overwritten with zeroes inside `finally` blocks before `HeapFree`/`LocalFree`. Non-Windows/Web stubs report `isSupported => false` cleanly.
- **Key Lifecycle Manager (`lib/infrastructure/security/db_key_lifecycle*.dart`) & Connection Guard (`lib/infrastructure/database/connection/db_connection_native.dart`):**
  - Clean first-run native databases auto-initialize `osProtected` encryption on Windows or enter `passphraseSetupRequired` when OS keystore support is unavailable.
  - Legacy unencrypted Phase 14–25 databases (`SQLite format 3\0` header check) are preserved explicitly (`readyLegacyUnencrypted`) and can be atomically upgraded via `encryptPlaintextDatabase` (`VACUUM INTO` + `PRAGMA rekey`, keeping `.pre_encrypt.<ts>.sqlite` rollback snapshots).
  - Enforced **zero silent plaintext fallback**: missing/corrupted `.keymeta.json` or non-plaintext `.sqlite` bytes fail closed (`canOpenDatabase == false`), and `openPlatformDatabase` accepts `requireEncryption` and refuses keyless open whenever metadata or ciphertext headers exist.
- **Bootstrap & Interactive Lock / Settings UI (`lib/app/bootstrap/app_state_providers.dart`, `lib/app/shell/adaptive_app_shell.dart`, `lib/app/states/database_unlock_view.dart`, `lib/features/settings/database_security_card.dart`, `lib/features/data_management/data_management_screen.dart`):**
  - `_activeHexKey256` is stored only in a private notifier field (`StorageBootstrapNotifier`) and cleared on `lockDatabase`, `dispose`, error, or lock state.
  - Added `StorageInitPhase.locked` blocking app shell routes until passphrase/recovery unlock succeeds, plus Settings controls (`DatabaseSecurityCard`: lock workspace, encrypt legacy DB, switch protection mode / change passphrase, reveal & copy 64-hex recovery key) and Data Management status indicator.

### B01.3 — CI Security Workflow Hardening & Dependabot Review (`REQ-NFR-11`)
- **Security Workflow Hardening (`.github/workflows/security.yml`, `.github/dependabot.yml`):**
  - Updated paired `github/codeql-action/init` and `github/codeql-action/analyze` to commit SHA `536ab0cf61cdc964bbc218ac93b5274e7c297b2c` (`v4.39.7`, addressing `GHSA-r4rr-x8p7-qv2x` and `GHSA-xxjw-29hm-5vc9`).
  - Added `codeql-action` Dependabot group in `.github/dependabot.yml` so future CodeQL updates arrive as a single compatible PR.
- **Live Dependabot PR `#1`–`#9` Status (Re-verified via `gh.cmd pr list`):**
  - All 9 Dependabot PRs (`#1`–`#9`) remain `OPEN` and untouched per Phase 26 authorization boundary (`#1`–`#4`, `#6`–`#9` still anchored to `be6cabfd...`; `#5` `actions/checkout` `7.0.1` anchored to `12d7656f...`).
  - Once `.github/workflows/security.yml` is committed and pushed, `#1` and `#2` will be superseded cleanly by `v4.39.7`. Remote CI execution on the updated workflow awaits explicit push authorization.

### B01.4 — Obsolete Code & Documentation Hygiene (`REQ-NFR-02`)
- Migrated `test/widget/app_shell_design_system_test.dart` off `ModulePlaceholderScreen` to `AppAccessibleChartPlaceholder`.
- Deleted unused `lib/features/placeholders/module_shell_screens.dart` and removed the empty `lib/features/placeholders/` directory.
- Replaced the stale Phase 00 banner in `README.md` with accurate Phase 26 architecture, target status, and `B01`–`B10` roadmap context.

### B01.5 — Safe Modularization (`REQ-NFR-01`)
- Extracted `lib/app/bootstrap/theme_settings_provider.dart` from `lib/app/bootstrap/app_state_providers.dart`.
- Extracted `lib/features/settings/database_security_card.dart` from `lib/features/settings/settings_shell_screen.dart`.
- Extracted `lib/application/services/reconciliation_summaries.dart` from `lib/application/services/domain_services.dart` with full `export 'reconciliation_summaries.dart';` compatibility.

---

## 3. Multi-Agent Review & Remediation Log

| Reviewer / Agent | Scope Audited | Findings & Resolution | Final Verdict |
|---|---|---|---|
| `flutter_a11y_agent` (`bd28f04e...`) | `database_unlock_view.dart`, `database_security_card.dart`, `b01_persistence_and_lock_ui_test.dart` | Reported 9 findings (per-field `InputDecoration.errorText` binding, visibility toggles on recovery/dialog fields, non-color-only `"Error: ..."` + `Icons.error_outline` inside persistent `Semantics(liveRegion: true)`, un-squeezed vertical error banner, `scrollable: true` on all `AlertDialog`s, copy `SnackBar`, `headingLevel: 2`, keyboard focus/`next`/`done` chaining, expanded `meetsGuideline` checks). **All 9 resolved.** | Fixed & regression-tested |
| `independent-reviewer` (`6736ff74...`) | Complete B01 code, security, FFI, schema `v13`, CI, & docs diff | Caught `enableEncryptionOnLegacyDatabase` leaving a closed `_activeDb` handle in `StorageBootstrapState.database` if `encryptPlaintextDatabase` threw; also suggested negative-path tests for wrong recovery key and downgrade block. Fixed with `try/catch` `await initialize(); rethrow;` and added both unit tests. | **`VERDICT: APPROVED`** (post-fix re-audit) |

---

## 4. Remaining Deferred Items Outside B01

- **Commit, Push & Remote CI Verification:** Requires explicit user authorization before creating commits/tags, pushing to `origin/main`, running updated `security.yml`, or triaging Dependabot PRs `#1`–`#9`.
- **Non-Windows OS Keystores (`libsecret`, Apple Keychain, Android Keystore):** Deferred to Batches `B04` / `B10`; safely bridged on non-Windows hosts by interactive user passphrase setup/unlock.
- **Batches `B02` – `B10`:** Not started cleanly in accordance with Phase 26 scope (`B01` only).

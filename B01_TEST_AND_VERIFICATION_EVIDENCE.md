# Batch B01 Test & Verification Evidence

**Date:** 2026-12-23  
**Workspace:** `C:\Users\nkrna\.gemini\antigravity\scratch\activity-learning-tracker`  
**Toolchain Verified:** Flutter `3.50.3` (`channel stable`, revision `493b58a7f9`) • Dart `3.14.3` (`windows_x64`)

---

## 1. Post-Final-Edit Verification Commands & Observed Results

All checks below ran cleanly after the final code and test edit (with `BypassSandbox: true` required for Flutter/Dart CLI execution on this Windows host):

| Check | Command | Observed Result |
|---|---|---|
| **Code Formatting** | `dart format --output=none --set-exit-if-changed lib test` | `Formatted 156 files (0 changed) in 3.08 seconds.` (`FMT=0`) |
| **Static Analysis** | `flutter analyze --fatal-infos --fatal-warnings lib test` | `No issues found! (ran in 2.5s)` (`ANZ=0`) |
| **Full Automated Test Suite** | `flutter test --no-pub -r compact` | **`+98: All tests passed!`** (`54s`, `FULL_TEST=0`, `0` skipped, `0` failed — post-Option B security remediation) |
| **Web Production Build** | `flutter build web --release --no-pub` | `√ Built build\web` (`70.3s`, `WEB_BUILD=0`, Wasm dry-run succeeded) |
| **Windows x64 Release Build** | `flutter build windows --release --no-pub` | `√ Built build\windows\x64\runner\Release\activity_learning_tracker.exe` (`48.7s`, `WIN_BUILD=0`) |
| **YAML Schema Check (B01.3)** | Dart `package:yaml` `loadYaml` on `.github/workflows/security.yml` & `.github/dependabot.yml` | `PARSED_OK` (`EXIT=0`) |
| **Dependabot PR Live Query** | `gh.cmd pr list --repo ShonenSlayer/ACTIVITY-TRACKER --state all` | 9 `OPEN` PRs (`#1`–`#9`), unmodified (`EXIT=0`) |
| **Phase 17 `dist/` Integrity** | `Get-FileHash dist\*.zip, dist\SHA256SUMS.txt -Algorithm SHA256` | Hashes identical (`2A3368A3...`, `944A597A...`, `A057DE4E...`) |

---

## 2. Batch B01 New Automated Coverage

1. **`test/unit/b01_persistence_and_encryption_test.dart` (`7` unit/integration tests):**
   - `B01.1` Theme, high-contrast, density, accent, text scale, and reduce motion persist and restore across `AppDatabase` restarts (`schemaVersion == 13`), sanitize corrupted/unknown enums and `NaN`/out-of-range `textScale`, and survive selective `alt-backup/v1` restore.
   - `B01.2` Native `sqlite3mc` passphrase lifecycle verifies ciphertext bytes on disk (`!isPlaintextSqliteFile`), blocks keyless and wrong-key fallback (`openPlatformDatabase(requireEncryption: true)` and `NativeDbKeyLifecycleManager`), recovers via 64-hex recovery key, and rejects wrong 64-hex recovery keys.
   - `B01.2` & `SEC-B01-01`/`02` Legacy unencrypted SQLite DB upgrades atomically to `sqlite3mc` encrypted, retires `.pre_encrypt`/`.enc_stage` staging files once verified, inherits `sqlite3mc` encryption on both `databaseSnapshot` and `executeRestore` safety `.sqlite` files, and blocks downgrade to `DbProtectionMode.legacyUnencrypted`.
   - `B01.2` Failed `enableEncryptionOnLegacyDatabase` error recovery cleanly reopens the rolled-back legacy DB instead of leaving a closed `AppDatabase` handle.
   - `SEC-B01-01` Crash recovery restores missing/mid-swap DB from verified `.pre_encrypt` snapshot, preserves `.pre_encrypt` when locked, and sweeps orphaned `.pre_encrypt`/`.enc_stage` artifacts only after verified unlock.
   - `SEC-B01-02` Fail-closed enforcement rejects encrypted DB snapshots without active key and rejects non-snapshot/Web restore without passphrase instead of falling back to `encrypt: false`.
   - Windows DPAPI end-to-end production test (`StorageBootstrapNotifier` + `BackupRecoveryService`) upgrades legacy DB, restarts via Windows DPAPI, creates encrypted snapshot & safety restore, and verifies zero plaintext `.sqlite` files remain on disk.
2. **`test/widget/b01_persistence_and_lock_ui_test.dart` (`2` widget/accessibility tests):**
   - End-to-end Settings restart test: flips Theme (`High Contrast`), Density (`Compact`), Accent (`Indigo Ink`), and `Reduce Motion`, disposes and restarts against the same directory, verifying persisted restoration via real Windows DPAPI + `sqlite3mc`.
   - Lock/Unlock & Settings Security Card flow: switches to passphrase lock, triggers `DatabaseUnlockView`, exercises recovery-mode visibility toggles, validates `Blocked` live banner + `InputDecoration.errorText` on wrong passphrase, unlocks with real passphrase, opens `Change Passphrase / Unlock Mode` dialog, validates error region (`Error: Passphrase must be at least 8 characters.`), and runs `meetsGuideline` (`textContrastGuideline`, `androidTapTargetGuideline`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline`).
3. **Updated Migration & Architecture Tests:**
   - `test/unit/release_readiness_test.dart` and `test/unit/ai_automation_test.dart` updated for `user_version == 13` migration (`v1 -> v13` and `v11 -> v13`).
   - `test/widget/app_shell_design_system_test.dart` updated to use `AppAccessibleChartPlaceholder` after removing obsolete `module_shell_screens.dart`.
   - `test/performance/phase14_performance_benchmark_test.dart` observed metrics during full run: `coldOpenMs=268 warmOpenMs=10 emptyBootMs=364 seedMs=2275 seededBootMs=846 analyticsColdMs=86 searchFtsMs=103 backupPlainMs=279 backupEncMs=1611 backupRestoreMs=1922 mig11to12Ms=20 rssStartMB=203.3 rssEndMB=274.2`.

---

## 3. Explicit Scope & Unverified Boundaries (Honest Reporting)

- **Remote GitHub Actions execution of updated `.github/workflows/security.yml` (`codeql-action` `v4.39.7`):** Not yet run remotely because `.github/workflows/security.yml` changes are uncommitted pending explicit Git push authorization.
- **Interactive Packaged Binary Smoke on Post-B01 Builds:** Rebuilt release binaries (`build/web` and `build/windows/x64/runner/Release/activity_learning_tracker.exe`) compiled cleanly (`WEB_BUILD=0`, `WIN_BUILD=0`); live post-B01 Chrome CDP / standalone EXE launch smoke was not separately executed (note Phase 17 `dist/` packages are untouched and preserve their prior hashes).
- **Manual Human Assistive Technology (`Narrator.exe` / NVDA):** Remains queued for Batch `B05` human walkthrough.
- **Other OS Targets (`Linux`, `macOS`, `Android`, `iOS`, `ChromeOS`, `Windows ARM64`):** Unimplemented/blocked locally per `PLATFORM_SUPPORT_AND_VERIFICATION_MATRIX.md`.

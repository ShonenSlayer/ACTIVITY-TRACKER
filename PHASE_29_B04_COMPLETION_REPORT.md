# Phase 29 Completion Report — B03 Local Git Checkpoint, ADR-0013 & Batch B04 Native OS Platform Adapters

**Date:** 2026-12-26  
**Workspace:** `C:\Users\nkrna\.gemini\antigravity\scratch\activity-learning-tracker`  
**Schema Version:** `v15` (`68` relational Drift tables + `notes_fts`, unchanged in Phase 29)  
**Git Branch & HEAD:** `main` at `2d10bf47d4747734e89aec450c26d5a65d024c01` (`B03` local checkpoint, `6` commits ahead of `origin/main`)  
**Preserved Tag & Archives:** Annotated tag `v1.0.0+1` (`d455cc863d10a621d257d3044d4582515d58b95d` -> `be6cabfdbe642043f8c102de944298bff15c7545`) and Phase 17 `dist/` release ZIPs intact.

---

## 1. Executive Summary

Phase 29 completed all authorized stages sequentially without crossing any restricted Git, Dependabot, release, or Windows system-settings boundaries:

1. **Part A — B03 Local Git Checkpoint (`PASS`):** Committed Batch B03 cleanly at `2d10bf47d4747734e89aec450c26d5a65d024c01` (`feat(activities): add durable ActivitySession crash recovery`, parent `b1a4c79`), leaving `v1.0.0+1`, remote tracking, Dependabot PRs, and `dist/` archives untouched.
2. **Part B — ADR-0013 Policy Resolution (`PASS`):** Confirmed Windows Developer Mode remains **OFF** locally (`reg query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock" /v AllowDevelopmentWithoutDevLicense` absent) and recorded [docs/adr/ADR-0013-ci-first-native-plugins-and-dev-mode-policy.md](docs/adr/ADR-0013-ci-first-native-plugins-and-dev-mode-policy.md), routing Windows C++ plugin compilation to `windows-latest` CI while keeping local verification grounded in VM tests, `dart:ffi` DPAPI tests, and Web/PWA builds.
3. **Parts C–N — Batch B04 Implementation, Verification & Independent Audits (`PASS`):** Implemented real infrastructure adapters, pure-Dart security/URL/key-envelope policies, UI/UX & WCAG workflows, Web PWA precaching (`alt-app-shell-v5`), and live capability visibility while preserving `lib/core/` and `lib/domain/` 100% plugin-free. Post-edit checks passed across formatting (`184` files, `0` changed), static analysis (`0` issues), full unit/widget test suite (**`126/126` passed**), PoC packages (`2/2` & `15/15`), Web release build (`82.1s`), and live headless Chrome `159` CDP checks.

---

## 2. Part A & Part B Verification Evidence

- **Git Lineage:** `main` -> `2d10bf47d4747734e89aec450c26d5a65d024c01`; `git rev-parse v1.0.0+1` -> `d455cc863d10a621d257d3044d4582515d58b95d`; zero pushes, zero tag mutations, zero Dependabot PR mutations, zero public GitHub Releases.
- **Preserved Phase 17 `dist/` Checksums (`Get-FileHash -Algorithm SHA256`):**
  - `dist/activity_learning_tracker-v1.0.0+1-windows-x64-portable.zip`: `2A3368A38616C8AED2B9465BC9E868A3F4D47502FDADC14B92A5B430DEADFBCB`
  - `dist/activity_learning_tracker-v1.0.0+1-web-pwa.zip`: `944A597A2039E169F7C6D2486A4830F610560D5F74F73CA7D4E26B94C44D51D6`
- **Windows Developer Mode Status:** Remains **OFF** (`AllowDevelopmentWithoutDevLicense` key/value absent from registry).

---

## 3. Batch B04 Implemented Architecture & Deliverables

### A. Dependencies Added (`pubspec.yaml`, `pubspec.lock`, `THIRD_PARTY_NOTICES.md`)
- `flutter_local_notifications: ^23.2.0`
- `flutter_secure_storage: ^11.2.0`
- `file_picker: ^13.6.3`
- `url_launcher: ^6.3.3`
- `audioplayers: ^6.8.1`

### B. Pure-Dart Policy & Key Envelope Hardening (`lib/core/`, `lib/domain/`)
- **`lib/core/validation/safe_url_policy.dart`:** Validates external HTTP/HTTPS URLs, blocks dangerous schemes (`javascript:`, `data:`, `file:`, `vbscript:`, `mailto:`), and formats clean host/path previews for confirmation dialogs.
- **`lib/core/validation/input_validators.dart`:** Aligned `validateAttachmentUpload` default and error copy consistently at `25 MiB` (matching `AttachmentStorageNative` and `PlatformFilePickerAdapter`).
- **`lib/domain/services/db_key_envelope_codec.dart`:** Added `wrapDekWithVaultKey` and `unwrapDekWithVaultKey` to encrypt/unwrap the database DEK with a hardware/vault-backed secret cleanly in pure Dart.

### C. Platform Adapters Behind `lib/infrastructure/` (Isolation Preserved)
- **Notifications (`lib/infrastructure/notifications/flutter_local_notifications_adapter.dart`):** `PluginNotificationPlatformAdapter` implements channel setup, deterministic `stableNotificationId`, `buildSafeNotificationContent` payload masking, `NotificationVisibility.private`, explicit OS permission queries/requests, and strict `queryPermissionStatus() == granted` enforcement inside `scheduleNativeBestEffort`.
- **Secure Key Storage (`lib/infrastructure/security/flutter_secure_storage_adapter.dart`, `db_key_lifecycle_io.dart`):** Keeps Win32 DPAPI FFI primary on Windows (working with Dev Mode OFF) while integrating `PluginSecureKeyStorageAdapter` fail-closed cross-OS vault fallback for Linux/macOS/Android/iOS.
- **File Picker & Save Copy (`lib/infrastructure/attachments/platform_file_picker_adapter.dart`, `attachment_storage_native.dart`):** Wraps `file_picker` v13 (`pickFile`, `pickFiles`, `saveFile`, `kIsWeb` Blob handling) and enforces `validateAndBuildPayload` (`1..25 MiB` attachments, `<= 64 MiB` backups, non-empty allowlist, traversal/NUL blocking, executable PE/ELF/Mach-O magic-byte rejection).
- **Safe External Launcher (`lib/infrastructure/launcher/safe_external_launcher.dart`, `lib/app/design_system/safe_link_launcher.dart`):** Enforces `SafeUrlPolicy` and explicit domain/path confirmation (`confirmAndLaunchExternalUrl`) before delegating to `url_launcher`.
- **Focus Completion Chime (`lib/infrastructure/audio/focus_audio_cue_adapter.dart`, `assets/audio/focus_chime.wav` `24,300` B):** Plays an optional calm local WAV asset (`ServicesBinding` guard + async timeouts) with graceful no-crash fallback when audio hardware is unavailable.
- **Runtime Capability Matrix (`lib/infrastructure/platform/platform_capability_matrix.dart`):** Computes honest per-runtime capability statuses (`osKeyProtectorAvailable`, `notificationGranted`, picker, audio, external URL, metadata-only Web attachment disclosures).

### D. Service, Provider, UI & Accessibility Integration
- **`lib/app/bootstrap/app_state_providers.dart`:** Exposes B04 adapter providers (`notificationAdapterProvider`, `platformFilePickerAdapterProvider`, `focusAudioCueAdapterProvider`, `safeExternalLauncherProvider`, `secureKeyStorageAdapterProvider`, and `attachmentStorageOverrideProvider`) and injects them cleanly into `CalendarReminderService` and `NotesJournalService`.
- **Reminders & Calendar (`calendar_reminder_service.dart`, `calendar_controller.dart`, `calendar_screen.dart`, `reminders_center_screen.dart`):** Gates `scheduleReminder`, `snoozeReminder`, and `reconcileAndRecover` on `prefs.permissionStatus == granted`, cancels native scheduled IDs on snooze/dismiss/miss, exposes `'Request OS Permission'` CTA, and announces `lastInfoBanner` via `liveRegion: true`.
- **Notes & Data Management (`notes_controller.dart`, `notes_dialogs.dart`, `data_management_screen.dart`):** Replaced `'application/pdf (placeholder bytes)'` with `'Choose File from Device...'`, `'Save Copy of ...'`, safe text/metadata preview, and `'Pick Backup File...'` / `'Pick CSV File...'`; separated `_restorePickerError` and `_csvPickerError`; redacted all filesystem/exception messages via `SensitiveDataRedactor.redactError`; wrapped errors, previews, and selected-file badges in `Semantics(liveRegion: true)`.
- **Focus, Learning, Goals, Projects & Shell (`focus_routine_controller.dart`, `focus_screen.dart`, `learning_screen.dart`, `goals_screen.dart`, `projects_tasks_screen.dart`, `adaptive_app_shell.dart`, `app_components.dart`, `universal_state_widgets.dart`, `database_security_card.dart`):**
  - Focus adds `completionSoundEnabled` persistence, `_chimePlayedSessionIds` deduplication, `'Play audio chime when focus completes'` toggle, `'Test Chime'` preview + `infoBanner`, and widened `_KpiTile` (`250`) + `Wrap` layout.
  - Learning/Goals/Projects wire `'Open Link'` via `confirmAndLaunchExternalUrl` and contextual delete tooltips.
  - `AppStatusBadge` enables `softWrap: true` without ellipsis truncation; `AppAdvisoryBanner` supports configurable `liveRegion`; `_NavigationDrawerSheet` keeps all 14 destinations mounted in `SingleChildScrollView(child: Column(...))` at `2.0x` text scale; `FocusScreen` uses `ListView(scrollCacheExtent: const ScrollCacheExtent.pixels(1200), ...)` without deprecated APIs.
  - Settings security card renders live `_PlatformCapabilitiesSection` reflecting `security.osKeyProtectorAvailable` and live `calendarControllerProvider` notification permission status.
- **Web PWA & CI (`web/index.html`, `web/offline_sw.js`, `.github/workflows/ci.yml`):** Updated Web CSP (`media-src 'self' blob: data:` while preserving no `'unsafe-inline'` in `script-src`), bumped service worker to `alt-app-shell-v5` (`32` precached assets including `focus_chime.wav`), and added `test/unit/b04_platform_adapters_test.dart` to `ci.yml` `windows-release`.

---

## 4. Verification Evidence After Final Code Edit

| Check | Scope / Command | Observed Result |
|---|---|---|
| **Formatting** | `dart format --output=none --set-exit-if-changed lib test` | **`184` files (`0` changed)** — `PASS` |
| **Static Analysis** | `dart analyze --fatal-infos --fatal-warnings lib test` | **`No issues found!`** — `PASS` |
| **Root Automated Suite** | `flutter test --no-pub -r compact` | **`126/126` passed (`0` failed, `0` skipped)** in `01:10` (includes `test/unit/b04_platform_adapters_test.dart`, `test/widget/b04_platform_workflows_test.dart`, `test/unit/architecture_boundary_test.dart`, `test/widget/accessibility_hardening_test.dart`, `test/widget/focus_routines_workflow_test.dart`, and all `B01`–`B03` / Phase 02–14 tests) — `PASS` |
| **PoC Packages** | `poc/encryption_poc` (`dart analyze` + `dart test`) & `poc/poc_harness` (`dart analyze` + `flutter test --no-pub`) | `encryption_poc`: `No issues found!`, `POC03_CIPHER=chacha20 SQLITE_VERSION=3.54.1`, **`2/2` passed**; `poc_harness`: `No issues found!`, **`15/15` passed** — `PASS` |
| **Web Production Build** | `flutter build web --release --no-pub` | Compiled cleanly in **`82.1s`** (`Wasm dry run succeeded`, `build/web`) — `PASS` |
| **Live Headless Chrome `159` & Edge `156` CDP** | Served rebuilt `build/web` on `http://127.0.0.1:41929/` via `serve_web.dart` + Chrome `159` (`cdp_smoke_b04.dart`) & Edge `156.0.4314.58` (`edge_cdp_b04.dart`) | Both browsers: `hasFlutterView: true`, `offline_sw.js` `activated`, `cacheKeys: ["alt-app-shell-v5"]`, `wavCached: true`; `OFFLINE_CHECK`: `hasFlutterView: true`, `offlineWavBytes: 24300`; `AXTREE_NODES: 10`; **`CONSOLE_ERRORS: 0`**, **`CSP_VIOLATIONS: 0`**, **`EXTERNAL_REQUESTS: 0`** — `PASS` |
| **OSV Dependency & Secret Scan** | Batch query `https://api.osv.dev/v1/querybatch` (`osv_check.dart`) across all 3 lockfiles + source/CI secret-pattern grep | `TOTAL_HOSTED_PKGS_CHECKED=316`, **`OSV_API_VULNS=0`**; `0` secret matches across `lib/**`, `test/**`, `.github/**` — `PASS` |

---

## 5. Independent Multi-Agent Audits

- **Security & Privacy Audit (`security-privacy-eng`):** `PASS` (`0 High, 0 Medium, 0 Low open findings`) — verified both the B04 implementation/remediations (non-empty file-picker allowlist, `25 MiB` parity, magic-byte enforcement, `SafeUrlPolicy`, locked-down `connect-src`/`media-src` CSP, error redaction, `NotificationVisibility.private` payload masking) and the final post-remediation delta (`adaptive_app_shell.dart`, `focus_screen.dart`, `focus_routines_workflow_test.dart`).
- **Accessibility Audit (`flutter_a11y_agent`):** `PASS` — re-audited both post-remediation fixes (picker error/preview live regions, Focus `infoBanner`, narrow attachment `Wrap`, `AppStatusBadge` wrapping, consolidated `'Request OS Permission'` CTA, `Open Link: <title>`, contextual tooltips, `High Contrast` + `2.0x` desktop/mobile tests) and the final `_NavigationDrawerSheet` / `FocusScreen` delta edits (`Delta Re-Audit Report`: `PASS`).
- **Independent Code Reviewer (`independent-reviewer`):** `VERDICT: APPROVED` — verified pure-Dart architecture boundaries, B04 adapter/test coverage, and final delta edits (including MCP `analyze_files`: `No errors`).

---

## 6. Honest Disclosures & Next Steps

- **Local Windows C++ Plugin Compilation (`ADR-0013`):** Windows Developer Mode remains **OFF** locally, so `flutter build windows --release` with the new C++ plugins (`flutter_local_notifications`, `flutter_secure_storage`, `file_picker`, `url_launcher`, `audioplayers`) is intentionally delegated to `windows-latest` CI rather than built on this workstation. Local Windows DPAPI FFI, `sqlite3mc` encryption (`2/2` PoC + full VM tests), and pre-B04 Phase 28 `.exe` smoke checks remain verified.
- **Physical OS Toast / Keychain / Audio Hardware Delivery:** Tested thoroughly via fakes/unit/widget workflows locally and offline SW/WAV caching in Chrome `159`; live native OS toast popups, speaker audio output, and Linux/macOS/Android/iOS hardware tests remain queued for remote `windows-latest` CI and Batch **`B10`**.
- **Deferred Scope Tracked Cleanly:** PDF note export (`REQ-NOT-03` remainder) moves to **`B08`**; interactive Windows Narrator / NVDA walkthrough & Chrome DDC timeout investigation move to **`B05`**.
- **Recommended Next Step (Awaiting Owner Authorization):** Review the working-tree diff and authorize a local Git checkpoint for **Phase 29 (`ADR-0013` + `B04`)**, any remote push to `origin/main` (which triggers `windows-latest` C++ plugin CI), Dependabot PR triage (`#1`–`#9`), and transition to **Batch `B05`**.

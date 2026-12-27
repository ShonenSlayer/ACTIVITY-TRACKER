# Final Residual Requirements Closure Report

**Date:** 2026-12-27  
**Commit Progression (`main` / `origin/main`):** `3df77389109c2e8e33ea11e3b26fdd5ceb387c98` -> `4f8d64e585a896beb95e31338cf075867a811b6d` (closure pass) -> `cb800faed1953af5dcd3d15e307d3f2d7b31264a` (`fix(windows): make installer hashing PowerShell 5.1 compatible`)  
**Preserved Release Tag:** `v1.0.0+1` -> `be6cabfdbe642043f8c102de944298bff15c7545` (`0` GitHub Releases published)  
**Scope:** Residual closure commit, Windows CI PowerShell 5.1 fix, green CI + Security verification, and `workflow_dispatch` unsigned Windows installer build.

---

## 1. Verified Repository Baseline

- `HEAD` and `origin/main`: `3df77389109c2e8e33ea11e3b26fdd5ceb387c98` (`main` branch, clean pre-closure tree).
- `REQUIREMENTS_TRACEABILITY_MATRIX.csv`: `73` unique requirement IDs (`0` duplicates):
  - **`69` `VERIFIED_COMPLETE`** (including `REQ-NFR-07`, verified by Ubuntu CI Chrome DDC `8/8` in runs `52067819933` / `52069028027` / `52070152710`).
  - **`2` `PARTIALLY_IMPLEMENTED`**: `REQ-NTF-02`, `REQ-NFR-12`.
  - **`1` `IMPLEMENTED_BUT_NOT_VERIFIED`**: `REQ-NFR-08`.
  - **`1` `BLOCKED_BY_PLATFORM`**: `REQ-NFR-15`.
- Host inspection confirmed: Windows Developer Mode **OFF**, `signtool.exe` `10.0.26100.0` present (`0` code-signing certs in `CurrentUser\My`), `ISCC.exe` absent, `Narrator.exe` present (`C:\Windows\System32\Narrator.exe`), `NVDA` absent, Android SDK absent, and WSL unconfigured.

---

## 2. Work Completed by Residual Requirement

### Workstream A — `REQ-NTF-02` (Native OS Notifications) — Remains `PARTIALLY_IMPLEMENTED`
- **Code & Accessibility Hardening:**
  - Fixed post-restart cancellation in [flutter_local_notifications_adapter.dart](lib/infrastructure/notifications/flutter_local_notifications_adapter.dart): `cancelNative` now runs `await _ensureInitialized()` so dismissals/auto-cancels on fresh startup cancel previously registered OS notification slots instead of returning early.
  - Added explicit `WindowsNotificationDetails(duration: WindowsNotificationDuration.short)` and expanded privacy masking (`therapy`, `confidential`, `diary`, `journal`, `private`, `reflection`) plus `SensitiveDataRedactor` filtering and UUID-only `payload`.
  - Updated [calendar_reminder_service.dart](lib/application/services/calendar_reminder_service.dart) (`reconcileAndRecover`) so permission revocation (`permissionStatus != granted`) and disabled categories actively call `cancelNative`, and already-`missed` reminders are never re-scheduled on clock skew.
  - Updated [calendar_controller.dart](lib/features/calendar/calendar_controller.dart) (`SensitiveDataRedactor.redactError`, live `queryPermissionStatus()` downgrade detection in `reload()`, and immediate `reconcileAndRecover` on `updatePreferences`) and wired `notificationAdapterProvider` consistently across all `createCalendarReminderService`, `createBackupRecoveryService`, and `createAutomationEngineService` call sites in [app_state_providers.dart](lib/app/bootstrap/app_state_providers.dart), [ai_automation_controller.dart](lib/features/assistant/ai_automation_controller.dart), [data_management_controller.dart](lib/features/data_management/data_management_controller.dart), [focus_routine_controller.dart](lib/features/focus/focus_routine_controller.dart), and [learning_pro_controller.dart](lib/features/learning/learning_pro_controller.dart).
  - Hardened [reminders_center_screen.dart](lib/features/notifications/reminders_center_screen.dart): converted to `ConsumerStatefulWidget` with post-mutation focus restoration (`skipTraversal: true` on programmatic headings), `headingLevel: 2`, responsive merged `_MetricCard`, WCAG 2.5.3 `Label in Name` (`'Snooze 15m — <Title>'`, etc.), human-readable `_categoryLabel`, and `_fmtUtcTimestamp`.
- **Hosted CI vs Physical Desktop Findings:** GitHub `windows-latest` runs in non-interactive Session 0 without Action Center toast UI, and local Windows Developer Mode stays OFF (`ADR-0013`), so physical OS toast appearance remains unverified on desktop hardware.

### Workstream B — `REQ-NFR-08` (Human Accessibility Verification) — Remains `IMPLEMENTED_BUT_NOT_VERIFIED`
- Created [docs/testing/HUMAN_AT_WALKTHROUGH_EVIDENCE_TEMPLATE.md](docs/testing/HUMAN_AT_WALKTHROUGH_EVIDENCE_TEMPLATE.md) paired with [PHASE_30_B05_COMPLETION_REPORT.md](PHASE_30_B05_COMPLETION_REPORT.md) Section 6 covering all 12 `AppDestination` routes plus unlock/sub-routes, Narrator & NVDA pass logs, keyboard-only rules, focus restoration, headings/labels/live regions/form errors, charts/tables, and High Contrast `2.0x` text scaling. All cells honestly remain `NOT_EXECUTED`.

### Workstream C — `REQ-NFR-12` (Windows Installer & Authenticode Signing) — Remains `PARTIALLY_IMPLEMENTED`
- Hardened [scripts/windows_installer.iss](scripts/windows_installer.iss) with `VersionInfoVersion={#MyAppVersion}.0`, `CloseApplications=yes` (`activity_learning_tracker.exe`), `MinVersion=10.0`, `UninstallDisplayName`, and optional `#ifdef SignToolName` hook while leaving `{localappdata}\ActivityLearningTracker` untouched on upgrade/uninstall.
- Authored [scripts/sign_and_package_windows.ps1](scripts/sign_and_package_windows.ps1) enforcing fail-closed cert checks (`-CertSha1` / `ALT_CODESIGN_CERT_SHA1`), bottom-up `signtool.exe` RFC 3161 signing (`*.dll` -> `.exe` -> `*-setup.exe`), `signtool verify /pa /v`, zero self-signed cert generation, and explicit `SIGNING_STATUS=UNSIGNED` attestation with `-AllowUnsigned`.
- Added opt-in `workflow_dispatch` (`build_windows_installer`, default `false`) in [.github/workflows/ci.yml](.github/workflows/ci.yml) using free Chocolatey `innosetup` on `windows-latest` without adding recurring `push` runner cost, and synchronized [docs/releases/WINDOWS_DISTRIBUTION_GUIDE.md](docs/releases/WINDOWS_DISTRIBUTION_GUIDE.md).

### Workstream D — `REQ-NFR-15` (Cross-Platform Verification) — Remains `BLOCKED_BY_PLATFORM`
- Authored 7-stage x 8-target audit [docs/testing/CROSS_PLATFORM_VERIFICATION_ASSESSMENT.md](docs/testing/CROSS_PLATFORM_VERIFICATION_ASSESSMENT.md) separating dependency resolution, compilation, automated tests, emulators, physical devices, OS integration, and screen-reader verification, plus exact Android Gradle/Manifest findings (`coreLibraryDesugaring`, `POST_NOTIFICATIONS`) and Linux GTK dependencies without adding unverified recurring CI jobs.

---

## 3. Independent Specialist Reviews Summary

| Reviewer | Scope | Verdict | Resolution Applied |
|---|---|---|---|
| **Accessibility Engineer** (`flutter_a11y_agent`, `73c957d8`) | `reminders_center_screen.dart`, `HUMAN_AT_WALKTHROUGH_EVIDENCE_TEMPLATE.md`, `b04_platform_workflows_test.dart` | **`APPROVED`** *(after remediating 4 Medium + 3 Low)* | Added focus restoration + `skipTraversal: true`, `headingLevel: 2`, responsive merged `_MetricCard`, `_categoryLabel`, `_fmtUtcTimestamp`, template alignment, mobile `390x844` + `iOSTapTargetGuideline` checks |
| **Security & Windows/Platform Reviewer** (`research`, `fb30d0c2`) | Notification privacy/restart/reconciliation, `windows_installer.iss`, `sign_and_package_windows.ps1`, `ci.yml`, `WINDOWS_DISTRIBUTION_GUIDE.md`, `CROSS_PLATFORM_VERIFICATION_ASSESSMENT.md` | **`APPROVED`** *(0 Critical/High; 2 Medium + Low remediated)* | Switched `calendar_controller.dart` to `SensitiveDataRedactor.redactError`, excluded `missed` reminders from clock-skew re-schedule, injected `notificationAdapterProvider` into `_loadMetrics`, hardened PowerShell 5.1 `ISCC` quoting, `-AppVersion` validation, HTTPS TSA, and `-Recurse` DLL signing |
| **Independent QA & Release Reviewer** (`research`, `2cd06770`) | Full closure diff, test coverage, requirement counts & boundary compliance | **`APPROVED`** *(re-review after remediating 1 High, 1 Medium, 2 Low)* | Fixed Inno Setup `/S` `$q` SignTool quoting in `sign_and_package_windows.ps1`, added Windows-gated runtime PS test in `b09_b10_platform_ai_updater_test.dart`, wired `notificationAdapterProvider` into remaining service factories, and synced docs (`144/144` Windows / `143/143` non-Windows main tests + `17/17` PoC tests = `161/161` Windows total, `208` formatted files, `0` analyzer issues, `PS_PARSE_ERRORS=0`) |

---

## 4. Remaining Owner Prerequisites & Acceptance Gates

| Requirement | Current Status | Owner Action Required | Acceptance Criteria for `VERIFIED_COMPLETE` |
|---|---|---|---|
| `REQ-NTF-02` | `PARTIALLY_IMPLEMENTED` | Launch CI-built `activity_learning_tracker.exe` (or target mobile/desktop build) in an interactive desktop session, grant permission, schedule/snooze/dismiss a reminder | Observe live OS Action Center / notification center toast with privacy-masked text and confirmed cancellation on dismiss/restart |
| `REQ-NFR-08` | `IMPLEMENTED_BUT_NOT_VERIFIED` | Install NVDA (`https://www.nvaccess.org/download/`) and execute all 12 steps in `HUMAN_AT_WALKTHROUGH_EVIDENCE_TEMPLATE.md` using Windows Narrator & NVDA (`Win+Ctrl+Enter` / `Ctrl+Alt+N`) | Signed Pass 1 (Narrator) + Pass 2 (NVDA) logs recorded with zero open `CRITICAL` or `HIGH` accessibility defects |
| `REQ-NFR-12` | `PARTIALLY_IMPLEMENTED` | Procure CA Authenticode certificate (and optionally install Inno Setup `6.x` or run CI `workflow_dispatch` `build_windows_installer=true`), run `scripts/sign_and_package_windows.ps1` | `signtool verify /pa /v` passes on DLLs/`.exe`/`setup.exe`, plus tested clean install -> upgrade -> uninstall preserving `%LOCALAPPDATA%\ActivityLearningTracker` |
| `REQ-NFR-15` | `BLOCKED_BY_PLATFORM` | Provision physical hardware/SDKs (Android `ANDROID_HOME` + desugaring/`POST_NOTIFICATIONS` + SAF, Linux GTK, macOS/Xcode for macOS & iOS, Win ARM64, ChromeOS) | Pass all 7 verification stages on real OS/emulator hardware for each claimed platform |

---

## 5. Post-Final Verification Evidence & Git State

- **Formatting:** `dart format --output=none --set-exit-if-changed lib test` -> **`208` files (`0` changed)**, exit `0`.
- **Static Analysis:** `dart analyze --fatal-infos --fatal-warnings lib test` -> **`No issues found!`**, exit `0`.
- **Main Automated Suite (`flutter test --no-pub -r compact`):** **`144/144` passed on Windows (`143/143` on non-Windows hosts; `0` failures, `0` skipped)**, including live Windows-gated `scripts/sign_and_package_windows.ps1` fail-closed/unsigned attestation checks.
- **PoC Packages:** `poc/encryption_poc` -> `dart analyze` clean, **`2/2`** `dart test -r compact` passed; `poc/poc_harness` -> `flutter analyze` clean, **`15/15`** `flutter test --no-pub -r compact` passed (**`161/161`** Windows total).
- **Web Release Build & Chrome Runtime:** `flutter build web --release --no-pub` rebuilt cleanly after all Dart edits (`78.0s`, `Wasm dry run succeeded`); headless `Chrome/159.0.8154.113` CDP smoke check verified boot (`hasFlutterView: true`), active Service Worker (`alt-app-shell-v5`), `focus_chime.wav` cached (`24,300` bytes), hash navigation (`#/notifications`, `#/calendar`, `#/focus`), offline reload (`24,300` B WAV), and `0` console errors / `0` CSP violations / `0` external requests.
- **PowerShell AST Parse (`scripts/sign_and_package_windows.ps1`):** `PS_PARSE_ERRORS=0`.
- **Requirements Traceability (`REQUIREMENTS_TRACEABILITY_MATRIX.csv`):** **`73/73` unique IDs** -> `69 VERIFIED_COMPLETE`, `2 PARTIALLY_IMPLEMENTED` (`REQ-NTF-02`, `REQ-NFR-12`), `1 IMPLEMENTED_BUT_NOT_VERIFIED` (`REQ-NFR-08`), `1 BLOCKED_BY_PLATFORM` (`REQ-NFR-15`).
- **Git & Release Integrity:** Pushed closure commit `4f8d64e585a896beb95e31338cf075867a811b6d` and follow-up Windows CI fix `cb800faed1953af5dcd3d15e307d3f2d7b31264a` on `main`; annotated tag `v1.0.0+1` intact -> `be6cabfdbe642043f8c102de944298bff15c7545`; `0` GitHub Releases published.
- **Remote CI & Security Verification (`cb800faed1953af5dcd3d15e307d3f2d7b31264a`):**
  - `Security Checks` (`52095798300`): **PASSED** (OSV `17s`, Gitleaks `7s`, CodeQL).
  - `CI` (`52095798380`): **PASSED** (Ubuntu `161084957710`: full suite, Chrome DDC `8/8`, `encryption_poc`, `poc_harness`, `web-pwa-release-bundle` ID `17971270866` `15,899,153` B `sha256:989ff20bd7b4bdfb734afbdbdf607ad6e58b87432244ee5b65c798deecb22baa`; Windows `161084958104`: native/security/B06–B10 tests incl. `.NET SHA256` & `PSModulePath`-isolated test, release build, `windows-x64-portable-bundle` ID `17971291001` `16,894,057` B `sha256:7568e019182bae414a5dd99cdf933838ccb2c7f28ba0ddaf982a989bb6fa9128`). *(Resolved the earlier `Get-FileHash` failure observed in `4f8d64e` CI `52093974389` / `161079113807`.)*
- **Windows Installer Dispatch (`52096701607` on `cb800faed1953af5dcd3d15e307d3f2d7b31264a`):**
  - `Windows x64 Release Build & Native Tests` (`161087916262`): **PASSED** (Inno Setup `6.7.1`, `SIGNING_STATUS=UNSIGNED`, compiled `activity_learning_tracker-v1.0.0-windows-x64-setup.exe`, uploaded `windows-x64-installer-unsigned` artifact ID `17971281295`, `13,208,289` bytes, `sha256:a8f0c9e44b211ea448e256553d08483a6ab8c7aa2de90aac224d4f848763f5b7` alongside `windows-x64-portable-bundle` ID `17971176519`, `16,894,071` B).
  - `Ubuntu` job (`161087915898`) on dispatch `52096701607` passed main tests (`143/143`), Chrome DDC (`8/8`), & `encryption_poc`, hitting a transient `poc_harness` `poc01` WAL lock flake (passed cleanly on push `52095798380`).

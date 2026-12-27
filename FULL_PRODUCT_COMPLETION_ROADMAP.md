# Full Product Completion Roadmap (Part E)

**Date:** 2026-12-27 (Baseline 2026-12-23; Post-Phase-31 + Residual Closure Audit)  
**Objective:** Close every `PARTIALLY_IMPLEMENTED`, `NOT_IMPLEMENTED`, `IMPLEMENTED_BUT_NOT_VERIFIED`, and `BLOCKED_BY_PLATFORM` gap identified in `REQUIREMENTS_TRACEABILITY_MATRIX.csv` (`73` unique requirements — Phase 25 baseline: `51`/`13`/`6`/`2`/`1`; **Current Residual Closure Status:** `69` `VERIFIED_COMPLETE`, `2` `PARTIALLY_IMPLEMENTED` [`REQ-NTF-02`, `REQ-NFR-12`], `1` `IMPLEMENTED_BUT_NOT_VERIFIED` [`REQ-NFR-08`], `1` `BLOCKED_BY_PLATFORM` [`REQ-NFR-15`]; `0` `NOT_IMPLEMENTED`). Every remaining non-complete item has completed local engineering, fail-closed tooling, and documented owner prerequisites in [FINAL_RESIDUAL_REQUIREMENTS_CLOSURE_REPORT.md](FINAL_RESIDUAL_REQUIREMENTS_CLOSURE_REPORT.md).

---

## Execution Dependency Graph

```text
  [B01: Security, Theme Persistence, CI & Hygiene Foundations]
         |
         +---> [B02: Learning Center Pro (SRS Flashcards, Skills Matrix) & Achievements]
         |
         +---> [B03: Activity Timer Recovery Hardening & Session Continuity]
         |
         +---> [B04: Native Platform Adapters (Notifications, Keystore/DB Unlock, FilePicker, Audio Chime, URL Launcher)]
         |
         +---> [B05: Accessibility Completion (Human Narrator/NVDA + Chrome DDC Investigation)]
         |
         +---> [B06: Localization (l10n/ARB/RTL) & In-App Help/Feedback/Diagnostics]
         |
         +---> [B08: Analytics PDF/XLSX, Custom Saved Reports, Drag-and-Drop & Dashboard Sizing]
         |
         +---> [B09: Live External AI Verification, Web Host & Signed Windows Releases]
         |
         +---> [B07: Optional Account Identity & E2EE Incremental Sync Engine] (depends on B01, B04)
         |
         +---> [B10: Multi-OS Provisioning & Verification (Android, Linux, macOS, iOS, Win ARM64, ChromeOS)] (depends on B04, B06)
```

---

## Detailed Work Packages (`B01` – `B10`)

### Batch `B01` — Theme Persistence, Native DB Encryption Unlock, Repo Hygiene & Pending Security Fixes
- **Requirement IDs:** `REQ-SET-02`, `REQ-NFR-01`, `REQ-NFR-02`, `REQ-NFR-03`, `REQ-NFR-11`
- **Objective:** Persist theme/accessibility preferences across restarts, enable optional production SQLite `sqlite3mc` key lifecycle (`hexKey256` unlock/keystore instead of `null`), split oversized >1.5k-line files incrementally, delete dead `module_shell_screens.dart`, update `README.md`, commit Phases 20–25 docs, and resolve immediate GitHub security Dependabot items (`#5` + paired `codeql-action` `v4.39.7`).
- **Existing Implementation:** `ThemeSettingsNotifier` (in-memory only), `db_connection_native.dart` (`hexKey256` supported), `dashboard_preferences` table (`v10`), `ci.yml`/`security.yml`.
- **Missing Work:** Persist `ThemeSettingsState` in `dashboard_preferences` (or `user_preferences` column extension in schema `v13`); build native DB passphrase lock/unlock + PBKDF2 key-derivation dialog with optional OS-keystore auto-unlock fallback; remove `lib/features/placeholders/module_shell_screens.dart`; refresh `README.md`; close Dependabot `#1`/`#2` with paired `v4.39.7` commit & merge `#5`; install `gitleaks` & `osv-scanner` locally (`winget`).
- **Dependencies:** User authorization for Git commit/push & Dependabot actions.
- **Assigned Agents:** `database-integrity-eng` + `ux-ui-responsive-eng` + `security-privacy-eng` (reviewed by `orchestrator` + `qa-automation-lead`).
- **Files/Modules Affected:** `lib/app/bootstrap/app_state_providers.dart`, `lib/infrastructure/database/app_database.dart`, `lib/infrastructure/repositories/drift_preferences_repository.dart`, `lib/features/settings/settings_shell_screen.dart`, `lib/features/placeholders/` (delete), `README.md`, `.github/workflows/security.yml`, `.github/dependabot.yml`.
- **Implementation Strategy:** Add persisted appearance columns cleanly in a schema migration (`v12 -> v13`) inside `AppDatabase`; add optional DB encryption lock wizard in Data Management / startup bootstrap without breaking zero-friction default startup unless user enables DB lock (or auto-bind once OS keystore is enabled in `B04`).
- **Tests & Checks:** Unit migration (`v12->v13` + `v1->v13`), `ThemeSettingsNotifier` restart widget test, `sqlite3mc` production passphrase unlock/wrong-key rejection test, local `gitleaks`/`osv-scanner`, green GitHub `CI` + `Security Checks`.
- **Acceptance Criteria:** Restarting Windows/Web retains High-Contrast, Dark, Accent, Density, `2.0x` scale, and Reduce Motion cleanly; user-enabled native DB encryption boots encrypted with zero key logging; `GHSA-r4rr-x8p7-qv2x` & `GHSA-xxjw-29hm-5vc9` resolved cleanly.
- **Completion Evidence:** Passing test logs + Edge/Windows restart verification + green `Security Checks` run URL.

---

### Batch `B02` — Learning Center Pro (Flashcards, Spaced Repetition SRS, Skills Matrix) & Positive Achievements
- **Requirement IDs:** `REQ-LRN-05`, `REQ-LRN-06`, `REQ-ACH-01`
- **Objective:** Implement canonical offline Flashcard decks & transparent Spaced Repetition (`SM-2`/transparent interval calculator), structured Skill Competency progression levels backed by verifiable assessments/practice, and opt-out positive non-manipulative Achievements.
- **Existing Implementation:** `LearningItem` (`15` kinds incl. `skill`), `LearningAssessmentRecord` (`mastery_evidence_count`), manual `revision` `LearningSession`, `AnalyticsEngine.targetAchievementsCount`.
- **Missing Work:** Pure-Dart `FlashcardDeck`, `Flashcard`, `FlashcardReviewEvent`, `SpacedRepetitionEngine` (deterministic SM-2/Leitner next-due computation with transparent ease/interval math — zero black-box claims), `SkillCompetencyLevel`, `AchievementDefinition`, `AchievementUnlockEvent`, `achievementsEnabled` toggle; Drift tables (`flashcard_decks`, `flashcards`, `flashcard_reviews`, `skill_competency_links`, `achievement_records`) in schema `v13`/`v14`; backup integration (`BackupBundleCodec`); Learning Center Flashcards & Skills UI tabs; optional Dashboard/Settings Achievements gallery with zero-guilt user disable control.
- **Dependencies:** `B01` (schema coordination).
- **Assigned Agents:** `architect` -> `database-integrity-eng` -> `flutter-feature-eng` (Learning + Achievements) -> `a11y-specialist` + `qa-automation-lead`.
- **Files/Modules Affected:** `lib/domain/entities/learning.dart`, `achievement.dart` (new), `lib/domain/services/spaced_repetition_engine.dart` (new), `lib/infrastructure/database/app_database.dart`, `drift_learning_repository.dart`, `lib/features/learning/**`, `lib/features/dashboard/dashboard_screen.dart`, `lib/domain/services/backup_bundle_codec.dart`.
- **Tests & Checks:** Pure-Dart SRS scheduling/boundary tests (leap/TZ, lapsed card behavior), study-time != skill-mastery negative test, Achievements opt-out test, backup round-trip test including new tables, WCAG `meetsGuideline` at `2.0x` on Flashcard review & Achievements screens.
- **Acceptance Criteria:** Users create/import flashcards linked to lessons/skills, review due cards offline, inspect transparent next-interval formulas, track multi-criteria skill levels, and disable Achievements cleanly without losing history.
- **Completion Evidence:** Passing unit/DB/widget/WCAG tests + Chrome/Windows live flow evidence.

---

### Batch `B03` — Activity Session Crash-Recovery Parity & Concurrent Continuity
- **Requirement IDs:** `REQ-ACT-08`
- **Objective:** Give `ActivitySession` timers the exact same crash/interruption `Needs Recovery` / uncertain-gap protection as `FocusSession`.
- **Existing Implementation:** `activity_sessions` tracks active timers and prevents duplicate active sessions per activity; `focus_sessions` implements full `needsRecovery` & `uncertainGap` reconciliation.
- **Missing Work:** Pure-Dart `ActivitySession` interruption detection when an active session crosses stale heartbeat / restart window; explicit `Confirm End` / `Keep Active` / `Discard Gap` recovery dialog on startup (`StorageBootstrapNotifier` + `ActivitiesScreen`) without silently inflating durations.
- **Dependencies:** None (can run alongside `B02`).
- **Assigned Agents:** `database-integrity-eng` -> `flutter-feature-eng` (`activities/`) -> `qa-automation-lead`.
- **Files/Modules Affected:** `lib/domain/entities/activity.dart`, `lib/application/services/domain_services.dart`, `lib/features/activities/activities_screen.dart`, `activity_dialogs.dart`.
- **Tests & Checks:** Simulated crash-restart test verifying stale active `ActivitySession` surfaces recovery prompt cleanly without inventing unverified minutes.
- **Acceptance Criteria:** Reopening after abrupt close never loses open activity timer state and never auto-credits unverified offline elapsed hours silently.
- **Completion Evidence:** `activity_reconciliation_test.dart` recovery test pass.

---

### Batch `B04` — Native OS Platform Adapters (Notifications, Secure Keystore, File Picker, Audio Chime, URL Launcher) — **COMPLETED (`PHASE_29_B04_COMPLETION_REPORT.md`, `ADR-0013` CI-first)**
- **Requirement IDs:** `REQ-LRN-04`, `REQ-FOC-03`, `REQ-NTF-02`, `REQ-NOT-03`, `REQ-NFR-03`, `REQ-NFR-13`
- **Outcome:** Resolved under **`ADR-0013`** (Windows Developer Mode stays **OFF** locally; C++ plugin compilation runs on `windows-latest` CI):
  1. `PluginNotificationPlatformAdapter` (`flutter_local_notifications` v23.2.0) with masked payloads, `NotificationVisibility.private`, permission gating in `CalendarReminderService`, and `InAppFallbackNotificationAdapter` fallback.
  2. `PluginSecureKeyStorageAdapter` (`flutter_secure_storage` v11.2.0) + `DbKeyEnvelopeCodec.wrapDekWithVaultKey`/`unwrapDekWithVaultKey` paired behind Win32 DPAPI FFI with fail-closed fallback.
  3. `PlatformFilePickerAdapter` (`file_picker` v13.6.3) replacing `'application/pdf (placeholder bytes)'` with `'Choose File from Device...'`, `'Save Copy of ...'`, `'Pick Backup File...'`, `'Pick CSV File...'`, safe preview, `25 MiB` / `64 MiB` & magic-byte enforcement.
  4. `PluginFocusAudioCueAdapter` (`audioplayers` v6.8.1) + `assets/audio/focus_chime.wav` (`24,300` B, precached in `alt-app-shell-v5`), dedup & `Test Chime` preview.
  5. `SafeUrlPolicy` + `confirmAndLaunchExternalUrl` (`url_launcher` v6.3.3) across Learning, Goals, & Projects + live `PlatformCapabilityReport` in Settings.
- **Verification:** `184` formatted (`0` changed), `0` analyzer issues, **`126/126` VM tests**, `encryption_poc` (`2/2`), `poc_harness` (`15/15`), `flutter build web --release` (`82.1s`), Chrome `159` CDP (`alt-app-shell-v5`, `24,300` B offline WAV, `0` errors), `security-privacy-eng` (`PASS`), `flutter_a11y_agent` (`PASS`), `independent-reviewer` (`APPROVED`). Remaining scope splits cleanly: `B08` carries PDF note export; `B10` carries live non-Windows OS hardware runtime validation.

---

### Batch `B05` — Complete Accessibility Verification & Chrome DDC Resolution — **PARTIAL (`PHASE_30_B05_COMPLETION_REPORT.md`, Engineering & Web/AT Preparation Complete; Human Audio Walkthrough & Upstream Windows DDC Pending)**
- **Requirement IDs:** `REQ-NFR-07`, `REQ-NFR-08`
- **Outcome:**
  1. Closed `2 CRITICAL`, `7 HIGH`, `5 MEDIUM`, & `3 LOW` screen-reader/keyboard findings across 18 `lib/` files plus `4` post-review findings and `3.0x` sidebar overflow; added `test/widget/b05_accessibility_audit_test.dart` & `test/widget/web_accessibility_smoke_test.dart`.
  2. Isolated Windows Chrome DDC/Wasm test timeout (`>60-100s`) to an upstream Flutter `3.50.3` path separator bug (`flutter_web_platform.dart:510` checking `'canvaskit/'` against Windows backslashes -> HTTP `404`), preserved global Flutter SDK untouched, added Ubuntu Linux CI `--platform chrome` smoke execution in `.github/workflows/ci.yml`, and updated `REQ-NFR-07` honestly to `PARTIALLY_IMPLEMENTED`.
  3. Confirmed `Narrator.exe` present and `NVDA` absent locally; preserved `REQ-NFR-08` as `IMPLEMENTED_BUT_NOT_VERIFIED` with a complete 12-destination human Narrator + NVDA audio walkthrough checklist and NVDA installation guide in `PHASE_30_B05_COMPLETION_REPORT.md`.
- **Verification:** `186` formatted (`0` changed), `0` analyzer issues, **`130/130` VM tests**, `encryption_poc` (`2/2`), `poc_harness` (`15/15`), `flutter build web --release` (`83.7s`), live Chrome `159` & Edge `156.0.4314.58` CDP (`alt-app-shell-v5`, `24,300` B offline WAV, `0` console/CSP/external errors) + deep Chromium `AXTree` (`83`->`190` nodes, `12` headings, `26` buttons), and `3/3` independent `APPROVED` reviews (`flutter_a11y_agent`, `security-privacy-eng`, `independent-reviewer`).
- **Remaining Gap:** Interactive human **Windows Narrator & NVDA** audio pass (`REQ-NFR-08`) plus `ubuntu-latest` CI Chrome DDC run on push (`REQ-NFR-07`).

---

### Batch `B06` — Internationalization (i18n / l10n / RTL Readiness) & In-App Help / Feedback / Diagnostics
- **Requirement IDs:** `REQ-NFR-09`, `REQ-SUP-01`
- **Objective:** Remove hardcoded English UI strings via standard Flutter `gen-l10n` (`intl` + `flutter_localizations` + `app_en.arb`), add automated RTL layout verification, and add an in-app **Help, Feedback & Redacted Diagnostics** module inside Settings.
- **Existing Implementation:** Hardcoded English strings across `115` `lib/` files; `SensitiveDataRedactor`; `DataManagementScreen` DB health card; offline Markdown user guide in `docs/user/`.
- **Missing Work:** Enable `generate: true`, `l10n.yaml`, `lib/l10n/app_en.arb` (+ locale switcher setting in `SettingsShellScreen` & locale-aware date/number formatting via `intl` respecting region preferences alongside existing week-start config); create `SupportDiagnosticsScreen` (`/settings/support`) rendering embedded offline quick-start/FAQ, license notices, safe redacted diagnostics bundle generator (passing through `SensitiveDataRedactor`, zero private notes/keys/paths), and GitHub issue link preview.
- **Dependencies:** `B01` (`ThemeSettings`/preferences persistence).
- **Assigned Agents:** `ux-ui-responsive-eng` + `flutter-feature-eng` + `security-privacy-eng` + `a11y-specialist`.
- **Files/Modules Affected:** `pubspec.yaml`, `l10n.yaml`, `lib/l10n/**`, `lib/main.dart`, `lib/features/**`, `lib/features/settings/support_screen.dart` (new), `lib/app/routing/app_router.dart`.
- **Tests & Checks:** RTL (`TextDirection.rtl`) pseudo-locale overflow & layout tests across all 12+ destinations (`AppLocalizations`), `SensitiveDataRedactor` verification on generated support diagnostic bundle.
- **Acceptance Criteria:** Zero hardcoded user-facing strings in primary screens/dialogs, RTL renders without overflow/clipping, and exported support diagnostics never leak PII/keys/notes.
- **Completion Evidence:** Automated RTL widget suite + `flutter gen-l10n` clean build.

---

### Batch `B07` — Optional Account Identity & End-to-End Encrypted Incremental Sync Engine
- **Requirement IDs:** `REQ-ACC-01`
- **Objective:** Implement truly optional account/device identity and bidirectional incremental multi-device sync cleanly separated from `.altbak` full backups, preserving 100% offline local-first behavior when unlinked.
- **Existing Implementation:** `change_journal_entries` table (`v3`), optimistic `version` columns across entities, `cryptography` (`AES-256-GCM`), `Standalone Local Mode` placeholder in Settings.
- **Missing Work:** Clarify sync transport architecture (e.g., local LAN / self-hosted REST/WebDAV / user-supplied open-source sync server — zero mandatory proprietary cloud!); design pure-Dart `SyncProtocolCodec` (encrypted delta packets derived from `change_journal_entries`, monotonic vector/HLC timestamps, deterministic field/record conflict resolution preserving both versions or offering merge UI); optional local/sync identity profile (`device_sync_state` tables); Settings Sync & Conflict Resolution screen; zero-data-loss network partition & replay tests.
- **Dependencies:** Owner architectural approval (`NEEDS_SPECIFICATION_CLARIFICATION` on chosen free self-hosted/open sync protocol vs local LAN P2P) + `B01` + `B04`.
- **Assigned Agents:** `architect` -> `offline-sync-eng` -> `security-privacy-eng` -> `database-integrity-eng` -> `qa-automation-lead`.
- **Tests & Checks:** Two-database concurrent offline edits -> merge/conflict resolution -> convergent identical state tests; replay/tampered ciphertext rejection tests; unlinked mode network-zero tests.
- **Acceptance Criteria:** Two simulated offline clients diverge and sync through encrypted deltas with zero silent overwrites, zero corruption, and zero interference with `.altbak` backup/restore.
- **Completion Evidence:** Deterministic multi-client sync & chaos test suite + updated `SECURITY_AND_PRIVACY.md`.

---

### Batch `B08` — Analytics PDF/XLSX Exports, Saved Custom Reports, Drag-and-Drop & Dashboard Sizing
- **Requirement IDs:** `REQ-DASH-03`, `REQ-PRJ-03`, `REQ-CAL-03`, `REQ-SRC-02`, `REQ-ANL-03`, `REQ-ANL-04`, `REQ-NOT-03` (PDF export)
- **Objective:** Deliver formatted PDF & XLSX Analytics exports, PDF Note export, user-saved custom Analytics report presets, explicit user Search Cancel action, multi-size Dashboard grid widgets, and pointer drag-and-drop alongside accessible keyboard/button alternatives across Kanban & Calendar.
- **Existing Implementation:** CSV/JSON Analytics (`analytics_report_codec.dart`), TXT/MD/JSON/HTML Notes (`note_rich_content_codec.dart`), accessible Kanban/Calendar transition buttons, wide-span boolean Dashboard toggle, epoch-based Search debouncing.
- **Missing Work:** Evaluate permissive open-source Dart PDF (`pdf` pkg, Apache-2.0) and Excel (`excel` / minimal OOXML generator with OWASP formula neutralization!), implement PDF/XLSX export codecs keeping private note exclusion rules intact for Analytics + opt-in PDF Note export; persist named `saved_analytics_reports`; add explicit Search `Cancel` button during heavy queries; add responsive Dashboard column/row sizing presets; add `Draggable`/`DragTarget` Kanban column drops & Calendar slot drag rescheduling while preserving keyboard actions as first-class.
- **Dependencies:** `B01`, license audit via `THIRD_PARTY_NOTICES.md`.
- **Assigned Agents:** `ux-ui-responsive-eng` + `flutter-feature-eng` + `security-privacy-eng` + `a11y-specialist`.
- **Tests & Checks:** PDF/XLSX binary structural validation + OWASP formula cell neutralization in XLSX (`'=CMD`); Kanban/Calendar keyboard parity + drag target widget tests; dashboard resize responsive breakpoint tests.
- **Acceptance Criteria:** PDF & XLSX exports open cleanly in external viewers without formula execution risks; drag-and-drop never removes keyboard alternatives.
- **Completion Evidence:** Unit/widget tests + generated sample PDF/XLSX validation output.

---

### Batch `B09` — Live External AI Verification, Signed Windows Release & Live Web Hosting Validation
- **Requirement IDs:** `REQ-AI-01` (live HTTP), `REQ-NFR-12`, `REQ-NFR-14`
- **Objective:** Validate external OpenAI-compatible AI transport against a live local/HTTPS endpoint (and optional same-origin Web proxy), provision Windows Authenticode signing + Inno Setup installer (`WINDOWS_DISTRIBUTION_GUIDE.md`), execute live HTTPS Web deployment validation (`WEB_DEPLOYMENT_SECURITY.md`), and establish signed update-check manifest verification.
- **Existing Implementation:** `_FakeHttpTransport` unit tests, `scripts/package_release.ps1`, `signtool.exe` on host (`0` certs), `WEB_DEPLOYMENT_SECURITY.md`, `WINDOWS_DISTRIBUTION_GUIDE.md`.
- **Missing Work:** Live local OpenAI-compatible mock/local-LLM (`127.0.0.1` loopback Ollama/llama.cpp test) + HTTPS integration verification; obtain CA Authenticode certificate & sign binaries bottom-up + package Inno Setup `.exe` installer preserving `%LOCALAPPDATA%`; deploy static Web PWA to staging HTTPS origin (Cloudflare Pages/Caddy) verifying real HTTP response headers; build optional read-only signed version manifest checker (`off` by default, zero telemetry).
- **Dependencies:** Owner procurement of Authenticode cert + hosting choice + `B01`–`B08` code completion.
- **Assigned Agents:** `platform-eng` + `security-privacy-eng` + `qa-automation-lead`.
- **Tests & Checks:** `signtool verify /pa /v` on installer & binaries, clean install/upgrade/uninstall preserving user DB, live HTTPS `curl -I` header verification + Chrome/Edge live PWA audit.
- **Acceptance Criteria:** Zero SmartScreen unsigned error, verified HTTPS security headers in production browser, live local/HTTPS AI draft generation verified end-to-end.
- **Completion Evidence:** Signed binary checksums + HTTP response header capture + installer upgrade test logs.

---

### Batch `B10` — Cross-Platform SDK Provisioning & Verification (Android, Linux, macOS, iOS, Windows ARM64, ChromeOS)
- **Requirement IDs:** `REQ-NFR-15`
- **Objective:** Build, test, and verify every remaining requested target platform natively (zero compilation-only claims).
- **Existing Implementation:** Generated `android/`, `ios/`, `linux/`, `macos/` scaffold folders, `Wasm`/`sqlite3mc` cross-platform codebase.
- **Missing Work:**
  1. **Android (Phones & Tablets):** Install Android CLI plugin (`antigravity-plugins-official/plugin/android-cli-plugin`), Android SDK/JDK/emulator, fix `B04` sandbox path/SAF/Keystore/WorkManager notification implementations, verify responsive tablet/phone layouts + TalkBack + release `.apk`/`.aab`.
  2. **Linux (`x64` & `ARM64`):** Extend `.github/workflows/ci.yml` + WSL/Linux VM with GTK3/Clang/Ninja + `libsecret` + `libnotify`, run `flutter build linux`, verify `sqlite3mc` C-asset build, file dialogs, and Orca/AT-SPI2.
  3. **macOS (`Intel` & `Apple Silicon`) & iOS (`iPhone` & `iPad`):** Provision macOS CI/host with Xcode + CocoaPods, verify Keychain, `UNUserNotificationCenter`, security-scoped bookmarks, VoiceOver, universal `.app`/`.dmg` notarization, and iOS simulator/device verification.
  4. **Windows ARM64 & ChromeOS:** Provision ARM64 cross-build/runner verification and ChromeOS PWA/ARC++ container validation.
- **Dependencies:** `B04` platform adapters + external OS hardware/CI runners/SDKs.
- **Assigned Agents:** `platform-eng` + `a11y-specialist` + `qa-automation-lead` + `docs-eng`.
- **Tests & Checks:** Per-platform CI builds, native storage/encryption restart test, native notification delivery test, screen-reader spot check on each OS, `PLATFORM_SUPPORT_AND_VERIFICATION_MATRIX.md` update.
- **Acceptance Criteria:** Every supported target passes real compile + DB/encryption + offline + accessibility runtime checks on actual OS/emulator hardware.
- **Completion Evidence:** Passing per-OS CI/device test logs attached to `TEST_MATRIX.md`.

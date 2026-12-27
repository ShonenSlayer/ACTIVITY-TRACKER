# Phase 31 — Batches B06–B10 Local Completable Engineering & CI Remediation Report

**Date:** 2026-12-26  
**Baseline Commit:** `caaa87907ba347dc58c8fb510bfadf52f842977a` (Phase 30 / B05; tag `v1.0.0+1` untouched on `be6cabfdbe642043f8c102de944298bff15c7545`)  
**Schema Version:** **`v17`** (`72` relational Drift tables + `notes_fts`)

---

## 1. Executive Summary

All local engineering work across CI remediation, **Batch `B06`**, **Batch `B07`**, **Batch `B08`**, and completable local items from **Batches `B09`–`B10`** has been implemented, independently audited (`Accessibility`, `Security & Privacy`, and `Code Quality`), remediated, and re-verified after the final edit:

- **`208/208`** Dart files formatted cleanly (`dart format --output=none --set-exit-if-changed lib test`).
- **`No issues found!`** (`dart analyze --fatal-infos --fatal-warnings lib test`).
- **`142/142`** main suite tests passed (`0` failures, `0` skipped) + **`2/2`** `poc/encryption_poc` + **`15/15`** `poc/poc_harness` (**`159/159`** total).
- **`flutter build web --release --no-pub`** built cleanly (`79.8s`, `Wasm dry run succeeded`).
- **Live Headless Chrome `159` & Edge `156.0.4314.58` CDP:** `offline_sw.js` `alt-app-shell-v5` active, `wavCached: true`, `offlineWavBytes: 24300` on offline reload, `0` console errors, `0` CSP violations, and `0` external requests in both browsers.

Remaining uncompleted items are strictly **external, hardware-blocked, or human-interactive** (human Windows `Narrator`/`NVDA` audio walkthrough, Windows Authenticode signing certs/`iscc.exe`, and physical Linux/macOS/Android/iOS/Windows ARM64/ChromeOS hardware runners).

---

## 2. Implemented Scope by Workstream

1. **CI & Security Remediation (from `caaa879` Run):**
   - Scoped the legacy notification deduplication fixture key in `.gitleaks.toml` to `^test/` `[[allowlists]]` and renamed the test fixture key to `'rem_daily_check_1'` in `test/unit/b04_platform_adapters_test.dart`.
   - Fixed headless timing and non-Windows passphrase-first startup handling in `test/widget/b01_persistence_and_lock_ui_test.dart`.
2. **Batch `B06` (`REQ-NFR-09`, `REQ-SUP-01`, Schema `v16`):**
   - Enabled `flutter_localizations`, `intl` (`^0.20.3`), `l10n.yaml`, and 54-key `lib/l10n/app_{en,es,ar}.arb` catalogs (including Arabic RTL layout and `DateFormat`/`NumberFormat` formatting).
   - Added `appearance_preferences.locale_code` (`v16`), `AppLocalePreference`, persistence in `DriftPreferencesRepository`, localized banners/shell navigation, and `SupportDiagnosticsScreen` (`/settings/support`) backed by `SupportDiagnosticsBuilder` & expanded `SensitiveDataRedactor` (`Bearer`, `apiKey=`, user paths, 64-hex keys).
   - Verified via `test/unit/b06_l10n_diagnostics_test.dart` & `test/widget/b06_i18n_rtl_support_workflow_test.dart`.
3. **Batch `B07` (`REQ-ACC-01`, Schema `v17`, `ADR-0012`):**
   - Authored `docs/adr/ADR-0012-optional-account-and-e2ee-sync.md` and bumped `AppDatabase.schemaVersion => 17` (`device_sync_profiles`, `sync_peer_cursors`, `sync_conflict_records`, `saved_analytics_reports`, `dashboard_preferences.widget_sizes_json`).
   - Built pure-Dart `SyncProtocolCodec` (`alt-sync-e2ee/v1`: PBKDF2-HMAC-SHA256 210k iterations + AES-256-GCM + SHA-256 envelope digest + strict anti-replay) and transactional `E2eeSyncService` (offline convergence, conflict preservation with `keepLocal`/`keepRemote`/`keepBoth`, `notes_fts` rebuild, PBKDF2 passphrase verifier, `.altbak` isolation in `BackupBundleCodec`), plus `/settings/sync` UI (`SyncEngineScreen`).
   - Verified via `test/unit/b07_e2ee_sync_test.dart` & `test/widget/b07_sync_workflow_test.dart`.
4. **Batch `B08` (`REQ-DASH-03`, `REQ-PRJ-03`, `REQ-CAL-03`, `REQ-SRC-02`, `REQ-ANL-03`, `REQ-ANL-04`, `REQ-NOT-03`):**
   - Built pure-Dart `DocumentExportCodec` (`%PDF-1.4` multi-page generator + OOXML stored-ZIP `.xlsx` writer with CRC-32 checksums, XML control stripping, and whitespace-trimmed OWASP formula neutralization) wired into Analytics (`toPdfBytes`, `toXlsxBytes`) and Notes (`NoteExportFormat.pdf`, `toPdfBytes`).
   - Implemented persisted `SavedAnalyticsReports` CRUD presets in `AnalyticsController`/`AnalyticsScreen` (preserving `focusOnly` across controls).
   - Added `DashboardWidgetSize` (`compact`/`standard`/`wide`) persisted in `widget_sizes_json`, explicit `GlobalSearchController.cancelSearch` + `Cancel Search` with generation guard, Kanban `Draggable`/`DragTarget` (respecting `isEffectivelyBlocked`) + keyboard parity, and Calendar month DnD (`rescheduleStandaloneEventToDate`) alongside accessible dialog workflows.
   - Verified via `test/unit/b08_exports_reports_test.dart` & `test/widget/b08_dnd_sizing_search_workflow_test.dart`.
5. **Batches `B09`–`B10` Local Engineering (`REQ-AI-01`, `REQ-NFR-12`, `REQ-NFR-15`):**
   - Added `test/unit/b09_b10_platform_ai_updater_test.dart` exercising live loopback `HttpServer` TCP HTTP against `OpenAiCompatibleAiProvider` + `NativeAiHttpTransport`.
   - Implemented pure-Dart Ed25519 signed `UpdateManifestCodec` (`alt-update-manifest/v1`), default-OFF `UpdateManifestChecker` (`followRedirects=false`, 64 KiB cap), and verifier card on `SupportDiagnosticsScreen`.
   - Added `AppStoragePathProvider` sandbox adapter and Inno Setup `scripts/windows_installer.iss`, and expanded `.github/workflows/ci.yml` (`windows-release`) for B06–B10 coverage.

---

## 3. Independent Review Remediations Applied

- **Accessibility Audit:** Replaced custom dialog Checkbox row with accessible `Semantics`-wrapped `CheckboxListTile` (`Show ... widget`, toggled/checked), removed duplicate live-region `label` attributes across Diagnostics/Sync/Analytics/Notes dialogs, switched collapse & calendar arrows to RTL-mirroring `Icons.navigate_before` / `Icons.navigate_next` + `AlignmentDirectional`, wrapped `SegmentedButton` rows in horizontal `SingleChildScrollView`, localized global status banners, added `excludeSemantics` on Kanban action `Text` labels, added contrast foreground in `_HighlightedText`, and added dialog-open `meetsGuideline` WCAG assertions.
- **Security & Privacy Audit:** Replaced unsalted SHA-256 sync verifier with PBKDF2-HMAC-SHA256 210k (`deviceId` salt), guarded malformed envelope JSON, enforced non-silent conflict preservation on dirty local rows, disabled HTTP downgrade redirects (`followRedirects=false`) and enforced 64 KiB transport bound on update manifest checks, tightened XLSX formula `trimLeft()` & XML control stripping, expanded `SensitiveDataRedactor`, and scoped `.gitleaks.toml` allowlist to `^test/`.
- **Code Review:** Added async generation race guard in `GlobalSearchController.submitQuery`, forwarded `focusOnly` across every filter control in `AnalyticsScreen`, and aligned Kanban `DragTarget` acceptance with `isEffectivelyBlocked`.

---

## 4. Honest Remaining External / Human Gates

| Gate | Requirement | Why Not Executed Locally | How to Complete |
|---|---|---|---|
| Human Audio AT Walkthrough | `REQ-NFR-08` (`IMPLEMENTED_BUT_NOT_VERIFIED`) | Automated WCAG & AXTree pass, while live listening with Windows `Narrator.exe` + `NVDA` (`NVDA` absent on host) requires human judgment | Run the 12-destination checklist in `PHASE_30_B05_COMPLETION_REPORT.md` |
| Windows Code Signing & Installer Binary | `REQ-NFR-12` (`PARTIALLY_IMPLEMENTED`) | `0` Authenticode certs & no `iscc.exe` locally (`scripts/windows_installer.iss` ready) | Sign and compile with Inno Setup in release pipeline |
| Cross-OS Hardware Runtimes | `REQ-NFR-15` (`BLOCKED_BY_PLATFORM`) | Host lacks Android SDK, macOS/Xcode, Linux GTK, Windows ARM64, ChromeOS hardware runners | Add per-OS CI/device runners when provisioned |

---

## 5. Remote CI, Ubuntu Chrome DDC & Dependabot Triage Addendum (`2026-12-27`)

- **Pushed Commits (`5c8ed4c`, `a9d6655`, `ac60dac`):** Fixed the non-DPAPI Linux `FakeAsync` / `db1.close()` teardown deadlock in `test/widget/b01_persistence_and_lock_ui_test.dart` (`ac60dac`).
- **Remote GitHub Actions Verification on `ac60dac`:**
  - `CI` (`52067819933`): `Format, Analyze, Tests & Web Release (Ubuntu)` **PASSED** in `5m55s` (`142/142` main suite, **`8/8` Chrome DDC smoke tests** resolving `REQ-NFR-07` to `VERIFIED_COMPLETE`, `encryption_poc` `2/2`, `poc_harness` `15/15`, Web release package + upload); `Windows x64 Release Build & Native Tests` **PASSED** in `5m9s`.
  - `Security Checks` (`52067819859`): `Gitleaks Secret Scan` (`9s`), `OSV Dependency Vulnerability Scan` (`16s`), and `CodeQL Analysis (GitHub Actions Workflows)` (`35s`) **ALL PASSED**.
- **Dependabot PR Triage:** Applied `#5` (`actions/checkout` `v7.0.1`), `#4` (`actions/upload-artifact` `v7.0.2`), `#3` (`gitleaks/gitleaks-action` `v3.0.0`), `#10` (`google/osv-scanner-action` `v2.8.1`), `#6` (`material_ui` `1.14.0`), `#8` (`go_router` `18.2.1`), and `#9` (`build_runner` `2.17.2`); kept `#7` (`cupertino_icons` `2.0.0`) intentionally deferred. Post-upgrade local suite (`208` formatted files, `0` analyzer issues, **`142/142` tests**) passed cleanly.

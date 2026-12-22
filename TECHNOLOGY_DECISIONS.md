# Technology Decisions & Environment Audit

**Last Updated:** 2026-12-13

## 1. Host Environment Audit (Verified 2026-12-13)

| Component | Observed Status | Evidence / Notes |
|---|---|---|
| Operating System | Windows 11 Home Single Language (`10.0.26300`, 64-bit) | Verified via `Win32_OperatingSystem` |
| Workspace Directory | `C:\Users\nkrna\.gemini\antigravity\scratch` (empty) | New project created at `activity-learning-tracker/` |
| Antigravity IDE | `1.107.0` (`x64`) | `antigravity-ide.cmd --version` |
| Browsers | Google Chrome `158.0.8127.108` & Microsoft Edge `156.0.4314.58` installed | Verified via `flutter doctor -v` |
| Package Manager | `winget` `v1.30.320` installed | Verified present |
| Flutter SDK | **Installed (`3.50.3` stable)** | Extracted to `C:\development\flutter` from official archive; SHA-256 verified (`83e0f5179acbef95a2f01db609753820296834fb7b4e15907a425726fb9963b3`); CLI analytics disabled |
| Dart SDK | **Installed (`3.14.3`)** | Bundled with Flutter `3.50.3`; CLI analytics disabled |
| Git | **Installed (`2.56.1.windows.2`)** | Installed via `winget` (`Git.Git`) at `C:\Program Files\Git\cmd` |
| GitHub CLI (`gh`) | **DEFERRED** | Deferred by user until needed (`GitHub.cli` `2.106.1` available via `winget`) |
| Visual Studio C++ Toolchain | **Installed (VS 2022 Build Tools `17.14.46`)** | `Microsoft.VisualStudio.2022.BuildTools` with `Microsoft.VisualStudio.Workload.VCTools` & Windows 10/11 SDK `10.0.26100.0`; verified via `flutter doctor -v` |
| Android SDK | **MISSING** | `C:\Android\Sdk\cmdline-tools\latest\bin` in `PATH`, directory does not exist |
| Apple / Linux Toolchains | **UNAVAILABLE LOCALLY** | Requires macOS/Linux CI runners |
| Security CLIs (`gitleaks`, `osv-scanner`) | **DEFERRED** | Deferred by user until needed (`Gitleaks.Gitleaks` `8.30.1` and `Google.OSVScanner` `2.7.1` available via `winget`; configured in CI) |

## 2. Verified Technology Stack (Post-Phase 01 PoC)

| Area | Selected Technology | Status | PoC Evidence / Notes |
|---|---|---|---|
| UI Framework | Flutter `3.50.3` (`stable`) | **Approved** (ADR-0004) | Windows x64 + Web (`Wasm dry run succeeded`) verified; Android/Linux/macOS/iOS pending runners |
| Language | Dart `3.14.3` | **Approved** (ADR-0004) | Pure-Dart `domain` tests verified; strict `analysis_options.yaml` passes |
| State Management / DI | `flutter_riverpod` (`3.5.0`, MIT) | **Verified** (Phase 03, ADR-0008) | Integrated cleanly across app bootstrap, themes, dashboard layout, and storage state; plugin-free |
| Routing | `go_router` (`18.2.0`, BSD-3-Clause) | **Verified** (Phase 03, ADR-0008) | 12-destination `StatefulShellRoute.indexedStack`, deep links, fallback redirect verified in tests & Chrome |
| UI Components | `material_ui` (`1.13.0`, Flutter SDK/MIT-style) | **Verified** (Phase 03) | Design tokens, Light/Dark/High-Contrast themes, adaptive nav, WCAG guideline suite passed |
| Relational Persistence | `drift` (`2.36.0`, MIT) + `sqlite3` (`3.9.3`, MIT) + `drift_flutter` (`0.3.1`, MIT) | **Verified** (`POC-01`, `POC-02`) | Native WAL/FKs/FTS5/migrations passed; Chrome `opfsLocks` reload + multi-tab passed |
| Native Encryption | `package:sqlite3` (`3.9.3`) hook `source: sqlite3mc` (`chacha20`, SQLite `3.54.1`) + `cryptography` (`2.9.0`, Apache-2.0) | **Verified** (`POC-03`) | Replaces EOL `sqlite3_flutter_libs`/`sqlcipher_flutter_libs`; wrong-key & `rekey` + AES-GCM backup passed |
| Secure Key Storage | `flutter_secure_storage` (`11.2.0`, BSD-3-Clause) | **PARTIAL** (`POC-03`) | Source-audited (`wincred.h`/`bcrypt.h`); Windows plugin build blocked locally until Developer Mode enabled; Web relies on browser sandbox |
| Offline Web / PWA | Explicit `offline_sw.js` (`alt-app-shell-v2`) + local `canvasKitBaseUrl: 'canvaskit/'` | **Verified** (`POC-06`, Phase 03) | Replaced Flutter's unregister-only `flutter_service_worker.js`; Chrome offline reload & deep-link reload passed with `0` console errors |
| Identifiers & Time | `uuid` (`4.7.0`, MIT) + `timezone` (`0.11.2`, BSD-2-Clause) + RFC 5545 pure-Dart engine | **Verified** (`POC-04`) | DST gaps/folds & series splits passed; `UTC` mapped explicitly to `tz.UTC` |
| Notifications | `flutter_local_notifications` (`23.0.4`, BSD-3-Clause) + pure-Dart policy engine | **PARTIAL** (`POC-07`) | Policy engine passed; Windows toast runtime blocked by Developer Mode symlinks (no repeat API; `cancel` requires MSIX) |
| CI & Security | GitHub Actions, `dart format`, `flutter analyze`, `flutter test`, Gitleaks, OSV-Scanner, Dependabot, Actions CodeQL | Configured (CI untested on GitHub) | Local CLIs (`gh`, `gitleaks`, `osv-scanner`) deferred |

## 3. Antigravity Plugin & Tool Evaluation (Per Part XV 15.2)

| Candidate | Publisher | Status | Purpose & Decision |
|---|---|---|---|
| `antigravity-plugins-official/plugin/flutter` (Dart and Flutter) | Official (`Flutter Team`) | **Installed (`v1.0.7`, BSD-3-Clause)** | Provides Dart/Flutter skills, `flutter_a11y_agent`, and `flutter_dart-mcp-server`. Official, free, verified in `C:\Users\nkrna\.gemini\config\plugins\flutter\plugin.json`. |
| `antigravity-plugins-official/plugin/chrome-devtools-plugin` (Chrome DevTools) | Official (`Chrome DevTools Team`) | **Installed (`v1.14.0`, Apache-2.0)** | Browser debugging, DOM/performance profiling, responsive & web storage inspection. Official, free, verified in `C:\Users\nkrna\.gemini\config\plugins\chrome-devtools-plugin\plugin.json`. |
| External PM plugins (e.g., Jira/Any.do) | Partners | Rejected | Built-in `TASK_TRACKER.md` + Antigravity task/subagent system suffices without external service dependencies. |
| SonarQube / Orca Security | Partners | Deferred / Not selected | Requires external SaaS/server setup; local `dart analyze`, `osv-scanner`, `gitleaks`, and GitHub Actions CodeQL (for workflows) satisfy local-first open-source baseline. |

## 4. Dependency & License Policy

- Prefer OSI-approved open-source licenses (MIT, BSD-3-Clause, Apache-2.0).
- Flag copyleft (`GPL`/`AGPL`) or restrictive licenses before adoption.
- Zero analytics, advertising, or tracking SDKs permitted.
- Maintain a machine-verified dependency & license inventory before release.

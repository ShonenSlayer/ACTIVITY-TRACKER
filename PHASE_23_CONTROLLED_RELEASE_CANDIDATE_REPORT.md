# Phase 23 — Controlled Release Preparation & Final Release Candidate Report

**Date:** 2026-12-23 (`16:08+05:30`)  
**Workspace:** `C:\Users\nkrna\.gemini\antigravity\scratch\activity-learning-tracker`  
**Repository:** `https://github.com/ShonenSlayer/ACTIVITY-TRACKER.git`  
**Prepared Release Candidate:** **`v1.0.0+2`** *(packaging unchanged `1.0.0+1` application/dependency binaries verified in Phase 17–22)*

---

## 1. Verified Repository Baseline (Stage A)

- **Branch & Remote Synchronization:** Local `main` and `origin/main` both point to `12d7656f3fd91c547301fa827474d60756584d00` (`ci: scope root analyzer to app package and validate PoC lockfiles`, `2026-12-22T06:16:47+05:30`).
- **Original Tag Integrity (`v1.0.0+1`):** Object `d455cc863d10a621d257d3044d4582515d58b95d` targets initial commit `be6cabfdbe642043f8c102de944298bff15c7545` (preserved permanently unchanged).
- **Working Tree State:** Preserves uncommitted Phase 20 documentation updates (`CHANGELOG.md`, `CURRENT_PROJECT_STATE.md`, `TASK_TRACKER.md`, `docs/testing/TEST_MATRIX.md`) plus Phase 19–22 reports (`PHASE_19_FINAL_RELEASE_READINESS_AUDIT.md`, `PHASE_20_DEPENDABOT_REVIEW.md`, `PHASE_20_RELEASE_BLOCKER_REGISTER.md`, `PHASE_21_RELEASE_BLOCKER_RESOLUTION_REPORT.md`, `PHASE_22_FINAL_RELEASE_GATE_REPORT.md`). Zero modifications to `lib/`, `test/`, `pubspec.*`, `.github/workflows/*`, or `dist/*`.
- **Remote CI & Security Status:**
  - `CI` run [`50938253145`](https://github.com/ShonenSlayer/ACTIVITY-TRACKER/actions/runs/50938253145) (`12d7656`): `completed` / **`success`** (Ubuntu Web + root + PoCs, Windows x64 Portable).
  - `Security Checks` run [`50938253006`](https://github.com/ShonenSlayer/ACTIVITY-TRACKER/actions/runs/50938253006) (`12d7656`): `completed` / **`success`** (Gitleaks, 3-lockfile OSV-Scanner, CodeQL Actions).
  - Public GitHub Releases count: **`0`**.
- **Dependabot PR Status (`#1`–`#9`):** `git ls-remote origin refs/pull/*/head` confirms all `9` PR heads remain open and unmodified since Phase 20 (`ee272d67...` through `6d5b409c...`).

---

## 2. Dependency Decisions (Stage B)

No PRs were merged or closed and no dependencies or lockfiles were altered (`pubspec.yaml` and `pubspec.lock` remain byte-identical to `be6cabf` / `12d7656`).

| Action Group | PR(s) | Security vs Routine | Impact on Shipped Binaries | Prepared Decision (Pending Authorization) |
|---|---|---|---|---|
| **CodeQL Security Fix** | **#1** + **#2** (`github/codeql-action/init` & `/analyze` `3.39.7`→`4.39.7`) | **Security fix** (`GHSA-r4rr-x8p7-qv2x`, `GHSA-xxjw-29hm-5vc9`) | **None** (CI workflow only) | Close `#1` and `#2` individually (fail CodeQL alone due to `v3`/`v4` mismatch); apply **one single-commit update** pinning both `init` & `analyze` to `@536ab0cf61cdc964bbc218ac93b5274e7c297b2c # v4.39.7` and group `codeql-action/*` in `.github/dependabot.yml`. |
| **Workflow Maintenance** | **#5** (`actions/checkout` `7.0.1`), **#3** (`gitleaks-action` `3.0.0`), **#4** (`upload-artifact` `7.0.2`) | Node 24 readiness & hardening (`#5` rebased clean 6/6) | **None** (CI workflow only) | Merge `#5` immediately; rebase `#3` & `#4` onto `main`, pass green CI, then merge. |
| **Runtime/Dev Pub Packages** | **#6** (`material_ui` `1.14.0`), **#8** (`go_router` `18.2.1`), **#9** (`build_runner` `2.17.2`), **#7** (`cupertino_icons` `2.0.0`) | Routine updates (`0` known OSV CVEs in current `pubspec.lock`) | **`#6`, `#8`, `#7` change app binaries; `#9` dev-only** | Keep frozen for `v1.0.0+2` to preserve verified `2a3368a3...` & `944a597a...` packages; defer `#7` (`2.0.0`) to `v1.1.0`; rebase `#6`, `#8`, `#9` only when cutting a future `v1.0.1+1` package rebuild. |

---

## 3. Proposed Version & Release Strategy (Stage C)

- **Selected Release Tag:** **`v1.0.0+2`** (annotated Git tag — *not created yet, awaiting authorization*).
- **Why `v1.0.0+2` (vs. `v1.0.0+1` or `v1.0.1+1`):**
  1. Original tag `v1.0.0+1` points permanently to initial commit `be6cabfdbe642043f8c102de944298bff15c7545` (pre-CI-fix commit) and must never be moved or overwritten.
  2. Application Dart source, assets, schema (`v12`), `pubspec.yaml` (`version: 1.0.0+1`), and `pubspec.lock` have **zero** runtime changes between `be6cabf` and `12d7656` / Phase 23 docs. Therefore, the Phase 17 binaries remain valid and identical without needing a dependency version bump (`1.0.1+1`).
  3. Updating `pubspec.yaml` only if building fresh packages (or bumping `pubspec.yaml` to `1.0.0+2` strictly at release-tag commit alongside `RELEASE_NOTES.md`, or shipping the verified `1.0.0+1` ZIP filenames under tag `v1.0.0+2` clearly noting `1.0.0+1` binary checksum parity) prevents any false claim that old packages include newer dependency bumps. *(If any Pub dependency PR `#6`/`#8` is merged before publication, bump to **`1.0.1+1`** and run a full Phase 14/17 rebuild under new `v1.0.1+1` archive filenames.)*

---

## 4. Build & Test Evidence Summary (Stage D)

Because all source files (`lib/`, `web/`, `windows/`) and dependencies (`pubspec.yaml`, `pubspec.lock`) remain unchanged, the verified Phase 17 packages are preserved untouched without overwriting or renaming historical archives.

| Verification Check | Phase Verified | Observed Result |
|---|---|---|
| `dart format --output=none --set-exit-if-changed lib test` | Phase 23 | `Formatted 144 files (0 changed)` |
| `flutter analyze --fatal-infos --fatal-warnings lib test` | Phase 23 | `No issues found!` |
| `flutter test --no-pub` (full root suite incl. `v1->v12`, backup encryption/restore, security, WCAG `2.0x`, keyboard, ~3k benchmark, 16-journey E2E) | Phase 19 | **`86/86` passed** |
| Independent `poc/encryption_poc` & `poc/poc_harness` (`--enforce-lockfile`, analyze, tests) | Phase 18 (local + Ubuntu CI) | **`2/2`** & **`15/15`** passed |
| Remote `CI` (`50938253145`) & `Security Checks` (`50938253006`) on `12d7656` | Phase 18 | **All jobs `success`** (Ubuntu, Windows x64, Gitleaks, 3-lockfile OSV-Scanner `v2.8.0`, CodeQL Actions) |
| Windows x64 Portable extracted launch/restart, `%LOCALAPPDATA%` SQLite persistence (`0` `%TEMP%` files) | Phase 17 | **Passed** (`107.39`/`93.85 MB` WS; `NotSigned` confirmed Phase 21) |
| Chrome `159` CDP (`alt-app-shell-v4` `31` cached, offline reload, strict CSP, `headings=5`/`2`, `0` errors) | Phase 17 | **Passed** |
| Edge `156.0.4314.58` CDP (`14` routes, `Tab` focus trace, IndexedDB restart persistence `Activities: 1`, `alt-app-shell-v4` offline reload, Stage C headings `2..5`, responsive desktop/tablet/mobile, `0` errors) | Phase 21–22 | **Passed** |

---

## 5. Package Integrity Verification (Stage D)

All local release archives and preserved Phase 14–16 historical snapshots were hash-verified cleanly in Phase 23:

| Package / Manifest | Size (Bytes) | Verified SHA-256 | Integrity & Signature Status |
|---|---|---|---|
| `dist/activity_learning_tracker-v1.0.0+1-windows-x64-portable.zip` | `15,361,887` | `2a3368a38616c8aed2b9465bc9e868a3f4d47502fdadc14b92a5b430deadfbcb` | `27` entries (`0` suspect DB/secret files); `activity_learning_tracker.exe`, `flutter_windows.dll`, `sqlite3mc.dll` verified **`NotSigned`** |
| `dist/activity_learning_tracker-v1.0.0+1-web-pwa.zip` | `15,631,156` | `944a597a2039e169f7c6d2486a4830f610560d5f74f73ca7d4e26b94c44d51d6` | `56` entries (`0` suspect DB/secret files); includes strict meta CSP, external `sw_register.js`, `offline_sw.js` `alt-app-shell-v4`, local CanvasKit + Roboto fonts |
| `dist/SHA256SUMS.txt` | `244` | `a057de4ef7502e673341756e051c925b9150137ca1252099d72649da57a7edd9` | Exact match against both active `.zip` checksums |
| `dist/phase14_archive/*`, `phase15_archive/*`, `phase16_archive/*` | Preserved | `0b231e3a...`/`82d94204...`, `19e5f329...`/`e91b1dcf...`, `b8ae4642...`/`1390b775...` | Preserved byte-for-byte |

---

## 6. Stage E — Controlled Release Documentation & Troubleshooting

### 6.1 Release Notes Summary (Controlled v1.0)
- **Target Scope:** First controlled local-first, offline-first v1.0 release validated strictly for **Windows x64 Portable**, **Web/PWA (Chrome)**, and **Web/PWA (Microsoft Edge)**. Not a general multi-platform or app-store release.
- **Core Capabilities:** Schema `v12` (`59` SQLite tables + `notes_fts`), Activities & Habits, Learning Center, Goals/Projects/Tasks, Calendar & Reminders, Focus & Routines, Notes & Journal, Dashboard/Search/Analytics, Encrypted Backups (`alt-backup/v1` + `PBKDF2-HMAC-SHA256` `210k` + `AES-256-GCM`), optional off-by-default AI Studio (`LocalHeuristicAiProvider` offline parser + opt-in HTTPS OpenAI-compatible adapter with RAM-only keys), and AI-independent deterministic Automation.

### 6.2 Installation & First-Run Guide
- **Windows x64 Portable:**
  1. Download `activity_learning_tracker-v1.0.0+1-windows-x64-portable.zip` and verify:
     `Get-FileHash .\activity_learning_tracker-v1.0.0+1-windows-x64-portable.zip -Algorithm SHA256`
     equals `2a3368a38616c8aed2b9465bc9e868a3f4d47502fdadc14b92a5b430deadfbcb`.
  2. Extract **all** archive contents (`activity_learning_tracker.exe`, `flutter_windows.dll`, `sqlite3mc.dll`, `data/`) into a standard writable directory (never launch directly inside Windows ZIP preview).
  3. **Unsigned Software Notice:** Binaries are unsigned (`Authenticode: Not Signed`); if Windows SmartScreen prompts *"Windows protected your PC"*, verify the SHA-256 digest matches first, then choose *More info -> Run anyway* only if trusted.
  4. **First Run:** Database (`alt_main_db.sqlite`), automatic pre-restore snapshots (`alt_backups`), and disk attachments (`alt_attachments`, `25 MB` max/file) are created locally in `%LOCALAPPDATA%\ActivityLearningTracker`. All features run offline with zero account login.
- **Web / PWA (Chrome / Microsoft Edge):**
  1. Verify `activity_learning_tracker-v1.0.0+1-web-pwa.zip` SHA-256 equals `944a597a2039e169f7c6d2486a4830f610560d5f74f73ca7d4e26b94c44d51d6`.
  2. Deploy behind **HTTPS** (or `http://127.0.0.1`/`localhost` for local testing) with the required HTTP response headers (Section 8).
  3. Load once online so `offline_sw.js` (`alt-app-shell-v4`) caches `31` shell/Wasm/font assets; verify Dashboard reports durable browser storage (`wasm:opfsLocks` or `wasm:sharedIndexedDb`).

### 6.3 Privacy, Data Ownership & Backup/Recovery Summary
- **Zero Telemetry / Zero Mandatory Cloud:** `0` analytics/advertising SDKs; `0` outbound requests by default; AI starts **OFF**.
- **Developer Mode / OS Plugin Boundary (`ADR-0007`):** Because Windows builds ran with Developer Mode OFF, native C++ OS keystore (`flutter_secure_storage`) and Windows native OS toast notifications are disabled; reminders deliver cleanly via the in-app fallback banner/center, AI API keys reside solely in ephemeral RAM (`AiSessionKeyVault`), and OS full-disk encryption (BitLocker) + encrypted `.altbak.enc` backups are recommended.
- **Backup & Recovery (`Settings -> Data Management & Backups`):**
  - Export `.altbak` / password-locked `.altbak.enc` (`AES-256-GCM`), selective module bundles, SQLite `VACUUM INTO` snapshots (Windows), or CSV/ICS/Markdown portability exports. **Lost backup passphrases cannot be reset or recovered.**
  - Every restore previews manifest counts/conflicts first and captures an automatic pre-restore SQLite safety snapshot on Windows before modifying live tables.

### 6.4 Troubleshooting Guide
- **Windows launch fails with missing DLL error:** Confirm `flutter_windows.dll`, `sqlite3mc.dll`, and `data/` sit in the same extracted folder as `activity_learning_tracker.exe`.
- **SmartScreen warning on first run:** Expected for unsigned controlled portable archives; re-verify SHA-256 against `SHA256SUMS.txt` before running.
- **Web shows "Non-Durable Storage Warning":** Browser private mode or restricted origin storage prevented durable OPFS/IndexedDB; click **Export Recovery** to save an `.altbak`/`.altbak.enc` file before closing the tab.
- **Web Service Worker serves stale assets after update:** Perform one online reload (`updateViaCache: 'none'`), ensure host serves `offline_sw.js` and `index.html` with `Cache-Control: no-cache, no-store, must-revalidate`, then test offline again.
- **Browser blocks external AI endpoint:** Default `connect-src 'self'` CSP intentionally blocks cross-origin browser requests; use the offline **Local Heuristic Helper**, native Windows desktop, or configure an explicit same-origin reverse proxy (`/api/llm/v1/...`) on your Web host.

---

## 7. Web Deployment Requirements (Stage E/F)

- **HTTPS Mandatory:** Required for `offline_sw.js` Service Worker registration and durable browser storage.
- **Required HTTP Security Response Headers** (`_headers` on Cloudflare Pages / Netlify, or Nginx/Caddy `add_header` per `docs/deployment/WEB_DEPLOYMENT_SECURITY.md`):
  - `Content-Security-Policy: default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; font-src 'self' data:; worker-src 'self' blob:; connect-src 'self' blob: data:; object-src 'none'; base-uri 'self'; form-action 'self'; frame-ancestors 'none';`
  - `X-Frame-Options: DENY`
  - `X-Content-Type-Options: nosniff`
  - `Strict-Transport-Security: max-age=31536000; includeSubDomains`
  - `Referrer-Policy: no-referrer`
  - `Permissions-Policy: camera=(), microphone=(), geolocation=(), payment=(), usb=()`
- **Cache Split:** `Cache-Control: no-cache, no-store, must-revalidate` on `/offline_sw.js`, `/sw_register.js`, `/index.html`, `/flutter_bootstrap.js`, and `/version.json`.
- **Standalone GitHub Pages Not Recommended:** Cannot serve custom HTTP security/CSP/framing headers unless fronted by Cloudflare.

---

## 8. Stage F — Ready-to-Publish GitHub Release Materials (Draft Only — NOT Published)

- **Proposed GitHub Release Title:** `Activity & Learning Tracker v1.0.0+2 — Controlled Release (Windows x64 Portable & Web/PWA)`
- **Proposed Release Tag:** `v1.0.0+2` *(only after authorized doc/CI sync commit on `main`; mark pre-release / controlled release until Windows signing & human Narrator walkthrough complete)*
- **Attached Assets & Checksums (Unmodified Phase 17 Candidates):**
  - `activity_learning_tracker-v1.0.0+1-windows-x64-portable.zip` (`15,361,887` bytes) — SHA-256: `2a3368a38616c8aed2b9465bc9e868a3f4d47502fdadc14b92a5b430deadfbcb`
  - `activity_learning_tracker-v1.0.0+1-web-pwa.zip` (`15,631,156` bytes) — SHA-256: `944a597a2039e169f7c6d2486a4830f610560d5f74f73ca7d4e26b94c44d51d6`
  - `SHA256SUMS.txt` (`244` bytes) — SHA-256: `a057de4ef7502e673341756e051c925b9150137ca1252099d72649da57a7edd9`

<details>
<summary>Copy-Paste Draft GitHub Release Description (Prepared — Do Not Publish Without Authorization)</summary>

```markdown
## Activity & Learning Tracker — v1.0.0 (Controlled Distribution)

Offline-first, local-first personal workspace for Activities & Habits, Learning Center, Goals/Projects/Tasks, Calendar & Reminders, Focus & Routines, Notes & Daily Journal, Global Search, Analytics, Encrypted Backups (`AES-256-GCM`), Optional AI (disabled by default), and Deterministic Automation (`Schema v12`).

### Included Verification Packages
| Package | Size | SHA-256 |
|---|---|---|
| `activity_learning_tracker-v1.0.0+1-windows-x64-portable.zip` | `15,361,887` bytes | `2a3368a38616c8aed2b9465bc9e868a3f4d47502fdadc14b92a5b430deadfbcb` |
| `activity_learning_tracker-v1.0.0+1-web-pwa.zip` | `15,631,156` bytes | `944a597a2039e169f7c6d2486a4830f610560d5f74f73ca7d4e26b94c44d51d6` |
| `SHA256SUMS.txt` | `244` bytes | `a057de4ef7502e673341756e051c925b9150137ca1252099d72649da57a7edd9` |

Always verify downloads locally before running:
`Get-FileHash .\activity_learning_tracker-v1.0.0+1-windows-x64-portable.zip -Algorithm SHA256`

### Supported & Verified Targets in This Controlled Release
- **Windows x64 Portable (`CONDITIONALLY READY`)** — Extract all files to a writable folder and launch `activity_learning_tracker.exe`. Data stores locally in `%LOCALAPPDATA%\ActivityLearningTracker`.
- **Web / PWA (Chrome & Microsoft Edge) (`CONDITIONALLY READY`)** — Serve over HTTPS using the required security response headers in `docs/deployment/WEB_DEPLOYMENT_SECURITY.md`.

### Important Security & Platform Disclosures
1. **Unsigned Windows Binaries:** `activity_learning_tracker.exe`, `flutter_windows.dll`, and `sqlite3mc.dll` are **unsigned** (`NotSigned`). Windows SmartScreen warnings are expected until an organizational Authenticode certificate is provisioned.
2. **Windows Developer Mode Restrictions (`ADR-0007`):** OS keystore credential wrapping and native Windows OS toast daemons are inactive in this build; reminders use in-app banners cleanly, and optional AI API keys stay strictly in RAM.
3. **Accessibility Status:** Automated WCAG (`2.0x` text scale across Light, Dark, High Contrast) and Chrome/Edge AXTree landmark checks pass; a live human **Narrator / NVDA** walkthrough has not yet been completed, so full WCAG 2.2 AA conformance is not claimed yet.
4. **Unverified / Unsupported Platforms:** Windows Signed, Windows Installer, Windows ARM64, Linux Desktop, macOS, Android, iOS, and ChromeOS are **not** included or verified in this release.
```

</details>

---

## 9. Known Limitations (Controlled vs. Public Multi-Platform Boundary)

1. **Controlled Release Scope Only:** Verified runtime support is strictly **Windows x64 Portable**, **Web/PWA Chrome (`159`)**, and **Web/PWA Microsoft Edge (`156`)**.
2. **Unsigned Windows Binaries:** `sqlite3mc.dll`, `flutter_windows.dll`, and `activity_learning_tracker.exe` carry no Authenticode signature (`0` certificates installed).
3. **Human Screen-Reader Walkthrough Incomplete:** Interactive Narrator/NVDA audio walkthrough (`RB-02`) remains `NOT VERIFIED`; Win32 UIA exposes `1` root pane until an active AT client attaches.
4. **Windows Dev Mode OFF Plugins:** OS keystore (`flutter_secure_storage`) and native OS toast plugins disabled (`ADR-0007`).
5. **Web Operator Headers & Metadata Attachments:** Live Web hosting must supply strict HTTP security headers; browser attachments persist metadata only (`WebAttachmentStorageStub`).
6. **External OpenAI-Compatible AI Transport:** Verified via mocked `_FakeHttpTransport` tests; live third-party HTTPS endpoints remain unverified in automated tests (`connect-src 'self'` blocks cross-origin browser fetch without an explicit proxy).
7. **Unverified / Out-of-Scope Platforms:** Windows Signed, Windows Installer, Windows ARM64, Linux Desktop, macOS, Android, iOS, ChromeOS (`NOT IMPLEMENTED` / `BLOCKED`); Chrome DDC test runner stalls `>40s`.

---

## 10. Final Release Candidate Decision

- **Controlled Release Candidate Status:** **`READY FOR AUTHORIZED CONTROLLED DISTRIBUTION`** (`Windows x64 Portable`, `Web/PWA Chrome`, and `Web/PWA Edge` using preserved Phase 17 archives under disclosed caveats and proposed tag `v1.0.0+2`).
- **Unconditional Public Release / Multi-Platform Status:** **`HOLD`** until Windows Authenticode signing (`RB-01`), human Narrator/NVDA walkthrough (`RB-02`), Web production header provisioning (`RB-04`), and Dependabot CI security updates (`RB-05`) are authorized and completed.

---

## 11. Exact Actions Requiring User Authorization

No commits, tag creations, pushes, PR merges, signing operations, web deployments, or GitHub Releases were performed. Explicit authorization is requested for any next step:

1. **Commit & Push Documentation + Sync:** Commit and push Phase 20–23 reports & synchronized docs (`CHANGELOG.md`, `CURRENT_PROJECT_STATE.md`, `TASK_TRACKER.md`, `docs/testing/TEST_MATRIX.md`, `PHASE_19`–`PHASE_23` reports) to `main`.
2. **Execute Dependabot Security & CI Plan:**
   - Merge PR **#5** (`actions/checkout` `7.0.1`).
   - Close PR **#1 & #2** and push one combined `.github/workflows/security.yml` update pinning both `codeql-action/init` & `codeql-action/analyze` to `v4.39.7` (`536ab0cf...`) for `GHSA-r4rr-x8p7-qv2x` / `GHSA-xxjw-29hm-5vc9` (plus grouping `codeql-action/*` in `dependabot.yml`).
   - Rebase & verify PR **#3** (`gitleaks-action` `3.0.0`) & **#4** (`upload-artifact` `7.0.2`), and decide whether to defer Pub updates **#6–#9** cleanly until `v1.0.1+1`.
3. **Create Clean Release Tag (`v1.0.0+2`)** on synced green `main` (while keeping historical `v1.0.0+1` intact on `be6cabf`).
4. **Optional Controlled GitHub Release / Web Hosting:** Authorize creating a marked *Pre-release / Controlled Release* on GitHub attaching `dist/*.zip` + `SHA256SUMS.txt`, or hold until human Narrator testing (`RB-02`) and CA Authenticode signing (`RB-01`) are finished.

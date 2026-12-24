# Phase 24 — Controlled Release Distribution Readiness Report

**Date:** 2026-12-23 (`16:11+05:30`)  
**Product:** Activity & Learning Tracker (`1.0.0+1` verified binaries; proposed release candidate tag `v1.0.0+2`)  
**Workspace:** `C:\Users\nkrna\.gemini\antigravity\scratch\activity-learning-tracker`  
**Repository:** `https://github.com/ShonenSlayer/ACTIVITY-TRACKER.git` (`main` @ `12d7656f3fd91c547301fa827474d60756584d00`; historical tag `v1.0.0+1` @ `be6cabfdbe642043f8c102de944298bff15c7545`)  
**Distribution State:** **Operational Preparation Complete — NO External Distribution Executed Yet**

---

## 1. Verified Release Candidate Packages & Repository Parity

Confirmed zero discrepancies against Phase 23:

| Artifact | Path | Verified Size (Bytes) | Verified SHA-256 | Authenticode / Integrity |
|---|---|---|---|---|
| **Windows x64 Portable ZIP** | `dist/activity_learning_tracker-v1.0.0+1-windows-x64-portable.zip` | `15,361,887` | `2a3368a38616c8aed2b9465bc9e868a3f4d47502fdadc14b92a5b430deadfbcb` | `NotSigned` (`27` entries, `0` suspect files) |
| **Web / PWA Static ZIP** | `dist/activity_learning_tracker-v1.0.0+1-web-pwa.zip` | `15,631,156` | `944a597a2039e169f7c6d2486a4830f610560d5f74f73ca7d4e26b94c44d51d6` | Clean (`56` entries, strict `<meta>` CSP, `offline_sw.js` `alt-app-shell-v4`) |
| **Active Checksum Manifest** | `dist/SHA256SUMS.txt` | `244` | `a057de4ef7502e673341756e051c925b9150137ca1252099d72649da57a7edd9` | Exact match against both active `.zip` hashes |
| **Preserved Historical Archives** | `dist/phase14_archive/*`, `phase15_archive/*`, `phase16_archive/*` | Intact | `0b231e3a...`/`82d94204...`, `19e5f329...`/`e91b1dcf...`, `b8ae4642...`/`1390b775...` | Untouched byte-for-byte |

- **Git Parity:** `main` matches `origin/main` (`12d7656f3fd91c547301fa827474d60756584d00`), `v1.0.0+1` points unchanged to `be6cabfdbe642043f8c102de944298bff15c7545`, `0` GitHub Releases published, source/deps/lockfiles/CI workflows untouched since `12d7656`.

---

## 2. Supported Distribution Targets

| Target | Release Status | Controlled Scope Boundary |
|---|---|---|
| **Windows x64 Portable** | **`CONDITIONALLY READY`** | Approved strictly for controlled distribution with unsigned binary, Developer Mode OFF OS-plugin (`ADR-0007`), and pending human AT disclosures. |
| **Web / PWA Chrome (`159+`)** | **`CONDITIONALLY READY`** | Approved strictly when served over HTTPS with required HTTP security response headers (`_headers` / Nginx) and pending human AT disclosure. |
| **Web / PWA Microsoft Edge (`156+`)** | **`CONDITIONALLY READY`** | Approved strictly under identical HTTPS + HTTP security response header requirements and pending human AT disclosure. |
| **Windows x64 Signed** | **`NOT IMPLEMENTED`** | `signtool.exe` (`10.0.26100.0`) on host; `0` CA certificates provisioned. |
| **Windows Installer (Inno/WiX)** | **`NOT IMPLEMENTED`** | `iscc.exe` / `candle.exe` absent. |
| **Windows ARM64, Linux, macOS, Android, iOS** | **`BLOCKED`** | Platform toolchains/hardware/CI runners unavailable; not supported in `v1.0`. |
| **ChromeOS** | **`NOT IMPLEMENTED`** | Neither packaged nor tested. |

---

## 3. Controlled Distribution Operational Checklists

### 3.1 Windows x64 Portable Checklist
- [x] **Extraction & First Launch:** Verify archive SHA-256 (`2a3368a3...`), extract all `27` entries (`activity_learning_tracker.exe`, `flutter_windows.dll`, `sqlite3mc.dll`, `data/`, `native_assets.json`, docs) into a normal user-writable folder (never execute directly inside ZIP Explorer preview), and launch `activity_learning_tracker.exe`.
- [x] **Persistent Local Data Location:** App automatically writes primary SQLite DB (`alt_main_db.sqlite`, `.sqlite-wal`, `.sqlite-shm`), pre-restore safety snapshots (`alt_backups`), and disk attachments (`alt_attachments`, `25 MB`/file cap) to `%LOCALAPPDATA%\ActivityLearningTracker` (`0` state placed in `%TEMP%`).
- [x] **Restart & Data Persistence:** Closing and relaunching `activity_learning_tracker.exe` preserves all modules (`Schema v12`, `PRAGMA foreign_keys = ON`), dashboard widget settings, and active Focus/Routine recovery state cleanly.
- [x] **Backup & Restore Instructions:** Open **Settings -> Open Data Management & Backups** (`/settings/data`) to export `.altbak` / passphrase-encrypted `.altbak.enc` (`AES-256-GCM` + `PBKDF2-HMAC-SHA256` 210k), SQLite `VACUUM INTO` snapshots, or CSV/ICS/Markdown portability bundles. Restores always preview counts/conflicts first and capture an automatic native pre-restore safety snapshot before modifying data.
- [!] **Unsigned Executable Warning (User Must Acknowledge):** All 3 native binaries (`activity_learning_tracker.exe`, `flutter_windows.dll`, `sqlite3mc.dll`) are **`NotSigned`**. Windows SmartScreen will display *"Windows protected your PC"* until CA code signing is added; recipients must verify `SHA256SUMS.txt` first.
- [!] **Windows Developer Mode & Native Plugin Limitations (`ADR-0007`):** Because Developer Mode is OFF on the build host, OS keystore binding (`flutter_secure_storage`) and native Windows OS toast notifications are **disabled** (`InAppFallbackNotificationAdapter` delivers reminders inside the running app, and optional AI keys stay in volatile RAM only). OS BitLocker FDE + `.altbak.enc` backups are recommended.
- [x] **Supported vs. Unsupported Functionality:**
  - *Supported Offline:* All 12 core modules, FTS5 Global Search, `UnifiedAnalyticsEngine`, `.altbak`/`.altbak.enc` backup & restore, `VACUUM INTO`, disk attachments (`<= 25 MB`), Local Heuristic AI (`OFF` by default), deterministic offline Automation.
  - *Unsupported / Unverified:* Native OS toast background alerts when closed, OS keychain credential storage, live third-party HTTPS LLM endpoints (automated tests use mocks), and human Narrator/NVDA walkthrough.

### 3.2 Web / PWA Checklist (Chrome & Microsoft Edge)
- [x] **Browser Support:** Tested live on **Chrome `159`** and **Microsoft Edge `156.0.4314.58`** across desktop (`1440x900`), tablet (`768x1024`), and mobile (`390x844`) viewports with `0` console errors, `0` CSP violations, and `0` external requests.
- [!] **HTTPS Requirement (Mandatory for Deployers):** Must be served over HTTPS (only `localhost` / `127.0.0.1` permitted for local verification) so `offline_sw.js` Service Worker registration and browser storage persistence operate in a secure context.
- [!] **Required Production Security Headers (Mandatory for Deployers):** Host reverse proxy or static CDN (`Cloudflare Pages _headers`, `Netlify _headers`, or `Nginx`/`Caddy`) **must** attach:
  - `Content-Security-Policy`: `default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; font-src 'self' data:; worker-src 'self' blob:; connect-src 'self' blob: data:; object-src 'none'; base-uri 'self'; form-action 'self'; frame-ancestors 'none';`
  - `X-Frame-Options: DENY`
  - `X-Content-Type-Options: nosniff`
  - `Strict-Transport-Security: max-age=31536000; includeSubDomains`
  - `Referrer-Policy: no-referrer`
  - `Permissions-Policy: camera=(), microphone=(), geolocation=(), payment=(), usb=()`
  - `Cache-Control: no-cache, no-store, must-revalidate` on `/offline_sw.js`, `/sw_register.js`, `/index.html`, `/flutter_bootstrap.js`, and `/version.json`.
- [x] **Installation & First-Run Instructions:** Extract `activity_learning_tracker-v1.0.0+1-web-pwa.zip` (verify SHA-256 `944a597a...`), deploy static files + headers, load once online to allow `offline_sw.js` (`alt-app-shell-v4`) to precache `31` assets, then optionally click the browser *Install App* icon for standalone PWA launch.
- [x] **Offline Behavior & Limitations:** Full app shell reloads cleanly offline (`swCtrl=true`), persisting activities/learning/tasks/notes/analytics locally. External cross-origin AI endpoints remain blocked by default (`connect-src 'self'`) unless a deployer configures an explicit same-origin reverse proxy (`/api/llm/v1/...`).
- [x] **Local Data & Browser Storage Considerations:** Uses origin-sandboxed OPFS (`wasm:opfsLocks`) / IndexedDB (`alt_main_db` / `wasm:sharedIndexedDb`) surviving reloads and browser restarts. Private/Incognito or quota-restricted sessions fallback to `wasm:inMemory` and display the **Non-Durable Storage Warning** banner with **Export Recovery** shortcut. Clearing browser site data deletes browser-stored records permanently unless exported. **Binary attachments store metadata only on Web (`WebAttachmentStorageStub`).**
- [x] **Backup & Recovery Instructions:** Export `.altbak` / passphrase-encrypted `.altbak.enc` (`AES-256-GCM`) or JSON/CSV/ICS/Markdown files from **Settings -> Data Management & Backups** regularly, because browser cache/site-data wipes cannot be recovered by the app. *(Note: Raw `.sqlite` `VACUUM INTO` snapshots and native pre-restore disk safety files are desktop-only.)*

---

## 4. Finalized User-Facing Release Materials (Prepared Drafts — Not Published)

### 4.1 Controlled Release Announcement (Draft)
> **Activity & Learning Tracker v1.0.0 (Controlled Release — Tag `v1.0.0+2` Candidate)** is ready for controlled evaluation on **Windows x64 Portable** and **Web/PWA (Chrome & Edge)**.  
> Built as a 100% free, offline-first, local-first personal system across 12 modules (Activities & Habits, Learning Center, Goals/Projects/Tasks, Calendar & Reminders, Focus & Routines, Notes & Daily Journal, Global Search, Analytics, Encrypted Backups, plus optional off-by-default AI and offline Automation), it requires zero accounts, zero subscriptions, and zero external cloud tracking.

### 4.2 User Installation Instructions
1. **Verify Checksum First:** Compare your downloaded `.zip` SHA-256 against `SHA256SUMS.txt` (`Get-FileHash <file> -Algorithm SHA256` on Windows).
2. **Windows x64 Portable:** Extract all archive files into a writable directory (e.g., `C:\Apps\ActivityLearningTracker\`) and launch `activity_learning_tracker.exe`. Approve Windows SmartScreen only after verifying the exact checksum `2a3368a38616c8aed2b9465bc9e868a3f4d47502fdadc14b92a5b430deadfbcb`.
3. **Web / PWA (Self-Host or Managed HTTPS):** Extract `activity_learning_tracker-v1.0.0+1-web-pwa.zip`, add the host security headers (`_headers` / Nginx per Section 3.2), serve over HTTPS, and open in Chrome `159+` or Edge `156+`.

### 4.3 Known Limitations (Accurate Disclosure)
- **Supported Scope:** Only **Windows x64 Portable**, **Web/PWA Chrome**, and **Web/PWA Edge** are verified; Windows Signed, Windows Installer, Windows ARM64, Linux, macOS, Android, iOS, and ChromeOS are not supported in `v1.0`.
- **Unsigned Windows Binaries:** SmartScreen reputation/unsigned prompts occur on first launch until CA Authenticode signing is implemented.
- **Accessibility Verification Scope:** Automated widget WCAG checks (`86/86` passing, `2.0x` text scale across Light, Dark, High-Contrast) and Chrome/Edge AXTree heading checks passed, **but an interactive human Windows Narrator / NVDA walkthrough has NOT been executed**. Full **WCAG 2.2 AA compliance is NOT claimed**.
- **Windows OS Integrations (`ADR-0007`):** OS credential vault and Windows native OS toast notifications are unavailable; reminders alert inside the app and optional AI keys reside strictly in volatile RAM.
- **Web Storage & Attachments:** File attachment bytes persist on Windows desktop only (`<= 25 MB`); Web persists metadata markers only (`WebAttachmentStorageStub`). Browser site-data resets erase Web records unless backed up.
- **External AI:** Off by default; external OpenAI-compatible HTTP calls were verified via mocked transports and require explicit user opt-in + per-request consent (blocked on Web unless operator adds a same-origin proxy).

### 4.4 Privacy & Data Ownership Disclosure
- All personal activities, learning logs, tasks, calendars, notes, journals, and backups remain **100% locally owned** in `%LOCALAPPDATA%\ActivityLearningTracker` (Windows) or browser origin storage (Web).
- Zero analytics SDKs, telemetry beacons, advertising libraries, or cloud sync servers exist.
- Optional AI features ship **OFF**, exclude `securityConfiguration` permanently, exclude private notes/journals/attachments by default, redact OS paths/hex keys via `SensitiveDataRedactor`, and keep API keys solely in memory until cleared or closed.

### 4.5 Backup, Recovery & Troubleshooting Guidance
- **Recommended Habit:** Export an encrypted `.altbak.enc` backup (store passphrase safely in a password manager — lost passphrases are unrecoverable by design) or a `VACUUM INTO` `.sqlite` snapshot (Windows) regularly via **Settings -> Data Management & Backups**.
- **Troubleshooting:**
  - *SmartScreen / DLL error on Windows:* Verify SHA-256 and ensure the entire archive (including `flutter_windows.dll`, `sqlite3mc.dll`, and `data/`) was extracted cleanly into one folder.
  - *Interrupted Focus/Routine session:* Relaunch and resolve the **Needs Recovery** prompt cleanly (confirm or discard unverified gap time; no time is fabricated).
  - *Web offline update / non-durable warning:* Export recovery backup immediately if **Non-Durable Storage Warning** appears; reload once online over HTTPS so `offline_sw.js` (`alt-app-shell-v4`) refreshes cleanly.

---

## 5. Actions Requiring Owner Authorization & Final Go / No-Go Recommendation

### Exact Pending Actions Requiring Authorization
1. **Commit & Push Documentation (`main`):** Commit `CHANGELOG.md`, `CURRENT_PROJECT_STATE.md`, `TASK_TRACKER.md`, `docs/testing/TEST_MATRIX.md`, and `PHASE_19`–`PHASE_24` reports to `main`.
2. **Triage Dependabot PRs:** Merge `#5` (`actions/checkout` `7.0.1`), close `#1` & `#2` in favor of a single paired `codeql-action` `v4.39.7` update (`GHSA-r4rr-x8p7-qv2x` / `GHSA-xxjw-29hm-5vc9`), rebase/verify `#3` & `#4`, and defer `#6`–`#9` until a future `v1.0.1+1` rebuild (or merge & rebuild first).
3. **Create Tag (`v1.0.0+2`)** on verified green `main` (never touching historical `v1.0.0+1`).
4. **Authorize Controlled Publication / Hosting:** Either create a **Controlled Pre-Release** on GitHub attaching `dist/*.zip` + `SHA256SUMS.txt` and deploy Web/PWA to Cloudflare Pages/Nginx with `_headers`, OR hold until human Narrator testing (`RB-02`) and CA Authenticode signing (`RB-01`) are finished.

### Final Go / No-Go Recommendation
- **CONTROLLED DISTRIBUTION: `GO (CONDITIONAL)`** — Operationally ready for controlled release of **Windows x64 Portable** (`2a3368a3...`) and **Web/PWA Chrome & Edge** (`944a597a...`) with every disclosure and HTTPS host-header requirement above enforced.
- **UNCONDITIONAL PUBLIC / MULTI-PLATFORM RELEASE: `NO-GO (HOLD)`** — Pending Windows Authenticode signing (`RB-01`), human Narrator/NVDA walkthrough (`RB-02`), Web host security-header deployment (`RB-04`), and Dependabot workflow remediation (`RB-05`).

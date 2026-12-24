# Phase 26D — Post-B01 Runtime Smoke Report

**Date:** 2026-12-23  
**Workspace:** `C:\Users\nkrna\.gemini\antigravity\scratch\activity-learning-tracker`  
**Tested Artifacts:** Post-B01 `build/windows/x64/runner/Release/activity_learning_tracker.exe` and `build/web` (preserving `dist/` Phase 17 archives untouched).

---

## 1. Windows Standalone Release Runtime Smoke Test (`PASS` with Win32 UIA Boundary)

- **Artifact:** `build\windows\x64\runner\Release\activity_learning_tracker.exe`
- **Isolation:** Redirected child-process `$env:LOCALAPPDATA` to an isolated temporary directory (`%TEMP%\alt_win_smoke_*`) removed cleanly in `finally` — zero contamination of host user `%LOCALAPPDATA%`.
- **Observed First Launch (`task-5862`):**
  - Process alive after 6s: `LAUNCH1_ALIVE=True`, `PID=804`, working set **`WS_MB=97.02`**, window title `activity_learning_tracker`.
  - Storage artifacts created under `<isolated>\ActivityLearningTracker\`:
    - `alt_main_db.sqlite`: `741,376` bytes, file header bytes `[0..15]` rendered as **`.s......9....Ca.`** (non-plaintext ciphertext — NOT `SQLite format 3\0`).
    - `alt_main_db.keymeta.json`: `717` bytes (`format: "alt-db-key/v1"`, `mode: "os_protected"`, `cipher: "sqlite3mc"`, `keyBits: 256`, `wrappedDekB64` protected blob, `osProvider: "windows_dpapi"`, zero plaintext DEK/passphrase).
  - Clean exit via `CloseMainWindow()`.
- **Observed Restart Against Same Isolated Directory:**
  - Relaunched cleanly: `RESTART_ALIVE=True`, `PID=14940`, **`WS_MB=94.92`**.
  - Reopened the exact existing `alt_main_db.sqlite` (`741,376` bytes) via DPAPI `.keymeta.json` (`2` files total in data dir, zero duplicate DB files, zero stray `%TEMP%` leftovers after cleanup).
- **Observed Limitations (Windows Desktop):**
  - Querying Windows UI Automation (`System.Windows.Automation.AutomationElement`) without an active assistive technology client returned `UIA_COUNT=1` (`ControlType.Pane :: FLUTTERVIEW`), because Flutter Windows defers child UIA tree hydration until a screen reader registers. Therefore, interactive Win32 passphrase-unlock / theme clicks were not driven through `UIAutomationClient` on the standalone `.exe`; interactive lock/unlock, DPAPI switch, and persisted theme restart flows remain verified via real `sqlite3mc` + Win32 DPAPI FFI Flutter widget tests (`test/widget/b01_persistence_and_lock_ui_test.dart`).
  - Human Windows Narrator / NVDA audio walkthrough was **NOT executed** (queued for Batch `B05`); WCAG 2.2 AA conformance is **NOT claimed**.

---

## 2. Chrome Release Web/PWA Runtime Smoke Test (`PASS`)

- **Artifact & Server:** Post-B01 `build/web` served locally via isolated Dart HTTP static server (`127.0.0.1:4173`, stopped via task cancellation after test completion) with `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer`, `Cross-Origin-Opener-Policy: same-origin`, `Cross-Origin-Embedder-Policy: credentialless`.
- **Browser & Isolation:** Headless Chrome **`Chrome/159.0.8154.113`** launched directly with isolated temporary `--user-data-dir` (`%TEMP%\alt_chrome_smoke_*`, deleted cleanly in `finally`) and controlled over Chrome DevTools Protocol (`WebSocket` on port `9229`). *(Note: the workspace `chrome_devtools` MCP wrapper could not attach because the user's personal Chrome profile has remote debugging disabled; isolated headless CDP tested the exact live Chrome 159 engine without modifying the user's Chrome profile.)*
- **Observed Navigation, Service Worker & Storage Checks (`task-5895`):**
  - **Home (`/`):** `axNodes=171`, `wasm:opfsLocks` storage connected, `12` headings rendered (`Activity & Learning Tracker`, `Home`, `Dashboard Connected to local storage (wasm:opfsLocks)...`, module summary headings).
  - **Service Worker (`offline_sw.js`):** `regCount=1`, `activeState="activated"`, `controller=true`, CacheStorage `"alt-app-shell-v4": 31` entries.
  - **Multi-Route Navigation:**
    - `/#/activities`: `axNodes=152`, `5` headings (`Activities & Habits`, `Quick Create`, etc.).
    - `/#/learning`: `axNodes=146`, `5` headings (`Learning Center`, `Quick Add Learning Item`, etc.).
    - `/#/settings/data`: `axNodes=154`, `6` headings (`Data Management & Recovery`, `Create Backup`, `Verify & Restore Backup`, `Portable Exports & CSV Import`).
    - `/#/settings`: `axNodes=135`, `4` headings (`Database Encryption & Key Protection` present).
- **Live Interactive Theme & Accessibility Reload Persistence (`REQ-SET-02`):**
  - Located controls in live Chrome AXTree: `High Contrast` (`hc=true`), `Compact` (`compact=true`), `Indigo Ink` (`indigo=true`), `Reduce Motion` (`motion=true`).
  - Clicked all 4 settings live, executed full **`Page.reload`**, re-navigated to `/#/settings`, and verified **`AFTER_RELOAD_PERSISTED hc=true compact=true indigo=true motion=true`** persisted cleanly in browser storage across full page reload.
- **Offline Reload & Security Telemetry:**
  - Enabled CDP `Network.emulateNetworkConditions(offline: true)` and executed `Page.reload`: rendered cleanly offline (`{"onLine":false,"swCtrl":true}`, `axNodes=137`, `4` headings).
  - **`CONSOLE_ERRORS=0`**, **`PAGE_EXCEPTIONS=0`**, **`CSP_VIOLATIONS=0`**, **`EXTERNAL_URLS=0`** across the entire session.
- **Minor UI Text Observations Caught During Chrome Smoke (`Low` cosmetic follow-up):**
  1. On Web (`StorageBootstrapNotifier.initialize()` in `lib/app/bootstrap/app_state_providers.dart:331-342`), `DatabaseSecuritySummary.status` is `DbStartupStatus.notApplicable` (showing badge `Web Origin Sandbox`), while `.mode` still defaults to `DbProtectionMode.legacyUnencrypted`, displaying `Protection Mode: Unencrypted Legacy Database` underneath on Web. Adding a dedicated `DbProtectionMode.webOriginSandbox` (or hiding that sub-line when `notApplicable`) will eliminate this confusing Web label.
  2. Dashboard empty-card helper strings still contain older text (`Empty until module workflows are enabled in Phases 04–10.`) left from earlier development.

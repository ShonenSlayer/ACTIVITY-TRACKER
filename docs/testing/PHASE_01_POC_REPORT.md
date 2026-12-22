# Phase 01 — Technical Proof-of-Concept Evidence Report

**Date:** 2026-12-13  
**Task Reference:** `P01-01`–`P01-07` (`POC-01`–`POC-07`) and `P01-08` (report & ADRs `0004`–`0006`) in `TASK_TRACKER.md` (note: there is no `POC-08` experiment).  
**Host Environment:** Windows 11 Home Single Language (`10.0.26300 x64`), Flutter `3.50.3` (`stable`), Dart `3.14.3`, Visual Studio Build Tools 2022 (`17.14.46`), Google Chrome `158.0.8127.108`  
**Installed Plugins Verified:** `flutter` (`v1.0.7`, BSD-3-Clause), `chrome-devtools-plugin` (`v1.14.0`, Apache-2.0)

---

## Executive Summary & Architecture Recommendation

Phase 01 validated the core technical risks across isolated harnesses in `poc/poc_harness/` and `poc/encryption_poc/`.

- **Recommended Architecture:** Approve **Flutter `3.50.3` + Dart `3.14.3` Modular Monolith** with strict 4-layer dependency inversion (`presentation` → `application` → `domain` ← `infrastructure`), enforcing pure-Dart `domain` (zero `flutter`, `dart:io`, `dart:ffi`, or `drift` imports) and conditional platform connectors (`if (dart.library.io)` vs `if (dart.library.js_interop)`).
- **Critical Discoveries From Actual Execution:**
  1. **Legacy SQLite/SQLCipher Flutter plugins are EOL:** `sqlite3_flutter_libs` (`0.6.0+eol`) and `sqlcipher_flutter_libs` (`0.7.0+eol`) are deprecated. `package:sqlite3` (`3.9.3`) uses **Dart Native Assets Build Hooks** with first-class `source: sqlite3mc` (**SQLite3MultipleCiphers**, SQLite `3.54.1`, `chacha20` cipher).
  2. **SQLite WAL Concurrency Ordering Bug Caught:** Setting `PRAGMA journal_mode = WAL;` before `PRAGMA busy_timeout = 5000;` caused immediate `SqliteException(261): database is locked` under concurrent isolate opens. Moving `busy_timeout` first and checking `PRAGMA journal_mode` conditionally eliminated the lock failure.
  3. **Web/FFI Isolation Required:** Importing `package:drift/native.dart` in shared files breaks Web `dart2js`/`Wasm` compilation (`dart:ffi` unavailable). Keeping `Poc01Database` schema files pure Drift (no `dart:io`/`native.dart`) achieved `Wasm dry run succeeded`.
  4. **Flutter Web Offline Service Worker Is a Stub:** Flutter `3.50.3`'s default `build/web/flutter_service_worker.js` only unregisters itself (`self.registration.unregister()`), and `flutter_bootstrap.js` fetches CanvasKit from `gstatic.com` unless configured locally. An **explicit custom Service Worker (`offline_sw.js`) + `canvasKitBaseUrl: 'canvaskit/'`** is mandatory for offline Web/PWA operation.
  5. **`timezone` UTC Caveat Caught:** `tz.getLocation('UTC')` throws in `package:timezone` `latest.dart`; domain resolvers must map `'UTC'`/`'Etc/UTC'` to `tz.UTC`.
  6. **Windows Plugin & Notification Constraints Caught:** Flutter C++ plugins (`flutter_secure_storage_windows`, `flutter_local_notifications_windows`, `path_provider_windows`) require **Windows Developer Mode** for symlinks (`flutter build windows` failed locally with exit code `1`). Additionally, `flutter_local_notifications_windows` (`4.0.1`) lacks repeating notification APIs and requires **MSIX package identity** for `cancel()`/`getActiveNotifications()`.

---

## Detailed PoC Results

### POC-01 — Native Database (Drift + SQLite) (`PASS`)

- **Question:** Can Drift + SQLite enforce foreign keys, atomic transactions, concurrent isolate access, rebuildable FTS5 search, multi-version migrations with pre-migration backup recovery, and fast realistic-dataset queries on Windows x64?
- **Implementation:** `poc/poc_harness/lib/poc01_db.dart`, `poc/poc_harness/lib/poc01_native_executor.dart`, `poc/poc_harness/test/poc01_native_db_test.dart` (`drift: 2.36.0`, `sqlite3: 3.9.3`).
- **Reproduction:** `cd poc/poc_harness; flutter test -r expanded test/poc01_native_db_test.dart`
- **Actual Result:** **6/6 tests passed** (`insert_5100_rows=190ms`, `indexed_query_and_fts=2ms`, `db_bytes=491520`, `backup_bytes=483328` via `VACUUM INTO`).
  - Orphan FK insert rejected with `SqliteException`.
  - Mid-transaction exception rolled back all writes.
  - Deleting an `Activity` cascaded `NoteActivityLinks` while preserving independent `Notes`.
  - Two concurrent `Isolate.run` writers (50 rows each = 100 rows) succeeded once `PRAGMA busy_timeout = 5000;` preceded `PRAGMA journal_mode = WAL;`.
  - `v1 -> v3` migration failed cleanly under simulated error, restored from pre-migration backup copy, and completed upgrade cleanly.
- **Limitations & Risks:** Multi-process access beyond app isolates should still avoid multiple uncoordinated writers; app runtime should serialize writes through one `DriftIsolate` (`shareAcrossIsolates: true`).

---

### POC-02 — Web Database & Durable Storage (`PASS` — quota exhaustion simulated)

- **Question:** Which browser storage engine does Drift select in Chrome, is it durable across reloads and multi-tab use, and can we detect/warn against volatile `inMemory` fallback?
- **Implementation:** `poc/poc_harness/lib/poc02_connection_web.dart`, `poc/poc_harness/lib/main.dart`, `poc/poc_harness/web/drift_worker.js` (`359,033` bytes), `poc/poc_harness/web/sqlite3.wasm` (`758,836` bytes), `poc/poc_harness/tool/verify_chrome_poc.dart`.
- **Reproduction:** Build with `flutter build web --release`, serve `build/web` on `127.0.0.1:8787`, run `dart run tool/verify_chrome_poc.dart` against headless Chrome `158.0.8127.108`.
- **Actual Result:**
  - `WasmDatabase.open` selected **`opfsLocks`** (`Durable: true`, `Missing Features: dedicatedWorkersInSharedWorkers`, `Persisted Permission: false`, `Quota: 10,749,525,647 bytes`, `Usage: 12,107,407 bytes`). OPFS directory `drift_db` confirmed via `navigator.storage.getDirectory()`.
  - Added 2 rows → reloaded page → `Persisted Activities (2)` retained (`POC02_RELOAD_PERSISTENCE=PASS`).
  - **Multi-Tab:** Tab 2 loaded 2 rows, wrote row #3 (`Persisted Activities (3)`), and Tab 1 saw all 3 rows both on live `Reload Rows` query (`POC02_MULTITAB_TAB1_LIVE_QUERY_SEES_3=true`) and after full page reload (`POC02_MULTITAB_TAB1_AFTER_RELOAD_SEES_3=true`).
  - **Fallback Warning:** Non-durable `inMemory` warning banner (`Semantics(liveRegion: true)`) + JSON recovery export tested and verified (`POC02_FALLBACK_WARNING_AND_EXPORT=PASS`).
  - **Console Errors:** `[]` (zero warnings/errors across both tabs).
- **Limitations & Risks:**
  - `Persisted Permission: false` means browser eviction is still possible under severe OS disk pressure unless `navigator.storage.persist()` is requested and granted.
  - Real 10.75 GB quota exhaustion was not physically filled; fallback UI was tested via explicit simulation toggle.
  - Note: `verify_chrome_poc.dart` ran directly against Chrome CDP because the `chrome_devtools` MCP server tools were unavailable in this session's toolset.

---

### POC-03 — Encryption & Key Management (`PARTIAL`)

- **Question:** Does `SQLite3MultipleCiphers` work on Windows via `package:sqlite3`, reject wrong keys, rotate keys, and support AEAD backup encryption; and how does OS credential storage / Web Crypto compare?
- **Implementation:** `poc/encryption_poc/pubspec.yaml` (`hooks.user_defines.sqlite3.source: sqlite3mc`), `poc/encryption_poc/lib/encryption_poc.dart`, `poc/encryption_poc/test/poc03_encryption_test.dart` (`cryptography: 2.9.0`, `crypto: 3.0.8`).
- **Reproduction:** `cd poc/encryption_poc; dart test -r expanded`
- **Actual Result:** **2/2 tests passed.**
  - `PRAGMA cipher` returned `chacha20` on SQLite `3.54.1` (confirming active `SQLite3MultipleCiphers`, not unencrypted fallback).
  - Raw DB file header confirmed non-plaintext (`!= "SQLite format 3"`).
  - Wrong key threw `SqliteException`; `PRAGMA rekey` rotated keys cleanly and invalidated old key.
  - Backup envelope (`PBKDF2-HMAC-SHA256`, `210,000` iterations + `AES-256-GCM` + `plaintextSha256`) passed round-trip and rejected wrong passphrases and 1-byte tampered ciphertexts.
- **Blocked / Unverified Portion (`PARTIAL`):**
  - `flutter_secure_storage` (`11.2.0` / `flutter_secure_storage_windows` `4.2.2`, BSD-3-Clause) was verified by source inspection (`wincred.h` + `bcrypt.h` Windows Credential Manager), **not** executed in a compiled Windows `.exe` because Windows Developer Mode is disabled (`flutter build windows` with plugins failed due to symlink requirement).
- **Native vs Web Security Boundary:** Native provides encrypted-at-rest SQLite (`sqlite3mc`) + OS credential storage; Web relies on browser origin sandboxing (`OPFS`/`IndexedDB`) and Web Crypto (`flutter_secure_storage_web`), which does **not** defend against local OS/profile access or same-origin XSS. Never claim equivalent at-rest encryption on Web.

---

### POC-04 — Timezones & RFC 5545 Recurrence (`PASS`)

- **Question:** Can a pure-Dart engine evaluate daily/weekday/weekly/monthly/Nth-weekday rules, exceptions, overrides, series splits, IANA DST gaps/folds, and travel invariance deterministically?
- **Implementation:** `poc/poc_harness/lib/poc04_recurrence.dart`, `poc/poc_harness/test/poc04_recurrence_test.dart` (`timezone: 0.11.2`, BSD-2-Clause).
- **Reproduction:** `cd poc/poc_harness; flutter test -r expanded test/poc04_recurrence_test.dart`
- **Actual Result:** **3/3 tests passed.**
  - Verified biweekly `MO/WE`, monthly `-1FR` (last Friday), monthly day `31` (cleanly skips Feb without drifting).
  - Verified `America/New_York` 2026-03-08 02:30 spring-forward gap (`skippedGapShiftedForward` → `03:30 EDT` / `07:30Z`) and 2026-11-01 01:30 fall-back fold (`ambiguousFoldFirstOffset` → `05:30Z`).
  - Verified `EXDATE`, single-occurrence override, and series split preserving historical `CompletedOccurrenceRecord`.
  - Caught & fixed `tz.getLocation('UTC')` failure via `resolveIanaLocation`.

---

### POC-05 — Focus Session Recovery (`PASS`)

- **Question:** Can persisted timestamped `FocusSegment` records recover cleanly from process termination and clock jumps without inflating verified active time?
- **Implementation:** `poc/poc_harness/lib/poc05_focus.dart`, `poc/poc_harness/test/poc05_focus_test.dart`.
- **Reproduction:** `cd poc/poc_harness; flutter test -r expanded test/poc05_focus_test.dart`
- **Actual Result:** **3/3 tests passed.**
  - Rejected duplicate active session starts and invalid transitions (`completed -> paused/cancel`, `active -> resume`).
  - Simulated crash with 12m active + 2h48m gap: transitioned to `needsRecovery`, kept `verifiedActiveDuration = 12m`, isolated `uncertainDuration = 2h48m`, and kept verified time at `12m` when discarded.
  - Detected forward wall-clock jump vs monotonic delta (`wall_vs_monotonic_clock_mismatch`) and backward clock jump (`clock_jumped_backward`).

---

### POC-06 — Offline Web Shell & PWA Cache (`PASS`)

- **Question:** Does the compiled Flutter Web app boot completely offline in Chrome and read persisted Drift data?
- **Implementation:** `poc/poc_harness/web/offline_sw.js`, `poc/poc_harness/web/flutter_bootstrap.js` (`canvasKitBaseUrl: 'canvaskit/'`), `poc/poc_harness/web/index.html`, `poc/poc_harness/tool/serve_web.dart`.
- **Reproduction:** `flutter build web --release` + `dart run tool/verify_chrome_poc.dart`.
- **Actual Result:**
  - `offline_sw.js` registered and active; `CacheStorage` `alt-poc-shell-v1` cached all 18 required app-shell, CanvasKit, `sqlite3.wasm`, and `drift_worker.js` files.
  - Under CDP `Network.emulateNetworkConditions(offline: true)`, `Page.reload` booted the app offline and rendered all 3 persisted OPFS activities (`POC06_OFFLINE_RELOAD=PASS`).
- **Risks:** Service-worker cache versioning (`CACHE_VERSION`) must be tied to build hashes in production to prevent stale mixed-version chunks during interrupted updates.

---

### POC-07 — Notifications & Lifecycle (`PARTIAL`)

- **Question:** Can reminders handle permission denial, quiet hours, deduplication, cancellation, and missed-signal tracking without treating delivery as completion?
- **Implementation:** `poc/poc_harness/lib/poc07_notifications.dart`, `poc/poc_harness/test/poc07_notifications_test.dart`, plus source audit of `flutter_local_notifications` (`23.0.4`) / `flutter_local_notifications_windows` (`4.0.1`).
- **Reproduction:** `cd poc/poc_harness; flutter test -r expanded test/poc07_notifications_test.dart`
- **Actual Result:** **2/2 unit tests passed** (permission denied graceful skip, overnight quiet hours `22:00–07:00` deferral, deduplication, cancellation, missed evaluation, `impliesEntityCompletion == false`).
- **Blocked / Unverified Portion (`PARTIAL`):** Live OS toast delivery via `flutter_local_notifications_windows` was **not** executed due to Windows Developer Mode symlink block on plugin builds; source audit confirmed repeating notifications throw `UnsupportedError` on Windows and `cancel()`/`getActiveNotifications()` require MSIX package identity.

---

## Criteria Status Summary

| Status | Items |
|---|---|
| **PASS** | `POC-01` (Native Drift/SQLite + FTS5 + migrations + 5,100-row benchmark), `POC-02` (Web `opfsLocks` reload + multi-tab + fallback warning), `POC-04` (Timezones/DST/RFC 5545), `POC-05` (Focus crash & clock recovery), `POC-06` (Explicit SW + offline Chrome boot) |
| **PARTIAL** | `POC-03` (`sqlite3mc` + backup AEAD passed; `flutter_secure_storage` Windows runtime blocked by Windows Developer Mode symlinks), `POC-07` (Policy engine passed; Windows/Web live OS notification delivery unverified due to Windows Developer Mode symlinks) |
| **FAIL** | Initial attempts caught and fixed: `busy_timeout` pragma order under WAL concurrency, `dart:ffi` transitive leak into Web build, `tz.getLocation('UTC')`, and Flutter's default stub `flutter_service_worker.js` |
| **UNVERIFIED / BLOCKED** | Linux, macOS, iOS, Android, Windows ARM64 builds & runtime checks; real disk-full quota exhaustion in Chrome; plugin-enabled Windows `.exe` runtime (`Developer Mode` required) |

---

## Viable Alternatives Comparison

1. **Flutter vs Tauri/Web-first:** Flutter validated single-codebase native (`Windows x64`) + `Wasm`-ready Web (`Wasm dry run succeeded`) + shared pure-Dart domain (`POC-04`, `POC-05`, `POC-07`) with `2ms` native SQLite/FTS queries and durable Chrome `opfsLocks` persistence. Switching frameworks is unnecessary and unjustified.
2. **SQLite Bindings (`package:sqlite3 3.9.3` hooks vs deprecated `sqlite3_flutter_libs` / `sqflite`):** `package:sqlite3` 3.x build hooks (`sqlite3` / `sqlite3mc`) replace EOL plugin binaries, provide SLSA Level 3 provenance, and support `SQLite3MultipleCiphers` natively.
3. **Web Offline Strategy (Custom SW + local CanvasKit vs Flutter default SW):** Flutter's built-in `flutter_service_worker.js` unregisters itself; custom `offline_sw.js` + local CanvasKit is required.

---

## Dependency & License Audit (PoC Packages)

| Package | Version | Publisher | License | Role |
|---|---|---|---|---|
| `drift` / `drift_flutter` / `drift_dev` | `2.36.0` / `0.3.1` | `simonbinder.eu` | MIT | Relational ORM, migrations, Web worker |
| `sqlite3` / `sqlite3_web` | `3.9.3` / `0.9.7` | `simonbinder.eu` | MIT | SQLite FFI + `sqlite3mc` hook + Wasm |
| `flutter_riverpod` | `3.5.0` | `dash-overflow.net` | MIT | State & dependency graph |
| `go_router` | `18.2.0` | `flutter.dev` | BSD-3-Clause | Declarative routing |
| `flutter_secure_storage` | `11.2.0` | `steenbakker.dev` | BSD-3-Clause | OS credential storage |
| `cryptography` / `crypto` | `2.9.0` / `3.0.8` | `dint.dev` / `dart.dev` | Apache-2.0 / BSD-3-Clause | AES-GCM, PBKDF2, SHA-256 |
| `timezone` | `0.11.2` | `tools.dart.dev` | BSD-2-Clause | IANA tzdb & DST rules |
| `flutter_local_notifications` | `23.0.4` | `dexterx.dev` | BSD-3-Clause | Best-effort OS notifications |
| `uuid` / `path` / `path_provider` | `4.7.0` / `1.9.1` / `2.1.6` | `yuli.dev` / `dart.dev` / `flutter.dev` | MIT / BSD-3-Clause | UUIDs & filesystem paths |

All audited packages use permissive OSI-approved licenses compatible with Apache-2.0, with zero analytics or tracking SDKs.

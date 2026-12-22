# Performance Benchmarks & Release Budgets

**Date:** 2026-12-22  
**Application Version:** `1.0.0+1` (`Flutter 3.50.3`, `Dart 3.14.3`, Schema `v12`)  
**Host Hardware / OS Baseline:** Windows 11 x64, VS 2022 Build Tools `17.14.46`, Chrome `159` (`--headless=new`)  
**Reproducible Scale Test:** `test/performance/phase14_performance_benchmark_test.dart` (~3,075 domain records across 14 modules on real disk WAL SQLite)

---

## 1. Release Performance Budgets

| Category | Metric | Hard Release Gate | Target Budget | Measured Phase 14C Status |
|---|---|---|---|---|
| **Reliability & Integrity** | Data corruption / orphan FK rows after migration or restore | `0` violations (`integrity_check=ok`, `foreign_key_check=0`) | `0` | `PASS` |
| **Native DB Open** | Cold / Warm file-backed SQLite WAL open | `<= 2,000 ms` | Cold `<= 500 ms` / Warm `<= 25 ms` | `282 ms` / `3 ms` (`PASS`) |
| **Startup** | Cold `StorageBootstrapNotifier.initialize()` (empty vs ~3,075 rows) | `<= 2,000 ms` | `<= 600 ms` | `234 ms` / `471 ms` (`PASS`) |
| **Startup (AI Off)** | Optional AI initialization cost when `assistantEnabled == false` | Zero model / network init during boot | Zero eager AI DB scan | `0` (`createAiAssistantService` lazy on `/settings/assistant`) (`PASS`) |
| **Query / Search** | FTS5 exact needle / cross-module prefix search (~3,075 rows) | `<= 2,000 ms` | `<= 200 ms` | `67 ms` / `54 ms` (`PASS`) |
| **Analytics** | Cold `UnifiedAnalyticsEngine.compute` / Warm cache hit | `<= 2,000 ms` / `<= 50 ms` | `<= 200 ms` / `<= 5 ms` | `88 ms` / `0 ms` (`PASS`) |
| **Calendar** | `CalendarReminderService.projectRange` (31 days + rules) | `<= 1,000 ms` | `<= 250 ms` | `119 ms` (`PASS`) |
| **Backup & Recovery** | Full JSON bundle / Verify / `AES-256-GCM` Encrypt / Full Restore | `<= 10,000 ms` | Plain `<= 500 ms`, Enc/Restore `<= 2,500 ms` | `229 ms` / `108 ms` / `1,259 ms` / `1,425 ms` (`PASS`) |
| **Migration** | `v11 -> v12` upgrade timing | `<= 2,000 ms` | `<= 100 ms` | `13 ms` (`PASS`) |
| **Windows Memory** | Extracted Release `.exe` idle launch Working Set | `<= 300 MB` WS | `<= 150 MB` WS | `102.27–125.91 MB` WS (`PASS`) |
| **Web Runtime** | Chrome `159` CDP (`domInteractive`, `loadEventEnd`, SW cache, offline reload) | `0` console errors, `0` CSP violations, SW active >= 25 entries | `domInteractive <= 500 ms`, `loadEventEnd <= 1,500 ms` | `155 ms` / `413 ms`, `alt-app-shell-v4` `31` entries, `0` errors (`PASS`) |
| **Package Footprint** | Windows portable `.zip` / Web PWA `.zip` | Informational | Informational (`<= 30 MB` compressed) | `14.65 MB` Win ZIP (`35.19 MB` unpacked) / `14.91 MB` Web ZIP (`45.15 MB` unpacked incl. Wasm/symbols) |

---

## 2. Measured Before vs After Phase 14C Comparison

### Benchmark Workload (~3,075 seeded records + 250 automation logs)
Seed breakdown: 30 activities, 1,000 occurrences, 600 completion events, 50 learning items, 300 learning sessions, 25 goals, 25 projects, 500 tasks, 100 calendar events, 150 reminders, 200 focus sessions, 200 notes/journal entries, 1 automation rule + 250 execution attempts.

| Metric | Phase 14A Baseline | Phase 14C Post-Fix | Verified Delta / Cause |
|---|---|---|---|
| **Cold WAL Open (`coldOpenMs`)** | `344 ms` | `282 ms` | `-18.0%` (`PRAGMA synchronous = NORMAL` + `temp_store = MEMORY`) |
| **Empty Boot (`emptyBootMs`)** | `312 ms` | `234 ms` | `-25.0%` (WAL pragmas + deferred auto-backup/rule check until metrics ready) |
| **SQLite File Size (`sqliteKB`)** | `1,864.0 KB` | `1,836.0 KB` | Bounded retention pruned 250 -> 100 automation execution logs/rule |
| **Full Backup Size (`backupBytes`)** | `1,723,561 B` | `1,651,221 B` | `-4.2%` smaller export payload due to bounded execution history |
| **Web SW Offline Cache (`offline_sw.js`)** | **`alt-app-shell-v3`: `0` cached, `regCount=0` (BROKEN 404)** | **`alt-app-shell-v4`: `31` cached, `regCount=1`, offline reload `21` labels** | **Fixed font precache path (`./assets/assets/fonts/roboto-*.ttf`) & `updateViaCache: 'none'`** |
| **Seeded Dashboard Refresh (`seededRefreshMs`)** | `262 ms` | `271 ms` | Unchanged (within single-digit ms noise because SQLite serializes single-connection reads); stays well inside `<= 1,000 ms` budget |
| **Dart Test VM RSS (`rssStart -> rssEnd`)** | `197.3 -> 278.6 MB` | `197.1 -> 287.2 MB` | Informative host test VM peak across seeding + 210k PBKDF2 + full restore |

---

## 3. Web Asset Breakdown (`build/web` Top Files)

- `canvaskit/canvaskit.wasm`: `7,315,452` bytes
- `main.dart.js`: `5,886,112` bytes
- `canvaskit/chromium/canvaskit.wasm`: `5,463,539` bytes
- `sqlite3.wasm`: `758,836` bytes
- `drift_worker.js`: `359,033` bytes
- Bundled local `Roboto` TTFs (`4` weights): `688,432` bytes total (`assets/assets/fonts/`)
- Note: Initial live page load in Chrome `159` transferred `11,892 KB` across `16` fetched resources (`domInteractive = 155 ms`, `loadEventEnd = 413 ms`).

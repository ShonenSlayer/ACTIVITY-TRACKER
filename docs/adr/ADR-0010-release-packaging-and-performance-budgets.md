# ADR-0010: Release Packaging Strategy, Performance Budgets, and CI/Web Update Policy

- **Status:** Accepted
- **Date:** 2026-12-22
- **Phase:** Phase 14 — Platform Optimization & Release

## Context

Completing Phases 00–13 delivered all core product modules, security hardening (`Phase 12`), and optional AI/automation (`Phase 13`) on schema `v12` (`59` tables + `notes_fts`). Preparing an honest, reproducible `v1.0.0+1` release on the verified host environment requires addressing four real constraints observed during Phase 14 engineering:

1. **Windows Packaging Toolchain & Code Signing:** This Windows 11 x64 host has Visual Studio 2022 Build Tools (`17.14.46`) + Windows SDK (`10.0.26100.0`), but does **not** have Inno Setup (`iscc.exe`), WiX (`candle.exe`), a commercial Authenticode code-signing certificate (`signtool.exe`), or Windows Developer Mode enabled (`AppModelUnlock` absent).
2. **Web PWA Service Worker Precache Drift (Measured Defect):** Headless Chrome `159` CDP inspection of `alt-app-shell-v3` recorded `regCount=0, cacheCounts={"alt-app-shell-v3":0}` because `web/offline_sw.js` listed `'./assets/fonts/roboto-*.ttf'` instead of Flutter's emitted `'./assets/assets/fonts/roboto-*.ttf'`.
3. **Unbounded Log Accumulation & Sequential Read Latencies:** `DriftAiAutomationRepository` defined `maxPersistedConversations = 25` and `maxPersistedExecutionsPerRule = 100` constants without enforcing pruning on inserts, and `AnalyticsService` / `StorageBootstrapNotifier._loadMetrics` awaited 15–24 repository queries sequentially.
4. **Release Performance Budgets:** Clear, non-flaky, repeatable release budgets are needed so regression gates distinguish hard failures from host/VM variance.

## Decisions

1. **Reproducible Portable Packaging + SHA-256 Verification (`scripts/package_release.ps1`):**
   - Package Windows x64 as a self-contained portable `.zip` (`activity_learning_tracker-v1.0.0+1-windows-x64-portable.zip`) containing the compiled Release `.exe`, `flutter_windows.dll`, `sqlite3mc.dll`, `data/` runtime assets, `LICENSE`, `THIRD_PARTY_NOTICES.md`, `RELEASE_NOTES.md`, and `docs/user/USER_GUIDE.md`, plus `activity_learning_tracker-v1.0.0+1-web-pwa.zip` for static Web/PWA hosting.
   - Publish lowercase SHA-256 digests in `dist/SHA256SUMS.txt` and document explicitly that builds are **unsigned** (`Authenticode: Not Signed`) until a release signing certificate is provisioned.
   - Enforce extracting and launching the portable `.zip` into an isolated clean directory as a release verification step.
2. **Explicit Web Service Worker Repair & Cache-Busting Update Flow (`alt-app-shell-v4`):**
   - Fix `web/offline_sw.js` precache URLs to match verified `build/web` paths (`./assets/assets/fonts/roboto-*.ttf`, `./icons/Icon-maskable-*.png`), bump `CACHE_VERSION` to `'alt-app-shell-v4'`, add quota-safe `.catch(() => {})` around dynamic cache puts, return clean `503` responses on uncached offline fetches, and register via `offline_sw.js` with `{ updateViaCache: 'none' }` + `reg.update()`.
   - Preserve schema forward-compatibility guarantees (`v1 -> v12`, pre-upgrade `VACUUM INTO` snapshot rollback) and refuse unknown future schemas cleanly on backup/restore rather than risking mixed-version corruption.
3. **Targeted Low-Risk Optimizations Without Schema Bump:**
   - Keep schema at **`v12`** (all Phase 12–13 indexes already present; no schema bump needed).
   - Add `PRAGMA synchronous = NORMAL; PRAGMA temp_store = MEMORY;` alongside existing `PRAGMA journal_mode = WAL` and `PRAGMA foreign_keys = ON` in `db_connection_native.dart`.
   - Batch independent read queries with Dart `(f1, ..., fN).wait` in `AnalyticsService.computeReport` and `StorageBootstrapNotifier._loadMetrics`, and defer non-critical background auto-backup/automation checks until initial metrics are ready.
   - Enforce bounded retention (`<= 25` AI conversations, `<= 100` executions per rule) automatically in `DriftAiAutomationRepository` plus explicit `pruneRetentionLimits()`.
4. **Tiered CI & Release Budgets (`.github/workflows/ci.yml` + `PERFORMANCE_BENCHMARKS.md`):**
   - Extend `.github/workflows/ci.yml` with both `analyze-test-web` (`ubuntu-latest`) and `windows-release` (`windows-latest`), keeping `permissions: contents: read` and honest separation of CI-deferred scanners (`gitleaks`, `osv-scanner`) from locally verified checks.
   - Define **Hard Release Gates** (corruption/data-loss = 0, startup/search/analytics < 2,000 ms at ~3,000 records, 0 console/CSP errors on Web, `PRAGMA integrity_check = ok` & `foreign_key_check = 0`) separately from **Target / Informational** metrics (`coldOpen <= 350 ms`, `analyticsWarm <= 5 ms`, Windows idle `WS <= 110 MB`).

## Consequences

- Windows portable distribution works cleanly without Dev Mode, Inno Setup, or paid certificates, while transparently disclosing unsigned SmartScreen expectations and MSI installer deferral.
- Offline Web/PWA reloading now caches the full Flutter shell cleanly under `alt-app-shell-v4`, verified via Chrome `159` CDP (`regCount >= 1`, `activeState=activated`) and simulated offline reload.
- AI/automation history growth is deterministically bounded across months of local usage without deleting active rules or user-owned core data.

# ADR-0006: Timezones, Recurrence, Explicit Offline Web Service Worker, and Best-Effort Notifications

- **Date:** 2026-12-13
- **Status:** Accepted
- **Evidence:** `POC-04`, `POC-05`, `POC-06`, `POC-07` in [docs/testing/PHASE_01_POC_REPORT.md](../testing/PHASE_01_POC_REPORT.md)

## Decision

1. **Time & Recurrence:** Use `package:timezone` (`^0.11.2`) behind a domain resolver that explicitly maps `'UTC'` / `'Etc/UTC'` to `tz.UTC`. Store UTC instants + IANA timezone identifiers + RFC 5545 rules; represent date-only fields as `LocalDate` (`YYYY-MM-DD`). Handle DST gaps/folds explicitly and preserve historical completions when splitting or overriding series.
2. **Focus Session Integrity:** Persist timestamped `FocusSegment` rows; recover unclosed sessions as `needsRecovery` with an explicit `uncertainGap` segment and flag wall-vs-monotonic clock mismatches so unverified intervals never inflate verified active time.
3. **Offline Web / PWA:** Do not rely on Flutter's deprecated/unregistering `flutter_service_worker.js`. Ship an explicit versioned Service Worker (`offline_sw.js`) pre-caching the app shell, `sqlite3.wasm`, and `drift_worker.js`, combined with local CanvasKit (`canvasKitBaseUrl: 'canvaskit/'`) so zero external CDN fetches are needed offline.
4. **Notifications:** Treat OS notifications as strictly best-effort signals, never canonical completion state. Use a pure-Dart policy engine for permission denial fallback, quiet hours, deduplication, and missed-reminder tracking; target MSIX packaging for Windows release builds so `cancel()`/`getActiveNotifications()` operate reliably.

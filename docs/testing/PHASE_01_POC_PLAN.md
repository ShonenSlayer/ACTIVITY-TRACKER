# Phase 01 — Technical Proof-of-Concept Plan

**Status:** Prepared (ready to execute once Phase 00 Windows desktop build verification finishes).
**Rule:** Do not permanently lock Flutter, Drift, encryption, or notification packages until each isolated experiment records reproduction steps, actual observed results, limitations, and ADRs.

## PoC Experiments & Validation Gates

| PoC ID | Area | What Must Be Demonstrated in Isolation | Pass Criteria | Target Environment |
|---|---|---|---|---|
| **POC-01** | Native Database (Drift + SQLite) | `PRAGMA foreign_keys = ON`, explicit transactions & rollback, WAL locking & concurrent reads/writes, indexed FTS search, clean close/reopen, multi-version migration (`v1 -> v2 -> v3`) + pre-migration backup | Zero orphaned FK rows, zero corruption under simulated interruption, verified migration path | Windows x64 |
| **POC-02** | Web Database & Storage Durability | Exact Drift browser storage mechanism (`drift_wasm` / OPFS / IndexedDB), multi-tab locking/coordination, offline persistence across reload, storage quota exhaustion handling | Durable persistence across reload; no silent fallback to volatile in-memory storage; clear user warning + export/recovery trigger when durable storage is unavailable | Chrome (via Chrome DevTools MCP) |
| **POC-03** | Encryption & Key Management | Evaluate native encrypted SQLite (`SQLite3MultipleCiphers` / `sqlcipher_flutter_libs` compatibility on Windows + license check), OS credential storage (`flutter_secure_storage` / Windows Credential Manager), wrong-key handling, key rotation, encrypted backup AEAD + KDF, and separate Web Crypto / origin-sandboxed threat model | Verified native open/wrong-key rejection/rotation + honest documented security boundaries for native vs web | Windows x64 + Chrome |
| **POC-04** | Timezones & RFC 5545 Recurrence | Pure-Dart domain engine for daily, weekdays, weekly intervals, monthly dates, monthly weekday patterns, exceptions/overrides, single vs future vs series edits, IANA DST spring-forward gaps & fall-back folds, travel timezone shifts, date-only values | All DST gap/fold/travel/series-preservation unit tests pass deterministically | Pure Dart (`dart test`) |
| **POC-05** | Focus Session Recovery | Timestamped `FocusSegment` persistence across forced termination/restart, pause/resume, duplicate-start rejection, wall-clock jump detection (`uncertain` interval flagging instead of silent active-time inflation) | Interrupted session recovers cleanly without inflating unverified active time | Windows x64 + Unit tests |
| **POC-06** | Offline Web Shell & PWA Cache | Offline startup, asset caching, service-worker cache invalidation/update flow, interrupted update recovery | App boots offline in Chrome (`Network -> Offline` via Chrome DevTools) and persists local data | Chrome + `flutter build web` |
| **POC-07** | Notifications & Lifecycle | Permission states, scheduling, rescheduling, cancellation, quiet hours, timezone changes, missed-reminder handling without treating delivery as completion | Graceful fallback when permission denied; accurate scheduling/quiet-hours behavior | Windows x64 / Web |

## Evidence Output

Each PoC records: Requirement, Platform, Test Environment, Implementation, Actual Result, Reproduction Steps, Evidence, Limitation, Risk, and Recommended Solution in `docs/testing/PHASE_01_POC_REPORT.md` plus locking ADRs (`ADR-0004+`).

# ADR-0016: Crash-Recoverable ActivitySession Lifecycle & Audit Model

**Status:** Accepted (`Phase 28 — Batch B03`, `REQ-ACT-08`)  
**Date:** 2026-12-24  
**Database Schema:** `v15` (`68` relational tables + `notes_fts`)

---

## Context

Prior to Phase 28 (`v14`), `activity_sessions` only persisted `(id, activity_id, started_at_utc_ms, ended_at_utc_ms, notes_snapshot)`. If an activity timer was running during an application crash, power loss, OS kill, or browser close:

1. Restarting left an open row indistinguishable from a currently running timer.
2. Elapsed wall time between crash and restart risked silently inflating verified tracked duration.
3. Pause/resume states, periodic heartbeats, planned duration targets, timezone/DST context, parent-activity snapshots, recovery resolutions, and audited duration overrides had no durable state or audit tables.

Focus (`focus_sessions`) and Learning (`learning_sessions`) already modeled crash recovery, creating a parity gap for Activities & Habits (`REQ-ACT-08`).

---

## Decision

Upgrade `ActivitySession` (`lib/domain/entities/activity.dart`) and Drift schema **`v15`** (`lib/infrastructure/database/app_database.dart`) with a pure-Dart state machine, fail-safe recovery invariants, and append-only audit tables:

1. **Separated Duration Accounting:**
   - **Planned Duration:** `plannedDurationMinutes` (immutable session target hint).
   - **Elapsed Wall Span:** `endedAtUtc ?? nowUtc` minus `startedAtUtc` (clamped non-negative).
   - **Verified Active Duration:** `accumulatedActiveSeconds` + currently open active segment since `lastResumedAtUtc` (or overridden by explicit `correctedActiveSeconds`).
   - **Paused Duration:** `accumulatedPausedSeconds` + currently open pause interval since `pausedAtUtc`.
   - **Uncertain Gap:** `uncertainGapSeconds` recorded explicitly when interrupted/crashed active sessions recover on startup (`startupNowUtc - checkpoint`), **never** silently promoted to `accumulatedActiveSeconds`.
   - **Manual Correction:** `correctedActiveSeconds` + mandatory `correctionReason` stored alongside immutable `ActivitySessionCorrection` rows (cancelled sessions cannot be corrected).

2. **Safe Startup Recovery & Clock-Skew Guard:**
   - `StorageBootstrapNotifier.initialize()` calls `DomainFoundationService.recoverInterruptedActivitySessionsOnStartup(bootNowUtc)` once before UI/metrics settle.
   - Only `status == active` rows are flagged `needsRecovery` (`paused` timers remain `paused`).
   - Startup recovery uses deterministic idempotency keys (`'act_recovery:${s.id}:${s.version}:$anchorMs'`) stored in `activity_session_transitions` (`UNIQUE idx_activity_session_transitions_idem`), making repeated recovery calls zero-op idempotent.
   - Backward clock regression (`nowUtc < checkpoint`) transitions cleanly to `needsRecovery` with `uncertainGapSeconds = 0` and an explicit clock-skew interruption reason.
   - Immutable parent snapshots (`titleSnapshot`, `unitSnapshot`) allow recovery UI and completion resolution even if the parent `ActivityDefinition` is later archived, trashed, or deleted.

3. **Persistence, Concurrency, Backup & Cross-Module Integration:**
   - Guarded `v14 -> v15` migration adds missing columns safely via `_addColumnIfMissing` (`PRAGMA table_info`) and deterministically backfills pre-v15 rows (`completed` vs `active`) with `PRAGMA foreign_keys = ON`.
   - Added `activity_session_transitions` and `activity_session_corrections` (`ON DELETE CASCADE` from `activity_sessions`), optimistic `version` locking in `DriftActivityRepository.saveActivitySession`, corrupted DB value clamping in `_mapSession`, and full `BackupBundleCodec` (`v15`) export/restore coverage.
   - Recovery actions (`Finish (Verified Time)`, `Resume (Discard Gap)`, `Confirm Gap & Finish`, `Correct Duration`, `Cancel Session`) are exposed coherently across **Activities & Habits**, **Focus Center**, and **Home Dashboard**.

---

## Consequences

- **Positive:** Complete crash safety and auditability for Activity/Habit timers matching or exceeding Focus Center standards without fabricating unverified duration or blocking missing/archived parents.
- **Negative / Maintenance:** Adds `2` audit tables (`activity_session_transitions`, `activity_session_corrections`) and a periodic 15-second active heartbeat write while an activity timer is running.
- **Supersedes / Relates To:** Complements `ADR-0006` (timezone/recovery invariants), `ADR-0008` (Dashboard/Shell surfacing), and `ADR-0011` (`sqlite3mc` + encrypted `.altbak.enc` compatibility).

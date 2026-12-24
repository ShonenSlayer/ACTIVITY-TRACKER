---
trigger: always_on
---

# Architecture, Offline-First & Database Migration Rules

1. **Layer Isolation (`test/unit/architecture_boundary_test.dart`):**
   - `lib/core/**` and `lib/domain/**` MUST remain 100% pure Dart — zero imports of `flutter`, `drift`, `sqlite3`, `dart:io`, `dart:ffi`, `dart:js_interop`, or `lib/infrastructure/`.
   - UI screens (`lib/features/*/`) must go through controllers and application/repository abstractions — never raw SQL or direct `Drift` queries inside widgets.
2. **Offline-First & Honest Persistence:**
   - All core workflows work offline with zero mandatory cloud accounts, paid APIs, or subscriptions.
   - Surface persistence errors explicitly (`AppSaveStatusChip`, redacted error states); never claim `Saved` before transactions commit.
   - Keep `.altbak` snapshots (`BackupRecoveryService`) strictly separate from any future multi-device sync protocol.
3. **Database Integrity & Encryption:**
   - Execute multi-entity writes inside explicit transactions with `PRAGMA foreign_keys = ON`.
   - Maintain ordered migrations (`v1 -> ... -> current`) preserving existing data, using defensive table/column checks, `VACUUM INTO` pre-migration backup capability, and `PRAGMA foreign_key_check`.
   - Never silently fall back to plaintext SQLite when native encryption is configured or required. Never log keys, passphrases, or decrypted data.
4. **Documentation Maintenance:**
   - Whenever architecture, schema, or requirement status changes, update `DATABASE_DESIGN.md`, `DECISION_LOG.md` / `UPDATED_PROJECT_DECISION_LEDGER.md`, `REQUIREMENTS_TRACEABILITY_MATRIX.csv`, `TASK_TRACKER.md`, and `CURRENT_PROJECT_STATE.md` using verified evidence only.

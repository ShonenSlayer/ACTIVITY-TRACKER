---
name: alt-drift-migration-safe
description: >-
  Use when designing, modifying, or verifying Drift database schemas, tables,
  columns, indexes, encryption setup, or versioned migrations in app_database.dart.
---

# Safe Drift Schema & Migration Workflow

## Ownership & Sequence

1. **`database-integrity-eng` designs first:** Draft new tables/columns, FK `onDelete` actions, check constraints, indexes, and exact migration steps before touching `app_database.dart`.
2. **Coordinate with `orchestrator`:** Only `orchestrator` integrates the edit into `lib/infrastructure/database/app_database.dart` and regenerates `app_database.g.dart`.

## Mandatory Implementation Steps

1. Increment `AppDatabase.schemaVersion` by `1` (`vN -> v(N+1)`).
2. In `onCreate`, call `await m.createAll();` and update `_createFtsAndIndexes()` with guarded index helpers for version `N+1`.
3. In `onUpgrade`, wrap changes inside `if (from < N + 1) { ... }`:
   - Check `await _tableExists(...)` and `await _columnExists(...)` (`_addColumnIfMissing`) before DDL statements so interrupted/partial upgrades remain idempotent.
   - Use SQLite copy-table pattern (`CREATE TABLE ..._vN+1`, `INSERT INTO ... SELECT ...`, `DROP TABLE`, `ALTER TABLE ... RENAME TO ...`) when adding FKs, tightening nullability/constraints, or altering columns.
4. Keep `beforeOpen` enforcing `PRAGMA foreign_keys = ON;`.
5. Run code generation outside pure-Dart files:
   `dart run build_runner build --delete-conflicting-outputs`
6. Ensure `BackupBundleCodec` and `DriftBackupRepository` handle any new persisted tables if user-owned, or document explicitly if local device/preference-only.

## Mandatory Verification Checklist

- [ ] Test direct upgrade from `(N) -> (N+1)` preserving existing rows.
- [ ] Test full legacy chain `v1 -> v(N+1)` (extending `test/database/drift_foundation_test.dart` or a dedicated migration test).
- [ ] Verify `PRAGMA foreign_key_check` and `PRAGMA integrity_check` return clean.
- [ ] Verify interrupted/rollback behavior using `VACUUM INTO` (`createNativePreMigrationBackup`).
- [ ] Verify `test/unit/architecture_boundary_test.dart` and `flutter analyze --fatal-infos --fatal-warnings lib test` pass.

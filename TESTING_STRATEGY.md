# Testing Strategy

Testing starts with the very first code commit and accompanies every feature and bug fix.

## 1. Test Pyramid & Scope

- **Unit Tests (`test/unit/`):** Pure Dart tests for domain entities, validation, state machines, RFC 5545 recurrence, IANA/DST calculations, unit conversions, activity/learning/planning/calendar/focus/routine/notes/analytics reconciliation, notification policy engine, ICS codec/security bounds, HTML XSS sanitization & Markdown/JSON/CSV report export/import codecs, deterministic focus/routine/unified analytics math (`FocusRoutineAnalytics` reuse, timezone boundaries, zero double-counting), and import parsers (`architecture_boundary_test.dart`, `domain_foundation_test.dart`, `activity_reconciliation_test.dart`, `learning_reconciliation_test.dart`, `planning_reconciliation_test.dart`, `calendar_reminder_test.dart`, `focus_routines_test.dart`, `notes_journal_test.dart`, `dashboard_search_analytics_test.dart`).
- **Database & Repository Tests (`test/database/`):** Foreign-key enforcement, transaction atomicity/rollback, multi-version schema migrations (`v1 -> v10`, `v3 -> v10`, `v4 -> v10`, `v5 -> v10`, `v6 -> v10`, `v7 -> v10`, `v8 -> v10`, `v9 -> v10`), interrupted migration recovery, FTS search index rebuilds & backfills, optimistic concurrency versions, SHA-256 native attachment verification, persisted dashboard preferences, and 500-record synthetic dataset benchmarks (`drift_foundation_test.dart`, `calendar_reminder_test.dart`, `focus_routines_test.dart`, `notes_journal_test.dart`, `dashboard_search_analytics_test.dart`).
- **Widget & Accessibility Tests (`test/widget/`):** Quick/advanced forms, error retention, loading/empty/error/offline states, persisted dashboard widget customization across restart, Global Search workflows & Trash isolation, Analytics chart-to-table toggles & export preview, responsive breakpoints, keyboard navigation, and `Semantics`/WCAG `meetsGuideline` verification (`widget_test.dart`, `app_shell_design_system_test.dart`, `activity_tracker_workflow_test.dart`, `learning_center_workflow_test.dart`, `planning_workflow_test.dart`, `calendar_reminders_workflow_test.dart`, `focus_routines_workflow_test.dart`, `notes_journal_workflow_test.dart`, `dashboard_search_analytics_workflow_test.dart`).
- **Integration Tests (`integration_test/`):** End-to-end user journeys:
  1. Create activity -> schedule -> complete -> correct -> inspect analytics reconciliation
  2. Create course/lesson -> study -> pause/kill -> recover -> complete -> inspect learning progress
  3. Create goal -> milestone -> project -> tasks -> complete -> verify goal evidence
  4. Modify single occurrence of recurring series without corrupting past history
  5. Link note -> archive/delete linked entity -> verify note remains intact
  6. Backup -> checksum verify -> restore -> compare canonical records
- **Failure & Chaos Tests:** Process termination mid-session, storage quota exhaustion, corrupted ZIP/JSON/ICS imports, interrupted migrations/backups, duplicate submissions, clock jumps, and denied permissions.

## 2. Coverage & Quality Gates

- Prioritize 100% behavioral coverage of domain invariants, data integrity, recurrence/time, migrations, backup/restore, and security boundaries over vanity percentages.
- Every CI run executes `dart format`, `flutter analyze`, and `flutter test`.
- Platform support is tracked explicitly in [docs/testing/TEST_MATRIX.md](docs/testing/TEST_MATRIX.md) and never inferred from compilation alone.

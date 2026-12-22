# Project Rules for Engineering Agents

1. **Source of Truth:** Follow [MASTER_SPECIFICATION.md](../../MASTER_SPECIFICATION.md) and [ARCHITECTURE.md](../../ARCHITECTURE.md). Never silently weaken requirements.
2. **Evidence Over Claims:** Never mark a task `PASS` without running the actual tool/test and inspecting its output. Never fabricate test results, security scans, or platform support.
3. **Layer Boundaries:**
   - `lib/domain/` must remain pure Dart with zero imports of `flutter`, `drift`, `sqlite3`, or `lib/infrastructure/`.
   - `lib/features/*/presentation/` must never run raw database queries.
4. **Data Integrity First:** Use explicit transactions for multi-table writes, enable foreign keys on every SQLite connection, never use untyped polymorphic FK columns, and never rewrite historical runs/completions when templates change.
5. **Privacy & Security:**
   - Zero analytics, ad, or telemetry SDKs.
   - Never log credentials, tokens, keys, notes, journals, or attachment content.
   - AI features remain off by default and require explicit permission and preview before modifying data.
   - Validate all imports and attachments against path traversal, oversized payloads, and invalid schemas.
6. **Configurable Identity:** Never hardcode `Everpath` or an unapproved brand string throughout UI or persistence code; use `AppIdentityConfig`.
7. **Independent Review:** An implementing agent must not self-approve security-critical or schema-critical milestones; require an independent verification pass.
8. **State Maintenance:** Update [TASK_TRACKER.md](../../TASK_TRACKER.md), [DECISION_LOG.md](../../DECISION_LOG.md), and [CURRENT_PROJECT_STATE.md](../../CURRENT_PROJECT_STATE.md) at every milestone boundary.

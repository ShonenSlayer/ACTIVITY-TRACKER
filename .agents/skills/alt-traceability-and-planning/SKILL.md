---
name: alt-traceability-and-planning
description: >-
  Use when decomposing roadmap batches (B01-B10), mapping requirements in
  REQUIREMENTS_TRACEABILITY_MATRIX.csv, assigning specialists, or updating project ledgers.
---

# Requirement Traceability & Batch Planning Workflow

1. **Read Baseline State:** Inspect `REQUIREMENTS_TRACEABILITY_MATRIX.csv`, `FULL_PRODUCT_COMPLETION_ROADMAP.md`, `UPDATED_PROJECT_DECISION_LEDGER.md`, `TASK_TRACKER.md`, and `CURRENT_PROJECT_STATE.md`.
2. **Trace Every Subtask to `REQ-*` IDs:** Never execute unmapped scope creep. Verify the exact gap summary in `REQUIREMENTS_TRACEABILITY_MATRIX.csv` against actual source code before coding.
3. **Lock Shared Files:** Assign non-overlapping file paths to parallel workers. Keep `app_database.dart`, `repositories.dart`, `app_state_providers.dart`, `app_router.dart`, `pubspec.yaml`, `TASK_TRACKER.md`, `CURRENT_PROJECT_STATE.md`, and `UPDATED_PROJECT_DECISION_LEDGER.md` queued sequentially under `orchestrator`.
4. **Update After Evidence Only:** Only promote `Classification` in `REQUIREMENTS_TRACEABILITY_MATRIX.csv` to `VERIFIED_COMPLETE` after observing concrete implementation files, automated tests, and runtime checks.
5. **Preserve Decision Ledger:** Record significant architecture/security choices in `UPDATED_PROJECT_DECISION_LEDGER.md` and `docs/adr/` rather than hidden comments.

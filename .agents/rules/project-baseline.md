---
trigger: always_on
---

# Project Baseline & Orchestration Governance

1. **Authoritative Acceptance:** `MASTER_SPECIFICATION.md`, `ACCEPTANCE_CRITERIA.md`, `REQUIREMENTS_TRACEABILITY_MATRIX.csv`, and `UPDATED_PROJECT_DECISION_LEDGER.md` govern completion. Never weaken requirements, substitute mocks/placeholders for production features, or declare completion before runtime evidence passes.
2. **Primary Orchestrator Exclusive Ownership:** Only the Primary Engineering Orchestrator may integrate edits into:
   - `lib/infrastructure/database/app_database.dart` (and generated `app_database.g.dart`)
   - `lib/domain/repositories/repositories.dart`
   - `lib/app/bootstrap/app_state_providers.dart`
   - `lib/app/routing/app_router.dart`
   - `pubspec.yaml` (and `pubspec.lock`)
   - `TASK_TRACKER.md`, `CURRENT_PROJECT_STATE.md`, and `UPDATED_PROJECT_DECISION_LEDGER.md` / `DECISION_LOG.md`
   Specialists draft scoped proposals or tests, never concurrent uncoordinated edits to these shared files.
3. **Database Schema Coordination:** Every schema table/column/migration change must be designed with `database-integrity-eng` and integrated by `orchestrator` with `build_runner`.
4. **Traceability & Independent Approval:** Map every task to explicit `REQ-*` IDs in `REQUIREMENTS_TRACEABILITY_MATRIX.csv`. No implementing agent may self-approve its own completion; require independent verification.
5. **Strict Git & Release Boundaries:** Preserve `main`, `be6cabfdbe642043f8c102de944298bff15c7545`, `12d7656f3fd91c547301fa827474d60756584d00`, tag `v1.0.0+1`, and `dist/phase*_archive/` + `dist/*.zip`. Never commit, push, force-push, reset, tag, merge PRs, or publish releases without explicit user authorization.
6. **Configurable Product Identity:** Never hardcode provisional brand names (e.g., `Everpath`); use `AppIdentityConfig`.

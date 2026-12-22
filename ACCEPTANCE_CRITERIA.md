# Acceptance Criteria & Definition of Done

## 1. Feature-Level Definition of Done

A feature is complete **only** when all 17 checks pass:
1. Intended user workflow works end-to-end.
2. Domain logic & invariants are correct.
3. Persistence (DB transactions, foreign keys) is verified.
4. Cross-entity relationships remain valid under edits/deletes/archives.
5. Input validation is enforced at domain and UI layers.
6. Errors are recoverable and user input is preserved.
7. Unit, database/widget, and integration tests pass.
8. Loading, empty, error, offline, and saving states exist and are accurate.
9. Offline behavior works without network access.
10. Responsive behavior is verified (desktop, tablet, mobile).
11. Accessibility (keyboard, semantics, contrast, scaling) is verified.
12. Security and privacy implications are reviewed independently.
13. Performance is acceptable without unnecessary rebuilds/writes.
14. Documentation matches implemented behavior.
15. Git diff is inspected.
16. Zero fake metrics, placeholder UI, or inert buttons remain.
17. Known limitations are explicitly documented.

## 2. Milestone Status Vocabulary

- `PASS` — Verified with directly observed evidence.
- `FAIL` — Incorrect or incomplete.
- `PARTIAL` — Some requirements satisfied.
- `UNVERIFIED` — Insufficient evidence.
- `BLOCKED` — Genuine external or technical blocker.

## 3. Release Gates

- Zero unresolved critical or high-severity security vulnerabilities without documented mitigation.
- Zero known critical data-loss defects.
- Backup, restore, and migration paths verified with real test datasets.
- Dependency/license inventory complete with zero unauthorized tracking/telemetry SDKs.

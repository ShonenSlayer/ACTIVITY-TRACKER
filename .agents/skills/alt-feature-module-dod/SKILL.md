---
name: alt-feature-module-dod
description: >-
  Use when implementing or refactoring any functional module, screen, controller,
  dialog, or domain capability before requesting independent review.
---

# Feature Module 17-Point Definition of Done (DoD)

Execute and verify every applicable item before handing off work to `qa-automation-lead` or `independent-reviewer`:

1. **Requirement Traceability:** Confirm target `REQ-*` IDs in `REQUIREMENTS_TRACEABILITY_MATRIX.csv` and read linked ADRs.
2. **Pure-Dart Domain:** Entities, enums, codecs, and validation rules live in `lib/core/` or `lib/domain/` with zero Flutter/Drift/IO imports.
3. **Persistence & Transactions:** Repositories in `lib/infrastructure/repositories/` perform multi-table writes inside explicit transactions with optimistic version checks.
4. **Offline-First Honesty:** No hidden network requirements; loading/empty/error/offline/non-durable states handled transparently (`AppSaveStatusChip`, never premature `Saved`).
5. **No Silent Fabrication:** Never invent mastery from time alone, double-count linked tasks, or auto-complete missed occurrences.
6. **Router Coordination:** Propose any route/provider additions to `orchestrator` rather than editing `app_router.dart` concurrently.
7. **Design Tokens:** Use `AppSpacing`, `AppBreakpoints`, `AppSemanticColors`, and existing buttons/cards/inputs (`app_components.dart`).
8. **Responsive Layouts:** Verify Desktop (`1280x800`), Tablet (`800x900`), and Mobile (`390x844`) with zero RenderFlex overflow.
9. **Screen-Reader Semantics:** Apply `AppSectionHeader` `headingLevel`, contextual `semanticLabel`s on repeated item buttons, and `Semantics(liveRegion: true)` for inline validation errors and async status changes.
10. **Charts & Data Alternatives:** Every data visualization exposes a keyboard-accessible `DataTable` toggle.
11. **Text Scale & High Contrast:** Verify readability and zero clipping at `2.00x` text scale across Light, Dark, and High-Contrast themes.
12. **Security & Redaction:** Surface caught errors through `SensitiveDataRedactor.redactError`; enforce bounds on user text/imports/URLs.
13. **Modular Cohesion:** Keep controllers, dialogs, and screens cleanly factored; extract pure logic rather than growing monolith files unnecessarily.
14. **Unit & DB Tests:** Add unit tests covering domain invariants and edge cases (timezones, duplicates, rollback, corrupt inputs).
15. **Widget & Accessibility Tests:** Add widget workflow + `meetsGuideline` (tap target, label, contrast) tests.
16. **Documentation Sync:** Note any changed decisions/behaviors for `docs-eng`.
17. **Clean Checks:** Confirm `dart format`, `flutter analyze --fatal-infos --fatal-warnings lib test`, and `flutter test` pass.

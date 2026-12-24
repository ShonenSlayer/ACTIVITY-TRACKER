---
trigger: always_on
---

# Flutter Coding Standards, Testing & Completion Evidence

1. **Code Quality & Modularity:** Keep widgets, controllers, services, and repositories cohesive and cleanly separated. Avoid duplicating business rules across screens; place domain invariants in `lib/domain/`. Use existing design tokens (`AppSpacing`, `AppBreakpoints`, `AppThemeFactory`, `AppSemanticColors`) instead of ad-hoc inline styling.
2. **Test-First & Regression Safety:** For bug fixes and new requirements, add automated unit, Drift DB/migration, or widget/accessibility tests before declaring work done. Never weaken, skip, or delete existing assertions to force a pass.
3. **Mandatory Verification Gate Before Completion Claims:**
   - `dart format --output=none --set-exit-if-changed lib test`
   - `flutter analyze --fatal-infos --fatal-warnings lib test`
   - `flutter test --no-pub test/unit/architecture_boundary_test.dart`
   - Targeted feature/DB/security tests and full `flutter test --no-pub -r expanded`
4. **No Self-Approval:** Critical schema, encryption, security, and UI changes require independent verification by a non-author agent (`independent-reviewer`, `security-privacy-eng`, `a11y-specialist`, or `qa-automation-lead`).
5. **Evidence Honesty:** Record exact commands, test counts, exit codes, and platform gaps (`NOT TESTED` / `BLOCKED` / `PARTIALLY IMPLEMENTED`) accurately.

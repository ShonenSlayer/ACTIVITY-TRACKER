---
name: alt-independent-verification
description: >-
  Use after any implementation subtask completes to perform an independent
  code, security, accessibility, regression, and evidence audit before batch closure.
---

# Independent Verification & Evidence Audit Protocol

1. **Separation of Duties:** The reviewer must NOT have authored the implementation diff under review.
2. **Diff & Boundary Inspection:**
   - Verify changed files stay within assigned scope (no unauthorized edits to `dist/`, Git config, or unrelated modules).
   - Verify pure-Dart boundaries, transaction safety, and absence of secrets/PII in logs or tests.
3. **Verify Real Execution — Not Code Appearance:**
   - Confirm formatting, `flutter analyze --fatal-infos --fatal-warnings lib test`, and unit/DB/widget tests ran *after* the final edit.
   - Check negative paths explicitly: wrong passwords, missing keys, invalid schemas, corrupted inputs, rollback recovery, offline state.
   - Check accessibility regressions (`flutter_a11y_agent` or `accessibility_hardening_test.dart`).
4. **Deliver Explicit Verdict:** Return `APPROVED` or `CHANGES_REQUIRED` with exact file/line findings and observed command outputs.

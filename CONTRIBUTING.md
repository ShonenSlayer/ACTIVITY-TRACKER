# Contributing

Thank you for contributing to Activity & Learning Tracker.

## Engineering Rules

1. Read [docs/agent/PROJECT_RULES.md](docs/agent/PROJECT_RULES.md) and [ARCHITECTURE.md](ARCHITECTURE.md) before modifying code.
2. Maintain strict layer boundaries: `domain` must never depend on `presentation` or `infrastructure`.
3. Never introduce tracking, analytics, advertising SDKs, or mandatory paid APIs.
4. Preserve existing comments/docstrings unrelated to your changes.
5. Every new capability must include tests covering normal behavior, edge cases, and failure/recovery paths.
6. Record material architectural changes in `docs/adr/` and update [DECISION_LOG.md](DECISION_LOG.md).

## Quality Checks (Required Before Merge)

Once the Flutter SDK is initialized:

```powershell
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
```

## Pull Requests

Use [.github/pull_request_template.md](.github/pull_request_template.md) and include verification evidence (commands run and actual output).

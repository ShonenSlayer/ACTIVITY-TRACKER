# ADR-0003: Tooling, Plugin Selection & Security Baseline

- **Date:** 2026-12-13
- **Status:** Accepted (awaiting local SDK installation & Marketplace plugin addition)

## Context

Host inspection on 2026-12-13 showed Windows 11 x64 with Chrome, Edge, `winget`, and Antigravity IDE 1.107.0, while `flutter`, `dart`, `git`, `gh`, `Visual Studio C++`, `Android SDK`, `gitleaks`, and `osv-scanner` are not currently installed.

## Decision

1. Recommend two official free Antigravity Marketplace plugins per Part XV 15.1:
   - `antigravity-plugins-official/plugin/flutter` (Dart & Flutter engineering)
   - `antigravity-plugins-official/plugin/chrome-devtools-plugin` (Web UI/storage/performance inspection)
2. Decline third-party SaaS PM/monitoring plugins (`Any.do`, `Jira`, `SonarQube`, `Orca`) in favor of local `TASK_TRACKER.md`, strict `analysis_options.yaml`, and open-source CI checks.
3. Configure GitHub Actions with least-privilege permissions (`contents: read`), `dart format`, `flutter analyze`, `flutter test`, Gitleaks, OSV-Scanner, Dependabot, and CodeQL for GitHub Actions workflow files (explicitly *not* representing Actions CodeQL as Dart SAST).

## Consequences

- Local Phase 00 build verification (`P00-06`) and Phase 01 PoCs remain blocked until Flutter SDK and Git are installed on the host.
- Action tags in `.github/workflows/*.yml` must be pinned to verified commit SHAs before live GitHub CI activation.

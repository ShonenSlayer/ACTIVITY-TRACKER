# Release Process

## 1. Pre-Release Verification Gate

1. Confirm all milestone tasks for the release phase in [TASK_TRACKER.md](../../TASK_TRACKER.md) are `PASS`.
2. Run formatting, static analysis, and complete automated test suites cleanly:
   - `dart format --output=none --set-exit-if-changed lib test`
   - `dart analyze --fatal-infos --fatal-warnings`
   - `flutter test --no-pub -r expanded` (includes architecture boundaries, DB migrations `v1 -> v12`, backup/restore, security hardening, accessibility WCAG guidelines, performance benchmark, release readiness, and 16-journey E2E verification)
3. Verify cold/warm scale budgets match [docs/testing/PERFORMANCE_BENCHMARKS.md](../testing/PERFORMANCE_BENCHMARKS.md).
4. Review [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md) and confirm zero prohibited copyleft, tracking, or paid telemetry dependencies.
5. Verify upgrade/migration (`v1 -> v12`, `v10 -> v12`, `v11 -> v12`) and `VACUUM INTO` pre-migration rollback recovery tests pass with zero foreign-key violations (`PRAGMA foreign_key_check = 0`).
6. Execute CI security workflows (Gitleaks, OSV-Scanner, CodeQL) on GitHub Actions, or document clearly when local scanner binaries are absent and deferred to CI.

## 2. Reproducible Packaging & Integrity Verification

Use `./scripts/package_release.ps1` (also invoked by `.github/workflows/ci.yml` on `windows-latest`):

- **Windows x64 Portable Archive:** `dist/activity_learning_tracker-v<version>-windows-x64-portable.zip` (see [WINDOWS_DISTRIBUTION_GUIDE.md](WINDOWS_DISTRIBUTION_GUIDE.md) for portable verification, future Authenticode signing, and Inno Setup vs. WiX evaluation)
  - Bundles `activity_learning_tracker.exe`, `flutter_windows.dll`, `sqlite3mc.dll`, `data/`, `LICENSE`, `THIRD_PARTY_NOTICES.md`, `RELEASE_NOTES.md`, and `USER_GUIDE.md`.
  - Extract into a fresh directory before testing and launch `activity_learning_tracker.exe` cleanly.
- **Web/PWA Static Archive:** `dist/activity_learning_tracker-v<version>-web-pwa.zip` (see [WEB_DEPLOYMENT_SECURITY.md](../deployment/WEB_DEPLOYMENT_SECURITY.md) for required production HTTP headers & same-origin AI proxy guidance)
  - Bundles `build/web/*` (including `offline_sw.js` `alt-app-shell-v4`, `canvaskit/`, `sqlite3.wasm`, `drift_worker.js`, local `Roboto` assets), `LICENSE`, `THIRD_PARTY_NOTICES.md`, and `RELEASE_NOTES.md`.
  - Verify live startup, `CONSOLE_ERRORS=0`, `CSP_VIOLATIONS=0`, active Service Worker registration (`alt-app-shell-v4`), and offline navigation reload via Chrome CDP.
- **Integrity Digests:** Generate `dist/SHA256SUMS.txt` using SHA-256 over all packaged `.zip` artifacts. Never claim Authenticode / notarization signing unless signed with a verified organizational certificate (`SignTool` / Apple Notary).

## 3. Platform Claim Rules

- Never extrapolate verified Windows x64 + Web results to macOS, iOS, Android, Linux, Windows ARM64, or ChromeOS without executing builds and runtime checks on those platforms (`docs/testing/TEST_MATRIX.md`).
- Document Developer Mode blockers (`AppModelUnlock`) and deferred native C++ plugin capabilities transparently in release notes.

## 4. Rollback & Recovery Procedure

Before upgrading an existing installation or migrating an active database:
1. Export a verified full encrypted or plaintext backup (`.altbak.enc` / `.altbak`) or SQLite `VACUUM INTO` snapshot from **Settings -> Data Management & Backups**.
2. Keep the previous extracted release folder alongside its checksum until the upgraded version passes diagnostics (`PRAGMA integrity_check = ok`).
3. To roll back cleanly, close the upgraded binary, restore the pre-upgrade `.sqlite` snapshot or `.altbak` bundle, and relaunch the prior verified binary.

## 5. Public Release Authorization

Public distribution, Git tagging/pushing, external signing certificates, and CDN/hosting deployment require explicit user authorization.

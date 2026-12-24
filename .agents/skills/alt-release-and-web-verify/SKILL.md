---
name: alt-release-and-web-verify
description: >-
  Use when verifying Web/PWA runtime behavior in Chrome or Edge, Windows native
  desktop runtime behavior, CSP compliance, offline service worker, or release checks.
---

# Release, Windows & Web/PWA Verification Runbook

## 1. Automated Verification First

Run in the workspace root (`C:\Users\nkrna\.gemini\antigravity\scratch\activity-learning-tracker`):

```powershell
dart format --output=none --set-exit-if-changed lib test
flutter analyze --fatal-infos --fatal-warnings lib test
flutter test --no-pub -r expanded
```

If `poc/` or `.github/` changed, also run independent PoC validation (`poc/encryption_poc` & `poc/poc_harness` with `--enforce-lockfile`).

## 2. Web/PWA Live Verification (via `browser` Subagent + Local Build)

1. Build `flutter build web --release --no-pub`.
2. Serve `build/web` from an isolated temporary local HTTP server (`BypassSandbox: true` only when testing live browser connectivity, or per sandbox rules) and delegate live inspection to the `browser` subagent.
3. Verify:
   - Service worker registers cleanly under expected cache key (`offline_sw.js` / `alt-app-shell-*`).
   - Browser storage selects durable backend (`opfsLocks` or `indexedDb`), survives page reload, and shows warning only if `inMemory`.
   - CSP check passes (`0` CSP violations, `0` console errors, `0` unexpected external network requests).
   - Offline reload test passes with network offline.
   - Accessibility AXTree exposes real `heading` nodes and clean tab order across routes (`/home`, `/activities`, `/learning`, `/goals`, `/projects`, `/calendar`, `/focus`, `/notes`, `/notifications`, `/analytics`, `/search`, `/settings`).
4. Stop local test servers after verification.

## 3. Windows x64 Runtime Verification

1. Build or run isolated Windows release executable (`build\windows\x64\runner\Release\activity_learning_tracker.exe`) using clean temporary data directory / `%LOCALAPPDATA%\ActivityLearningTracker` isolation so user data isn't corrupted.
2. Verify startup, persistence across quit + relaunch (including theme/settings, encryption unlock when enabled, and DB write persistence), and zero writes in `%TEMP%`.
3. Disclose Authenticode status honestly (`NotSigned` unless explicitly signed with CA cert + verified via `signtool`).

## 4. Reporting Rule

Never mark Web, Windows, or another OS as `VERIFIED` from compilation alone. Separate `PASSED`, `FAILED`, `PARTIAL`, `NOT TESTED`, and `BLOCKED`.

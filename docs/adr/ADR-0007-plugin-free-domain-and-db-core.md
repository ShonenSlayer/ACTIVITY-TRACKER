# ADR-0007: Keep Core Domain & Database Foundation Free of Flutter C++ Plugins

- **Date:** 2026-12-13
- **Status:** Accepted
- **Evidence:** Phase 02 Windows Developer Mode verification (`flutter build windows --release` passed for root app with `sqlite3mc` Native Assets, while `poc_harness` with Flutter C++ plugins exited `1` due to disabled symlink permissions)

## Context

`package:sqlite3` (`3.9.3`) with `source: sqlite3mc` delivers native encrypted SQLite via Dart Native Assets (`sqlite3mc.dll`) without Flutter C++ plugin symlinks. Conversely, Flutter C++ plugins (`path_provider_windows`, `flutter_secure_storage_windows`, `flutter_local_notifications_windows`) require Windows Developer Mode symlink support to compile Windows desktop executables.

## Decision

Keep `lib/core/`, `lib/domain/`, `lib/application/`, and `lib/infrastructure/database/` free of Flutter C++ plugin dependencies. Inject storage directory paths and future OS credential/notification adapters at the application boundary (`lib/main.dart` / `lib/app/bootstrap/`).

## Consequences

- The entire Domain & Database Foundation compiles, tests, and ships on Windows x64 (`activity_learning_tracker.exe` + `sqlite3mc.dll`) and Web (`WasmDatabase`) even when Windows Developer Mode is disabled.
- Enabling Windows Developer Mode remains required only when integrating OS credential storage or OS notification C++ plugins in later phases.

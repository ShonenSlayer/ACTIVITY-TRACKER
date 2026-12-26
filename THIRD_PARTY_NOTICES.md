# Third-Party Notices & Dependency License Inventory

This document records runtime dependencies verified via `dart pub deps --no-dev --style=compact` for `activity_learning_tracker` (`1.0.0+1`, Dart `3.14.3`, Flutter `3.50.3`), plus bundled fonts and native SQLite libraries packaged in release builds.

Flutter also embeds full transitive license texts inside the compiled application (`data/flutter_assets/NOTICES.Z` on Windows and `assets/NOTICES` on Web), viewable in-app or via standard archive tools.

## 1. Direct Runtime Dependencies (`pubspec.yaml`)

| Package | Version | Purpose | License | Redistribution / Cost Notes |
|---|---|---|---|---|
| `flutter` / `sky_engine` | `3.50.3` SDK | Cross-platform UI framework & engine | BSD-3-Clause | Free open-source; retain copyright & disclaimer |
| `material_ui` | `1.13.0` | Hosted `pub.dev` Material widgets package (`flutter/packages`) | BSD-3-Clause | Retain BSD-3-Clause notice |
| `cupertino_icons` | `1.0.9` | Icon font assets | MIT | Retain MIT copyright notice |
| `flutter_riverpod` / `riverpod` | `3.5.0` | Deterministic application state management | MIT | Retain MIT copyright notice |
| `go_router` | `18.2.0` | Declarative routing & deep linking | BSD-3-Clause | Retain BSD-3-Clause notice |
| `drift` | `2.36.0` | Reactive typed SQLite persistence & migrations | MIT | Retain MIT copyright notice |
| `sqlite3` (with `sqlite3mc` hook) | `3.9.3` | Native SQLite3MultipleCiphers FFI & Web Wasm bindings (`sqlite3mc.dll` / `sqlite3.wasm`) | MIT (Dart wrapper) + Public Domain / MIT-compatible SQLite3 & SQLite3MultipleCiphers | Zero proprietary runtime license; native DLL built via Dart `hooks` |
| `cryptography` | `2.9.0` | `PBKDF2-HMAC-SHA256` & `AES-256-GCM` authenticated backup encryption | Apache-2.0 | Retain Apache-2.0 notice |
| `crypto` | `3.0.8` | SHA-256 hashing & manifest verification | BSD-3-Clause | Retain BSD-3-Clause notice |
| `timezone` | `0.11.2` | Offline IANA timezone & DST calculations | BSD-2-Clause | Retain BSD-2-Clause notice |
| `uuid` | `4.7.0` | Stable UUIDv4 entity & link identifiers | MIT | Retain MIT notice |
| `path` | `1.9.1` | Cross-platform safe path manipulation | BSD-3-Clause | Retain BSD-3-Clause notice |
| `meta` | `1.19.0` | Static annotations (`@immutable`, `@visibleForTesting`) | BSD-3-Clause | Retain BSD-3-Clause notice |
| `flutter_local_notifications` | `23.2.0` | Local OS/browser reminder scheduling (`NotificationPlatformAdapter`) | BSD-3-Clause | Free open-source; explicit user permission gating + SQLite fallback |
| `flutter_secure_storage` | `11.2.0` | Cross-OS keychain/keystore bridge (`Android Keystore`, Apple Keychain, Linux `libsecret`, Windows Vault) | BSD-3-Clause | Supplements synchronous Win32 DPAPI FFI |
| `file_picker` | `13.6.3` | Native & HTML `<input type="file">` file selection / export save | MIT | Reads bounded (`<= 25 MiB`) bytes into validated local storage |
| `url_launcher` | `6.3.3` | Confirmed external `https://`/`http://` link launching | BSD-3-Clause | Strictly gated behind `SafeUrlPolicy` & explicit modal confirmation |
| `audioplayers` | `6.8.1` | Offline Focus completion audio chime playback | MIT | Plays bundled `assets/audio/focus_chime.wav` only when enabled |

## 2. Notable Transitive & Bundled Assets

| Asset / Transitive Package | Version / Source | Purpose | License | Notes |
|---|---|---|---|---|
| Bundled Roboto fonts (`assets/fonts/roboto-*.ttf`) | Local TTF family | Typography with zero external Google Fonts network egress (`TM-14`) | Apache-2.0 | Bundled inside app assets |
| Focus completion chime (`assets/audio/focus_chime.wav`) | Self-generated harmonic WAV (`24,300` bytes) | Unobtrusive Focus session completion audio cue | Apache-2.0 | Zero third-party copyright; precached by Web Service Worker (`alt-app-shell-v5`) |
| `intl` / `collection` / `async` / `convert` / `typed_data` | Pub cached versions | Date formatting, collection utilities, codecs | BSD-3-Clause | Standard Dart team packages |
| `http` / `http_parser` | `1.7.0` / `4.1.3` | Transitive dependency (`timezone` / optional AI HTTP adapter) | BSD-3-Clause | Only used if user explicitly configures & consents to AI endpoint |
| `hooks` / `code_assets` / `native_toolchain_c` / `ffi` | `2.2.0` / `2.2.0` / `0.19.6` / `2.2.0` | Build-time compilation of `sqlite3mc` C asset | BSD-3-Clause | No runtime paid fees |
| `web` | `1.1.2` | Typed Web/DOM/OPFS bindings | BSD-3-Clause | Browser runtime only |

## 3. Dependency Policy Compliance

- **Paid runtime APIs or subscriptions:** None (`0`).
- **Telemetry, analytics, or advertising SDKs:** None (`0`).
- **GPL/AGPL copyleft dependencies:** None identified in the runtime dependency graph.

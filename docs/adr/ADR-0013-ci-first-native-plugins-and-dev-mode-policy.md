# ADR-0013: CI-First Native Plugin Compilation and Windows Developer Mode Policy

- **Date:** 2026-12-25
- **Status:** Accepted (Resolved in Phase 29, Part B)
- **Relates To:** `ADR-0003`, `ADR-0007`, `ADR-0011`

---

## 1. Context

Activity & Learning Tracker maintains a pure-Dart `lib/core/` and `lib/domain/` foundation (`ADR-0001`, `ADR-0007`) and uses `package:sqlite3` (`source: sqlite3mc`) via Dart Native Assets plus Win32 DPAPI FFI (`lib/infrastructure/security/os_key_protector_io.dart`) so core persistence builds locally without Windows C++ plugin symlinks.

Implementing Batch `B04` (`REQ-LRN-04`, `REQ-FOC-03`, `REQ-NTF-02`, `REQ-NOT-03`, `REQ-NFR-03`) requires integrating official Flutter C++ plugins (`flutter_local_notifications`, `flutter_secure_storage`, `file_picker`, `url_launcher`, `audioplayers`) across OS targets. On the primary Windows 11 development workstation, registry check `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock\AllowDevelopmentWithoutDevLicense` confirmed **Windows Developer Mode is OFF**, which blocks Flutter's CMake plugin symlink generation step during local `flutter build windows`.

---

## 2. Decision

Adopt a **CI-first native plugin compilation and verification policy**, keeping **Windows Developer Mode OFF** on the primary development workstation:

1. **Developer Mode Remains OFF:** Do not enable Windows Developer Mode, weaken Windows security policies, alter registry settings, or introduce unsafe symlink workarounds locally.
2. **CI-First Plugin Compilation:** Use GitHub Actions `windows-latest` (Visual Studio 2022 C++ toolchain and Flutter `3.50.3` stable) and platform CI runners for compiling Flutter Windows C++ plugin binaries, linking `.flutter-plugins-dependencies`, running plugin-linked automated tests, and packaging release artifacts.
3. **Pure-Dart / Headless Local Development Continues:** Continue running formatting, static analysis (`flutter analyze`), Dart VM headless unit/widget tests (`flutter test`), pure-Dart `dart:ffi` Windows DPAPI tests, and Web/PWA production builds (`flutter build web --release`) locally.
4. **Honest Evidence Separation:** Treat CI plugin compilation cleanly as **build verification** only — never as proof of interactive physical-device runtime behavior, OS permission prompts, live audio playback, or native UI responsiveness.

---

## 3. Alternatives Considered

| Option | Assessment | Outcome |
|---|---|---|
| **A. Enable Windows Developer Mode locally** | Allows local CMake symlinks and live `.exe` C++ plugin execution on host, but widens local workstation attack surface and privileges. | **Rejected by Owner Policy** |
| **B. Fork or avoid all Flutter plugins in favor of raw custom C++ / Win32 FFI for every OS** | High maintenance burden across 6 OS families (notifications, secure keychain/keystore, SAF/UIDocumentPicker, URL intents, audio codecs). | **Rejected** (`ADR-0007` adapters wrap vetted open-source Flutter plugins) |
| **C. CI-first native plugin builds + local pure-Dart/VM/Web harnesses (Selected)** | Preserves host security posture, compiles and packages real C++ plugins cleanly on CI runners, keeps tests fast locally, and enforces explicit runtime-verification boundaries. | **Accepted** |

---

## 4. Security Implications

- Preserves local host hardening (`AllowDevelopmentWithoutDevLicense` remains unset/OFF; zero unprivileged symlink creation).
- All `.github/workflows/*.yml` jobs keep minimal permissions (`contents: read`) and pin third-party actions to full commit SHAs (`actions/checkout`, `subosito/flutter-action`, `actions/upload-artifact`, `codeql-action` `v4.39.7`, `gitleaks-action`, `osv-scanner-action`).
- OSV dependency scanning (`pubspec.lock`) and Dependabot security checks cover added Flutter plugin dependencies automatically on push.
- Sensitive runtime features (`sqlite3mc` Win32 DPAPI FFI, `DbKeyEnvelopeCodec`, attachment magic-byte/path containment, URL scheme validation) remain verifiable locally without disabling security controls.

---

## 5. CI Requirements

`.github/workflows/ci.yml` (`windows-release` and `analyze-test-web`) must:

1. Enforce `flutter pub get --enforce-lockfile` across all targets.
2. Run `dart format --output=none --set-exit-if-changed lib test` and `flutter analyze --fatal-infos --fatal-warnings lib test`.
3. Compile `flutter build windows --release --no-pub` (registering `flutter_local_notifications_windows`, `flutter_secure_storage_windows`, `file_picker`, `url_launcher_windows`, and `audioplayers_windows` cleanly) and package `dist/` bundles.
4. Execute plugin adapter unit/integration suites on both Ubuntu and Windows runners.
5. Note: Pushing commits or triggering remote CI workflows requires explicit owner push authorization; CI compilation claims remain strictly bound to pushed commit runs.

---

## 6. Platform-Specific Limitations

- **Local Windows Host:** `flutter build windows --release` blocks locally whenever `.flutter-plugins-dependencies` includes native Windows C++ plugins while Developer Mode is OFF. Local interactive `.exe` smoke tests reflect the last pre-plugin build (`2d10bf4`) until built on CI or a Developer-Mode-enabled test host.
- **Mobile / macOS / Linux:** CI currently provides `ubuntu-latest` (Web + VM tests) and `windows-latest` (Windows x64 + VM tests). Android, iOS, macOS, Linux desktop GTK, and Windows ARM64 native plugin builds/runtime remain queued per `B10`.

---

## 7. Runtime Verification Requirements

- Features requiring physical/interactive OS sessions (live Windows Toast center activation, Windows Credential Manager prompt/retrieval, native Win32 File Open/Save dialog, speaker audio playback of the Focus completion chime, and default browser launch via OS shell) **cannot** be inferred from CI build logs or mocked adapter unit tests.
- Every such capability must track exact verification status (`Automated unit/widget pass`, `CI compilation ready/verified`, `Browser runtime verified`, `Native runtime pending`, or `Blocked by environment`) in `PLATFORM_SUPPORT_AND_VERIFICATION_MATRIX.md` and `docs/testing/TEST_MATRIX.md`.

---

## 8. Reversal Criteria

This decision may only be revisited if:
1. The project owner explicitly authorizes enabling Windows Developer Mode on a dedicated build/test workstation, **or**
2. An official Flutter SDK release eliminates Windows symlink creation requirements for C++ plugin registration (`BUILDING_WITH_PLUGINS` without Developer Mode).

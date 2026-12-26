# Architecture

**Style:** Approved Flutter `3.50.3` + Dart `3.14.3` Modular Monolith (ADR-0004) with strict unidirectional dependency inversion.

## Implemented Layer Structure (Phase 29 / Schema v15 + B04 Platform Adapters)

```text
+-------------------------------------------------------------------+
|  Presentation (lib/app/, lib/features/, lib/main.dart)            |
|  - Riverpod (flutter_riverpod 3.5.0) UI/app providers             |
|  - GoRouter (go_router 18.2.0) 12-destination StatefulShellRoute  |
|    + /settings/data (DataManagementScreen)                        |
|    + /settings/assistant (AiAutomationScreen + Rule Builder)      |
|  - Design system tokens, themes, universal states, adaptive shell |
|  - Safe external link launcher & modal (safe_link_launcher.dart)   |
|  - Live Dashboard, Activities, Learning, Goals, Projects & Tasks, |
|    Calendar, Reminders, Focus & Routines, Notes & Journal,        |
|    GlobalSearchScreen (/search), AnalyticsScreen (/analytics),    |
|    Settings, Data Management, & Optional AI / Automation Studio   |
|    (zero direct Drift/SQL queries in widgets)                     |
+-------------------------------+-----------------------------------+
                                | depends on
                                v
+-------------------------------+-----------------------------------+
|  Application (lib/application/services/ &                         |
|               lib/app/bootstrap/app_state_providers.dart)         |
|  DomainFoundationService, CalendarReminderService,                |
|  FocusRoutineService, NotesJournalService, GlobalSearchService,   |
|  AnalyticsService (epoch-invalidated cache), BackupRecoveryService|
|  AiAssistantService (12-step gated pipeline),                     |
|  AutomationEngineService (idempotent AI-independent rules),       |
|  & StorageBootstrapNotifier (recovery + scheduled foreground eval)|
+-------------------------------+-----------------------------------+
                                | depends on
                                v
+-------------------------------+-----------------------------------+
|  Domain & Core (lib/core/, lib/domain/)                           |
|  Entities, value objects, MeasurementDef, LocalDate/DST,          |
|  RecurrenceEngine, GraphCyclePolicy, NotificationPolicyEngine,    |
|  FocusRoutineAnalytics, UnifiedAnalyticsEngine, IcsCodec,         |
|  NoteRichContentCodec, AnalyticsReportCodec, BackupBundleCodec,   |
|  DbKeyEnvelopeCodec (incl. wrapDekWithVaultKey),                   |
|  SafeUrlPolicy, CsvPortabilityCodec, SensitiveDataRedactor,        |
|  AiSecurityPolicy, AiProviderAdapter, AutomationPolicy,           |
|  InputValidators, Repos                                           |
|  (VERIFIED PURE DART: zero Flutter/Drift/dart:io/dart:ffi)        |
+-------------------------------^-----------------------------------+
                                | implements
+-------------------------------+-----------------------------------+
|  Infrastructure (lib/infrastructure/)                             |
|  - database/app_database.dart (platform-neutral Drift schema v15) |
|  - database/connection/ (conditional native sqlite3mc vs Web Wasm)|
|  - ai/ (conditional NativeAiHttpTransport vs Web fetch +          |
|    OpenAiCompatibleAiProvider)                                    |
|  - security/ (Win32 DPAPI FFI + PluginSecureKeyStorageAdapter)    |
|  - audio/ (PluginFocusAudioCueAdapter + focus_chime.wav)          |
|  - launcher/ (PluginSafeExternalLauncher + SafeUrlPolicy guard)   |
|  - backup/ (conditional NativeBackupFileAdapter vs Web Blob/stub) |
|  - attachments/ (conditional NativeAttachmentStorageAdapter,      |
|    PlatformFilePickerAdapter, Web Blob / metadata fallback)       |
|  - notifications/ (PluginNotificationPlatformAdapter + In-App)    |
|  - platform/ (PlatformCapabilityReport runtime matrix)            |
|  - repositories/ (transactional Drift repos + AI/Automation Repo) |
+-------------------------------------------------------------------+
```

## Verified Dependency & Isolation Rules

1. `test/unit/architecture_boundary_test.dart` programmatically verifies every file under `lib/core/` and `lib/domain/` has zero `package:flutter/`, `package:drift/`, `dart:io`, or `dart:ffi` imports.
2. Platform-specific native (`dart:io`, `package:drift/native.dart`) and browser (`package:drift/wasm.dart`) connectors sit strictly behind `platform_database_opener.dart` conditional exports (`if (dart.library.js_interop)` / `if (dart.library.io)`), injected cleanly at root startup via `databaseOpenerProvider`, enabling clean `flutter build windows --release` (with `sqlite3mc.dll` native asset) and `flutter build web --release` (`Wasm dry run succeeded`).
3. **Activities & Habits** (Phase 04 + `B03` crash recovery), **Learning Center** (Phase 05 + `B02` SRS/Skills + `B04` safe URL launcher), **Goals, Projects & Tasks** (Phase 06 + `B04` safe URL launcher), **Calendar & Reminders** (Phase 07 + `B04` permission-gated OS notifications), **Focus & Routines** (Phase 08 + `B04` WAV chime cue), **Notes & Journal** (Phase 09 + `B04` device file picker & save copy), **Dashboard, Global Search & Analytics** (Phase 10), **Backup, Import/Export & Recovery** (Phase 11 + `B04` picker/restore isolation), **Security, Privacy & Accessibility Hardening** (Phase 12 + `B01` DPAPI/envelope/cross-OS vault adapter), **Optional AI & Automation** (Phase 13, `ADR-0009`), and **Platform Optimization & B04 Native Adapters** (Phase 14 `ADR-0010` + Phase 29 `ADR-0013` CI-first C++ plugins, `alt-app-shell-v5`, runtime capability panel) operate cleanly offline with schema `v15`.

## Configurable Product Identity

`lib/app/app_identity.dart` (`AppIdentityConfig`) resolves branding centrally without hardcoding `Everpath`.

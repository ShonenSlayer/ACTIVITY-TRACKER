# Architecture

**Style:** Approved Flutter `3.50.3` + Dart `3.14.3` Modular Monolith (ADR-0004) with strict unidirectional dependency inversion.

## Implemented Layer Structure (Phase 14)

```text
+-------------------------------------------------------------------+
|  Presentation (lib/app/, lib/features/, lib/main.dart)            |
|  - Riverpod (flutter_riverpod 3.5.0) UI/app providers             |
|  - GoRouter (go_router 18.2.0) 12-destination StatefulShellRoute  |
|    + /settings/data (DataManagementScreen)                        |
|    + /settings/assistant (AiAutomationScreen + Rule Builder)      |
|  - Design system tokens, themes, universal states, adaptive shell |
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
|  BackupCryptoCodec, CsvPortabilityCodec, SensitiveDataRedactor,   |
|  AiSecurityPolicy, AiProviderAdapter, AutomationPolicy,           |
|  InputValidators, Repos                                           |
|  (VERIFIED PURE DART: zero Flutter/Drift/dart:io/dart:ffi)        |
+-------------------------------^-----------------------------------+
                                | implements
+-------------------------------+-----------------------------------+
|  Infrastructure (lib/infrastructure/)                             |
|  - database/app_database.dart (platform-neutral Drift schema v12) |
|  - database/connection/ (conditional native sqlite3mc vs Web Wasm)|
|  - ai/ (conditional NativeAiHttpTransport vs Web fetch +          |
|    OpenAiCompatibleAiProvider)                                    |
|  - backup/ (conditional NativeBackupFileAdapter vs Web Blob/stub) |
|  - attachments/ (conditional NativeAttachmentStorageAdapter vs    |
|    WebAttachmentStorageStub metadata-only fallback)               |
|  - notifications/notification_platform_adapter.dart (In-App fallback)|
|  - repositories/ (transactional Drift repos + AI/Automation Repo) |
+-------------------------------------------------------------------+
```

## Verified Dependency & Isolation Rules

1. `test/unit/architecture_boundary_test.dart` programmatically verifies every file under `lib/core/` and `lib/domain/` has zero `package:flutter/`, `package:drift/`, `dart:io`, or `dart:ffi` imports.
2. Platform-specific native (`dart:io`, `package:drift/native.dart`) and browser (`package:drift/wasm.dart`) connectors sit strictly behind `platform_database_opener.dart` conditional exports (`if (dart.library.js_interop)` / `if (dart.library.io)`), injected cleanly at root startup via `databaseOpenerProvider`, enabling clean `flutter build windows --release` (with `sqlite3mc.dll` native asset) and `flutter build web --release` (`Wasm dry run succeeded`).
3. **Activities & Habits** (Phase 04), **Learning Center** (Phase 05), **Goals, Projects & Tasks** (Phase 06), **Calendar & Reminders** (Phase 07), **Focus & Routines** (Phase 08), **Notes & Journal** (Phase 09), **Dashboard, Global Search & Analytics** (Phase 10), **Backup, Import/Export & Recovery** (Phase 11), **Security, Privacy & Accessibility Hardening** (Phase 12), **Optional AI & Automation** (Phase 13, `ADR-0009`), and **Platform Optimization & Release** (Phase 14, `ADR-0010`: `db_connection_native.dart` WAL + `synchronous = NORMAL` + `temp_store = MEMORY`, parallel `AnalyticsService` / bootstrap metric loading, bounded `DriftAiAutomationRepository` log retention `25`/`100`, Web SW `alt-app-shell-v4`, reproducible portable packaging & CI) operate cleanly offline with schema `v12`.

## Configurable Product Identity

`lib/app/app_identity.dart` (`AppIdentityConfig`) resolves branding centrally without hardcoding `Everpath`.

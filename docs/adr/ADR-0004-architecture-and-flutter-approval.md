# ADR-0004: Approve Flutter Modular Monolith & Platform Boundary Rules

- **Date:** 2026-12-13
- **Status:** Accepted (supersedes provisional status of ADR-0001)
- **Evidence:** [docs/testing/PHASE_01_POC_REPORT.md](../testing/PHASE_01_POC_REPORT.md)

## Context

Phase 00 kept Flutter provisional until Phase 01 tested real database persistence, Web Wasm/OPFS durability, offline PWA loading, encryption, timezone/recurrence logic, and focus recovery.

## Decision

1. **Approve Flutter `3.50.3` + Dart `3.14.3`** as the production baseline for the Modular Monolith (`presentation` → `application` → `domain` ← `infrastructure`).
2. **Enforce Pure-Dart `domain/`:** Domain entities, RFC 5545 recurrence, DST resolution, and focus/notification state machines must have zero `flutter`, `dart:io`, `dart:ffi`, or `drift` imports.
3. **Enforce Conditional Platform Connectors:** Native (`dart:io`/`dart:ffi`) and Web (`dart:js_interop`/`drift/wasm.dart`) database executors must sit behind `if (dart.library.js_interop)` / `if (dart.library.io)` boundaries so Web and `dart2wasm` builds remain FFI-free.
4. **Sync-Ready Schema Invariants:** Use locally generated UUIDs, explicit relationship tables, integer `version` fields, and `deleted_at_utc` tombstones without requiring any remote server.

## Consequences

- Business logic is portable and runs identically under fast pure-Dart unit tests (`poc04`, `poc05`, `poc07`) and across Windows/Web runtimes.
- Multi-platform targets outside Windows x64 and Chrome remain tracked as `UNVERIFIED` until built and tested on CI/native runners.

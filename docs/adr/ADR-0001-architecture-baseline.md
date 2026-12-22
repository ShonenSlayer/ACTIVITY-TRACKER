# ADR-0001: Flutter Modular Monolith & Layering Baseline

- **Date:** 2026-12-13
- **Status:** Provisional (pending Phase 01 Technical PoC validation)

## Context

The Activity & Learning Tracker requires a unified local-first experience across Windows, Linux, macOS, Android, iOS, and Web with strict offline persistence, relational integrity, responsive adaptive UI, and accessibility.

## Decision

Adopt a **Flutter + Dart Modular Monolith** structured into four dependency-inverted layers:
- `Presentation` (`lib/app/`, `lib/features/*/presentation/`)
- `Application` (`lib/application/`, `lib/features/*/application/`)
- `Domain` (`lib/domain/`, `lib/core/` — pure Dart only)
- `Infrastructure` (`lib/infrastructure/`)

Default supporting packages (to be pinned and verified in Phase 01):
- **State / DI:** Riverpod
- **Navigation:** GoRouter
- **Persistence:** Drift (SQLite native + durable browser storage evaluation)
- **Identifiers & Time:** UUID + UTC instants + IANA timezone identifiers + RFC 5545 recurrence subset

## Consequences

- Domain logic stays framework-independent and highly testable with pure Dart unit tests.
- Database drivers, encryption, web persistence durability, and notification plugins remain swappable behind repository/port contracts if Phase 01 PoC uncovers platform limitations.

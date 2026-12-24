# Activity & Learning Tracker

A free-to-use, local-first, privacy-respecting personal activity, learning, and progress-management application.

> **Status:** Active **Phase 26** full-specification completion across Batches `B01`–`B10` (see [FULL_PRODUCT_COMPLETION_ROADMAP.md](FULL_PRODUCT_COMPLETION_ROADMAP.md) and [CURRENT_PROJECT_STATE.md](CURRENT_PROJECT_STATE.md)).
>
> - **Architecture & Stack:** Flutter `3.50.3` / Dart `3.14.3` local-first modular monolith using Drift relational persistence (`SQLite3MultipleCiphers` native / `WasmDatabase` Web, `PRAGMA foreign_keys = ON`), progressing to **schema v13** after Batch `B01`.
> - **Verified Conditional Builds:** **Windows x64 Portable** (`NotSigned`) and **Web/PWA (Chrome & Edge)** conditional builds are verified (with live Web deployments requiring HTTPS and security response headers; public release remains on hold).
> - **In Progress:** Full-specification completion across Batches `B01`–`B10`, including remaining platform/OS adapters (`B04`), manual Narrator/NVDA screen-reader walkthrough and Chrome DDC resolution (`B05`), localization & in-app diagnostics (`B06`), optional E2EE sync (`B07`), PDF/XLSX exports & drag-and-drop (`B08`), Authenticode signing & live hosting/AI checks (`B09`), and remaining OS targets — Windows ARM64, Linux, macOS, Android, iOS, and ChromeOS (`B10`).

## Core Principles

- **Local-First & Offline-Capable:** Full functionality without accounts, subscriptions, or required external servers.
- **Data Integrity First:** Relational storage with foreign keys, transactions, and verified backup/restore.
- **Privacy & Security by Design:** No tracking/telemetry SDKs, AI disabled by default, redacted diagnostics.
- **Configurable Product Identity:** Final public name is undecided (`Everpath` is provisional only; not hardcoded).

## Documentation Map

- [PROJECT_OVERVIEW.md](PROJECT_OVERVIEW.md) — Vision, boundaries, and priorities
- [MASTER_SPECIFICATION.md](MASTER_SPECIFICATION.md) — Authoritative functional & non-functional baseline
- [ARCHITECTURE.md](ARCHITECTURE.md) — Modular monolith layers and dependency rules
- [TECHNOLOGY_DECISIONS.md](TECHNOLOGY_DECISIONS.md) — Stack choices, plugin evaluations, and PoC status
- [DATABASE_DESIGN.md](DATABASE_DESIGN.md) — Conceptual relational schema and data invariants
- [SECURITY_AND_PRIVACY.md](SECURITY_AND_PRIVACY.md) — Threat model summary and security controls
- [UX_UI_SPECIFICATION.md](UX_UI_SPECIFICATION.md) — Design system, navigation, and accessibility
- [DEVELOPMENT_ROADMAP.md](DEVELOPMENT_ROADMAP.md) — Phased delivery plan (Phases 00–14)
- [TASK_TRACKER.md](TASK_TRACKER.md) — Active work items and statuses
- [TESTING_STRATEGY.md](TESTING_STRATEGY.md) — Verification pyramid and failure testing
- [ACCEPTANCE_CRITERIA.md](ACCEPTANCE_CRITERIA.md) — Definition of Done and release gates
- [DECISION_LOG.md](DECISION_LOG.md) — Summary index of Architecture Decision Records
- [CURRENT_PROJECT_STATE.md](CURRENT_PROJECT_STATE.md) — Exact continuation state
- [FULL_PRODUCT_COMPLETION_ROADMAP.md](FULL_PRODUCT_COMPLETION_ROADMAP.md) — Full-specification completion roadmap (Batches B01–B10)
- [REQUIREMENTS_TRACEABILITY_MATRIX.csv](REQUIREMENTS_TRACEABILITY_MATRIX.csv) — Requirement-to-implementation and verification traceability matrix
- [UPDATED_PROJECT_DECISION_LEDGER.md](UPDATED_PROJECT_DECISION_LEDGER.md) — Reconciled ADR ledger and Phase 25+ decision register
- [docs/agent/PROJECT_RULES.md](docs/agent/PROJECT_RULES.md) — Permanent engineering & agent rules

## License

Licensed under the [Apache License, Version 2.0](LICENSE).

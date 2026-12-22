# ADR-0009: Optional Privacy-Gated AI Provider Abstraction & Deterministic AI-Independent Automation

**Status:** Accepted  
**Date:** 2026-12-22  
**Phase:** Phase 13 — Optional AI & Automation  

## Context

Phase 13 introduces an optional **Intelligent Assistant** (`AiAssistantService`) and a **Deterministic Automation Engine** (`AutomationEngineService`) while preserving zero mandatory accounts, zero external cost/credit gates, offline-first operation, strict pure-Dart domain isolation, and existing Windows Developer Mode plugin restrictions (`ADR-0007`).

## Decisions

1. **AI Off by Default & Replaceable Provider Abstraction (`lib/domain/services/ai_provider_contract.dart`):**
   - `AiPreferencesConfig.assistantEnabled` defaults to `false` (`AiProviderKind.disabled`).
   - All intelligence features use the abstract `AiProviderAdapter` contract without leaking provider SDKs into domain or UI logic.
   - Implemented providers: `LocalHeuristicAiProvider` (zero-download offline rule parser, explicitly labeled `No LLM` rather than neural inference) and `OpenAiCompatibleAiProvider` over conditional `AiHttpTransport` (`dart:io` `HttpClient` natively; `dart:js_interop` `fetch` + `AbortController` on Web), supporting user-hosted loopback endpoints (`http://127.0.0.1:...` / `localhost` / `[::1]`) or opt-in external HTTPS endpoints with zero automatic fallback between providers.
   - Local neural weight runtimes (`llama.cpp` / ONNX FFI) are not bundled automatically; loopback HTTP endpoints cleanly decouple local inference runtimes and preserve binary size & cross-platform compatibility.
2. **Ephemeral Secrets & Granular Context Privacy (`AiSessionKeyVault`, `AiSecurityPolicy`):**
   - Provider API keys live solely in RAM inside `aiSessionKeyVaultProvider` and are never written to SQLite, logs, error banners, or backups.
   - `privateNotes`, `journalEntries`, and `attachments` are excluded by default and require both settings opt-in and per-request dialog confirmation; `securityConfiguration` is permanently unexportable (`neverExportable = true`).
   - AI output is treated strictly as untrusted data (`AiSecurityPolicy.parseUntrustedResponse` strips scripts/SQL/commands and clamps fields), producing `AiProposalDraft`s that require explicit user review (`applyReviewedProposal`) through `DomainFoundationService` / `FocusRoutineService`.
3. **AI-Independent Deterministic Automation (`AutomationEngineService`):**
   - Automation rules use typed triggers, typed deterministic condition operators, and typed actions classified strictly into Risk Levels 1–4 (`AutomationRiskLevel`). Level 4 destructive/private-export actions are unconditionally rejected in `AutomationPolicy.validateRule` and at execution time.
   - Every execution claims a unique `idempotency_key` (`UNIQUE` index `idx_auto_exec_idempotency`), checks correlation-chain loop prevention (`maxCorrelationDepth = 3`), enforces hourly execution caps, and persists compensating undo metadata (`undoExecution`).
   - On desktop/Web targets without OS background daemon APIs, scheduled triggers evaluate deterministically on foreground app startup (`StorageBootstrapNotifier.initialize`) and explicit manual evaluation without inventing missed background executions.
4. **Schema v12 (`AppDatabase.schemaVersion => 12`, 59 relational tables + `notes_fts`):**
   - Adds `ai_preferences`, `ai_conversations`, `ai_messages`, `automation_rules`, and `automation_executions`, mapped cleanly under `BackupModuleCategory.aiAndAutomation` in `BackupBundleCodec`.

## Consequences

- Full core tracking, backup/restore, search, analytics, and automation operate completely offline when AI is disabled or unreachable.
- Native live external LLM HTTP calls are verified deterministically via fake `AiHttpTransport` mocks; live third-party endpoints remain opt-in user-verified at runtime (`connect-src 'self'` CSP remains locked on Web builds).

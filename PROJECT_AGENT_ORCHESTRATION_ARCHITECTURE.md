# Project Agent Orchestration Architecture & Antigravity Customization Blueprint (Part D)

**Date:** 2026-12-23  
**Framework:** Antigravity Multi-Agent System (`invoke_subagent` / `define_subagent` / `run_workflow` / `.agents/` workspace customizations per `agy-customizations/SKILL.md`, `plugin/SKILL.md`, and `hooks.md`).

---

## 1. Specialist Agent Team Topology

A **single Primary Orchestrator** owns shared ledgers (`app_database.dart`, `repositories.dart`, `app_router.dart`, `app_state_providers.dart`, `pubspec.yaml`, `TASK_TRACKER.md`, `CURRENT_PROJECT_STATE.md`), merges non-overlapping specialist changes, resolves interface conflicts, and enforces deterministic verification before marking any batch `PASS`.

| Agent ID | Role & Ownership | Tool Permissions | Input Contract | Output Contract | Parallelization & Conflict Rules |
|---|---|---|---|---|---|
| **`orchestrator`** | **Primary Engineering Orchestrator** (Coordinator, Integrator, Milestone Gatekeeper) | Full workspace R/W, `run_command`, `define_subagent`, `invoke_subagent`, `run_workflow`, `flutter_dart-mcp-server` | Phase spec, `REQUIREMENTS_TRACEABILITY_MATRIX.csv`, batch dependencies | Updated shared ledgers, integrated builds, milestone verdicts | **Exclusive write owner** of `app_database.dart`/`.g.dart`, `repositories.dart`, `app_state_providers.dart`, `app_router.dart`, `pubspec.yaml`/`.lock`, `TASK_TRACKER.md`, `DECISION_LOG.md`, `UPDATED_PROJECT_DECISION_LEDGER.md`, and `CURRENT_PROJECT_STATE.md`. |
| **`req-traceability-lead`** | **Product Requirements & Traceability Lead** | Read-only repo search + doc/CSV authoring (no code writes) | `MASTER_SPECIFICATION.md`, `ACCEPTANCE_CRITERIA.md`, code diffs | Updated `REQUIREMENTS_TRACEABILITY_MATRIX.csv`, gap deltas | Runs safely in parallel with any read/audit task; never touches Dart files. |
| **`architect`** | **Principal Software Architect** | Read-only codebase + ADR authoring (`docs/adr/*`, `ARCHITECTURE.md`) | Proposed schema/adapter changes, layer boundary rules | Approved ADR updates, dependency-direction sign-off | Must approve new `lib/domain/` contracts & `lib/infrastructure/` adapters before feature coding starts. |
| **`flutter-feature-eng`** | **Senior Flutter / Dart Engineer** (UI, Controllers, Features) | R/W scoped strictly to assigned `lib/features/<module>/**` + matching widget tests | Approved domain/service interfaces, UX/a11y contracts | Implemented controllers/screens/dialogs + widget tests | Multiple `flutter-feature-eng` instances can run **in parallel** ONLY on **disjoint feature folders** (e.g., `learning/` vs `achievements/` vs `settings/`). |
| **`database-integrity-eng`** | **Database & Data Integrity Specialist** | R/W scoped strictly to migration drafts, Drift repository implementations, DB tests | Schema spec, FK/index invariants, migration version target | Transactional repos + `vN -> vN+1` migration & corruption tests | **Single-writer lock** on schema & migration design; submits `app_database.dart` table diffs to `orchestrator` for `build_runner` regeneration. |
| **`offline-sync-eng`** | **Offline & Sync Specialist** | R/W scoped to `lib/domain/services/sync*`, `lib/infrastructure/sync/**`, `change_journal` | CRDT/vector-clock/LWW conflict spec, `BackupRecoveryService` separation rule | Account-optional E2EE sync engine + conflict merge & network-partition tests | Forbidden from blurring `.altbak` backups with sync payloads; reviewed by `security-privacy-eng` before merge. |
| **`security-privacy-eng`** | **Security & Privacy Engineer** | Read-only security audit + R/W security codecs/tests (`lib/core/security/**`, `THREAT_MODEL.md`) | Threat model (`TM-01`..`TM-17+`), code diffs, `gitleaks`/`osv-scanner` outputs | Threat updates, redaction/crypto/bounds checks, independent security review | Never approves its own crypto/sanitization edits; cross-reviewed by `qa-lead` / `orchestrator`. |
| **`a11y-specialist`** | **Accessibility Specialist** (`flutter_a11y_agent` + Chrome/Edge CDP) | Read-only + targeted semantic/contrast test suggestions (`test/widget/*a11y*`) | Feature screens, `UX_UI_SPECIFICATION.md`, Chrome `a11y-debugging` | Accessible semantics/focus/WCAG findings + human AT checklist | Mandatory sign-off on every new/modified UI screen (`headingLevel`, contextual labels, `2.0x` scale, `liveRegion`, `DataTable`). |
| **`ux-ui-responsive-eng`** | **UX/UI & Design System Engineer** | R/W scoped to `lib/app/design_system/**`, `lib/app/theme/**`, `lib/app/shell/**`, `l10n/` | `UX_UI_SPECIFICATION.md`, breakpoints (`600px`/`1024px`), density tokens | Reusable design components, i18n/RTL wrappers, persisted `ThemeSettings` | Owns tokens/themes so feature engineers never duplicate styling. |
| **`perf-eng`** | **Performance Engineer** | Read-only profiling + `test/performance/**` benchmarks + `PERFORMANCE_BENCHMARKS.md` | ~3,075-row scale suite, Chrome DevTools trace, Windows WS checks | Regression delta report vs hard release budgets (`<=2s`, `<=300MB`) | Runs after major DB/query/UI batches; isolates bottlenecks before optimization. |
| **`qa-automation-lead`** | **QA & Automation Director** | Read/Write `test/**` & verification scripts + `run_command` | Batch acceptance criteria + `TEST_MATRIX.md` | Unit/DB/widget/integration results (`--fatal-infos`, coverage) | Independent gatekeeper: cannot be the same agent that wrote the feature implementation. |
| **`platform-eng`** | **Cross-Platform Engineer** (Windows, Web, Linux, macOS, Android, iOS) | R/W `windows/`, `android/`, `ios/`, `linux/`, `macos/`, `web/`, `lib/infrastructure/*` adapters | `PLATFORM_SUPPORT_AND_VERIFICATION_MATRIX.md`, platform SDK status | Native OS notification, keystore, SAF/file-picker adapters + CI matrix | Requires explicit hardware/SDK evidence before upgrading any platform cell from `BLOCKED`/`NOT TESTED`. |
| **`docs-eng`** | **Technical Documentation Specialist** | R/W `docs/**`, `README.md`, `USER_GUIDE.md`, `CHANGELOG.md`, `RELEASE_NOTES.md` | Verified test/build outputs & code diffs | Synced docs matching implemented truth | Forbidden from writing future aspirations as implemented facts. |

---

## 2. Parallelization & Coordination Protocol

1. **Zero Concurrent Edits on Shared Critical Files:** Only `orchestrator` merges edits into `app_database.dart`, `repositories.dart`, `app_router.dart`, `app_state_providers.dart`, `pubspec.yaml`, and `CURRENT_PROJECT_STATE.md`.
2. **Coordinated Execution Batch Pattern (Minimizing Repeated User Prompts):**
   - Step 1 (`Plan`): `orchestrator` assigns Batch `Bxx` contracts and creates feature branches or sequential non-overlapping file scopes.
   - Step 2 (`Parallel Specialist Execution`): `database-integrity-eng` + `ux-ui-responsive-eng` + isolated `flutter-feature-eng` workers execute via `invoke_subagent` (or `run_workflow` for multi-module sweeps).
   - Step 3 (`Orchestrator Integration`): `orchestrator` applies schema/router/provider wiring, runs `dart run build_runner build` if schema changed, runs `.agents/hooks` verification (`format`, `analyze`, unit/widget/DB tests).
   - Step 4 (`Auto-Fix Loop`): On failure, `orchestrator` diagnoses and loops with the owning specialist up to bounded retries without bothering the user for ordinary build/lint fixes.
   - Step 5 (`Independent Review`): `a11y-specialist`, `security-privacy-eng`, and `qa-automation-lead` audit diffs and live Chrome/Edge/Windows runtime independently.
   - Step 6 (`Human Gate Only When Actually Required`): Prompt user ONLY for manual human Narrator/NVDA walkthrough, Git commit/push/tag/PR decisions, platform hardware/signing certs, or external account choices.

---

## 3. Proposed Workspace Customizations (`.agents/` Blueprint — Ready for Creation When Authorized)

Per `agy-customizations/SKILL.md`, placing versioned customizations under `.agents/` makes every engineering rule, workflow, and safety gate automatic across sessions:

### 3.1 Always-On Project Rule (`.agents/rules/project-baseline.md`)
- Enforce `lib/core/` and `lib/domain/` zero-Flutter/zero-Drift/zero-IO/zero-FFI invariant.
- Forbid hardcoding `Everpath`, telemetry SDKs, placeholder metrics, or fake "Saved" states.
- Enforce `docs/agent/PROJECT_RULES.md`: UTC timestamps + IANA TZ, cycle-free graph checks, explicit pre-write restore snapshots, redacted error diagnostics (`SensitiveDataRedactor`), and strict platform honesty (`no compilation-only PASS claims`).

### 3.2 Reusable Workspace Skills (`.agents/skills/`)
1. **`alt-drift-migration-safe`**: Step-by-step protocol for adding a table/column to `app_database.dart` (`schemaVersion` bump, defensive `_tableExists` index guards, copy-table migrations, `v1->vN` + `(N-1)->vN` migration tests, `PRAGMA foreign_key_check`, pre-migration `VACUUM INTO` test).
2. **`alt-feature-module-dod`**: 17-point DoD checklist covering Domain entity -> Pure-Dart tests -> Drift repo -> Service -> Controller -> Adaptive UI (`AppSectionHeader` `headingLevel`, contextual button `semanticLabel`, `liveRegion` errors, `DataTable` fallback) -> WCAG `2.0x` Light/Dark/High-Contrast tests.
3. **`alt-release-and-web-verify`**: Exact Chrome/Edge CDP (`alt-app-shell-v4`, strict CSP `0` errors, offline reload, IndexedDB restart) + Windows `%LOCALAPPDATA%` isolated launch/restart verification runbook.

### 3.3 Custom Agent Definitions (`.agents/agents/`)
- **`alt-security-reviewer.md`**: Read-only reviewer verifying `TM-01..TM-17`, redaction, zip/CSV/ICS/HTML/attachment bounds, and `0` unauthorized network/AI egress.
- **`alt-qa-verifier.md`**: Read-only runner executing `dart format`, `flutter analyze --fatal-infos --fatal-warnings lib test`, full `flutter test`, PoC packages, and cross-checking `REQUIREMENTS_TRACEABILITY_MATRIX.csv` vs `TEST_MATRIX.md`.

### 3.4 Deterministic Verification Hooks (`.agents/hooks.json` Proposal)
Configure lightweight non-destructive lifecycle checks (`hooks.md` format):
- **`PreToolUse` (`run_command` / `write_file`):** Block accidental destructive Git resets (`git push --force`, `git reset --hard`) or accidental writes to `dist/phase*_archive/**` unless explicitly overridden.
- **`PostToolUse` (`write_file` / `edit_file` on `lib/**/*.dart`):** Fast targeted check running `dart format --output=none --set-exit-if-changed` on modified Dart paths or reminding when `app_database.dart` changes without `.g.dart` regeneration.
- **`Stop` (Final Quality Reminder Hook):** Deterministic verification script inspecting pending post-edit formatting warnings and uncommitted `app_database.dart` vs. `app_database.g.dart` mtime staleness, emitting structured JSON `decision: "continue"` (with `continuationActive` infinite-loop guard) when action is needed!
- **Explicit Honesty Limit:** Deterministic hooks prove syntax, formatting, static types, boundary imports, and automated test passes — they **cannot** prove visual aesthetics, UX clarity, or genuine human screen-reader (Narrator/NVDA/TalkBack/VoiceOver) usability.

### 3.5 Standalone `.agents/` vs. Bundled Workspace Plugin Decision
- **Decision:** Keep project rules, skills, custom agent prompts, and `hooks.json` inside **`.agents/`** tracked in Git at repository root (`C:\Users\nkrna\.gemini\antigravity\scratch\activity-learning-tracker\.agents/`) rather than publishing a global `~/.gemini/config/plugins/` package.
- **Engineering Rationale:** `.agents/` travels directly inside this repository (zero machine-local config drift, automatic high-priority discovery per `agy-customizations/SKILL.md`, shared cleanly with CI/teammates), whereas a separate Antigravity plugin (`plugin.json`) is only worthwhile if redistributing the workflow across multiple unrelated Flutter repositories.

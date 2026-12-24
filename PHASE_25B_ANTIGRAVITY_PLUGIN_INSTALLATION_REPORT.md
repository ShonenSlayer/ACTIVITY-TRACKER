# Phase 25B — Antigravity Complete Development Plugin Installation & Verification Report

**Project:** Activity & Learning Tracker  
**Workspace:** `C:\Users\nkrna\.gemini\antigravity\scratch\activity-learning-tracker`  
**Date:** 2026-12-23  
**Task Scope:** Tooling & plugin inventory audit, verification, security/privacy classification, and 13-role orchestration mapping (zero application source, schema, dependency, `.git`, `.agents/`, or release artifact edits).

---

## 1. Live Plugin Inventory & Environment Inspection

Live runtime inspection (`exa.language_server_pb.LanguageServerService/GetAllPlugins`, `list_plugin_accounts`, `search_marketplace`, `C:\Users\nkrna\.gemini\config\plugins\`, and host CLI inspection) verified **6 of the 9** recommended plugins currently installed and active (`51` total skills across installed plugins), plus `1` disabled built-in entry:

1. **`Dart and Flutter`** (`flutter` v1.0.9, `Flutter Team`, `BSD-3-Clause`, `https://github.com/flutter/agent-plugins`)
   - **Status:** Installed (`isBuiltin: true`, `disabled: false`).
   - **Catalog ID:** `antigravity-plugins-official/plugin/flutter`.
   - **Verified Contents:** `25` skills, `1` custom agent (`agents/a11y_agent.md` -> runtime subagent `flutter_a11y_agent`), `1` rule (`rules/flutter-hot-reload.md` / `.mdc`), and `mcp_config.json` powering active MCP server `flutter_dart-mcp-server` with `14` lazy tools (`analyze_files`, `dtd`, `flutter_driver_command`, `get_runtime_errors`, `hot_reload`, `hot_restart`, `lsp`, `pub`, `pub_dev_search`, `read_package_uris`, `rip_grep_packages`, `roots`, `vm_service`, `widget_inspector`).
   - **Accounts:** None declared (`No installed plugins declare account sign-ins`).

2. **`Chrome DevTools`** (`chrome-devtools-plugin` v1.14.0, `Chrome DevTools Team`, `Apache-2.0`, `https://github.com/ChromeDevTools/chrome-devtools-mcp`)
   - **Status:** Installed (`isBuiltin: true`, `disabled: false`).
   - **Catalog ID:** `antigravity-plugins-official/plugin/chrome-devtools-plugin`.
   - **Verified Contents:** `7` skills (`a11y-debugging`, `chrome-devtools`, `cookie-debugging`, `debug-optimize-lcp`, `inspect-in-devtools`, `memory-leak-debugging`, `troubleshooting`), `0` custom agents, `0` rules, `0` hooks. No `mcp_config.json` or `.mcp.json` exists under `C:\Users\nkrna\.gemini\config\plugins\chrome-devtools-plugin\`; browser automation in this runtime currently executes via the dedicated `browser` subagent rather than direct `chrome-devtools` MCP server tools in the root agent context.
   - **Accounts:** None declared.

3. **`Modern Web Guidance`** (`modern-web-guidance-plugin` v1.0.5, `Google Chrome`, `Apache-2.0`, `https://github.com/GoogleChrome/modern-web-guidance`)
   - **Status:** Installed via Marketplace UI card (`disabled: false`).
   - **Catalog ID:** `antigravity-plugins-official/plugin/modern-web-guidance-plugin`.
   - **Verified Contents:** `2` skills (`chrome-extensions`, `modern-web-guidance`), policy file `policies/modern-web-guidance.toml`, `gemini-extension.json`. Zero account sign-in or external source upload.

4. **`Superpowers`** (`superpowers` v7.0.2-agy.a9b6a98c, `Jesse Vincent`, `MIT`, `https://github.com/obra/superpowers`)
   - **Status:** Installed via Marketplace UI card (`disabled: false`).
   - **Catalog ID:** `antigravity-plugins-partners/plugin/superpowers`.
   - **Verified Contents:** `15` skills (`brainstorming`, `diagnosing-superpowers`, `dispatching-parallel-agents`, `executing-plans`, `finishing-a-development-branch`, `receiving-code-review`, `requesting-code-review`, `subagent-driven-development`, `systematic-debugging`, `test-driven-development`, `using-git-worktrees`, `using-superpowers`, `verification-before-completion`, `writing-plans`, `writing-skills`), `hooks/hooks.json`, `AGENTS.md`, `GEMINI.md`. Zero account sign-in or external source upload.

5. **`Context7`** (`context7` v1.0.1, `Upstash`, `MIT`, `https://github.com/upstash/context7`)
   - **Status:** Installed via Marketplace UI card (`disabled: false`).
   - **Catalog ID:** `antigravity-plugins-partners/plugin/context7`.
   - **Verified Contents:** `1` skill (`context7-mcp`), `mcp_config.json` targeting `https://mcp.context7.com/mcp`. No account sign-in declared in `list_plugin_accounts`; isolated documentation lookup queries only.

6. **`GitHub`** (`github` v0.0.18, official Antigravity plugin)
   - **Status:** Installed via Marketplace UI card (`disabled: false`) and **OAuth connected**.
   - **Catalog ID:** `antigravity-plugins-official/plugin/github`.
   - **Verified Contents:** `1` skill (`github`), configures official `gh` CLI with OAuth2 authentication (`connected as ShonenSlayer`; scopes `repo, read:org, gist, workflow`; domains `api.github.com`, `github.com`, `release-assets.githubusercontent.com`, `results-receiver.actions.githubusercontent.com`).

7. **Additional Built-in Plugin State Observed:**
   - `swarm` (`isBuiltin: true`, `disabled: true`, `0` skills/agents/rules/hooks).

---

## 2. Installation Boundary & Actions Executed

An explicit engineering/security boundary governs Marketplace installations from agent runs:

1. **Restricted RPCs & Config Policy (`plugin/SKILL.md`):** `JetboxWriteState`, `DeletePlugin`, and `InstallCustomization` are explicitly restricted from `run_command` subprocesses, and agents are forbidden from hand-editing `~/.gemini/config/config.json`.
2. **Marketplace Policy (`search_marketplace`):** Agents never install Marketplace entries directly; instead, verified `<plugin-card catalog-id="..."></plugin-card>` cards let the user explicitly approve and add plugins in Antigravity UI.
3. **Host CLI Inspection (`run_command`):** `agy` and `antigravity` are not installed on `PATH`. `C:\Users\nkrna\AppData\Local\Programs\Antigravity IDE\bin\antigravity-ide.cmd --help` exposes VS Code extension management (`--install-extension`) and `--add-mcp <json>`, not Antigravity Marketplace plugin installation (`agy plugin install`).
4. **Actual Execution Outcome:** Using the verified Marketplace UI cards presented during this session, the user installed **Modern Web Guidance (`v1.0.5`)**, **Superpowers (`v7.0.2-agy.a9b6a98c`)**, **Context7 (`v1.0.1`)**, and **GitHub (`v0.0.18`, OAuth connected as `ShonenSlayer`)**, bringing verified installed plugins to **6 of 9**. No restricted subprocess bypasses were attempted.

---

## 3. Final Status of All Nine Recommended Plugins

| # | Plugin | Verified Marketplace ID | Publisher / Tier | Observed State | Action Classification | Account / External Data / Cost Notes |
|---|---|---|---|---|---|---|
| 1 | **Dart and Flutter** | `antigravity-plugins-official/plugin/flutter` | Google / Official (BSD-3-Clause, free) | **INSTALLED & ACTIVE (`v1.0.9`)** | Verified intact | Local toolchain + `flutter_dart-mcp-server`; no account required. |
| 2 | **Chrome DevTools** | `antigravity-plugins-official/plugin/chrome-devtools-plugin` | Google Chrome DevTools Team / Official (Apache-2.0, free) | **INSTALLED & ACTIVE (`v1.14.0`)** | Verified intact | `7` skills verified; browser tasks run via `browser` subagent; no account required. |
| 3 | **Modern Web Guidance** | `antigravity-plugins-official/plugin/modern-web-guidance-plugin` | Google / Official (`GoogleChrome/modern-web-guidance`, free) | **INSTALLED & ACTIVE (`v1.0.5`)** | Verified via `GetAllPlugins` & disk | `2` skills; offline local semantic/BM25 guidance (`0` external API keys, `0` source uploads). |
| 4 | **Superpowers** | `antigravity-plugins-partners/plugin/superpowers` | Partner (`obra/superpowers` / Jesse Vincent, MIT, free) | **INSTALLED & ACTIVE (`v7.0.2-agy.a9b6a98c`)** | Verified via `GetAllPlugins` & disk | `15` skills; local planning, TDD, debugging, and subagent workflow skills; `0` paid tier or account required. |
| 5 | **Context7** | `antigravity-plugins-partners/plugin/context7` | Partner / Upstash (MIT, free tier) | **INSTALLED & ACTIVE (`v1.0.1`)** | Verified via `GetAllPlugins` & disk | `1` skill + `mcp_config.json` (`https://mcp.context7.com/mcp`); prompts and source stay local, isolated doc queries hit Context7 API. |
| 6 | **GitHub** | `antigravity-plugins-official/plugin/github` | Google / Official (free) | **INSTALLED & AUTHENTICATED (`v0.0.18`)** | Verified via `GetAllPlugins`, `list_plugin_accounts` & disk | `1` skill + `gh` CLI; connected via OAuth2 as `ShonenSlayer` (`repo, read:org, gist, workflow`). |
| 7 | **Android CLI** | `antigravity-plugins-official/plugin/android-cli-plugin` | Google / Official (free) | **NOT INSTALLED** | **Ready for User UI Install** (Deferrable until Android phase) | Wraps local Android SDK / emulator / `acli` tooling; no account required, though Android SDK/device environment is still needed separately. |
| 8 | **Graphify** | `antigravity-plugins-partners/plugin/graphify` | Partner (`Graphify-Labs/graphify-antigravity`) | **NOT INSTALLED — HELD** | **Blocked on Privacy / Local Alternative Decision** | Official Marketplace plugin connects via `app.graphify.com` OAuth to hosted MCP (`https://api.graphify.com/mcp`) and indexes repository code externally. Local CLI alternative (`uv tool install graphifyy` + local MCP) exists if keeping indexing strictly local. |
| 9 | **Qodo** | `antigravity-plugins-partners/plugin/qodo` | Partner (`qodo.ai`, formerly CodiumAI) | **NOT INSTALLED — HELD** | **Blocked on Account, Credit Tier & Code-Upload Approval** | Requires Qodo account sign-in, sends code diffs/snippets to Qodo review servers, and uses a workspace credit model (~250 monthly credits on free tier, paid Pro Teams/Enterprise plans beyond free quota). |

---

## 4. Verification Evidence Collected

| Check | Outcome | Evidence Summary |
|---|---|---|
| Live IDE plugin RPC (`GetAllPlugins` outside sandbox) | **PASSED** | Returned `6` active plugins: `chrome-devtools-plugin` (`7` skills), `context7` (`1` skill), `flutter` (`25` skills, `1` agent, `1` rule), `github` (`1` skill), `modern-web-guidance-plugin` (`2` skills), `superpowers` (`15` skills), plus `swarm` (`disabled: True`). |
| Plugin account check (`list_plugin_accounts`) | **PASSED** | Verified `plugin github, provider github (oauth2): connected as ShonenSlayer; CLIs: gh; scopes: repo, read:org, gist, workflow`. |
| Live Marketplace lookup (`search_marketplace`) | **PASSED** | Verified exact catalog IDs across all 9 target entries. |
| Local manifest & skill inspection | **PASSED** | Verified `plugin.json` and on-disk directories for `flutter` (`1.0.9`), `chrome-devtools-plugin` (`1.14.0`), `modern-web-guidance-plugin` (`1.0.5`), `superpowers` (`7.0.2-agy.a9b6a98c`), `context7` (`1.0.1`), `github` (`0.0.18`), and all `51` (`25 + 7 + 2 + 15 + 1 + 1`) skill folders. |
| Host CLI check (`antigravity-ide.cmd --help`) | **PASSED** | Confirmed VS Code extension and `--add-mcp` switches exist, while `agy plugin install` CLI does not exist on this machine. |
| MCP server verification (`<mcp_servers>` + `mcp_config.json`) | **PASSED** | Confirmed `flutter_dart-mcp-server` exposes `14` lazy tools cleanly in session context and `context7/mcp_config.json` configures `https://mcp.context7.com/mcp`. |

---

## 5. Compatibility, Overlap & Value Analysis

1. **Zero Detected File/Tool Collisions Among Recommended Set:**
   - `Dart and Flutter` + `Modern Web Guidance` + `Android CLI` are mutually complementary across mobile, Windows/Web Flutter, and PWA/CSP behavior.
2. **Notable Process & Subagent Overlaps to Manage Explicitly:**
   - **Superpowers vs. Workspace `.agents/` (`PROJECT_AGENT_ORCHESTRATION_ARCHITECTURE.md`):** Superpowers' TDD/subagent planning skills complement the repo's `.agents/` design cleanly, but `.agents/rules/project-baseline.md` MUST remain authoritative so generic Superpowers worktree/commit prompts never bypass our explicit user-authorization gate on Git commits, branches, or `app_database.dart` single-writer ownership.
   - **Qodo vs. Local Review Subagents (`qa-automation-lead` / `security-privacy-eng` / `alt-security-reviewer`):** Our existing repository verification suite (`flutter analyze --fatal-infos --fatal-warnings lib test`, architecture boundary tests, `gitleaks`, `osv-scanner`, CodeQL) plus specialist local subagents already provide zero-cost, zero-egress independent review. Installing Qodo is optional unless you explicitly want Qodo's hosted PR/diff review and approve its account & free credit limits.
   - **Graphify Hosted Plugin vs. Local Code Graph (`graphifyy`) vs. Built-in `flutter_dart-mcp-server`:** For a `~144`-file Flutter repository, `flutter_dart-mcp-server` (`lsp`, `rip_grep_packages`, `read_package_uris`, `analyze_files`) plus `rg` already provides accurate static symbol & reference resolution offline. If graph-based impact traversal is desired without external code indexing, a strictly local `graphifyy` CLI MCP configuration is safer than `antigravity-plugins-partners/plugin/graphify`'s hosted `api.graphify.com` indexing.

---

## 6. Support Mapping to the 13-Role Engineering Organization

Mapping against `PROJECT_AGENT_ORCHESTRATION_ARCHITECTURE.md`:

| Orchestration Role ID(s) | Supported Today (Installed Plugins + Built-in Subagents) | Incremental Benefit from Pending Plugins |
|---|---|---|
| `orchestrator`, `req-traceability-lead`, `docs-eng` | `self`, `research`, workspace tools (`run_workflow`, `invoke_subagent`) | `Superpowers` adds structured TDD/plan hygiene; `GitHub` reads remote CI/PR state directly. |
| `architect`, `database-integrity-eng`, `offline-sync-eng` | `flutter_dart-mcp-server` (`lsp`, `analyze_files`, `read_package_uris`, `rip_grep_packages`), `dart-*` skills | `Context7` gives version-pinned API lookup (e.g., Drift/Riverpod/GoRouter/crdt/cryptography); local `graphifyy` (if preferred over hosted Graphify) adds dependency-graph traversal. |
| `flutter-feature-eng`, `ux-ui-responsive-eng` | `Dart and Flutter` (`flutter-*` skills, `hot_reload`, `widget_inspector`, `dtd`) | `Modern Web Guidance` sharpens Web/PWA offline, IndexedDB/OPFS fallback, and responsive HTML/CSP verification. |
| `a11y-specialist` | `flutter_a11y_agent` + `Chrome DevTools` (`a11y-debugging`) + `browser` subagent | Already well-supported for automated checks; human Narrator/NVDA/TalkBack walkthrough remains mandatory for final WCAG compliance. |
| `security-privacy-eng`, `qa-automation-lead` | `dart-collect-coverage`, `dart-run-static-analysis`, `flutter-add-integration-test`, `research` review | Optional `Qodo` (only if authorized) adds secondary diff review; GitHub CI (`gitleaks`, `osv-scanner`, CodeQL) covers PR security checks. |
| `perf-eng` | `Chrome DevTools` (`debug-optimize-lcp`, `memory-leak-debugging`), `vm_service`, `flutter_driver_command` | `Modern Web Guidance` complements Web CWV/PWA startup optimization. |
| `platform-eng` | `Dart and Flutter` (`dart-setup-ffi-assets`, `dart-use-ffigen`) + `browser` subagent | `Android CLI` assists when Android build/emulator verification becomes active; `GitHub` assists CI/Actions monitoring. |

---

## 7. Remaining User Actions Required to Complete the 9-Plugin Setup

Six of the nine target plugins are now installed and verified (`Dart and Flutter`, `Chrome DevTools`, `Modern Web Guidance`, `Superpowers`, `Context7`, and `GitHub`). Three entries remain uninstalled pending your choice/authorization:

1. **Ready Safe Local Tooling (Zero Cost, No Account):**
   - `antigravity-plugins-official/plugin/android-cli-plugin` (**Android CLI** — add now or when starting Android device/emulator builds)
2. **Explicit Privacy / Tier Decisions Required Before Installing:**
   - **Graphify (`antigravity-plugins-partners/plugin/graphify`):** Decide whether to authorize external hosted repository indexing via `app.graphify.com` OAuth (`api.graphify.com/mcp`), OR skip the hosted plugin and keep code indexing strictly local (or rely on `flutter_dart-mcp-server` LSP + local search).
   - **Qodo (`antigravity-plugins-partners/plugin/qodo`):** Decide whether to create/connect a Qodo account and send code diffs externally within Qodo's free monthly credit limit (~250 credits/month), OR skip Qodo and rely on local independent review subagents + existing CI security gates.

---

## 8. Recommended Immediate Next Step

1. Add `Android CLI` if you want Android CLI tooling ready now, and confirm your decision on **Graphify** (skip hosted / use local CLI) and **Qodo** (skip / authorize free tier).
2. Proceed to **Phase 26 — Workspace Orchestration Customization (`.agents/`) & Execution Wave 1 Kickoff** per `PROJECT_AGENT_ORCHESTRATION_ARCHITECTURE.md` and `MASTER_IMPLEMENTATION_ORCHESTRATION_PLAN.md` (with `Modern Web Guidance`, `Superpowers`, `Context7`, and authenticated `GitHub` now immediately active).

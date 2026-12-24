# Phase 26A — Antigravity Plugin Runtime Verification Report

**Project:** Activity & Learning Tracker  
**Workspace:** `C:\Users\nkrna\.gemini\antigravity\scratch\activity-learning-tracker`  
**Verification Date:** 2026-12-23T16:40+05:30  
**Scope:** Independent live runtime verification of all installed plugins, MCP servers, skills, custom agents, accounts, permissions, and session availability prior to constructing `.agents/` and executing Batch `B01`.

---

## 1. Executive Summary

Live inspection across `GetAllPlugins` RPC, `list_plugin_accounts`, `C:\Users\nkrna\.gemini\config\plugins\`, `C:\Users\nkrna\.gemini\antigravity\mcp\`, and live tool invocations proves:

- **`6` of `9`** target plugins are installed, enabled, and **operational in this active conversation without requiring a restart**:
  1. `Dart and Flutter` (`flutter` `v1.0.9`) — Built-in, active (`25` skills, `flutter_a11y_agent`, `1` rule, `flutter_dart-mcp-server` with `14` lazy tools verified live).
  2. `Chrome DevTools` (`chrome-devtools-plugin` `v1.14.0`) — Built-in, active (`7` skills; live browser CDP runs through built-in `browser` subagent).
  3. `Modern Web Guidance` (`modern-web-guidance-plugin` `v1.0.5`) — Active (`2` skills; local offline guidance, zero accounts/egress).
  4. `Superpowers` (`superpowers` `v7.0.2-agy.a9b6a98c`) — Active (`15` skills available immediately; local hooks/scripts/workflows).
  5. `Context7` (`context7` `v1.0.1`) — Active (`1` skill + `context7_context7` MCP server with `resolve-library-id` & `query-docs` verified live).
  6. `GitHub` (`github` `v0.0.18`) — Active and OAuth-authenticated as `ShonenSlayer` (`gh.cmd auth status`, `gh pr list`, `gh run list` verified live).
- **`3` of `9`** entries are **not installed** and were intentionally **not** auto-installed or bypassed:
  7. `Android CLI` (`antigravity-plugins-official/plugin/android-cli-plugin`) — Not installed; host also lacks Android SDK/`android` CLI (deferred cleanly to Batch `B10`).
  8. `Graphify` (`antigravity-plugins-partners/plugin/graphify`) — Not installed; held due to external hosted code indexing (`api.graphify.com/mcp`). Safe local replacement: `flutter_dart-mcp-server` LSP + `Select-String`.
  9. `Qodo` (`antigravity-plugins-partners/plugin/qodo`) — Not installed; held due to external code diff upload & credit-tier requirements. Safe local replacement: `Superpowers` review skills + independent local subagent + CI checks.
- **Additional Built-In Entry:** `swarm` (`isBuiltin: true`, `disabled: true`, `0` skills/agents/rules/hooks).

---

## 2. Detailed Verification Matrix (All 9 Plugins)

| # | Plugin | Installed & Active | Version & Publisher | Verified Skills / Agents / MCP | Auth & Data-Sharing Behavior | Works Now (No Restart)? | Safe Alternative If Missing |
|---|---|---|---|---|---|---|---|
| 1 | **Dart and Flutter** (`flutter`) | **Yes** (`isBuiltin: true`) | `1.0.9` — Flutter Team (`BSD-3-Clause`) | `25` skills, `1` custom agent (`flutter_a11y_agent`), `1` rule (`flutter-hot-reload`), MCP `flutter_dart-mcp-server` (`14` tools) | No account sign-in; local Dart toolchain & DTD/VM service only | **Yes** (`analyze_files` & `flutter_a11y_agent` available immediately) | N/A |
| 2 | **Chrome DevTools** (`chrome-devtools-plugin`) | **Yes** (`isBuiltin: true`) | `1.14.0` — Chrome DevTools Team (`Apache-2.0`) | `7` skills (`a11y-debugging`, `chrome-devtools`, `cookie-debugging`, `debug-optimize-lcp`, `inspect-in-devtools`, `memory-leak-debugging`, `troubleshooting`); `0` agents/rules/MCPs mounted at root | No account sign-in; drives local Chrome/Edge CDP via `browser` subagent | **Yes** (skills + `browser` subagent live) | Use `browser` subagent for Web/PWA checks |
| 3 | **Modern Web Guidance** (`modern-web-guidance-plugin`) | **Yes** | `1.0.5` — Google Chrome (`Apache-2.0`) | `2` skills (`modern-web-guidance`, `chrome-extensions`), `policies/modern-web-guidance.toml`, `0` agents/MCPs | No account sign-in; `0` external API keys or source uploads (local offline BM25/semantic search) | **Yes** (`SKILL.md` skills loaded in prompt) | N/A |
| 4 | **Superpowers** (`superpowers`) | **Yes** | `7.0.2-agy.a9b6a98c` — Jesse Vincent (`MIT`) | `15` skills (`using-superpowers`, `writing-plans`, `test-driven-development`, `verification-before-completion`, `requesting-code-review`, etc.), `hooks/hooks.json` | No account sign-in; local execution (`SessionStart` hook activates on new sessions, all `15` skills active now) | **Yes** (all `15` skills active now) | N/A |
| 5 | **Context7** (`context7`) | **Yes** | `1.0.1` — Upstash (`MIT`) | `1` skill (`context7-mcp`), MCP `context7_context7` (`resolve-library-id`, `query-docs` -> `https://mcp.context7.com/mcp`) | No account sign-in declared; prompts and repo files stay local, only isolated library/topic queries hit Context7 API | **Yes** (verified live with `/websites/drift_simonbinder_eu`) | Local `pub_dev_search` & SDK docs |
| 6 | **GitHub** (`github`) | **Yes** | `0.0.18` — Antigravity Official (`antigravity-plugins-official`) | `1` skill (`github`), `scripts/gh.cmd` launcher (`C:\Users\nkrna\.gemini\config\plugins\github\skills\github\scripts\gh.cmd`) | **OAuth2 connected as `ShonenSlayer`** (`scopes: repo, read:org, gist, workflow`; `domains: api.github.com, github.com, ...`); no secret token printed | **Yes** (`gh.cmd auth status`, `gh pr list`, `gh run list` verified live inside sandbox) | N/A |
| 7 | **Android CLI** (`android-cli-plugin`) | **No** (`installed: false`) | Marketplace official (`antigravity-plugins-official/plugin/android-cli-plugin`) | Not mounted (`0` active tools/skills) | Zero account/subscription if added later; host lacks `android` CLI/SDK (`NOT_FOUND`) | N/A (not installed) | Deferred to Batch `B10` (Android SDK phase) |
| 8 | **Graphify** (`graphify`) | **No** (`installed: false`) | Marketplace partner (`antigravity-plugins-partners/plugin/graphify`) | Not mounted (`0` active tools/skills) | **External hosted code indexing** (`api.graphify.com/mcp` via `app.graphify.com` OAuth) — held to protect private local workspace policy | N/A (not installed) | `flutter_dart-mcp-server` (`lsp`, `analyze_files`, `rip_grep_packages`) + local `Select-String` |
| 9 | **Qodo** (`qodo`) | **No** (`installed: false`) | Marketplace partner (`antigravity-plugins-partners/plugin/qodo`) | Not mounted (`0` active tools/skills) | **External code diff upload + credit quota** (`~250/mo` free tier, paid beyond) — held | N/A (not installed) | Independent local review subagent + `Superpowers` review skills + CI `analyze`/`gitleaks`/`osv-scanner` |

---

## 3. Observed Runtime Tests Executed During Phase 26A

1. **`GetAllPlugins` RPC & Disk Verification:** Confirmed `51` active skills across `6` enabled plugins (`flutter` `25`, `superpowers` `15`, `chrome-devtools-plugin` `7`, `modern-web-guidance-plugin` `2`, `context7` `1`, `github` `1`) and verified `swarm` (`disabled: true`).
2. **`list_plugin_accounts`:** Verified OAuth2 session for `github` (`ShonenSlayer`, scopes `repo, read:org, gist, workflow`) and `0` account sessions required for the other `5` plugins.
3. **`github` Plugin Live CLI Test (`gh.cmd`):**
   - `gh.cmd auth status` exited `0` (`Logged in to github.com account ShonenSlayer (GH_TOKEN)`).
   - `gh.cmd pr list --repo ShonenSlayer/ACTIVITY-TRACKER --state all` returned all `9` open Dependabot PRs (`#1`–`#9`).
   - `gh.cmd run list --repo ShonenSlayer/ACTIVITY-TRACKER` returned recent CI & Security runs cleanly.
4. **`context7_context7` MCP Live Test:**
   - `resolve-library-id` for `libraryName: "drift"` returned `/websites/drift_simonbinder_eu` cleanly.
   - `query-docs` on `/websites/drift_simonbinder_eu` for schema migrations executed live without error.
5. **`flutter_dart-mcp-server` MCP Live Test:**
   - Registered workspace root via `roots` (`command: "add"`, URI `file:///C:/Users/nkrna/.gemini/antigravity/scratch/activity-learning-tracker` -> `Success`).
   - Invoked `analyze_files` on `lib/app/bootstrap/app_state_providers.dart` -> completed cleanly with `No errors` (`34s`). *(Note: calling `analyze_files` before registering `roots` fails cleanly with `"No roots set"`.)*
6. **Host CLI Binary Inspection:**
   - `flutter` (`C:\development\flutter\bin\flutter.bat`) and `dart` (`C:\development\flutter\bin\dart.bat`) present; `gitleaks`, `osv-scanner`, and `android` remain absent on local `PATH` (security scans run remotely in `.github/workflows/security.yml` via `gh` Actions verification).

---

## 4. Usage Policy Going Forward

- **Flutter / Dart / DB Work:** Use `flutter_dart-mcp-server` + `Dart and Flutter` skills + `Context7` (for Drift / Riverpod / GoRouter API lookups — never pass secrets, keys, or private notes into Context7 queries).
- **Web / PWA Work:** Consult `Modern Web Guidance` + `Chrome DevTools` skills + `browser` subagent.
- **GitHub Read / CI / PR Inspection:** Use `gh.cmd` through the GitHub plugin (`never` merge/close PRs, commit, push, tag, or publish releases without explicit user authorization).
- **Workflow Hygiene:** Follow `Superpowers` TDD/verification discipline bounded strictly by `.agents/` project ownership & Git authorization rules.

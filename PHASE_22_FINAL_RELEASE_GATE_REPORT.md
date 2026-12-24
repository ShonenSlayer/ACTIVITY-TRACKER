# Phase 22 — Final Release Gate Closure & Release Candidate Preparation

**Date:** 2026-12-23 (`16:00+05:30`)  
**Product:** Activity & Learning Tracker (`v1.0.0+1`, DB Schema `v12`)  
**Workspace:** `C:\Users\nkrna\.gemini\antigravity\scratch\activity-learning-tracker`  
**Repository:** `https://github.com/ShonenSlayer/ACTIVITY-TRACKER.git`

---

## 1. Verified Repository Baseline (Stage A)

- **Branch & Sync:** `main` (`12d7656f3fd91c547301fa827474d60756584d00`) is synchronized identically with `origin/main` (`12d7656f3fd91c547301fa827474d60756584d00`).
- **Original Release Tag (`v1.0.0+1`):** Object `d455cc863d10a621d257d3044d4582515d58b95d` → targets initial commit `be6cabfdbe642043f8c102de944298bff15c7545` (preserved unchanged).
- **Verified Local Release Packages (`dist/` — unmodified):**
  - `activity_learning_tracker-v1.0.0+1-windows-x64-portable.zip`: `15,361,887` B — SHA-256 `2a3368a38616c8aed2b9465bc9e868a3f4d47502fdadc14b92a5b430deadfbcb` (`NotSigned`)
  - `activity_learning_tracker-v1.0.0+1-web-pwa.zip`: `15,631,156` B — SHA-256 `944a597a2039e169f7c6d2486a4830f610560d5f74f73ca7d4e26b94c44d51d6`
- **Preserved Audit & Working-Tree Reports:**
  - [PHASE_19_FINAL_RELEASE_READINESS_AUDIT.md](PHASE_19_FINAL_RELEASE_READINESS_AUDIT.md) (`26,235` B)
  - [PHASE_20_DEPENDABOT_REVIEW.md](PHASE_20_DEPENDABOT_REVIEW.md) (`14,667` B)
  - [PHASE_20_RELEASE_BLOCKER_REGISTER.md](PHASE_20_RELEASE_BLOCKER_REGISTER.md) (`7,703` B)
  - [PHASE_21_RELEASE_BLOCKER_RESOLUTION_REPORT.md](PHASE_21_RELEASE_BLOCKER_RESOLUTION_REPORT.md) (`18,692` B)
  - Plus uncommitted Phase 20 doc updates in `CURRENT_PROJECT_STATE.md`, `TASK_TRACKER.md`, `CHANGELOG.md`, and `docs/testing/TEST_MATRIX.md`.
- **Dependabot PR Heads (`git ls-remote origin refs/pull/*/head`):** Verified in Phase 22 that all `9` PR head SHAs (`#1` `ee272d67...` through `#9` `6d5b409c...`) remain unchanged on remote.

---

## 2. Dependency & Security Decisions (Stage B — Prioritized Plan)

No PRs were merged, closed, approved, or modified. Prioritized execution plan once authorized:

| Priority | PR(s) | Scope & Security / Compatibility Impact | Affects Release Binaries? | CI Evidence | Minimal Recommended Action |
|---|---|---|---|---|---|
| **P1 (Security)** | **#1** & **#2** (`github/codeql-action/init` & `/analyze` `3.39.7`→`4.39.7`) | Fixes **`GHSA-r4rr-x8p7-qv2x`** (token exposure) & **`GHSA-xxjw-29hm-5vc9`** (CodeQL CLI). Incompatible when merged separately (`v4` vs `v3` mismatch). | **No** (CI YAML only) | **FAILED** `CodeQL Analysis` individually | **Close `#1` and `#2`**; apply **one combined commit/PR** upgrading both `init` and `analyze` to `@536ab0cf61cdc964bbc218ac93b5274e7c297b2c # v4.39.7` and group `codeql-action/*` in `.github/dependabot.yml`. |
| **P2 (CI Maint, Clean)** | **#5** (`actions/checkout` `4.4.0`→`7.0.1`) | Node 24 migration + hardened fork PR checkout behavior. SHA-pinned (`3d3c42e5...`). | **No** | **6/6 PASS** (already rebased on `12d7656`, `mergeable_state=clean`) | **Merge `#5` immediately.** |
| **P3 (CI Maint, Rebase)** | **#3** (`gitleaks-action` `2.3.9`→`3.0.0`), **#4** (`upload-artifact` `4.6.2`→`7.0.2`) | Node 24 readiness (`#3`) and `@actions/artifact` v6.3.1 (`#4`, 3-major jump across Web + Windows uploads). | **No** | Passed Security/Windows; `Ubuntu CI` failed on stale `be6cabf` base | **Rebase `#3` and `#4` onto `12d7656`**, verify green full `CI` & `Security Checks` (especially Web artifact upload on `#4`), then **merge**. |
| **P4 (Optional App/Dev Bumps)** | **#8** (`go_router` `18.2.0`→`18.2.1`), **#6** (`material_ui` `1.13.0`→`1.14.0`), **#9** (`build_runner` `2.17.1`→`2.17.2`) | Routine updates (`0` OSV CVEs against current `pubspec.lock`). `#6` & `#8` modify runtime dependencies (`44` & `12` imports); `#9` is `dev_dependencies` only. | **Yes (`#6`, `#8`) / No (`#9`)** | Stale `be6cabf` base | Either **ship verified Phase 17 `dist/*.zip` frozen for `v1.0.0+1`/`+2`**, OR rebase `#6`, `#8`, `#9` after CI PRs, validate `86/86` tests, and **rebuild & re-verify `.zip`s** as `v1.0.1`. |
| **P5 (Defer)** | **#7** (`cupertino_icons` `1.0.9`→`2.0.0`) | Routine major asset bump (`0` OSV CVEs, `0` direct Dart imports). Unnecessary churn during `v1.0` freeze. | **Yes** | Stale `be6cabf` base | **Defer `#7`** to post-`v1.0` `v1.1.0` maintenance cycle. |

---

## 3. Accessibility Verification Results (Stage C)

### 3.1 Automated & Programmatic Evidence (`VERIFIED`) vs. Human Screen-Reader Scope (`NOT VERIFIED`)

- **Automated Flutter Widget & WCAG Suite (`VERIFIED`):** `86/86` tests pass (`flutter test`), including `accessibility_hardening_test.dart` (`meetsGuideline` at `2.0x` text scale across Light, Dark, High-Contrast Light & High-Contrast Dark, `AppSectionHeader` `headingLevel=1`, contextual `AppSecondaryButton`, reduced-motion linear progress indicators) and `keyboard_accessibility_test.dart` (`Tab`/`Shift+Tab`, `Alt+B`, `Ctrl+K`, modal `Escape` dismissal, zero focus traps).
- **Live Browser Multi-Screen AXTree & Keyboard Checks in Edge `156.0.4314.58` (`VERIFIED`):**
  - `Tab` key dispatch moved focus across semantic nodes (`FLT-SEMANTICS` → `Dashboard` → `Sample Preview`). *(Note: headless Edge CDP key simulation without focused native OS canvas did not invoke Flutter Web `Alt+B` / `Ctrl+K` global shortcut handlers, whereas those shortcuts are verified in `keyboard_accessibility_test.dart`.)*
  - Real ARIA heading landmarks verified across Stage C screens:
    - **Dashboard (`/`):** `88` AX nodes, `2` headings (`"Activity & Learning Tracker"`, `"Home"`)
    - **Learning Center (`/#/learning`):** `146` AX nodes, `5` headings
    - **Goals (`/#/goals`):** `139` AX nodes, `5` headings
    - **Projects & Tasks (`/#/projects`):** `157` AX nodes, `5` headings
    - **Calendar (`/#/calendar`):** `161` AX nodes, `3` headings (`"Calendar & Unified Schedule TZ: UTC..."`)
    - **Notes & Journal (`/#/notes`):** `153` AX nodes, `3` headings (`"Notes & Journal Local-first notes..."`)
    - **Analytics (`/#/analytics`):** `165` AX nodes, `5` headings
    - **Settings (`/#/settings`):** `135` AX nodes, `4` headings
  - Dialog validation (`'Title is required.'`) verified live in Phase 21 Edge AXTree.
- **Human Interactive Windows Narrator / NVDA Screen-Reader Testing (`NOT VERIFIED`):**
  - `C:\Windows\System32\Narrator.exe` exists (`NVDA` absent); Phase 21 confirmed Win32 UIA exposes `ControlType.Pane:FLUTTERVIEW` (`1` node) when no active screen reader registers `WM_GETOBJECT` / `SPI_GETSCREENREADER`, and **genuine interactive human audio verification was not executed in this automated session**.
  - **WCAG 2.2 AA compliance is NOT claimed.**

### 3.2 Mandatory Human Narrator / NVDA Tester Checklist (`RB-02`)
1. **Launch & Initial Announcement:** Start extracted `activity_learning_tracker.exe`, press `Win + Ctrl + Enter` to launch **Narrator** (or start **NVDA**), and verify title + `"Dashboard"` announcement.
2. **Navigation & Keyboard-Only Order:** Press `Tab` / `Shift+Tab` through the sidebar rail/drawer, verify visible focus ring on every destination, toggle sidebar (`Alt + B`), and confirm `Ctrl + K` places focus cleanly into `/#/search`.
3. **Dashboard Landmarks:** In Narrator Scan Mode (`CapsLock + Space`), jump via `H` between `Dashboard`, `Daily overview`, `Quick actions`, `Today's activities`, `Upcoming schedule`.
4. **Activities & Validation:** Navigate to `/#/activities`, submit empty **Quick Create** (`"Title is required."` announced automatically), create an activity, and verify contextual `"Edit ..."` / `"Archive ..."` button labels.
5. **Learning, Goals/Projects, Calendar, Focus, Notes, Analytics, Settings:** Verify course/lesson links on `/#/learning`, goal/Kanban transition buttons on `/#/goals` & `/#/projects`, grid navigation on `/#/calendar`, timer live announcements & Distraction-Free progress on `/#/focus`, Markdown headings/checklists on `/#/notes`, `DataTable` metric alternatives on `/#/analytics`, and theme/password `errorText` announcements on `/#/settings` & `/#/settings/data`.
6. **High Contrast & Reduced Motion:** Toggle Windows High Contrast (`Alt + Left Shift + PrintScreen`) and Windows `Animation effects = Off`; verify legible contrast and calm non-animated progress states.

---

## 4. Windows Signing & Controlled Distribution Assessment (Stage D)

- **Observed Binary State:** `sqlite3mc.dll` (`2,223,104` B), `flutter_windows.dll` (`21,333,504` B), and `activity_learning_tracker.exe` (`91,136` B) are **`NotSigned`**. `signtool.exe` (`10.0.26100.0`) exists on disk; **`0`** certificates exist locally.
- **Certificate, Trust, Signing & Cost Considerations (Informational — No Purchase Performed):**
  - **Requirements:** Must use a publicly trusted CA certificate — never self-signed. Under current CA/B Forum rules, standard **OV** and **EV** Code Signing certificates require hardware token / HSM / cloud KMS custody (~US\$100–\$400+/yr typical commercial market range), while **Microsoft Azure Trusted Signing** offers cloud-backed short-lived public-trust certificates for eligible organizations/individual developers where supported (~US\$9.99+/mo base tier).
  - **SmartScreen Trust:** Unrecognized newly issued OV certs (and all unsigned `.exe`s) still show Windows SmartScreen warnings until reputation builds; EV certificates or Azure Trusted Signing establish faster SmartScreen acceptance.
  - **Bottom-Up Signing & Verification Sequence:**
    1. `signtool sign /fd SHA256 /tr http://timestamp.digicert.com /td SHA256 /a .\sqlite3mc.dll`
    2. `signtool sign /fd SHA256 /tr http://timestamp.digicert.com /td SHA256 /a .\flutter_windows.dll`
    3. `signtool sign /fd SHA256 /tr http://timestamp.digicert.com /td SHA256 /a .\activity_learning_tracker.exe`
    4. Verify each binary: `signtool verify /pa /v <file>` (confirming `Valid` chain + RFC 3161 timestamp).
- **Controlled Portable Evaluation:** The existing unsigned portable archive (`2a3368a3...`) is **acceptable for controlled pilot/reviewer distribution ONLY** when accompanied by `SHA256SUMS.txt` and an explicit notice disclosing: (a) unsigned SmartScreen prompt, (b) Windows Developer Mode OFF disabling OS keystore & native toast plugins (`ADR-0007`), and (c) pending human Narrator audit. It is **not** ready for general public unwarned distribution.

---

## 5. Web Hosting Evaluation & Operator Instructions (Stage E)

### 5.1 Hosting Comparison (Zero-Cost Core Philosophy Preserved)

| Criterion | **Cloudflare Pages (Recommended Managed)** | **Netlify (Static)** | **Self-Hosted Nginx / Caddy (Recommended Sovereign)** |
|---|---|---|---|
| **Zero-Cost Availability** | Free tier (unlimited bandwidth, generous build/static serving) | Free starter tier (`100 GB/mo` bandwidth cap) | Free open-source Nginx/Caddy on user-owned VPS/server (infra cost only if no existing server) |
| **HTTPS** | Automatic managed TLS (`*.pages.dev` or custom domain) | Automatic managed TLS | Automatic Let's Encrypt TLS (native in Caddy, Certbot for Nginx) |
| **Custom HTTP Headers** | Full control via static `_headers` file at ZIP root | Full control via static `_headers` file | Full control via `add_header` / `header` directives |
| **Strict CSP (`frame-ancestors 'none'`)** | Fully supported (`<meta>` + HTTP `CSP` header) | Fully supported | Fully supported |
| **Hash SPA Routing (`/#/...`)** | Native (hash routes resolve against `/index.html`; `404` fallback optional) | Native | Native (`try_files $uri /index.html;`) |
| **SW Compatibility (`alt-app-shell-v4`)** | Supports `Cache-Control: no-cache, no-store, must-revalidate` on `offline_sw.js`/`sw_register.js`/`index.html` | Supported via `_headers` rules | Supported via `location` / `header` path matchers |
| **Storage / Bandwidth Limits** | Free: 25 MiB max per file (`canvaskit.wasm` is `7.3 MB` — fits easily); unlimited bandwidth | Free: 100 GB/month soft limit | Controlled strictly by operator host |
| **Privacy & Account Requirement** | Requires deployer Cloudflare account; edge CDN access logs exist per operator policy (app itself sends `0` telemetry) | Requires deployer Netlify account; edge logs on Netlify infra | **Zero third-party SaaS account**; 100% operator-controlled logs |

*(Note: Standalone GitHub Pages without a reverse proxy is unsuitable because it cannot inject `frame-ancestors 'none'`, `X-Frame-Options: DENY`, or `X-Content-Type-Options: nosniff` HTTP response headers.)*

### 5.2 Simplest Recommended Hosting & Exact Operator Deployment Steps

**Recommendation:** Use **Cloudflare Pages (Direct Upload)** for the simplest zero-cost public HTTPS deployment with full security headers, **OR** **Self-Hosted Caddy/Nginx** for total zero-third-party sovereignty.

#### Operator Steps (Cloudflare Pages Direct Upload from Verified `activity_learning_tracker-v1.0.0+1-web-pwa.zip`)
1. Extract `dist/activity_learning_tracker-v1.0.0+1-web-pwa.zip` after verifying its SHA-256 equals `944a597a2039e169f7c6d2486a4830f610560d5f74f73ca7d4e26b94c44d51d6`.
2. Add a root `_headers` file (from `docs/deployment/WEB_DEPLOYMENT_SECURITY.md`) alongside `index.html`:
   ```text
   /*
     Content-Security-Policy: default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; font-src 'self' data:; worker-src 'self' blob:; connect-src 'self' blob: data:; object-src 'none'; base-uri 'self'; form-action 'self'; frame-ancestors 'none';
     X-Frame-Options: DENY
     X-Content-Type-Options: nosniff
     Strict-Transport-Security: max-age=31536000; includeSubDomains
     Referrer-Policy: no-referrer
     Permissions-Policy: camera=(), microphone=(), geolocation=(), payment=(), usb=()

   /offline_sw.js
     Cache-Control: no-cache, no-store, must-revalidate

   /sw_register.js
     Cache-Control: no-cache, no-store, must-revalidate

   /index.html
     Cache-Control: no-cache, no-store, must-revalidate

   /flutter_bootstrap.js
     Cache-Control: no-cache, no-store, must-revalidate

   /version.json
     Cache-Control: no-cache, no-store, must-revalidate
   ```
3. Upload the extracted directory via Cloudflare Pages **Direct Upload** (no source build secrets needed on host).
4. Post-deploy verify over HTTPS (`curl -I` + Chrome/Edge DevTools): HTTP `200`, all 6 security headers present, `alt-app-shell-v4` SW active (`31` cached entries), offline reload working, `0` CSP/console errors.

---

## 6. Release Version & Tag Strategy (Stage F)

- **Preserve Immutable History:** Leave `v1.0.0+1` (`d455cc86...` → `be6cabf...`) untouched permanently.
- **Recommended Next Release Candidate Tag (Do Not Create Until Authorized):**
  - If shipping the **already-verified Phase 17 binaries untouched** after committing Phase 20–22 docs and workflow Dependabot PRs (`#5`, paired `codeql-action` `v4.39.7`, `#3`, `#4`): cut annotated tag **`v1.0.0+2`** (`pubspec.yaml` version remains `1.0.0` with build metadata `+2` or release notes referencing commit alignment on green CI `main`).
  - If merging **runtime Pub dependency updates (`#6` `material_ui`, `#8` `go_router`)**: bump `pubspec.yaml` to **`1.0.1+1`**, rebuild & re-verify Windows + Web `.zip` artifacts (`SHA256SUMS.txt`), and tag **`v1.0.1+1`**.

---

## 7. Final Distribution Readiness Matrix (Stage G)

| Target | Decision | Supporting Evidence & Exact Remaining Conditions |
|---|---|---|
| **Windows x64 Portable** | **`CONDITIONALLY READY`** | Verified `86/86` tests, Windows CI (`157247508718`), isolated `%LOCALAPPDATA%` persistence (`2a3368a3...`). **Remains conditional** on explicit disclosure of unsigned binary status (`NotSigned`), Dev Mode OFF (`ADR-0007` disabled OS keystore/toast plugins), and pending human Narrator walkthrough. |
| **Windows x64 Signed** | **`NOT IMPLEMENTED`** | `signtool.exe` (`10.0.26100.0`) available; **`0` Authenticode certificates provisioned**. Held until CA certificate procurement & bottom-up signing. |
| **Web/PWA Chrome** | **`CONDITIONALLY READY`** | Verified Chrome `159` strict CSP, Ubuntu CI (`157247508349`), `alt-app-shell-v4` offline SW, AXTree headings, `0` errors (`944a597a...`). **Remains conditional** on production host HTTP headers (`_headers` / Nginx) and pending human screen-reader walkthrough. |
| **Web/PWA Edge** | **`CONDITIONALLY READY`** | Verified live **Edge `156.0.4314.58`** across all `14` routes, desktop/tablet/mobile breakpoints, `alt-app-shell-v4` offline reload, dialog validation, live Stage C module AX headings, and IndexedDB restart persistence (`0` errors). **Remains conditional** on same production HTTP headers & human AT walkthrough. |
| **Windows Installer** | **`NOT IMPLEMENTED`** | `iscc.exe` / `candle.exe` unprovisioned; installer script/MSI deferred past `v1.0.0`. |
| **Full Multi-Platform Distribution** | **`BLOCKED`** | Windows ARM64, Linux Desktop, macOS, Android, iOS toolchains/runners unprovisioned; ChromeOS `NOT IMPLEMENTED`. |

---

## 8. Remaining Blockers

1. **HIGH (Public Desktop Trust):** Windows binaries unsigned (`NotSigned`); `0` signing certificates.
2. **HIGH (WCAG 2.2 AA Claim):** Interactive human **Narrator / NVDA** walkthrough unexecuted (`NOT VERIFIED`).
3. **MEDIUM (Deployer Infra):** Production HTTPS Web server HTTP response headers (`_headers` / Nginx) required on live host.
4. **MEDIUM (Repo / CI Hygiene):** Phase 20–22 docs remain uncommitted locally; Dependabot PR **#5** ready to merge, **`GHSA-r4rr-x8p7-qv2x` / `GHSA-xxjw-29hm-5vc9`** require paired `codeql-action` `v4.39.7` replacement of **#1 & #2**, and **#3/#4/#6/#8/#9** await rebase onto `12d7656`.
5. **MEDIUM / DEFERRED:** Release tag strategy (`v1.0.0+2` vs `v1.0.1+1`), Windows Developer Mode OFF plugins (`ADR-0007`), unprovisioned OS targets.

---

## 9. Exact External Actions Requiring Explicit User Authorization

1. Commit and push Phase 20–22 documentation (`CURRENT_PROJECT_STATE.md`, `TASK_TRACKER.md`, `CHANGELOG.md`, `docs/testing/TEST_MATRIX.md`, `PHASE_19`–`PHASE_22` reports).
2. Merge Dependabot PR **#5**, close **#1 & #2** and push paired `codeql-action` `v4.39.7` fix, and rebase/validate **#3, #4** (plus decide freeze vs merge/rebuild for **#6, #8, #9**).
3. Human execution of the Section 3.2 Windows **Narrator / NVDA** checklist.
4. Decision on Authenticode certificate procurement, Web host selection (Cloudflare Pages vs self-hosted Nginx/Caddy), next annotated tag (`v1.0.0+2` or `v1.0.1+1`), and eventual GitHub Release / binary publication approval.

---

## 10. Final Release Recommendation (Gate Answer)

**Is Activity & Learning Tracker ready for its first *controlled* v1.0 release?**

- **YES — strictly for a FIRST CONTROLLED v1.0 RELEASE** across three verified targets:
  1. **Windows x64 Portable** — `dist/activity_learning_tracker-v1.0.0+1-windows-x64-portable.zip` (`2a3368a38616c8aed2b9465bc9e868a3f4d47502fdadc14b92a5b430deadfbcb`) with explicit SmartScreen/unsigned, Dev-Mode OFF OS-plugin, and pending human-AT disclosures.
  2. **Web/PWA Chrome** — `dist/activity_learning_tracker-v1.0.0+1-web-pwa.zip` (`944a597a2039e169f7c6d2486a4830f610560d5f74f73ca7d4e26b94c44d51d6`) deployed over HTTPS behind `_headers`/Nginx security headers.
  3. **Web/PWA Edge** — same verified `activity_learning_tracker-v1.0.0+1-web-pwa.zip` (`944a597a...`) under identical HTTPS + security-header hosting conditions.
- **NO — HOLD unconditional Public GitHub Release, Signed Windows Distribution, and Full Multi-Platform Release** until: (1) Windows binaries are Authenticode-signed, (2) a human tester completes the Narrator/NVDA walkthrough, (3) Phase 20–22 docs & prioritized CI security Dependabot updates (`#5` + paired `codeql-action` `v4.39.7`) land cleanly with a post-fix release tag (`v1.0.0+2` / `v1.0.1+1`), and (4) explicit publication authorization is granted.

# Phase 20 — Release Blocker Register

**Last Updated:** 2026-12-23 (`15:45+05:30`)  
**Scope:** Activity & Learning Tracker `v1.0.0+1` (`main` @ `12d7656f3fd91c547301fa827474d60756584d00`, tag `v1.0.0+1` @ `be6cabfdbe642043f8c102de944298bff15c7545`)  
**Purpose:** Separate prerequisites needed for **controlled pilot distribution (Windows x64 Portable + Web/PWA Chrome)** from blockers gating an **unconditional public / multi-platform GitHub Release**.

---

## Tier 1 — Controlled Distribution Prerequisites (Windows x64 Portable & Web/PWA Chrome)

Controlled distribution uses the existing verified Phase 17 archives (`2a3368a3...` and `944a597a...`) with explicit limitations disclosed.

| ID | Blocker / Requirement | Severity | Current Status | Required Action & Acceptance Gate | Owner / Authorization Needed |
|---|---|---|---|---|---|
| **RB-04** | **Production Web-Host Security Response Headers** | **MEDIUM** | `CONDITIONALLY VERIFIED` (HTML `<meta>` CSP verified in Chrome `159`; Python harness tested response headers locally) | Any deployer serving `activity_learning_tracker-v1.0.0+1-web-pwa.zip` over HTTPS **must** configure `Content-Security-Policy` (`frame-ancestors 'none'`), `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`, `Strict-Transport-Security`, `Referrer-Policy: no-referrer`, `Permissions-Policy`, and `no-cache` on `offline_sw.js`/`sw_register.js`/`index.html` per [WEB_DEPLOYMENT_SECURITY.md](docs/deployment/WEB_DEPLOYMENT_SECURITY.md). | Hosting Operator / Deployer |
| **RB-05** | **Dependabot PR Triage (Security & CI Hygiene)** | **MEDIUM** | `9` open PRs reviewed (`PHASE_20_DEPENDABOT_REVIEW.md`); `0` merged | Immediately: (a) merge PR **#5** (`actions/checkout` `7.0.1`, 6/6 CI clean); (b) close **#1** & **#2** and apply a **single paired PR** upgrading both `codeql-action/init` & `codeql-action/analyze` to `@536ab0cf... # v4.39.7` (remediating `GHSA-r4rr-x8p7-qv2x` & `GHSA-xxjw-29hm-5vc9`); (c) rebase & validate **#3** & **#4**. Rebase/validate **#6, #8, #9** and defer **#7** (`cupertino_icons` `2.0.0`) unless rebuilding binaries. | User / Maintainer Authorization |
| **RB-06** | **Release Tag Strategy After Phase 18 Workflow Fixes** | **MEDIUM** | `v1.0.0+1` (`d455cc86...`) points to `be6cabf` (whose Ubuntu CI failed before `12d7656`); `main` is `12d7656` (green CI) | Decide whether: (Option 1) `v1.0.0+1` stays historical pointing to `be6cabf` (app code is identical to `12d7656`, and only a **new** patch/maintenance tag such as `v1.0.0+2` or `v1.0.1` is created once Phase 20 docs + workflow updates settle), or (Option 2) distribute Phase 17 binaries internally noting `v1.0.0+1` code parity with CI-verified `12d7656`. **Never move/overwrite `v1.0.0+1`.** | User Decision |

---

## Tier 2 — Mandatory Blockers for Unconditional Public GitHub Release (Windows + Web)

Before creating a **public GitHub Release**, uploading binaries, or claiming general public release / WCAG 2.2 AA conformance:

| ID | Blocker / Requirement | Severity | Current Status | Required Action & Acceptance Gate | Owner / Authorization Needed |
|---|---|---|---|---|---|
| **RB-01** | **Windows Authenticode Signing** | **HIGH** | `NOT IMPLEMENTED` (`Get-AuthenticodeSignature` → `NotSigned` on `activity_learning_tracker.exe`, `flutter_windows.dll`, `sqlite3mc.dll`; Windows SDK `10.0.26100.0` `signtool.exe` present on host, `0` code-signing certs in User/Machine stores) | Procure a CA-issued EV/OV or Azure Trusted Signing cert, sign bottom-up (`sqlite3mc.dll` → `flutter_windows.dll` → `activity_learning_tracker.exe`) with RFC 3161 timestamping per [WINDOWS_DISTRIBUTION_GUIDE.md](docs/releases/WINDOWS_DISTRIBUTION_GUIDE.md), verify `signtool verify /pa /v`, and publish updated `SHA256SUMS.txt`. | User Procurement & Signing Authorization |
| **RB-02** | **Manual Interactive Screen-Reader Walkthrough (Narrator / NVDA)** | **HIGH** | `NOT TESTED` (`Narrator.exe` present, `nvda.exe` missing; Phase 21 Win32 UIA query confirmed `FLUTTERVIEW` exposes only 1 root pane node without an active AT client attached; Edge/Chrome CDP AXTree `headings=2..13` verified programmatically) | Perform and record the interactive human Narrator/NVDA walkthrough defined in `PHASE_21_RELEASE_BLOCKER_RESOLUTION_REPORT.md` Section 4 across Desktop & Web/PWA; fix any discovered focus/announcement defects before claiming WCAG 2.2 AA compliance. | QA / Accessibility Tester |
| **RB-03** | **Microsoft Edge Live Runtime Verification** | **LOW (Closed for Controlled Release)** | **`RESOLVED / CONDITIONALLY READY`** (Phase 21 verified live `Edge 156.0.4314.58`: 14 routes, `alt-app-shell-v4` `31` cached, offline reload, responsive desktop/tablet/mobile, live dialog validation `Title is required.`, IndexedDB `alt_main_db` persistence of `Edge Live Activity` across browser restart, `0` console/CSP/external errors) | Remains conditional strictly on production web-host HTTP response headers (`RB-04`) and human screen-reader walkthrough (`RB-02`), same as Web/PWA Chrome. | Closed locally (`Edge 156.0.4314.58`) |
| **RB-05b** | **Post-Merge Pub Package / Doc Rebuild Gate** | **MEDIUM** | Pending (`PHASE_20_DEPENDABOT_REVIEW.md`) | Commit & push Phase 20 documentation updates (`CURRENT_PROJECT_STATE.md`, `TASK_TRACKER.md`, `CHANGELOG.md`, `TEST_MATRIX.md`, registers). If **any** `pubspec.lock` Dependabot PR (`#6`, `#8`, etc.) is merged before release, rebuild both Windows & Web `.zip` artifacts via `scripts/package_release.ps1` and re-run live runtime checks before publishing binaries. | User Authorization |

---

## Tier 3 — Deferred / Platform-Expansion Blockers (NOT Required for Controlled v1.0.0+1 Windows + Chrome Release)

Per existing product baseline and [TEST_MATRIX.md](docs/testing/TEST_MATRIX.md), missing platforms are **not** claimed as supported in `v1.0.0+1` and do not block controlled Windows Portable + Web/PWA Chrome release unless multi-platform expansion is requested:

| ID | Blocker / Target | Severity | Current Status | Required Action Before Enabling Support |
|---|---|---|---|---|
| **RB-07a** | **Windows Developer Mode OFF (`flutter_secure_storage` & Native Toasts)** | **MEDIUM** (Desktop Feature Gap) | `BLOCKED` locally (`ADR-0007`: C++ symlink plugins disabled; fallback in-app alerts & RAM-only AI keys active) | Enable Windows Developer Mode on build host or provision CI/packaging with C++ plugin support + re-verify OS keystore & Windows toast integration (`P01-03`/`P01-07`). |
| **RB-07b** | **Windows Installer (`.exe` / `.msi`)** | **LOW** (Optional) | `NOT IMPLEMENTED` (`iscc.exe` / `candle.exe` absent) | Provision Inno Setup or WiX per [WINDOWS_DISTRIBUTION_GUIDE.md](docs/releases/WINDOWS_DISTRIBUTION_GUIDE.md), build & test install/upgrade/uninstall preserving `%LOCALAPPDATA%\ActivityLearningTracker`, and sign installer. |
| **RB-07c** | **Windows ARM64, Linux Desktop, macOS, Android, iOS, ChromeOS** | **LOW / OUT OF `v1.0.0+1` SCOPE** | `BLOCKED` (ARM64/Linux/macOS/Android/iOS toolchains/runners unavailable) / `NOT IMPLEMENTED` (ChromeOS) | Provision native SDKs/runners per platform, run full DB/encryption/UI/runtime test matrices on each OS, and remove `BLOCKED`/`NOT IMPLEMENTED` classifications only after verified runs. |
| **RB-07d** | **Chrome DDC `flutter test --platform chrome` & Live HTTPS LLM Endpoint** | **LOW** (Known Test-Runner / Optional Feature Caveat) | `BLOCKED` (DDC hangs `>40s`) / `NOT VERIFIED` (`_FakeHttpTransport` mocked for external OpenAI-compatible HTTP) | Diagnose Flutter DDC test-runner timeout separately; validate optional external OpenAI-compatible HTTPS endpoints against a test server/same-origin Web proxy when enabled by opt-in users. |

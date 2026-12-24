# Phase 20 — Open Dependabot Pull Request Review

**Audit Date:** 2026-12-23 (`15:45+05:30`)  
**Repository:** `https://github.com/ShonenSlayer/ACTIVITY-TRACKER.git`  
**Main Branch Head:** `12d7656f3fd91c547301fa827474d60756584d00`  
**Total Open Dependabot PRs Reviewed:** `9` (`#1`–`#9`)  
**Action Taken:** Read-only inspection only (`0` PRs merged, closed, approved, or modified; `0` dependency files touched locally).

---

## Summary Classification Matrix

| PR | Title | Target Scope | Current → Proposed | Type | Security / Advisory | Base / CI Status | Classification |
|---|---|---|---|---|---|---|---|
| [#1](https://github.com/ShonenSlayer/ACTIVITY-TRACKER/pull/1) | Bump `github/codeql-action/init` from `3.39.7` to `4.39.7` | Workflow action (`security.yml`) | `3.39.7` (`107d1bed`) → `4.39.7` (`536ab0cf`) | Major workflow action | **Security fix (`GHSA-r4rr-x8p7-qv2x`, `GHSA-xxjw-29hm-5vc9`)** | `be6cabf` (stale); **CodeQL FAILED** (`v4` init vs `v3` analyze mismatch) + Ubuntu CI FAILED | **`CLOSE`** |
| [#2](https://github.com/ShonenSlayer/ACTIVITY-TRACKER/pull/2) | Bump `github/codeql-action/analyze` from `3.39.7` to `4.39.7` | Workflow action (`security.yml`) | `3.39.7` (`107d1bed`) → `4.39.7` (`536ab0cf`) | Major workflow action | **Security fix (`GHSA-r4rr-x8p7-qv2x`, `GHSA-xxjw-29hm-5vc9`)** | `be6cabf` (stale); **CodeQL FAILED** (`v3` init vs `v4` analyze mismatch) + Ubuntu CI FAILED | **`CLOSE`** |
| [#3](https://github.com/ShonenSlayer/ACTIVITY-TRACKER/pull/3) | Bump `gitleaks/gitleaks-action` from `2.3.9` to `3.0.0` | Workflow action (`security.yml`) | `2.3.9` (`ff98106e`) → `3.0.0` (`e0c47f4f`) | Major workflow action | Routine Node 20 → Node 24 runtime update (ahead of June/Sep 2026 deprecation) | `be6cabf` (stale); Security/Windows pass, Ubuntu CI failed on stale base | **`MERGE AFTER VALIDATION`** |
| [#4](https://github.com/ShonenSlayer/ACTIVITY-TRACKER/pull/4) | Bump `actions/upload-artifact` from `4.6.2` to `7.0.2` | Workflow action (`ci.yml`) | `4.6.2` (`ea165f8d`) → `7.0.2` (`cf430e03`) | Major workflow action (`v4`→`v7`) | Routine (`@actions/artifact` v6.3.1, HTTP 429 retries) | `be6cabf` (stale); Windows/Security pass, Ubuntu artifact upload skipped on stale base | **`MERGE AFTER VALIDATION`** |
| [#5](https://github.com/ShonenSlayer/ACTIVITY-TRACKER/pull/5) | `build(deps): bump actions/checkout from 4.4.0 to 7.0.1` | Workflow action (`ci.yml`, `security.yml`) | `4.4.0` (`11d5960a`) → `7.0.1` (`3d3c42e5`) | Major workflow action (`v4`→`v7`) | Routine + hardening (fork `pull_request_target` guard, Node 24) | **`12d7656` (cleanly rebased)**; **6/6 checks `success`** (`mergeable_state=clean`) | **`RECOMMENDED FOR MERGE`** |
| [#6](https://github.com/ShonenSlayer/ACTIVITY-TRACKER/pull/6) | Bump `material_ui` from `1.13.0` to `1.14.0` | Direct `dependencies` (`pubspec.yaml`, `pubspec.lock`) | `1.13.0` → `1.14.0` (constraint `^1.1.0` → `^1.14.0`) | Minor direct Pub package | Routine batch release (`0` OSV advisories in current lockfile) | `be6cabf` (stale); Windows/Security pass, Ubuntu CI failed on stale base | **`MERGE AFTER VALIDATION`** |
| [#7](https://github.com/ShonenSlayer/ACTIVITY-TRACKER/pull/7) | Bump `cupertino_icons` from `1.0.9` to `2.0.0` | Direct `dependencies` (`pubspec.yaml`, `pubspec.lock`) | `1.0.9` → `2.0.0` (constraint `^1.0.8` → `^2.0.0`) | **Major** direct Pub package | Routine migration to `cupertino_ui` (`0` OSV advisories in current lockfile) | `be6cabf` (stale); Windows/Security pass, Ubuntu CI failed on stale base | **`DEFER`** |
| [#8](https://github.com/ShonenSlayer/ACTIVITY-TRACKER/pull/8) | Bump `go_router` from `18.2.0` to `18.2.1` | Direct `dependencies` (`pubspec.yaml`, `pubspec.lock`) | `18.2.0` → `18.2.1` (constraint `^18.2.0` → `^18.2.1`) | Patch direct Pub package | Routine batch release (`0` OSV advisories in current lockfile) | `be6cabf` (stale); Windows/Security pass, Ubuntu CI failed on stale base | **`MERGE AFTER VALIDATION`** |
| [#9](https://github.com/ShonenSlayer/ACTIVITY-TRACKER/pull/9) | Bump `build_runner` from `2.17.1` to `2.17.2` | Direct `dev_dependencies` (`pubspec.yaml`, `pubspec.lock`) | `2.17.1` → `2.17.2` (constraint `^2.17.1` → `^2.17.2`) | Patch direct dev package | Routine perf/analyzer-14.8 build fix (`0` OSV advisories; not shipped in runtime builds) | `be6cabf` (stale); Windows/Security pass, Ubuntu CI failed on stale base | **`MERGE AFTER VALIDATION`** |

---

## Detailed PR-by-PR Evaluation

### PR #1 — `Bump github/codeql-action/init from 3.39.7 to 4.39.7`
- **Affected Dependency:** `github/codeql-action/init` (GitHub Actions workflow step in `.github/workflows/security.yml`).
- **Versions:** `107d1bed955603d0450c957e04541fd3660ec063 # v3` (`3.39.7`) → `536ab0cf61cdc964bbc218ac93b5274e7c297b2c # v4.39.7`.
- **Update Type & Advisory:** **Security fix** addressing `GHSA-r4rr-x8p7-qv2x` (token exposure risk in `codeql-action/init`) and `GHSA-xxjw-29hm-5vc9` (CodeQL CLI `< 2.27.7`).
- **Compatibility Risks:** **`init@v4` is incompatible with `analyze@v3`** inside the same `actions-codeql` job; upgrading `init` alone breaks CodeQL execution.
- **File/Lockfile Changes:** `.github/workflows/security.yml` only (`+1/-1` SHA bump). No Pub lockfiles changed.
- **CI Status & Blockers:** Based on stale commit `be6cabf` (`mergeable_state=unstable`); **`CodeQL Analysis (GitHub Actions Workflows)` FAILED**, `CodeQL` check `neutral`, `Ubuntu CI` FAILED (`stale base`), `Windows CI`/`Gitleaks`/`OSV` `success`.
- **Required Coverage:** Both `github/codeql-action/init` and `github/codeql-action/analyze` must be upgraded **together in a single commit** to `536ab0cf61cdc964bbc218ac93b5274e7c297b2c # v4.39.7` and re-validated via `Security Checks`. (Also add Dependabot `groups:` for `codeql-action/*` in `.github/dependabot.yml` to prevent future split PRs.)
- **Classification:** **`CLOSE`** (superseded by a combined single-commit `v4.39.7` upgrade of both `init` and `analyze`).

### PR #2 — `Bump github/codeql-action/analyze from 3.39.7 to 4.39.7`
- **Affected Dependency:** `github/codeql-action/analyze` (GitHub Actions workflow step in `.github/workflows/security.yml`).
- **Versions:** `107d1bed955603d0450c957e04541fd3660ec063 # v3` (`3.39.7`) → `536ab0cf61cdc964bbc218ac93b5274e7c297b2c # v4.39.7`.
- **Update Type & Advisory:** Companion security release (`GHSA-r4rr-x8p7-qv2x`, `GHSA-xxjw-29hm-5vc9`).
- **Compatibility Risks:** **`analyze@v4` fails when paired with `init@v3`**.
- **File/Lockfile Changes:** `.github/workflows/security.yml` only (`+1/-1` SHA bump).
- **CI Status & Blockers:** Based on stale `be6cabf` (`mergeable_state=unstable`); **`CodeQL Analysis` FAILED**, `Ubuntu CI` FAILED (`stale base`), `Windows CI`/`Gitleaks`/`OSV` `success`.
- **Required Coverage:** Same combined paired upgrade (`init` + `analyze` @ `v4.39.7`) + green `Security Checks` run.
- **Classification:** **`CLOSE`** (cannot pass independently; close alongside #1 and apply a combined `v4.39.7` PR/commit).

### PR #3 — `Bump gitleaks/gitleaks-action from 2.3.9 to 3.0.0`
- **Affected Dependency:** `gitleaks/gitleaks-action` in `.github/workflows/security.yml`.
- **Versions:** `ff98106e4c7b2bc287b24eaf42907196329070c7 # v2` (`2.3.9`) → `e0c47f4f8be36e29cdc102c57e68cb5cbf0e8d1e # v3.0.0`.
- **Update Type & Advisory:** Major runtime migration (`node20` → `node24` ahead of GitHub's Node 20 deprecation timeline). Release notes state zero input/output changes.
- **Compatibility Risks:** Low; still requires `GITHUB_TOKEN` only on personal repos (remains unchanged). Must verify Node 24 runner compatibility against `12d7656`.
- **File/Lockfile Changes:** `.github/workflows/security.yml` (`+1/-1`).
- **CI Status & Blockers:** `base_sha: be6cabf` (`mergeable_state=unstable`): `Gitleaks`, `OSV`, `CodeQL`, `Windows CI` `success`; `Ubuntu CI` failed on stale base.
- **Required Coverage:** Rebase onto `12d7656`, verify green `Security Checks` (`Gitleaks Secret Scan`) and `Ubuntu CI`.
- **Classification:** **`MERGE AFTER VALIDATION`**

### PR #4 — `Bump actions/upload-artifact from 4.6.2 to 7.0.2`
- **Affected Dependency:** `actions/upload-artifact` in `.github/workflows/ci.yml` (`2` jobs: Web + Windows).
- **Versions:** `ea165f8d65b6e75b540449e92b4886f43607fa02 # v4` (`4.6.2`) → `cf430e030ddbb5b0abf93d22962f4752f3646cd9 # v7.0.2`.
- **Update Type & Advisory:** Routine multi-major jump (`v4` → `v7`, HTTP 429 retry fix, `@actions/artifact` v6.3.1).
- **Compatibility Risks:** Moderate (3-major-version delta across Ubuntu/Windows artifact uploads; Ubuntu upload step was skipped in the failed `be6cabf` run). Check for context conflicts since `12d7656` edited `.github/workflows/ci.yml`.
- **File/Lockfile Changes:** `.github/workflows/ci.yml` (`+2/-2`).
- **CI Status & Blockers:** `base_sha: be6cabf` (`mergeable_state=unstable`): `Windows CI`, `Gitleaks`, `OSV`, `CodeQL` `success`; `Ubuntu CI` failed at stale `Static analysis` before reaching artifact upload.
- **Required Coverage:** Rebase onto `12d7656`, run full `CI` ensuring both `Upload Web release artifact` and `Upload Windows x64 portable artifact` succeed and remain downloadable.
- **Classification:** **`MERGE AFTER VALIDATION`**

### PR #5 — `build(deps): bump actions/checkout from 4.4.0 to 7.0.1`
- **Affected Dependency:** `actions/checkout` across `.github/workflows/ci.yml` (`2` steps) and `.github/workflows/security.yml` (`3` steps).
- **Versions:** `11d5960a326750d5838078e36cf38b85af677262 # v4` (`4.4.0`) → `3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1`.
- **Update Type & Advisory:** Routine/hardening workflow bump (`node24` runtime, fork PR checkout guards on `pull_request_target`/`workflow_run`).
- **Compatibility Risks:** Minimal — retains SHA pinning (`3d3c42e5...`), no application source/lockfile impact, compatible with `fetch-depth: 0` in `secret-scan`.
- **File/Lockfile Changes:** `.github/workflows/ci.yml` (`+2/-2`) and `.github/workflows/security.yml` (`+3/-3`).
- **CI Status & Blockers:** **Cleanly rebased on `12d7656`** (`mergeable: true`, `mergeable_state: clean`). **All 6 checks passed:** `Ubuntu CI`, `Windows CI`, `Gitleaks`, `OSV-Scanner`, `CodeQL Analysis`, `CodeQL`.
- **Required Coverage:** Already satisfied on rebased head `8b97cec7d94f`.
- **Classification:** **`RECOMMENDED FOR MERGE`**

### PR #6 — `Bump material_ui from 1.13.0 to 1.14.0`
- **Affected Dependency:** `material_ui` (direct runtime dependency; `44` imports across `lib/` and `test/`).
- **Versions:** `1.13.0` → `1.14.0` (`pubspec.yaml` constraint also tightened from `^1.1.0` to `^1.14.0`; note `poc/poc_harness` stays at its own lockfile).
- **Update Type & Advisory:** Routine minor release (`0` OSV advisories against `1.13.0`).
- **Compatibility Risks:** Low-Medium; imported in 44 files so full widget/shell tests + Web & Windows builds must run after rebase. Updating `pubspec.lock` alters future release ZIP binaries compared to verified Phase 17 `dist/*.zip`.
- **File/Lockfile Changes:** `pubspec.yaml` (`+1/-1`), `pubspec.lock` (`+2/-2` package entry only).
- **CI Status & Blockers:** `base_sha: be6cabf` (`mergeable=null`, `mergeable_state=unknown`): `Windows CI`/`Security` `success`, `Ubuntu CI` failed on stale base.
- **Required Coverage:** Rebase onto `12d7656`, verify full `86/86` widget/unit suite + Ubuntu Web/Windows builds, and rebuild/re-verify `dist/*.zip` if bundling a `v1.0.0+2` / `v1.0.1` release.
- **Classification:** **`MERGE AFTER VALIDATION`**

### PR #7 — `Bump cupertino_icons from 1.0.9 to 2.0.0`
- **Affected Dependency:** `cupertino_icons` (direct runtime asset font dependency; `0` explicit Dart `package:cupertino_icons/` imports, provides tree-shaken `CupertinoIcons.ttf` asset).
- **Versions:** `1.0.9` → `2.0.0` (`pubspec.yaml` constraint `^1.0.8` → `^2.0.0`).
- **Update Type & Advisory:** **Major** routine update (`1.x` → `2.x` migrating to `cupertino_ui`; `0` OSV advisories against `1.0.9`).
- **Compatibility Risks:** Medium (`2.0.0` major icon font/codepoint restructuring can alter bundled/tree-shaken `CupertinoIcons.ttf` in Web and Windows release bundles without any security or functional benefit for frozen `v1.0.0+1`).
- **File/Lockfile Changes:** `pubspec.yaml` (`+1/-1`), `pubspec.lock` (`+2/-2`).
- **CI Status & Blockers:** `base_sha: be6cabf` (`mergeable_state=unknown`), Ubuntu CI failed on stale base.
- **Required Coverage:** Full visual & Web/Windows icon rendering check if ever adopted.
- **Classification:** **`DEFER`** (keep frozen for `v1.0.0+1`; revisit only in a post-release `v1.1.0` dependency cycle).

### PR #8 — `Bump go_router from 18.2.0 to 18.2.1`
- **Affected Dependency:** `go_router` (direct runtime routing dependency; `12` imports across `lib/` and `test/`, core `StatefulShellRoute` navigation).
- **Versions:** `18.2.0` → `18.2.1` (`pubspec.yaml` constraint `^18.2.0` → `^18.2.1`).
- **Update Type & Advisory:** Routine patch release (`0` OSV advisories against `18.2.0`).
- **Compatibility Risks:** Low (`patch` bump, primarily doc/test tolerance commits per release notes), though `StatefulShellRoute` navigation tests must pass after rebase and Web/Windows builds would differ from Phase 17 `dist/*.zip`.
- **File/Lockfile Changes:** `pubspec.yaml` (`+1/-1`), `pubspec.lock` (`+2/-2`).
- **CI Status & Blockers:** `base_sha: be6cabf` (`mergeable_state=unknown`), Ubuntu CI failed on stale base.
- **Required Coverage:** Rebase onto `12d7656` and confirm green `app_shell_design_system_test.dart`, `keyboard_accessibility_test.dart`, full `86/86` tests, and release builds.
- **Classification:** **`MERGE AFTER VALIDATION`**

### PR #9 — `Bump build_runner from 2.17.1 to 2.17.2`
- **Affected Dependency:** `build_runner` (direct **`dev_dependencies`** only; not compiled into Windows or Web runtime binaries).
- **Versions:** `2.17.1` → `2.17.2` (`pubspec.yaml` constraint `^2.17.1` → `^2.17.2`).
- **Update Type & Advisory:** Routine patch release (`0` OSV advisories; faster no-op build + `analyzer 14.8` fix).
- **Compatibility Risks:** Very low runtime risk (`dev_dependency` only); verify generated `app_database.g.dart` remains clean if `build_runner build` runs later.
- **File/Lockfile Changes:** `pubspec.yaml` (`+1/-1`), `pubspec.lock` (`+2/-2`).
- **CI Status & Blockers:** `base_sha: be6cabf` (`mergeable_state=unknown`), Ubuntu CI failed on stale base.
- **Required Coverage:** Rebase onto `12d7656` and pass full CI (plus optional `dart run build_runner build --delete-conflicting-outputs` sanity check verifying zero diff on `app_database.g.dart`).
- **Classification:** **`MERGE AFTER VALIDATION`**

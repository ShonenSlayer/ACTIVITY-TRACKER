# Release Notes — Activity & Learning Tracker v1.0.0+1

**Release Date:** 2026-12-22  
**Build Version:** `1.0.0+1`  
**Database Schema:** `v12` (`59` relational Drift tables + `notes_fts`)  
**Tooling Baseline:** Flutter `3.50.3` (stable), Dart `3.14.3`  
**License:** Apache-2.0 (see `LICENSE` and `THIRD_PARTY_NOTICES.md`)

---

## 1. Highlights

This first feature-complete release (`v1.0.0+1`) delivers an offline-first, local-first personal productivity, habit, learning, planning, scheduling, focus, journaling, search, analytics, encrypted backup, and optional privacy-gated AI & deterministic automation workspace:

- **Zero Mandatory Account, Cloud, Subscription, or AI:** Full application capabilities run locally offline without login, internet connectivity, usage credits, or analytics/advertising SDKs.
- **Activities & Habits (`v4`):** Custom measurement types (`boolean`, `count`, `duration`, `distance`, `quantity`, `percentage`, custom units), categories, tags, recurrence schedules, occurrence logs, timers, and immutable correction auditing.
- **Learning Center (`v5`):** Optional spaces, subjects, courses, paths, prerequisite graphs (cycle-free), study vs revision sessions with interruption recovery, resources, and evidence-backed assessments (study time never auto-grants mastery).
- **Goals, Projects & Tasks (`v6`):** Measurable and qualitative goals without double-counting, standalone or linked projects (`Task List`, accessible `Kanban`, `Projects`, `Timeline`), nested subtasks, dependency blockers, and recurring tasks.
- **Calendar & Reminders (`v7`):** Unified non-duplicating `Agenda` / `Day` / `Week` / `Month` / `Year` / custom range views, IANA timezone & DST handling, series occurrence split, RFC 5545 `.ics` preview/export, quiet hours, snooze/dismiss, and in-app fallback alerts.
- **Focus & Routines (`v8`):** Timestamped `FocusSegment` countdown/count-up timers, break tracking, interruption recovery, distraction-free view, and reusable multi-step routine templates & recoverable runs.
- **Notes & Journal (`v9`):** Markdown & plain-text notes (`Edit`/`Split`/`Reader`), nested folders, collections, tags, `[[noteId]]` backlinks, `800ms` debounced autosave, version history, FTS5 search, SHA-256 local disk attachments, Daily Journal calendar, and sanitized TXT/MD/JSON/HTML export.
- **Dashboard, Global Search & Analytics (`v10`):** Customizable persisted home widgets (`Ctrl+K` / `/search` across 14 entity types), accessible Line/Heatmap/Donut charts + `DataTable` views, metric provenance, and privacy-safe CSV/JSON exports.
- **Backup, Import/Export & Recovery (`v11`):** `alt-backup/v1` full & selective bundles, `AES-256-GCM` (`PBKDF2-HMAC-SHA256`, `210,000` iters) encryption, SHA-256 component manifests, automatic pre-restore SQLite `VACUUM INTO` safety snapshots, RFC 4180 CSV portability, and integrity diagnostics.
- **Hardening, Optional AI & Release Polish (`v12`):** Redacted diagnostics, durable OS user data storage (`%LOCALAPPDATA%\ActivityLearningTracker`), Dark High-Contrast semantic contrast parity, live-region form validation & reduce-motion progress indicators, `25 MB` aligned attachment bounds & backup executable rejection, `10 MiB` CSV bounds & CR-safe ICS escaping, OWASP CSV/HTML hardening, strict Web CSP (`no-referrer`, local Roboto fonts), optional off-by-default AI Studio + AI-independent deterministic Automation, bounded retention (`<= 25` conversations, `<= 100` executions/rule), and repaired Web Service Worker (`alt-app-shell-v4`) offline caching.

---

## 2. Release Package Verification & Security Disclosures

### Checksum Verification (`SHA256SUMS.txt`)
Always verify downloaded/staged `.zip` integrity before running:
```powershell
Get-FileHash .\activity_learning_tracker-v1.0.0+1-windows-x64-portable.zip -Algorithm SHA256
```

### Important Signing & Platform Disclosures
- **Windows x64 Portable Archive:** Compiled locally (`Release`) and packaged as a self-contained portable `.zip`. **Binaries are unsigned (`Authenticode: Not Signed`)** because no commercial code-signing certificate is provisioned; Inno Setup/WiX installers are deferred. Windows Developer Mode OFF on the build host means native C++ plugins (OS keystore & native OS toast daemons) remain disabled (`ADR-0007`), with RAM-only session API keys and in-app fallback alerts active instead.
- **Web / PWA Archive:** Compiled with Flutter `dart2js` (`Release`) using `wasm:opfsLocks` storage, CSP `<meta>` hardening, and `offline_sw.js` (`alt-app-shell-v4`). Production Web hosts must configure HTTP response security headers (`frame-ancestors 'none'`, `X-Content-Type-Options: nosniff`, HSTS).
- **Unverified Platforms:** Linux, macOS, Android, iOS, Windows ARM64, ChromeOS, Microsoft Edge runtime, physical screen readers (NVDA/Narrator/VoiceOver/TalkBack), and live external HTTP LLM API calls are not locally verified in `v1.0.0+1`.

---

## 3. Upgrade & Rollback Guidance

1. Before upgrading from an earlier build, export a verified backup or SQLite snapshot from **Settings -> Data Management & Backups**.
2. Schema upgrades from `v1` through `v11` run automatically in ordered migrations to `v12` preserving existing records.
3. To roll back, close the app cleanly, restore the pre-upgrade `.sqlite` snapshot or `.altbak` backup archive, and relaunch the prior release binary.

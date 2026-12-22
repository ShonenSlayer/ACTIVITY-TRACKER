# Activity & Learning Tracker — User Guide

**Application Version:** `1.0.0+1`  
**Database Schema:** `v12` (Local-First SQLite / Browser OPFS)

---

## 1. Welcome & Core Principles

Activity & Learning Tracker is a **free, local-first, offline-first** personal organizer for activities, habits, structured learning, goals, projects, tasks, scheduling, focus sessions, routines, notes, daily journals, and progress analytics.

- **No account or cloud required:** Your data stays locally on your device by default.
- **No subscriptions, ads, or tracking SDKs:** Zero telemetry leaves the app automatically.
- **Optional AI, disabled by default:** All 12 core modules and deterministic local Automation rules work completely offline with AI switched off.

---

## 2. Installation, First Launch & Offline Usage

### Windows x64 Portable Release
1. Verify the release archive checksum against `SHA256SUMS.txt` (`Get-FileHash <zip> -Algorithm SHA256`).
2. Extract `activity_learning_tracker-v1.0.0+1-windows-x64-portable.zip` to a writable folder where your account has normal permissions.
3. Run `activity_learning_tracker.exe`.
   - Note: Portable Windows binaries are **unsigned** in `v1.0.0+1` (no commercial Authenticode certificate attached); Windows SmartScreen may ask you to confirm launching an unsigned local archive you verified via SHA-256.
4. Your primary database (`alt_main_db.sqlite`), default backups (`alt_backups`), and managed disk attachments (`alt_attachments`, capped at `25 MB` per file) reside locally under `%LOCALAPPDATA%\ActivityLearningTracker` without needing internet access.

### Web / PWA Release
1. Serve or open the static production bundle over HTTPS or localhost (`http://127.0.0.1` / `localhost` for local testing).
2. On first load, `offline_sw.js` (`alt-app-shell-v4`) caches the application shell, CanvasKit runtime, `sqlite3.wasm`, `drift_worker.js`, and local fonts so subsequent reloads work offline.
3. Check Settings / Data Management for storage durability:
   - `wasm:opfsLocks` (`Durable`) persists data across reloads/restarts cleanly in Chrome/Edge-class browsers.
   - If browser restrictions force `wasm:inMemory`, an explicit **Non-Durable Storage Warning** banner appears with a shortcut to **Export Recovery**. Always export a backup if you see this banner.

---

## 3. Navigation & Keyboard Shortcuts

- **Desktop (`>= 1024px`):** Expandable left sidebar (`Alt+B` toggles collapse/expand) across 12 destinations: Home, Activities & Habits, Learning, Goals, Projects & Tasks, Calendar, Focus, Notes & Journal, Notifications, Analytics & Reports, Search, Settings.
- **Tablet (`600px–1023px`) & Mobile (`< 600px`):** Scrollable navigation rail / compact bottom bar plus full destination Drawer.
- **Global Shortcuts:**
  - `Ctrl+K` / `Cmd+K` — Jump to **Global Search** (`/search`).
  - `Alt+1` through `Alt+9` — Switch primary modules quickly.
  - Inside Notes editor: `Ctrl/Cmd+S` (Save immediately), `Ctrl/Cmd+B` (Bold), `Ctrl/Cmd+I` (Italic).

---

## 4. Core Modules Quick Reference

- **Home (Dashboard):** View today's schedule, overdue tasks, needs-attention notices, focus minutes, learning progress, and 10 quick actions. Rearrange/hide/show widgets or opt into **Sample Preview** without ever mixing demonstration cards with your live records.
- **Activities & Habits:** Use Quick Create or Advanced Create with measurement units (`boolean`, `count`, `duration`, `distance`, `quantity`, `percentage`), categories, tags, recurrence schedules, occurrence logs, timers, and non-Erase audited corrections. Missed items stay uncompleted unless you log or correct them.
- **Learning Center:** Organize optional Learning Spaces, Paths, Subjects, Courses, Topics, or custom item types with prerequisite links (cycles blocked), Start/Pause/Resume/Complete study & revision timers, resource URLs, and assessment-backed mastery proof (time spent studying never auto-grants mastery).
- **Goals, Projects & Tasks:** Track measurable (`numeric`, `milestones`, non-double-counted `linkedTasks`, manual `%`) or qualitative Goals, standalone or linked Projects (`List`, button-accessible `Kanban`, `Projects`, `Timeline`), nested subtasks, dependency blockers, and recurring tasks.
- **Calendar & Reminders:** Inspect Day, Week, Month, Year, Agenda, or Custom Range timelines with configurable week start day, `Scheduled` / `Due` / `Deadline` / `Completion` / `Reminder` distinction, series split (`This Occurrence` vs `This & Future`), ICS import preview/export, quiet hours, snooze/dismiss, and in-app fallback alerts. *(Note: On Windows builds with Developer Mode off, OS desktop toasts are unavailable; reminders deliver cleanly inside the app.)*
- **Focus & Routines:** Run Countdown or Count-Up timers with break tracking, pause/resume, automatic interrupted-session recovery (`Confirm` or `Discard` unverified gaps honestly), distraction-free view, and reusable multi-step Routines linked to existing tasks/learning/activities without auto-completing underlying items prematurely.
- **Notes & Journal:** Write Markdown or plain-text notes (`Edit` / `Split` / `Reader`), nested folders, collections, tags, `[[noteId]]` backlinks, `800ms` debounced autosave, version history restore (preserving the current version first), FTS5 full-text search, SHA-256 verified local disk attachments (metadata-only on Web), Daily Journal calendar & non-punitive prompts, and TXT / Markdown / JSON / Sanitized HTML exports.
- **Analytics & Global Search:** Search across 14 entity types with FTS5 excerpts and filters; inspect trends, heatmaps, accessible `DataTable` views, metric provenance (`Recorded`, `Calculated`, `Estimated`), and privacy-safe CSV/JSON exports (private journal/note bodies excluded).

---

## 5. Backups, Restore, Data Loss Prevention & Recovery

Open **Settings -> Open Data Management & Backups** (`/settings/data`):

1. **Full Backup (`.altbak` / `.altbak.enc`):** Captures all supported relational tables (`alt-backup/v1`) with SHA-256 per-table verification and native attachment payloads.
2. **Encrypted Backups (`AES-256-GCM` + `PBKDF2-HMAC-SHA256` 210,000 iterations):**
   - **Important:** Passwords are **never** stored anywhere. Lost passwords cannot be reset or bypassed. Keep your passphrase in a secure password manager.
3. **Selective Backup / Portable Exports:** Export chosen modules, CSVs, `.ics` calendars, Markdown bundles, or SQLite `VACUUM INTO` database snapshots (note: SQLite snapshots do not embed external attachment files).
4. **Safe Restore:** Always previews manifest counts, conflicts, and unresolved links **before** modifying the database, and automatically captures a pre-restore SQLite safety snapshot (`pre_restore_safety_*.sqlite`) on native builds prior to `Full Replace`, `Merge`, or `Selective` restore.
5. **Running Diagnostics:** Click **Run Integrity & FK Check** to execute SQLite `PRAGMA integrity_check` and `PRAGMA foreign_key_check` cleanly at any time.

---

## 6. Optional AI Assistant & Deterministic Automation

Open **Settings -> Open AI & Automation Studio** (`/settings/assistant`):

- **AI Assistant:** Off by default. Enable **Local Heuristic Helper** for offline deterministic natural-language parsing of tasks/notes/study drafts with zero network calls, or configure a custom loopback/HTTPS OpenAI-compatible endpoint with explicit per-request consent and payload preview. API keys stay strictly in RAM (`Clear Keys` or closing the app wipes them; they never enter SQLite, logs, or backups). AI outputs are **always untrusted drafts** requiring your explicit review before saving.
- **Automation Center (Offline):** Runs deterministic trigger -> condition -> action rules **even when AI is disabled**, supporting Dry Run, Pause/Resume, loop prevention, idempotency, Risk Levels 1–3 confirmation, and Undo/Rollback.

---

## 7. Troubleshooting

- **Windows Launch Issue / Permission Error:** Ensure you extracted all files from the portable `.zip` into the same folder (`activity_learning_tracker.exe`, `flutter_windows.dll`, `sqlite3mc.dll`, `data/`) and did not run only the `.exe` inside a compressed preview folder.
- **Recovering After Crash During Focus/Routine:** Reopen the app; interrupted sessions appear as `Needs Recovery` with explicit buttons to accept or discard unverified gap time.
- **Web Offline Reload Not Updating:** Reload once online so `offline_sw.js` (`alt-app-shell-v4`) refreshes cached assets cleanly, then test offline mode.
- **Security Questions or Bug Reports:** Refer to [SECURITY.md](../../SECURITY.md) and [SECURITY_AND_PRIVACY.md](../../SECURITY_AND_PRIVACY.md).

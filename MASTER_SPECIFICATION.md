# Master Specification

**Authority:** Canonical product and engineering requirement baseline distilled from Master Product & Engineering Baseline v1.0 (9 Dec 2026) and Ultimate Product Development Handoff v1.0 (12 Dec 2026).

## 1. Core Guarantees

1. **Free & Local-First:** Core functionality works 100% offline with zero accounts, subscriptions, paid APIs, or essential cloud servers.
2. **Configurable Product Identity:** Never hardcode `Everpath` or an undecided public brand; resolve app display identity via central configuration.
3. **Open Standards & Licensing:** Prefer open-source dependencies and open standards (UTC instants, IANA timezones, RFC 5545 recurrence semantics, UUIDs, ICS/JSON/CSV). Record all dependency licenses.

## 2. Functional Scope (12 Core Modules)

| Module | Required Capabilities | Key Invariants |
|---|---|---|
| **Dashboard** | Configurable widgets (overview, today's activities, schedule, learning, tasks, goals, focus, habits, recent activity, quick actions); add/remove/reorder/resize/save/restore | Loading, empty, error, offline, stale states; never fabricate metrics |
| **Activities & Habits** | One-time, recurring, habits, routines; boolean/count/duration/distance/quantity/percentage/milestone/custom measurements; quick & advanced creation; templates; history & corrections; archive/trash | Never aggregate incompatible units; corrections preserve correction audit; missed occurrences never auto-complete |
| **Learning Center** | Learning spaces, subjects, courses, modules, chapters, lessons, topics, subtopics, paths, objectives, resources, assignments, assessments, study & revision sessions, proficiency, optional transparent flashcards/SRS | Do not force rigid hierarchy; standalone lessons supported; prerequisites & branching; study duration alone is never proof of mastery |
| **Goals & Milestones** | Long/short-term, measurable & qualitative goals; milestones; linked projects, tasks, learning, activities; progress evidence; history; archive/restore | Every calculated percentage must explain its calculation basis |
| **Projects & Tasks** | Projects, lists, tasks, subtasks, dependencies, priorities, statuses, deadlines, planned vs actual effort, templates, Kanban, list, timeline, calendar, bulk actions | Prevent dependency cycles; preserve completion history |
| **Calendar** | Agenda, Day, Week, Month, Year, custom ranges; unified view of activities, tasks, study plans, routines, milestones, reminders; accessible drag-and-drop alternatives; conflict display; ICS import/export with preview | Conflicts never auto-delete/overwrite records |
| **Focus Center** | Start, pause, resume, finish, cancel, manual correction; multiple sessions; configurable breaks; linked tasks/learning; interruption recovery | Persisted timestamped `FocusSegment` records; uncertain intervals never reported as verified active time; prevent duplicate sessions/invalid transitions |
| **Routines** | Reusable templates with ordered steps, durations, scheduling, linked activities, skip/replace/pause/resume, completion history | Editing a template never rewrites historical runs |
| **Notes & Journal** | Rich text notes, daily journal, folders/collections, tags, linked notes, attachments, pinning, revision history, autosave, recovery, export | Notes remain independent if linked records are archived/deleted; autosave shows actual persistence state; attachments validated |
| **Notifications** | Optional reminders: permission handling, scheduling, rescheduling, snooze, dismissal, deduplication, quiet hours, timezone awareness, missed reminders | Permission never required; best-effort signals only, never canonical completion |
| **Achievements** | Optional positive milestones based on verifiable data; user-can-disable | Non-manipulative |
| **Search & Analytics** | Indexed, paginated, cancellable universal search; deterministic analytics (line, bar, donut, heatmap, timeline, progress, tables, comparisons, custom reports); CSV/JSON/PDF/XLSX export | Rebuildable indexes/caches; never double-count overlapping sessions; label estimates & incomplete periods |

## 3. Non-Functional Requirements

- **Offline, Backup & Import/Export:** Full manual/scheduled/selective/optional-encrypted backup with manifest + SHA-256 checksums + restore preview. Imports require validation, preview, mapping, duplicate detection, transactional apply, rollback, and failure report. Backup remains separate from sync.
- **Security & Privacy:** Threat model before sensitive work; no secret/PII logging; AI off by default with explicit provider/model/data-category disclosure and preview before applying; encrypted native DB/backups evaluated via PoC without inventing crypto.
- **Accessibility & Localization:** WCAG 2.2 AA target on web and equivalent native accessibility; full keyboard navigation, screen-reader semantics, accessible chart/table alternatives, text scaling, reduced motion, English first with i18n/RTL/locale readiness.
- **Performance:** Lazy loading, pagination, indexed queries, incremental analytics; reproducible benchmarks and CI budgets after baseline measurement.

# Human Assistive Technology Walkthrough & Evidence Template (`REQ-NFR-08`)

**Baseline Reference:** [PHASE_30_B05_COMPLETION_REPORT.md](../../PHASE_30_B05_COMPLETION_REPORT.md) (Section 6)  
**Purpose:** Structured interactive evidence log for human keyboard + Windows Narrator and NVDA verification across the exact ordered 12 destinations.  
**Privacy & Integrity Rule:** Never record real personal user data, credentials, file paths with sensitive usernames, or simulated/assumed results. Mark any unexecuted check `NOT_EXECUTED`.

---

## 1. Test Session Metadata

| Field | Value / Entry |
|---|---|
| **App Version / Commit SHA Tested** | `1.0.0+1` (`<exact git SHA or CI artifact URL>`) |
| **Target Under Test** | `[ ] CI Windows x64 Portable .exe`  `[ ] Web/PWA Chrome`  `[ ] Web/PWA Edge` |
| **Windows Build Verified** | `Windows 10.0.26100.0` (`Narrator.exe` present at `C:\Windows\System32\Narrator.exe`) |
| **NVDA Installed?** | `NVDA <version>` from `https://www.nvaccess.org/download/` (absent on host as of 2026-12-27) |
| **Tester Initials & Date** | `<Initials / YYYY-MM-DD>` |
| **Theme / Text Scale / Locale** | Run 1: Default/Dark @ `1.0x` (`en`)  \|  Run 2: High Contrast @ `2.0x` (`en` / optional `ar` RTL) |

---

## 2. Pre-Flight Checklist (Environment & Keyboard Discipline)

- [ ] Close mouse/trackpad or keep pointer unused throughout the entire walkthrough (`Tab`, `Shift+Tab`, `Enter`, `Space`, `Arrow` keys, `Escape`, `Alt+1`–`Alt+9`, `Alt+B`, `Ctrl+K`, `Ctrl+B`, `Ctrl+I`).
- [ ] For **Windows Narrator**: press `Win + Ctrl + Enter` to start, use Scan Mode (`Caps Lock + Space`) / `H` (headings) / `B` (buttons) / `Tab` for interactive controls.
- [ ] For **NVDA** (once installed from `https://www.nvaccess.org/download/`): press `Ctrl + Alt + N` to start, open **Tools -> Speech Viewer** so exact spoken announcements can be inspected and pasted (redacted if needed), and test Browse Mode (`H`, `T`, `B`) vs Focus Mode (`Tab`/`Enter`).
- [ ] Confirm **High Contrast + `2.0x` text scale** pass in `/settings` produces visible focus rings (`>= 3:1` contrast) and zero clipped speech or off-screen traps.

---

## 3. Ordered 12-Step Interactive Verification Log (All 12 `AppDestination` Routes + Pre-Shell & Sub-Routes)

| # | Destination / Surface | Required Checks (Keyboard, Focus, Headings/Labels, Live Regions, Form Errors, Charts/Tables, Text Scale) | Narrator Result (`NOT_EXECUTED`/`PASS`/`FAIL`/`PARTIAL`) | NVDA Result (`NOT_EXECUTED`/`PASS`/`FAIL`/`PARTIAL`) | Verbatim Spoken Notes / Focus Restoration / Defects Found |
|---|---|---|---|---|---|
| **1** | **Unlock / Startup (`DatabaseUnlockView` / Shell Entry)** | Submit blank/invalid passphrase; confirm error live region speaks `Error: ...`; confirm modal progress is non-dismissible mid-migration; unlock lands focus cleanly in shell. | `NOT_EXECUTED` | `NOT_EXECUTED` | — |
| **2** | **Navigation Shell (`AdaptiveAppShell`)** | Toggle sidebar with `Alt+B` and `"Collapse sidebar (Alt+B)"` button -> speaks `"Sidebar collapsed"`/`"Sidebar expanded"`. Step `Alt+1`..`Alt+9` / nav destinations -> speaks `"Navigated to <Destination>"`; zero `Tab`/`Shift+Tab` traps. | `NOT_EXECUTED` | `NOT_EXECUTED` | — |
| **3** | **Dashboard (`Home`)** | Step by headings (`H`); confirm single `h1` + logical section `h2` headings, card size/visibility toggles, and Achievement opt-out controls speak clear contextual names. | `NOT_EXECUTED` | `NOT_EXECUTED` | — |
| **4** | **Activities & Habits** | Quick Create blank title & `-5` duration (`"Target must be a non-negative number."` spoken); switch back to `boolean` (hidden error clears cleanly); test recovery banner & duration correction dialog focus return. | `NOT_EXECUTED` | `NOT_EXECUTED` | — |
| **5** | **Learning Center (`Curriculum`, `Flashcards & SRS`, `Skills & Rubrics`)** | Flashcards: `Show Answer` is single `Tab` stop, `Space` flips card, `Again (1)`..`Easy (4)` work via keyboard. Skills Matrix `Table View`: `"Evaluate Rubric (<Skill>)"` speaks skill name cleanly. | `NOT_EXECUTED` | `NOT_EXECUTED` | — |
| **6** | **Goals & Projects & Tasks** | Tab through Kanban keyboard controls (`Move to ...`), dependency/milestone dialogs, and `SafeUrlPolicy` external link confirmation dialog; `Escape` closes dialogs and restores focus cleanly. | `NOT_EXECUTED` | `NOT_EXECUTED` | — |
| **7** | **Calendar & Notifications / Reminders** | Check Agenda/Day/Week/Month/Year navigation; inspect Calendar grid verbosity (`M3` observation); on `/notifications`, confirm `"Snooze 15m — <Title>"`, `"Dismiss — <Title>"`, `"Cancel — <Title>"` speak distinct item names cleanly. | `NOT_EXECUTED` | `NOT_EXECUTED` | — |
| **8** | **Focus & Routines** | Start focus session -> press `Enter`/`Space` across `Pause Focus` -> `Start Break` -> `Resume Focus` -> `Take Break` -> `End Break`; confirm focus stays on primary action button across async rebuilds & `Distraction-Free View` toggle. | `NOT_EXECUTED` | `NOT_EXECUTED` | — |
| **9** | **Notes & Journal** | Focus `Note title`, press `Ctrl+B` -> verify bold markdown does NOT enter body; focus note body, press `Ctrl+B`/`Ctrl+I` -> verify formatting works. Confirm `"Move <Title> to Trash"` & empty Tag Manager error announce cleanly. | `NOT_EXECUTED` | `NOT_EXECUTED` | — |
| **10** | **Search (`Ctrl+K`) & Analytics & Reports** | `Ctrl+K` lands focus in search input; `Cancel Search` works via keyboard; `"Open <Title>"` speaks item title. Analytics: Heatmap intensity (`•`/`••`/`•••`), `Table View` toggle, Preset chips, and export live-region status read clearly without color reliance. | `NOT_EXECUTED` | `NOT_EXECUTED` | — |
| **11** | **Settings, Sync & Support (`/settings`, `/settings/sync`, `/settings/support`)** | Enable **High Contrast** + **`2.0x` text scale** (`Settings`); confirm zero clipped speech, legible focus rings, accessible `CheckboxListTile` / `SegmentedButton` navigation, and clean Diagnostics / Sync live-region announcements. | `NOT_EXECUTED` | `NOT_EXECUTED` | — |
| **12** | **Data Management (`/settings/data`)** | Step by headings -> confirm `1` `h1` + `5` `h2` headings cleanly, verify Backup/Restore/CSV error live regions (`Error: ...`) speak automatically without double announcements, and exit cleanly. | `NOT_EXECUTED` | `NOT_EXECUTED` | — |

---

## 4. Defect Log & Closure Gate

| Defect ID | Destination # | AT (`Narrator`/`NVDA`) | Severity (`CRITICAL`/`HIGH`/`MEDIUM`/`LOW`) | Observed Behavior & Reproduction Steps | Status |
|---|---|---|---|---|---|
| — | — | — | — | No defects recorded yet (`NOT_EXECUTED`). | `OPEN` |

**Promotion Gate (`REQ-NFR-08`):** May only move from `IMPLEMENTED_BUT_NOT_VERIFIED` to `VERIFIED_COMPLETE` after **both** Pass 1 (Windows Narrator) and Pass 2 (NVDA) complete all `12` destinations on a current post-B05 build with zero open `CRITICAL` or `HIGH` accessibility defects.

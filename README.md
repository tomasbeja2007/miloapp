# Milo: your productivity buddy

A calm, warm iOS 26 planner + focus app with real Screen Time blocking, guided by **Milo**, an original
round, mochi-soft pearl who glows a little more with your streak.

![Day](design-prototype/screenshots/1-day.png)

**Run in Xcode:** Open `Milo.xcodeproj` in Xcode 26 or later, select the **Milo** scheme and an iPhone simulator running iOS 26 or later, then press **⌘R**. See [`FIRST_BUILD.md`](FIRST_BUILD.md) for device signing and StoreKit testing.

## What's inside
| | |
|---|---|
| **Today** | Week strip, serif day heading, Anytime/Morning/Afternoon/Evening groups, pastel task rows with subtasks, spring check + confetti, carry-over card ("Bring them / Let them go"), long-press menu, top cards (next block, weekly priorities, setup nudges), task detail sheet, "Just one thing…" quick add with natural language. |
| **Plan** | Weekly priorities (3–5) with progress from linked tasks, monthly goals with roll-up and week chips, weekly review + month-start rituals. |
| **Focus** | Circular dial (5-min haptic ticks), presets, mode carousel (Deep Study, Quick Sprint, Reading, Touch Grass + your own), blocked apps, Hard Mode, sounds, **Hold to Start** → Day dissolves into Dusk. Active session, +5 min, pause, Leave-early sheet, weekly emergency unlock, celebration screen. |
| **Blocks** | Recurring schedules (incl. past midnight), on/off rule cards, Distracting / Always allowed lists, 10-min reminders. |
| **Milo** | Streak, focus hours, tasks done, Swift Charts week, Screen Time today (DeviceActivityReport), 12 original gems with full-screen reveal, Settings. |
| **System** | Shield + ShieldAction ("Resting for now" / "I need a minute"), DeviceActivity monitor, widgets (next task, today, start focus, Lock Screen), Live Activity + Dynamic Island with "+5 min", Control Center control, App Shortcuts. |
| **Business** | 14-screen conversational onboarding with an honest screen-time reveal, mandatory StoreKit 2 paywall with trial timeline and a one-time downsell. |

## Layout
```
project.yml            XcodeGen spec (Team ID + bundle prefix at the top)
MiloCore/              Pure Swift package: dates, recurrence, streaks, schedules, parser, session clock, shared state (47 tests)
App/                   The app (Root, Theme, Components, Features/*, Services, Models, Resources)
Shared/                Code compiled into the app and extensions (Core, Design, ScreenTime, Intents, Report)
Extensions/            MiloMonitor, MiloShield, MiloShieldAction, MiloReport, MiloWidgets
design-prototype/      HTML visual spec + screenshots (Day / Dusk / Night)
design-assets/         Milo, gems and app icon as SVG sources + PNG renders
scripts/               test-core.sh, check-consistency.py, extract-strings.py, render.mjs
```

## Docs
`DESIGN.md` (design system) · `DECISIONS.md` (every judgment call) · `KNOWN_RISKS.md` (what to check first) ·
`PROGRESS.md` (build log) · `CLAUDE.md` (rules for agents working on this repo) ·
[`docs/Milo-Identifiers-and-Checklist.pdf`](docs/Milo-Identifiers-and-Checklist.pdf) (every bundle ID, capability, App Group,
entitlement and subscription product to register, plus your step-by-step checklist).

## Tests
```bash
./scripts/test-core.sh
```
```bash
python3 scripts/check-consistency.py
```

# Milo — Progress

Resume rule: find the first unchecked box and continue. Tick boxes as you go. Commit after each milestone.

## M0 Setup
- [x] Project folder (repo root is the Milo project folder)
- [x] Unzip references into `design-refs/opal`, `design-refs/tiimo`; PNG copies in `design-refs/_png`
- [x] Tools: Swift 6.2 toolchain via Docker, Playwright (node) + Chromium, ImageMagick, Instrument Serif fonts
- [x] Skills: reference SKILL.md docs read (see DECISIONS)
- [x] CLAUDE.md, PROGRESS.md, DECISIONS.md
- [x] Folder scaffold + project.yml

## M1 Visual target
- [x] Study every reference screenshot (contact sheets)
- [x] DESIGN.md (tokens, type scale, spacing, radii, shadows, motion, components)
- [x] Milo SVG → PNG, iterate until adorable at 24pt and 200pt
- [x] Gems SVG (12 milestones) → PNG
- [x] App icon SVG → light / dark / tinted 1024 PNG
- [x] design-prototype/index.html: every key screen, Day / Dusk / Night
- [x] Critique round 1
- [x] Critique round 2 (independent design-critic subagent)
- [x] Critique round 3
- [x] Screenshots saved in design-prototype/screenshots/

## M2 MiloCore (pure logic + tests, compiled on Linux)
- [x] Date/week math (locale week start)
- [x] Carry-over rules
- [x] Recurrence expansion
- [x] Streaks (DST + month boundaries)
- [x] Weekly/monthly rollups
- [x] Schedule maths ("starts in" / "active until", crossing midnight)
- [x] Milestone evaluation
- [x] Quick-add natural-language parsing
- [x] Screen-time reveal maths
- [x] Session clock (pause/extend from Dates)
- [x] SharedState + WidgetSnapshot (Codable)
- [x] `swift build` + `swift test` green

## M3 Design system in SwiftUI
- [x] Theme (tokens, Day/Dusk/Night), Typography (Dynamic Type), Metrics, Motion
- [x] Components: TaskRow, SectionHeaderPill, DashedAddRow, WeekStrip, GlassCard, PastelTile
- [x] HoldButton, DialPicker, ChipRow, StatTile
- [x] GemView, OrbGlowBackground, SceneCard, SheetHeader, ConfettiView, EmptyState
- [x] MiloView(mood:size:) with breathing, blink, eye tracking, squash & stretch
- [x] Floating glass tab bar
- [x] DEBUG Component Gallery (Day / Dusk / Night)
- [x] Compile review (subagent)

## M4 Data layer
- [x] SwiftData models + schema + App Group container
- [x] Repositories / services
- [x] SharedState writer + widget snapshot writer
- [x] DEBUG seed data + reseed/wipe
- [x] Compile review (subagent)

## M5 Screens
- [x] Today (week strip, groups, rows, carry-over, cards, long-press menu)
- [x] Task detail sheet
- [x] Quick add sheet
- [x] Plan (week priorities + month goals) + weekly review + month-start ritual
- [x] Focus setup (dial, modes carousel, blocked apps, hard mode, sound, hold to start)
- [x] Active session + Day→Dusk transition
- [x] Leave early sheet + emergency unlock
- [x] Session complete
- [x] Sound picker
- [x] Blocks list + editor + app lists
- [x] Milo tab + stats + chart + gems + unlock reveal
- [x] Settings
- [x] Onboarding (14 screens)
- [x] Paywall + downsell + EntitlementManager + root gating
- [x] Compile review (subagent)

## M6 Screen Time
- [x] BlockingService (real + mock)
- [x] MiloMonitor extension
- [x] MiloShield extension
- [x] MiloShieldAction extension
- [x] MiloReport extension
- [x] Compile review (subagent)

## M7 Widgets, Live Activity, Control, App Intents
- [x] Widgets (small next task, medium today, small start focus, lock screen)
- [x] Live Activity + Dynamic Island (+5 min LiveActivityIntent)
- [x] Control Center control
- [x] App Shortcuts (start focus, add task, what's on today)
- [x] Compile review (subagent)

## M8 Notifications + audio
- [x] NotificationService (session end, block reminder, morning plan, weekly review, trial ending; categories)
- [x] SoundEngine (AVAudioEngine brown/pink/white/rain; birds/lofi file slots)
- [x] Compile review (subagent)

## M9 Polish
- [x] Empty states everywhere
- [x] Haptics everywhere (global toggle)
- [x] Every animation finished
- [x] Accessibility (VoiceOver, Dynamic Type, contrast, Reduce Motion/Transparency)
- [x] String Catalog complete
- [x] Privacy manifests
- [x] App icon set

## M10 Blind-build verification
- [x] Consistency scripts (assets, colours, strings, product IDs, target membership)
- [x] Final strict compile review (subagent) + fixes
- [x] FIRST_BUILD.md, KNOWN_RISKS.md, README.md
- [x] Final report

## M11 Purpose: "Spend your hours on what matters"
- [x] Today: "Milo suggests" open priorities/goals (Add · Focus · Not today)
- [x] MiloCore.GoalHours rollup (task → priority → goal) + tests
- [x] FocusSession attribution (priorityID, goalID); MonthlyGoal.targetMinutes
- [x] Focus: "Focusing on" picks a task, priority or goal; "Counts toward …"
- [x] Plan: hours + Focus button per priority/goal; hours target in GoalEditor
- [x] Session complete: "+25m toward X", optional "Mark it done"
- [x] Milo tab: "Where your hours went" (this month)
- [x] Weekly/monthly review: hours per priority/goal
- [x] Onboarding: first goal + hours; paywall/summary copy
- [x] Button audit: toggle labels, Touch Grass info, widget how-to, focus link reset
- [x] Debug seed: attributed sessions + targets
- [x] Compile review (subagent)

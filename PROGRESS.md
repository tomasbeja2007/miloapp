# Milo — Progress

Resume rule: find the first unchecked box and continue. Tick boxes as you go. Commit after each milestone.

## M0 Setup
- [x] Project folder (repo root is the Milo project folder)
- [x] Unzip references into `design-refs/opal`, `design-refs/tiimo`; PNG copies in `design-refs/_png`
- [x] Tools: Swift 6.2 toolchain via Docker, Playwright (node) + Chromium, ImageMagick, Instrument Serif fonts
- [x] Skills: reference SKILL.md docs read (see DECISIONS)
- [x] CLAUDE.md, PROGRESS.md, DECISIONS.md
- [x] Folder scaffold (project.yml written in M3)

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
- [ ] Theme (tokens, Day/Dusk/Night), Typography (Dynamic Type), Metrics, Motion
- [ ] Components: TaskRow, SectionHeaderPill, DashedAddRow, WeekStrip, GlassCard, PastelTile
- [ ] HoldButton, DialPicker, ChipRow, StatTile
- [ ] GemView, OrbGlowBackground, SceneCard, SheetHeader, ConfettiView, EmptyState
- [ ] MiloView(mood:size:) with breathing, blink, eye tracking, squash & stretch
- [ ] Floating glass tab bar
- [ ] DEBUG Component Gallery (Day / Dusk / Night)
- [ ] Compile review (subagent)

## M4 Data layer
- [ ] SwiftData models + schema + App Group container
- [ ] Repositories / services
- [ ] SharedState writer + widget snapshot writer
- [ ] DEBUG seed data + reseed/wipe
- [ ] Compile review (subagent)

## M5 Screens
- [ ] Today (week strip, groups, rows, carry-over, cards, long-press menu)
- [ ] Task detail sheet
- [ ] Quick add sheet
- [ ] Plan (week priorities + month goals) + weekly review + month-start ritual
- [ ] Focus setup (dial, modes carousel, blocked apps, hard mode, sound, hold to start)
- [ ] Active session + Day→Dusk transition
- [ ] Leave early sheet + emergency unlock
- [ ] Session complete
- [ ] Sound picker
- [ ] Blocks list + editor + app lists
- [ ] Milo tab + stats + chart + gems + unlock reveal
- [ ] Settings
- [ ] Onboarding (14 screens)
- [ ] Paywall + downsell + EntitlementManager + root gating
- [ ] Compile review (subagent)

## M6 Screen Time
- [ ] BlockingService (real + mock)
- [ ] MiloMonitor extension
- [ ] MiloShield extension
- [ ] MiloShieldAction extension
- [ ] MiloReport extension
- [ ] Compile review (subagent)

## M7 Widgets, Live Activity, Control, App Intents
- [ ] Widgets (small next task, medium today, small start focus, lock screen)
- [ ] Live Activity + Dynamic Island (+5 min LiveActivityIntent)
- [ ] Control Center control
- [ ] App Shortcuts (start focus, add task, what's on today)
- [ ] Compile review (subagent)

## M8 Notifications + audio
- [ ] NotificationService (session end, block reminder, morning plan, weekly review, trial ending; categories)
- [ ] SoundEngine (AVAudioEngine brown/pink/white/rain; birds/lofi file slots)
- [ ] Compile review (subagent)

## M9 Polish
- [ ] Empty states everywhere
- [ ] Haptics everywhere (global toggle)
- [ ] Every animation finished
- [ ] Accessibility (VoiceOver, Dynamic Type, contrast, Reduce Motion/Transparency)
- [ ] String Catalog complete
- [ ] Privacy manifests
- [ ] App icon set

## M10 Blind-build verification
- [ ] Consistency scripts (assets, colours, strings, product IDs, target membership)
- [ ] Final strict compile review (subagent) + fixes
- [ ] FIRST_BUILD.md, KNOWN_RISKS.md, README.md
- [ ] Final report

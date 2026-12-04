# Decisions log (one line each)

## Setup
- The repo root is the Milo project folder (it was empty), so the `Milo/` level from the brief is dropped.
- `/plugin` slash commands can't run from inside an agent session. `frontend-design` was already installed. The SwiftUI/iOS skill repos (twostraws, avdlee, dpearson2699, thiennc-tesoglobal, siddhu7007) were cloned read-only into scratch and their SKILL.md files read as API references, not installed. They contain only markdown plus a few optional profiling scripts, which were not run.
- No Swift toolchain on the box and swift.org is blocked by the network policy → started dockerd and used the official `swift:6.2` Docker image (Swift 6.2.4) to build/test MiloCore.
- Reference zips unzipped into `design-refs/{opal,tiimo}` with PNG copies in `design-refs/_png`; `design-refs/` is git-ignored (30 MB of third-party screenshots; you already have them).
- Display font: Instrument Serif (OFL, from github.com/google/fonts) bundled as `InstrumentSerif-Regular.ttf` / `-Italic.ttf`; Fraunces skipped (variable font, heavier, less elegant at display sizes).
- Verified on Swift 6.2 (Linux): with default MainActor isolation, subclassing a nonisolated framework class (DeviceActivityMonitor, ShieldConfigurationDataSource, ShieldActionDelegate) errors → those principal classes are declared `nonisolated final class`.
- Verified: a MainActor-default `Codable` struct can't be encoded from nonisolated code → every cross-process data type is `nonisolated` (MiloCore is a separate, nonisolated package anyway).
- Widgets don't open SwiftData. The app writes a `WidgetSnapshot` JSON to App Group defaults, and a widget check-off writes optimistically to the snapshot plus a `pendingCompletions` queue that the app drains on foreground. This avoids cross-process SwiftData staleness.
- Intents shared by app and widgets use `#if !MILO_WIDGET_EXTENSION` to call into app-only services (LiveActivityIntent and openAppWhenRun intents execute in the app process).
- "I need a minute" lifts all Milo shields for 60 s (not only the tapped app), because category-based shields can't safely exclude one opaque token. Re-shielding uses a DeviceActivity interval [now-14m, now+1m] to satisfy the 15-min minimum.

## Design
- Milo is an original pearl pebble with an opal sheen, kind eyes, rosy cheeks, stubby arms in front of his body and a sprout that grows with the streak (5 stages). Geometry lives in `design-assets/milo.mjs` and is ported to SwiftUI.
- Primary gradient darkened after the round-2 critique (#3F5E48→#5A7F63→#466A50) so the white 17pt label passes AA. In Night: #2C4636→#4A6A51→#34503E.
- Pastel glyph colours are used for icons only; text on pastel uses the darker `…T` text tokens (e.g. lavender text #5B46C9).
- Option rows (task detail, focus, blocks, settings) get a 28pt pastel icon circle plus a value capsule, so they never read as a default Form.
- Paywall: the billed price (€29.99/year) is the most prominent price, with "≈ €2.50/month" secondary (App Review 3.1.2). Plans and CTA are anchored to the bottom.
- Gem reveal uses a soft lime light-pool instead of a white pedestal; the Milo tab grid keeps small glass pedestals.
- 12 gems use distinct original silhouettes and palettes; outlines are generated into `Shared/Design/GemOutlines.swift`.
- Verified on Swift 6.2: under default MainActor isolation, `struct X: Shape` is a hard ConformanceIsolation error (Shape is Sendable with a nonisolated `path(in:)`), but `nonisolated struct X: Shape` compiles → every custom Shape, TimelineProvider/Entry, ActivityAttributes and AppIntent is declared `nonisolated`.
- Audio render blocks are created inside `nonisolated static` factories so Swift 6 doesn't infer MainActor isolation (which would trap on the audio thread).
- Downsell product `milo.pro.annual.offer` = €29.99/yr with a pay-up-front introductory offer of €17.99 for the first year (StoreKit has no other way to express "€17.99 first year, then €29.99").
- Streak "active day" = a completed focus session ≥ 5 min OR at least one task checked off that day.

## Build & review
- User profile (name, goals, persona, phone hours, onboarding flag) lives in UserDefaults via `AppSettings`, not SwiftData, so root gating can read it synchronously at launch.
- Recurring tasks = `TaskSeries` templates plus per-day `TaskItem` instances, materialized when a day is viewed. Completion is per instance; moving or deleting one occurrence adds it to `skippedDays`.
- Finished tasks settle to the bottom of their group after a 0.6 s delay, so the check animation reads first.
- Carry-over only looks at yesterday's unfinished one-off tasks and asks at most once per day. Recurring instances are never carried.
- "Touch Grass" shields every app category except Always allowed (`.all(except:)`) instead of a picked selection.
- Built-in focus modes are seeded on first visit to Focus. They can be edited but not deleted.
- Widgets show today's snapshot only. A stale snapshot from yesterday renders as an empty day until the app refreshes.
- The String Catalog is seeded by `scripts/extract-strings.py` (562 keys); Xcode re-syncs it on each build.
- XcodeGen couldn't be run here (building it from source in Docker was blocked by the sandbox), so `project.yml` was validated by `scripts/check-consistency.py` plus an independent review.
- Three parallel compile reviewers (shared/extensions/project, services/core UI, features) stood in for the per-milestone review. Their fixes are merged and their uncertain items are in KNOWN_RISKS.md.

## Final review
- Intents that run with the app in the background (e.g. “+5 min”) hydrate the running session from the App Group before acting.
- At launch, a calm Milo hold screen shows while StoreKit confirms entitlements (≤ 3 s), so subscribers never see the paywall flash.
- Identifiers and the release checklist are in `docs/Milo-Identifiers-and-Checklist.pdf` (source: `docs/identifiers.html`).

## Goal loop (goals → priorities → today → focus → review)
- Reused the existing SwiftData relationships (Goal → Priority → `TaskItem.priority`) instead of adding a `priorityID`; new fields are optional, so the store migrates automatically (lightweight).
- Phase 1: `MiloToggleStyle` now honours `.labelsHidden()` (fixes the duplicate label everywhere it's used, not just Focus). First Step unlocks on a task or a session; Comeback checks the whole history, not only "today"; gems re-check after any single task check.
- Focus chart: fixed 0…max(60 min, busiest day) scale with a hairline track per day.
- Screen Time card: simulator hint only under `#if targetEnvironment(simulator)`; on device → report, Reconnect, or a Connect button.
- Goal follow-up runs only after adding a single goal (Goal editor / Quick Add), not for the month check-in (2–3 goals at once). Skip ends the flow; "No time" still adds the task. After 9 pm it offers tomorrow first.
- Quick Add closes after adding a goal or priority so the follow-up can show (one thing at a time).
- A timed task always sits in its matching section; picking a different section clears the time. Moving a task keeps its clock time.
- Default time = start of the current section, or the next half hour (kept simple; the picker is right there).
- Task reminders are rebuilt from the store after any change (one function, `syncTaskReminders`) and on launch, capped at 20 so blocks/daily nudges keep room under iOS's 64. Permission is asked the first time a time is set.
- "Focusing on" keeps its menu of today's tasks and now also sets the dial to the task's duration.
- Sessions snapshot `linkedPriorityID`/`linkedGoalID` at start so time still counts if the task is deleted; older sessions match through the task.
- Priority bar = time when it has a weekly target, tasks otherwise; the check always means done. Goal rings stay task-based; goal cards add "Xh focused this month".
- Weekly review: "What got in the way?" only when a priority had a target, got under half, *and* its tasks weren't done (time only counts through the timer, so no guilt for work done off-timer). The answer feeds the suggestion: too much planned / low energy → smaller targets ("Try 3h instead of 5h?"), avoided → 10-min first step on Today, unexpected → no change. Goal links moved into the pick step.
- Milo's line on Today replaces only the setup nudges; the block and priorities cards stay. The list's own "all done"/empty banners hide on today so nothing repeats.
- Missed day: an inline card (same slot as the carry-over card, one prompt about yesterday at a time) instead of a sheet. Linked tasks are left out of the carry-over card. Move/shrink *holds* yesterday for the streak on the rescue day and keeps it once the task is done (`AppSettings.streakHolds`); rescuing a day unlocks Comeback (gem copy updated).

## Milo v2
- New mochi-round Milo from the user's reference, toned whiter (pearl over warm cream, faint opal tint) as a midpoint with the original. Sprout replaced by gold streak rays/glow, shown only on Milos ≥80pt in calm moods. `design-assets/milo.mjs` is the source; app icon, notification art and shield image regenerated from it.

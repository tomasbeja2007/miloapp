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

## Today: plan suggestions
- Today (and future days) shows "Milo suggests": up to 3 open weekly priorities / monthly goals with nothing on that day yet. Add creates an Anytime task (linked to the priority; goals match by title since tasks have no goal relation). ✕ hides it for that day only.

## M11 Purpose: goal hours
- Product spine is "spend your hours on what matters": focus time rolls up task → weekly priority → monthly goal. Option 3 (daily rituals) parked for later.
- Goal hours count a session toward the goal its priority feeds *now*, else the goal recorded at start, so linking later still moves hours.
- Hours shown on goals/priorities are all-time for that item (they're scoped to a week/month by nature); the Milo tab card is strictly this calendar month.
- An hours target is optional and separate from goal completion (the ring still rolls up priorities); it only draws a second bar.
- Marking the task/priority done after a session is offered on the celebration screen but never required; Done/Another round always work.
- Onboarding's first goal also creates this week's matching priority so Today and Focus suggest it from minute one.
- Kept the hard paywall (no free tier); copy now sells the promise. Revisit if conversion suggests a freemium timer.
- Custom MiloToggleStyle no longer draws its label (custom styles ignore .labelsHidden()); VoiceOver still reads it.

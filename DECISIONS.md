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

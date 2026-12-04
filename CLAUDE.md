# Milo — non-negotiable rules (re-read after any context compaction)

Milo is a native iOS focus + planner app ("Your productivity buddy") built **blind** (no Xcode).
The full brief lives in the user's PDF; this file is the distilled law. Progress lives in `PROGRESS.md`,
judgment calls in `DECISIONS.md`, risks in `KNOWN_RISKS.md`, visual spec in `DESIGN.md`.

## Working rules
1. **No questions, no check-ins.** Build everything top to bottom. When ambiguous, make the most tasteful,
   sensible call, log it in `DECISIONS.md` (one line), keep going. Only report back when ALL is done.
2. If interrupted: "continue from PROGRESS.md" — open PROGRESS.md, find the first unchecked item, go.
3. Quality bar: `xcodegen generate` → set Team ID → Run works. Compile errors must be few and trivial.
4. Commit + push often to branch `claude/adoring-pasteur-at4c36`.
5. After each milestone a fresh subagent does a strict compile review of changed files (see 7.3 list below).

## Tech constraints
- **iOS 26.0 minimum.** Swift 6 language mode, `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`,
  `SWIFT_APPROACHABLE_CONCURRENCY = YES` on app + all extensions.
- **XcodeGen** `project.yml` defines everything. Team ID + bundle prefix live in ONE place at the top
  (`DEVELOPMENT_TEAM`, `MILO_BUNDLE_PREFIX` = `com.yourname.milo`). App Group = `group.$(MILO_BUNDLE_PREFIX)`,
  read at runtime from Info.plist key `MiloAppGroup`.
- **Zero third-party dependencies.** SwiftUI + `@Observable` + SwiftData (store in App Group container).
- **MiloCore** = plain Swift package (Foundation only, nonisolated, Sendable value types). Compiled + tested
  on Linux via `docker run swift:6.2` (`scripts/test-core.sh`).
- Pure data types shared across processes (SharedState, WidgetSnapshot) live in MiloCore and are `nonisolated`.
- **Extensions never touch SwiftData.** They read/write the tiny Codable `SharedState` JSON in App Group UserDefaults.
- Screen Time: everything behind `BlockingService` (real + mock; mock in Simulator/previews). Named
  `ManagedSettingsStore`s per context (`session`, `block-<id>`, `hardmode`). 15-min DeviceActivity minimum.
  Max 10 blocks. Shield UI is ShieldConfiguration only (no SwiftUI). Present FamilyActivityPicker via
  `.familyActivityPicker(isPresented:selection:)` from a stable context, never a nested sheet.
- Only APIs certain to exist in the iOS 26 SDK with exact signatures. When unsure → simpler, older API.
- Timer correctness: store start/end `Date`s, compute remaining from `Date`, never a ticking counter.
- Every user-facing string goes through the String Catalog (`Localizable.xcstrings`). English only for now.
- DEBUG-only: seed data, Debug menu, Component Gallery, `-MiloSkipPaywall` bypass. Compiled out of Release.
- Privacy manifests for app + each extension. No analytics, no tracking, no network.

## Design system (summary — full spec in DESIGN.md)
- Direction: **"Opal, but lighter, with Tiimo's warmth"** — misty morning in a greenhouse.
- Three moods: **Day** (pearl canvas + sage/mint glow, frosted white glass), **Dusk** (active session,
  shield, session-complete: deep moss gradient, smoky glass), **Night** (system dark: near-black + green-teal glow).
- Signature moment: Hold to Start → Day dissolves into Dusk via circular reveal (~0.9s); reverse on end.
  Crossfade fallback under Reduce Motion.
- Type: **Instrument Serif** display (bundled OFL), SF Pro UI, SF Rounded for chips/counts/labels,
  monospaced digits for timers with `.contentTransition(.numericText())`. Dynamic Type via scaled metrics.
- Corners: cards 24–28, sheets 32, chips/buttons capsule, always `.continuous`. Spacing 4pt scale, margins 20.
- Tab bar: floating glass pill (`.glassEffect`), Today · Plan · Focus · Milo (Milo's face), raised inner capsule
  with `matchedGeometryEffect`. Hidden during focus sessions.
- Motion: checks `.snappy` 0.85→1 + success haptic; celebrations `.bouncy`; transitions `.smooth`;
  hold buttons ramp haptics every ~150ms; ambient MeshGradient drift via `TimelineView(.animation)`,
  static under Reduce Motion. Reduce Transparency → solid cards.
- **Avoid**: default List/Form styling, system blue, mixed SF Symbol weights, harsh shadows, too many accents,
  centred-everything, cramped rows, truncated text, "No items" labels, grey placeholder boxes,
  inconsistent radii, gradients everywhere, emoji overload.
- Voice: Milo is warm, brief, second person, few exclamation marks, **never guilt**, no productivity-bro tone.
  All copy original — never copied from Opal or Tiimo. No made-up statistics.
- Milo the mascot (v2): ORIGINAL round, mochi-soft pearl (pearl white, warm cream base, faint opal tint), dot eyes,
  rosy cheeks, little round side nubs; the streak shows as soft gold rays → glow (no sprout). Not a purple blob with sunglasses.
  `MiloView(mood:size:)` from Shapes/Paths; moods: idle, happy, cheering, proud, sleepy, meditating, curious,
  wave, supportive.

## Compile-review checklist (7.3)
missing imports · wrong signatures/initializers · Sendable / actor isolation · `@Model` rules · `#Preview`
correctness · exhaustive switches · unbalanced braces · typos in asset/colour/font/string/product-ID names ·
target membership in project.yml · entitlements + App Group IDs match · Info.plist keys (fonts, extension
point identifiers, NSSupportsLiveActivities, background audio). Log anything uncertain in KNOWN_RISKS.md
with file:line + likely fix.

# Known risks: check these first

Milo was written blind. MiloCore compiles and its 47 tests pass on Swift 6.2. Every other Swift file was
parse-checked and reviewed by three independent strict "be the compiler" passes, and the language-level isolation
patterns were verified with stubs on Swift 6.2 (`-default-isolation MainActor`). What's left is SDK-surface
uncertainty: ordered by likelihood, each with `file:line → likely fix`.

## Likely to need a one-line fix on first build
1. **DeviceActivityReport scene isolation**: `Extensions/MiloReport/TotalActivityReport.swift:17`.
   The scene is MainActor by default and conforms to a nonisolated protocol. If Xcode reports a conformance isolation
   error: make it `nonisolated struct TotalActivityReport` with `let content: @MainActor (ActivitySummary) -> TotalActivityView`,
   or set `SWIFT_DEFAULT_ACTOR_ISOLATION: nonisolated` on the MiloReport target only (in `project.yml`).
2. **ShieldAction completion handlers**: `Extensions/MiloShieldAction/ShieldActionExtension.swift:9,13,17`.
   If the SDK marks `completionHandler` as `@Sendable`, the override signatures must match → add `@Sendable` to the parameter type.
3. **Notification delegate witnesses**: `App/Services/NotificationService.swift` (`NotificationDelegate`).
   If Xcode flags an isolation mismatch on the async delegate methods → mark both `@concurrent`, or switch to the
   completion-handler variants.
4. **`EnvironmentValues` extension properties**: `Shared/Design/Palette.swift:158`, `Shared/Design/MiloView.swift:64`.
   The keys are `nonisolated`. If key-path/isolation errors appear → mark the computed properties `nonisolated`.
5. **SwiftData + default MainActor isolation**: `App/Models/Models.swift`. `@Model` classes are MainActor-isolated.
   Apple's Xcode 26 template uses the same setup, so this should build. If `#Predicate`/`SortDescriptor` key paths are flagged →
   spell the generic explicitly (`#Predicate<TaskItem> { … }`), or move the fetch into a MainActor helper.
6. **Live Activity updates from Tasks**: `App/Services/FocusSessionEngine.swift` (`updateLiveActivity`, `endLiveActivity`).
   If region analysis complains that `Activity` is non-Sendable → move the loop into a `nonisolated static func … async`
   that takes the id and the content.
7. **`FlowLayout` call syntax**: `App/Features/Plan/ReviewFlows.swift:117`, `App/Features/Onboarding/OnboardingFlow.swift:182,337`.
   `FlowLayout { … }` relies on Layout's `callAsFunction`. If rejected → `FlowLayout(spacing: x).callAsFunction { … }`. If a
   ConformanceIsolation error appears on `FlowLayout` → `nonisolated struct FlowLayout`.
8. **Method references as closures**: `App/Features/Today/TodayView.swift:85`, `App/Features/Focus/FocusView.swift:73`,
   `App/Features/Today/QuickAddSheet.swift`. If Swift 6 objects to `onAppear(perform: setup)` / `.onSubmit(add)` → wrap in `{ setup() }`.

### Goal loop update (written blind; check on first build)
- `App/Components/PlannerComponents.swift` `MiloToggleBody`: uses `@Environment(\.labelsVisibility)` (iOS 18+). If it doesn't resolve, pass `showsLabel: false` from call sites instead.
- `App/Features/Milo/MiloTabView.swift` chart: `BarMark(x:yStart:yEnd:)` with `.chartYScale(domain:)`. If bars stack, check both marks use `yStart`/`yEnd`.
- `App/Services/NotificationService.swift`: `NotificationService.Info` is `nonisolated enum` so the delegate can read it off the main actor. If the compiler still complains, read the userInfo keys as string literals there.
- SwiftData migration: new optional attributes (`TaskItem.scheduledTime`, `WeeklyPriority.weeklyTargetMinutes`, `FocusSession.linkedPriorityID/linkedGoalID`) and a new `WeekReflection` model rely on automatic lightweight migration. If the store fails to open, `MiloStore.make` falls back to a fresh local store — check existing data survives on a device that ran the previous build.
- `App/Features/Plan/ReviewFlows.swift`: `ForEach($drafts) { $d in … }` binding-ForEach; if the type checker struggles, split `draftRow` into its own `View` struct.
- `App/Services/NotificationService.swift:191`: task reminders use `.timeSensitive`, but `App/Milo.entitlements` has no `com.apple.developer.usernotifications.time-sensitive`; iOS silently delivers them as `.active`. Add the entitlement if they should break through Focus modes.
- `App/Features/Plan/ReviewFlows.swift:170`: catalog key corrected by hand to `%@ · %lld/%lld tasks done` (`scripts/extract-strings.py` had typed `linkedTotal` as `%@`). If the script is re-run and the key reverts, fix the script's type guess.

## Project / tooling
9. **XcodeGen version**: `project.yml` → `MiloReport` uses `type: extensionkit-extension`. That needs a recent XcodeGen (≥ 2.38 recommended).
   If your XcodeGen doesn't know the type, `brew upgrade xcodegen`.
10. **Report extension embedding**: if the report shows blank in the app, check that Build Phases › Embed ExtensionKit Extensions
    contains `MiloReport.appex` (XcodeGen should add it). The DeviceActivityReport only renders on a real device with Screen Time authorized.
11. **App Group provisioning**: all six targets must share `group.<your prefix>`. If widgets show placeholders or the shield
    shows generic copy, the App Group isn't provisioned on one of the targets.

## Behaviour to verify on device
12. **Intervals that start in the past**: `Shared/ScreenTime/ScreenTimeKit.swift` (`scheduleSession`, `scheduleRelock`).
    To satisfy DeviceActivity's 15-minute minimum, short safety-net intervals start in the past ([end−15m, end]). If iOS rejects
    them (`intervalTooShort`/invalid), the session shield still clears when the app ends the session or reopens. Only the
    "app was killed" safety net is lost. Alternative: drop `scheduleRelock` and lift shields only for the current context.
13. **Blocks crossing midnight**: `ActivityScheduler.syncBlocks` uses a daily repeating schedule with `intervalEnd < intervalStart`
    (e.g. 22:30–07:00). This should work; verify that `intervalDidEnd` fires next morning.
14. **FamilyActivityPicker in sheets**: `App/Features/Focus/SoundAndModes.swift:161` and `App/Features/Blocks/BlocksViews.swift` (editor, list).
    Pickers use the `.familyActivityPicker` modifier, but some host views are themselves sheets. On some iOS versions, cancelling the picker
    dismisses the parent sheet. If you see that, move the picker to `FocusView` (stable context) and pass the binding down.
15. **SwiftData cross-process**: widgets never write SwiftData. They queue completions in App Group defaults, and the app applies them on
    foreground (`TaskSync.applyPendingCompletions`). App Intents that do write SwiftData run in the app's process, by design.
16. **StoreKit pay-up-front offer**: `App/Resources/Milo.storekit` (`milo.pro.annual.offer`). Verify that Xcode accepts the
    `payUpFront` intro offer in the local configuration. If not, edit the product in Xcode's StoreKit editor (Introductory Offer → Pay up front, 1 year, €17.99).
17. **`openAppWhenRun`**: `Shared/Intents/SharedIntents.swift:75`. Possibly deprecated in iOS 26 in favour of `supportedModes`.
    That's only a warning.
18. **`product.purchase()`**: `App/Services/EntitlementManager.swift:86`. Might warn in favour of `purchase(confirmIn:)`. Warning only.

## Product placeholders (intentional)
- Prices are test values in `Milo.storekit`; Terms/Privacy/Support URLs in `App/Brand.swift` are `example.com`.
- Forest (birds) and Lo-fi sounds have empty slots (`App/Resources/Sounds/`); their tiles are hidden until files exist.
- Family Controls **Distribution** entitlement must be requested before TestFlight (see FIRST_BUILD.md §7).

## Already handled during review (for reference)
Missing `import FamilyControls` in the report view · a `Text(Text)` call in the downsell · an ambiguous `.none` in task detail ·
a method reference to a MainActor static · `BarMark.clipShape` → `cornerRadius` · picker modifiers stacked on one view ·
recursive toggle style inside the accessibility representation · sound restarting on every foreground ·
web-category shields leaking from Touch Grass · string-range `#Predicate` replaced with an in-memory filter ·
non-Sendable static `IntentDescription` lets → computed vars · Live Activity “+5 min” when the app was launched in the
background (engine now hydrates the session from the App Group) · paywall flashing for subscribers at launch (calm hold screen while
StoreKit confirms, 3 s fallback) · a flaky MiloCore test comparing JSON-round-tripped `Date()`s.

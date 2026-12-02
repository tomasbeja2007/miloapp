# First build: step by step

## 1. Run a fresh clone in the simulator
Open `Milo.xcodeproj` in Xcode 26 or later. Select the **Milo** scheme and an iPhone simulator running
iOS 26 or later, then press **⌘R**. The project, shared scheme, Info.plists and entitlements are checked in.
The simulator uses the bundled StoreKit configuration and requires no development team.

## 2. Configure signing for a physical iPhone
Install XcodeGen (`brew install xcodegen`) if you need to regenerate the project.
Open `project.yml`. At the very top, under `settings: base:`, edit:
```yaml
DEVELOPMENT_TEAM: "ABCDE12345"          # your 10-character Team ID (Xcode › Settings › Accounts)
MILO_BUNDLE_PREFIX: com.yourname.milo   # your reverse-DNS prefix
```
Everything derives from these: bundle IDs (`$(MILO_BUNDLE_PREFIX)`, `.monitor`, `.shield`, `.shieldaction`,
`.report`, `.widgets`), the App Group (`group.$(MILO_BUNDLE_PREFIX)`) and every entitlements file.

## 3. Regenerate after changing the project spec
```bash
xcodegen generate
```
Commit the regenerated project, shared scheme, Info.plists and entitlements along with any changes to `project.yml`.

## 4. Open and pick the StoreKit configuration
1. `open Milo.xcodeproj`
2. Product › Scheme › Edit Scheme › Run › Options › **StoreKit Configuration** should already be `Milo.storekit`
   (XcodeGen sets it). If it's empty, choose `App/Resources/Milo.storekit`.
3. Signing: select the **Milo** target and each extension target (MiloMonitor, MiloShield, MiloShieldAction,
   MiloReport, MiloWidgets). With Automatic signing and your team set, Xcode registers the App Group and
   capabilities. If it complains about the App Group, add `group.<your prefix>` under Signing & Capabilities › App Groups
   for each target (all six share the same group).

## 5. Run on the Simulator
- Screen Time doesn't work in the Simulator, so `ScreenTime` automatically uses `MockBlockingService`. Everything
  still looks and behaves complete (shields are simulated).
- The paywall is mandatory. To test the app freely, either buy a plan with the local StoreKit config (instant and
  free in the Simulator) or turn on the debug bypass: Edit Scheme › Arguments › enable `-MiloSkipPaywall`.
- To fill the app with realistic sample data, enable the `-MiloSeedData` launch argument once (or use
  Milo tab › ⚙︎ › Debug menu › Reseed sample data). DEBUG-only; compiled out of Release.

## 6. Run on a real iPhone (Screen Time)
1. Plug in an iPhone on iOS 26, select it as the run destination, Run.
2. Go through onboarding and allow Screen Time ("Connect Screen Time"); pick distracting apps.
3. Start a 15-minute focus session with blocked apps. Open a blocked app and you should see the Milo shield.
   "I need a minute" grants 60 seconds; the shield comes back on its own.
4. Development builds can use the Family Controls entitlement immediately.

## 7. Before TestFlight / App Store
- Request the **Family Controls (Distribution)** entitlement from Apple for **every** bundle ID that carries it:
  the app, `.monitor`, `.shield`, `.shieldaction` and `.report`
  (https://developer.apple.com/contact/request/family-controls-distribution). Without it, TestFlight/App Store
  builds can't use Screen Time.
- Create the subscription group "Milo Pro" in App Store Connect with `milo.pro.annual` (7-day free trial),
  `milo.pro.monthly` and `milo.pro.annual.offer` (pay-up-front intro €17.99 for 1 year). IDs live in `App/Brand.swift`.
- Replace the placeholder Terms/Privacy/Support URLs in `App/Brand.swift`.
- Optional: add licensed loops `App/Resources/Sounds/birds.m4a` and `lofi.m4a`, then run `xcodegen generate` again.

## Most likely first-build errors and fixes
| Symptom | Fix |
|---|---|
| `Conformance of 'X' to protocol 'Y' crosses into main actor-isolated code` | Mark the type `nonisolated` (pattern used throughout, e.g. `nonisolated struct GemShape: Shape`). |
| `Main actor-isolated … cannot be referenced from a nonisolated context` in an extension/intent | Add `nonisolated` to the helper, or call it with `await` from an async context. |
| `DeviceActivityReport` extension: isolation error on `TotalActivityReport.content` / `makeConfiguration` | Mark `TotalActivityReport` `nonisolated` and make `TotalActivityView`'s use `@MainActor` in the closure, or set `SWIFT_DEFAULT_ACTOR_ISOLATION = nonisolated` for the MiloReport target only. |
| XcodeGen: unknown product type `extensionkit-extension` | Update XcodeGen (`brew upgrade xcodegen`, ≥ 2.38). |
| "Embedded binary's bundle identifier is not prefixed…" | Make sure you only edited `MILO_BUNDLE_PREFIX` (all IDs derive from it). |
| App Group not found at runtime (blank widgets) | Add the same `group.<prefix>` to App Groups on all six targets, delete the app and run again. |
| StoreKit products don't load | Check the scheme's StoreKit Configuration is `Milo.storekit`. |
| `#Predicate` complaint on a string comparison (`dayRaw >= a`) | Replace that fetch with an unfiltered fetch + Swift `filter` (in `TaskRepository.tasks(from:through:)`). |

Run the blind-build checks any time:
```bash
python3 scripts/check-consistency.py
```
```bash
./scripts/test-core.sh
```

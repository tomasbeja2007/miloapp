import SwiftUI
import SwiftData
import MiloCore

/// Gates the app: Onboarding → Paywall → App. The paywall comes back if the entitlement lapses.
struct RootView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(EntitlementManager.self) private var entitlements
    @Environment(FocusSessionEngine.self) private var engine
    @Environment(MilestoneService.self) private var milestones
    @Environment(\.modelContext) private var context

    @State private var streakStage = 2
    @State private var entitlementWaitTimedOut = false

    var body: some View {
        ZStack {
            if !settings.onboardingComplete {
                OnboardingFlow()
                    .transition(.opacity)
            } else if !entitlements.hasAccess && !entitlements.hasLoaded && !entitlementWaitTimedOut {
                // Subscribers shouldn't see the paywall flash while StoreKit checks entitlements.
                LaunchHold()
                    .transition(.opacity)
                    .task {
                        try? await Task.sleep(for: .seconds(3))
                        entitlementWaitTimedOut = true
                    }
            } else if !entitlements.hasAccess {
                PaywallFlow(context: .gate)
                    .transition(.opacity)
            } else {
                MainTabView()
                    .transition(.opacity)
            }
        }
        .animation(Motion.screen, value: settings.onboardingComplete)
        .animation(Motion.screen, value: entitlements.hasAccess)
        .environment(\.miloSproutStage, streakStage)
        .fullScreenCover(item: Binding(get: { engine.completion }, set: { if $0 == nil { engine.dismissCompletion() } })) { summary in
            SessionCompleteView(summary: summary)
        }
        .fullScreenCover(item: Binding(get: { revealCandidate }, set: { if $0 == nil, let id = revealCandidate?.id { milestones.markRevealed(id) } })) { gem in
            GemRevealView(milestone: gem.id) { milestones.markRevealed(gem.id) }
        }
        .task(id: engine.completion == nil) { refreshStreak() }
    }

    /// Show queued gem reveals only when nothing else is covering the screen.
    private var revealCandidate: RevealItem? {
        guard engine.completion == nil, settings.onboardingComplete, entitlements.hasAccess,
              let first = milestones.pendingReveal.first else { return nil }
        return RevealItem(id: first)
    }

    private func refreshStreak() {
        let streak = StatsService.quick(context: context, calendar: settings.calendar).streak
        streakStage = Streaks.sproutStage(streak: streak)
    }
}

struct RevealItem: Identifiable, Equatable {
    var id: MilestoneID
}

/// Calm hold screen while StoreKit confirms the subscription at launch.
struct LaunchHold: View {
    var body: some View {
        ZStack {
            OrbGlowBackground()
            MiloView(mood: .idle, size: 120)
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Loading"))
    }
}

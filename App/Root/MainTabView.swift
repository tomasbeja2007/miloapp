import SwiftData
import SwiftUI
import MiloCore

/// Four tabs under a floating glass pill. The tab bar hides during a focus session (Dusk takes over).
struct MainTabView: View {
    @Environment(AppRouter.self) private var router
    @Environment(FocusSessionEngine.self) private var engine
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        @Bindable var router = router
        ZStack {
            Group {
                switch router.tab {
                case .today: TodayView()
                case .plan: PlanView()
                case .focus: FocusView()
                case .milo: MiloTabView()
                }
            }
            .transition(.opacity)

            if engine.isActive {
                ActiveSessionView()
                    .transition(reduceMotion ? .opacity : .duskReveal)
                    .zIndex(2)
            }
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.35) : Motion.reveal, value: engine.isActive)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !engine.isActive {
                MiloTabBar(selection: $router.tab)
                    .padding(.horizontal, Space.margin)
                    .padding(.bottom, 4)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(isPresented: $router.showQuickAdd, onDismiss: { router.presentPendingGoalSteps() }) {
            QuickAddSheet()
        }
        .sheet(item: $router.goalSteps) { start in
            GoalStepsFlow(start: start)
        }
        .sheet(isPresented: $router.showWeeklyReview) {
            WeeklyReviewFlow()
        }
        .sheet(isPresented: $router.showMonthlyReview) {
            MonthlyReviewFlow()
        }
        .task {
            try? await Task.sleep(for: .milliseconds(800))
            ReviewScheduler.check(settings: settings, router: router, context: context)
        }
    }
}

/// Floating glass pill tab bar with a raised inner capsule that slides between tabs.
struct MiloTabBar: View {
    @Binding var selection: AppRouter.Tab
    @Namespace private var namespace
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        HStack(spacing: 2) {
            ForEach(AppRouter.Tab.allCases, id: \.self) { tab in
                Button {
                    guard selection != tab else { return }
                    withAnimation(.snappy(duration: 0.32)) { selection = tab }
                    Haptics.selection()
                } label: {
                    VStack(spacing: 3) {
                        icon(for: tab)
                            .frame(height: 24)
                        Text(title(for: tab))
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(selection == tab ? Palette.ink : Palette.inkSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background {
                        if selection == tab {
                            Capsule()
                                .fill(Palette.chipFill)
                                .shadow(color: Palette.shadow, radius: 7, y: 3)
                                .matchedGeometryEffect(id: "selected", in: namespace)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(title(for: tab)))
                .accessibilityAddTraits(selection == tab ? [.isSelected, .isButton] : .isButton)
            }
        }
        .padding(7)
        .background {
            if reduceTransparency {
                Capsule().fill(Palette.solidCard)
            }
        }
        .glassEffect(reduceTransparency ? Glass.identity : Glass.regular.interactive(), in: Capsule())
        .shadow(color: Palette.shadow, radius: 20, y: 8)
    }

    @ViewBuilder
    private func icon(for tab: AppRouter.Tab) -> some View {
        switch tab {
        case .today: Image(systemName: "checkmark.square").font(.system(size: 20, weight: .medium))
        case .plan: Image(systemName: "calendar").font(.system(size: 20, weight: .medium))
        case .focus: Image(systemName: "timer").font(.system(size: 20, weight: .medium))
        case .milo: MiloView(mood: selection == .milo ? .happy : .idle, size: 32, animated: false, showsShadow: false)
                .frame(width: 32, height: 24)
        }
    }

    private func title(for tab: AppRouter.Tab) -> LocalizedStringKey {
        switch tab {
        case .today: return "Today"
        case .plan: return "Plan"
        case .focus: return "Focus"
        case .milo: return "Milo"
        }
    }
}

// MARK: - Day → Dusk circular reveal

/// Expands a circle from the Hold to Start button (bottom centre) to reveal Dusk.
struct CircleRevealModifier: ViewModifier {
    var progress: CGFloat

    func body(content: Content) -> some View {
        content.mask {
            GeometryReader { geo in
                let origin = CGPoint(x: geo.size.width / 2, y: geo.size.height - 110)
                let maxRadius = hypot(geo.size.width, geo.size.height) * 1.05
                Circle()
                    .frame(width: maxRadius * 2 * progress, height: maxRadius * 2 * progress)
                    .position(origin)
            }
            .ignoresSafeArea()
        }
    }
}

extension AnyTransition {
    static var duskReveal: AnyTransition {
        .modifier(active: CircleRevealModifier(progress: 0.001), identity: CircleRevealModifier(progress: 1))
    }
}

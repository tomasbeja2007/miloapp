import SwiftUI
import SwiftData
import MiloCore

@main
struct MiloApp: App {
    @State private var settings = AppSettings.shared
    @State private var entitlements = EntitlementManager.shared
    @State private var router = AppRouter.shared
    @State private var engine = FocusSessionEngine.shared
    @State private var screenTime = ScreenTime.shared
    @State private var milestones = MilestoneService.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        NotificationService.shared.configure()
        EntitlementManager.shared.start()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-MiloSeedData") {
            SeedData.reseed(context: MiloStore.context)
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(settings)
                .environment(entitlements)
                .environment(router)
                .environment(engine)
                .environment(screenTime)
                .environment(milestones)
                .preferredColorScheme(settings.appearance.colorScheme)
                .onOpenURL { router.handle($0) }
                .onChange(of: scenePhase, initial: true) { _, phase in
                    guard phase == .active else { return }
                    becameActive()
                }
        }
        .modelContainer(MiloStore.shared)
    }

    private func becameActive() {
        screenTime.refresh()
        TaskSync.applyPendingCompletions()
        let cal = settings.calendar
        TaskRepository.materialize(day: cal.day(Date()), calendar: cal.calendar)
        engine.restore()
        router.consumePendingRequests()
        TaskSync.refreshWidgets()
        NotificationService.shared.syncTaskReminders()
        Task { await entitlements.refresh() }
    }
}

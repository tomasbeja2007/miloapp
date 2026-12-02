import Foundation
import AppIntents
import ActivityKit
import WidgetKit
import MiloCore

/// Live Activity payload for a running focus session.
nonisolated struct FocusActivityAttributes: ActivityAttributes {
    nonisolated struct ContentState: Codable, Hashable {
        /// When the session ends (if not paused).
        var endsAt: Date
        /// Seconds left while paused (nil when running).
        var pausedRemaining: TimeInterval?
        var linkedTask: String?
        var progressStart: Date
    }

    var sessionID: String
    var modeName: String
    var modeEmoji: String
}

/// "+5 min" button on the Live Activity. LiveActivityIntents run in the app's process.
nonisolated struct ExtendFocusIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Add 5 minutes"
    static let isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        #if !MILO_WIDGET_EXTENSION
        await FocusSessionEngine.shared.extend(minutes: 5)
        #endif
        return .result()
    }
}

/// Checks off a task from a widget. Runs in the widget process, so it writes to the App Group:
/// optimistic snapshot update + a pending completion the app applies to SwiftData on foreground.
nonisolated struct CompleteTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Complete task"
    static let isDiscoverable = false

    @Parameter(title: "Task ID")
    var taskID: String

    init() {}

    init(taskID: UUID) {
        self.taskID = taskID.uuidString
    }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: taskID) else { return .result() }
        let store = AppGroup.store
        store.updateState { state in
            if !state.pendingCompletions.contains(id) { state.pendingCompletions.append(id) }
        }
        if var snapshot = store.loadSnapshot() {
            snapshot.markDone(id)
            store.saveSnapshot(snapshot)
        }
        #if !MILO_WIDGET_EXTENSION
        await TaskSync.applyPendingCompletions()
        #endif
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

/// Opens Milo on the Focus tab (widget, Control Center, Shortcuts).
nonisolated struct StartFocusIntent: AppIntent {
    static let title: LocalizedStringResource = "Start a focus session"
    static var description: IntentDescription { IntentDescription("Opens Milo, ready to focus.") }
    static let openAppWhenRun = true

    init() {}

    func perform() async throws -> some IntentResult {
        AppGroup.store.updateState { $0.pendingFocusRequest = Date() }
        #if !MILO_WIDGET_EXTENSION
        await AppRouter.shared.openFocus()
        #endif
        return .result()
    }
}

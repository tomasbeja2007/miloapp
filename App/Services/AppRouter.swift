import Foundation
import Observation
import MiloCore

/// Tab selection, global sheets and deep links (milo://focus, milo://today, milo://add).
@Observable
final class AppRouter {
    static let shared = AppRouter()

    enum Tab: String, CaseIterable, Hashable {
        case today, plan, focus, milo
    }

    var tab: Tab = .today
    var showQuickAdd = false
    /// Day + part of day to pre-fill quick add (from a group's dashed add row).
    var quickAddPreset: QuickAddPreset?
    /// A task (and duration) to pre-fill on the focus setup screen. A fresh id each time so repeats still apply.
    var focusRequest: FocusRequest?
    var showWeeklyReview = false
    var showMonthlyReview = false
    /// The goal/priority follow-up ("What's one step this week?" → "What can you do today?").
    var goalSteps: GoalStepsStart?
    /// Queued while another sheet is still closing; shown from its onDismiss.
    var pendingGoalSteps: GoalStepsStart?

    func presentPendingGoalSteps() {
        guard let pending = pendingGoalSteps else { return }
        pendingGoalSteps = nil
        goalSteps = pending
    }

    func quickAdd(day: DayKey? = nil, timeOfDay: TimeOfDay? = nil) {
        quickAddPreset = QuickAddPreset(day: day, timeOfDay: timeOfDay)
        showQuickAdd = true
    }

    /// Opens Focus, optionally with a task (and minutes) pre-filled, ready for Hold to Start.
    func openFocus(taskID: UUID? = nil, minutes: Int? = nil) {
        if taskID != nil || minutes != nil {
            focusRequest = FocusRequest(taskID: taskID, minutes: minutes)
        }
        tab = .focus
    }

    func handle(_ url: URL) {
        guard url.scheme == Brand.urlScheme else { return }
        switch url.host() {
        case "focus": openFocus()
        case "today": tab = .today
        case "plan": tab = .plan
        case "add":
            tab = .today
            showQuickAdd = true
        case "review": showWeeklyReview = true
        default: break
        }
    }

    /// Consumes a focus request left by an intent that ran while the app was closed.
    func consumePendingRequests() {
        let state = AppGroup.store.loadState()
        if let requested = state.pendingFocusRequest, Date().timeIntervalSince(requested) < 600 {
            openFocus()
        }
        if state.pendingFocusRequest != nil {
            AppGroup.store.updateState { $0.pendingFocusRequest = nil }
        }
    }
}

struct FocusRequest: Equatable {
    var id = UUID()
    var taskID: UUID?
    var minutes: Int?
}

struct QuickAddPreset: Equatable {
    var day: DayKey?
    var timeOfDay: TimeOfDay?
}

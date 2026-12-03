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
    /// What to pre-select as "Focusing on" on the focus setup screen.
    var focusTarget: FocusTarget?
    var showWeeklyReview = false
    var showMonthlyReview = false

    func quickAdd(day: DayKey? = nil, timeOfDay: TimeOfDay? = nil) {
        quickAddPreset = QuickAddPreset(day: day, timeOfDay: timeOfDay)
        showQuickAdd = true
    }

    func openFocus(taskID: UUID? = nil) {
        openFocus(target: taskID.map(FocusTarget.task))
    }

    func openFocus(target: FocusTarget?) {
        focusTarget = target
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

struct QuickAddPreset: Equatable {
    var day: DayKey?
    var timeOfDay: TimeOfDay?
}

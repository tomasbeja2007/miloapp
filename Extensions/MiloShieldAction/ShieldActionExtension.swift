import Foundation
import ManagedSettings
import DeviceActivity
import MiloCore

/// Handles the shield buttons: "Back to focus" closes; "I need a minute" grants a one-time 1-minute unlock
/// (logged), then the monitor re-shields when the [now−14m, now+1m] activity ends.
nonisolated final class ShieldActionExtension: ShieldActionDelegate {
    override func handle(action: ShieldAction, for application: ApplicationToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        completionHandler(respond(to: action))
    }

    override func handle(action: ShieldAction, for webDomain: WebDomainToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        completionHandler(respond(to: action))
    }

    override func handle(action: ShieldAction, for category: ActivityCategoryToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        completionHandler(respond(to: action))
    }

    private func respond(to action: ShieldAction) -> ShieldActionResponse {
        switch action {
        case .primaryButtonPressed:
            return .close
        case .secondaryButtonPressed:
            let now = Date()
            let state = AppGroup.store.loadState()
            guard !state.isHardModeActive(at: now, calendar: .current) else { return .close }
            let updated = AppGroup.store.updateState { s in
                s.minuteUnlocks.append(now)
                s.unlockedUntil = now.addingTimeInterval(60)
            }
            ShieldController.liftAll(state: updated)
            do {
                try ActivityScheduler.scheduleRelock(after: 60, now: now)
            } catch {
                // If we can't guarantee re-shielding, don't lift.
                ShieldController.reapply(state: updated)
                return .close
            }
            return .defer
        @unknown default:
            return .close
        }
    }
}

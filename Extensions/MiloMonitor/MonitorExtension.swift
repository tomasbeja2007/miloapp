import Foundation
import DeviceActivity
import ManagedSettings
import FamilyControls
import MiloCore

/// Applies and removes shields at schedule and session boundaries, even if the app was killed.
/// Tiny on purpose: extensions have tight memory limits and no network.
nonisolated final class MonitorExtension: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        let name = activity.rawValue
        let state = AppGroup.store.loadState()

        if let blockID = ScreenTimeNames.blockID(fromActivity: name) {
            // Daily repeating activity: only shield on the block's weekdays.
            guard let block = state.blocks.first(where: { $0.id == blockID }), block.enabled,
                  block.window.runs(onDayStartingAt: Date(), calendar: .current),
                  !state.isTemporarilyUnlocked,
                  let selection = SelectionVault.load(ScreenTimeNames.blockSelection(blockID)) else { return }
            ShieldController.apply(selection, storeName: ScreenTimeNames.blockStore(blockID))
            if block.hardMode { ShieldController.setHardMode(true) }
        } else if name == ScreenTimeNames.sessionActivity {
            ShieldController.reapply(state: state)
        }
        // Unlock activities: nothing to do at start (shields were lifted by ShieldAction).
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        let name = activity.rawValue
        if let blockID = ScreenTimeNames.blockID(fromActivity: name) {
            ShieldController.clear(storeName: ScreenTimeNames.blockStore(blockID))
            let state = AppGroup.store.loadState()
            ShieldController.setHardMode(state.isHardModeActive(at: Date(), calendar: .current))
        } else if name == ScreenTimeNames.sessionActivity {
            // Safety net: the session is over even if the app never came back.
            ShieldController.clear(storeName: ScreenTimeNames.sessionStore)
            AppGroup.store.updateState { state in
                if let s = state.session, s.clock.isFinished(at: Date().addingTimeInterval(5)) { state.session = nil }
            }
            let state = AppGroup.store.loadState()
            ShieldController.setHardMode(state.isHardModeActive(at: Date(), calendar: .current))
        } else if name.hasPrefix(ScreenTimeNames.unlockActivityPrefix) {
            // "I need a minute" is over: put back whatever should be shielded now.
            let state = AppGroup.store.updateState { $0.unlockedUntil = nil }
            ShieldController.reapply(state: state)
        }
    }
}

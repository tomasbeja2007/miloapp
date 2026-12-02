import Foundation
import FamilyControls
import ManagedSettings
import DeviceActivity
import MiloCore

/// Persists the opaque FamilyActivitySelection (Codable) in App Group defaults, per context.
nonisolated enum SelectionVault {
    static func load(_ context: String) -> FamilyActivitySelection? {
        guard let data = AppGroup.defaults.data(forKey: ScreenTimeNames.selectionKey(context)) else { return nil }
        return try? PropertyListDecoder().decode(FamilyActivitySelection.self, from: data)
    }

    static func save(_ selection: FamilyActivitySelection, for context: String) {
        guard let data = try? PropertyListEncoder().encode(selection) else { return }
        AppGroup.defaults.set(data, forKey: ScreenTimeNames.selectionKey(context))
    }

    static func remove(_ context: String) {
        AppGroup.defaults.removeObject(forKey: ScreenTimeNames.selectionKey(context))
    }

    static func count(_ selection: FamilyActivitySelection) -> Int {
        selection.applicationTokens.count + selection.categoryTokens.count + selection.webDomainTokens.count
    }
}

/// Applies and clears shields in *named* stores so ending one context never clears another.
nonisolated enum ShieldController {
    static func store(_ name: String) -> ManagedSettingsStore {
        ManagedSettingsStore(named: ManagedSettingsStore.Name(name))
    }

    static func apply(_ selection: FamilyActivitySelection, storeName: String) {
        let allowed = SelectionVault.load(ScreenTimeNames.allowedSelection)?.applicationTokens ?? []
        let s = store(storeName)
        let apps = selection.applicationTokens.subtracting(allowed)
        s.shield.applications = apps.isEmpty ? nil : apps
        s.shield.applicationCategories = selection.categoryTokens.isEmpty
            ? nil
            : .specific(selection.categoryTokens, except: allowed)
        s.shield.webDomains = selection.webDomainTokens.isEmpty ? nil : selection.webDomainTokens
        s.shield.webDomainCategories = nil // may be left over from a "Touch Grass" applyAll in the same store
    }

    /// Shields every app (except Always allowed) — "Touch Grass".
    static func applyAll(storeName: String) {
        let allowed = SelectionVault.load(ScreenTimeNames.allowedSelection)?.applicationTokens ?? []
        let s = store(storeName)
        s.shield.applications = nil
        s.shield.applicationCategories = .all(except: allowed)
        s.shield.webDomainCategories = .all()
    }

    static func clear(storeName: String) {
        store(storeName).clearAllSettings()
    }

    static func setHardMode(_ on: Bool) {
        store(ScreenTimeNames.hardModeStore).application.denyAppRemoval = on ? true : nil
    }

    /// Lifts every Milo shield (used by "I need a minute"). Hard Mode's uninstall protection stays.
    static func liftAll(state: SharedState) {
        clear(storeName: ScreenTimeNames.sessionStore)
        for block in state.blocks { clear(storeName: ScreenTimeNames.blockStore(block.id)) }
    }

    /// Re-applies whatever should be shielded right now (session + active blocks).
    static func reapply(state: SharedState, now: Date = Date(), calendar: Calendar = .current) {
        if let session = state.activeSession(at: now), session.blocksApps, session.blocksEverything {
            applyAll(storeName: ScreenTimeNames.sessionStore)
        } else if let session = state.activeSession(at: now), session.blocksApps,
           let selection = SelectionVault.load(ScreenTimeNames.sessionSelection) {
            apply(selection, storeName: ScreenTimeNames.sessionStore)
        } else {
            clear(storeName: ScreenTimeNames.sessionStore)
        }
        let active = Set(state.activeBlocks(at: now, calendar: calendar).map(\.0.id))
        for block in state.blocks {
            if active.contains(block.id), let selection = SelectionVault.load(ScreenTimeNames.blockSelection(block.id)) {
                apply(selection, storeName: ScreenTimeNames.blockStore(block.id))
            } else {
                clear(storeName: ScreenTimeNames.blockStore(block.id))
            }
        }
        setHardMode(state.isHardModeActive(at: now, calendar: calendar))
    }
}

/// DeviceActivity scheduling. Intervals must be ≥ 15 minutes, so short windows start in the past.
nonisolated enum ActivityScheduler {
    private static var center: DeviceActivityCenter { DeviceActivityCenter() }

    private static func components(_ date: Date, calendar: Calendar) -> DateComponents {
        calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
    }

    /// Safety net so the monitor clears the session shield at `end` even if the app is killed.
    static func scheduleSession(end: Date, now: Date = Date(), calendar: Calendar = .current) throws {
        let minimum = TimeInterval(FocusRules.minimumBlockingMinutes * 60)
        let start = min(now, end.addingTimeInterval(-minimum))
        let schedule = DeviceActivitySchedule(intervalStart: components(start, calendar: calendar),
                                              intervalEnd: components(end, calendar: calendar),
                                              repeats: false)
        let name = DeviceActivityName(ScreenTimeNames.sessionActivity)
        center.stopMonitoring([name])
        try center.startMonitoring(name, during: schedule)
    }

    static func stopSession() {
        center.stopMonitoring([DeviceActivityName(ScreenTimeNames.sessionActivity)])
    }

    /// One daily-repeating activity per block. The monitor checks the weekday when the interval starts.
    static func syncBlocks(_ blocks: [SharedState.Block]) {
        let c = center
        let wanted = blocks.filter { $0.enabled && $0.window.meetsMinimumDuration }.prefix(ScreenTimeNames.maxBlocks)
        let wantedNames = Set(wanted.map { ScreenTimeNames.blockActivity($0.id) })
        let stale = c.activities.filter { $0.rawValue.hasPrefix(ScreenTimeNames.blockActivityPrefix) && !wantedNames.contains($0.rawValue) }
        if !stale.isEmpty { c.stopMonitoring(stale) }
        for block in wanted {
            let schedule = DeviceActivitySchedule(intervalStart: block.window.start.dateComponents,
                                                  intervalEnd: block.window.end.dateComponents,
                                                  repeats: true)
            let name = DeviceActivityName(ScreenTimeNames.blockActivity(block.id))
            c.stopMonitoring([name])
            try? c.startMonitoring(name, during: schedule)
        }
        for block in blocks where !wanted.contains(where: { $0.id == block.id }) {
            ShieldController.clear(storeName: ScreenTimeNames.blockStore(block.id))
        }
    }

    /// Re-shield after a temporary unlock: interval [now − 14m, now + seconds] satisfies the 15-minute minimum.
    static func scheduleRelock(after seconds: TimeInterval = 60, now: Date = Date(), calendar: Calendar = .current) throws {
        let end = now.addingTimeInterval(seconds)
        let start = end.addingTimeInterval(-TimeInterval(FocusRules.minimumBlockingMinutes * 60))
        let schedule = DeviceActivitySchedule(intervalStart: components(start, calendar: calendar),
                                              intervalEnd: components(end, calendar: calendar),
                                              repeats: false)
        let c = center
        let old = c.activities.filter { $0.rawValue.hasPrefix(ScreenTimeNames.unlockActivityPrefix) }
        if !old.isEmpty { c.stopMonitoring(old) }
        try c.startMonitoring(DeviceActivityName(ScreenTimeNames.unlockActivityPrefix + String(Int(now.timeIntervalSince1970))), during: schedule)
    }
}

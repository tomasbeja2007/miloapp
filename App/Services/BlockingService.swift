import Foundation
import Observation
import FamilyControls
import MiloCore

/// Everything Screen Time goes through this. FamilyControls doesn't work in the Simulator,
/// so the mock is used there and in previews; the app still looks complete.
protocol BlockingService: AnyObject {
    var isAuthorized: Bool { get }
    var wasRevoked: Bool { get }
    var isMock: Bool { get }
    func refreshAuthorization()
    func requestAuthorization() async -> Bool
    /// Starts a session's shield (selection nil = no blocking) and the DeviceActivity safety net.
    func startSession(selection: FamilyActivitySelection?, blockEverything: Bool, end: Date, hardMode: Bool)
    func updateSessionEnd(_ end: Date)
    func endSession()
    func syncBlocks(_ blocks: [BlockSchedule])
    /// Hard Mode escape hatch (one per week): lift everything now.
    func emergencyUnlock()
}

@Observable
final class ScreenTime {
    static let shared = ScreenTime()

    let service: BlockingService
    /// Bumped whenever authorization changes so views re-read.
    var revision = 0

    init() {
        #if targetEnvironment(simulator)
        service = MockBlockingService()
        #else
        if ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1" {
            service = MockBlockingService()
        } else {
            service = RealBlockingService()
        }
        #endif
    }

    var isAuthorized: Bool {
        _ = revision
        return service.isAuthorized
    }

    var wasRevoked: Bool {
        _ = revision
        return service.wasRevoked
    }

    func refresh() {
        service.refreshAuthorization()
        AppGroup.store.updateState { $0.screenTimeAuthorized = service.isAuthorized }
        revision += 1
    }

    func requestAuthorization() async -> Bool {
        let ok = await service.requestAuthorization()
        refresh()
        return ok
    }

    // MARK: Selections (stored in the App Group so extensions can read them)

    var distracting: FamilyActivitySelection {
        get { _ = revision; return SelectionVault.load(ScreenTimeNames.distractingSelection) ?? FamilyActivitySelection() }
        set { SelectionVault.save(newValue, for: ScreenTimeNames.distractingSelection); revision += 1 }
    }

    var alwaysAllowed: FamilyActivitySelection {
        get { _ = revision; return SelectionVault.load(ScreenTimeNames.allowedSelection) ?? FamilyActivitySelection() }
        set { SelectionVault.save(newValue, for: ScreenTimeNames.allowedSelection); revision += 1 }
    }

    static func encode(_ selection: FamilyActivitySelection) -> Data? { try? PropertyListEncoder().encode(selection) }
    static func decode(_ data: Data?) -> FamilyActivitySelection? {
        guard let data else { return nil }
        return try? PropertyListDecoder().decode(FamilyActivitySelection.self, from: data)
    }
}

// MARK: - Real

final class RealBlockingService: BlockingService {
    private(set) var wasRevoked = false
    private var everApproved = UserDefaults.standard.bool(forKey: "milo.screentime.everApproved")
    let isMock = false

    var isAuthorized: Bool { AuthorizationCenter.shared.authorizationStatus == .approved }

    func refreshAuthorization() {
        if isAuthorized {
            everApproved = true
            UserDefaults.standard.set(true, forKey: "milo.screentime.everApproved")
            wasRevoked = false
        } else {
            wasRevoked = everApproved
        }
    }

    func requestAuthorization() async -> Bool {
        do {
            let center = AuthorizationCenter.shared
            try await center.requestAuthorization(for: .individual)
        } catch {
            return false
        }
        refreshAuthorization()
        return isAuthorized
    }

    func startSession(selection: FamilyActivitySelection?, blockEverything: Bool, end: Date, hardMode: Bool) {
        guard isAuthorized else { return }
        if blockEverything {
            ShieldController.applyAll(storeName: ScreenTimeNames.sessionStore)
        } else if let selection, SelectionVault.count(selection) > 0 {
            SelectionVault.save(selection, for: ScreenTimeNames.sessionSelection)
            ShieldController.apply(selection, storeName: ScreenTimeNames.sessionStore)
        } else {
            return
        }
        try? ActivityScheduler.scheduleSession(end: end)
        if hardMode { ShieldController.setHardMode(true) }
    }

    func updateSessionEnd(_ end: Date) {
        guard isAuthorized, AppGroup.store.loadState().session?.blocksApps == true else { return }
        try? ActivityScheduler.scheduleSession(end: end)
    }

    func endSession() {
        ShieldController.clear(storeName: ScreenTimeNames.sessionStore)
        ActivityScheduler.stopSession()
        SelectionVault.remove(ScreenTimeNames.sessionSelection)
        let state = AppGroup.store.loadState()
        ShieldController.setHardMode(state.isHardModeActive(at: Date(), calendar: .current))
    }

    func syncBlocks(_ blocks: [BlockSchedule]) {
        let shared = blocks.prefix(ScreenTimeNames.maxBlocks).map(\.shared)
        for block in blocks {
            let selection = block.usesDistractingSelection
                ? SelectionVault.load(ScreenTimeNames.distractingSelection)
                : ScreenTime.decode(block.selectionData)
            if let selection { SelectionVault.save(selection, for: ScreenTimeNames.blockSelection(block.id)) }
        }
        let state = AppGroup.store.updateState { $0.blocks = Array(shared) }
        guard isAuthorized else { return }
        ActivityScheduler.syncBlocks(Array(shared))
        ShieldController.reapply(state: state)
    }

    func emergencyUnlock() {
        let state = AppGroup.store.loadState()
        ShieldController.liftAll(state: state)
        ShieldController.setHardMode(false)
        ActivityScheduler.stopSession()
    }
}

// MARK: - Mock (Simulator, previews)

final class MockBlockingService: BlockingService {
    private(set) var isAuthorized = UserDefaults.standard.bool(forKey: "milo.mock.authorized")
    let wasRevoked = false
    let isMock = true
    private(set) var shielding = false

    func refreshAuthorization() {}

    func requestAuthorization() async -> Bool {
        try? await Task.sleep(for: .milliseconds(400))
        isAuthorized = true
        UserDefaults.standard.set(true, forKey: "milo.mock.authorized")
        return true
    }

    func startSession(selection: FamilyActivitySelection?, blockEverything: Bool, end: Date, hardMode: Bool) { shielding = selection != nil || blockEverything }
    func updateSessionEnd(_ end: Date) {}
    func endSession() { shielding = false }

    func syncBlocks(_ blocks: [BlockSchedule]) {
        AppGroup.store.updateState { $0.blocks = blocks.prefix(ScreenTimeNames.maxBlocks).map(\.shared) }
    }

    func emergencyUnlock() { shielding = false }
}

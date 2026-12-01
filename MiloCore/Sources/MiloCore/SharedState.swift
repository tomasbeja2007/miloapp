import Foundation

/// Names shared by the app and the Screen Time extensions. Keep them deterministic.
public enum ScreenTimeNames {
    public static let sessionStore = "session"
    public static let hardModeStore = "hardmode"
    public static func blockStore(_ id: UUID) -> String { "block-\(id.uuidString)" }

    public static let sessionActivity = "milo.session"
    public static let blockActivityPrefix = "milo.block."
    public static let unlockActivityPrefix = "milo.unlock."
    public static func blockActivity(_ id: UUID) -> String { blockActivityPrefix + id.uuidString }

    public static func blockID(fromActivity name: String) -> UUID? {
        guard name.hasPrefix(blockActivityPrefix) else { return nil }
        return UUID(uuidString: String(name.dropFirst(blockActivityPrefix.count)))
    }

    public static let maxBlocks = 10

    // App Group UserDefaults keys
    public static let sharedStateKey = "milo.sharedState"
    public static let widgetSnapshotKey = "milo.widgetSnapshot"
    public static func selectionKey(_ context: String) -> String { "milo.selection.\(context)" }
    public static let distractingSelection = "distracting"
    public static let allowedSelection = "allowed"
    public static let sessionSelection = "session"
    public static func blockSelection(_ id: UUID) -> String { "block.\(id.uuidString)" }
}

/// Tiny cross-process state the extensions read and write (no SwiftData in extensions).
public struct SharedState: Codable, Equatable, Sendable {
    public struct Session: Codable, Equatable, Sendable {
        public var id: UUID
        public var modeName: String
        public var modeEmoji: String
        public var linkedTaskTitle: String?
        public var clock: SessionClock
        public var hardMode: Bool
        public var blocksApps: Bool
        /// "Touch Grass": shield every app except Always allowed.
        public var blocksEverything: Bool

        public init(id: UUID = UUID(), modeName: String, modeEmoji: String, linkedTaskTitle: String?, clock: SessionClock, hardMode: Bool, blocksApps: Bool, blocksEverything: Bool = false) {
            self.id = id
            self.modeName = modeName
            self.modeEmoji = modeEmoji
            self.linkedTaskTitle = linkedTaskTitle
            self.clock = clock
            self.hardMode = hardMode
            self.blocksApps = blocksApps
            self.blocksEverything = blocksEverything
        }

        public var endsAt: Date { clock.plannedEnd }
    }

    public struct Block: Codable, Equatable, Sendable, Identifiable {
        public var id: UUID
        public var name: String
        public var emoji: String
        public var window: BlockWindow
        public var hardMode: Bool
        public var enabled: Bool

        public init(id: UUID, name: String, emoji: String, window: BlockWindow, hardMode: Bool, enabled: Bool) {
            self.id = id
            self.name = name
            self.emoji = emoji
            self.window = window
            self.hardMode = hardMode
            self.enabled = enabled
        }
    }

    public var session: Session?
    public var blocks: [Block]
    public var nextTaskTitle: String?
    /// Every emergency unlock (Hard Mode escape hatch). One allowed per week.
    public var emergencyUnlocks: [Date]
    /// Every "I need a minute" unlock from the shield.
    public var minuteUnlocks: [Date]
    /// Shields are lifted until this moment (set by ShieldAction).
    public var unlockedUntil: Date?
    /// Task IDs checked off from a widget; the app applies them to SwiftData on foreground.
    public var pendingCompletions: [UUID]
    /// Set by intents that ask the app to open the focus setup / start a session.
    public var pendingFocusRequest: Date?
    public var screenTimeAuthorized: Bool
    public var updatedAt: Date

    public init(session: Session? = nil, blocks: [Block] = [], nextTaskTitle: String? = nil, emergencyUnlocks: [Date] = [],
                minuteUnlocks: [Date] = [], unlockedUntil: Date? = nil, pendingCompletions: [UUID] = [],
                pendingFocusRequest: Date? = nil, screenTimeAuthorized: Bool = false, updatedAt: Date = Date()) {
        self.session = session
        self.blocks = blocks
        self.nextTaskTitle = nextTaskTitle
        self.emergencyUnlocks = emergencyUnlocks
        self.minuteUnlocks = minuteUnlocks
        self.unlockedUntil = unlockedUntil
        self.pendingCompletions = pendingCompletions
        self.pendingFocusRequest = pendingFocusRequest
        self.screenTimeAuthorized = screenTimeAuthorized
        self.updatedAt = updatedAt
    }

    public static let emergencyUnlocksPerWeek = 1

    public func emergencyUnlocksUsed(inWeekOf now: Date, calendar: MiloCalendar) -> Int {
        let start = calendar.weekStart(containing: now)
        return emergencyUnlocks.filter { calendar.weekStart(containing: $0) == start }.count
    }

    public func canUseEmergencyUnlock(now: Date, calendar: MiloCalendar) -> Bool {
        emergencyUnlocksUsed(inWeekOf: now, calendar: calendar) < Self.emergencyUnlocksPerWeek
    }

    public func minuteUnlocksToday(now: Date, calendar: Calendar) -> Int {
        let today = DayKey(now, calendar: calendar)
        return minuteUnlocks.filter { DayKey($0, calendar: calendar) == today }.count
    }

    /// The session if it is still running at `now`.
    public func activeSession(at now: Date) -> Session? {
        guard let s = session, !s.clock.isFinished(at: now) else { return nil }
        return s
    }

    /// Enabled blocks currently inside their window.
    public func activeBlocks(at now: Date, calendar: Calendar) -> [(Block, Date)] {
        blocks.compactMap { b in
            guard b.enabled, case .active(let until) = b.window.status(at: now, calendar: calendar) else { return nil }
            return (b, until)
        }
    }

    public var isTemporarilyUnlocked: Bool {
        guard let u = unlockedUntil else { return false }
        return u > Date()
    }

    /// Whether anything that blocks apps is in Hard Mode right now.
    public func isHardModeActive(at now: Date, calendar: Calendar) -> Bool {
        if let s = activeSession(at: now), s.hardMode, s.blocksApps { return true }
        return activeBlocks(at: now, calendar: calendar).contains { $0.0.hardMode }
    }

    /// Trims logs so the JSON stays tiny (extensions have tight memory limits).
    public mutating func compact(now: Date) {
        let cutoff = now.addingTimeInterval(-60 * 60 * 24 * 35)
        emergencyUnlocks = emergencyUnlocks.filter { $0 > cutoff }
        minuteUnlocks = minuteUnlocks.filter { $0 > cutoff }.suffix(200).map { $0 }
        if pendingCompletions.count > 100 { pendingCompletions = Array(pendingCompletions.suffix(100)) }
        if let s = session, s.clock.isFinished(at: now.addingTimeInterval(-60 * 60 * 6)) { session = nil }
    }
}

/// Read-only snapshot for widgets and intents, written by the app.
public struct WidgetSnapshot: Codable, Equatable, Sendable {
    public struct Task: Codable, Equatable, Sendable, Identifiable {
        public var id: UUID
        public var title: String
        public var emoji: String
        public var colorKey: ColorKey
        public var durationMinutes: Int?
        public var timeOfDay: TimeOfDay
        public var isDone: Bool

        public init(id: UUID, title: String, emoji: String, colorKey: ColorKey, durationMinutes: Int?, timeOfDay: TimeOfDay, isDone: Bool) {
            self.id = id
            self.title = title
            self.emoji = emoji
            self.colorKey = colorKey
            self.durationMinutes = durationMinutes
            self.timeOfDay = timeOfDay
            self.isDone = isDone
        }
    }

    public struct BlockPreview: Codable, Equatable, Sendable {
        public var name: String
        public var emoji: String
        public var startsAt: Date
        public var endsAt: Date

        public init(name: String, emoji: String, startsAt: Date, endsAt: Date) {
            self.name = name
            self.emoji = emoji
            self.startsAt = startsAt
            self.endsAt = endsAt
        }
    }

    public var day: DayKey
    public var tasks: [Task]
    public var streak: Int
    public var focusMinutesToday: Int
    public var nextBlock: BlockPreview?
    public var userName: String?
    public var generatedAt: Date

    public init(day: DayKey, tasks: [Task] = [], streak: Int = 0, focusMinutesToday: Int = 0, nextBlock: BlockPreview? = nil, userName: String? = nil, generatedAt: Date = Date()) {
        self.day = day
        self.tasks = tasks
        self.streak = streak
        self.focusMinutesToday = focusMinutesToday
        self.nextBlock = nextBlock
        self.userName = userName
        self.generatedAt = generatedAt
    }

    /// First unfinished task in day-part order.
    public var nextTask: Task? {
        tasks.filter { !$0.isDone }.sorted { $0.timeOfDay.sortOrder < $1.timeOfDay.sortOrder }.first
    }

    public var doneCount: Int { tasks.filter(\.isDone).count }

    /// Optimistically marks a task done (widget check-off before the app syncs).
    public mutating func markDone(_ id: UUID) {
        if let i = tasks.firstIndex(where: { $0.id == id }) { tasks[i].isDone = true }
    }
}

/// JSON persistence for SharedState / WidgetSnapshot in (App Group) UserDefaults.
public struct SharedStore: @unchecked Sendable {
    public let defaults: UserDefaults

    public init(defaults: UserDefaults) { self.defaults = defaults }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .secondsSince1970
        return e
    }()

    private static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return d
    }

    public func loadState() -> SharedState {
        guard let data = defaults.data(forKey: ScreenTimeNames.sharedStateKey),
              let state = try? Self.decoder().decode(SharedState.self, from: data) else { return SharedState() }
        return state
    }

    public func saveState(_ state: SharedState) {
        var s = state
        s.updatedAt = Date()
        if let data = try? Self.encoder.encode(s) { defaults.set(data, forKey: ScreenTimeNames.sharedStateKey) }
    }

    @discardableResult
    public func updateState(_ body: (inout SharedState) -> Void) -> SharedState {
        var s = loadState()
        body(&s)
        s.compact(now: Date())
        saveState(s)
        return s
    }

    public func loadSnapshot() -> WidgetSnapshot? {
        guard let data = defaults.data(forKey: ScreenTimeNames.widgetSnapshotKey) else { return nil }
        return try? Self.decoder().decode(WidgetSnapshot.self, from: data)
    }

    public func saveSnapshot(_ snapshot: WidgetSnapshot) {
        if let data = try? Self.encoder.encode(snapshot) { defaults.set(data, forKey: ScreenTimeNames.widgetSnapshotKey) }
    }
}

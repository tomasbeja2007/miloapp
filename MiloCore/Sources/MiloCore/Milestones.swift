import Foundation

/// Milo's gem collection. Raw values are stable storage keys.
public enum MilestoneID: String, CaseIterable, Codable, Sendable, Identifiable {
    case firstStep, steady, deepDiver, weekWon, earlyBird, nightOwl, tenHours, fiftyHours, goalGetter, ironWill, cleanSweep, comeback

    public var id: String { rawValue }

    /// Target value for progress display ("3/7 days").
    public var target: Int {
        switch self {
        case .firstStep: return 1
        case .steady: return 7
        case .deepDiver: return 90
        case .weekWon: return 1
        case .earlyBird: return 1
        case .nightOwl: return 1
        case .tenHours: return 10
        case .fiftyHours: return 50
        case .goalGetter: return 1
        case .ironWill: return 5
        case .cleanSweep: return 1
        case .comeback: return 1
        }
    }

    public enum Unit: String, Sendable { case sessions, days, minutes, hours, times }

    public var unit: Unit {
        switch self {
        case .steady: return .days
        case .deepDiver: return .minutes
        case .tenHours, .fiftyHours: return .hours
        case .ironWill: return .sessions
        default: return .times
        }
    }
}

/// Facts the evaluator needs. The app computes these from SwiftData.
public struct MilestoneStats: Sendable, Equatable {
    public var completedSessions: Int
    /// Tasks ever checked off (First Step unlocks on a task or a session, whichever comes first).
    public var completedTasks: Int
    public var currentStreak: Int
    public var longestStreak: Int
    public var longestSessionMinutes: Int
    public var totalFocusMinutes: Int
    public var hardModeSessions: Int
    public var hadSessionBefore9: Bool
    public var hadSessionAfter22: Bool
    public var hadWeekWithAllPrioritiesDone: Bool
    public var hadMonthlyGoalDone: Bool
    public var hadCleanSweepDay: Bool
    public var hadComeback: Bool

    public init(completedSessions: Int = 0, currentStreak: Int = 0, longestStreak: Int = 0, longestSessionMinutes: Int = 0,
                totalFocusMinutes: Int = 0, hardModeSessions: Int = 0, hadSessionBefore9: Bool = false, hadSessionAfter22: Bool = false,
                hadWeekWithAllPrioritiesDone: Bool = false, hadMonthlyGoalDone: Bool = false, hadCleanSweepDay: Bool = false,
                hadComeback: Bool = false, completedTasks: Int = 0) {
        self.completedSessions = completedSessions
        self.completedTasks = completedTasks
        self.currentStreak = currentStreak
        self.longestStreak = longestStreak
        self.longestSessionMinutes = longestSessionMinutes
        self.totalFocusMinutes = totalFocusMinutes
        self.hardModeSessions = hardModeSessions
        self.hadSessionBefore9 = hadSessionBefore9
        self.hadSessionAfter22 = hadSessionAfter22
        self.hadWeekWithAllPrioritiesDone = hadWeekWithAllPrioritiesDone
        self.hadMonthlyGoalDone = hadMonthlyGoalDone
        self.hadCleanSweepDay = hadCleanSweepDay
        self.hadComeback = hadComeback
    }
}

public struct MilestoneProgress: Sendable, Equatable, Identifiable {
    public var id: MilestoneID
    public var current: Int
    public var target: Int
    public var isUnlocked: Bool { current >= target }
    public var fraction: Double { target == 0 ? 1 : min(1, Double(current) / Double(target)) }
}

public enum MilestoneEvaluator {
    public static func progress(for id: MilestoneID, stats s: MilestoneStats) -> MilestoneProgress {
        let current: Int
        switch id {
        case .firstStep: current = min(1, s.completedSessions + s.completedTasks)
        case .steady: current = max(s.currentStreak, s.longestStreak)
        case .deepDiver: current = s.longestSessionMinutes
        case .weekWon: current = s.hadWeekWithAllPrioritiesDone ? 1 : 0
        case .earlyBird: current = s.hadSessionBefore9 ? 1 : 0
        case .nightOwl: current = s.hadSessionAfter22 ? 1 : 0
        case .tenHours, .fiftyHours: current = s.totalFocusMinutes / 60
        case .goalGetter: current = s.hadMonthlyGoalDone ? 1 : 0
        case .ironWill: current = s.hardModeSessions
        case .cleanSweep: current = s.hadCleanSweepDay ? 1 : 0
        case .comeback: current = s.hadComeback ? 1 : 0
        }
        return MilestoneProgress(id: id, current: min(current, id.target), target: id.target)
    }

    public static func evaluate(_ stats: MilestoneStats) -> [MilestoneProgress] {
        MilestoneID.allCases.map { progress(for: $0, stats: stats) }
    }

    /// Milestones that are unlocked by `stats` but not yet recorded.
    public static func newlyUnlocked(_ stats: MilestoneStats, alreadyUnlocked: Set<MilestoneID>) -> [MilestoneID] {
        evaluate(stats).filter { $0.isUnlocked && !alreadyUnlocked.contains($0.id) }.map(\.id)
    }

    /// Session start hour rules.
    public static func isEarly(_ start: Date, calendar: Calendar) -> Bool { calendar.component(.hour, from: start) < 9 }
    public static func isLate(_ start: Date, calendar: Calendar) -> Bool { calendar.component(.hour, from: start) >= 22 }
}

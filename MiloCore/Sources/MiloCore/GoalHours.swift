import Foundation

/// One focus session as seen by the goal-hours rollup.
public struct AttributedFocus: Sendable, Hashable {
    public var seconds: Double
    public var day: DayKey
    /// The weekly priority the session was for (directly, or through a linked task).
    public var priorityID: UUID?
    /// The monthly goal recorded when the session started (directly, or through its priority).
    public var goalID: UUID?

    public init(seconds: Double, day: DayKey, priorityID: UUID? = nil, goalID: UUID? = nil) {
        self.seconds = seconds
        self.day = day
        self.priorityID = priorityID
        self.goalID = goalID
    }
}

/// "Spend your hours on what matters": where focus time went, per priority and per goal.
/// Hours roll up task → weekly priority → monthly goal.
public enum GoalHours {
    /// Focus minutes per weekly priority.
    public static func minutesByPriority(_ sessions: [AttributedFocus]) -> [UUID: Int] {
        var seconds: [UUID: Double] = [:]
        for s in sessions {
            guard let p = s.priorityID else { continue }
            seconds[p, default: 0] += max(0, s.seconds)
        }
        return seconds.mapValues(minutes)
    }

    /// Focus minutes per monthly goal.
    /// A session counts toward the goal its priority feeds *now* (so linking a priority to a goal later
    /// still moves its hours), falling back to the goal recorded when the session started.
    public static func minutesByGoal(_ sessions: [AttributedFocus], priorityGoal: [UUID: UUID]) -> [UUID: Int] {
        var seconds: [UUID: Double] = [:]
        for s in sessions {
            guard let g = goal(of: s, priorityGoal: priorityGoal) else { continue }
            seconds[g, default: 0] += max(0, s.seconds)
        }
        return seconds.mapValues(minutes)
    }

    /// The goal a session counts toward, if any.
    public static func goal(of session: AttributedFocus, priorityGoal: [UUID: UUID]) -> UUID? {
        if let p = session.priorityID, let g = priorityGoal[p] { return g }
        return session.goalID
    }

    /// Minutes of focus in `sessions` that count toward none of `goals`.
    public static func otherMinutes(_ sessions: [AttributedFocus], goals: Set<UUID>, priorityGoal: [UUID: UUID]) -> Int {
        let secs = sessions.filter { s in
            guard let g = goal(of: s, priorityGoal: priorityGoal) else { return true }
            return !goals.contains(g)
        }.map { max(0, $0.seconds) }.reduce(0, +)
        return minutes(secs)
    }

    /// Sessions whose day falls in `days` (e.g. a week or a month).
    public static func filter(_ sessions: [AttributedFocus], from start: DayKey, through end: DayKey) -> [AttributedFocus] {
        sessions.filter { $0.day >= start && $0.day <= end }
    }

    /// Progress toward an hours target, or nil when there is no target.
    public static func fraction(minutes: Int, targetMinutes: Int?) -> Double? {
        guard let target = targetMinutes, target > 0 else { return nil }
        return min(1, Double(max(0, minutes)) / Double(target))
    }

    /// Hour targets offered for a monthly goal.
    public static let targetChoicesHours = [2, 5, 10, 15, 20, 30, 40]

    private static func minutes(_ seconds: Double) -> Int { Int((seconds / 60).rounded()) }
}

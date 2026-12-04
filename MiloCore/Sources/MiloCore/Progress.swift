import Foundation

// MARK: - Carry-over

/// A task as seen by the carry-over rule.
public struct CarryOverCandidate: Sendable, Hashable {
    public var id: UUID
    public var day: DayKey
    public var isDone: Bool
    public var isRecurringInstance: Bool
    public var wasDismissed: Bool

    public init(id: UUID, day: DayKey, isDone: Bool, isRecurringInstance: Bool = false, wasDismissed: Bool = false) {
        self.id = id
        self.day = day
        self.isDone = isDone
        self.isRecurringInstance = isRecurringInstance
        self.wasDismissed = wasDismissed
    }
}

public enum CarryOver {
    /// Unfinished one-off tasks from yesterday that the user hasn't already let go.
    /// Recurring instances are excluded: they come back on their own. Tasks never move silently;
    /// the app asks first ("Bring them" / "Let them go").
    public static func candidates(_ tasks: [CarryOverCandidate], today: DayKey, calendar: Calendar) -> [UUID] {
        let yesterday = today.adding(days: -1, calendar: calendar)
        return tasks
            .filter { $0.day == yesterday && !$0.isDone && !$0.isRecurringInstance && !$0.wasDismissed }
            .map(\.id)
    }

    /// Whether the prompt should show today (only once per day, and only if there is something to bring).
    public static func shouldPrompt(candidateCount: Int, lastPromptDay: DayKey?, today: DayKey) -> Bool {
        candidateCount > 0 && lastPromptDay != today
    }
}

// MARK: - Streaks

public enum Streaks {
    /// Consecutive active days ending today, or ending yesterday if today isn't active yet
    /// (the streak is still alive until today ends).
    public static func current(activeDays: Set<DayKey>, today: DayKey, calendar: Calendar) -> Int {
        var cursor = activeDays.contains(today) ? today : today.adding(days: -1, calendar: calendar)
        var count = 0
        while activeDays.contains(cursor) {
            count += 1
            cursor = cursor.adding(days: -1, calendar: calendar)
        }
        return count
    }

    public static func longest(activeDays: Set<DayKey>, calendar: Calendar) -> Int {
        let sorted = activeDays.sorted()
        var best = 0, run = 0
        var previous: DayKey?
        for day in sorted {
            if let p = previous, p.adding(days: 1, calendar: calendar) == day { run += 1 } else { run = 1 }
            best = max(best, run)
            previous = day
        }
        return best
    }

    /// True if there was a gap of at least `minGap` inactive days followed by activity on `today` (or the latest day).
    public static func isComeback(activeDays: Set<DayKey>, today: DayKey, minGap: Int = 3, calendar: Calendar) -> Bool {
        guard activeDays.contains(today) else { return false }
        let earlier = activeDays.filter { $0 < today }
        guard let previous = earlier.max() else { return false }
        return previous.days(to: today, calendar: calendar) - 1 >= minGap
    }

    /// True if, anywhere in the history, activity resumed after at least `minGap` inactive days.
    /// (Gems are evaluated at arbitrary moments, so "today is a comeback" alone was easy to miss.)
    public static func hadComeback(activeDays: Set<DayKey>, minGap: Int = 3, calendar: Calendar) -> Bool {
        let sorted = activeDays.sorted()
        guard sorted.count >= 2 else { return false }
        for i in 1..<sorted.count where sorted[i - 1].days(to: sorted[i], calendar: calendar) - 1 >= minGap {
            return true
        }
        return false
    }

    /// Whether the streak was broken: the user had a streak that ended before yesterday.
    public static func wasBroken(activeDays: Set<DayKey>, today: DayKey, calendar: Calendar) -> Bool {
        guard current(activeDays: activeDays, today: today, calendar: calendar) == 0 else { return false }
        return !activeDays.filter { $0 < today }.isEmpty
    }

    /// Growth stage of Milo's sprout (0 seed … 4 blossom).
    public static func sproutStage(streak: Int) -> Int {
        switch streak {
        case ..<1: return 0
        case 1...2: return 1
        case 3...6: return 2
        case 7...29: return 3
        default: return 4
        }
    }
}

// MARK: - Rollups

public struct PriorityProgress: Sendable, Equatable {
    public var linkedTotal: Int
    public var linkedDone: Int
    public var manualDone: Bool

    public init(linkedTotal: Int, linkedDone: Int, manualDone: Bool) {
        self.linkedTotal = linkedTotal
        self.linkedDone = linkedDone
        self.manualDone = manualDone
    }

    public var fraction: Double {
        if manualDone { return 1 }
        guard linkedTotal > 0 else { return 0 }
        return min(1, Double(linkedDone) / Double(linkedTotal))
    }

    public var isComplete: Bool { manualDone || (linkedTotal > 0 && linkedDone >= linkedTotal) }
}

public enum Rollups {
    public static let maxWeeklyPriorities = 5
    public static let softMonthlyGoalLimit = 5

    public static func priority(linkedDone: [Bool], manualDone: Bool) -> PriorityProgress {
        PriorityProgress(linkedTotal: linkedDone.count, linkedDone: linkedDone.filter { $0 }.count, manualDone: manualDone)
    }

    /// A monthly goal's progress is the mean of the weekly priorities that feed it (or 1 if marked done).
    public static func goal(priorities: [PriorityProgress], manualDone: Bool) -> Double {
        if manualDone { return 1 }
        guard !priorities.isEmpty else { return 0 }
        return priorities.map(\.fraction).reduce(0, +) / Double(priorities.count)
    }

    public static func allComplete(_ priorities: [PriorityProgress]) -> Bool {
        !priorities.isEmpty && priorities.allSatisfy(\.isComplete)
    }

    /// Whether another weekly priority can be added.
    public static func canAddPriority(currentCount: Int) -> Bool { currentCount < maxWeeklyPriorities }
}

// MARK: - Focus chart

public enum FocusChartScale {
    /// Never scale below an hour, so one short session doesn't fill the chart.
    public static let minimumMinutes = 60

    /// Top of the y-axis: the week's busiest day, or an hour, whichever is larger.
    public static func maximum(for minutesPerDay: [Int]) -> Int {
        max(minimumMinutes, minutesPerDay.max() ?? 0)
    }
}

// MARK: - Screen-time reveal (onboarding)

/// Honest maths for the onboarding reveal. No invented statistics: only the user's own estimate.
public enum RevealMath {
    public static let wakingHoursPerDay = 16.0

    /// Days per year spent on the phone for a daily estimate, rounded to the nearest day.
    public static func daysPerYear(hoursPerDay: Double) -> Int {
        Int((max(0, hoursPerDay) * 365 / 24).rounded())
    }

    /// Fraction of waking hours (16 h/day) spent on the phone.
    public static func shareOfWakingHours(hoursPerDay: Double) -> Double {
        min(1, max(0, hoursPerDay) / wakingHoursPerDay)
    }

    /// Days won back per year if `hoursBack` per day go to focus instead (estimate).
    public static func daysReclaimed(hoursBackPerDay: Double = 1) -> Int {
        daysPerYear(hoursPerDay: hoursBackPerDay)
    }

    /// Hours won back per year (estimate).
    public static func hoursReclaimed(hoursBackPerDay: Double = 1) -> Int {
        Int((max(0, hoursBackPerDay) * 365).rounded())
    }

    /// Numbers for the slot-machine roll: a run that ends on `value`.
    public static func rollSequence(endingAt value: Int, count: Int = 14) -> [Int] {
        guard count > 1 else { return [value] }
        let start = max(0, value - count + 1)
        return Array(start...max(start, value))
    }
}

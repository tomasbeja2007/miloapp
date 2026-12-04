import Foundation

// The goal → priority → task → focus loop: pure rules, tested on Linux.

// MARK: - Durations offered for linked tasks

public enum LinkedTaskDefaults {
    /// Duration chips on "What can you do today?".
    public static let durations = [25, 50, 90]
    public static let defaultDuration = 50
    /// "Make it smaller" / "Just 10 minutes?".
    public static let smallStepMinutes = 10
}

// MARK: - "When will you do it?"

public enum TimeSlots {
    /// Where each section starts when the day is still ahead of it.
    public static func sectionStartHour(_ part: TimeOfDay) -> Int {
        switch part {
        case .morning: return 9
        case .afternoon: return 14
        case .evening: return 19
        case .anytime: return 9
        }
    }

    /// A sensible default time: the start of the section, or the next half hour if that has already passed today.
    /// (Deliberately simple: the time picker is right there to adjust it.)
    public static func defaultTime(for part: TimeOfDay, on day: DayKey, now: Date, calendar: Calendar) -> Date {
        let dayStart = day.date(in: calendar)
        let sectionStart = calendar.date(bySettingHour: sectionStartHour(part), minute: 0, second: 0, of: dayStart) ?? dayStart
        guard calendar.isDate(now, inSameDayAs: dayStart), now > sectionStart else { return sectionStart }
        let next = nextHalfHour(after: now, calendar: calendar)
        if calendar.isDate(next, inSameDayAs: dayStart) { return next }
        // Rounding crossed midnight: keep it on the same day.
        return calendar.date(bySettingHour: 23, minute: 30, second: 0, of: dayStart) ?? now
    }

    /// The next :00 or :30 strictly after `date`.
    public static func nextHalfHour(after date: Date, calendar: Calendar) -> Date {
        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let minute = comps.minute ?? 0
        var base = comps
        base.second = 0
        if minute < 30 {
            base.minute = 30
            return calendar.date(from: base) ?? date
        }
        base.minute = 0
        let top = calendar.date(from: base) ?? date
        return calendar.date(byAdding: .hour, value: 1, to: top) ?? date
    }

    /// The section a clock time belongs to (a timed task always sits in its matching section).
    public static func section(for time: Date, calendar: Calendar) -> TimeOfDay {
        TimeOfDay.bucket(forHour: calendar.component(.hour, from: time))
    }

    /// Same clock time, moved to another day (moving a task keeps its slot).
    public static func move(_ time: Date, to day: DayKey, calendar: Calendar) -> Date {
        let hm = calendar.dateComponents([.hour, .minute], from: time)
        return calendar.date(bySettingHour: hm.hour ?? 9, minute: hm.minute ?? 0, second: 0, of: day.date(in: calendar)) ?? time
    }
}

// MARK: - Weekly time targets

public enum WeeklyTarget {
    /// Choices on the priority editor and in the weekly review.
    public static let options = [60, 120, 180, 300, 480, 600]

    public static func fraction(minutes: Int, target: Int) -> Double {
        guard target > 0 else { return 0 }
        return min(1, Double(max(0, minutes)) / Double(target))
    }

    /// Under half of the target.
    public static func isUnderHalf(minutes: Int, target: Int) -> Bool {
        target > 0 && Double(minutes) < Double(target) * 0.5
    }

    /// A gentler target: about 60%, rounded to the half hour, at least 30 min and always smaller.
    public static func smaller(than target: Int) -> Int {
        guard target > 30 else { return max(15, target) }
        let rounded = Int((Double(target) * 0.6 / 30).rounded()) * 30
        return min(target - 30, max(30, rounded))
    }
}

// MARK: - Weekly review

/// "What got in the way?" chips. Raw values are stable storage keys.
public enum ReviewBlocker: String, CaseIterable, Codable, Sendable, Identifiable {
    case tooMuchPlanned, unexpected, lowEnergy, avoided
    public var id: String { rawValue }
}

/// What Milo offers in step 3, based on last week.
public enum ReviewSuggestion: Equatable, Sendable {
    /// Keep the plan as it is.
    case none
    /// "Try 3h instead of 5h?"
    case smallerTargets
    /// "Start with a 10-minute first step?" (the priority was avoided, not too big).
    case smallerFirstStep
}

public enum WeeklyReviewRules {
    /// One priority's last week, as the review sees it.
    public struct PriorityWeek: Sendable, Equatable {
        public var minutes: Int
        public var target: Int?
        public var tasksTotal: Int
        public var tasksDone: Int
        public var manualDone: Bool

        public init(minutes: Int, target: Int?, tasksTotal: Int, tasksDone: Int, manualDone: Bool) {
            self.minutes = minutes
            self.target = target
            self.tasksTotal = tasksTotal
            self.tasksDone = tasksDone
            self.manualDone = manualDone
        }

        public var isComplete: Bool { manualDone || (tasksTotal > 0 && tasksDone >= tasksTotal) }

        /// Fell short: had a target, got under half of it, and the work wasn't finished some other way.
        /// (Time only counts through the focus timer, so finished tasks never trigger "what got in the way?".)
        public var fellShort: Bool {
            guard let target else { return false }
            return WeeklyTarget.isUnderHalf(minutes: minutes, target: target) && !isComplete
        }
    }

    /// First week: nothing to look back on.
    public static func hasLookBack(priorities: [PriorityWeek], focusMinutes: Int) -> Bool {
        !priorities.isEmpty || focusMinutes > 0
    }

    public static func shouldAskWhatGotInTheWay(_ priorities: [PriorityWeek]) -> Bool {
        priorities.contains(where: \.fellShort)
    }

    /// Minutes ÷ target across priorities that had a target; nil when none did.
    public static func overallFraction(_ priorities: [PriorityWeek]) -> Double? {
        let targeted = priorities.compactMap { p in p.target.map { (p.minutes, $0) } }.filter { $0.1 > 0 }
        guard !targeted.isEmpty else { return nil }
        let minutes = targeted.map { min($0.0, $0.1) }.reduce(0, +)
        let target = targeted.map(\.1).reduce(0, +)
        return Double(minutes) / Double(target)
    }

    public static func suggestion(priorities: [PriorityWeek], blockers: Set<ReviewBlocker>) -> ReviewSuggestion {
        guard let overall = overallFraction(priorities), overall < 0.5 else { return .none }
        if blockers == [.avoided] { return .smallerFirstStep }
        if blockers == [.unexpected] { return .none }
        return .smallerTargets
    }
}

// MARK: - Milo's line on Today

public enum MiloLine {
    public struct Task: Sendable, Equatable {
        public var id: UUID
        public var title: String
        public var isDone: Bool
        public var isLinked: Bool
        public var scheduledTime: Date?

        public init(id: UUID, title: String, isDone: Bool, isLinked: Bool, scheduledTime: Date?) {
            self.id = id
            self.title = title
            self.isDone = isDone
            self.isLinked = isLinked
            self.scheduledTime = scheduledTime
        }
    }

    public enum Message: Equatable, Sendable {
        /// "[Task] is up next. Start now?"
        case upNext(id: UUID, title: String)
        /// "[Task] is still open. Just 10 minutes?"
        case stillOpen(id: UUID, title: String)
        /// "All done. Nice."
        case allDone
        /// "What's one thing for today?"
        case nothingPlanned
    }

    public static let upNextWindow: TimeInterval = 30 * 60

    /// First matching rule wins; nil means "nothing useful to say" (the usual cards show instead).
    public static func pick(tasks: [Task], now: Date) -> Message? {
        if tasks.isEmpty { return .nothingPlanned }
        let open = tasks.filter { !$0.isDone && $0.isLinked }
        let timed = open.compactMap { t in t.scheduledTime.map { (t, $0) } }.sorted { $0.1 < $1.1 }
        if let next = timed.first(where: { $0.1 >= now && $0.1.timeIntervalSince(now) <= upNextWindow }) {
            return .upNext(id: next.0.id, title: next.0.title)
        }
        if let late = timed.last(where: { $0.1 < now }) {
            return .stillOpen(id: late.0.id, title: late.0.title)
        }
        if tasks.allSatisfy(\.isDone) { return .allDone }
        return nil
    }
}

// MARK: - Saving a missed day

public enum StreakHolds {
    /// Days that count for the streak because they were rescued.
    /// A rescued day holds the streak on the rescue day itself (the day after it) and counts for good
    /// once the rescued task is done. If the rescue day passes with the task still open, the hold lapses.
    public static func heldDays(holds: [DayKey: Bool], today: DayKey, calendar: Calendar) -> Set<DayKey> {
        Set(holds.compactMap { day, rescuedTaskDone in
            (rescuedTaskDone || day.adding(days: 1, calendar: calendar) == today) ? day : nil
        })
    }
}

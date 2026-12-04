import Foundation
import SwiftData
import Observation
import MiloCore

/// Derived numbers for the Milo tab, widgets and milestones.
enum StatsService {
    struct Quick {
        var streak: Int
        var focusMinutesToday: Int
    }

    struct Week {
        var streak: Int
        var longestStreak: Int
        var focusMinutesThisWeek: Int
        var tasksDoneThisWeek: Int
        /// Focus minutes per day, ordered from the first weekday.
        var minutesPerDay: [DayMinutes]
        var activeDays: Set<DayKey>
    }

    static let minimumSessionMinutesForStreak = 5

    static func sessions(context: ModelContext) -> [FocusSession] {
        (try? context.fetch(FetchDescriptor<FocusSession>(sortBy: [SortDescriptor(\.startedAt)]))) ?? []
    }

    /// Days with a ≥5-minute session or at least one task done, plus days saved from the missed-day sheet.
    static func activeDays(context: ModelContext, calendar: MiloCalendar, now: Date = Date()) -> Set<DayKey> {
        var days = heldDays(context: context, calendar: calendar, today: calendar.day(now))
        for s in sessions(context: context) where s.focusedSeconds >= Double(minimumSessionMinutesForStreak * 60) {
            days.insert(calendar.day(s.startedAt))
        }
        let done = (try? context.fetch(FetchDescriptor<TaskItem>(predicate: #Predicate { $0.isDone == true }))) ?? []
        for t in done {
            if let at = t.completedAt { days.insert(calendar.day(at)) } else if let d = DayKey(storageString: t.dayRaw) { days.insert(d) }
        }
        return days
    }

    static func quick(context: ModelContext, calendar: MiloCalendar, now: Date = Date()) -> Quick {
        let today = calendar.day(now)
        let streak = Streaks.current(activeDays: activeDays(context: context, calendar: calendar), today: today, calendar: calendar.calendar)
        let minutes = sessions(context: context).filter { calendar.day($0.startedAt) == today }.map(\.focusedSeconds).reduce(0, +) / 60
        return Quick(streak: streak, focusMinutesToday: Int(minutes.rounded()))
    }

    static func week(context: ModelContext, calendar: MiloCalendar, now: Date = Date()) -> Week {
        let today = calendar.day(now)
        let days = calendar.weekDays(containing: today)
        let all = sessions(context: context)
        var perDay: [(DayKey, Int)] = []
        for d in days {
            let secs = all.filter { calendar.day($0.startedAt) == d }.map(\.focusedSeconds).reduce(0, +)
            perDay.append((d, Int((secs / 60).rounded())))
        }
        let active = activeDays(context: context, calendar: calendar)
        let tasks = TaskRepository.tasks(from: days.first ?? today, through: days.last ?? today, in: context)
        return Week(streak: Streaks.current(activeDays: active, today: today, calendar: calendar.calendar),
                    longestStreak: Streaks.longest(activeDays: active, calendar: calendar.calendar),
                    focusMinutesThisWeek: perDay.map(\.1).reduce(0, +),
                    tasksDoneThisWeek: tasks.filter(\.isDone).count,
                    minutesPerDay: perDay.map { DayMinutes(day: $0.0, minutes: $0.1) },
                    activeDays: active)
    }

    static func milestoneStats(context: ModelContext, calendar: MiloCalendar, now: Date = Date()) -> MilestoneStats {
        let all = sessions(context: context)
        let completed = all.filter(\.completed)
        let active = activeDays(context: context, calendar: calendar)
        let today = calendar.day(now)

        // Week Won: any past/current week where every priority is complete.
        let priorities = (try? context.fetch(FetchDescriptor<WeeklyPriority>())) ?? []
        let byWeek = Dictionary(grouping: priorities, by: \.weekStartRaw)
        let weekWon = byWeek.values.contains { Rollups.allComplete($0.map(\.progress)) }

        let goals = (try? context.fetch(FetchDescriptor<MonthlyGoal>())) ?? []
        let goalDone = goals.contains(where: \.isComplete)

        // Clean Sweep: a day with ≥3 tasks, all done.
        let allTasks = (try? context.fetch(FetchDescriptor<TaskItem>())) ?? []
        let byDay = Dictionary(grouping: allTasks, by: \.dayRaw)
        let sweep = byDay.values.contains { $0.count >= 3 && $0.allSatisfy(\.isDone) }

        return MilestoneStats(
            completedSessions: completed.count,
            currentStreak: Streaks.current(activeDays: active, today: today, calendar: calendar.calendar),
            longestStreak: Streaks.longest(activeDays: active, calendar: calendar.calendar),
            longestSessionMinutes: Int((completed.map(\.focusedSeconds).max() ?? 0) / 60),
            totalFocusMinutes: Int(all.map(\.focusedSeconds).reduce(0, +) / 60),
            hardModeSessions: completed.filter(\.hardMode).count,
            hadSessionBefore9: completed.contains { MilestoneEvaluator.isEarly($0.startedAt, calendar: calendar.calendar) },
            hadSessionAfter22: completed.contains { MilestoneEvaluator.isLate($0.startedAt, calendar: calendar.calendar) },
            hadWeekWithAllPrioritiesDone: weekWon,
            hadMonthlyGoalDone: goalDone,
            hadCleanSweepDay: sweep,
            hadComeback: Streaks.hadComeback(activeDays: active, calendar: calendar.calendar) || AppSettings.shared.rescuedADay,
            completedTasks: allTasks.filter(\.isDone).count)
    }
}

extension StatsService {
    /// Rescued days that currently count (see StreakHolds).
    static func heldDays(context: ModelContext, calendar: MiloCalendar, today: DayKey) -> Set<DayKey> {
        let holds = AppSettings.shared.streakHolds
        guard !holds.isEmpty else { return [] }
        var resolved: [DayKey: Bool] = [:]
        for (dayRaw, taskRaw) in holds {
            guard let day = DayKey(storageString: dayRaw) else { continue }
            var done = false
            if let id = UUID(uuidString: taskRaw) {
                let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.id == id })
                done = (try? context.fetch(descriptor).first?.isDone) ?? false
            }
            resolved[day] = done
        }
        return StreakHolds.heldDays(holds: resolved, today: today, calendar: calendar.calendar)
    }

    // MARK: Time spent on priorities and goals

    /// Whether a session counts toward a priority: snapshotted link first, then (older sessions) its task.
    static func session(_ s: FocusSession, counts priority: WeeklyPriority, taskIDs: Set<UUID>) -> Bool {
        if let pid = s.linkedPriorityID { return pid == priority.id }
        guard let tid = s.linkedTaskID else { return false }
        return taskIDs.contains(tid)
    }

    private static func sessions(context: ModelContext, from start: DayKey, through end: DayKey, calendar: MiloCalendar) -> [FocusSession] {
        sessions(context: context).filter {
            let d = calendar.day($0.startedAt)
            return d >= start && d <= end && $0.focusedSeconds > 0
        }
    }

    /// Focus minutes logged on a priority during its own week.
    static func focusMinutes(for priority: WeeklyPriority, context: ModelContext, calendar: MiloCalendar) -> Int {
        guard let start = DayKey(storageString: priority.weekStartRaw) else { return 0 }
        let end = start.adding(days: 6, calendar: calendar.calendar)
        return focusMinutes(for: [priority], sessions: sessions(context: context, from: start, through: end, calendar: calendar))
    }

    /// Focus minutes per priority for a set of priorities (one fetch).
    static func focusMinutes(byPriority priorities: [WeeklyPriority], context: ModelContext, calendar: MiloCalendar) -> [UUID: Int] {
        focusMinutes(byPriority: priorities, sessions: sessions(context: context), calendar: calendar)
    }

    /// Same, from sessions a view already has (an @Query keeps it live).
    static func focusMinutes(byPriority priorities: [WeeklyPriority], sessions all: [FocusSession], calendar: MiloCalendar) -> [UUID: Int] {
        let starts = priorities.compactMap { DayKey(storageString: $0.weekStartRaw) }
        guard let first = starts.min(), let last = starts.max() else { return [:] }
        let end = last.adding(days: 6, calendar: calendar.calendar)
        let pool = all.filter {
            let d = calendar.day($0.startedAt)
            return d >= first && d <= end && $0.focusedSeconds > 0
        }
        var result: [UUID: Int] = [:]
        for p in priorities {
            guard let start = DayKey(storageString: p.weekStartRaw) else { continue }
            let end = start.adding(days: 6, calendar: calendar.calendar)
            let inWeek = pool.filter { let d = calendar.day($0.startedAt); return d >= start && d <= end }
            result[p.id] = focusMinutes(for: [p], sessions: inWeek)
        }
        return result
    }

    /// Focus minutes this goal's month across its priorities (and sessions snapshotted to the goal).
    static func focusMinutes(for goal: MonthlyGoal, context: ModelContext, calendar: MiloCalendar) -> Int {
        guard let month = DayKey(storageString: goal.monthRaw) else { return 0 }
        let end = DayKey(year: month.year, month: month.month, day: calendar.daysInMonth(containing: month))
        let pool = sessions(context: context, from: month, through: end, calendar: calendar)
        let direct = pool.filter { $0.linkedGoalID == goal.id }
        let viaPriorities = pool.filter { $0.linkedGoalID == nil }
        let seconds = direct.map(\.focusedSeconds).reduce(0, +)
            + Double(focusMinutes(for: goal.priorities, sessions: viaPriorities) * 60)
        return Int((seconds / 60).rounded())
    }

    private static func focusMinutes(for priorities: [WeeklyPriority], sessions: [FocusSession]) -> Int {
        var counted = Set<UUID>()
        var seconds = 0.0
        for p in priorities {
            let taskIDs = Set(p.tasks.map(\.id))
            for s in sessions where !counted.contains(s.id) && session(s, counts: p, taskIDs: taskIDs) {
                counted.insert(s.id)
                seconds += s.focusedSeconds
            }
        }
        return Int((seconds / 60).rounded())
    }
}

struct DayMinutes: Identifiable, Hashable {
    var day: DayKey
    var minutes: Int
    var id: DayKey { day }
}

/// Unlocks gems and queues the full-screen reveal.
@Observable
final class MilestoneService {
    static let shared = MilestoneService()

    /// Gems waiting to be revealed (shown one at a time).
    var pendingReveal: [MilestoneID] = []

    func unlocked(context: ModelContext = MiloStore.context) -> [MilestoneUnlock] {
        (try? context.fetch(FetchDescriptor<MilestoneUnlock>(sortBy: [SortDescriptor(\.unlockedAt)]))) ?? []
    }

    /// Evaluates progress and records new unlocks. Returns the new ones.
    @discardableResult
    func evaluate(context: ModelContext = MiloStore.context, calendar: MiloCalendar = AppSettings.shared.calendar, queueReveal: Bool = true) -> [MilestoneID] {
        let stats = StatsService.milestoneStats(context: context, calendar: calendar)
        let already = Set(unlocked(context: context).compactMap(\.milestone))
        let new = MilestoneEvaluator.newlyUnlocked(stats, alreadyUnlocked: already)
        for id in new { context.insert(MilestoneUnlock(milestone: id)) }
        if !new.isEmpty {
            try? context.save()
            if queueReveal { pendingReveal.append(contentsOf: new) }
        }
        return new
    }

    func progress(context: ModelContext = MiloStore.context, calendar: MiloCalendar = AppSettings.shared.calendar) -> [MilestoneProgress] {
        MilestoneEvaluator.evaluate(StatsService.milestoneStats(context: context, calendar: calendar))
    }

    func markRevealed(_ id: MilestoneID) {
        pendingReveal.removeAll { $0 == id }
        let context = MiloStore.context
        for u in unlocked(context: context) where u.milestone == id { u.seen = true }
        try? context.save()
    }
}

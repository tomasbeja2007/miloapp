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

    /// Days with a ≥5-minute session or at least one task done.
    static func activeDays(context: ModelContext, calendar: MiloCalendar) -> Set<DayKey> {
        var days = Set<DayKey>()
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
        let done = (try? context.fetch(FetchDescriptor<TaskItem>())) ?? []
        let byDay = Dictionary(grouping: done, by: \.dayRaw)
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
            hadComeback: Streaks.isComeback(activeDays: active, today: today, calendar: calendar.calendar))
    }
}

/// Goal hours: where focus time went, per weekly priority and monthly goal (maths in MiloCore.GoalHours).
enum GoalHoursService {
    struct Toward {
        var title: String
        var minutes: Int
        var priorityID: UUID?
        var linkedTaskID: UUID?
    }

    static func attributed(context: ModelContext, calendar: MiloCalendar) -> [AttributedFocus] {
        StatsService.sessions(context: context).map { $0.attributed(calendar: calendar) }
    }

    /// Current priority → goal links.
    static func priorityGoalLinks(context: ModelContext) -> [UUID: UUID] {
        let all = (try? context.fetch(FetchDescriptor<WeeklyPriority>())) ?? []
        var links: [UUID: UUID] = [:]
        for p in all { if let g = p.goal?.id { links[p.id] = g } }
        return links
    }

    /// What a finished session counted toward, with its running total ("1h 15m on it so far").
    static func record(sessionID: UUID, context: ModelContext) -> FocusSession? {
        let descriptor = FetchDescriptor<FocusSession>(predicate: #Predicate { $0.id == sessionID })
        return try? context.fetch(descriptor).first
    }

    static func toward(sessionID: UUID, context: ModelContext, calendar: MiloCalendar) -> Toward? {
        guard let record = record(sessionID: sessionID, context: context) else { return nil }
        let sessions = attributed(context: context, calendar: calendar)
        if let pid = record.priorityID {
            let pd = FetchDescriptor<WeeklyPriority>(predicate: #Predicate { $0.id == pid })
            guard let priority = try? context.fetch(pd).first else { return nil }
            return Toward(title: priority.title, minutes: GoalHours.minutesByPriority(sessions)[pid] ?? 0,
                          priorityID: pid, linkedTaskID: record.linkedTaskID)
        }
        if let gid = record.goalID {
            let gd = FetchDescriptor<MonthlyGoal>(predicate: #Predicate { $0.id == gid })
            guard let goal = try? context.fetch(gd).first else { return nil }
            let minutes = GoalHours.minutesByGoal(sessions, priorityGoal: priorityGoalLinks(context: context))[gid] ?? 0
            return Toward(title: goal.title, minutes: minutes, priorityID: nil, linkedTaskID: record.linkedTaskID)
        }
        return nil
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

import Foundation
import SwiftData
import WidgetKit
import MiloCore

/// The SwiftData container, stored in the App Group so intents running in-app share it.
enum MiloStore {
    static let schema = Schema([
        TaskItem.self, Subtask.self, TaskSeries.self, WeeklyPriority.self, MonthlyGoal.self,
        FocusMode.self, FocusSession.self, BlockSchedule.self, MilestoneUnlock.self, WeekReflection.self,
    ])

    static let shared: ModelContainer = make()

    static func make(inMemory: Bool = false) -> ModelContainer {
        if inMemory {
            let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            // swiftlint:disable:next force_try
            return try! ModelContainer(for: schema, configurations: [config])
        }
        let grouped = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false,
                                         groupContainer: .identifier(AppGroup.identifier), cloudKitDatabase: .none)
        if let container = try? ModelContainer(for: schema, configurations: [grouped]) { return container }
        // App Group not provisioned yet (e.g. first run without a team): fall back to the app's own container.
        let local = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false, cloudKitDatabase: .none)
        if let container = try? ModelContainer(for: schema, configurations: [local]) { return container }
        let memory = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        // swiftlint:disable:next force_try
        return try! ModelContainer(for: schema, configurations: [memory])
    }

    static var context: ModelContext { shared.mainContext }

    static func save() {
        let ctx = context
        if ctx.hasChanges { try? ctx.save() }
        TaskSync.refreshWidgets()
    }
}

/// Task queries and mutations shared by screens and intents.
enum TaskRepository {
    static func tasks(on day: DayKey, in context: ModelContext = MiloStore.context) -> [TaskItem] {
        let key = day.storageString
        let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.dayRaw == key },
                                                   sortBy: [SortDescriptor(\.sortIndex)])
        return (try? context.fetch(descriptor)) ?? []
    }

    static func tasks(from start: DayKey, through end: DayKey, in context: ModelContext = MiloStore.context) -> [TaskItem] {
        // Filtered in memory: string range predicates aren't guaranteed to translate to the store.
        let a = start.storageString, b = end.storageString
        let all = (try? context.fetch(FetchDescriptor<TaskItem>())) ?? []
        return all.filter { $0.dayRaw >= a && $0.dayRaw <= b }
    }

    /// Creates today's instances for repeating series (idempotent).
    @discardableResult
    static func materialize(day: DayKey, calendar: Calendar, in context: ModelContext = MiloStore.context) -> Int {
        let allSeries = (try? context.fetch(FetchDescriptor<TaskSeries>())) ?? []
        guard !allSeries.isEmpty else { return 0 }
        let existing = tasks(on: day, in: context)
        let existingPairs = Set(existing.compactMap { t in t.series.map { SeriesPlanner.SeriesDay(seriesID: $0.id, day: day) } })
        let planners = allSeries.compactMap(\.plannerSeries)
        let needed = Set(SeriesPlanner.seriesNeedingInstances(on: day, series: planners, existingInstances: existingPairs, calendar: calendar))
        var created = 0
        for series in allSeries where needed.contains(series.id) {
            let task = TaskItem(title: series.title, emoji: series.emoji, color: ColorKey(rawValue: series.colorRaw) ?? .lavender,
                                day: day, timeOfDay: TimeOfDay(rawValue: series.timeOfDayRaw) ?? .anytime,
                                durationMinutes: series.durationMinutes, notes: series.notes,
                                sortIndex: Double(series.createdAt.timeIntervalSince1970))
            task.series = series
            context.insert(task)
            created += 1
        }
        if created > 0 { try? context.save() }
        return created
    }

    /// Adds a task (and a series if it repeats).
    @discardableResult
    static func add(title: String, emoji: String = "✨", color: ColorKey = .lavender, day: DayKey, timeOfDay: TimeOfDay = .anytime,
                    durationMinutes: Int? = nil, recurrence: RecurrenceRule = .none, notes: String = "",
                    priority: WeeklyPriority? = nil, scheduledTime: Date? = nil,
                    in context: ModelContext = MiloStore.context) -> TaskItem {
        let task = TaskItem(title: title, emoji: emoji, color: color, day: day, timeOfDay: timeOfDay, durationMinutes: durationMinutes, notes: notes)
        task.priority = priority
        task.scheduledTime = scheduledTime
        context.insert(task)
        if recurrence.isRepeating {
            let series = TaskSeries(title: title, emoji: emoji, color: color, durationMinutes: durationMinutes, timeOfDay: timeOfDay, rule: recurrence, anchor: day)
            context.insert(series)
            task.series = series
        }
        try? context.save()
        TaskSync.refreshWidgets()
        if scheduledTime != nil { NotificationService.shared.syncTaskReminders() }
        return task
    }

    /// Sets (or clears) when the task happens. A timed task always sits in its matching section.
    static func setScheduledTime(_ task: TaskItem, _ time: Date?, calendar: Calendar) {
        if let time {
            task.scheduledTime = TimeSlots.move(time, to: task.day, calendar: calendar)
            task.timeOfDay = TimeSlots.section(for: time, calendar: calendar)
        } else {
            task.scheduledTime = nil
        }
        MiloStore.save()
        NotificationService.shared.syncTaskReminders()
    }

    static func setDone(_ task: TaskItem, _ done: Bool) {
        task.isDone = done
        task.completedAt = done ? Date() : nil
        if done {
            // Settle to the bottom of its group.
            task.sortIndex = Date().timeIntervalSince1970 + 1_000_000_000
        }
        MiloStore.save()
        NotificationService.shared.syncTaskReminders()
    }

    static func duplicate(_ task: TaskItem, in context: ModelContext = MiloStore.context) {
        let copy = TaskItem(title: task.title, emoji: task.emoji, color: task.color, day: task.day, timeOfDay: task.timeOfDay,
                            durationMinutes: task.durationMinutes, notes: task.notes, sortIndex: task.sortIndex + 0.001)
        copy.priority = task.priority
        context.insert(copy)
        for sub in task.sortedSubtasks {
            let s = Subtask(title: sub.title, sortIndex: sub.sortIndex)
            context.insert(s)
            s.task = copy
        }
        MiloStore.save()
    }

    static func move(_ task: TaskItem, to day: DayKey) {
        if let series = task.series {
            // Moving one occurrence: detach it so the series doesn't recreate it.
            series.skippedDays.append(task.dayRaw)
            task.series = nil
        }
        task.day = day
        task.carryOverDismissed = false
        // Keep the same clock time on the new day.
        if let time = task.scheduledTime {
            task.scheduledTime = TimeSlots.move(time, to: day, calendar: AppSettings.shared.calendar.calendar)
        }
        MiloStore.save()
        NotificationService.shared.syncTaskReminders()
    }

    static func delete(_ task: TaskItem, in context: ModelContext = MiloStore.context) {
        if let series = task.series { series.skippedDays.append(task.dayRaw) }
        context.delete(task)
        MiloStore.save()
        NotificationService.shared.syncTaskReminders()
    }

    /// Stops a series from today onwards and removes future unfinished instances.
    static func endSeries(_ series: TaskSeries, from day: DayKey, calendar: Calendar, in context: ModelContext = MiloStore.context) {
        series.endRaw = day.adding(days: -1, calendar: calendar).storageString
        for t in series.instances where t.dayRaw >= day.storageString && !t.isDone { context.delete(t) }
        MiloStore.save()
        NotificationService.shared.syncTaskReminders()
    }

    /// Yesterday's unfinished linked tasks (goal work) for the missed-day sheet.
    static func slippedLinkedTasks(today: DayKey, calendar: Calendar, in context: ModelContext = MiloStore.context) -> [TaskItem] {
        let yesterday = today.adding(days: -1, calendar: calendar)
        return tasks(on: yesterday, in: context)
            .filter { $0.isLinked && !$0.isDone && !$0.isRecurringInstance && !$0.carryOverDismissed }
    }

    static func carryOverCandidates(today: DayKey, calendar: Calendar, in context: ModelContext = MiloStore.context) -> [TaskItem] {
        let yesterday = today.adding(days: -1, calendar: calendar)
        // Linked tasks are offered by the missed-day sheet instead, so nothing is asked twice.
        let list = tasks(on: yesterday, in: context).filter { !$0.isLinked }
        let ids = Set(CarryOver.candidates(list.map {
            CarryOverCandidate(id: $0.id, day: $0.day, isDone: $0.isDone, isRecurringInstance: $0.isRecurringInstance, wasDismissed: $0.carryOverDismissed)
        }, today: today, calendar: calendar))
        return list.filter { ids.contains($0.id) }
    }
}

/// Widget snapshot + SharedState sync, and applying widget check-offs.
enum TaskSync {
    static func applyPendingCompletions() {
        let store = AppGroup.store
        let pending = store.loadState().pendingCompletions
        guard !pending.isEmpty else { return }
        let context = MiloStore.context
        for id in pending {
            let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.id == id })
            if let task = try? context.fetch(descriptor).first, !task.isDone {
                task.isDone = true
                task.completedAt = Date()
            }
        }
        try? context.save()
        store.updateState { $0.pendingCompletions.removeAll() }
        refreshWidgets()
        NotificationService.shared.syncTaskReminders()
    }

    /// Writes today's snapshot for widgets/intents and updates the shared "next task" title.
    static func refreshWidgets(now: Date = Date()) {
        let settings = AppSettings.shared
        let cal = settings.calendar
        let today = cal.day(now)
        let context = MiloStore.context
        let todays = TaskRepository.tasks(on: today, in: context)
        let tasks = todays
            .sorted { ($0.timeOfDay.sortOrder, $0.isDone ? 1 : 0, $0.sortIndex) < ($1.timeOfDay.sortOrder, $1.isDone ? 1 : 0, $1.sortIndex) }
            .map { WidgetSnapshot.Task(id: $0.id, title: $0.title, emoji: $0.emoji, colorKey: $0.color, durationMinutes: $0.durationMinutes, timeOfDay: $0.timeOfDay, isDone: $0.isDone) }
        let stats = StatsService.quick(context: context, calendar: cal, now: now)
        let state = AppGroup.store.loadState()
        var nextBlock: WidgetSnapshot.BlockPreview?
        let upcoming = state.blocks.filter(\.enabled).compactMap { block -> WidgetSnapshot.BlockPreview? in
            switch block.window.status(at: now, calendar: cal.calendar) {
            case .active(let until):
                return .init(name: block.name, emoji: block.emoji, startsAt: now, endsAt: until)
            case .upcoming(let start):
                let end = start.addingTimeInterval(TimeInterval(block.window.durationMinutes * 60))
                return .init(name: block.name, emoji: block.emoji, startsAt: start, endsAt: end)
            case .off:
                return nil
            }
        }
        nextBlock = upcoming.min { $0.startsAt < $1.startsAt }
        let snapshot = WidgetSnapshot(day: today, tasks: tasks, streak: stats.streak, focusMinutesToday: stats.focusMinutesToday,
                                      nextBlock: nextBlock, userName: settings.userName, generatedAt: now)
        AppGroup.store.saveSnapshot(snapshot)
        AppGroup.store.updateState { $0.nextTaskTitle = snapshot.nextTask?.title }
        WidgetCenter.shared.reloadAllTimelines()
    }
}

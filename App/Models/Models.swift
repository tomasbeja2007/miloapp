import Foundation
import SwiftData
import MiloCore

// Storage conventions:
// • Days are stored as "yyyy-MM-dd" strings (DayKey.storageString) so predicates are simple and DST-proof.
// • Enums are stored as raw strings. Relationships declare `inverse` on one side only.

@Model
final class TaskItem {
    var id: UUID = UUID()
    var title: String = ""
    /// Emoji, or "sf:<symbol>" for an SF Symbol.
    var emoji: String = "✨"
    var colorRaw: String = ColorKey.lavender.rawValue
    var durationMinutes: Int?
    var dayRaw: String = ""
    var timeOfDayRaw: String = TimeOfDay.anytime.rawValue
    var isDone: Bool = false
    var completedAt: Date?
    var notes: String = ""
    var sortIndex: Double = 0
    var createdAt: Date = Date()
    var carryOverDismissed: Bool = false
    /// When the user plans to do it (date + clock time on `day`). Optional; recommended for linked tasks.
    var scheduledTime: Date?

    @Relationship(deleteRule: .cascade, inverse: \Subtask.task)
    var subtasks: [Subtask] = []
    var priority: WeeklyPriority?
    var series: TaskSeries?

    init(title: String, emoji: String = "✨", color: ColorKey = .lavender, day: DayKey, timeOfDay: TimeOfDay = .anytime,
         durationMinutes: Int? = nil, notes: String = "", sortIndex: Double = Date().timeIntervalSince1970) {
        self.id = UUID()
        self.title = title
        self.emoji = emoji
        self.colorRaw = color.rawValue
        self.dayRaw = day.storageString
        self.timeOfDayRaw = timeOfDay.rawValue
        self.durationMinutes = durationMinutes
        self.notes = notes
        self.sortIndex = sortIndex
        self.createdAt = Date()
    }

    var color: ColorKey {
        get { ColorKey(rawValue: colorRaw) ?? .lavender }
        set { colorRaw = newValue.rawValue }
    }

    var timeOfDay: TimeOfDay {
        get { TimeOfDay(rawValue: timeOfDayRaw) ?? .anytime }
        set { timeOfDayRaw = newValue.rawValue }
    }

    var day: DayKey {
        get { DayKey(storageString: dayRaw) ?? DayKey(Date(), calendar: .current) }
        set { dayRaw = newValue.storageString }
    }

    var sortedSubtasks: [Subtask] { subtasks.sorted { $0.sortIndex < $1.sortIndex } }
    var isRecurringInstance: Bool { series != nil }
    /// Linked to a weekly priority (and so, maybe, a monthly goal).
    var isLinked: Bool { priority != nil }
}

@Model
final class Subtask {
    var id: UUID = UUID()
    var title: String = ""
    var isDone: Bool = false
    var sortIndex: Int = 0
    var task: TaskItem?

    init(title: String, sortIndex: Int) {
        self.id = UUID()
        self.title = title
        self.sortIndex = sortIndex
    }
}

/// A repeating task template; instances are materialized per day (see TaskRepository.materialize).
@Model
final class TaskSeries {
    var id: UUID = UUID()
    var title: String = ""
    var emoji: String = "✨"
    var colorRaw: String = ColorKey.lavender.rawValue
    var durationMinutes: Int?
    var timeOfDayRaw: String = TimeOfDay.anytime.rawValue
    var ruleRaw: String = "daily"
    var anchorRaw: String = ""
    var endRaw: String?
    var skippedDays: [String] = []
    var notes: String = ""
    var createdAt: Date = Date()

    @Relationship(deleteRule: .nullify, inverse: \TaskItem.series)
    var instances: [TaskItem] = []

    init(title: String, emoji: String, color: ColorKey, durationMinutes: Int?, timeOfDay: TimeOfDay, rule: RecurrenceRule, anchor: DayKey) {
        self.id = UUID()
        self.title = title
        self.emoji = emoji
        self.colorRaw = color.rawValue
        self.durationMinutes = durationMinutes
        self.timeOfDayRaw = timeOfDay.rawValue
        self.ruleRaw = rule.storageString
        self.anchorRaw = anchor.storageString
        self.createdAt = Date()
    }

    var rule: RecurrenceRule {
        get { RecurrenceRule(storageString: ruleRaw) }
        set { ruleRaw = newValue.storageString }
    }

    var plannerSeries: SeriesPlanner.Series? {
        guard let anchor = DayKey(storageString: anchorRaw) else { return nil }
        return SeriesPlanner.Series(id: id, rule: rule, anchor: anchor,
                                    endDay: endRaw.flatMap(DayKey.init(storageString:)),
                                    skippedDays: Set(skippedDays.compactMap(DayKey.init(storageString:))))
    }
}

/// "What I want to get done this week": 3–5 max.
@Model
final class WeeklyPriority {
    var id: UUID = UUID()
    var weekStartRaw: String = ""
    var title: String = ""
    var emoji: String = "✨"
    var colorRaw: String = ColorKey.lavender.rawValue
    var manualDone: Bool = false
    var sortIndex: Int = 0
    var createdAt: Date = Date()
    /// Optional weekly time target ("5h this week"), filled by focus minutes on linked tasks.
    var weeklyTargetMinutes: Int?
    var goal: MonthlyGoal?

    @Relationship(deleteRule: .nullify, inverse: \TaskItem.priority)
    var tasks: [TaskItem] = []

    init(title: String, emoji: String, color: ColorKey, weekStart: DayKey, sortIndex: Int) {
        self.id = UUID()
        self.title = title
        self.emoji = emoji
        self.colorRaw = color.rawValue
        self.weekStartRaw = weekStart.storageString
        self.sortIndex = sortIndex
        self.createdAt = Date()
    }

    var color: ColorKey {
        get { ColorKey(rawValue: colorRaw) ?? .lavender }
        set { colorRaw = newValue.rawValue }
    }

    var progress: PriorityProgress { Rollups.priority(linkedDone: tasks.map(\.isDone), manualDone: manualDone) }
}

/// A few goals per month (1–3 ideal, soft limit 5).
@Model
final class MonthlyGoal {
    var id: UUID = UUID()
    /// First day of the month, "yyyy-MM-01".
    var monthRaw: String = ""
    var title: String = ""
    var why: String = ""
    var emoji: String = "🌱"
    var colorRaw: String = ColorKey.butter.rawValue
    var manualDone: Bool = false
    var sortIndex: Int = 0
    var createdAt: Date = Date()

    @Relationship(deleteRule: .nullify, inverse: \WeeklyPriority.goal)
    var priorities: [WeeklyPriority] = []

    init(title: String, why: String, emoji: String, color: ColorKey, month: DayKey, sortIndex: Int) {
        self.id = UUID()
        self.title = title
        self.why = why
        self.emoji = emoji
        self.colorRaw = color.rawValue
        self.monthRaw = DayKey(year: month.year, month: month.month, day: 1).storageString
        self.sortIndex = sortIndex
        self.createdAt = Date()
    }

    var color: ColorKey {
        get { ColorKey(rawValue: colorRaw) ?? .butter }
        set { colorRaw = newValue.rawValue }
    }

    var progress: Double { Rollups.goal(priorities: priorities.map(\.progress), manualDone: manualDone) }
    var isComplete: Bool { progress >= 1 }
}

/// A focus preset ("Deep Study", "Quick Sprint", …).
@Model
final class FocusMode {
    var id: UUID = UUID()
    var name: String = ""
    var emoji: String = "🌿"
    var paletteRaw: String = ScenePalette.forest.rawValue
    var defaultMinutes: Int = 25
    /// true = block the user's default "Distracting apps" selection.
    var usesDistractingSelection: Bool = true
    /// Own FamilyActivitySelection (PropertyList-encoded) when not using the default.
    var selectionData: Data?
    var blocksApps: Bool = true
    /// Blocks everything except "Always allowed" (Touch Grass).
    var blocksEverything: Bool = false
    var hardMode: Bool = false
    var soundRaw: String = "off"
    var sortIndex: Int = 0
    var isBuiltIn: Bool = false

    init(name: String, emoji: String, palette: ScenePalette, minutes: Int, blocksApps: Bool = true,
         blocksEverything: Bool = false, sound: String = "off", sortIndex: Int, isBuiltIn: Bool = false) {
        self.id = UUID()
        self.name = name
        self.emoji = emoji
        self.paletteRaw = palette.rawValue
        self.defaultMinutes = minutes
        self.blocksApps = blocksApps
        self.blocksEverything = blocksEverything
        self.soundRaw = sound
        self.sortIndex = sortIndex
        self.isBuiltIn = isBuiltIn
    }

    var palette: ScenePalette { ScenePalette(rawValue: paletteRaw) ?? .forest }
}

/// A completed or abandoned session.
@Model
final class FocusSession {
    var id: UUID = UUID()
    var startedAt: Date = Date()
    var plannedEnd: Date = Date()
    var actualEnd: Date?
    var completed: Bool = false
    var hardMode: Bool = false
    var modeName: String = ""
    var modeEmoji: String = ""
    var linkedTaskTitle: String?
    var linkedTaskID: UUID?
    /// Snapshotted at start from the linked task, so time still counts if the task is later deleted.
    var linkedPriorityID: UUID?
    var linkedGoalID: UUID?
    var extendedMinutes: Int = 0
    var pauses: Int = 0
    var focusedSeconds: Double = 0
    var blockedCount: Int = 0

    init(id: UUID, startedAt: Date, plannedEnd: Date, modeName: String, modeEmoji: String, hardMode: Bool) {
        self.id = id
        self.startedAt = startedAt
        self.plannedEnd = plannedEnd
        self.modeName = modeName
        self.modeEmoji = modeEmoji
        self.hardMode = hardMode
    }

    var focusedMinutes: Int { Int((focusedSeconds / 60).rounded()) }
}

/// Recurring blocking schedule ("Study Time · Mon–Fri · 09:00–12:00").
@Model
final class BlockSchedule {
    var id: UUID = UUID()
    var name: String = ""
    var emoji: String = "📚"
    var weekdays: [Int] = [2, 3, 4, 5, 6]
    var startMinutes: Int = 540
    var endMinutes: Int = 720
    var selectionData: Data?
    var usesDistractingSelection: Bool = true
    var enabled: Bool = true
    var hardMode: Bool = false
    var remindBefore: Bool = true
    var sortIndex: Int = 0
    var createdAt: Date = Date()

    init(name: String, emoji: String, weekdays: [Int], start: ClockTime, end: ClockTime, sortIndex: Int) {
        self.id = UUID()
        self.name = name
        self.emoji = emoji
        self.weekdays = weekdays
        self.startMinutes = start.minutesSinceMidnight
        self.endMinutes = end.minutesSinceMidnight
        self.sortIndex = sortIndex
        self.createdAt = Date()
    }

    var window: BlockWindow {
        BlockWindow(weekdays: Set(weekdays), start: ClockTime(minutesSinceMidnight: startMinutes), end: ClockTime(minutesSinceMidnight: endMinutes))
    }

    var shared: SharedState.Block {
        SharedState.Block(id: id, name: name, emoji: emoji, window: window, hardMode: hardMode, enabled: enabled)
    }
}

/// The weekly review's "What got in the way?" answer, about the week starting `weekStartRaw`.
@Model
final class WeekReflection {
    var id: UUID = UUID()
    var weekStartRaw: String = ""
    /// `ReviewBlocker` raw values.
    var blockersRaw: [String] = []
    var note: String = ""
    var createdAt: Date = Date()

    init(weekStart: DayKey, blockers: [ReviewBlocker], note: String) {
        self.id = UUID()
        self.weekStartRaw = weekStart.storageString
        self.blockersRaw = blockers.map(\.rawValue)
        self.note = note
        self.createdAt = Date()
    }

    var blockers: [ReviewBlocker] { blockersRaw.compactMap(ReviewBlocker.init(rawValue:)) }
}

@Model
final class MilestoneUnlock {
    var milestoneRaw: String = ""
    var unlockedAt: Date = Date()
    var seen: Bool = false

    init(milestone: MilestoneID, unlockedAt: Date = Date()) {
        self.milestoneRaw = milestone.rawValue
        self.unlockedAt = unlockedAt
    }

    var milestone: MilestoneID? { MilestoneID(rawValue: milestoneRaw) }
}

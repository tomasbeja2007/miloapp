import Foundation
import SwiftData
import UserNotifications
import MiloCore

/// Local notifications only: session end, block reminders, morning plan, weekly review, trial ending.
final class NotificationService {
    static let shared = NotificationService()

    enum ID {
        static let sessionEnd = "milo.sessionEnd"
        static let morning = "milo.morning"
        static let weekly = "milo.weekly"
        static let trialEnding = "milo.trialEnding"
        static let blockPrefix = "milo.block."
        static let taskPrefix = "milo.task."
    }

    enum Category {
        static let blockReminder = "MILO_BLOCK_REMINDER"
        static let sessionEnd = "MILO_SESSION_END"
        static let planDay = "MILO_PLAN_DAY"
        static let taskStart = "MILO_TASK_START"
    }

    /// userInfo keys on task reminders (nonisolated: read by the notification delegate off the main actor).
    nonisolated enum Info {
        static let taskID = "taskID"
        static let minutes = "minutes"
    }

    enum Action {
        static let startNow = "MILO_START_NOW"
        static let anotherRound = "MILO_ANOTHER_ROUND"
        static let openPlan = "MILO_OPEN_PLAN"
    }

    private let center = UNUserNotificationCenter.current()
    private let delegate = NotificationDelegate()

    func configure() {
        center.delegate = delegate
        let startNow = UNNotificationAction(identifier: Action.startNow, title: String(localized: "Start now"), options: [.foreground])
        let another = UNNotificationAction(identifier: Action.anotherRound, title: String(localized: "Another round"), options: [.foreground])
        let plan = UNNotificationAction(identifier: Action.openPlan, title: String(localized: "Plan my day"), options: [.foreground])
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Category.blockReminder, actions: [startNow], intentIdentifiers: []),
            UNNotificationCategory(identifier: Category.sessionEnd, actions: [another], intentIdentifiers: []),
            UNNotificationCategory(identifier: Category.planDay, actions: [plan], intentIdentifiers: []),
            UNNotificationCategory(identifier: Category.taskStart, actions: [startNow], intentIdentifiers: []),
        ])
    }

    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    // MARK: Session

    func scheduleSessionEnd(at date: Date, modeName: String, minutes: Int) {
        cancelSessionEnd()
        guard AppSettings.shared.notifySessionEnd, date > Date() else { return }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Session complete")
        content.body = String(localized: "That's \(minutes) minutes of real focus. Nicely done.")
        content.sound = .default
        content.categoryIdentifier = Category.sessionEnd
        content.interruptionLevel = .timeSensitive
        attachMilo(to: content)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
        center.add(UNNotificationRequest(identifier: ID.sessionEnd, content: content, trigger: trigger))
    }

    func cancelSessionEnd() {
        center.removePendingNotificationRequests(withIdentifiers: [ID.sessionEnd])
    }

    // MARK: Recurring reminders

    /// Rebuilds block reminders, the morning plan and the weekly review from settings + blocks.
    func rescheduleRecurring(blocks: [BlockSchedule]) {
        Task {
            let pending = await center.pendingNotificationRequests()
            let ours = pending.map(\.identifier).filter { $0.hasPrefix(ID.blockPrefix) || $0 == ID.morning || $0 == ID.weekly }
            center.removePendingNotificationRequests(withIdentifiers: ours)
            let settings = AppSettings.shared

            if settings.notifyBlocks {
                for block in blocks where block.enabled && block.remindBefore {
                    let start = ClockTime(minutesSinceMidnight: block.startMinutes - 10)
                    for weekday in block.weekdays {
                        // A reminder 10 min before a 00:05 start belongs to the previous weekday.
                        let day = block.startMinutes < 10 ? ((weekday + 5) % 7) + 1 : weekday
                        let content = UNMutableNotificationContent()
                        content.title = String(localized: "\(block.emoji) \(block.name)")
                        content.body = String(localized: "\(block.name) starts in 10 minutes. Wrap up what you're on.")
                        content.sound = .default
                        content.categoryIdentifier = Category.blockReminder
                        var comps = DateComponents()
                        comps.weekday = day
                        comps.hour = start.hour
                        comps.minute = start.minute
                        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
                        try? await center.add(UNNotificationRequest(identifier: "\(ID.blockPrefix)\(block.id.uuidString).\(weekday)", content: content, trigger: trigger))
                    }
                }
            }

            if settings.notifyMorning {
                let content = UNMutableNotificationContent()
                content.title = String(localized: "Good morning")
                content.body = String(localized: "A clear day. What's one thing that would make it count?")
                content.categoryIdentifier = Category.planDay
                content.sound = .default
                let t = settings.morningTime
                let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: t.hour, minute: t.minute), repeats: true)
                try? await center.add(UNNotificationRequest(identifier: ID.morning, content: content, trigger: trigger))
            }

            if settings.notifyWeekly {
                let content = UNMutableNotificationContent()
                content.title = String(localized: "New week")
                content.body = String(localized: "What would make it a good one? Milo saved last week's wins for you.")
                content.categoryIdentifier = Category.planDay
                content.sound = .default
                let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: 9, minute: 0, weekday: settings.calendar.calendar.firstWeekday), repeats: true)
                try? await center.add(UNNotificationRequest(identifier: ID.weekly, content: content, trigger: trigger))
            }
        }
    }

    // MARK: Task reminders ("Time for Budget · 50 min")

    private struct TaskReminder: Sendable {
        var identifier: String
        var title: String
        var body: String
        var fireDate: Date
        var taskID: String
        var minutes: Int
    }

    /// Keeps every reminder edit in order so a stale one can't land after a newer sync.
    private var taskReminderSync: Task<Void, Never>?
    /// Leaves room under iOS's 64 pending notifications for blocks and the daily nudges.
    private static let maxTaskReminders = 20

    /// Rebuilds all task reminders from the store: one source of truth instead of patching each edit.
    /// Call after any task change (done, edited, moved, deleted) and on launch.
    func syncTaskReminders(now: Date = Date()) {
        let context = MiloStore.context
        let open = (try? context.fetch(FetchDescriptor<TaskItem>(predicate: #Predicate { $0.isDone == false }))) ?? []
        let wanted: [TaskReminder] = open
            .compactMap { task -> (TaskItem, Date)? in
                guard let time = task.scheduledTime, time > now else { return nil }
                return (task, time)
            }
            .sorted { $0.1 < $1.1 }
            .prefix(Self.maxTaskReminders)
            .map { pair in
                let (task, time) = pair
                let minutes = task.durationMinutes ?? LinkedTaskDefaults.defaultDuration
                return TaskReminder(identifier: ID.taskPrefix + task.id.uuidString,
                                    title: String(localized: "Time for \(task.title) · \(minutes) min"),
                                    body: String(localized: "Milo has it ready. Tap to start."),
                                    fireDate: time, taskID: task.id.uuidString, minutes: minutes)
            }
        let previous = taskReminderSync
        taskReminderSync = Task {
            await previous?.value
            await self.apply(wanted)
        }
    }

    private func apply(_ wanted: [TaskReminder]) async {
        let pending = await center.pendingNotificationRequests()
        let keep = Set(wanted.map(\.identifier))
        let stale = pending.map(\.identifier).filter { $0.hasPrefix(ID.taskPrefix) && !keep.contains($0) }
        if !stale.isEmpty { center.removePendingNotificationRequests(withIdentifiers: stale) }
        let cal = Calendar.current
        for r in wanted {
            let content = UNMutableNotificationContent()
            content.title = r.title
            content.body = r.body
            content.sound = .default
            content.categoryIdentifier = Category.taskStart
            content.interruptionLevel = .timeSensitive
            content.userInfo = [Info.taskID: r.taskID, Info.minutes: r.minutes]
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: r.fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            // Same identifier replaces the old request, so edits reschedule in place.
            try? await center.add(UNNotificationRequest(identifier: r.identifier, content: content, trigger: trigger))
        }
    }

    /// Asks for permission the first time a time is set on a task (never at launch).
    func requestAuthorizationIfNeeded() async {
        if await authorizationStatus() == .notDetermined {
            _ = await requestAuthorization()
        }
        syncTaskReminders()
    }

    /// Day 5 of a 7-day trial: a gentle heads-up before billing.
    func scheduleTrialEnding(trialStart: Date) {
        let fire = trialStart.addingTimeInterval(4 * 24 * 3600)
        guard fire > Date() else { return }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Your free week ends in 2 days")
        content.body = String(localized: "No surprises: you can manage or cancel anytime in Settings.")
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: fire.timeIntervalSinceNow, repeats: false)
        center.add(UNNotificationRequest(identifier: ID.trialEnding, content: content, trigger: trigger))
    }

    /// Attachments must be movable files, so copy the bundled art to a temp file first.
    private func attachMilo(to content: UNMutableNotificationContent) {
        guard let url = Bundle.main.url(forResource: "milo-notification", withExtension: "png") else { return }
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("milo-\(UUID().uuidString).png")
        guard (try? FileManager.default.copyItem(at: url, to: tmp)) != nil,
              let attachment = try? UNNotificationAttachment(identifier: "milo", url: tmp) else { return }
        content.attachments = [attachment]
    }
}

/// Foreground presentation + action routing. Nonisolated: UNUserNotificationCenter calls it off the main actor.
nonisolated final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let action = response.actionIdentifier
        let content = response.notification.request.content
        let category = content.categoryIdentifier
        // Pull Sendable values out of userInfo before hopping to the main actor.
        let taskID = (content.userInfo[NotificationService.Info.taskID] as? String).flatMap(UUID.init(uuidString:))
        let minutes = content.userInfo[NotificationService.Info.minutes] as? Int
        await MainActor.run {
            switch (category, action) {
            case (NotificationService.Category.taskStart, _):
                AppRouter.shared.openFocus(taskID: taskID, minutes: minutes)
            case (_, NotificationService.Action.startNow), (_, NotificationService.Action.anotherRound):
                AppRouter.shared.openFocus()
            case (NotificationService.Category.blockReminder, _), (NotificationService.Category.sessionEnd, _):
                AppRouter.shared.openFocus()
            case (_, NotificationService.Action.openPlan), (NotificationService.Category.planDay, _):
                AppRouter.shared.tab = .today
            default:
                break
            }
        }
    }
}

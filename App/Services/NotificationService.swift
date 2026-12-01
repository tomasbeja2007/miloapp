import Foundation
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
    }

    enum Category {
        static let blockReminder = "MILO_BLOCK_REMINDER"
        static let sessionEnd = "MILO_SESSION_END"
        static let planDay = "MILO_PLAN_DAY"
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
        let category = response.notification.request.content.categoryIdentifier
        await MainActor.run {
            switch (category, action) {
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

import Foundation
import AppIntents
import SwiftData
import MiloCore

/// "Add a task" from Shortcuts / Siri. Runs in the app process, so it can use SwiftData directly.
nonisolated struct AddTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Add a task"
    static var description: IntentDescription { IntentDescription("Adds a task to today in Milo.") }

    @Parameter(title: "Task", requestValueDialog: "What's the one thing?")
    var text: String

    init() {}

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let title = await Self.add(text)
        return .result(dialog: "Added “\(title)” to your day.")
    }

    @MainActor
    private static func add(_ text: String) -> String {
        let cal = AppSettings.shared.calendar
        let today = cal.day(Date())
        let parsed = QuickAddParser.parse(text, today: today, calendar: cal.calendar)
        let title = parsed.title.isEmpty ? text : parsed.title
        TaskRepository.add(title: title, emoji: EmojiGuess.emoji(for: title), color: EmojiGuess.color(for: title),
                           day: parsed.resolvedDay(today: today, calendar: cal.calendar) ?? today,
                           timeOfDay: parsed.timeOfDay ?? .anytime, durationMinutes: parsed.durationMinutes,
                           recurrence: parsed.recurrence ?? RecurrenceRule.none)
        return title
    }
}

/// "What's on today?" — reads the widget snapshot (always fresh in-app).
nonisolated struct WhatsOnTodayIntent: AppIntent {
    static let title: LocalizedStringResource = "What's on today"
    static var description: IntentDescription { IntentDescription("Milo tells you what's left today.") }

    init() {}

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let summary = await Self.summary()
        return .result(dialog: "\(summary)")
    }

    @MainActor
    private static func summary() -> String {
        TaskSync.refreshWidgets()
        guard let snapshot = AppGroup.store.loadSnapshot() else { return String(localized: "A clear day. What's one thing that would make it count?") }
        let open = snapshot.tasks.filter { !$0.isDone }
        if snapshot.tasks.isEmpty { return String(localized: "A clear day. What's one thing that would make it count?") }
        if open.isEmpty { return String(localized: "Everything's done. Go enjoy the rest of today.") }
        let names = open.prefix(3).map(\.title).joined(separator: ", ")
        return String(localized: "\(open.count) left today: \(names).")
    }
}

nonisolated struct MiloShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartFocusIntent(),
                    phrases: ["Start a focus session in \(.applicationName)", "Focus with \(.applicationName)"],
                    shortTitle: "Start focus",
                    systemImageName: "leaf.fill")
        AppShortcut(intent: AddTaskIntent(),
                    phrases: ["Add a task in \(.applicationName)", "Add to \(.applicationName)"],
                    shortTitle: "Add a task",
                    systemImageName: "plus.circle")
        AppShortcut(intent: WhatsOnTodayIntent(),
                    phrases: ["What's on today in \(.applicationName)", "Ask \(.applicationName) what's on today"],
                    shortTitle: "What's on today",
                    systemImageName: "checklist")
    }
}

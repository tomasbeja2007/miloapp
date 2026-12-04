import SwiftUI
import SwiftData
import MiloCore

/// "Just one thing…" — one roomy input, a chip row, light natural language, rapid entry.
struct QuickAddSheet: View {
    enum Destination: String, CaseIterable, Identifiable {
        case task, priority, goal
        var id: String { rawValue }
        var title: LocalizedStringKey {
            switch self {
            case .task: return "Task"
            case .priority: return "Week priority"
            case .goal: return "Month goal"
            }
        }
        var systemImage: String {
            switch self {
            case .task: return "checkmark.circle"
            case .priority: return "sparkles"
            case .goal: return "flag"
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router

    @State private var text = ""
    @State private var day: DayKey = AppSettings.shared.calendar.day(Date())
    @State private var timeOfDay: TimeOfDay = .anytime
    @State private var duration: Int?
    @State private var recurrence: RecurrenceRule = .none
    @State private var destination: Destination = .task
    @State private var addedTitle: String?
    @State private var addedPulse = 0
    @State private var showDatePicker = false
    @State private var pickedDate = Date()
    @State private var limitMessage: LocalizedStringKey?
    @FocusState private var focused: Bool

    private var calendar: MiloCalendar { settings.calendar }
    private var today: DayKey { calendar.day(Date()) }
    private var parsed: QuickAddResult { QuickAddParser.parse(text, today: today, calendar: calendar.calendar) }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            TextField("Just one thing…", text: $text, axis: .vertical)
                .font(MiloType.serif(26, relativeTo: .title2))
                .foregroundStyle(Palette.ink)
                .lineLimit(1...4)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit(add)
                .padding(Space.m)
                .frame(minHeight: 96, alignment: .topLeading)
                .glassBackground()
                .onChange(of: text) { _, _ in applyParsed() }

            ChipRow {
                Menu {
                    Button("Today") { day = today }
                    Button("Tomorrow") { day = today.adding(days: 1, calendar: calendar.calendar) }
                    Button("Pick a day…") { showDatePicker = true }
                } label: { chipLabel(dayLabel, systemImage: "calendar", selected: day != today) }

                Menu {
                    Picker("Time of day", selection: $timeOfDay) {
                        ForEach(TimeOfDay.allCases) { Label($0.title, systemImage: $0.systemImage).tag($0) }
                    }
                } label: { chipLabel(Text(timeOfDay.title), systemImage: timeOfDay.systemImage, selected: timeOfDay != .anytime) }

                Menu {
                    Button("No duration") { duration = nil }
                    ForEach([5, 10, 15, 25, 30, 45, 60, 90], id: \.self) { m in
                        Button(DurationText.short(minutes: m)) { duration = m }
                    }
                } label: {
                    chipLabel(duration.map { Text(verbatim: DurationText.short(minutes: $0)) } ?? Text("Duration"), systemImage: "clock", selected: duration != nil)
                }

                Menu {
                    Button("Once") { recurrence = .none }
                    Button("Every day") { recurrence = .daily }
                    Button("Weekdays") { recurrence = .weekdays }
                    Button("Every week") { recurrence = .weekly(weekday: day.weekday(calendar: calendar.calendar)) }
                } label: { chipLabel(recurrenceLabel, systemImage: "repeat", selected: recurrence.isRepeating) }

                Menu {
                    Picker("Add as", selection: $destination) {
                        ForEach(Destination.allCases) { Label($0.title, systemImage: $0.systemImage).tag($0) }
                    }
                } label: { chipLabel(Text(destination.title), systemImage: destination.systemImage, selected: destination != .task) }
            }
            .padding(.horizontal, -Space.margin)

            if let limitMessage {
                Text(limitMessage)
                    .font(MiloType.caption)
                    .foregroundStyle(Palette.danger)
            } else {
                Text("Try “tomorrow”, “tonight”, “mon”, “25m”, “1h” or “every day”.")
                    .font(MiloType.caption)
                    .foregroundStyle(Palette.inkSecondary)
            }

            HStack {
                if let addedTitle {
                    Label("Added “\(addedTitle)”", systemImage: "checkmark")
                        .font(MiloType.caption)
                        .foregroundStyle(Palette.success)
                        .transition(.scale(scale: 0.8).combined(with: .opacity))
                        .id(addedPulse)
                }
                Spacer()
                Button(action: add) {
                    Text("Add").padding(.horizontal, Space.l)
                }
                .buttonStyle(InkPillButtonStyle(height: 46))
                .fixedSize()
                .disabled(parsed.title.isEmpty)
                .opacity(parsed.title.isEmpty ? 0.4 : 1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.margin)
        .padding(.top, Space.l)
        .miloFeedback(.success, trigger: addedPulse)
        .miloSheet([.medium, .large])
        .onAppear {
            if let preset = router.quickAddPreset {
                if let d = preset.day { day = d }
                if let t = preset.timeOfDay { timeOfDay = t }
                router.quickAddPreset = nil
            }
            focused = true
        }
        .sheet(isPresented: $showDatePicker) {
            VStack {
                SheetHeader(title: "Pick a day", onClose: { showDatePicker = false }, onConfirm: {
                    day = calendar.day(pickedDate)
                    showDatePicker = false
                })
                DatePicker("Day", selection: $pickedDate, in: Date()..., displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .tint(Palette.primaryB)
                Spacer()
            }
            .padding(Space.margin)
            .miloSheet([.large])
        }
    }

    private func chipLabel(_ title: Text, systemImage: String, selected: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage).font(.system(size: 13, weight: .medium))
            title.font(MiloType.chip)
        }
        .foregroundStyle(selected ? Palette.inkPillText : Palette.ink)
        .padding(.horizontal, 14)
        .frame(minHeight: 36)
        .background {
            if selected { Capsule().fill(Palette.inkPill) } else { GlassSurface(radius: 18) }
        }
    }

    private var dayLabel: Text {
        if day == today { return Text("Today") }
        if day == today.adding(days: 1, calendar: calendar.calendar) { return Text("Tomorrow") }
        return Text(day.date(in: calendar.calendar), format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    private var recurrenceLabel: Text {
        switch recurrence {
        case .none: return Text("Once")
        case .daily: return Text("Every day")
        case .weekdays: return Text("Weekdays")
        case .weekly: return Text("Weekly")
        case .custom(let days): return Text("^[\(days.count) day](inflect: true)")
        }
    }

    /// Natural language sets the chips as you type.
    private func applyParsed() {
        let p = parsed
        withAnimation(Motion.chip) {
            if let d = p.resolvedDay(today: today, calendar: calendar.calendar) { day = d }
            if let t = p.timeOfDay { timeOfDay = t }
            if let m = p.durationMinutes { duration = m }
            if let r = p.recurrence { recurrence = r }
        }
        limitMessage = nil
    }

    private func add() {
        let title = parsed.title
        guard !title.isEmpty else { return }
        switch destination {
        case .task:
            TaskRepository.add(title: title, emoji: EmojiGuess.emoji(for: title), color: EmojiGuess.color(for: title), day: day,
                               timeOfDay: timeOfDay, durationMinutes: duration, recurrence: recurrence, in: context)
        case .priority:
            let week = calendar.weekStart(containing: day)
            let key = week.storageString
            let existing = (try? context.fetch(FetchDescriptor<WeeklyPriority>(predicate: #Predicate { $0.weekStartRaw == key }))) ?? []
            guard Rollups.canAddPriority(currentCount: existing.count) else {
                limitMessage = "Five priorities is plenty for one week."
                Haptics.warning()
                return
            }
            let priority = WeeklyPriority(title: title, emoji: EmojiGuess.emoji(for: title), color: .lavender, weekStart: week, sortIndex: existing.count)
            context.insert(priority)
            MiloStore.save()
            // One thing at a time: close and ask "What can you do today?" (shown once this sheet is gone).
            router.pendingGoalSteps = GoalStepsStart(priority: priority)
            Haptics.success()
            dismiss()
            return
        case .goal:
            let month = calendar.monthStart(containing: day)
            let key = month.storageString
            let existing = (try? context.fetch(FetchDescriptor<MonthlyGoal>(predicate: #Predicate { $0.monthRaw == key }))) ?? []
            if existing.count >= Rollups.softMonthlyGoalLimit {
                limitMessage = "That's a lot for one month. Maybe pick the ones that matter most?"
            }
            let goal = MonthlyGoal(title: title, why: "", emoji: EmojiGuess.emoji(for: title), color: .butter, month: month, sortIndex: existing.count)
            context.insert(goal)
            MiloStore.save()
            if existing.count < Rollups.softMonthlyGoalLimit {
                router.pendingGoalSteps = GoalStepsStart(goal: goal)
                Haptics.success()
                dismiss()
                return
            }
        }
        withAnimation(Motion.celebrate) {
            addedTitle = title
            addedPulse += 1
        }
        text = ""
        recurrence = .none
        duration = nil
        focused = true
    }
}

/// Picks a friendly default emoji/colour from a few keywords (user can change it in the detail sheet).
enum EmojiGuess {
    private static let table: [(keys: [String], emoji: String, color: ColorKey)] = [
        (["read", "book", "chapter", "study", "notes", "exam", "homework"], "📚", .lavender),
        (["write", "essay", "draft", "journal", "blog"], "✍️", .lilac),
        (["run", "gym", "workout", "yoga", "walk", "stretch", "swim"], "🏃", .mint),
        (["call", "phone", "mum", "mom", "dad", "grandma"], "📞", .peach),
        (["email", "inbox", "reply", "slack"], "💻", .sky),
        (["water", "plants", "garden"], "🌱", .lime),
        (["clean", "tidy", "laundry", "dishes"], "🧹", .butter),
        (["buy", "shop", "groceries"], "🛒", .rose),
        (["meditate", "breathe", "rest", "nap"], "🧘", .mint),
        (["coffee", "tea", "breakfast", "lunch", "dinner", "cook"], "☕️", .peach),
    ]

    static func match(_ title: String) -> (String, ColorKey)? {
        let lower = title.lowercased()
        for row in table where row.keys.contains(where: { lower.contains($0) }) { return (row.emoji, row.color) }
        return nil
    }

    static func emoji(for title: String) -> String { match(title)?.0 ?? "✨" }
    static func color(for title: String) -> ColorKey { match(title)?.1 ?? .lavender }
}

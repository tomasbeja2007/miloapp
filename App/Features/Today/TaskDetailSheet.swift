import SwiftUI
import SwiftData
import MiloCore

/// Emoji suggestions for tasks (kept short to avoid emoji overload).
enum EmojiChoices {
    static let task = ["✨", "📚", "✍️", "💻", "🧘", "🏃", "☕️", "🥗", "🧹", "🛒", "📞", "💧", "🌱", "🎨", "🎧", "🧺", "💊", "🛏️", "🚶", "📖"]
}

struct TaskDetailSheet: View {
    @Bindable var task: TaskItem
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Query private var priorities: [WeeklyPriority]

    @State private var date = Date()
    @State private var repeatKind: RecurrenceRule.Kind = .none
    @State private var customDays: Set<Int> = []
    @State private var newSubtask = ""
    @State private var confirmDelete = false
    @FocusState private var subtaskFocused: Bool

    init(task: TaskItem) {
        _task = Bindable(task)
        let week = AppSettings.shared.calendar.weekStart(containing: task.day).storageString
        _priorities = Query(filter: #Predicate<WeeklyPriority> { $0.weekStartRaw == week }, sort: \WeeklyPriority.sortIndex)
    }

    private var calendar: MiloCalendar { settings.calendar }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.l) {
                    SheetHeader(title: "Edit task", onClose: { close() }, confirmLabel: "Save", onConfirm: { close() })
                    titleBlock
                    colorRow
                    emojiRow
                    options
                    subtasks
                    notes
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Text("Delete task")
                    }
                    .buttonStyle(GhostButtonStyle(color: Palette.danger))
                }
                .padding(.horizontal, Space.margin)
                .padding(.bottom, 120)
            }
            .scrollDismissesKeyboard(.interactively)

            Button {
                close()
                router.openFocus(taskID: task.id, minutes: task.durationMinutes)
            } label: {
                Label("Start focus", systemImage: "play.fill")
            }
            .buttonStyle(GlowButtonStyle())
            .padding(.horizontal, Space.margin)
            .padding(.bottom, Space.m)
        }
        .background(OrbGlowBackground())
        .miloSheet([.large])
        .onAppear {
            date = task.day.date(in: calendar.calendar)
            let rule: RecurrenceRule = task.series?.rule ?? RecurrenceRule.none
            repeatKind = rule.kind
            customDays = rule.weekdaySet ?? []
        }
        .onChange(of: date) { _, newDate in
            let day = calendar.day(newDate)
            if day != task.day { TaskRepository.move(task, to: day) }
        }
        .confirmationDialog("Delete this task?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                dismiss()
                TaskRepository.delete(task, in: context)
            }
            if let series = task.series {
                Button("Delete this and future repeats", role: .destructive) {
                    dismiss()
                    TaskRepository.endSeries(series, from: task.day, calendar: calendar.calendar, in: context)
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func close() {
        applyRepeat()
        MiloStore.save()
        // Title or duration may have changed: the reminder text follows.
        NotificationService.shared.syncTaskReminders()
        dismiss()
    }

    private var timeBinding: Binding<Date> {
        Binding(get: { task.scheduledTime ?? Date() },
                set: { TaskRepository.setScheduledTime(task, $0, calendar: calendar.calendar) })
    }

    /// Picking a section that doesn't match the set time clears the time (they never disagree).
    private func setTimeOfDay(_ part: TimeOfDay) {
        task.timeOfDay = part
        if let time = task.scheduledTime, TimeSlots.section(for: time, calendar: calendar.calendar) != part {
            TaskRepository.setScheduledTime(task, nil, calendar: calendar.calendar)
        }
    }

    // MARK: Sections

    private var titleBlock: some View {
        HStack(spacing: Space.m) {
            TaskSymbolView(symbol: task.emoji, color: task.color, size: 64)
            TextField("Task name", text: $task.title, axis: .vertical)
                .font(MiloType.serif(30, relativeTo: .title))
                .foregroundStyle(Palette.ink)
                .lineLimit(1...3)
        }
    }

    private var colorRow: some View {
        HStack(spacing: Space.xs) {
            ForEach(ColorKey.allCases) { key in
                Button {
                    withAnimation(Motion.chip) { task.color = key }
                    Haptics.selection()
                } label: {
                    Circle()
                        .fill(key.background)
                        .overlay(Circle().strokeBorder(Palette.hairline, lineWidth: 1))
                        .frame(width: 30, height: 30)
                        .padding(3)
                        .overlay {
                            if task.color == key { Circle().strokeBorder(Palette.ink, lineWidth: 1.5) }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(key.accessibilityName))
                .accessibilityAddTraits(task.color == key ? .isSelected : [])
            }
        }
    }

    private var emojiRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Space.xs) {
                ForEach(EmojiChoices.task, id: \.self) { e in
                    Button {
                        task.emoji = e
                        Haptics.selection()
                    } label: {
                        Text(e)
                            .font(.system(size: 22))
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(task.emoji == e ? task.color.background : Palette.chipFill))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Space.margin)
        }
        .padding(.horizontal, -Space.margin)
        .scrollClipDisabled()
    }

    private var options: some View {
        OptionGroup {
            OptionRow(title: "Date", systemImage: "calendar", color: .sky) {
                DatePicker("Date", selection: $date, displayedComponents: .date)
                    .labelsHidden()
                    .tint(Palette.primaryB)
            }
            OptionRow(title: "Time of day", systemImage: "sun.max", color: .butter) {
                Menu {
                    Picker("Time of day", selection: Binding(get: { task.timeOfDay }, set: { setTimeOfDay($0) })) {
                        ForEach(TimeOfDay.allCases) { Label($0.title, systemImage: $0.systemImage).tag($0) }
                    }
                } label: { ValueCapsule(text: Text(task.timeOfDay.title)) }
            }
            OptionRow(title: "Time", systemImage: "alarm", color: .peach,
                      subtitle: task.isLinked && task.scheduledTime == nil ? "Recommended for goal tasks" : nil) {
                if task.scheduledTime != nil {
                    HStack(spacing: 4) {
                        DatePicker("Time", selection: timeBinding, displayedComponents: .hourAndMinute)
                            .labelsHidden()
                            .tint(Palette.primaryB)
                        Button {
                            TaskRepository.setScheduledTime(task, nil, calendar: calendar.calendar)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 17, weight: .medium))
                                .foregroundStyle(Palette.inkTertiary)
                                .frame(width: 32, height: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Clear time"))
                    }
                } else {
                    Button {
                        let time = TimeSlots.defaultTime(for: task.timeOfDay, on: task.day, now: Date(), calendar: calendar.calendar)
                        TaskRepository.setScheduledTime(task, time, calendar: calendar.calendar)
                        Task { await NotificationService.shared.requestAuthorizationIfNeeded() }
                    } label: { ValueCapsule(text: Text("Add a time")) }
                    .buttonStyle(.plain)
                }
            }
            OptionRow(title: "Duration", systemImage: "clock", color: .mint) {
                Menu {
                    Button("None") { task.durationMinutes = nil }
                    ForEach([5, 10, 15, 20, 25, 30, 45, 60, 90, 120], id: \.self) { m in
                        Button(DurationText.short(minutes: m)) { task.durationMinutes = m }
                    }
                } label: {
                    ValueCapsule(text: task.durationMinutes.map { Text(verbatim: DurationText.short(minutes: $0)) } ?? Text("None"))
                }
            }
            OptionRow(title: "Repeat", systemImage: "repeat", color: .lilac) {
                Menu {
                    Picker("Repeat", selection: $repeatKind) {
                        Text("Never").tag(RecurrenceRule.Kind.none)
                        Text("Every day").tag(RecurrenceRule.Kind.daily)
                        Text("Weekdays").tag(RecurrenceRule.Kind.weekdays)
                        Text("Every week").tag(RecurrenceRule.Kind.weekly)
                        Text("Custom days").tag(RecurrenceRule.Kind.custom)
                    }
                } label: { ValueCapsule(text: repeatLabel) }
            }
            if repeatKind == .custom {
                WeekdayToggles(selected: $customDays, calendar: calendar)
                    .padding(.horizontal, Space.m)
                    .padding(.vertical, Space.s)
            }
            OptionRow(title: "Weekly priority", systemImage: "sparkles", color: .lavender) {
                Menu {
                    Button("None") { task.priority = nil }
                    ForEach(priorities) { p in
                        Button(p.emoji + " " + p.title) { task.priority = p }
                    }
                } label: {
                    ValueCapsule(text: task.priority.map { Text(verbatim: $0.title) } ?? Text("None"))
                }
            }
        }
    }

    private var repeatLabel: Text {
        switch repeatKind {
        case .none: return Text("Never")
        case .daily: return Text("Every day")
        case .weekdays: return Text("Weekdays")
        case .weekly: return Text("Weekly")
        case .custom: return Text("^[\(customDays.count) day](inflect: true)")
        }
    }

    private var subtasks: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text("Steps · \(task.subtasks.filter(\.isDone).count)/\(task.subtasks.count)")
                .microStyle()
                .foregroundStyle(Palette.inkSecondary)
                .padding(.leading, Space.xxs)
            VStack(spacing: 0) {
                ForEach(task.sortedSubtasks) { sub in
                    HStack(spacing: Space.s) {
                        Button {
                            withAnimation(Motion.check) { sub.isDone.toggle() }
                            Haptics.selection()
                        } label: { RoundCheck(isDone: sub.isDone, size: 22).frame(width: 44, height: 44) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(sub.isDone ? "Mark step as not done" : "Mark step as done"))
                        TextField("Step", text: Binding(get: { sub.title }, set: { sub.title = $0 }))
                            .font(MiloType.body)
                            .strikethrough(sub.isDone)
                            .foregroundStyle(sub.isDone ? Palette.inkTertiary : Palette.ink)
                        Button {
                            withAnimation(Motion.screen) {
                                task.subtasks.removeAll { $0.id == sub.id }
                                context.delete(sub)
                            }
                        } label: {
                            Image(systemName: "minus.circle")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(Palette.inkTertiary)
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Remove step"))
                    }
                    .padding(.horizontal, Space.xs)
                    Rectangle().fill(Palette.hairline).frame(height: 1).padding(.leading, 56)
                }
                HStack(spacing: Space.s) {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Palette.inkTertiary)
                        .frame(width: 44, height: 44)
                    TextField("Add a step", text: $newSubtask)
                        .font(MiloType.body)
                        .focused($subtaskFocused)
                        .submitLabel(.next)
                        .onSubmit(addSubtask)
                }
                .padding(.horizontal, Space.xs)
            }
            .glassBackground()
        }
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text("Notes").microStyle().foregroundStyle(Palette.inkSecondary).padding(.leading, Space.xxs)
            TextField("Anything to remember…", text: $task.notes, axis: .vertical)
                .font(MiloType.callout)
                .lineLimit(3...8)
                .padding(Space.m)
                .glassBackground()
        }
    }

    // MARK: Actions

    private func addSubtask() {
        let title = newSubtask.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        let sub = Subtask(title: title, sortIndex: (task.subtasks.map(\.sortIndex).max() ?? 0) + 1)
        context.insert(sub)
        withAnimation(Motion.screen) { sub.task = task }
        newSubtask = ""
        subtaskFocused = true
    }

    private func applyRepeat() {
        let weekday = task.day.weekday(calendar: calendar.calendar)
        let rule: RecurrenceRule
        switch repeatKind {
        case .none: rule = .none
        case .daily: rule = .daily
        case .weekdays: rule = .weekdays
        case .weekly: rule = .weekly(weekday: weekday)
        case .custom: rule = customDays.isEmpty ? .none : RecurrenceRule(storageString: RecurrenceRule.custom(weekdays: customDays).storageString)
        }
        if let series = task.series {
            if rule.isRepeating {
                series.rule = rule
                series.title = task.title
                series.emoji = task.emoji
                series.colorRaw = task.colorRaw
                series.durationMinutes = task.durationMinutes
                series.timeOfDayRaw = task.timeOfDayRaw
            } else {
                TaskRepository.endSeries(series, from: task.day.adding(days: 1, calendar: calendar.calendar), calendar: calendar.calendar, in: context)
            }
        } else if rule.isRepeating {
            let series = TaskSeries(title: task.title, emoji: task.emoji, color: task.color, durationMinutes: task.durationMinutes,
                                    timeOfDay: task.timeOfDay, rule: rule, anchor: task.day)
            context.insert(series)
            task.series = series
        }
    }
}

/// Circular weekday toggles ordered from the user's first weekday.
struct WeekdayToggles: View {
    @Binding var selected: Set<Int>
    var calendar: MiloCalendar

    var body: some View {
        HStack(spacing: 6) {
            ForEach(calendar.orderedWeekdays, id: \.self) { wd in
                let on = selected.contains(wd)
                Button {
                    withAnimation(Motion.chip) {
                        if on { selected.remove(wd) } else { selected.insert(wd) }
                    }
                    Haptics.selection()
                } label: {
                    Text(verbatim: String(calendar.calendar.veryShortStandaloneWeekdaySymbols[wd - 1]))
                        .font(MiloType.chip)
                        .foregroundStyle(on ? Color.white : Palette.ink)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(on ? Palette.primaryB : Palette.chipFill))
                        .overlay(Circle().strokeBorder(Palette.glassStroke, lineWidth: on ? 0 : 1))
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(Text(verbatim: calendar.calendar.standaloneWeekdaySymbols[wd - 1]))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

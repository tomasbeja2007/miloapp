import SwiftUI
import SwiftData
import MiloCore

/// What the follow-up starts from: a new goal (→ one step this week → today) or a new priority (→ today).
struct GoalStepsStart: Identifiable {
    let id = UUID()
    var goal: MonthlyGoal?
    var priority: WeeklyPriority?
}

/// Short follow-up after adding a goal or a priority, in the weekly review's style:
/// "What's one step this week?" → "What can you do today?" → "When will you do it?". Every step can be skipped.
struct GoalStepsFlow: View {
    let start: GoalStepsStart

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings

    private enum Step { case priority, task, when }

    @State private var step: Step
    @State private var priority: WeeklyPriority?
    @State private var priorityTitle = ""
    @State private var taskTitle = ""
    @State private var duration = LinkedTaskDefaults.defaultDuration
    /// Late in the evening "today" is nearly over, so tomorrow is offered first.
    @State private var forTomorrow: Bool
    @State private var time = Date()
    @State private var limitReached = false
    @FocusState private var fieldFocused: Bool

    init(start: GoalStepsStart) {
        self.start = start
        _step = State(initialValue: start.priority == nil ? .priority : .task)
        _priority = State(initialValue: start.priority)
        _forTomorrow = State(initialValue: Calendar.current.component(.hour, from: Date()) >= 21)
    }

    private var calendar: MiloCalendar { settings.calendar }
    private var today: DayKey { calendar.day(Date()) }
    private var taskDay: DayKey { forTomorrow ? today.adding(days: 1, calendar: calendar.calendar) : today }
    private var steps: [Step] { start.priority == nil ? [.priority, .task, .when] : [.task, .when] }
    private var stepIndex: Int { steps.firstIndex(of: step) ?? 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            HStack {
                Button(step == .when ? "No time" : "Skip") { skip() }
                    .buttonStyle(GhostButtonStyle())
                    .fixedSize()
                Spacer()
                StepDots(count: steps.count, current: stepIndex)
            }
            MiloView(mood: step == .when ? .happy : .curious, size: 84)
            Group {
                switch step {
                case .priority: priorityStep
                case .task: taskStep
                case .when: whenStep
                }
            }
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
            Spacer(minLength: 0)
            Button { advance() } label: { primaryTitle }
                .buttonStyle(InkPillButtonStyle())
        }
        .padding(Space.margin)
        .background(OrbGlowBackground())
        .miloSheet([.large])
        .onAppear { fieldFocused = true }
    }

    private var primaryTitle: Text {
        guard step == .when else { return Text("Continue") }
        return forTomorrow ? Text("Add to tomorrow") : Text("Add to Today")
    }

    // MARK: Steps

    private var priorityStep: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Text("What's one step this week?")
                .font(MiloType.displayL)
                .foregroundStyle(Palette.ink)
            if let goal = start.goal {
                Text("Toward “\(goal.title)”. Small is good.")
                    .font(MiloType.callout)
                    .foregroundStyle(Palette.inkSecondary)
            }
            field("One small step…", text: $priorityTitle)
            if limitReached {
                Text("Five priorities is plenty for one week.")
                    .font(MiloType.caption)
                    .foregroundStyle(Palette.danger)
            }
        }
    }

    private var taskStep: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Text(forTomorrow ? "What can you do tomorrow?" : "What can you do today?")
                .font(MiloType.displayL)
                .foregroundStyle(Palette.ink)
                .contentTransition(.opacity)
            if let priority {
                Text("One piece of “\(priority.title)”.")
                    .font(MiloType.callout)
                    .foregroundStyle(Palette.inkSecondary)
            }
            field("Just one thing…", text: $taskTitle)
            HStack(spacing: Space.xs) {
                ForEach(LinkedTaskDefaults.durations, id: \.self) { m in
                    Chip(title: Text(verbatim: DurationText.short(minutes: m)), isSelected: duration == m) {
                        withAnimation(Motion.chip) { duration = m }
                    }
                }
                Spacer(minLength: Space.xs)
                Chip(title: Text("Today"), isSelected: !forTomorrow) { withAnimation(Motion.chip) { forTomorrow = false } }
                Chip(title: Text("Tomorrow"), isSelected: forTomorrow) { withAnimation(Motion.chip) { forTomorrow = true } }
            }
        }
    }

    private var whenStep: some View {
        let part = TimeSlots.section(for: time, calendar: calendar.calendar)
        return VStack(alignment: .leading, spacing: Space.m) {
            Text("When will you do it?")
                .font(MiloType.displayL)
                .foregroundStyle(Palette.ink)
            Text("Milo will nudge you then, with the timer ready.")
                .font(MiloType.callout)
                .foregroundStyle(Palette.inkSecondary)
            DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                .datePickerStyle(.wheel)
                .labelsHidden()
                .frame(maxWidth: .infinity)
                .padding(Space.s)
                .glassBackground()
            Label { Text(part.title) } icon: { Image(systemName: part.systemImage) }
                .font(MiloType.caption)
                .foregroundStyle(Palette.inkSecondary)
        }
    }

    private func field(_ placeholder: LocalizedStringKey, text: Binding<String>) -> some View {
        TextField(placeholder, text: text, axis: .vertical)
            .font(MiloType.serif(26, relativeTo: .title2))
            .foregroundStyle(Palette.ink)
            .lineLimit(1...3)
            .focused($fieldFocused)
            .submitLabel(.next)
            .onSubmit(advance)
            .padding(Space.m)
            .frame(minHeight: 80, alignment: .topLeading)
            .glassBackground()
    }

    // MARK: Actions

    private func advance() {
        switch step {
        case .priority:
            let title = priorityTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { dismiss(); return }
            guard createPriority(title) else { return }
            go(to: .task)
        case .task:
            guard !taskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { dismiss(); return }
            let part = forTomorrow ? TimeOfDay.morning : TimeOfDay.bucket(forHour: calendar.calendar.component(.hour, from: Date()))
            time = TimeSlots.defaultTime(for: part, on: taskDay, now: Date(), calendar: calendar.calendar)
            go(to: .when)
        case .when:
            createTask(at: time)
            Task { await NotificationService.shared.requestAuthorizationIfNeeded() }
            finish()
        }
    }

    /// Skip ends the flow here (a task needs a priority to link to; "No time" still adds the task).
    private func skip() {
        if step == .when {
            createTask(at: nil)
            finish()
        } else {
            dismiss()
        }
    }

    private func go(to next: Step) {
        withAnimation(Motion.screen) { step = next }
        fieldFocused = next != .when
    }

    private func finish() {
        Haptics.success()
        dismiss()
    }

    private func createPriority(_ title: String) -> Bool {
        let week = calendar.weekStart(containing: today)
        let key = week.storageString
        let count = (try? context.fetchCount(FetchDescriptor<WeeklyPriority>(predicate: #Predicate { $0.weekStartRaw == key }))) ?? 0
        guard Rollups.canAddPriority(currentCount: count) else {
            withAnimation(Motion.screen) { limitReached = true }
            Haptics.warning()
            return false
        }
        let guess = EmojiGuess.match(title)
        let p = WeeklyPriority(title: title, emoji: guess?.0 ?? start.goal?.emoji ?? "✨", color: guess?.1 ?? .lavender,
                               weekStart: week, sortIndex: count)
        p.goal = start.goal
        context.insert(p)
        MiloStore.save()
        priority = p
        return true
    }

    private func createTask(at time: Date?) {
        let title = taskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        let cal = calendar.calendar
        let scheduled = time.map { TimeSlots.move($0, to: taskDay, calendar: cal) }
        TaskRepository.add(title: title, emoji: EmojiGuess.emoji(for: title), color: priority?.color ?? EmojiGuess.color(for: title),
                           day: taskDay, timeOfDay: scheduled.map { TimeSlots.section(for: $0, calendar: cal) } ?? .anytime,
                           durationMinutes: duration, priority: priority, scheduledTime: scheduled, in: context)
    }
}

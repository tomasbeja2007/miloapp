import SwiftUI
import SwiftData
import MiloCore

extension TimeOfDay {
    var title: LocalizedStringKey {
        switch self {
        case .anytime: return "Anytime"
        case .morning: return "Morning"
        case .afternoon: return "Afternoon"
        case .evening: return "Evening"
        }
    }

    var systemImage: String {
        switch self {
        case .anytime: return "infinity"
        case .morning: return "sunrise"
        case .afternoon: return "sun.max"
        case .evening: return "moon.stars"
        }
    }

    var color: ColorKey {
        switch self {
        case .anytime: return .lavender
        case .morning: return .peach
        case .afternoon: return .butter
        case .evening: return .lilac
        }
    }

    var addPrompt: LocalizedStringKey {
        switch self {
        case .anytime: return "Anytime today works"
        case .morning: return "Add to your morning"
        case .afternoon: return "Add to your afternoon"
        case .evening: return "Add to your evening"
        }
    }

    var doneLine: LocalizedStringKey {
        switch self {
        case .anytime: return "That's the list done. Lovely."
        case .morning: return "Morning done. Nicely paced."
        case .afternoon: return "Afternoon, handled."
        case .evening: return "Evening done. Time to rest."
        }
    }
}

struct TodayView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context

    @State private var selectedDay: DayKey = AppSettings.shared.calendar.day(Date())
    @State private var showMonthPicker = false
    @State private var editingTask: TaskItem?
    @State private var carryOver: [TaskItem] = []
    @State private var slipped: [TaskItem] = []
    @State private var confetti = 0
    @State private var toast: LocalizedStringKey?
    @State private var streak = 0
    @State private var daysWithTasks: Set<DayKey> = []

    private var calendar: MiloCalendar { settings.calendar }
    private var today: DayKey { calendar.day(Date()) }

    var body: some View {
        ZStack(alignment: .bottom) {
            OrbGlowBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: Space.m) {
                    header
                    WeekStrip(selected: $selectedDay, today: today, calendar: calendar, daysWithTasks: daysWithTasks)
                        .padding(.horizontal, -6)
                    if selectedDay == today {
                        TodayTop()
                            .padding(.horizontal, -Space.margin)
                    }
                    // One prompt about yesterday at a time: goal tasks first, then everything else.
                    if selectedDay == today, let task = slipped.first {
                        MissedDayCard(title: task.title, move: { rescue(task, shrink: false) },
                                      shrink: { rescue(task, shrink: true) }, drop: { dropSlipped(task) })
                            .id(task.id)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    } else if !carryOver.isEmpty, selectedDay == today {
                        CarryOverCard(count: carryOver.count, bring: bringCarryOver, letGo: letGoCarryOver)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    DayTaskList(day: selectedDay, calendar: calendar, showsSummary: selectedDay != today,
                                onEdit: { editingTask = $0 }, onGroupFinished: groupFinished)
                        .id(selectedDay)
                }
                .padding(.horizontal, Space.margin)
                .padding(.top, Space.xs)
                .padding(.bottom, Space.tabBarClearance)
            }
            .scrollIndicators(.hidden)

            ConfettiView(trigger: confetti)
                .ignoresSafeArea()

            if let toast {
                CheerToast(text: toast)
                    .padding(.bottom, Space.tabBarClearance)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(item: $editingTask) { task in
            TaskDetailSheet(task: task)
        }
        .sheet(isPresented: $showMonthPicker) {
            MonthPickerSheet(selected: $selectedDay, calendar: calendar)
        }
        .onAppear(perform: load)
        .onChange(of: selectedDay) { _, day in
            TaskRepository.materialize(day: day, calendar: calendar.calendar, in: context)
            loadDots()
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(spacing: Space.xs) {
                if streak > 0 {
                    HStack(spacing: 5) {
                        Image(systemName: "flame.fill").foregroundStyle(Palette.streakFlame)
                        Text(verbatim: "\(streak)").font(MiloType.count).foregroundStyle(Palette.ink)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .glassBackground(radius: 17)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(Text("\(streak) day streak"))
                }
                Spacer()
                Menu {
                    Button { router.showWeeklyReview = true } label: { Label("Weekly review", systemImage: "sparkles") }
                    Button { selectedDay = today } label: { Label("Jump to today", systemImage: "arrow.uturn.backward") }
                    Button { router.tab = .focus } label: { Label("Blocks", systemImage: "shield") }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(Palette.ink)
                        .frame(width: 44, height: 44)
                        .glassBackground(radius: 22)
                }
                .accessibilityLabel(Text("More"))
                CircleIconButton(systemImage: "plus", filled: true, label: "Add a task") {
                    router.quickAdd(day: selectedDay)
                }
            }
            HStack(alignment: .lastTextBaseline) {
                Text(selectedDay.date(in: calendar.calendar), format: .dateTime.weekday(.wide))
                    .font(MiloType.displayXL)
                    .tracking(-0.5)
                    .foregroundStyle(Palette.ink)
                    .contentTransition(.opacity)
                Spacer()
                Button { showMonthPicker = true } label: {
                    HStack(spacing: 3) {
                        Text(selectedDay.date(in: calendar.calendar), format: .dateTime.month(.abbreviated).year())
                            .textCase(.uppercase)
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                    }
                    .font(MiloType.micro)
                    .tracking(0.8)
                    .foregroundStyle(Palette.inkSecondary)
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Choose a day"))
            }
            if selectedDay != today {
                Text(selectedDay > today ? "Planning ahead" : "Looking back")
                    .font(MiloType.caption)
                    .foregroundStyle(Palette.inkSecondary)
                    .padding(.top, -Space.xs)
            }
        }
    }

    // MARK: Carry-over

    private func load() {
        TaskRepository.materialize(day: selectedDay, calendar: calendar.calendar, in: context)
        streak = StatsService.quick(context: context, calendar: calendar).streak
        loadDots()
        let candidates = TaskRepository.carryOverCandidates(today: today, calendar: calendar.calendar, in: context)
        let last = DayKey(storageString: settings.lastCarryOverPrompt)
        carryOver = CarryOver.shouldPrompt(candidateCount: candidates.count, lastPromptDay: last, today: today) ? candidates : []
        slipped = TaskRepository.slippedLinkedTasks(today: today, calendar: calendar.calendar, in: context)
    }

    // MARK: Saving a missed day

    /// Move (same time slot) or shrink to 10 minutes. Either holds yesterday for the streak today,
    /// and keeps it for good once the task is done. Rescuing a day unlocks Comeback.
    private func rescue(_ task: TaskItem, shrink: Bool) {
        let yesterday = task.day
        withAnimation(Motion.screen) {
            if shrink { task.durationMinutes = LinkedTaskDefaults.smallStepMinutes }
            TaskRepository.move(task, to: today)
            slipped.removeAll { $0.id == task.id }
        }
        settings.streakHolds[yesterday.storageString] = task.id.uuidString
        if !settings.rescuedADay { settings.rescuedADay = true }
        MilestoneService.shared.evaluate()
        streak = StatsService.quick(context: context, calendar: calendar).streak
        Haptics.success()
        showToast("On today's list. Finish it to keep your streak.")
    }

    private func dropSlipped(_ task: TaskItem) {
        withAnimation(Motion.screen) {
            task.carryOverDismissed = true
            slipped.removeAll { $0.id == task.id }
        }
        MiloStore.save()
    }

    private func showToast(_ text: LocalizedStringKey) {
        withAnimation(Motion.celebrate) { toast = text }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.6))
            withAnimation(Motion.screen) { toast = nil }
        }
    }

    private func loadDots() {
        let week = calendar.weekDays(containing: selectedDay)
        let tasks = TaskRepository.tasks(from: week.first ?? selectedDay, through: week.last ?? selectedDay, in: context)
        daysWithTasks = Set(tasks.compactMap { DayKey(storageString: $0.dayRaw) })
    }

    private func bringCarryOver() {
        withAnimation(Motion.screen) {
            for task in carryOver { TaskRepository.move(task, to: today) }
            carryOver = []
        }
        settings.lastCarryOverPrompt = today.storageString
        Haptics.success()
    }

    private func letGoCarryOver() {
        withAnimation(Motion.screen) {
            for task in carryOver { task.carryOverDismissed = true }
            carryOver = []
        }
        MiloStore.save()
        settings.lastCarryOverPrompt = today.storageString
    }

    // MARK: Celebration

    private func groupFinished(_ part: TimeOfDay, allDone: Bool) {
        confetti += 1
        Haptics.success()
        MilestoneService.shared.evaluate()
        streak = StatsService.quick(context: context, calendar: calendar).streak
        withAnimation(Motion.celebrate) {
            toast = allDone ? "Everything's done. Go enjoy the rest of today." : part.doneLine
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.6))
            withAnimation(Motion.screen) { toast = nil }
        }
    }
}

// MARK: - Day list (dynamic query per day)

struct DayTaskList: View {
    let day: DayKey
    let calendar: MiloCalendar
    /// On today Milo's line already says "All done" / "What's one thing?", so the list doesn't repeat it.
    var showsSummary: Bool = true
    var onEdit: (TaskItem) -> Void
    var onGroupFinished: (TimeOfDay, Bool) -> Void

    @Query private var tasks: [TaskItem]
    @Query private var priorities: [WeeklyPriority]
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @State private var collapsed: Set<TimeOfDay> = []
    @State private var rescheduling: TaskItem?

    init(day: DayKey, calendar: MiloCalendar, showsSummary: Bool = true,
         onEdit: @escaping (TaskItem) -> Void, onGroupFinished: @escaping (TimeOfDay, Bool) -> Void) {
        self.day = day
        self.calendar = calendar
        self.showsSummary = showsSummary
        self.onEdit = onEdit
        self.onGroupFinished = onGroupFinished
        let key = day.storageString
        _tasks = Query(filter: #Predicate<TaskItem> { $0.dayRaw == key }, sort: \TaskItem.sortIndex)
        let week = calendar.weekStart(containing: day).storageString
        _priorities = Query(filter: #Predicate<WeeklyPriority> { $0.weekStartRaw == week }, sort: \WeeklyPriority.sortIndex)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            if !showsSummary {
                EmptyView()
            } else if tasks.isEmpty {
                EmptyState(milo: .curious, title: "A clear day.",
                           message: "What's one thing that would make it count?",
                           actionTitle: "Add one thing") { router.quickAdd(day: day) }
                    .glassBackground()
            } else if tasks.allSatisfy(\.isDone) {
                HStack(spacing: Space.s) {
                    MiloView(mood: .happy, size: 56)
                    Text("Everything's done. Go enjoy the rest of today.")
                        .font(MiloType.callout)
                        .foregroundStyle(Palette.ink)
                }
                .padding(Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassBackground()
            }
            ForEach(TimeOfDay.allCases) { part in
                section(part)
            }
        }
        .sheet(item: $rescheduling) { task in
            RescheduleSheet(task: task, calendar: calendar)
        }
    }

    private func items(_ part: TimeOfDay) -> [TaskItem] {
        tasks.filter { $0.timeOfDay == part }
    }

    @ViewBuilder
    private func section(_ part: TimeOfDay) -> some View {
        let list = items(part)
        // Empty Afternoon/Evening groups stay compact; Anytime + Morning always show their add rows.
        if !list.isEmpty || part == .anytime || part == .morning {
            VStack(alignment: .leading, spacing: Space.xs) {
                SectionHeaderPill(title: part.title, systemImage: part.systemImage, count: list.count, color: part.color,
                                  collapsed: collapsed.contains(part),
                                  onToggle: { withAnimation(Motion.screen) { collapsed.formSymmetricDifference([part]) } },
                                  onAdd: { router.quickAdd(day: day, timeOfDay: part) })
                if !collapsed.contains(part) {
                    ForEach(list) { task in
                        row(task, part: part)
                            .transition(.asymmetric(insertion: .scale(scale: 0.96).combined(with: .opacity), removal: .opacity))
                    }
                    DashedAddRow(title: part.addPrompt) { router.quickAdd(day: day, timeOfDay: part) }
                }
            }
            .animation(Motion.screen, value: list.map(\.id))
        } else {
            DashedAddRow(title: part.addPrompt) { router.quickAdd(day: day, timeOfDay: part) }
        }
    }

    private func row(_ task: TaskItem, part: TimeOfDay) -> some View {
        TaskRow(title: task.title, symbol: task.emoji, color: task.color, durationMinutes: task.durationMinutes, isDone: task.isDone,
                subtasks: task.sortedSubtasks.map { SubtaskRowModel(id: $0.id, title: $0.title, isDone: $0.isDone) },
                caption: task.priority?.title,
                scheduledTime: task.scheduledTime,
                onToggle: { toggle(task, part: part) },
                onToggleSubtask: { id in
                    if let sub = task.subtasks.first(where: { $0.id == id }) {
                        withAnimation(Motion.check) { sub.isDone.toggle() }
                        MiloStore.save()
                    }
                },
                onTap: { onEdit(task) },
                onPlay: (task.isDone || task.durationMinutes == nil) ? nil : {
                    router.openFocus(taskID: task.id, minutes: task.durationMinutes)
                })
        .contextMenu {
            Button { router.openFocus(taskID: task.id, minutes: task.durationMinutes) } label: { Label("Start focus on this", systemImage: "timer") }
            Button { rescheduling = task } label: { Label("Reschedule…", systemImage: "calendar") }
            Button {
                withAnimation(Motion.screen) { TaskRepository.move(task, to: day.adding(days: 1, calendar: calendar.calendar)) }
            } label: { Label("Move to tomorrow", systemImage: "arrow.right") }
            Button { TaskRepository.duplicate(task, in: context) } label: { Label("Make a copy", systemImage: "plus.square.on.square") }
            Menu {
                if priorities.isEmpty {
                    Text("No priorities this week yet")
                }
                ForEach(priorities) { p in
                    Button {
                        task.priority = (task.priority?.id == p.id) ? nil : p
                        MiloStore.save()
                    } label: {
                        if task.priority?.id == p.id {
                            Label(p.title, systemImage: "checkmark")
                        } else {
                            Text(verbatim: "\(p.emoji) \(p.title)")
                        }
                    }
                }
            } label: { Label("Link to weekly priority", systemImage: "sparkles") }
            Button { onEdit(task) } label: { Label("Edit", systemImage: "pencil") }
            Divider()
            Button(role: .destructive) {
                withAnimation(Motion.screen) { TaskRepository.delete(task, in: context) }
            } label: { Label("Delete", systemImage: "trash") }
        }
    }

    private func toggle(_ task: TaskItem, part: TimeOfDay) {
        let done = !task.isDone
        withAnimation(Motion.check) {
            task.isDone = done
            task.completedAt = done ? Date() : nil
        }
        try? context.save()
        let groupDone = done && items(part).allSatisfy(\.isDone)
        let allDone = done && tasks.allSatisfy(\.isDone)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            withAnimation(.smooth(duration: 0.45)) {
                task.sortIndex = Date().timeIntervalSince1970 + (done ? 1_000_000_000 : 0)
            }
            MiloStore.save()
            NotificationService.shared.syncTaskReminders()
            if groupDone {
                onGroupFinished(part, allDone)
            } else if done {
                // Any single check can unlock a gem (e.g. First Step), not just finishing a group.
                MilestoneService.shared.evaluate()
            }
        }
    }
}

// MARK: - Small pieces

struct CheerToast: View {
    var text: LocalizedStringKey

    var body: some View {
        HStack(spacing: Space.s) {
            MiloView(mood: .cheering, size: 48)
            Text(text)
                .font(MiloType.callout.weight(.medium))
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Space.m)
        .padding(.vertical, Space.s)
        .glassBackground(radius: Radius.card)
        .padding(.horizontal, Space.margin)
        .accessibilityElement(children: .combine)
    }
}

struct CarryOverCard: View {
    var count: Int
    var bring: () -> Void
    var letGo: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(spacing: Space.s) {
                MiloView(mood: .curious, size: 44)
                Text("^[\(count) thing](inflect: true) from yesterday. Bring them along?")
                    .font(MiloType.body)
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: Space.xs) {
                Button("Bring them", action: bring)
                    .buttonStyle(InkPillButtonStyle(height: 44))
                Button("Let them go", action: letGo)
                    .buttonStyle(GhostButtonStyle())
            }
        }
        .padding(Space.m)
        .glassBackground()
    }
}

struct MonthPickerSheet: View {
    @Binding var selected: DayKey
    var calendar: MiloCalendar
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()

    var body: some View {
        VStack(spacing: Space.m) {
            SheetHeader(title: "Pick a day", onClose: { dismiss() }, onConfirm: {
                selected = calendar.day(date)
                dismiss()
            })
            DatePicker("Day", selection: $date, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .tint(Palette.primaryB)
                .labelsHidden()
                .padding(Space.s)
                .glassBackground()
            Spacer(minLength: 0)
        }
        .padding(Space.margin)
        .environment(\.calendar, calendar.calendar)
        .onAppear { date = selected.date(in: calendar.calendar) }
        .miloSheet([.large])
    }
}

struct RescheduleSheet: View {
    let task: TaskItem
    var calendar: MiloCalendar
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()

    var body: some View {
        VStack(spacing: Space.m) {
            SheetHeader(title: "Reschedule", onClose: { dismiss() }, onConfirm: {
                TaskRepository.move(task, to: calendar.day(date))
                dismiss()
            })
            Text(task.title)
                .font(MiloType.body)
                .foregroundStyle(Palette.inkSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            DatePicker("Day", selection: $date, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .tint(Palette.primaryB)
                .labelsHidden()
                .padding(Space.s)
                .glassBackground()
            Spacer(minLength: 0)
        }
        .padding(Space.margin)
        .environment(\.calendar, calendar.calendar)
        .onAppear { date = task.day.date(in: calendar.calendar) }
        .miloSheet([.large])
    }
}

#if DEBUG
import SwiftUI
import SwiftData
import MiloCore

/// Realistic seed data so screenshots look alive. DEBUG only.
enum SeedData {
    static func wipe(context: ModelContext) {
        try? context.delete(model: Subtask.self)
        try? context.delete(model: TaskItem.self)
        try? context.delete(model: TaskSeries.self)
        try? context.delete(model: WeeklyPriority.self)
        try? context.delete(model: MonthlyGoal.self)
        try? context.delete(model: FocusSession.self)
        try? context.delete(model: BlockSchedule.self)
        try? context.delete(model: MilestoneUnlock.self)
        try? context.delete(model: FocusMode.self)
        try? context.save()
    }

    static func reseed(context: ModelContext) {
        wipe(context: context)
        let cal = AppSettings.shared.calendar
        let today = cal.day(Date())
        let week = cal.weekStart(containing: today)
        let month = cal.monthStart(containing: today)

        let goal = MonthlyGoal(title: "Hand in the thesis chapter", why: "So January is lighter", emoji: "📖", color: .butter, month: month, sortIndex: 0)
        let goal2 = MonthlyGoal(title: "Run 40 km this month", why: "", emoji: "🏃", color: .mint, month: month, sortIndex: 1)
        goal.targetMinutes = 20 * 60
        goal2.targetMinutes = 10 * 60
        context.insert(goal)
        context.insert(goal2)

        let essay = WeeklyPriority(title: "Finish essay draft", emoji: "✍️", color: .lavender, weekStart: week, sortIndex: 0)
        let run = WeeklyPriority(title: "Run three times", emoji: "🏃", color: .mint, weekStart: week, sortIndex: 1)
        let call = WeeklyPriority(title: "Call home on Sunday", emoji: "📞", color: .peach, weekStart: week, sortIndex: 2)
        essay.goal = goal
        run.goal = goal2
        for p in [essay, run, call] { context.insert(p) }

        func task(_ title: String, _ emoji: String, _ color: ColorKey, _ part: TimeOfDay, _ minutes: Int?, done: Bool = false, day: DayKey = today, priority: WeeklyPriority? = nil) -> TaskItem {
            let t = TaskItem(title: title, emoji: emoji, color: color, day: day, timeOfDay: part, durationMinutes: minutes)
            t.isDone = done
            t.completedAt = done ? Date() : nil
            t.priority = priority
            context.insert(t)
            return t
        }
        let chapter = task("Chapter 4 notes", "📚", .lavender, .anytime, 45, priority: essay)
        for (i, s) in ["Re-read the chapter", "Outline the argument", "Pull three quotes", "Draft intro", "Tidy references"].enumerated() {
            let sub = Subtask(title: s, sortIndex: i)
            sub.isDone = i < 2
            context.insert(sub)
            sub.task = chapter
        }
        _ = task("Stretch", "🧘", .mint, .morning, 10)
        _ = task("Slow coffee, no phone", "☕️", .peach, .morning, 15, done: true)
        _ = task("Plan the day", "🗓️", .lavender, .morning, 5, done: true)
        _ = task("Deep work: methods section", "💻", .sky, .afternoon, 90, priority: essay)
        _ = task("Groceries", "🛒", .rose, .afternoon, 30)
        _ = task("Evening run", "🏃", .mint, .evening, 30, priority: run)
        _ = task("Read a book", "📖", .lilac, .evening, 20)

        let yesterday = today.adding(days: -1, calendar: cal.calendar)
        _ = task("Reply to Sam", "📨", .butter, .anytime, 10, day: yesterday)
        _ = task("Water the plants", "🌱", .lime, .anytime, 5, day: yesterday)
        _ = task("Morning run", "🏃", .mint, .morning, 30, done: true, day: yesterday, priority: run)

        // Sessions over the past week (gives a streak, chart bars and a few gems).
        let minutes = [50, 95, 30, 120, 75, 0, 25]
        for (offset, m) in minutes.enumerated() where m > 0 {
            let day = today.adding(days: -(6 - offset), calendar: cal.calendar)
            let start = cal.date(day, hour: offset % 2 == 0 ? 8 : 14, minute: 30)
            let s = FocusSession(id: UUID(), startedAt: start, plannedEnd: start.addingTimeInterval(Double(m * 60)), modeName: "Deep Study", modeEmoji: "📚", hardMode: offset == 3)
            s.completed = true
            s.actualEnd = s.plannedEnd
            s.focusedSeconds = Double(m * 60)
            // Goal hours: most sessions count toward a priority/goal; one stays unattributed ("Other focus").
            switch offset % 3 {
            case 0: s.priorityID = essay.id; s.goalID = goal.id; s.linkedTaskTitle = essay.title
            case 1: s.goalID = goal2.id; s.linkedTaskTitle = goal2.title
            default: break
            }
            context.insert(s)
        }

        let study = BlockSchedule(name: "Study Time", emoji: "📚", weekdays: [2, 3, 4, 5, 6], start: ClockTime(hour: 9, minute: 0), end: ClockTime(hour: 12, minute: 0), sortIndex: 0)
        let wind = BlockSchedule(name: "Wind Down", emoji: "🌙", weekdays: [1, 2, 3, 4, 5, 6, 7], start: ClockTime(hour: 22, minute: 30), end: ClockTime(hour: 7, minute: 0), sortIndex: 1)
        context.insert(study)
        context.insert(wind)

        FocusModeLibrary.seedBuiltIns(context: context)
        for id in [MilestoneID.firstStep, .earlyBird, .deepDiver, .tenHours] {
            let u = MilestoneUnlock(milestone: id, unlockedAt: Date().addingTimeInterval(-Double.random(in: 86_400...500_000)))
            u.seen = true
            context.insert(u)
        }
        try? context.save()

        let settings = AppSettings.shared
        if settings.userName.isEmpty { settings.userName = "Ana" }
        settings.lastWeeklyReview = week.storageString
        settings.lastMonthlyReview = month.storageString
        settings.lastCarryOverPrompt = ""
        BlockSync.sync()
        TaskSync.refreshWidgets()
    }
}

/// Hidden Debug menu (Settings › Debug menu, DEBUG builds only).
struct DebugMenu: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Environment(MilestoneService.self) private var milestones
    @State private var showGallery = false

    var body: some View {
        @Bindable var settings = settings
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                SheetHeader(title: "Debug", onClose: { dismiss() })
                OptionGroup(header: "Data") {
                    Button { SeedData.reseed(context: context) } label: {
                        OptionRow(title: "Reseed sample data", systemImage: "leaf", color: .mint) { EmptyView() }
                    }.buttonStyle(.plain)
                    Button { SeedData.wipe(context: context); TaskSync.refreshWidgets() } label: {
                        OptionRow(title: "Wipe all data", systemImage: "trash", color: .rose) { EmptyView() }
                    }.buttonStyle(.plain)
                }
                OptionGroup(header: "Gates") {
                    OptionRow(title: "Bypass paywall", systemImage: "lock.open", color: .butter) {
                        Toggle("Bypass", isOn: $settings.debugBypassPaywall).labelsHidden().toggleStyle(MiloToggleStyle())
                    }
                    Button { settings.onboardingComplete = false; dismiss() } label: {
                        OptionRow(title: "Restart onboarding", systemImage: "arrow.counterclockwise", color: .lavender) { EmptyView() }
                    }.buttonStyle(.plain)
                    Button { settings.downsellShown = false } label: {
                        OptionRow(title: "Reset one-time downsell", systemImage: "tag", color: .peach) { EmptyView() }
                    }.buttonStyle(.plain)
                }
                OptionGroup(header: "Moments") {
                    Button { milestones.pendingReveal.append(.steady); dismiss() } label: {
                        OptionRow(title: "Show a gem reveal", systemImage: "diamond", color: .lilac) { EmptyView() }
                    }.buttonStyle(.plain)
                    Button {
                        FocusSessionEngine.shared.completion = SessionSummary(focusedMinutes: 50, streak: 6, newMilestones: [.weekWon], modeName: "Deep Study", blockedCount: 4, config: nil)
                        dismiss()
                    } label: {
                        OptionRow(title: "Show session complete", systemImage: "party.popper", color: .mint) { EmptyView() }
                    }.buttonStyle(.plain)
                    Button { settings.lastWeeklyReview = ""; AppRouter.shared.showWeeklyReview = true; dismiss() } label: {
                        OptionRow(title: "Weekly review", systemImage: "sparkles", color: .lavender) { EmptyView() }
                    }.buttonStyle(.plain)
                    Button { showGallery = true } label: {
                        OptionRow(title: "Component gallery", systemImage: "square.grid.2x2", color: .sky) { EmptyView() }
                    }.buttonStyle(.plain)
                }
            }
            .padding(Space.margin)
        }
        .background(OrbGlowBackground())
        .miloSheet([.large])
        .fullScreenCover(isPresented: $showGallery) { ComponentGallery() }
    }
}

/// Every component in Day, Dusk and Night.
struct ComponentGallery: View {
    @Environment(\.dismiss) private var dismiss
    @State private var mood = 0

    var body: some View {
        ZStack {
            switch mood {
            case 1: DuskBackground()
            default: OrbGlowBackground()
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Space.l) {
                    HStack {
                        Picker("Mood", selection: $mood) {
                            Text("Day").tag(0)
                            Text("Dusk").tag(1)
                            Text("Night").tag(2)
                        }
                        .pickerStyle(.segmented)
                        CircleIconButton(systemImage: "xmark", label: "Close") { dismiss() }
                    }
                    GallerySamples()
                }
                .padding(Space.margin)
            }
        }
        .environment(\.moodScene, mood == 1 ? .dusk : .standard)
        .environment(\.colorScheme, mood == 0 ? .light : .dark)
    }
}

private struct GallerySamples: View {
    @State private var minutes = 50
    @State private var done = false
    @State private var toggle = true
    @State private var day = AppSettings.shared.calendar.day(Date())
    @State private var confetti = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            Text("Monday").font(MiloType.displayXL).foregroundStyle(Palette.ink)
            Text("Display L").font(MiloType.displayL).foregroundStyle(Palette.ink)
            Text("Headline · body · caption").font(MiloType.headline).foregroundStyle(Palette.ink)
            Text("Small caps").microStyle().foregroundStyle(Palette.inkSecondary)
            WeekStrip(selected: $day, today: AppSettings.shared.calendar.day(Date()), calendar: AppSettings.shared.calendar, daysWithTasks: [day])
            SectionHeaderPill(title: "Morning", systemImage: "sunrise", count: 3, color: .peach, collapsed: false, onToggle: {}, onAdd: {})
            TaskRow(title: "Chapter 4 notes", symbol: "📚", color: .lavender, durationMinutes: 45, isDone: done,
                    subtasks: [SubtaskRowModel(id: UUID(), title: "Outline", isDone: true), SubtaskRowModel(id: UUID(), title: "Quotes", isDone: false)],
                    onToggle: { withAnimation(Motion.check) { done.toggle() } })
            DashedAddRow(title: "Add to your morning") {}
            HStack {
                StatTile(value: "6", label: "streak")
                StatTile(value: "7.5h", label: "focus")
                StatTile(value: "23", label: "done")
            }
            OptionGroup(header: "Options") {
                OptionRow(title: "Hard Mode", systemImage: "lock", color: .peach) { Toggle("", isOn: $toggle).labelsHidden().toggleStyle(MiloToggleStyle()) }
                OptionRow(title: "Sound", systemImage: "waveform", color: .butter) { ValueCapsule(text: Text("Rain")) }
            }
            ChipRow {
                Chip(title: Text("25"), isSelected: false) {}
                Chip(title: Text("50"), isSelected: true) {}
                Chip(title: Text("90"), isSelected: false) {}
            }
            .padding(.horizontal, -Space.margin)
            DialPicker(minutes: $minutes, endsAt: Date().addingTimeInterval(Double(minutes * 60)))
                .frame(maxWidth: .infinity)
            HoldButton(title: "Hold to Start") { confetti += 1 }
            HStack {
                SceneCard(name: "Deep Study", minutes: 90, palette: .forest, isSelected: true)
                SceneCard(name: "Quick Sprint", minutes: 25, palette: .dawn, isSelected: false)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4)) {
                ForEach(MilestoneID.allCases) { GemView(milestone: $0, size: 60) }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3)) {
                ForEach(MiloMood.allCases) { MiloView(mood: $0, size: 90) }
            }
            EmptyState(milo: .curious, title: "A clear day.", message: "What's one thing that would make it count?")
                .glassBackground()
            Button("Ink pill") {}.buttonStyle(InkPillButtonStyle())
            Button("Glow button") {}.buttonStyle(GlowButtonStyle())
        }
        .overlay { ConfettiView(trigger: confetti) }
    }
}

#Preview("Gallery") {
    ComponentGallery()
}
#endif

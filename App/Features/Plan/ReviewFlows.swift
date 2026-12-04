import SwiftUI
import SwiftData
import MiloCore

/// Decides when Milo opens the weekly / month-start rituals (first open of the week/month; skippable).
enum ReviewScheduler {
    static func check(settings: AppSettings, router: AppRouter, context: ModelContext) {
        guard settings.onboardingComplete else { return }
        let cal = settings.calendar
        let now = Date()
        let week = cal.weekStart(containing: now).storageString
        let month = cal.monthStart(containing: cal.day(now)).storageString
        if settings.lastMonthlyReview.isEmpty || settings.lastWeeklyReview.isEmpty {
            // Fresh install: onboarding already planned the first week.
            settings.lastMonthlyReview = month
            settings.lastWeeklyReview = week
            return
        }
        if settings.lastMonthlyReview != month {
            settings.lastMonthlyReview = month
            router.showMonthlyReview = true
        } else if settings.lastWeeklyReview != week {
            settings.lastWeeklyReview = week
            router.showWeeklyReview = true
        }
    }
}

/// "New week. What would make it a good one?" — look back in time spent → what got in the way (only if
/// something fell short) → pick this week's priorities, with Milo's gentler suggestion when last week was heavy.
struct WeeklyReviewFlow: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings

    /// A priority being planned for this week (carried over or new).
    private struct Draft: Identifiable {
        var id = UUID()
        var title: String
        var emoji: String
        var color: ColorKey
        var goalID: UUID?
        var target: Int?
        /// Last week's priority this carries over.
        var sourceID: UUID?
        /// The target last week, when Milo suggests a smaller one.
        var previousTarget: Int?
        var suggestionAnswered = false
        /// "Avoided it": add a 10-minute first step on Today.
        var addFirstStep = false
    }

    @State private var step = 0
    @State private var loaded = false
    @State private var lastWeekPriorities: [WeeklyPriority] = []
    @State private var minutesByPriority: [UUID: Int] = [:]
    @State private var lastWeekStats: StatsService.Week?
    @State private var blockers: Set<ReviewBlocker> = []
    @State private var showNote = false
    @State private var note = ""
    @State private var drafts: [Draft] = []
    @State private var draft = ""

    private var calendar: MiloCalendar { settings.calendar }
    private var thisWeek: DayKey { calendar.weekStart(containing: Date()) }
    private var lastWeek: DayKey { thisWeek.adding(days: -7, calendar: calendar.calendar) }

    private var thisWeekPriorities: [WeeklyPriority] {
        let key = thisWeek.storageString
        return (try? context.fetch(FetchDescriptor<WeeklyPriority>(predicate: #Predicate { $0.weekStartRaw == key }))) ?? []
    }

    private var monthGoals: [MonthlyGoal] {
        let key = calendar.owningMonth(ofWeekStarting: thisWeek).storageString
        return (try? context.fetch(FetchDescriptor<MonthlyGoal>(predicate: #Predicate { $0.monthRaw == key }, sortBy: [SortDescriptor(\.sortIndex)]))) ?? []
    }

    private var capacity: Int { Rollups.maxWeeklyPriorities - thisWeekPriorities.count }

    private var weeks: [WeeklyReviewRules.PriorityWeek] {
        lastWeekPriorities.map { p in
            WeeklyReviewRules.PriorityWeek(minutes: minutesByPriority[p.id] ?? 0, target: p.weeklyTargetMinutes,
                                           tasksTotal: p.progress.linkedTotal, tasksDone: p.progress.linkedDone,
                                           manualDone: p.manualDone)
        }
    }

    private var suggestion: ReviewSuggestion { WeeklyReviewRules.suggestion(priorities: weeks, blockers: blockers) }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            HStack {
                Button("Skip") { dismiss() }.buttonStyle(GhostButtonStyle()).fixedSize()
                Spacer()
                StepDots(count: 3, current: step)
            }
            MiloView(mood: step == 0 ? .proud : (step == 1 ? .supportive : .curious), size: 84)
            ScrollView {
                Group {
                    switch step {
                    case 0: lookBack
                    case 1: inTheWay
                    default: pick
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            Button(step == 2 ? "Start the week" : "Continue") { advance() }
                .buttonStyle(InkPillButtonStyle())
        }
        .padding(Space.margin)
        .background(OrbGlowBackground())
        .miloSheet([.large])
        .interactiveDismissDisabled(false)
        .onAppear(perform: load)
    }

    // MARK: Step 1 — look back

    private var lookBack: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Text("New week. First, a look back.")
                .font(MiloType.displayL)
                .foregroundStyle(Palette.ink)
            Text("No grades. Just where the time went.").font(MiloType.callout).foregroundStyle(Palette.inkSecondary)
            HStack(spacing: Space.s) {
                StatTile(value: String(format: "%.1fh", Double(lastWeekStats?.focusMinutesThisWeek ?? 0) / 60), label: "focus")
                StatTile(value: "\(lastWeekStats?.tasksDoneThisWeek ?? 0)", label: "done")
                StatTile(value: "\(lastWeekPriorities.filter { $0.progress.isComplete }.count)", label: "priorities")
            }
            if !lastWeekPriorities.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(lastWeekPriorities.enumerated()), id: \.element.id) { index, p in
                        if index > 0 { Rectangle().fill(Palette.hairline).frame(height: 1).padding(.leading, 56) }
                        lookBackRow(p)
                    }
                }
                .glassBackground()
            }
        }
    }

    private func lookBackRow(_ p: WeeklyPriority) -> some View {
        let minutes = minutesByPriority[p.id] ?? 0
        let progress = p.progress
        return HStack(spacing: Space.s) {
            TaskSymbolView(symbol: p.emoji, color: p.color, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(p.title).font(MiloType.body).foregroundStyle(Palette.ink)
                lookBackLine(minutes: minutes, target: p.weeklyTargetMinutes, progress: progress)
                    .font(MiloType.caption)
                    .foregroundStyle(Palette.inkSecondary)
                    .monospacedDigit()
            }
            Spacer()
            RoundCheck(isDone: progress.isComplete, size: 22)
        }
        .padding(.horizontal, Space.m)
        .padding(.vertical, Space.s)
        .accessibilityElement(children: .combine)
    }

    private func lookBackLine(minutes: Int, target: Int?, progress: PriorityProgress) -> Text {
        let time: Text = target.map { Text("\(DurationText.short(minutes: minutes)) of \(DurationText.short(minutes: $0))") }
            ?? Text("\(DurationText.short(minutes: minutes)) focused")
        guard progress.linkedTotal > 0 else { return time }
        return Text("\(time) · \(progress.linkedDone)/\(progress.linkedTotal) tasks done")
    }

    // MARK: Step 2 — what got in the way?

    private var inTheWay: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Text("What got in the way?")
                .font(MiloType.displayL)
                .foregroundStyle(Palette.ink)
            Text("It happens to everyone. Pick any that fit.").font(MiloType.callout).foregroundStyle(Palette.inkSecondary)
            FlowLayout {
                ForEach(ReviewBlocker.allCases) { b in
                    Chip(title: Text(b.title), systemImage: blockers.contains(b) ? "checkmark" : nil, isSelected: blockers.contains(b)) {
                        withAnimation(Motion.chip) { blockers.formSymmetricDifference([b]) }
                    }
                }
                Chip(title: Text("Something else"), systemImage: showNote ? "checkmark" : nil, isSelected: showNote) {
                    withAnimation(Motion.chip) { showNote.toggle() }
                }
            }
            if showNote {
                TextField("In your words…", text: $note, axis: .vertical)
                    .font(MiloType.body)
                    .lineLimit(1...4)
                    .padding(Space.m)
                    .glassBackground(radius: Radius.row)
            }
        }
    }

    // MARK: Step 3 — pick this week's priorities

    private var pick: some View {
        let unfinished = lastWeekPriorities.filter { !$0.progress.isComplete }
        let goals = monthGoals
        return VStack(alignment: .leading, spacing: Space.m) {
            Text("Pick three. Five at most.")
                .font(MiloType.displayL)
                .foregroundStyle(Palette.ink)
            if let line = suggestionLine {
                Text(line).font(MiloType.callout).foregroundStyle(Palette.inkSecondary)
            }
            if !unfinished.isEmpty {
                Text("Carry over from last week").microStyle().foregroundStyle(Palette.inkSecondary)
                FlowLayout {
                    ForEach(unfinished) { p in
                        let carried = drafts.contains { $0.sourceID == p.id }
                        Chip(title: Text(verbatim: "\(p.emoji) \(p.title)"), systemImage: carried ? "checkmark" : nil, isSelected: carried) {
                            toggleCarry(p)
                        }
                    }
                }
            }
            ForEach($drafts) { $d in
                draftRow($d, goals: goals)
            }
            if drafts.count < capacity {
                TextField("Something new…", text: $draft)
                    .font(MiloType.body)
                    .submitLabel(.done)
                    .onSubmit(addNew)
                    .padding(Space.m)
                    .glassBackground(radius: Radius.row)
            }
        }
    }

    private var suggestionLine: LocalizedStringKey? {
        switch suggestion {
        case .smallerTargets: return "Last week was a lot. A smaller target can make this one feel doable."
        case .smallerFirstStep: return "Hard to start? A 10-minute first step on Today often does it."
        case .none: return nil
        }
    }

    private func draftRow(_ d: Binding<Draft>, goals: [MonthlyGoal]) -> some View {
        let value = d.wrappedValue
        return VStack(alignment: .leading, spacing: Space.s) {
            HStack(spacing: Space.s) {
                TaskSymbolView(symbol: value.emoji, color: value.color, size: 36)
                Text(verbatim: value.title).font(MiloType.body).foregroundStyle(Palette.ink)
                Spacer(minLength: 0)
            }
            HStack(spacing: Space.xs) {
                if !goals.isEmpty {
                    Menu {
                        Button("No goal") { d.wrappedValue.goalID = nil }
                        ForEach(goals) { g in Button(g.emoji + " " + g.title) { d.wrappedValue.goalID = g.id } }
                    } label: {
                        ValueCapsule(text: goals.first { $0.id == value.goalID }.map { Text(verbatim: "\($0.emoji) \($0.title)") } ?? Text("Link a goal"))
                    }
                }
                Menu {
                    Button("No target") { d.wrappedValue.target = nil }
                    ForEach(WeeklyTarget.options, id: \.self) { m in
                        Button(DurationText.short(minutes: m)) { d.wrappedValue.target = m }
                    }
                } label: {
                    ValueCapsule(text: value.target.map { Text("\(DurationText.short(minutes: $0)) a week") } ?? Text("Time target"))
                }
            }
            if suggestion == .smallerTargets, let previous = value.previousTarget, !value.suggestionAnswered {
                let smaller = WeeklyTarget.smaller(than: previous)
                HStack(spacing: Space.xs) {
                    Text("Try \(DurationText.short(minutes: smaller)) instead of \(DurationText.short(minutes: previous))?")
                        .font(MiloType.caption)
                        .foregroundStyle(Palette.ink)
                    Spacer(minLength: 0)
                    Chip(title: Text("Sure")) {
                        withAnimation(Motion.chip) {
                            d.wrappedValue.target = smaller
                            d.wrappedValue.suggestionAnswered = true
                        }
                    }
                    Chip(title: Text("Keep it")) {
                        withAnimation(Motion.chip) { d.wrappedValue.suggestionAnswered = true }
                    }
                }
            }
            if suggestion == .smallerFirstStep, value.sourceID != nil {
                Chip(title: Text("Add a 10-min first step today"), systemImage: value.addFirstStep ? "checkmark" : "plus",
                     isSelected: value.addFirstStep) {
                    withAnimation(Motion.chip) { d.wrappedValue.addFirstStep.toggle() }
                }
            }
        }
        .padding(Space.m)
        .glassBackground(radius: Radius.row)
    }

    // MARK: Actions

    private func load() {
        guard !loaded else { return }
        loaded = true
        let key = lastWeek.storageString
        lastWeekPriorities = (try? context.fetch(FetchDescriptor<WeeklyPriority>(predicate: #Predicate { $0.weekStartRaw == key },
                                                                                   sortBy: [SortDescriptor(\.sortIndex)]))) ?? []
        minutesByPriority = StatsService.focusMinutes(byPriority: lastWeekPriorities, context: context, calendar: calendar)
        let midLastWeek = lastWeek.adding(days: 3, calendar: calendar.calendar).date(in: calendar.calendar)
        lastWeekStats = StatsService.week(context: context, calendar: calendar, now: midLastWeek)
        // First week: nothing to look back on, so go straight to picking.
        if !WeeklyReviewRules.hasLookBack(priorities: weeks, focusMinutes: lastWeekStats?.focusMinutesThisWeek ?? 0) {
            step = 2
        }
    }

    private func toggleCarry(_ p: WeeklyPriority) {
        withAnimation(Motion.screen) {
            if let index = drafts.firstIndex(where: { $0.sourceID == p.id }) {
                drafts.remove(at: index)
            } else if drafts.count < capacity {
                drafts.append(Draft(title: p.title, emoji: p.emoji, color: p.color, goalID: p.goal?.id,
                                    target: p.weeklyTargetMinutes, sourceID: p.id, previousTarget: p.weeklyTargetMinutes))
            }
        }
    }

    private func addNew() {
        let t = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        draft = ""
        guard !t.isEmpty, drafts.count < capacity else { return }
        let guess = EmojiGuess.match(t)
        withAnimation(Motion.screen) {
            drafts.append(Draft(title: t, emoji: guess?.0 ?? "✨", color: guess?.1 ?? .lavender))
        }
    }

    private func advance() {
        switch step {
        case 0:
            let next = WeeklyReviewRules.shouldAskWhatGotInTheWay(weeks) ? 1 : 2
            withAnimation(Motion.screen) { step = next }
        case 1:
            saveReflection()
            withAnimation(Motion.screen) { step = 2 }
        default:
            finish()
        }
    }

    private func saveReflection() {
        let text = showNote ? note.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        guard !blockers.isEmpty || !text.isEmpty else { return }
        let ordered = ReviewBlocker.allCases.filter { blockers.contains($0) }
        context.insert(WeekReflection(weekStart: lastWeek, blockers: ordered, note: text))
        try? context.save()
    }

    private func finish() {
        addNew()
        var index = thisWeekPriorities.count
        let goals = monthGoals
        let today = calendar.day(Date())
        for d in drafts where index < Rollups.maxWeeklyPriorities {
            let p = WeeklyPriority(title: d.title, emoji: d.emoji, color: d.color, weekStart: thisWeek, sortIndex: index)
            p.goal = goals.first { $0.id == d.goalID }
                ?? lastWeekPriorities.first { $0.id == d.sourceID && $0.goal?.id == d.goalID }?.goal
            p.weeklyTargetMinutes = d.target
            context.insert(p)
            if d.addFirstStep {
                let title = String(localized: "First step: \(d.title)")
                TaskRepository.add(title: title, emoji: d.emoji, color: d.color, day: today,
                                   durationMinutes: LinkedTaskDefaults.smallStepMinutes, priority: p, in: context)
            }
            index += 1
        }
        settings.lastWeeklyReview = thisWeek.storageString
        MiloStore.save()
        Haptics.success()
        dismiss()
    }
}

extension ReviewBlocker {
    var title: LocalizedStringKey {
        switch self {
        case .tooMuchPlanned: return "Too much planned"
        case .unexpected: return "Unexpected stuff"
        case .lowEnergy: return "Low energy"
        case .avoided: return "Avoided it"
        }
    }
}

/// Month-start ritual: lighter — see last month, set 1–3 goals.
struct MonthlyReviewFlow: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @State private var step = 0
    @State private var drafts: [(title: String, why: String)] = []
    @State private var title = ""
    @State private var why = ""

    private var calendar: MiloCalendar { settings.calendar }
    private var month: DayKey { calendar.monthStart(containing: calendar.day(Date())) }
    private var lastMonth: DayKey {
        calendar.monthStart(containing: month.adding(days: -1, calendar: calendar.calendar))
    }

    private var lastGoals: [MonthlyGoal] {
        let key = lastMonth.storageString
        return (try? context.fetch(FetchDescriptor<MonthlyGoal>(predicate: #Predicate { $0.monthRaw == key }))) ?? []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            HStack {
                Button("Skip") { dismiss() }.buttonStyle(GhostButtonStyle()).fixedSize()
                Spacer()
                StepDots(count: 2, current: step)
            }
            MiloView(mood: .meditating, size: 84)
            if step == 0 {
                Text("A new month. What matters most?")
                    .font(MiloType.displayL)
                    .foregroundStyle(Palette.ink)
                if lastGoals.isEmpty {
                    Text("A fresh start. No catching up needed.").font(MiloType.callout).foregroundStyle(Palette.inkSecondary)
                } else {
                    Text("Last month").microStyle().foregroundStyle(Palette.inkSecondary)
                    ForEach(lastGoals) { g in
                        Label(g.title, systemImage: g.isComplete ? "checkmark.circle.fill" : "circle.dashed")
                            .font(MiloType.body)
                            .foregroundStyle(g.isComplete ? Palette.success : Palette.inkSecondary)
                    }
                }
            } else {
                Text("One to three goals")
                    .font(MiloType.displayL)
                    .foregroundStyle(Palette.ink)
                ForEach(Array(drafts.enumerated()), id: \.offset) { _, d in
                    Label(d.title, systemImage: "flag.fill").font(MiloType.body).foregroundStyle(Palette.ink)
                }
                if drafts.count < Rollups.softMonthlyGoalLimit {
                    VStack(spacing: Space.xs) {
                        TextField("This month, I want to…", text: $title).font(MiloType.body)
                        TextField("Why (optional)", text: $why).font(MiloType.callout).foregroundStyle(Palette.inkSecondary)
                    }
                    .padding(Space.m)
                    .glassBackground(radius: Radius.row)
                    Button("Add goal") {
                        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !t.isEmpty else { return }
                        withAnimation(Motion.screen) { drafts.append((t, why)) }
                        title = ""
                        why = ""
                    }
                    .buttonStyle(GhostButtonStyle(color: Palette.ink))
                }
            }
            Spacer(minLength: 0)
            Button(step == 0 ? "Continue" : "Done") {
                if step == 0 { withAnimation(Motion.screen) { step = 1 } } else { finish() }
            }
            .buttonStyle(InkPillButtonStyle())
        }
        .padding(Space.margin)
        .background(OrbGlowBackground())
        .miloSheet([.large])
    }

    private func finish() {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { drafts.append((t, why)) }
        for (i, d) in drafts.enumerated() {
            context.insert(MonthlyGoal(title: d.title, why: d.why, emoji: EmojiGuess.emoji(for: d.title), color: .butter, month: month, sortIndex: i))
        }
        settings.lastMonthlyReview = month.storageString
        MiloStore.save()
        dismiss()
    }
}

struct StepDots: View {
    var count: Int
    var current: Int
    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { i in
                Capsule().fill(i == current ? Palette.ink : Palette.hairline)
                    .frame(width: i == current ? 18 : 6, height: 6)
            }
        }
        .animation(Motion.chip, value: current)
        .accessibilityElement()
        .accessibilityLabel(Text("Step \(current + 1) of \(count)"))
    }
}

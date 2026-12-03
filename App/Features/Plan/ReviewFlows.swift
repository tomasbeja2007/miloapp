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

/// "New week. What would make it a good one?" — last week's wins → pick/carry priorities → link to goals.
struct WeeklyReviewFlow: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings

    @State private var step = 0
    @State private var carry: Set<UUID> = []
    @State private var newTitles: [String] = []
    @State private var draft = ""
    @State private var links: [String: UUID] = [:]

    private var calendar: MiloCalendar { settings.calendar }
    private var thisWeek: DayKey { calendar.weekStart(containing: Date()) }
    private var lastWeek: DayKey { thisWeek.adding(days: -7, calendar: calendar.calendar) }

    private var lastWeekPriorities: [WeeklyPriority] {
        let key = lastWeek.storageString
        return (try? context.fetch(FetchDescriptor<WeeklyPriority>(predicate: #Predicate { $0.weekStartRaw == key }, sortBy: [SortDescriptor(\.sortIndex)]))) ?? []
    }

    private var thisWeekPriorities: [WeeklyPriority] {
        let key = thisWeek.storageString
        return (try? context.fetch(FetchDescriptor<WeeklyPriority>(predicate: #Predicate { $0.weekStartRaw == key }))) ?? []
    }

    private var monthGoals: [MonthlyGoal] {
        let key = calendar.owningMonth(ofWeekStarting: thisWeek).storageString
        return (try? context.fetch(FetchDescriptor<MonthlyGoal>(predicate: #Predicate { $0.monthRaw == key }, sortBy: [SortDescriptor(\.sortIndex)]))) ?? []
    }

    private var capacity: Int { Rollups.maxWeeklyPriorities - thisWeekPriorities.count }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            HStack {
                Button("Skip") { dismiss() }.buttonStyle(GhostButtonStyle()).fixedSize()
                Spacer()
                StepDots(count: 3, current: step)
            }
            MiloView(mood: step == 0 ? .proud : .curious, size: 84)
            Group {
                switch step {
                case 0: wins
                case 1: pick
                default: link
                }
            }
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
            Spacer(minLength: 0)
            Button(step == 2 ? "Start the week" : "Continue") { advance() }
                .buttonStyle(InkPillButtonStyle())
        }
        .padding(Space.margin)
        .background(OrbGlowBackground())
        .miloSheet([.large])
        .interactiveDismissDisabled(false)
    }

    private var wins: some View {
        let stats = StatsService.week(context: context, calendar: calendar, now: lastWeek.adding(days: 3, calendar: calendar.calendar).date(in: calendar.calendar))
        let done = lastWeekPriorities.filter { $0.progress.isComplete }
        return VStack(alignment: .leading, spacing: Space.m) {
            Text("New week. What would make it a good one?")
                .font(MiloType.displayL)
                .foregroundStyle(Palette.ink)
            Text("First, last week's wins.").font(MiloType.callout).foregroundStyle(Palette.inkSecondary)
            HStack(spacing: Space.s) {
                StatTile(value: String(format: "%.1fh", Double(stats.focusMinutesThisWeek) / 60), label: "focus")
                StatTile(value: "\(stats.tasksDoneThisWeek)", label: "done")
                StatTile(value: "\(done.count)", label: "priorities")
            }
            if !lastWeekPriorities.isEmpty {
                let minutes = GoalHours.minutesByPriority(GoalHoursService.attributed(context: context, calendar: calendar))
                Text("Where your hours went").microStyle().foregroundStyle(Palette.inkSecondary)
                VStack(spacing: Space.xs) {
                    ForEach(lastWeekPriorities) { p in
                        HoursLine(emoji: p.emoji, title: p.title, minutes: minutes[p.id] ?? 0, isComplete: p.progress.isComplete)
                    }
                }
            }
        }
    }

    private var pick: some View {
        let unfinished = lastWeekPriorities.filter { !$0.progress.isComplete }
        return VStack(alignment: .leading, spacing: Space.m) {
            Text("Pick three. Five at most.")
                .font(MiloType.displayL)
                .foregroundStyle(Palette.ink)
            if !unfinished.isEmpty {
                Text("Carry over from last week").microStyle().foregroundStyle(Palette.inkSecondary)
                FlowLayout {
                    ForEach(unfinished) { p in
                        Chip(title: Text(verbatim: "\(p.emoji) \(p.title)"), systemImage: carry.contains(p.id) ? "checkmark" : nil,
                             isSelected: carry.contains(p.id)) {
                            if carry.contains(p.id) { carry.remove(p.id) } else if carry.count + newTitles.count < capacity { carry.insert(p.id) }
                        }
                    }
                }
            }
            ForEach(newTitles, id: \.self) { t in
                Label(t, systemImage: "sparkles").font(MiloType.body).foregroundStyle(Palette.ink)
            }
            if carry.count + newTitles.count < capacity {
                TextField("Something new…", text: $draft)
                    .font(MiloType.body)
                    .submitLabel(.done)
                    .onSubmit {
                        let t = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !t.isEmpty { withAnimation(Motion.screen) { newTitles.append(t) } }
                        draft = ""
                    }
                    .padding(Space.m)
                    .glassBackground(radius: Radius.row)
            }
        }
    }

    private var link: some View {
        let goals = monthGoals
        let titles = lastWeekPriorities.filter { carry.contains($0.id) }.map(\.title) + newTitles
        return VStack(alignment: .leading, spacing: Space.m) {
            Text("Link them to this month?")
                .font(MiloType.displayL)
                .foregroundStyle(Palette.ink)
            if goals.isEmpty || titles.isEmpty {
                Text(titles.isEmpty ? "Nothing new to link. That's fine too." : "No monthly goals yet. You can add them on the Plan tab.")
                    .font(MiloType.callout)
                    .foregroundStyle(Palette.inkSecondary)
            } else {
                OptionGroup {
                    ForEach(titles, id: \.self) { t in
                        OptionRow(title: LocalizedStringKey(t), systemImage: "sparkles", color: .lavender) {
                            Menu {
                                Button("None") { links[t] = nil }
                                ForEach(goals) { g in Button(g.emoji + " " + g.title) { links[t] = g.id } }
                            } label: {
                                ValueCapsule(text: goals.first { $0.id == links[t] }.map { Text(verbatim: $0.title) } ?? Text("None"))
                            }
                        }
                    }
                }
            }
        }
    }

    private func advance() {
        if step < 2 {
            withAnimation(Motion.screen) { step += 1 }
            return
        }
        var index = thisWeekPriorities.count
        let goals = monthGoals
        for p in lastWeekPriorities where carry.contains(p.id) {
            let copy = WeeklyPriority(title: p.title, emoji: p.emoji, color: p.color, weekStart: thisWeek, sortIndex: index)
            copy.goal = goals.first { $0.id == links[p.title] } ?? p.goal
            context.insert(copy)
            index += 1
        }
        for t in newTitles where index < Rollups.maxWeeklyPriorities {
            let p = WeeklyPriority(title: t, emoji: EmojiGuess.emoji(for: t), color: .lavender, weekStart: thisWeek, sortIndex: index)
            p.goal = goals.first { $0.id == links[t] }
            context.insert(p)
            index += 1
        }
        settings.lastWeeklyReview = thisWeek.storageString
        MiloStore.save()
        Haptics.success()
        dismiss()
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
                    Text("Last month · where your hours went").microStyle().foregroundStyle(Palette.inkSecondary)
                    let minutes = GoalHours.minutesByGoal(GoalHoursService.attributed(context: context, calendar: calendar),
                                                          priorityGoal: GoalHoursService.priorityGoalLinks(context: context))
                    VStack(spacing: Space.xs) {
                        ForEach(lastGoals) { g in
                            HoursLine(emoji: g.emoji, title: g.title, minutes: minutes[g.id] ?? 0, isComplete: g.isComplete,
                                      target: g.targetMinutes)
                        }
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

/// "📚 Finance · 2h 15m ✓" — a review line showing time given to a priority or goal.
struct HoursLine: View {
    var emoji: String
    var title: String
    var minutes: Int
    var isComplete: Bool
    var target: Int? = nil

    var body: some View {
        HStack(spacing: Space.s) {
            Text(verbatim: emoji).font(.system(size: 20))
            Text(verbatim: title)
                .font(MiloType.body)
                .foregroundStyle(Palette.ink)
                .lineLimit(2)
            Spacer(minLength: Space.xs)
            Group {
                if let target, target > 0 {
                    Text("\(DurationText.short(minutes: minutes)) / \(DurationText.short(minutes: target))")
                } else {
                    Text(verbatim: DurationText.short(minutes: minutes))
                }
            }
            .font(MiloType.count)
            .foregroundStyle(Palette.inkSecondary)
            Image(systemName: isComplete ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(isComplete ? Palette.success : Palette.inkTertiary)
                .accessibilityLabel(Text(isComplete ? "Done" : "Not done"))
        }
        .padding(.horizontal, Space.m)
        .frame(minHeight: 48)
        .glassBackground(radius: Radius.row)
        .accessibilityElement(children: .combine)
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

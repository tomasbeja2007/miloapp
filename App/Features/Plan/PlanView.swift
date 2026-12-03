import SwiftUI
import SwiftData
import MiloCore

struct PlanView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @State private var weekOffset = 0
    @State private var editingPriority: WeeklyPriority?
    @State private var editingGoal: MonthlyGoal?
    @State private var addingPriority = false
    @State private var addingGoal = false

    private var calendar: MiloCalendar { settings.calendar }
    private var weekStart: DayKey {
        calendar.weekStart(containing: Date()).adding(days: 7 * weekOffset, calendar: calendar.calendar)
    }

    var body: some View {
        ZStack {
            OrbGlowBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: Space.l) {
                    header
                    WeekPrioritiesSection(weekStart: weekStart, calendar: calendar,
                                          onEdit: { editingPriority = $0 }, onAdd: { addingPriority = true })
                    MonthGoalsSection(month: calendar.owningMonth(ofWeekStarting: weekStart), calendar: calendar,
                                      onEdit: { editingGoal = $0 }, onAdd: { addingGoal = true })
                    rituals
                }
                .padding(.horizontal, Space.margin)
                .padding(.top, Space.xs)
                .padding(.bottom, Space.tabBarClearance)
            }
            .scrollIndicators(.hidden)
        }
        .sheet(item: $editingPriority) { PriorityEditor(priority: $0, weekStart: weekStart) }
        .sheet(isPresented: $addingPriority) { PriorityEditor(priority: nil, weekStart: weekStart) }
        .sheet(item: $editingGoal) { GoalEditor(goal: $0, month: calendar.owningMonth(ofWeekStarting: weekStart)) }
        .sheet(isPresented: $addingGoal) { GoalEditor(goal: nil, month: calendar.owningMonth(ofWeekStarting: weekStart)) }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack {
                Button { withAnimation(Motion.screen) { weekOffset -= 1 } } label: {
                    Image(systemName: "chevron.left").font(.system(size: 15, weight: .medium)).frame(width: 44, height: 44).glassBackground(radius: 22)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Previous week"))
                Button { withAnimation(Motion.screen) { weekOffset += 1 } } label: {
                    Image(systemName: "chevron.right").font(.system(size: 15, weight: .medium)).frame(width: 44, height: 44).glassBackground(radius: 22)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Next week"))
                Spacer()
                CircleIconButton(systemImage: "plus", filled: true, label: "Add") { router.quickAdd(day: weekOffset == 0 ? nil : weekStart) }
            }
            .foregroundStyle(Palette.ink)
            Text(weekOffset == 0 ? "This week" : (weekOffset == 1 ? "Next week" : (weekOffset == -1 ? "Last week" : "Week")))
                .font(MiloType.displayXL)
                .tracking(-0.5)
                .foregroundStyle(Palette.ink)
                .contentTransition(.opacity)
            let end = weekStart.adding(days: 6, calendar: calendar.calendar)
            Text("\(Text(weekStart.date(in: calendar.calendar), format: .dateTime.month(.abbreviated).day())) – \(Text(end.date(in: calendar.calendar), format: .dateTime.month(.abbreviated).day())) · what would make it good")
                .font(MiloType.callout)
                .foregroundStyle(Palette.inkSecondary)
        }
    }

    private var rituals: some View {
        VStack(spacing: Space.s) {
            Button { router.showWeeklyReview = true } label: {
                HStack(spacing: Space.m) {
                    MiloView(mood: .curious, size: 60)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Weekly review").font(MiloType.headline).foregroundStyle(Palette.ink)
                        Text("Look back, then pick this week's three.").font(MiloType.callout).foregroundStyle(ColorKey.mint.text)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(ColorKey.mint.text)
                }
                .padding(Space.m)
                .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(ColorKey.mint.background))
            }
            .buttonStyle(.plain)
            Button { router.showMonthlyReview = true } label: {
                HStack(spacing: Space.m) {
                    MiloView(mood: .meditating, size: 60)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Month check-in").font(MiloType.headline).foregroundStyle(Palette.ink)
                        Text("A few goals that matter this month.").font(MiloType.callout).foregroundStyle(ColorKey.butter.text)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(ColorKey.butter.text)
                }
                .padding(Space.m)
                .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(ColorKey.butter.background))
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Week priorities

struct WeekPrioritiesSection: View {
    let weekStart: DayKey
    let calendar: MiloCalendar
    var onEdit: (WeeklyPriority) -> Void
    var onAdd: () -> Void
    @Query private var priorities: [WeeklyPriority]
    @Query private var sessions: [FocusSession]
    @Environment(AppRouter.self) private var router
    @State private var pulse = 0

    init(weekStart: DayKey, calendar: MiloCalendar, onEdit: @escaping (WeeklyPriority) -> Void, onAdd: @escaping () -> Void) {
        self.weekStart = weekStart
        self.calendar = calendar
        self.onEdit = onEdit
        self.onAdd = onAdd
        let key = weekStart.storageString
        _priorities = Query(filter: #Predicate<WeeklyPriority> { $0.weekStartRaw == key }, sort: \WeeklyPriority.sortIndex)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            if priorities.isEmpty {
                EmptyState(milo: .curious, title: "Three things, maybe five.",
                           message: "What would make this week a good one?",
                           actionTitle: "Add a priority", action: onAdd)
                    .glassBackground()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(priorities.enumerated()), id: \.element.id) { index, p in
                        if index > 0 { Rectangle().fill(Palette.hairline).frame(height: 1).padding(.leading, 64) }
                        row(p)
                    }
                    if Rollups.canAddPriority(currentCount: priorities.count) {
                        Rectangle().fill(Palette.hairline).frame(height: 1).padding(.leading, 64)
                        Button(action: onAdd) {
                            HStack(spacing: Space.s) {
                                Image(systemName: "plus").font(.system(size: 15, weight: .medium)).frame(width: 40, height: 40)
                                Text("Add a priority").font(MiloType.body)
                                Spacer()
                            }
                            .foregroundStyle(Palette.inkTertiary)
                            .padding(.horizontal, Space.m)
                            .frame(minHeight: 56)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .glassBackground()
            }
        }
        .miloFeedback(.success, trigger: pulse)
    }

    private var minutesByPriority: [UUID: Int] {
        GoalHours.minutesByPriority(sessions.map { $0.attributed(calendar: calendar) })
    }

    private func row(_ p: WeeklyPriority) -> some View {
        let progress = p.progress
        let minutes = minutesByPriority[p.id] ?? 0
        return HStack(spacing: Space.s) {
            TaskSymbolView(symbol: p.emoji, color: p.color, size: 40)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(p.title)
                        .font(MiloType.body)
                        .foregroundStyle(progress.isComplete ? Palette.inkSecondary : Palette.ink)
                        .strikethrough(p.manualDone, color: Palette.inkTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Text(verbatim: progress.linkedTotal > 0 ? "\(progress.linkedDone)/\(progress.linkedTotal)" : "")
                        .font(MiloType.caption)
                        .foregroundStyle(Palette.inkSecondary)
                }
                ProgressBar(value: progress.fraction, tint: progress.isComplete ? Palette.success : Palette.progress)
                if minutes > 0 || p.goal != nil {
                    HStack(spacing: 4) {
                        if minutes > 0 {
                            Image(systemName: "timer").font(.system(size: 10, weight: .semibold))
                            Text("\(DurationText.short(minutes: minutes)) focused")
                        }
                        if let goal = p.goal {
                            if minutes > 0 { Text(verbatim: "·") }
                            Text(verbatim: "\(goal.emoji) \(goal.title)").lineLimit(1)
                        }
                    }
                    .font(MiloType.caption)
                    .foregroundStyle(Palette.inkSecondary)
                }
            }
            if !progress.isComplete {
                Button { router.openFocus(target: .priority(p.id)) } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Palette.valueCapsule))
                        .frame(width: 40, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Focus on \(p.title)"))
            }
            Button {
                withAnimation(Motion.check) { p.manualDone.toggle() }
                pulse += 1
                MiloStore.save()
                if p.manualDone { MilestoneService.shared.evaluate() }
            } label: {
                RoundCheck(isDone: progress.isComplete, size: 26).frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(p.manualDone ? "Mark as not done" : "Mark as done"))
        }
        .padding(.leading, Space.m)
        .padding(.trailing, Space.xs)
        .padding(.vertical, Space.s)
        .contentShape(Rectangle())
        .onTapGesture { onEdit(p) }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: Text("Edit")) { onEdit(p) }
        .accessibilityAction(named: Text("Focus on this")) { router.openFocus(target: .priority(p.id)) }
    }
}

// MARK: - Month goals

struct MonthGoalsSection: View {
    let month: DayKey
    let calendar: MiloCalendar
    var onEdit: (MonthlyGoal) -> Void
    var onAdd: () -> Void
    @Query private var goals: [MonthlyGoal]
    @Query private var sessions: [FocusSession]
    @Query private var allPriorities: [WeeklyPriority]
    @Environment(AppRouter.self) private var router

    init(month: DayKey, calendar: MiloCalendar, onEdit: @escaping (MonthlyGoal) -> Void, onAdd: @escaping () -> Void) {
        self.month = month
        self.calendar = calendar
        self.onEdit = onEdit
        self.onAdd = onAdd
        let key = DayKey(year: month.year, month: month.month, day: 1).storageString
        _goals = Query(filter: #Predicate<MonthlyGoal> { $0.monthRaw == key }, sort: \MonthlyGoal.sortIndex)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(alignment: .lastTextBaseline) {
                Text(month.date(in: calendar.calendar), format: .dateTime.month(.wide))
                    .font(MiloType.displayL)
                    .foregroundStyle(Palette.ink)
                Spacer()
                Button(action: onAdd) {
                    Label("Goal", systemImage: "plus")
                        .font(MiloType.chip)
                        .foregroundStyle(Palette.ink)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 34)
                        .glassBackground(radius: 17)
                }
                .buttonStyle(.plain)
            }
            if goals.isEmpty {
                EmptyState(milo: .meditating, title: "A few goals for the month?",
                           message: "One to three is plenty. Weekly priorities can roll up into them.",
                           actionTitle: "Add a goal", action: onAdd)
                    .glassBackground()
            }
            let minutes = minutesByGoal
            ForEach(goals) { goal in
                card(goal, minutes: minutes[goal.id] ?? 0)
                    .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                    .onTapGesture { onEdit(goal) }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction(named: Text("Edit")) { onEdit(goal) }
            }
        }
    }

    private var minutesByGoal: [UUID: Int] {
        var links: [UUID: UUID] = [:]
        for p in allPriorities { if let g = p.goal?.id { links[p.id] = g } }
        return GoalHours.minutesByGoal(sessions.map { $0.attributed(calendar: calendar) }, priorityGoal: links)
    }

    private func card(_ goal: MonthlyGoal, minutes: Int) -> some View {
        let weeks = calendar.weekStarts(inMonthOf: month)
        let fed = Set(goal.priorities.map(\.weekStartRaw))
        let hoursFraction = GoalHours.fraction(minutes: minutes, targetMinutes: goal.targetMinutes)
        return VStack(alignment: .leading, spacing: Space.s) {
            HStack(spacing: Space.s) {
                TaskSymbolView(symbol: goal.emoji, color: goal.color, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(goal.title).font(MiloType.body).foregroundStyle(Palette.ink)
                    if !goal.why.isEmpty {
                        Text("Why: \(goal.why)").font(MiloType.caption).foregroundStyle(Palette.inkSecondary)
                    }
                }
                Spacer()
                ProgressRing(value: goal.progress, lineWidth: 5, tint: goal.isComplete ? Palette.success : Palette.progress)
                    .frame(width: 40, height: 40)
            }
            HStack(spacing: Space.s) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 4) {
                        Image(systemName: "timer").font(.system(size: 11, weight: .semibold))
                        if let target = goal.targetMinutes, target > 0 {
                            Text("\(DurationText.short(minutes: minutes)) of \(DurationText.short(minutes: target)) focused")
                        } else if minutes > 0 {
                            Text("\(DurationText.short(minutes: minutes)) focused")
                        } else {
                            Text("No focus hours yet")
                        }
                    }
                    .font(MiloType.caption)
                    .foregroundStyle(Palette.inkSecondary)
                    if let hoursFraction {
                        ProgressBar(value: hoursFraction, tint: hoursFraction >= 1 ? Palette.success : Palette.progress)
                    }
                }
                Spacer(minLength: Space.xs)
                if !goal.isComplete {
                    Button { router.openFocus(target: .goal(goal.id)) } label: {
                        Label("Focus", systemImage: "play.fill")
                            .font(MiloType.chip)
                            .foregroundStyle(Palette.inkPillText)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 36)
                            .background(Capsule().fill(Palette.inkPill))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Focus on \(goal.title)"))
                }
            }
            HStack(spacing: 6) {
                ForEach(Array(weeks.enumerated()), id: \.offset) { index, w in
                    let didFeed = fed.contains(w.storageString)
                    HStack(spacing: 3) {
                        Text("W\(index + 1)")
                        if didFeed { Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)) }
                    }
                    .font(MiloType.caption.weight(.semibold))
                    .foregroundStyle(didFeed ? ColorKey.lavender.text : Palette.inkSecondary)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 26)
                    .background(Capsule().fill(didFeed ? ColorKey.lavender.background : Palette.valueCapsule))
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Fed by \(fed.count) weeks"))
        }
        .padding(Space.m)
        .glassBackground()
    }
}

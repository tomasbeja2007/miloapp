import SwiftUI
import SwiftData
import MiloCore

/// Create / edit a weekly priority: title, emoji, colour, monthly goal, linked tasks, done.
struct PriorityEditor: View {
    let priority: WeeklyPriority?
    let weekStart: DayKey
    /// Called once for a brand-new priority (Plan offers "What can you do today?" next).
    var onCreated: ((WeeklyPriority) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Query private var goals: [MonthlyGoal]

    @State private var title = ""
    @State private var emoji = "✨"
    @State private var color: ColorKey = .lavender
    @State private var goalID: UUID?
    @State private var done = false
    @State private var targetMinutes: Int?
    @State private var confirmDelete = false

    init(priority: WeeklyPriority?, weekStart: DayKey, onCreated: ((WeeklyPriority) -> Void)? = nil) {
        self.priority = priority
        self.weekStart = weekStart
        self.onCreated = onCreated
        let month = AppSettings.shared.calendar.owningMonth(ofWeekStarting: weekStart).storageString
        _goals = Query(filter: #Predicate<MonthlyGoal> { $0.monthRaw == month }, sort: \MonthlyGoal.sortIndex)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                SheetHeader(title: priority == nil ? "New priority" : "Priority", onClose: { dismiss() },
                            confirmLabel: "Save", onConfirm: save)
                HStack(spacing: Space.m) {
                    TaskSymbolView(symbol: emoji, color: color, size: 60)
                    TextField("What matters this week?", text: $title, axis: .vertical)
                        .font(MiloType.serif(28, relativeTo: .title))
                        .lineLimit(1...3)
                }
                EmojiColorPicker(emoji: $emoji, color: $color)
                OptionGroup {
                    OptionRow(title: "Monthly goal", systemImage: "flag", color: .butter) {
                        Menu {
                            Button("None") { goalID = nil }
                            ForEach(goals) { g in Button(g.emoji + " " + g.title) { goalID = g.id } }
                        } label: {
                            ValueCapsule(text: goals.first { $0.id == goalID }.map { Text(verbatim: $0.title) } ?? Text("None"))
                        }
                    }
                    OptionRow(title: "Weekly time", systemImage: "timer", color: .sky, subtitle: "Optional. Filled by focus sessions") {
                        Menu {
                            Button("No target") { targetMinutes = nil }
                            ForEach(WeeklyTarget.options, id: \.self) { m in
                                Button(DurationText.short(minutes: m)) { targetMinutes = m }
                            }
                        } label: {
                            ValueCapsule(text: targetMinutes.map { Text(verbatim: DurationText.short(minutes: $0)) } ?? Text("None"))
                        }
                    }
                    OptionRow(title: "Done", systemImage: "checkmark", color: .mint, subtitle: "Mark it done yourself") {
                        Toggle("Done", isOn: $done).labelsHidden().toggleStyle(MiloToggleStyle())
                    }
                }
                if let priority, !priority.tasks.isEmpty {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text("Linked tasks").microStyle().foregroundStyle(Palette.inkSecondary)
                        VStack(spacing: 0) {
                            ForEach(priority.tasks.sorted { $0.dayRaw < $1.dayRaw }) { t in
                                HStack(spacing: Space.s) {
                                    TaskSymbolView(symbol: t.emoji, color: t.color, size: 32)
                                    Text(t.title).font(MiloType.body).strikethrough(t.isDone).foregroundStyle(t.isDone ? Palette.inkTertiary : Palette.ink)
                                    Spacer()
                                    RoundCheck(isDone: t.isDone, size: 20)
                                }
                                .padding(.horizontal, Space.m)
                                .frame(minHeight: 52)
                            }
                        }
                        .glassBackground()
                    }
                } else {
                    Text("Tip: link tasks to this priority from a task's menu. Progress fills in as you check them off.")
                        .font(MiloType.caption)
                        .foregroundStyle(Palette.inkSecondary)
                }
                if priority != nil {
                    Button("Delete priority", role: .destructive) { confirmDelete = true }
                        .buttonStyle(GhostButtonStyle(color: Palette.danger))
                }
            }
            .padding(Space.margin)
        }
        .background(OrbGlowBackground())
        .miloSheet([.large])
        .onAppear {
            guard let priority else { return }
            title = priority.title
            emoji = priority.emoji
            color = priority.color
            goalID = priority.goal?.id
            done = priority.manualDone
            targetMinutes = priority.weeklyTargetMinutes
        }
        .confirmationDialog("Delete this priority?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let priority { context.delete(priority) }
                MiloStore.save()
                dismiss()
            }
        }
    }

    private func save() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { dismiss(); return }
        let target: WeeklyPriority
        if let priority {
            target = priority
        } else {
            let key = weekStart.storageString
            let count = (try? context.fetchCount(FetchDescriptor<WeeklyPriority>(predicate: #Predicate { $0.weekStartRaw == key }))) ?? 0
            guard Rollups.canAddPriority(currentCount: count) else { dismiss(); return }
            target = WeeklyPriority(title: trimmed, emoji: emoji, color: color, weekStart: weekStart, sortIndex: count)
            context.insert(target)
        }
        target.title = trimmed
        target.emoji = emoji
        target.color = color
        target.manualDone = done
        target.weeklyTargetMinutes = targetMinutes
        target.goal = goals.first { $0.id == goalID }
        MiloStore.save()
        MilestoneService.shared.evaluate()
        if priority == nil { onCreated?(target) }
        dismiss()
    }
}

/// Create / edit a monthly goal: title, why, emoji, colour, done.
struct GoalEditor: View {
    let goal: MonthlyGoal?
    let month: DayKey
    /// Called once for a brand-new goal (Plan offers "What's one step this week?" next).
    var onCreated: ((MonthlyGoal) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var title = ""
    @State private var why = ""
    @State private var emoji = "🌱"
    @State private var color: ColorKey = .butter
    @State private var done = false
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                SheetHeader(title: goal == nil ? "New goal" : "Goal", onClose: { dismiss() }, confirmLabel: "Save", onConfirm: save)
                HStack(spacing: Space.m) {
                    TaskSymbolView(symbol: emoji, color: color, size: 60)
                    TextField("This month, I want to…", text: $title, axis: .vertical)
                        .font(MiloType.serif(28, relativeTo: .title))
                        .lineLimit(1...3)
                }
                TextField("Why it matters (optional)", text: $why, axis: .vertical)
                    .font(MiloType.callout)
                    .lineLimit(1...4)
                    .padding(Space.m)
                    .glassBackground()
                EmojiColorPicker(emoji: $emoji, color: $color)
                OptionGroup {
                    OptionRow(title: "Done", systemImage: "checkmark", color: .mint, subtitle: "Mark the goal complete") {
                        Toggle("Done", isOn: $done).labelsHidden().toggleStyle(MiloToggleStyle())
                    }
                }
                if let goal, !goal.priorities.isEmpty {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text("Weekly priorities feeding this goal").microStyle().foregroundStyle(Palette.inkSecondary)
                        VStack(spacing: 0) {
                            ForEach(goal.priorities) { p in
                                HStack(spacing: Space.s) {
                                    TaskSymbolView(symbol: p.emoji, color: p.color, size: 32)
                                    Text(p.title).font(MiloType.body)
                                    Spacer()
                                    ProgressRing(value: p.progress.fraction, lineWidth: 3).frame(width: 22, height: 22)
                                }
                                .padding(.horizontal, Space.m)
                                .frame(minHeight: 52)
                            }
                        }
                        .glassBackground()
                    }
                }
                if goal != nil {
                    Button("Delete goal", role: .destructive) { confirmDelete = true }
                        .buttonStyle(GhostButtonStyle(color: Palette.danger))
                }
            }
            .padding(Space.margin)
        }
        .background(OrbGlowBackground())
        .miloSheet([.large])
        .onAppear {
            guard let goal else { return }
            title = goal.title
            why = goal.why
            emoji = goal.emoji
            color = goal.color
            done = goal.manualDone
        }
        .confirmationDialog("Delete this goal?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let goal { context.delete(goal) }
                MiloStore.save()
                dismiss()
            }
        }
    }

    private func save() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { dismiss(); return }
        let target: MonthlyGoal
        if let goal {
            target = goal
        } else {
            let key = DayKey(year: month.year, month: month.month, day: 1).storageString
            let count = (try? context.fetchCount(FetchDescriptor<MonthlyGoal>(predicate: #Predicate { $0.monthRaw == key }))) ?? 0
            target = MonthlyGoal(title: trimmed, why: why, emoji: emoji, color: color, month: month, sortIndex: count)
            context.insert(target)
        }
        target.title = trimmed
        target.why = why.trimmingCharacters(in: .whitespacesAndNewlines)
        target.emoji = emoji
        target.color = color
        target.manualDone = done
        MiloStore.save()
        MilestoneService.shared.evaluate()
        if goal == nil { onCreated?(target) }
        dismiss()
    }
}

/// Shared emoji + colour row.
struct EmojiColorPicker: View {
    @Binding var emoji: String
    @Binding var color: ColorKey

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(spacing: Space.xs) {
                ForEach(ColorKey.allCases) { key in
                    Button { withAnimation(Motion.chip) { color = key } } label: {
                        Circle().fill(key.background)
                            .overlay(Circle().strokeBorder(Palette.hairline, lineWidth: 1))
                            .frame(width: 30, height: 30)
                            .padding(3)
                            .overlay { if color == key { Circle().strokeBorder(Palette.ink, lineWidth: 1.5) } }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(key.accessibilityName))
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.xs) {
                    ForEach(EmojiChoices.task, id: \.self) { e in
                        Button { emoji = e } label: {
                            Text(e).font(.system(size: 22)).frame(width: 44, height: 44)
                                .background(Circle().fill(emoji == e ? color.background : Palette.chipFill))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, Space.margin)
            }
            .padding(.horizontal, -Space.margin)
            .scrollClipDisabled()
        }
    }
}

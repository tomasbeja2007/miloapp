import SwiftUI
import SwiftData
import MiloCore

/// "Milo suggests": open weekly priorities and monthly goals that have nothing on this day yet,
/// offered as one-tap additions to the day's list. Shown on Today (and future days) under the header.
struct PlanSuggestions: View {
    let day: DayKey
    let calendar: MiloCalendar

    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @Query private var priorities: [WeeklyPriority]
    @Query private var goals: [MonthlyGoal]
    @Query private var dayTasks: [TaskItem]

    static let maxShown = 3

    init(day: DayKey, calendar: MiloCalendar) {
        self.day = day
        self.calendar = calendar
        let week = calendar.weekStart(containing: day).storageString
        let month = calendar.monthStart(containing: day).storageString
        let key = day.storageString
        _priorities = Query(filter: #Predicate<WeeklyPriority> { $0.weekStartRaw == week }, sort: \WeeklyPriority.sortIndex)
        _goals = Query(filter: #Predicate<MonthlyGoal> { $0.monthRaw == month }, sort: \MonthlyGoal.sortIndex)
        _dayTasks = Query(filter: #Predicate<TaskItem> { $0.dayRaw == key })
    }

    private enum Suggestion: Identifiable {
        case priority(WeeklyPriority)
        case goal(MonthlyGoal)

        var id: UUID {
            switch self {
            case .priority(let p): return p.id
            case .goal(let g): return g.id
            }
        }
    }

    private static func normalized(_ title: String) -> String {
        title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func dismissKey(_ id: UUID) -> String { "\(day.storageString)|\(id.uuidString)" }

    private var suggestions: [Suggestion] {
        let linked = Set(dayTasks.compactMap { $0.priority?.id })
        let titles = Set(dayTasks.map { Self.normalized($0.title) })
        let hidden = Set(settings.dismissedSuggestions)

        let openPriorities = priorities.filter { p in
            !p.progress.isComplete && !linked.contains(p.id) && !titles.contains(Self.normalized(p.title))
                && !hidden.contains(dismissKey(p.id))
        }
        // A goal that already feeds a priority this week is represented by that priority.
        let fedGoals = Set(priorities.compactMap { $0.goal?.id })
        let openGoals = goals.filter { g in
            !g.isComplete && !fedGoals.contains(g.id) && !titles.contains(Self.normalized(g.title))
                && !hidden.contains(dismissKey(g.id))
        }
        let all = openPriorities.map(Suggestion.priority) + openGoals.map(Suggestion.goal)
        return Array(all.prefix(Self.maxShown))
    }

    var body: some View {
        let list = suggestions
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: Space.s) {
                HStack(spacing: Space.s) {
                    MiloView(mood: .curious, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Milo suggests")
                            .font(MiloType.headline)
                            .foregroundStyle(Palette.ink)
                        Text("A small step toward what matters?")
                            .font(MiloType.caption)
                            .foregroundStyle(Palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)

                ForEach(list) { suggestion in
                    row(suggestion)
                        .transition(.asymmetric(insertion: .opacity, removal: .scale(scale: 0.96).combined(with: .opacity)))
                }
            }
            .padding(Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassBackground()
            .animation(Motion.screen, value: list.map(\.id))
            .transition(.opacity)
        }
    }

    @ViewBuilder
    private func row(_ suggestion: Suggestion) -> some View {
        switch suggestion {
        case .priority(let p):
            SuggestionRow(title: p.title, symbol: p.emoji, color: p.color,
                          subtitle: "This week's priority", subtitleSymbol: "sparkles",
                          onAdd: { add(p) }, onFocus: { router.openFocus(target: .priority(p.id)) }, onDismiss: { dismiss(p.id) })
        case .goal(let g):
            SuggestionRow(title: g.title, symbol: g.emoji, color: g.color,
                          subtitle: "This month's goal", subtitleSymbol: "leaf",
                          onAdd: { add(g) }, onFocus: { router.openFocus(target: .goal(g.id)) }, onDismiss: { dismiss(g.id) })
        }
    }

    private func add(_ priority: WeeklyPriority) {
        withAnimation(Motion.screen) {
            _ = TaskRepository.add(title: priority.title, emoji: priority.emoji, color: priority.color, day: day,
                               timeOfDay: .anytime, priority: priority, in: context)
        }
        Haptics.success()
    }

    private func add(_ goal: MonthlyGoal) {
        withAnimation(Motion.screen) {
            _ = TaskRepository.add(title: goal.title, emoji: goal.emoji, color: goal.color, day: day,
                               timeOfDay: .anytime, in: context)
        }
        Haptics.success()
    }

    private func dismiss(_ id: UUID) {
        let todayKey = calendar.day(Date()).storageString
        withAnimation(Motion.screen) {
            // Keep only today's and future days' dismissals so the list never grows.
            var kept = settings.dismissedSuggestions.filter { String($0.prefix(10)) >= todayKey }
            kept.append(dismissKey(id))
            settings.dismissedSuggestions = kept
        }
    }
}

private struct SuggestionRow: View {
    var title: String
    var symbol: String
    var color: ColorKey
    var subtitle: LocalizedStringKey
    var subtitleSymbol: String
    var onAdd: () -> Void
    var onFocus: () -> Void
    var onDismiss: () -> Void

    var body: some View {
        HStack(spacing: Space.s) {
            TaskSymbolView(symbol: symbol, color: color, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .font(MiloType.body)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Label(subtitle, systemImage: subtitleSymbol)
                    .font(MiloType.caption)
                    .foregroundStyle(color.text)
                    .labelStyle(.titleAndIcon)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: Space.xs)
            Button(action: onFocus) {
                Image(systemName: "play.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Palette.valueCapsule))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Focus on \(title) now"))
            Button(action: onAdd) {
                HStack(spacing: 4) {
                    Image(systemName: "plus").font(.system(size: 12, weight: .bold))
                    Text("Add")
                }
                .font(MiloType.chip)
                .foregroundStyle(Palette.inkPillText)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(Capsule().fill(Palette.inkPill))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Add \(title) to your day"))
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Palette.inkSecondary)
                    .frame(width: 32, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Not today"))
        }
    }
}

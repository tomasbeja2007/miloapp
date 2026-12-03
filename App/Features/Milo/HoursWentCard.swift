import SwiftUI
import SwiftData
import MiloCore

/// "Where your hours went": this month's focus time per monthly goal, plus everything else.
/// The heart of Milo's promise: spend your hours on what matters.
struct HoursWentCard: View {
    let calendar: MiloCalendar
    @Environment(AppRouter.self) private var router
    @Query private var goals: [MonthlyGoal]
    @Query private var priorities: [WeeklyPriority]
    @Query private var sessions: [FocusSession]

    init(calendar: MiloCalendar) {
        self.calendar = calendar
        let month = calendar.monthStart(containing: calendar.day(Date())).storageString
        _goals = Query(filter: #Predicate<MonthlyGoal> { $0.monthRaw == month }, sort: \MonthlyGoal.sortIndex)
    }

    private struct Line: Identifiable {
        var id: String
        var title: String
        var emoji: String
        var color: ColorKey
        var minutes: Int
        var target: Int?
    }

    private var lines: (goals: [Line], other: Int) {
        let today = calendar.day(Date())
        let start = calendar.monthStart(containing: today)
        let end = start.adding(days: calendar.daysInMonth(containing: today) - 1, calendar: calendar.calendar)
        let month = GoalHours.filter(sessions.map { $0.attributed(calendar: calendar) }, from: start, through: end)
        var links: [UUID: UUID] = [:]
        for p in priorities { if let g = p.goal?.id { links[p.id] = g } }
        let byGoal = GoalHours.minutesByGoal(month, priorityGoal: links)
        let goalLines = goals.map {
            Line(id: $0.id.uuidString, title: $0.title, emoji: $0.emoji, color: $0.color,
                 minutes: byGoal[$0.id] ?? 0, target: $0.targetMinutes)
        }
        let other = GoalHours.otherMinutes(month, goals: Set(goals.map(\.id)), priorityGoal: links)
        return (goalLines, other)
    }

    var body: some View {
        let data = lines
        let total = data.goals.map(\.minutes).reduce(0, +) + data.other
        let peak: Int = data.goals.map { max($0.minutes, $0.target ?? 0) }.max() ?? 1
        let scale = Double(max(1, peak, data.other))
        VStack(alignment: .leading, spacing: Space.m) {
            HStack(alignment: .firstTextBaseline) {
                Text("Where your hours went").font(MiloType.headline).foregroundStyle(Palette.ink)
                Spacer()
                Text(Date(), format: .dateTime.month(.wide)).font(MiloType.caption).foregroundStyle(Palette.inkSecondary)
            }
            if data.goals.isEmpty {
                HStack(alignment: .top, spacing: Space.s) {
                    MiloView(mood: .curious, size: 44)
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text("Give this month a goal and I'll show where your focus goes.")
                            .font(MiloType.callout)
                            .foregroundStyle(Palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button { router.tab = .plan } label: {
                            Label("Set a goal", systemImage: "flag")
                                .font(MiloType.chip)
                                .foregroundStyle(Palette.inkPillText)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 36)
                                .background(Capsule().fill(Palette.inkPill))
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                ForEach(data.goals) { line in
                    bar(title: Text(verbatim: "\(line.emoji) \(line.title)"), minutes: line.minutes, target: line.target,
                        color: line.color, scale: scale)
                }
                if data.other > 0 {
                    bar(title: Text("Other focus"), minutes: data.other, target: nil, color: nil, scale: scale)
                }
                if total > 0 {
                    let onGoals = total - data.other
                    Text("\(DurationText.short(minutes: onGoals)) of \(DurationText.short(minutes: total)) went to your goals.")
                        .font(MiloType.caption)
                        .foregroundStyle(Palette.inkSecondary)
                } else {
                    Text("Start a session on a goal and it'll fill in here.")
                        .font(MiloType.caption)
                        .foregroundStyle(Palette.inkSecondary)
                }
            }
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassBackground()
    }

    private func bar(title: Text, minutes: Int, target: Int?, color: ColorKey?, scale: Double) -> some View {
        let fill = color.map { $0.glyph.opacity(0.85) } ?? Palette.inkTertiary.opacity(0.55)
        let track = color.map(\.background) ?? Palette.hairline
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                title.font(MiloType.callout).foregroundStyle(Palette.ink).lineLimit(1)
                Spacer()
                Group {
                    if let target, target > 0 {
                        Text("\(DurationText.short(minutes: minutes)) / \(DurationText.short(minutes: target))")
                    } else {
                        Text(verbatim: DurationText.short(minutes: minutes))
                    }
                }
                .font(MiloType.count)
                .foregroundStyle(Palette.inkSecondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.hairline)
                    if let target, target > 0 {
                        // Target marker
                        Capsule().fill(track)
                            .frame(width: geo.size.width * CGFloat(min(1, Double(target) / scale)))
                    }
                    Capsule().fill(fill)
                        .frame(width: minutes == 0 ? 0 : max(8, geo.size.width * CGFloat(min(1, Double(minutes) / scale))))
                }
            }
            .frame(height: 8)
        }
        .accessibilityElement(children: .combine)
    }
}

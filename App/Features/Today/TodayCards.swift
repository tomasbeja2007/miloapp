import SwiftUI
import SwiftData
import MiloCore

/// Horizontally scrolling, dismissable cards at the top of Today: next block, this week's priorities, setup nudges.
struct TodayCards: View {
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Environment(ScreenTime.self) private var screenTime
    @Query private var priorities: [WeeklyPriority]
    @Query private var blocks: [BlockSchedule]
    @Query private var sessions: [FocusSession]
    @State private var showWidgetHelp = false

    init() {
        let week = AppSettings.shared.calendar.weekStart(containing: Date()).storageString
        _priorities = Query(filter: #Predicate<WeeklyPriority> { $0.weekStartRaw == week }, sort: \WeeklyPriority.sortIndex)
        _blocks = Query(sort: \BlockSchedule.sortIndex)
    }

    private enum Nudge: String, CaseIterable {
        case screenTime, apps, widget, block
    }

    private var nudges: [Nudge] {
        var list: [Nudge] = []
        if !screenTime.isAuthorized { list.append(.screenTime) }
        if screenTime.isAuthorized, SelectionVault.count(screenTime.distracting) == 0 { list.append(.apps) }
        if blocks.isEmpty { list.append(.block) }
        list.append(.widget)
        return list.filter { !settings.dismissedNudges.contains($0.rawValue) }
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { tl in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.s) {
                    if let card = blockCard(now: tl.date) { card }
                    if !priorities.isEmpty { prioritiesCard }
                    ForEach(nudges, id: \.self) { nudge in
                        nudgeCard(nudge)
                    }
                }
                .padding(.horizontal, Space.margin)
                .padding(.vertical, 4)
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollClipDisabled()
        }
        .sheet(isPresented: $showWidgetHelp) {
            WidgetHelpSheet {
                withAnimation(Motion.screen) { settings.dismissedNudges.append(Nudge.widget.rawValue) }
            }
        }
    }

    // MARK: Cards

    private func blockCard(now: Date) -> AnyView? {
        let cal = settings.calendar.calendar
        let statuses = blocks.filter(\.enabled).map { ($0, $0.window.status(at: now, calendar: cal)) }
        let active = statuses.first { if case .active = $0.1 { return true } else { return false } }
        let upcoming = statuses.compactMap { pair -> (BlockSchedule, Date)? in
            if case .upcoming(let start) = pair.1 { return (pair.0, start) } else { return nil }
        }.min { $0.1 < $1.1 }
        let fallback: (BlockSchedule, BlockStatus)? = upcoming.map { ($0.0, BlockStatus.upcoming(startsAt: $0.1)) }
        guard let pick = active ?? fallback else { return nil }
        let block = pick.0
        let status = pick.1
        let apps = block.usesDistractingSelection ? SelectionVault.count(screenTime.distracting) : (ScreenTime.decode(block.selectionData).map(SelectionVault.count) ?? 0)
        return AnyView(
            Button { router.tab = .focus } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Image(systemName: "shield.lefthalf.filled")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Palette.success)
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(ColorKey.mint.background))
                        Spacer()
                    }
                    Spacer(minLength: 0)
                    statusLine(status, now: now)
                        .font(MiloType.caption)
                        .foregroundStyle(isActive(status) ? Palette.success : Palette.inkSecondary)
                    Text(verbatim: "\(block.emoji) \(block.name)")
                        .font(MiloType.headline)
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                    Text("^[\(apps) app](inflect: true)")
                        .font(MiloType.caption)
                        .foregroundStyle(Palette.inkSecondary)
                }
                .padding(14)
                .frame(width: 176, height: 118, alignment: .topLeading)
                .glassBackground(radius: Radius.tile)
            }
            .buttonStyle(.plain)
        )
    }

    private func isActive(_ s: BlockStatus) -> Bool { if case .active = s { return true } else { return false } }

    private func statusLine(_ status: BlockStatus, now: Date) -> Text {
        switch status {
        case .active(let until):
            return Text("Active now · ends \(Text(until, format: .dateTime.hour().minute()))")
        case .upcoming(let start):
            return Text("Next block · \(RelativeSpanText.text(RelativeSpan.from(now, to: start)))")
        case .off:
            return Text("Off")
        }
    }

    /// Focus minutes this week that went toward this week's priorities.
    private var weekPriorityMinutes: Int {
        let ids = Set(priorities.map(\.id))
        let byPriority = GoalHours.minutesByPriority(sessions.map { $0.attributed(calendar: settings.calendar) })
        return byPriority.filter { ids.contains($0.key) }.map(\.value).reduce(0, +)
    }

    private var prioritiesCard: some View {
        let done = priorities.filter { $0.progress.isComplete }.count
        let avg = priorities.map { $0.progress.fraction }.reduce(0, +) / Double(max(1, priorities.count))
        return Button { router.tab = .plan } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: "sparkles")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(ColorKey.lavender.glyph)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Color.white.opacity(0.6)))
                    Spacer()
                    Text("\(done) of \(priorities.count)")
                        .font(MiloType.caption)
                        .foregroundStyle(ColorKey.lavender.text)
                }
                Spacer(minLength: 0)
                let minutes = weekPriorityMinutes
                Group {
                    if minutes > 0 {
                        Text("This week · \(DurationText.short(minutes: minutes)) focused")
                    } else {
                        Text("This week")
                    }
                }
                .font(MiloType.caption)
                .foregroundStyle(ColorKey.lavender.text)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                Text("Priorities").font(MiloType.headline).foregroundStyle(Palette.ink)
                ProgressBar(value: avg)
            }
            .padding(14)
            .frame(width: 176, height: 118, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous).fill(ColorKey.lavender.background))
        }
        .buttonStyle(.plain)
    }

    private func nudgeCard(_ nudge: Nudge) -> some View {
        let (title, icon, color): (LocalizedStringKey, String, ColorKey) = {
            switch nudge {
            case .screenTime: return ("Connect Screen Time", "hourglass", .mint)
            case .apps: return ("Pick your distracting apps", "apps.iphone", .lime)
            case .block: return ("Set up a focus block", "shield", .sky)
            case .widget: return ("Add a widget", "square.grid.2x2", .peach)
            }
        }()
        return ZStack(alignment: .topTrailing) {
            Button { act(nudge) } label: {
                VStack(alignment: .leading) {
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(color.glyph)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Color.white.opacity(0.6)))
                    Spacer(minLength: 0)
                    Text(title)
                        .font(MiloType.headline)
                        .foregroundStyle(Palette.ink)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
                .frame(width: 160, height: 118, alignment: .topLeading)
                .background(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous).fill(color.background))
            }
            .buttonStyle(.plain)
            Button {
                withAnimation(Motion.screen) { settings.dismissedNudges.append(nudge.rawValue) }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Palette.inkSecondary)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Dismiss"))
        }
    }

    private func act(_ nudge: Nudge) {
        switch nudge {
        case .screenTime:
            Task { _ = await screenTime.requestAuthorization() }
        case .apps, .block:
            router.tab = .focus
        case .widget:
            showWidgetHelp = true
        }
    }
}

/// "in 2h" / "in 45m" / "in 1d", localized.
enum RelativeSpanText {
    static func text(_ span: RelativeSpan) -> Text {
        switch span.unit {
        case .minutes: return Text("in \(span.value)m")
        case .hours: return Text("in \(span.value)h")
        case .days: return Text("in \(span.value)d")
        }
    }

    static func startsIn(_ span: RelativeSpan) -> Text {
        switch span.unit {
        case .minutes: return Text("Starts in \(span.value)m")
        case .hours: return Text("Starts in \(span.value)h")
        case .days: return Text("Starts in \(span.value)d")
        }
    }
}

/// How to add Milo to the Home Screen (apps can't add widgets themselves).
struct WidgetHelpSheet: View {
    var onDone: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            SheetHeader(title: "Add a widget", onClose: { dismiss() })
            HStack(spacing: Space.s) {
                MiloView(mood: .wave, size: 64)
                Text("Keep your next task and a one-tap focus button on your Home Screen.")
                    .font(MiloType.callout)
                    .foregroundStyle(Palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: Space.m) {
                step(1, "Touch and hold an empty spot on your Home Screen.")
                step(2, "Tap Edit, then Add Widget.")
                step(3, "Search for Milo and pick a size.")
            }
            .padding(Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassBackground()
            Spacer(minLength: 0)
            Button("Got it") {
                onDone()
                dismiss()
            }
            .buttonStyle(InkPillButtonStyle())
        }
        .padding(Space.margin)
        .background(OrbGlowBackground())
        .miloSheet([.medium, .large])
    }

    private func step(_ n: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
            Text(verbatim: "\(n)")
                .font(MiloType.count)
                .foregroundStyle(ColorKey.peach.text)
                .frame(width: 26, height: 26)
                .background(Circle().fill(ColorKey.peach.background))
            Text(text)
                .font(MiloType.body)
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

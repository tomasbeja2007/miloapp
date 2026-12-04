import SwiftUI
import SwiftData
import Charts
import DeviceActivity
import MiloCore

struct MiloTabView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(ScreenTime.self) private var screenTime
    @Environment(MilestoneService.self) private var milestoneService
    @Environment(\.modelContext) private var context
    @Query(sort: \MilestoneUnlock.unlockedAt) private var unlocks: [MilestoneUnlock]
    @Query private var sessions: [FocusSession]
    @Query private var doneTasks: [TaskItem]

    @State private var week: StatsService.Week?
    @State private var progress: [MilestoneProgress] = []
    @State private var showSettings = false
    @State private var selectedGem: MilestoneID?

    init() {
        _doneTasks = Query(filter: #Predicate<TaskItem> { $0.isDone == true })
    }

    private var calendar: MiloCalendar { settings.calendar }

    var body: some View {
        ZStack {
            OrbGlowBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: Space.l) {
                    HStack {
                        Spacer()
                        CircleIconButton(systemImage: "gearshape", label: "Settings") { showSettings = true }
                    }
                    hero
                    stats
                    chart
                    screenTimeCard
                    gems
                }
                .padding(.horizontal, Space.margin)
                .padding(.top, Space.xs)
                .padding(.bottom, Space.tabBarClearance)
            }
            .scrollIndicators(.hidden)
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(item: Binding(get: { selectedGem.map { RevealItem(id: $0) } }, set: { selectedGem = $0?.id })) { item in
            GemDetailSheet(milestone: item.id, progress: progress.first { $0.id == item.id }, unlock: unlocks.first { $0.milestone == item.id })
        }
        .task(id: "\(sessions.count)-\(doneTasks.count)-\(unlocks.count)") { reload() }
    }

    private func reload() {
        week = StatsService.week(context: context, calendar: calendar)
        progress = milestoneService.progress(context: context, calendar: calendar)
        milestoneService.evaluate(context: context, calendar: calendar)
    }

    // MARK: Hero

    private var mood: MiloMood {
        guard let week else { return .idle }
        if week.focusMinutesThisWeek == 0 && week.tasksDoneThisWeek == 0 { return .sleepy }
        if week.streak >= 5 { return .proud }
        if week.streak == 0 && Streaks.wasBroken(activeDays: week.activeDays, today: calendar.day(Date()), calendar: calendar.calendar) { return .supportive }
        return .happy
    }

    private var headline: LocalizedStringKey {
        guard let week else { return "Hi, \(settings.displayName)" }
        switch mood {
        case .sleepy: return "A quiet week so far"
        case .proud: return "A good week, \(settings.displayName)"
        case .supportive: return "New streak, fresh start"
        default: return week.tasksDoneThisWeek > 0 ? "Nice and steady" : "Hi, \(settings.displayName)"
        }
    }

    private var subline: LocalizedStringKey {
        guard let week else { return " " }
        switch mood {
        case .sleepy: return "No rush. One small thing is plenty."
        case .proud: return "You showed up ^[\(week.streak) day](inflect: true) in a row."
        case .supportive: return "I'm right here. One small thing today?"
        default: return "^[\(week.tasksDoneThisWeek) task](inflect: true) done this week."
        }
    }

    private var hero: some View {
        VStack(spacing: Space.xs) {
            MiloView(mood: mood, size: 150)
            Text(headline)
                .font(MiloType.displayL)
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
            Text(subline)
                .font(MiloType.callout)
                .foregroundStyle(Palette.inkSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, -Space.xl)
    }

    private var stats: some View {
        HStack(spacing: Space.s) {
            StatTile(value: "\(week?.streak ?? 0)", label: "streak")
            StatTile(value: String(format: "%.1fh", Double(week?.focusMinutesThisWeek ?? 0) / 60), label: "focus")
            StatTile(value: "\(week?.tasksDoneThisWeek ?? 0)", label: "done")
        }
    }

    // MARK: Chart

    private var chart: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack {
                Text("Focus minutes").font(MiloType.headline).foregroundStyle(Palette.ink)
                Spacer()
                Text("This week").font(MiloType.caption).foregroundStyle(Palette.inkSecondary)
            }
            let data = week?.minutesPerDay ?? []
            // Fixed scale: the week's busiest day, but never less than an hour, so one short session
            // doesn't fill the chart. Explicit yStart/yEnd keeps the track and the bar from stacking.
            let scaleMax = Double(FocusChartScale.maximum(for: data.map(\.minutes)))
            Chart(data) { item in
                let x = item.day.date(in: calendar.calendar)
                BarMark(x: .value("Day", x, unit: .day), yStart: .value("Start", 0), yEnd: .value("Track", scaleMax))
                    .foregroundStyle(Palette.hairline)
                    .cornerRadius(8, style: .continuous)
                if item.minutes > 0 {
                    BarMark(x: .value("Day", x, unit: .day), yStart: .value("Start", 0), yEnd: .value("Minutes", Double(item.minutes)))
                        .foregroundStyle(LinearGradient(colors: [Palette.progress, Palette.progress.opacity(0.55)], startPoint: .top, endPoint: .bottom))
                        .cornerRadius(8, style: .continuous)
                }
            }
            .chartYScale(domain: 0...scaleMax)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true)
                        .font(MiloType.micro)
                        .foregroundStyle(Palette.inkTertiary)
                }
            }
            .chartYAxis(.hidden)
            .frame(height: 130)
            .accessibilityLabel(Text("Focus minutes per day this week"))
        }
        .padding(Space.m)
        .glassBackground()
    }

    // MARK: Screen time

    @ViewBuilder
    private var screenTimeCard: some View {
        #if targetEnvironment(simulator)
        VStack(alignment: .leading, spacing: Space.xs) {
            Text("Screen time today").font(MiloType.headline).foregroundStyle(Palette.ink)
            Text("Shows on a real iPhone with Screen Time connected (not available in the Simulator).")
                .font(MiloType.caption)
                .foregroundStyle(Palette.inkSecondary)
        }
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassBackground()
        #else
        if screenTime.isAuthorized {
            VStack(alignment: .leading, spacing: Space.s) {
                Text("Screen time today").font(MiloType.headline).foregroundStyle(Palette.ink)
                DeviceActivityReport(.totalActivity, filter: todayFilter)
                    .frame(minHeight: 220)
            }
            .padding(Space.m)
            .glassBackground()
        } else if screenTime.wasRevoked {
            ReconnectCard()
        } else {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text("Screen time today").font(MiloType.headline).foregroundStyle(Palette.ink)
                Text("Connect Screen Time to see where today went. It stays on your phone.")
                    .font(MiloType.caption)
                    .foregroundStyle(Palette.inkSecondary)
                Button("Connect Screen Time") { Task { _ = await screenTime.requestAuthorization() } }
                    .buttonStyle(InkPillButtonStyle(height: 40))
                    .fixedSize()
                    .padding(.top, 4)
            }
            .padding(Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassBackground()
        }
        #endif
    }

    private var todayFilter: DeviceActivityFilter {
        let start = calendar.calendar.startOfDay(for: Date())
        let end = calendar.calendar.date(byAdding: .day, value: 1, to: start) ?? Date()
        return DeviceActivityFilter(segment: .daily(during: DateInterval(start: start, end: end)), users: .all, devices: .init([.iPhone]))
    }

    // MARK: Gems

    private var gems: some View {
        let unlocked = Set(unlocks.compactMap(\.milestone))
        return VStack(alignment: .leading, spacing: Space.s) {
            HStack {
                Text("Milo's gems").font(MiloType.title).foregroundStyle(Palette.ink)
                Spacer()
                Text("\(unlocked.count) of \(MilestoneID.allCases.count)").font(MiloType.caption).foregroundStyle(Palette.inkSecondary)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: Space.s) {
                ForEach(MilestoneID.allCases) { id in
                    let isUnlocked = unlocked.contains(id)
                    let p = progress.first { $0.id == id }
                    Button { selectedGem = id } label: {
                        VStack(spacing: 0) {
                            GemView(milestone: id, size: 60, locked: !isUnlocked, animated: false)
                            GemPedestal(width: 58).padding(.top, -8)
                            Text(id.title).font(MiloType.caption.weight(.semibold)).foregroundStyle(Palette.ink)
                                .lineLimit(1).minimumScaleFactor(0.8)
                            Group {
                                if isUnlocked, let at = unlocks.first(where: { $0.milestone == id })?.unlockedAt {
                                    Text(at, format: .dateTime.month(.abbreviated).day())
                                } else if let p {
                                    Text(verbatim: "\(p.current)/\(p.target)")
                                }
                            }
                            .font(MiloType.micro)
                            .foregroundStyle(Palette.inkTertiary)
                        }
                        .padding(.vertical, Space.s)
                        .frame(maxWidth: .infinity)
                        .glassBackground(radius: Radius.row)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct ReconnectCard: View {
    @Environment(ScreenTime.self) private var screenTime
    var body: some View {
        HStack(spacing: Space.s) {
            MiloView(mood: .supportive, size: 52)
            VStack(alignment: .leading, spacing: 4) {
                Text("Screen Time was disconnected").font(MiloType.headline).foregroundStyle(Palette.ink)
                Text("Blocks and shields are paused until you reconnect.").font(MiloType.caption).foregroundStyle(Palette.inkSecondary)
                Button("Reconnect") { Task { _ = await screenTime.requestAuthorization() } }
                    .buttonStyle(InkPillButtonStyle(height: 40))
                    .fixedSize()
                    .padding(.top, 4)
            }
        }
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassBackground()
    }
}

struct GemDetailSheet: View {
    let milestone: MilestoneID
    let progress: MilestoneProgress?
    let unlock: MilestoneUnlock?

    var body: some View {
        VStack(spacing: Space.m) {
            GemView(milestone: milestone, size: 140, locked: unlock == nil)
                .padding(.top, Space.xl)
            Text(milestone.title).font(MiloType.displayL).foregroundStyle(Palette.ink)
            Text(milestone.detail).font(MiloType.callout).foregroundStyle(Palette.inkSecondary).multilineTextAlignment(.center)
            if let unlock {
                Label { Text("Unlocked \(Text(unlock.unlockedAt, format: .dateTime.day().month().year()))") } icon: { Image(systemName: "checkmark.seal.fill") }
                    .font(MiloType.caption).foregroundStyle(Palette.success)
            } else if let progress {
                VStack(spacing: Space.xs) {
                    ProgressBar(value: progress.fraction)
                    Text(verbatim: "\(progress.current)/\(progress.target)").font(MiloType.caption).foregroundStyle(Palette.inkSecondary)
                }
                .padding(.horizontal, Space.xxl)
            }
            Spacer(minLength: 0)
        }
        .padding(Space.margin)
        .miloSheet([.medium])
    }
}

/// Full-screen gem reveal: rotating gem, glow pulse, confetti.
struct GemRevealView: View {
    let milestone: MilestoneID
    var onDone: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spin = 0.0
    @State private var shown = false
    @State private var confetti = 0

    var body: some View {
        ZStack {
            DuskBackground()
            VStack(spacing: Space.m) {
                HStack {
                    Button { close() } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                            .frame(width: 44, height: 44).glassBackground(radius: 22)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Close"))
                    Spacer()
                }
                Spacer()
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [Palette.duskAccent.opacity(shown ? 0.3 : 0), .clear], center: .center, startRadius: 0, endRadius: 150))
                        .frame(width: 300, height: 300)
                        .scaleEffect(shown ? 1 : 0.4)
                    GemView(milestone: milestone, size: 200)
                        .rotation3DEffect(.degrees(spin), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                        .scaleEffect(shown ? 1 : 0.3)
                        .opacity(shown ? 1 : 0)
                }
                Ellipse()
                    .fill(RadialGradient(colors: [Palette.duskAccent.opacity(0.32), .clear], center: .center, startRadius: 0, endRadius: 110))
                    .frame(width: 220, height: 46)
                    .padding(.top, -Space.l)
                Text("New gem").microStyle().foregroundStyle(Palette.duskAccent).padding(.top, Space.m)
                Text(milestone.title).font(MiloType.displayL).foregroundStyle(.white)
                Text(milestone.unlockLine)
                    .font(MiloType.callout)
                    .foregroundStyle(Palette.duskTextSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Space.xl)
                Spacer()
                Button("Lovely") { close() }.buttonStyle(LightPillButtonStyle())
            }
            .padding(Space.margin)
            ConfettiView(trigger: confetti).ignoresSafeArea()
        }
        .environment(\.moodScene, .dusk)
        .environment(\.colorScheme, .dark)
        .onAppear {
            withAnimation(Motion.celebrate) { shown = true }
            if !reduceMotion {
                withAnimation(.smooth(duration: 1.6)) { spin = 360 }
            }
            confetti += 1
            Haptics.success()
        }
    }

    private func close() {
        onDone()
        dismiss()
    }
}

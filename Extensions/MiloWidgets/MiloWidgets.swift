import WidgetKit
import SwiftUI
import AppIntents
import ActivityKit
import MiloCore

@main
struct MiloWidgetsBundle: WidgetBundle {
    var body: some Widget {
        NextTaskWidget()
        TodayTasksWidget()
        StartFocusWidget()
        FocusLockScreenWidget()
        FocusLiveActivity()
        StartFocusControl()
    }
}

// MARK: - Timeline

nonisolated struct MiloEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let state: SharedState

    static func current(at date: Date = Date()) -> MiloEntry {
        let store = AppGroup.store
        let snapshot = store.loadSnapshot() ?? WidgetSnapshot(day: DayKey(date, calendar: .current))
        return MiloEntry(date: date, snapshot: snapshot, state: store.loadState())
    }

    static var placeholder: MiloEntry {
        let day = DayKey(Date(), calendar: .current)
        let tasks = [
            WidgetSnapshot.Task(id: UUID(), title: String(localized: "Stretch"), emoji: "🧘", colorKey: .mint, durationMinutes: 10, timeOfDay: .morning, isDone: true),
            WidgetSnapshot.Task(id: UUID(), title: String(localized: "Chapter 4 notes"), emoji: "📚", colorKey: .lavender, durationMinutes: 45, timeOfDay: .anytime, isDone: false),
            WidgetSnapshot.Task(id: UUID(), title: String(localized: "Evening run"), emoji: "🏃", colorKey: .mint, durationMinutes: 30, timeOfDay: .evening, isDone: false),
        ]
        return MiloEntry(date: Date(), snapshot: WidgetSnapshot(day: day, tasks: tasks, streak: 6, focusMinutesToday: 50), state: SharedState())
    }

    /// Whether the snapshot is for today (otherwise the app hasn't refreshed yet today).
    var isToday: Bool { snapshot.day == DayKey(date, calendar: .current) }
    var tasks: [WidgetSnapshot.Task] { isToday ? snapshot.tasks : [] }
    var nextTask: WidgetSnapshot.Task? { isToday ? snapshot.nextTask : nil }
}

nonisolated struct MiloProvider: TimelineProvider {
    func placeholder(in context: Context) -> MiloEntry { .placeholder }

    func getSnapshot(in context: Context, completion: @escaping (MiloEntry) -> Void) {
        completion(context.isPreview ? .placeholder : .current())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MiloEntry>) -> Void) {
        let now = Date()
        let entry = MiloEntry.current(at: now)
        var refresh = now.addingTimeInterval(30 * 60)
        if let s = entry.state.activeSession(at: now) { refresh = min(refresh, s.endsAt.addingTimeInterval(1)) }
        if let block = entry.snapshot.nextBlock {
            if block.startsAt > now { refresh = min(refresh, block.startsAt) }
            if block.endsAt > now { refresh = min(refresh, block.endsAt) }
        }
        let midnight = Calendar.current.startOfDay(for: now.addingTimeInterval(86_400))
        refresh = min(refresh, midnight)
        completion(Timeline(entries: [entry], policy: .after(refresh)))
    }
}

// MARK: - Shared bits

struct WidgetCanvas: View {
    var body: some View {
        ZStack {
            Palette.canvas
            RadialGradient(colors: [Palette.glowSage, .clear], center: .topLeading, startRadius: 0, endRadius: 220)
            RadialGradient(colors: [Palette.glowMint.opacity(0.8), .clear], center: .topTrailing, startRadius: 0, endRadius: 180)
        }
    }
}

struct WidgetCheck: View {
    let task: WidgetSnapshot.Task
    var body: some View {
        Button(intent: CompleteTaskIntent(taskID: task.id)) {
            ZStack {
                Circle().strokeBorder(task.isDone ? Palette.ink : Palette.inkTertiary, lineWidth: 1.6)
                    .background(Circle().fill(task.isDone ? Palette.ink : .clear))
                if task.isDone {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Palette.canvas)
                }
            }
            .frame(width: 24, height: 24)
        }
        .buttonStyle(.plain)
        .disabled(task.isDone)
        .accessibilityLabel(task.isDone ? Text("Done") : Text("Mark as done"))
    }
}

struct WidgetTaskLine: View {
    let task: WidgetSnapshot.Task
    var body: some View {
        HStack(spacing: 8) {
            Text(verbatim: task.emoji.hasPrefix("sf:") ? "•" : task.emoji)
                .font(.system(size: 14))
                .frame(width: 28, height: 28)
                .background(Circle().fill(task.colorKey.background))
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: task.title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(task.isDone ? Palette.inkTertiary : Palette.ink)
                    .strikethrough(task.isDone)
                    .lineLimit(1)
                if let m = task.durationMinutes {
                    Text(verbatim: DurationText.short(minutes: m)).font(.system(size: 11, weight: .medium, design: .rounded)).foregroundStyle(Palette.inkSecondary)
                }
            }
            Spacer(minLength: 4)
            WidgetCheck(task: task)
        }
    }
}

// MARK: - Small: next task

struct NextTaskWidget: Widget {
    let kind = "MiloNextTask"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MiloProvider()) { entry in
            NextTaskView(entry: entry)
                .containerBackground(for: .widget) { WidgetCanvas() }
                .widgetURL(URL(string: "milo://today"))
        }
        .configurationDisplayName("Next task")
        .description("Your next thing, with a check you can tap.")
        .supportedFamilies([.systemSmall])
    }
}

struct NextTaskView: View {
    let entry: MiloEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Up next").font(.system(size: 11, weight: .semibold, design: .rounded)).textCase(.uppercase).foregroundStyle(Palette.inkSecondary)
                Spacer()
                MiloView(mood: entry.nextTask == nil ? .happy : .idle, size: 30, animated: false, showsShadow: false)
            }
            Spacer(minLength: 0)
            if let task = entry.nextTask {
                Text(verbatim: task.emoji.hasPrefix("sf:") ? "✨" : task.emoji).font(.system(size: 24))
                Text(verbatim: task.title)
                    .font(MiloType.serif(22, relativeTo: .title3))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(2)
                HStack {
                    if let m = task.durationMinutes {
                        Text(verbatim: DurationText.short(minutes: m)).font(.system(size: 12, weight: .medium, design: .rounded)).foregroundStyle(Palette.inkSecondary)
                    }
                    Spacer()
                    WidgetCheck(task: task)
                }
            } else {
                Text(entry.tasks.isEmpty ? "A clear day." : "All done. Lovely.")
                    .font(MiloType.serif(22, relativeTo: .title3))
                    .foregroundStyle(Palette.ink)
            }
        }
    }
}

// MARK: - Medium: today's tasks

struct TodayTasksWidget: Widget {
    let kind = "MiloToday"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MiloProvider()) { entry in
            TodayTasksView(entry: entry)
                .containerBackground(for: .widget) { WidgetCanvas() }
                .widgetURL(URL(string: "milo://today"))
        }
        .configurationDisplayName("Today")
        .description("Today's tasks, checkable from your Home Screen.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct TodayTasksView: View {
    let entry: MiloEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let limit = family == .systemLarge ? 7 : 3
        let open = entry.tasks.filter { !$0.isDone }
        let shown = Array((open + entry.tasks.filter(\.isDone)).prefix(limit))
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(entry.date, format: .dateTime.weekday(.wide))
                    .font(MiloType.serif(24, relativeTo: .title2))
                    .foregroundStyle(Palette.ink)
                Spacer()
                Text("\(entry.snapshot.doneCount)/\(entry.tasks.count)")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.inkSecondary)
            }
            if shown.isEmpty {
                HStack {
                    MiloView(mood: .curious, size: 44, animated: false, showsShadow: false)
                    Text("A clear day. What's one thing that would make it count?")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Palette.inkSecondary)
                }
                Spacer(minLength: 0)
            } else {
                ForEach(shown) { WidgetTaskLine(task: $0) }
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - Small: start focus + next block

struct StartFocusWidget: Widget {
    let kind = "MiloStartFocus"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MiloProvider()) { entry in
            StartFocusView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(colors: [Palette.duskTop, Palette.duskBottom, Palette.duskGlowMoss], startPoint: .top, endPoint: .bottom)
                }
        }
        .configurationDisplayName("Start focus")
        .description("One tap into focus, plus your next block.")
        .supportedFamilies([.systemSmall])
    }
}

struct StartFocusView: View {
    let entry: MiloEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            MiloView(mood: entry.state.activeSession(at: entry.date) == nil ? .meditating : .sleepy, size: 44, animated: false, showsShadow: false)
            Spacer(minLength: 0)
            if let s = entry.state.activeSession(at: entry.date) {
                Text(verbatim: s.modeName).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.7))
                Text(timerInterval: entry.date...max(entry.date, s.endsAt), countsDown: true)
                    .font(.system(size: 28, weight: .light).monospacedDigit())
                    .foregroundStyle(.white)
            } else {
                if let block = entry.snapshot.nextBlock {
                    Text(verbatim: "\(block.emoji) \(block.name) · \(block.startsAt.formatted(date: .omitted, time: .shortened))")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                }
                Button(intent: StartFocusIntent()) {
                    Label("Start focus", systemImage: "play.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color(hex: 0x1D2420))
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(Capsule().fill(Palette.duskAccent))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Lock Screen

struct FocusLockScreenWidget: Widget {
    let kind = "MiloLockScreen"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MiloProvider()) { entry in
            LockScreenView(entry: entry)
                .containerBackground(for: .widget) { Color.clear }
                .widgetURL(URL(string: "milo://focus"))
        }
        .configurationDisplayName("Focus")
        .description("Your current session or next block.")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

struct LockScreenView: View {
    let entry: MiloEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let session = entry.state.activeSession(at: entry.date)
        switch family {
        case .accessoryCircular:
            if let session {
                ProgressView(timerInterval: session.clock.startedAt...max(session.clock.startedAt.addingTimeInterval(1), session.endsAt), countsDown: true) {
                    Image(systemName: "leaf")
                }
                .progressViewStyle(.circular)
            } else {
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "leaf.fill").font(.system(size: 20, weight: .medium))
                }
            }
        case .accessoryInline:
            if let session {
                Text("\(Image(systemName: "leaf.fill")) \(session.modeName) · \(Text(timerInterval: entry.date...max(entry.date, session.endsAt), countsDown: true))")
            } else if let block = entry.snapshot.nextBlock {
                Text(verbatim: "\(block.emoji) \(block.name) \(block.startsAt.formatted(date: .omitted, time: .shortened))")
            } else {
                Text("Milo · ready when you are")
            }
        default:
            VStack(alignment: .leading, spacing: 2) {
                if let session {
                    Text(verbatim: "\(session.modeEmoji) \(session.modeName)").font(.headline)
                    Text(timerInterval: entry.date...max(entry.date, session.endsAt), countsDown: true)
                        .font(.system(size: 22, weight: .light).monospacedDigit())
                } else if let block = entry.snapshot.nextBlock {
                    Text("Next block").font(.caption).foregroundStyle(.secondary)
                    Text(verbatim: "\(block.emoji) \(block.name)").font(.headline)
                    Text(block.startsAt, style: .time).font(.caption)
                } else if let task = entry.nextTask {
                    Text("Up next").font(.caption).foregroundStyle(.secondary)
                    Text(verbatim: task.title).font(.headline).lineLimit(2)
                } else {
                    Text("Milo").font(.headline)
                    Text("Ready when you are").font(.caption)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Live Activity + Dynamic Island

struct FocusLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusActivityAttributes.self) { context in
            LiveActivityLockView(context: context)
                .activityBackgroundTint(Palette.duskTop.opacity(0.92))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        MiloView(mood: .sleepy, size: 34, animated: false, showsShadow: false)
                        Text(verbatim: context.attributes.modeName).font(.system(size: 13, weight: .semibold, design: .rounded)).lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    TimerText(state: context.state)
                        .font(.system(size: 26, weight: .light).monospacedDigit())
                        .foregroundStyle(Palette.duskAccent)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        if let task = context.state.linkedTask {
                            Text("Focusing on \(task)").font(.system(size: 13)).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                        }
                        Spacer()
                        Button(intent: ExtendFocusIntent()) {
                            Label("+5 min", systemImage: "plus").font(.system(size: 13, weight: .semibold))
                        }
                        .tint(Palette.duskAccent)
                    }
                }
            } compactLeading: {
                MiloView(mood: .sleepy, size: 22, animated: false, showsShadow: false)
            } compactTrailing: {
                TimerText(state: context.state)
                    .font(.system(size: 14, weight: .medium).monospacedDigit())
                    .foregroundStyle(Palette.duskAccent)
                    .frame(maxWidth: 52)
            } minimal: {
                MiloView(mood: .sleepy, size: 20, animated: false, showsShadow: false)
            }
            .keylineTint(Palette.duskAccent)
        }
    }
}

struct TimerText: View {
    let state: FocusActivityAttributes.ContentState
    var body: some View {
        if let paused = state.pausedRemaining {
            Text(verbatim: DurationText.clock(seconds: paused))
        } else {
            Text(timerInterval: Date()...max(Date(), state.endsAt), countsDown: true)
                .multilineTextAlignment(.trailing)
        }
    }
}

struct LiveActivityLockView: View {
    let context: ActivityViewContext<FocusActivityAttributes>

    var body: some View {
        HStack(spacing: 14) {
            MiloView(mood: .sleepy, size: 54, animated: false, showsShadow: false)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "\(context.attributes.modeEmoji) \(context.attributes.modeName)")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.75))
                TimerText(state: context.state)
                    .font(.system(size: 34, weight: .light).monospacedDigit())
                    .foregroundStyle(.white)
                if let task = context.state.linkedTask {
                    Text("Focusing on \(task)").font(.system(size: 12)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                }
            }
            Spacer()
            Button(intent: ExtendFocusIntent()) {
                Text("+5 min").font(.system(size: 13, weight: .semibold))
            }
            .tint(Palette.duskAccent)
        }
        .padding(16)
    }
}

// MARK: - Control Center

struct StartFocusControl: ControlWidget {
    static let kind = "MiloStartFocusControl"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: StartFocusIntent()) {
                Label("Start Focus", systemImage: "leaf.fill")
            }
        }
        .displayName("Start Focus")
        .description("Opens Milo, ready to focus.")
    }
}

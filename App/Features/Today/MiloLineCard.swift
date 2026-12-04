import SwiftUI
import SwiftData
import MiloCore

/// Top of Today: one line from Milo when there's something useful to say, then the usual cards.
/// The message takes the place of the setup nudges only; the block and priorities cards stay.
struct TodayTop: View {
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Query private var tasks: [TaskItem]

    init() {
        let today = AppSettings.shared.calendar.day(Date()).storageString
        _tasks = Query(filter: #Predicate<TaskItem> { $0.dayRaw == today }, sort: \TaskItem.sortIndex)
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { tl in
            let message = MiloLine.pick(tasks: tasks.map {
                MiloLine.Task(id: $0.id, title: $0.title, isDone: $0.isDone, isLinked: $0.isLinked, scheduledTime: $0.scheduledTime)
            }, now: tl.date)
            VStack(alignment: .leading, spacing: Space.s) {
                if let message {
                    MiloLineCard(message: message, action: action(for: message))
                        .padding(.horizontal, Space.margin)
                        .transition(.opacity)
                }
                TodayCards(showsNudges: message == nil)
            }
            .animation(Motion.screen, value: message)
        }
    }

    private func action(for message: MiloLine.Message) -> (() -> Void)? {
        switch message {
        case .upNext(let id, _):
            let minutes = tasks.first { $0.id == id }?.durationMinutes
            return { router.openFocus(taskID: id, minutes: minutes) }
        case .stillOpen(let id, _):
            return { router.openFocus(taskID: id, minutes: LinkedTaskDefaults.smallStepMinutes) }
        case .nothingPlanned:
            return { router.quickAdd(day: settings.calendar.day(Date())) }
        case .allDone:
            return nil
        }
    }
}

/// Small Milo + one sentence + (at most) one action.
struct MiloLineCard: View {
    var message: MiloLine.Message
    var action: (() -> Void)?

    var body: some View {
        HStack(spacing: Space.s) {
            MiloView(mood: mood, size: 52)
            VStack(alignment: .leading, spacing: Space.xs) {
                line
                    .font(MiloType.body)
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let action, let buttonTitle {
                    Button(buttonTitle, action: action)
                        .buttonStyle(InkPillButtonStyle(height: 40))
                        .fixedSize()
                }
            }
            Spacer(minLength: 0)
        }
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassBackground()
        .accessibilityElement(children: .contain)
    }

    private var mood: MiloMood {
        switch message {
        case .upNext: return .wave
        case .stillOpen: return .supportive
        case .allDone: return .happy
        case .nothingPlanned: return .curious
        }
    }

    private var line: Text {
        switch message {
        case .upNext(_, let title): return Text("\(title) is up next. Start now?")
        case .stillOpen(_, let title): return Text("\(title) is still open. Just 10 minutes?")
        case .allDone: return Text("All done. Nice.")
        case .nothingPlanned: return Text("What's one thing for today?")
        }
    }

    private var buttonTitle: LocalizedStringKey? {
        switch message {
        case .upNext: return "Start now"
        case .stillOpen: return "Start 10 min"
        case .nothingPlanned: return "Add one thing"
        case .allDone: return nil
        }
    }
}

/// "Yesterday's Budget slipped." Moving or shrinking it holds the streak (kept once it's done today).
struct MissedDayCard: View {
    var title: String
    var move: () -> Void
    var shrink: () -> Void
    var drop: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(spacing: Space.s) {
                MiloView(mood: .supportive, size: 44)
                Text("Yesterday's \(title) slipped. Move it to today, or make it smaller?")
                    .font(MiloType.body)
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: Space.xs) {
                Button("Move to today", action: move)
                    .buttonStyle(InkPillButtonStyle(height: 44))
                Button("Make it 10 min", action: shrink)
                    .buttonStyle(InkPillButtonStyle(height: 44))
            }
            Button("Drop it", action: drop)
                .buttonStyle(GhostButtonStyle())
        }
        .padding(Space.m)
        .glassBackground()
    }
}

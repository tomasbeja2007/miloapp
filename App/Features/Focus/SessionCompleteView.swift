import SwiftUI
import SwiftData
import MiloCore

/// Celebration after a finished session: Milo cheering, stats, streak, any new gem, Done / Another round.
struct SessionCompleteView: View {
    let summary: SessionSummary
    @Environment(FocusSessionEngine.self) private var engine
    @Environment(MilestoneService.self) private var milestones
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var confetti = 0
    /// Optional wrap-up: the user may mark what they worked on as done. Never required to leave.
    @State private var markedDone = false
    /// Gems earned by marking done here; revealed after the celebration closes.
    @State private var earnedHere: [MilestoneID] = []
    @State private var mood: MiloMood = .proud
    @State private var appeared = false

    var body: some View {
        ZStack {
            DuskBackground()
            VStack(spacing: Space.l) {
                Spacer(minLength: Space.l)
                MiloView(mood: mood, size: 170)
                    .scaleEffect(appeared ? 1 : 0.6)
                    .opacity(appeared ? 1 : 0)
                VStack(spacing: Space.xs) {
                    Text("That's ^[\(summary.focusedMinutes) minute](inflect: true) of real focus.")
                        .font(MiloType.displayL)
                        .multilineTextAlignment(.center)
                    if let title = summary.towardTitle {
                        Text("+\(DurationText.short(minutes: summary.focusedMinutes)) toward \(title)")
                            .font(MiloType.headline)
                            .multilineTextAlignment(.center)
                        if let total = summary.towardTotalMinutes, total > summary.focusedMinutes {
                            Text("\(DurationText.short(minutes: total)) on it so far.")
                                .font(MiloType.callout)
                                .foregroundStyle(Palette.duskTextSecondary)
                        }
                    } else {
                        Text("Nicely done.")
                            .font(MiloType.callout)
                            .foregroundStyle(Palette.duskTextSecondary)
                    }
                }
                .padding(.horizontal, Space.l)
                HStack(spacing: Space.s) {
                    StatTile(value: DurationText.short(minutes: summary.focusedMinutes), label: "focused")
                    StatTile(value: "\(summary.streak)", label: "streak")
                    StatTile(value: "\(summary.blockedCount)", label: "blocked")
                }
                ForEach(summary.newMilestones) { m in
                    HStack(spacing: Space.s) {
                        GemView(milestone: m, size: 52)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("New gem: \(Text(m.title))").font(MiloType.headline)
                            Text(m.detail).font(MiloType.caption).foregroundStyle(Palette.duskTextSecondary)
                        }
                        Spacer()
                    }
                    .padding(Space.m)
                    .glassBackground()
                }
                if let finishable {
                    Button { markDone() } label: {
                        HStack(spacing: Space.xs) {
                            Image(systemName: markedDone ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 18, weight: .medium))
                                .contentTransition(.symbolEffect(.replace))
                            Group {
                                if markedDone { Text("Marked done") } else { Text(finishable) }
                            }
                                .font(MiloType.body)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                            if !markedDone {
                                Text("Optional").font(MiloType.caption).foregroundStyle(Palette.duskTextSecondary)
                            }
                        }
                        .padding(.horizontal, Space.m)
                        .frame(minHeight: 52)
                        .glassBackground(radius: Radius.row)
                    }
                    .buttonStyle(.plain)
                    .disabled(markedDone)
                    .accessibilityHint(Text("Optional. You can also just tap Done."))
                }
                Spacer()
                Button("Done") { close(again: false) }
                    .buttonStyle(LightPillButtonStyle())
                Button("Another round") { close(again: true) }
                    .buttonStyle(GhostButtonStyle(color: Palette.duskTextSecondary))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, Space.margin)
            .padding(.bottom, Space.s)
            ConfettiView(trigger: confetti).ignoresSafeArea()
        }
        .environment(\.moodScene, .dusk)
        .environment(\.colorScheme, .dark)
        .onAppear {
            withAnimation(Motion.celebrate) { appeared = true }
            confetti += 1
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(250))
                mood = .cheering
            }
        }
    }

    /// "Finished Study?" when the session was on a task (or a priority) that isn't done yet.
    private var finishable: LocalizedStringKey? {
        if let id = summary.linkedTaskID,
           let task = try? context.fetch(FetchDescriptor<TaskItem>(predicate: #Predicate { $0.id == id })).first {
            if task.isDone && !markedDone { return nil }
            return "Finished \(task.title)? Mark it done"
        }
        if let id = summary.priorityID,
           let priority = try? context.fetch(FetchDescriptor<WeeklyPriority>(predicate: #Predicate { $0.id == id })).first {
            if priority.manualDone && !markedDone { return nil }
            return "Wrapped up \(priority.title) for the week? Mark it done"
        }
        return nil
    }

    private func markDone() {
        if let id = summary.linkedTaskID,
           let task = try? context.fetch(FetchDescriptor<TaskItem>(predicate: #Predicate { $0.id == id })).first {
            TaskRepository.setDone(task, true)
        } else if let id = summary.priorityID,
                  let priority = try? context.fetch(FetchDescriptor<WeeklyPriority>(predicate: #Predicate { $0.id == id })).first {
            priority.manualDone = true
            MiloStore.save()
        }
        withAnimation(Motion.check) { markedDone = true }
        Haptics.success()
        earnedHere += MilestoneService.shared.evaluate(queueReveal: false)
    }

    private func close(again: Bool) {
        let config = summary.config
        // Let the gem reveal follow once the celebration is gone.
        milestones.pendingReveal.append(contentsOf: summary.newMilestones + earnedHere)
        engine.dismissCompletion()
        dismiss()
        if again, let config {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(450))
                engine.start(config)
            }
        }
    }
}

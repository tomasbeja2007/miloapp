import SwiftUI
import MiloCore

/// Celebration after a finished session: Milo cheering, stats, streak, any new gem, Done / Another round.
struct SessionCompleteView: View {
    let summary: SessionSummary
    @Environment(FocusSessionEngine.self) private var engine
    @Environment(MilestoneService.self) private var milestones
    @Environment(\.dismiss) private var dismiss
    @State private var confetti = 0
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
                    Text("Nicely done.")
                        .font(MiloType.callout)
                        .foregroundStyle(Palette.duskTextSecondary)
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

    private func close(again: Bool) {
        let config = summary.config
        // Let the gem reveal follow once the celebration is gone.
        milestones.pendingReveal.append(contentsOf: summary.newMilestones)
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

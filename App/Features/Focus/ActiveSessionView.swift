import SwiftUI
import MiloCore

/// Dusk: immersive, deeper and moodier. Huge digits, breathing background, Milo dozing.
struct ActiveSessionView: View {
    @Environment(FocusSessionEngine.self) private var engine
    @Environment(AppSettings.self) private var settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showLeave = false
    @State private var showSounds = false
    @State private var showEmergency = false
    @State private var digitsIn = false

    var body: some View {
        ZStack {
            DuskBackground()
            if let session = engine.session {
                TimelineView(.periodic(from: .now, by: 1)) { tl in
                    content(session, now: tl.date)
                        .onChange(of: tl.date) { _, now in engine.tick(now: now) }
                }
            }
        }
        .environment(\.moodScene, .dusk)
        .environment(\.colorScheme, .dark)
        .sheet(isPresented: $showLeave) {
            LeaveEarlySheet(onLeave: {
                showLeave = false
                engine.endEarly()
            }, onEmergency: {
                showLeave = false
                showEmergency = true
            })
        }
        .sheet(isPresented: $showSounds) { SoundPickerSheet() }
        .fullScreenCover(isPresented: $showEmergency) { EmergencyUnlockView() }
        .onAppear {
            withAnimation(reduceMotion ? .easeOut(duration: 0.3) : .smooth(duration: 0.9).delay(0.35)) { digitsIn = true }
        }
    }

    @ViewBuilder
    private func content(_ s: SharedState.Session, now: Date) -> some View {
        let remaining = s.clock.remaining(at: now)
        let progress = s.clock.progress(at: now)
        VStack(spacing: 0) {
            HStack {
                Button { showSounds = true } label: {
                    Label(settings.focusSound.title, systemImage: settings.focusSound == .off ? "speaker.slash" : "waveform")
                        .font(MiloType.chip)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 36)
                        .glassBackground(radius: 18)
                }
                .buttonStyle(.plain)
                Spacer()
                HStack(spacing: 6) {
                    Text(verbatim: s.modeEmoji)
                    Text(verbatim: s.modeName).font(MiloType.chip)
                    if s.hardMode { Image(systemName: "lock.fill").font(.system(size: 11, weight: .semibold)) }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .glassBackground(radius: 18)
            }
            .padding(.horizontal, Space.margin)
            .padding(.top, Space.s)

            Spacer(minLength: Space.l)

            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Color(hex: 0xA0DCB4, opacity: 0.22), Color(hex: 0x508C6E, opacity: 0.08), .clear],
                                         center: .center, startRadius: 0, endRadius: 160))
                    .frame(width: 320, height: 320)
                Circle()
                    .stroke(Color.white.opacity(0.08), lineWidth: 3)
                    .frame(width: 224, height: 224)
                Circle()
                    .trim(from: 0, to: 1 - progress)
                    .stroke(Palette.duskAccent.opacity(0.78), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 224, height: 224)
                    .animation(.linear(duration: 1), value: progress)
                MiloView(mood: s.clock.isPaused ? .idle : (s.clock.plannedFocusSeconds > 3000 ? .meditating : .sleepy), size: 140)
            }
            .accessibilityHidden(true)

            Text(verbatim: DurationText.clock(seconds: remaining))
                .font(MiloType.timer(92))
                .tracking(-3)
                .foregroundStyle(.white)
                .contentTransition(.numericText(countsDown: true))
                .animation(.smooth(duration: 0.4), value: Int(remaining))
                .blur(radius: digitsIn ? 0 : 12)
                .opacity(digitsIn ? 1 : 0)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .padding(.top, Space.l)
                .accessibilityLabel(Text("\(Int(remaining / 60)) minutes left"))

            Group {
                if let title = s.linkedTaskTitle {
                    Text("Focusing on \(Text(title).italic())")
                } else if s.clock.isPaused {
                    Text("Paused. Take a breath.")
                } else {
                    Text("Ends at \(Text(s.endsAt, format: .dateTime.hour().minute()))")
                }
            }
            .font(MiloType.serif(22, relativeTo: .title3))
            .foregroundStyle(Palette.duskTextSecondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, Space.xl)
            .padding(.top, Space.xxs)

            HStack(spacing: Space.s) {
                pill("+5 min", systemImage: "plus") { engine.extend(minutes: 5) }
                if !s.hardMode {
                    if s.clock.isPaused {
                        pill("Resume", systemImage: "play.fill") { engine.resume() }
                    } else {
                        pill("Pause", systemImage: "pause.fill") { engine.pause() }
                    }
                }
            }
            .padding(.top, Space.xl)

            Button("End session") { showLeave = true }
                .buttonStyle(GhostButtonStyle(color: Palette.duskTextTertiary))
                .padding(.top, Space.m)

            Spacer(minLength: Space.xl)
        }
    }

    private func pill(_ title: LocalizedStringKey, systemImage: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.impact(0.5)
            action()
        } label: {
            Label(title, systemImage: systemImage)
                .font(MiloType.headline)
                .foregroundStyle(.white)
                .padding(.horizontal, Space.l)
                .frame(minHeight: 48)
                .glassBackground(radius: 24)
        }
        .buttonStyle(.plain)
    }
}

/// "Still 18 minutes to go. Future you is rooting for you." — warm wine tint.
struct LeaveEarlySheet: View {
    var onLeave: () -> Void
    var onEmergency: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(FocusSessionEngine.self) private var engine
    @Environment(AppSettings.self) private var settings

    var body: some View {
        let remaining = engine.session.map { max(1, Int(($0.clock.remaining(at: Date()) / 60).rounded(.up))) } ?? 0
        let hard = engine.session?.hardMode ?? false
        let canEmergency = AppGroup.store.loadState().canUseEmergencyUnlock(now: Date(), calendar: settings.calendar)
        VStack(spacing: Space.m) {
            if hard {
                MiloView(mood: .supportive, size: 72)
                Text("Hard Mode is on.")
                    .font(MiloType.displayL)
                    .multilineTextAlignment(.center)
                Text("This one runs to the end: ^[\(remaining) minute](inflect: true) left. You've got this.")
                    .font(MiloType.callout)
                    .foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
                Button("Keep going") { dismiss() }
                    .buttonStyle(LightPillButtonStyle())
                    .padding(.top, Space.s)
                if canEmergency {
                    Button("I really need to stop") { onEmergency() }
                        .buttonStyle(GhostButtonStyle(color: .white.opacity(0.7)))
                } else {
                    Text("This week's emergency unlock has been used.")
                        .font(MiloType.caption)
                        .foregroundStyle(.white.opacity(0.62))
                }
            } else {
                Text("Still ^[\(remaining) minute](inflect: true) to go.")
                    .font(MiloType.displayL)
                    .multilineTextAlignment(.center)
                    .padding(.top, Space.s)
                Text("Future you is rooting for you.")
                    .font(MiloType.callout)
                    .foregroundStyle(.white.opacity(0.75))
                Button("Keep going") { dismiss() }
                    .buttonStyle(LightPillButtonStyle())
                    .padding(.top, Space.s)
                HoldButton(title: "Hold to leave", duration: 2.5,
                           gradient: [Color.white.opacity(0.08), Color.white.opacity(0.08)],
                           fill: Color(hex: 0xFF788C, opacity: 0.42),
                           textColor: .white.opacity(0.85),
                           confirmTitle: "End this session now?", onComplete: onLeave)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, Space.margin)
        .padding(.top, Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(LinearGradient(colors: [Palette.wineTop, Palette.wineMid, Palette.wineBottom], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .presentationDetents([.height(hard ? 420 : 380)])
        .presentationCornerRadius(Radius.sheet)
        .presentationDragIndicator(.visible)
        .environment(\.colorScheme, .dark)
        .environment(\.moodScene, .dusk)
    }
}

/// Hard Mode escape hatch: one per week, behind a 30-second hold and a calm check-in.
struct EmergencyUnlockView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(FocusSessionEngine.self) private var engine
    @Environment(ScreenTime.self) private var screenTime

    var body: some View {
        ZStack {
            DuskBackground(intensity: 0.6)
            VStack(spacing: Space.l) {
                Spacer()
                MiloView(mood: .supportive, size: 140)
                Text("Are you okay?")
                    .font(MiloType.displayL)
                Text("It's fine to stop. Hold for 30 seconds to end the session and lift the blocks. You get one of these a week.")
                    .font(MiloType.callout)
                    .foregroundStyle(Palette.duskTextSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Space.l)
                Spacer()
                HoldButton(title: "Hold for 30 seconds", duration: 30,
                           gradient: [Color.white.opacity(0.10), Color.white.opacity(0.10)],
                           fill: Palette.duskAccent.opacity(0.35), textColor: .white,
                           confirmTitle: "Use this week's emergency unlock?") { unlock() }
                Button("Never mind") { dismiss() }
                    .buttonStyle(GhostButtonStyle(color: Palette.duskTextTertiary))
            }
            .foregroundStyle(.white)
            .padding(Space.margin)
        }
        .environment(\.moodScene, .dusk)
        .environment(\.colorScheme, .dark)
    }

    private func unlock() {
        AppGroup.store.updateState { $0.emergencyUnlocks.append(Date()) }
        screenTime.service.emergencyUnlock()
        engine.endEarly()
        dismiss()
    }
}

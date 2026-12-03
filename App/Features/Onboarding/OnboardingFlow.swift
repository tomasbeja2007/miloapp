import SwiftUI
import SwiftData
import FamilyControls
import MiloCore

/// Conversational onboarding (≈14 screens), one question at a time with Milo at the top.
/// Earlier lines dim and drift upward as new ones fade in. Ends at the paywall (root gating).
struct OnboardingFlow: View {
    enum Step: Int, CaseIterable {
        case splash, name, goals, persona, phoneTime, reveal, projection, firstGoal, routinesMorning, routinesAfternoon, routinesEvening,
             screenTime, apps, notifications, tutorial, summary
    }

    @Environment(AppSettings.self) private var settings
    @Environment(ScreenTime.self) private var screenTime
    @Environment(\.modelContext) private var context

    @State private var step: Step = .splash
    @State private var name = ""
    @State private var goals: Set<String> = []
    @State private var persona = ""
    @State private var hours: Double = 4
    @State private var routines: Set<String> = []
    /// The first monthly goal ("where should those hours go?"). Empty = skipped.
    @State private var firstGoal = ""
    @State private var firstGoalHours = 10
    @FocusState private var goalFocused: Bool
    @State private var selection = FamilyActivitySelection()
    @State private var showPicker = false
    @State private var lookAt: CGPoint = .zero
    @State private var tutorialDone = false
    @State private var confetti = 0
    @FocusState private var nameFocused: Bool

    var body: some View {
        GeometryReader { geo in
            ZStack {
                OrbGlowBackground()
                VStack(alignment: .leading, spacing: 0) {
                    if step != .splash {
                        topBar
                        MiloView(mood: miloMood, size: 104, lookAt: lookAt)
                            .frame(maxWidth: .infinity)
                            .padding(.top, Space.s)
                    }
                    content
                        .id(step)
                        .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 24)),
                                                removal: .opacity.combined(with: .offset(y: -24))))
                }
                .padding(.horizontal, Space.margin)
                ConfettiView(trigger: confetti).ignoresSafeArea()
            }
            .simultaneousGesture(SpatialTapGesture().onEnded { value in
                withAnimation(.smooth(duration: 0.4)) {
                    lookAt = CGPoint(x: (value.location.x - geo.size.width / 2) / (geo.size.width / 2),
                                     y: (value.location.y - 180) / max(1, geo.size.height / 2))
                }
            })
        }
        .familyActivityPicker(isPresented: $showPicker, selection: $selection)
        .onChange(of: selection) { _, v in screenTime.distracting = v }
    }

    // MARK: Chrome

    private var topBar: some View {
        HStack {
            if step.rawValue > Step.name.rawValue {
                Button { go(Step(rawValue: step.rawValue - 1) ?? .name) } label: {
                    Image(systemName: "chevron.left").font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.ink)
                        .frame(width: 44, height: 44).glassBackground(radius: 22)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Back"))
            }
            Spacer()
            ProgressBar(value: Double(step.rawValue) / Double(Step.allCases.count - 1), tint: Palette.primaryB, height: 4)
                .frame(width: 120)
            Spacer()
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.top, Space.xs)
    }

    private var miloMood: MiloMood {
        switch step {
        case .splash, .name: return .wave
        case .reveal: return .supportive
        case .projection, .summary: return .happy
        case .tutorial: return tutorialDone ? .cheering : .curious
        case .screenTime, .notifications: return .idle
        default: return .curious
        }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .splash: splash
        case .name: nameStep
        case .goals: goalsStep
        case .persona: personaStep
        case .phoneTime: phoneStep
        case .reveal: RevealStep(hours: hours) { go(.projection) }
        case .projection: projectionStep
        case .firstGoal: firstGoalStep
        case .routinesMorning: routineStep(.morning, next: .routinesAfternoon)
        case .routinesAfternoon: routineStep(.afternoon, next: .routinesEvening)
        case .routinesEvening: routineStep(.evening, next: .screenTime)
        case .screenTime: screenTimeStep
        case .apps: appsStep
        case .notifications: notificationsStep
        case .tutorial: tutorialStep
        case .summary: summaryStep
        }
    }

    private func go(_ next: Step) {
        withAnimation(.smooth(duration: 0.45)) { step = next }
        Haptics.selection()
    }

    // MARK: Steps

    private var splash: some View {
        VStack(spacing: Space.m) {
            Spacer()
            MiloView(mood: .wave, size: 180)
            Text(verbatim: Brand.appName)
                .font(MiloType.serif(56, relativeTo: .largeTitle))
                .foregroundStyle(Palette.ink)
            Text("Your productivity buddy")
                .font(MiloType.callout)
                .foregroundStyle(Palette.inkSecondary)
            Spacer()
            Button("Hello, Milo") { go(.name) }
                .buttonStyle(InkPillButtonStyle())
                .padding(.bottom, Space.l)
        }
        .frame(maxWidth: .infinity)
        .task {
            try? await Task.sleep(for: .seconds(2.4))
            if step == .splash { go(.name) }
        }
    }

    private var nameStep: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            Conversation(lines: ["Hi, I'm Milo.", "I'll help you spend your hours on what matters, and guard them from your phone.", "What should I call you?"])
            TextField("Your name", text: $name)
                .font(MiloType.body)
                .textContentType(.givenName)
                .submitLabel(.continue)
                .focused($nameFocused)
                .padding(.horizontal, Space.l)
                .frame(minHeight: 58)
                .glassBackground(radius: 29)
                .onSubmit(saveName)
            Spacer()
            Button("Continue", action: saveName)
                .buttonStyle(InkPillButtonStyle())
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                .opacity(name.trimmingCharacters(in: .whitespaces).isEmpty ? 0.45 : 1)
                .padding(.bottom, Space.l)
        }
        .padding(.top, Space.l)
        .onAppear { name = settings.userName; nameFocused = true }
    }

    private func saveName() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        settings.userName = trimmed
        nameFocused = false
        go(.goals)
    }

    private var goalOptions: [(String, LocalizedStringKey, String)] {
        [("focus", "Focus better", "scope"), ("scroll", "Stop doom-scrolling", "iphone.slash"), ("plan", "Plan my days", "calendar"),
         ("goals", "Hit my goals", "flag"), ("study", "Study more", "book"), ("sleep", "Sleep better", "moon.zzz")]
    }

    private var goalsStep: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            Conversation(lines: ["Nice to meet you, \(settings.displayName).", "What do you want help with?"])
            FlowLayout(spacing: Space.xs) {
                ForEach(goalOptions, id: \.0) { key, title, icon in
                    Chip(title: Text(title), systemImage: goals.contains(key) ? "checkmark" : icon, isSelected: goals.contains(key)) {
                        withAnimation(Motion.chip) { if goals.contains(key) { goals.remove(key) } else { goals.insert(key) } }
                    }
                }
            }
            Spacer()
            Button("Continue") {
                settings.goals = Array(goals)
                go(.persona)
            }
            .buttonStyle(InkPillButtonStyle())
            .padding(.bottom, Space.l)
        }
        .padding(.top, Space.l)
    }

    private var personaStep: some View {
        let options: [(String, LocalizedStringKey, String)] = [("student", "Student", "graduationcap"), ("work", "Work", "briefcase"),
                                                               ("creative", "Creative", "paintbrush"), ("founder", "Entrepreneur", "lightbulb"),
                                                               ("other", "Other", "ellipsis")]
        return VStack(alignment: .leading, spacing: Space.m) {
            Conversation(lines: ["Got it.", "What best describes you?"])
            VStack(spacing: Space.xs) {
                ForEach(options, id: \.0) { key, title, icon in
                    Button {
                        persona = key
                        settings.persona = key
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(250))
                            go(.phoneTime)
                        }
                    } label: {
                        HStack(spacing: Space.s) {
                            Image(systemName: icon).font(.system(size: 16, weight: .medium)).frame(width: 28)
                            Text(title).font(MiloType.body)
                            Spacer()
                            if persona == key { Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)) }
                        }
                        .foregroundStyle(persona == key ? Palette.inkPillText : Palette.ink)
                        .padding(.horizontal, Space.l)
                        .frame(minHeight: 56)
                        .background {
                            if persona == key { Capsule().fill(Palette.inkPill) } else { GlassSurface(radius: 28) }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer()
        }
        .padding(.top, Space.l)
    }

    private var phoneStep: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            Conversation(lines: ["One honest question.", "Roughly how much time do you spend on your phone a day?"])
            VStack(spacing: Space.m) {
                Text(hours >= 8 ? "8h+" : "\(Int(hours))h")
                    .font(MiloType.serif(72, relativeTo: .largeTitle))
                    .foregroundStyle(Palette.ink)
                    .contentTransition(.numericText(value: hours))
                    .animation(Motion.chip, value: hours)
                Slider(value: $hours, in: 1...8, step: 1)
                    .tint(Palette.primaryB)
                    .onChange(of: hours) { _, _ in Haptics.selection() }
                    .accessibilityValue(Text("\(Int(hours)) hours"))
                HStack {
                    Text("1h").font(MiloType.caption)
                    Spacer()
                    Text("8h+").font(MiloType.caption)
                }
                .foregroundStyle(Palette.inkTertiary)
            }
            .padding(Space.l)
            .glassBackground()
            Text("Best guess is fine. Settings › Screen Time has the exact number.")
                .font(MiloType.caption)
                .foregroundStyle(Palette.inkSecondary)
            Spacer()
            Button("Continue") {
                settings.phoneHours = hours
                go(.reveal)
            }
            .buttonStyle(InkPillButtonStyle())
            .padding(.bottom, Space.l)
        }
        .padding(.top, Space.l)
    }

    private var projectionStep: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            Conversation(lines: ["No judgement. Phones are designed to be hard to put down.", "Let's win some of that back."])
            VStack(alignment: .leading, spacing: Space.s) {
                Text("If you hand just one hour a day back to focus:")
                    .font(MiloType.callout)
                    .foregroundStyle(Palette.inkSecondary)
                HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                    Text(verbatim: "\(RevealMath.hoursReclaimed())")
                        .font(MiloType.serif(64, relativeTo: .largeTitle))
                        .foregroundStyle(Palette.primaryA)
                    Text("hours a year").font(MiloType.headline).foregroundStyle(Palette.ink)
                }
                Text("That's about ^[\(RevealMath.daysReclaimed()) full day](inflect: true) of reading, building, resting or being with people.")
                    .font(MiloType.callout)
                    .foregroundStyle(Palette.ink)
                Text("An estimate: 1 hour × 365 days.")
                    .font(MiloType.caption)
                    .foregroundStyle(Palette.inkTertiary)
            }
            .padding(Space.l)
            .glassBackground()
            Spacer()
            Button("Let's do it") { go(.firstGoal) }
                .buttonStyle(GlowButtonStyle())
                .padding(.bottom, Space.l)
        }
        .padding(.top, Space.l)
    }

    private func routineOptions(_ part: TimeOfDay) -> [(String, String, ColorKey)] {
        switch part {
        case .morning:
            return [("☀️", String(localized: "Wake up gently"), .peach), ("💧", String(localized: "Glass of water"), .sky), ("🛏️", String(localized: "Make the bed"), .lilac),
                    ("🧘", String(localized: "Stretch"), .mint), ("📓", String(localized: "Journal"), .butter), ("🥣", String(localized: "Breakfast"), .peach),
                    ("🚶", String(localized: "Short walk"), .lime), ("📵", String(localized: "No phone first hour"), .rose), ("🗓️", String(localized: "Plan the day"), .lavender)]
        case .afternoon:
            return [("💻", String(localized: "Deep work"), .sky), ("📚", String(localized: "Study"), .lavender), ("🥗", String(localized: "Lunch away from screens"), .lime),
                    ("💧", String(localized: "Drink water"), .sky), ("📨", String(localized: "Check emails once"), .butter), ("☕️", String(localized: "Coffee break"), .peach),
                    ("🏃", String(localized: "Workout"), .mint), ("🛒", String(localized: "Groceries"), .rose)]
        default:
            return [("🍲", String(localized: "Cook dinner"), .peach), ("📖", String(localized: "Read a book"), .lavender), ("🧹", String(localized: "Quick tidy"), .butter),
                    ("🚿", String(localized: "Shower"), .sky), ("🫖", String(localized: "Herbal tea"), .lime), ("✍️", String(localized: "Journal"), .lilac),
                    ("📵", String(localized: "Phone off at 10"), .rose), ("😴", String(localized: "Bed on time"), .mint)]
        }
    }

    private func routineStep(_ part: TimeOfDay, next: Step) -> some View {
        let options = routineOptions(part)
        let selectedCount = options.filter { routines.contains("\(part.rawValue)|\($0.1)") }.count
        return VStack(alignment: .leading, spacing: Space.m) {
            Label(part.title, systemImage: part.systemImage)
                .microStyle()
                .foregroundStyle(part.color.text)
                .padding(.horizontal, 12)
                .frame(minHeight: 28)
                .background(Capsule().fill(part.color.background))
                .padding(.top, Space.m)
            Text(part == .morning ? "What helps your mornings start well?" : (part == .afternoon ? "And your afternoons?" : "How do you like to wind down?"))
                .font(MiloType.displayL)
                .foregroundStyle(Palette.ink)
            Text("Pick a few. They'll become gentle daily tasks.")
                .font(MiloType.callout)
                .foregroundStyle(Palette.inkSecondary)
            FlowLayout(spacing: 10) {
                ForEach(options, id: \.1) { emoji, title, color in
                    let key = "\(part.rawValue)|\(title)"
                    let on = routines.contains(key)
                    Button {
                        withAnimation(Motion.chip) { if on { routines.remove(key) } else { routines.insert(key) } }
                        Haptics.selection()
                    } label: {
                        HStack(spacing: 6) {
                            if on { Text(verbatim: emoji) }
                            Text(verbatim: title).font(MiloType.body)
                            if on { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)) }
                        }
                        .foregroundStyle(Palette.ink)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background {
                            if on {
                                Capsule().fill(color.background).overlay(Capsule().strokeBorder(Palette.ink, lineWidth: 1.5))
                            } else {
                                GlassSurface(radius: 22)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            Spacer()
            Button(selectedCount == 0 ? "Skip for now" : "Continue with \(selectedCount)") { go(next) }
                .buttonStyle(InkPillButtonStyle())
                .padding(.bottom, Space.l)
        }
    }

    private var screenTimeStep: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            Conversation(lines: ["Here's the magic part.", "I can rest your distracting apps while you focus. For that I need Screen Time access."])
            Label("Your data never leaves your phone. Apple keeps app names and usage private, even from me.", systemImage: "lock.shield")
                .font(MiloType.callout)
                .foregroundStyle(Palette.ink)
                .padding(Space.m)
                .glassBackground()
            Spacer()
            Button("Connect Screen Time") {
                Task {
                    let ok = await screenTime.requestAuthorization()
                    go(ok ? .apps : .notifications)
                }
            }
            .buttonStyle(GlowButtonStyle())
            Button("Maybe later") { go(.notifications) }
                .buttonStyle(GhostButtonStyle())
                .padding(.bottom, Space.s)
        }
        .padding(.top, Space.l)
    }

    private var appsStep: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            Conversation(lines: ["Lovely.", "Which apps pull you away the most?"])
            Button { showPicker = true } label: {
                HStack {
                    Image(systemName: "apps.iphone").font(.system(size: 18, weight: .medium))
                    Text(SelectionVault.count(selection) == 0 ? "Choose apps" : "^[\(SelectionVault.count(selection)) app](inflect: true) chosen")
                        .font(MiloType.body)
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(Palette.ink)
                .padding(.horizontal, Space.l)
                .frame(minHeight: 58)
                .glassBackground(radius: 29)
            }
            .buttonStyle(.plain)
            if SelectionVault.count(selection) > 0 { TokenStrip(selection: selection) }
            Text("Your selection stays on this device.")
                .font(MiloType.caption)
                .foregroundStyle(Palette.inkSecondary)
            Spacer()
            Button("Continue") { go(.notifications) }
                .buttonStyle(InkPillButtonStyle())
                .padding(.bottom, Space.l)
        }
        .padding(.top, Space.l)
        .onAppear { selection = screenTime.distracting }
    }

    private var notificationsStep: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            Conversation(lines: ["Last thing.", "Can I nudge you when a session ends or a block is about to start? You can turn this off anytime."])
            Spacer()
            Button("Allow nudges") {
                Task {
                    _ = await NotificationService.shared.requestAuthorization()
                    go(.tutorial)
                }
            }
            .buttonStyle(GlowButtonStyle())
            Button("Not now") { go(.tutorial) }
                .buttonStyle(GhostButtonStyle())
                .padding(.bottom, Space.s)
        }
        .padding(.top, Space.l)
    }

    private var tutorialStep: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            Conversation(lines: tutorialDone ? ["That's how it starts.", "I celebrate every small step with you."] : ["Let's try it once.", "Tap the circle to complete your first task."])
                .id(tutorialDone)
            TaskRow(title: String(localized: "Open Milo for the first time"), symbol: "🌱", color: .mint, durationMinutes: 1, isDone: tutorialDone,
                    onToggle: {
                        guard !tutorialDone else { return }
                        withAnimation(Motion.check) { tutorialDone = true }
                        confetti += 1
                        Haptics.success()
                    })
            Spacer()
            Button("Continue") { go(.summary) }
                .buttonStyle(InkPillButtonStyle())
                .opacity(tutorialDone ? 1 : 0.4)
                .disabled(!tutorialDone)
                .padding(.bottom, Space.l)
        }
        .padding(.top, Space.l)
    }

    private var goalIdeas: [String] {
        switch persona {
        case "student": return [String(localized: "Study for my exams"), String(localized: "Learn a language"), String(localized: "Read more")]
        case "work": return [String(localized: "Ship a big project"), String(localized: "Learn a new skill"), String(localized: "Read more")]
        case "creative": return [String(localized: "Finish a piece"), String(localized: "Practise every week"), String(localized: "Build a portfolio")]
        case "founder": return [String(localized: "Launch the product"), String(localized: "Talk to customers"), String(localized: "Get fit")]
        default: return [String(localized: "Read more"), String(localized: "Learn something new"), String(localized: "Get fit")]
        }
    }

    private var firstGoalStep: some View {
        let trimmed = firstGoal.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: Space.l) {
            Conversation(lines: ["So where should those hours go?", "Pick one thing you want to make time for this month."])
            VStack(alignment: .leading, spacing: Space.s) {
                TextField("This month, I want to…", text: $firstGoal)
                    .font(MiloType.body)
                    .submitLabel(.done)
                    .focused($goalFocused)
                    .padding(.horizontal, Space.l)
                    .frame(minHeight: 58)
                    .glassBackground(radius: 29)
                FlowLayout(spacing: Space.xs) {
                    ForEach(goalIdeas, id: \.self) { idea in
                        Chip(title: Text(verbatim: idea), isSelected: trimmed == idea) {
                            withAnimation(Motion.chip) { firstGoal = idea }
                            goalFocused = false
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: Space.xs) {
                Text("Focus time to give it this month").microStyle().foregroundStyle(Palette.inkSecondary)
                HStack(spacing: Space.xs) {
                    ForEach([5, 10, 20], id: \.self) { h in
                        Chip(title: Text("\(h)h"), isSelected: firstGoalHours == h) {
                            withAnimation(Motion.chip) { firstGoalHours = h }
                        }
                    }
                }
                Text("About \(DurationText.short(minutes: firstGoalHours * 60 / 4)) a week. You can change it any time.")
                    .font(MiloType.caption)
                    .foregroundStyle(Palette.inkTertiary)
            }
            Spacer()
            VStack(spacing: Space.xs) {
                Button("Make time for it") {
                    goalFocused = false
                    go(.routinesMorning)
                }
                .buttonStyle(InkPillButtonStyle())
                .disabled(trimmed.isEmpty)
                .opacity(trimmed.isEmpty ? 0.45 : 1)
                Button("I'll decide later") {
                    firstGoal = ""
                    goalFocused = false
                    go(.routinesMorning)
                }
                .buttonStyle(GhostButtonStyle())
            }
            .padding(.bottom, Space.l)
        }
        .padding(.top, Space.l)
    }

    private var summaryStep: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            Text("Your plan is ready, \(settings.displayName).")
                .font(MiloType.displayL)
                .foregroundStyle(Palette.ink)
                .padding(.top, Space.l)
            VStack(alignment: .leading, spacing: 0) {
                let goal = firstGoal.trimmingCharacters(in: .whitespacesAndNewlines)
                if goal.isEmpty {
                    timelineRow(icon: "play.fill", title: "Today", detail: "Your first focus session", last: false)
                } else {
                    timelineRow(icon: "play.fill", title: "Today", detail: "Your first focus session toward \(goal)", last: false)
                }
                timelineRow(icon: "diamond", title: "Day 3", detail: "A streak, and your first gem", last: false)
                timelineRow(icon: "sparkles", title: "Day 7", detail: "We look at where your hours went", last: true)
            }
            .padding(Space.m)
            .glassBackground()
            if !routines.isEmpty {
                Text("^[\(routines.count) routine](inflect: true) added to your days.")
                    .font(MiloType.caption)
                    .foregroundStyle(Palette.inkSecondary)
            }
            Spacer()
            Button("Let's begin") { finish() }
                .buttonStyle(GlowButtonStyle())
                .padding(.bottom, Space.l)
        }
    }

    private func timelineRow(icon: String, title: LocalizedStringKey, detail: LocalizedStringKey, last: Bool) -> some View {
        HStack(alignment: .top, spacing: Space.m) {
            VStack(spacing: 0) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(ColorKey.mint.text)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(ColorKey.mint.background))
                if !last {
                    Rectangle().fill(Palette.primaryB.opacity(0.35)).frame(width: 2, height: 30)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(MiloType.headline).foregroundStyle(Palette.ink)
                Text(detail).font(MiloType.callout).foregroundStyle(Palette.inkSecondary)
            }
            .padding(.top, 4)
        }
    }

    private func finish() {
        let cal = settings.calendar
        let today = cal.day(Date())
        for key in routines {
            let parts = key.split(separator: "|", maxSplits: 1).map(String.init)
            guard parts.count == 2, let part = TimeOfDay(rawValue: parts[0]) else { continue }
            let option = routineOptions(part).first { $0.1 == parts[1] }
            TaskRepository.add(title: parts[1], emoji: option?.0 ?? "✨", color: option?.2 ?? .lavender, day: today,
                               timeOfDay: part, durationMinutes: nil, recurrence: .daily, in: context)
        }
        let goalTitle = firstGoal.trimmingCharacters(in: .whitespacesAndNewlines)
        if !goalTitle.isEmpty {
            // The first goal + this week's matching priority, so Today and Focus can suggest it straight away.
            let emoji = EmojiGuess.emoji(for: goalTitle)
            let goal = MonthlyGoal(title: goalTitle, why: "", emoji: emoji, color: .butter,
                                   month: cal.monthStart(containing: today), sortIndex: 0)
            goal.targetMinutes = firstGoalHours * 60
            context.insert(goal)
            let priority = WeeklyPriority(title: goalTitle, emoji: emoji, color: .lavender,
                                          weekStart: cal.weekStart(containing: Date()), sortIndex: 0)
            priority.goal = goal
            context.insert(priority)
            try? context.save()
        }
        settings.lastWeeklyReview = cal.weekStart(containing: Date()).storageString
        settings.lastMonthlyReview = cal.monthStart(containing: today).storageString
        withAnimation(Motion.screen) { settings.onboardingComplete = true }
    }
}

// MARK: - Conversation

/// Lines appear one at a time; earlier lines dim (#7C847E) and drift upward.
struct Conversation: View {
    var lines: [LocalizedStringKey]
    @State private var visible = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                if index < visible {
                    Text(line)
                        .font(index == lines.count - 1 ? MiloType.serif(30, relativeTo: .title) : MiloType.serif(24, relativeTo: .title2))
                        .foregroundStyle(index == visible - 1 ? Palette.ink : Palette.fadedLine)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity.combined(with: .offset(y: 16)))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.smooth(duration: 0.5), value: visible)
        .task {
            if reduceMotion { visible = lines.count; return }
            for i in 1...max(1, lines.count) {
                visible = i
                try? await Task.sleep(for: .milliseconds(i == 1 ? 150 : 750))
            }
        }
    }
}

// MARK: - Honest reveal

/// "That's about N days this year on your phone." Big number rolls like a slot machine, neighbours blurred.
struct RevealStep: View {
    let hours: Double
    var onContinue: () -> Void
    @State private var shown = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var days: Int { RevealMath.daysPerYear(hoursPerDay: hours) }

    var body: some View {
        VStack(spacing: Space.m) {
            Text("An honest look").microStyle().foregroundStyle(Palette.inkSecondary).padding(.top, Space.l)
            Text("At \(Int(hours)) hours a day, that's about")
                .font(MiloType.displayL)
                .multilineTextAlignment(.center)
                .foregroundStyle(Palette.ink)
            VStack(spacing: 0) {
                Text("^[\(max(0, shown - 2)) day](inflect: true)")
                    .font(MiloType.serif(40, relativeTo: .title))
                    .foregroundStyle(Palette.inkTertiary)
                    .blur(radius: 1.5)
                    .opacity(0.5)
                Text("^[\(shown) day](inflect: true)")
                    .font(MiloType.serif(88, relativeTo: .largeTitle))
                    .foregroundStyle(LinearGradient(colors: [Palette.primaryA, Palette.primaryB], startPoint: .leading, endPoint: .trailing))
                    .contentTransition(.numericText(value: Double(shown)))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text("^[\(shown + 2) day](inflect: true)")
                    .font(MiloType.serif(40, relativeTo: .title))
                    .foregroundStyle(Palette.inkTertiary)
                    .blur(radius: 1.5)
                    .opacity(0.5)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("About \(days) days"))
            Text("this year on your phone.")
                .font(MiloType.displayM)
                .foregroundStyle(Palette.ink)
            Text("\(Int(hours))h × 365 = \(Int(hours * 365)) hours ÷ 24 ≈ \(days) days. Based on your own estimate and 16 waking hours a day, not a study.")
                .font(MiloType.caption)
                .foregroundStyle(Palette.inkSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Space.l)
            Spacer()
            Button("Let's win some back", action: onContinue)
                .buttonStyle(InkPillButtonStyle())
                .padding(.bottom, Space.l)
        }
        .frame(maxWidth: .infinity)
        .task {
            if reduceMotion { shown = days; return }
            for value in RevealMath.rollSequence(endingAt: days) {
                withAnimation(.snappy(duration: 0.12)) { shown = value }
                Haptics.selection()
                try? await Task.sleep(for: .milliseconds(value == days ? 0 : 70))
            }
            Haptics.success()
        }
    }
}

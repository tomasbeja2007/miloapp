import SwiftUI
import SwiftData
import FamilyControls
import MiloCore

/// Focus setup (Day): dial, mode carousel, options, Hold to Start, and the Blocks section beneath.
struct FocusView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Environment(FocusSessionEngine.self) private var engine
    @Environment(ScreenTime.self) private var screenTime
    @Environment(\.modelContext) private var context
    @Query(sort: \FocusMode.sortIndex) private var modes: [FocusMode]
    @Query private var todaysTasks: [TaskItem]

    @State private var minutes = AppSettings.shared.focusMinutes
    @State private var selectedModeID: UUID?
    @State private var hardMode = AppSettings.shared.focusHardMode
    @State private var blocksApps = true
    @State private var linkedTaskID: UUID?
    @State private var selection = FamilyActivitySelection()
    @State private var showPicker = false
    @State private var showSounds = false
    @State private var editingMode: FocusMode?
    @State private var creatingMode = false
    @State private var showBlocks = false
    @State private var editingBlock: BlockSchedule?
    @State private var creatingBlock = false
    @State private var showAuthPrimer = false

    init() {
        let today = AppSettings.shared.calendar.day(Date()).storageString
        _todaysTasks = Query(filter: #Predicate<TaskItem> { $0.dayRaw == today && $0.isDone == false }, sort: \TaskItem.sortIndex)
    }

    private var selectedMode: FocusMode? { modes.first { $0.id == selectedModeID } }
    private var blocking: Bool { blocksApps && screenTime.isAuthorized && (selectedMode?.blocksEverything == true || SelectionVault.count(selection) > 0) }
    private var effectiveMinutes: Int { FocusRules.clampForBlocking(minutes, blocking: blocking) }

    var body: some View {
        ZStack {
            OrbGlowBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: Space.l) {
                    header
                    dial
                    modeCarousel
                    options
                    if blocking && minutes < FocusRules.minimumBlockingMinutes {
                        Label("Sessions that block apps run for at least 15 minutes.", systemImage: "info.circle")
                            .font(MiloType.caption)
                            .foregroundStyle(Palette.inkSecondary)
                    }
                    HoldButton(title: "Hold to Start", confirmTitle: "Start focusing now?") { start() }
                        .accessibilityHint(Text("Press and hold to start a \(effectiveMinutes) minute session"))
                    BlocksSection(onSeeAll: { showBlocks = true }, onEdit: { editingBlock = $0 }, onNew: { creatingBlock = true })
                }
                .padding(.horizontal, Space.margin)
                .padding(.top, Space.xs)
                .padding(.bottom, Space.tabBarClearance)
            }
            .scrollIndicators(.hidden)
        }
        .familyActivityPicker(isPresented: $showPicker, selection: $selection)
        .onChange(of: selection) { _, newValue in saveSelection(newValue) }
        .sheet(isPresented: $showSounds) { SoundPickerSheet() }
        .sheet(item: $editingMode) { FocusModeEditor(mode: $0) }
        .sheet(isPresented: $creatingMode) { FocusModeEditor(mode: nil) }
        .sheet(isPresented: $showBlocks) { BlocksListView() }
        .sheet(item: $editingBlock) { BlockEditor(block: $0) }
        .sheet(isPresented: $creatingBlock) { BlockEditor(block: nil) }
        .sheet(isPresented: $showAuthPrimer) { ScreenTimePrimerSheet() }
        .onAppear(perform: setup)
        .onChange(of: router.focusRequest) { _, request in apply(request) }
        .onChange(of: modes.count) { _, _ in
            // Built-in modes arrive on the next @Query update after seeding on first launch.
            if selectedModeID == nil, let first = modes.first(where: { $0.name == String(localized: "Quick Sprint") }) ?? modes.first {
                select(first)
            }
        }
    }

    // MARK: Sections

    private var header: some View {
        HStack(alignment: .lastTextBaseline) {
            Text("Focus")
                .font(MiloType.displayXL)
                .tracking(-0.5)
                .foregroundStyle(Palette.ink)
            Spacer()
            Button { showSounds = true } label: {
                Label(settings.focusSound.title, systemImage: settings.focusSound.systemImage)
                    .font(MiloType.chip)
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 36)
                    .glassBackground(radius: 18)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Sound: \(Text(settings.focusSound.title))"))
        }
    }

    private var dial: some View {
        VStack(spacing: Space.m) {
            DialPicker(minutes: $minutes, endsAt: Date().addingTimeInterval(TimeInterval(effectiveMinutes * 60)), diameter: 250)
                .frame(maxWidth: .infinity)
            HStack(spacing: Space.xs) {
                stepper("minus", label: "5 minutes less") { minutes = max(FocusRules.dialRange.lowerBound, minutes - 5) }
                ForEach(FocusRules.presets, id: \.self) { p in
                    Chip(title: Text(verbatim: "\(p)"), isSelected: minutes == p) {
                        withAnimation(Motion.chip) { minutes = p }
                    }
                }
                stepper("plus", label: "5 minutes more") { minutes = min(FocusRules.dialRange.upperBound, minutes + 5) }
            }
        }
    }

    private func stepper(_ symbol: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(Motion.chip) { action() }
            Haptics.selection()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Palette.ink)
                .frame(width: 40, height: 40)
                .glassBackground(radius: 20)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }

    private var modeCarousel: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Space.s) {
                ForEach(modes) { mode in
                    Button { select(mode) } label: {
                        SceneCard(name: mode.name, minutes: mode.defaultMinutes, palette: mode.palette, isSelected: mode.id == selectedModeID)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button { editingMode = mode } label: { Label("Edit", systemImage: "pencil") }
                        if !mode.isBuiltIn {
                            Button(role: .destructive) { context.delete(mode); MiloStore.save() } label: { Label("Delete", systemImage: "trash") }
                        }
                    }
                }
                Button { creatingMode = true } label: {
                    VStack(spacing: Space.xs) {
                        Image(systemName: "plus").font(.system(size: 20, weight: .medium))
                        Text("New mode").font(MiloType.caption)
                    }
                    .foregroundStyle(Palette.inkSecondary)
                    .frame(width: 110, height: 176)
                    .background(RoundedRectangle(cornerRadius: Radius.scene, style: .continuous)
                        .strokeBorder(Palette.inkTertiary.opacity(0.4), style: StrokeStyle(lineWidth: 1.4, dash: [5, 5])))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, Space.margin)
            .padding(.vertical, 8)
        }
        .padding(.horizontal, -Space.margin)
        .scrollClipDisabled()
    }

    private var options: some View {
        OptionGroup {
            OptionRow(title: "Focusing on", systemImage: "checkmark.square", color: .lavender) {
                Menu {
                    Button("Nothing specific") { linkedTaskID = nil }
                    ForEach(todaysTasks) { t in Button(t.emoji + " " + t.title) { link(t) } }
                } label: {
                    ValueCapsule(text: linkedTaskTitle.map { Text(verbatim: $0) } ?? Text("Optional"))
                }
            }
            OptionRow(title: "Blocked apps", systemImage: "shield.lefthalf.filled", color: .mint) {
                Button {
                    if !screenTime.isAuthorized { showAuthPrimer = true }
                    else if selectedMode?.blocksEverything == true { }
                    else { showPicker = true }
                } label: {
                    ValueCapsule(text: blockedLabel)
                }
                .buttonStyle(.plain)
            }
            OptionRow(title: "Block apps", systemImage: "app.badge", color: .sky) {
                Toggle("Block apps", isOn: $blocksApps).labelsHidden().toggleStyle(MiloToggleStyle())
            }
            OptionRow(title: "Hard Mode", systemImage: "lock", color: .peach, subtitle: "You can't end early") {
                Toggle("Hard Mode", isOn: $hardMode).labelsHidden().toggleStyle(MiloToggleStyle())
                    .disabled(!blocksApps)
            }
            OptionRow(title: "Sound", systemImage: "waveform", color: .butter) {
                Button { showSounds = true } label: { ValueCapsule(text: Text(settings.focusSound.title)) }
                    .buttonStyle(.plain)
            }
        }
    }

    private var blockedLabel: Text {
        if !screenTime.isAuthorized { return Text("Connect") }
        if selectedMode?.blocksEverything == true { return Text("All but essentials") }
        let n = SelectionVault.count(selection)
        return n == 0 ? Text("Choose") : Text("^[\(n) app](inflect: true)")
    }

    private var linkedTaskTitle: String? {
        guard let id = linkedTaskID else { return nil }
        return todaysTasks.first { $0.id == id }?.title ?? (try? context.fetch(FetchDescriptor<TaskItem>(predicate: #Predicate { $0.id == id })).first?.title)
    }

    // MARK: Actions

    private func setup() {
        if modes.isEmpty { FocusModeLibrary.seedBuiltIns(context: context) }
        if selectedModeID == nil, let first = modes.first(where: { $0.name == String(localized: "Quick Sprint") }) ?? modes.first {
            selectedModeID = first.id
        }
        selection = selectedMode.flatMap { $0.usesDistractingSelection ? nil : ScreenTime.decode($0.selectionData) } ?? screenTime.distracting
        apply(router.focusRequest)
    }

    /// Pre-fills from a ▶ button, a task's "Start focus" or a reminder: ready for Hold to Start.
    private func apply(_ request: FocusRequest?) {
        guard let request else { return }
        if let id = request.taskID { linkedTaskID = id }
        let fallback: Int? = request.taskID.flatMap(duration(ofTask:))
        if let m = request.minutes ?? fallback {
            withAnimation(Motion.chip) { minutes = min(FocusRules.dialRange.upperBound, max(FocusRules.dialRange.lowerBound, m)) }
        }
        router.focusRequest = nil
    }

    private func duration(ofTask id: UUID) -> Int? {
        if let t = todaysTasks.first(where: { $0.id == id }) { return t.durationMinutes }
        let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.id == id })
        return (try? context.fetch(descriptor))?.first?.durationMinutes
    }

    /// Picking a task also picks its duration, when it has one.
    private func link(_ task: TaskItem) {
        linkedTaskID = task.id
        if let m = task.durationMinutes {
            withAnimation(Motion.chip) { minutes = min(FocusRules.dialRange.upperBound, max(FocusRules.dialRange.lowerBound, m)) }
        }
    }

    private func select(_ mode: FocusMode) {
        withAnimation(Motion.chip) {
            selectedModeID = mode.id
            minutes = mode.defaultMinutes
            hardMode = mode.hardMode
            blocksApps = mode.blocksApps
        }
        if let sound = FocusSound(rawValue: mode.soundRaw), sound.isAvailable { settings.focusSound = sound }
        selection = mode.usesDistractingSelection ? screenTime.distracting : (ScreenTime.decode(mode.selectionData) ?? FamilyActivitySelection())
        Haptics.selection()
    }

    private func saveSelection(_ newValue: FamilyActivitySelection) {
        if let mode = selectedMode, !mode.usesDistractingSelection {
            mode.selectionData = ScreenTime.encode(newValue)
            MiloStore.save()
        } else {
            screenTime.distracting = newValue
        }
    }

    private func start() {
        let mode = selectedMode
        let config = FocusConfig(
            modeName: mode?.name ?? String(localized: "Focus"),
            modeEmoji: mode?.emoji ?? "🌿",
            minutes: effectiveMinutes,
            hardMode: hardMode && blocking,
            blocksApps: blocking,
            blocksEverything: mode?.blocksEverything ?? false,
            selection: blocking ? selection : nil,
            linkedTaskID: linkedTaskID,
            linkedTaskTitle: linkedTaskTitle,
            sound: settings.focusSound)
        settings.focusMinutes = minutes
        Haptics.impact(1, style: .heavy)
        engine.start(config)
        router.focusRequest = nil
    }
}

/// Built-in modes, created on first use.
enum FocusModeLibrary {
    static func seedBuiltIns(context: ModelContext) {
        let builtIns: [FocusMode] = [
            FocusMode(name: String(localized: "Deep Study"), emoji: "📚", palette: .forest, minutes: 90, sound: "brown", sortIndex: 0, isBuiltIn: true),
            FocusMode(name: String(localized: "Quick Sprint"), emoji: "⚡️", palette: .dawn, minutes: 25, sound: "rain", sortIndex: 1, isBuiltIn: true),
            FocusMode(name: String(localized: "Reading"), emoji: "📖", palette: .meadow, minutes: 45, sound: "pink", sortIndex: 2, isBuiltIn: true),
            FocusMode(name: String(localized: "Touch Grass"), emoji: "🌿", palette: .mist, minutes: 30, blocksApps: true, blocksEverything: true, sound: "off", sortIndex: 3, isBuiltIn: true),
        ]
        for m in builtIns { context.insert(m) }
        try? context.save()
    }
}

/// Explains Screen Time access before the system prompt (privacy reassurance).
struct ScreenTimePrimerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ScreenTime.self) private var screenTime

    var body: some View {
        VStack(spacing: Space.l) {
            MiloView(mood: .curious, size: 110)
            Text("Let Milo hold the door")
                .font(MiloType.displayL)
                .multilineTextAlignment(.center)
            Text("With Screen Time access, Milo can rest your distracting apps while you focus. Your data never leaves your phone.")
                .font(MiloType.callout)
                .foregroundStyle(Palette.inkSecondary)
                .multilineTextAlignment(.center)
            Spacer()
            Button("Connect Screen Time") {
                Task {
                    _ = await screenTime.requestAuthorization()
                    dismiss()
                }
            }
            .buttonStyle(GlowButtonStyle())
            Button("Not now") { dismiss() }.buttonStyle(GhostButtonStyle())
        }
        .padding(Space.margin)
        .padding(.top, Space.xl)
        .background(OrbGlowBackground())
        .miloSheet([.large])
    }
}

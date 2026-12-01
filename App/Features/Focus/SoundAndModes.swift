import SwiftUI
import SwiftData
import FamilyControls
import MiloCore

/// Bottom sheet of round artwork tiles + volume. Live-switches during a session.
struct SoundPickerSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(FocusSessionEngine.self) private var engine
    @Environment(\.dismiss) private var dismiss

    private let columns = [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]

    var body: some View {
        @Bindable var settings = settings
        VStack(alignment: .leading, spacing: Space.l) {
            Text("Sounds")
                .font(MiloType.displayM)
                .padding(.top, Space.l)
            LazyVGrid(columns: columns, spacing: Space.l) {
                ForEach(FocusSound.available) { sound in
                    Button { pick(sound) } label: {
                        VStack(spacing: Space.xs) {
                            ZStack {
                                if sound == .off {
                                    Circle().strokeBorder(Palette.inkTertiary, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                                    Image(systemName: "speaker.slash").font(.system(size: 20, weight: .medium)).foregroundStyle(Palette.inkSecondary)
                                } else {
                                    Circle().fill(RadialGradient(colors: sound.orb, center: UnitPoint(x: 0.3, y: 0.3), startRadius: 0, endRadius: 60))
                                    Image(systemName: sound.systemImage).font(.system(size: 20, weight: .medium)).foregroundStyle(.white.opacity(0.9))
                                }
                            }
                            .frame(width: 84, height: 84)
                            .padding(4)
                            .overlay {
                                if settings.focusSound == sound {
                                    Circle().strokeBorder(Palette.on, lineWidth: 2.5)
                                }
                            }
                            Text(sound.title).font(MiloType.caption).foregroundStyle(Palette.ink)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(settings.focusSound == sound ? .isSelected : [])
                }
            }
            HStack(spacing: Space.s) {
                Image(systemName: "speaker.fill").foregroundStyle(Palette.inkSecondary)
                Slider(value: $settings.soundVolume, in: 0...1)
                    .tint(Palette.on)
                    .onChange(of: settings.soundVolume) { _, v in SoundEngine.shared.setVolume(v) }
                Image(systemName: "speaker.wave.3.fill").foregroundStyle(Palette.inkSecondary)
            }
            .accessibilityElement(children: .contain)
            Text("Rain, brown and pink noise are generated on your phone. They keep playing in the background.")
                .font(MiloType.caption)
                .foregroundStyle(Palette.inkSecondary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.margin)
        .miloSheet([.medium])
    }

    private func pick(_ sound: FocusSound) {
        settings.focusSound = sound
        Haptics.selection()
        if engine.isActive, engine.session?.clock.isPaused == false {
            SoundEngine.shared.play(sound, volume: settings.soundVolume)
        } else if !engine.isActive {
            // Short preview, then stop.
            SoundEngine.shared.play(sound, volume: settings.soundVolume)
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(2.5))
                if !engine.isActive { SoundEngine.shared.stop() }
            }
        }
    }
}

/// Create / edit a focus mode (name, scene, length, blocking, hard mode, sound).
struct FocusModeEditor: View {
    let mode: FocusMode?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \FocusMode.sortIndex) private var modes: [FocusMode]

    @State private var name = ""
    @State private var emoji = "🌿"
    @State private var palette: ScenePalette = .forest
    @State private var minutes = 45
    @State private var blocksApps = true
    @State private var usesDefault = true
    @State private var selection = FamilyActivitySelection()
    @State private var hardMode = false
    @State private var sound: FocusSound = .rain
    @State private var showPicker = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                SheetHeader(title: mode == nil ? "New mode" : "Edit mode", onClose: { dismiss() }, confirmLabel: "Save", onConfirm: save)
                SceneCard(name: name.isEmpty ? String(localized: "Your mode") : name, minutes: minutes, palette: palette, isSelected: false, width: 340, height: 180)
                    .frame(maxWidth: .infinity)
                TextField("Name", text: $name)
                    .font(MiloType.serif(26, relativeTo: .title2))
                    .padding(Space.m)
                    .glassBackground(radius: Radius.row)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Space.s) {
                        ForEach(ScenePalette.allCases) { p in
                            Button { withAnimation(Motion.chip) { palette = p } } label: {
                                SceneMesh(palette: p, animated: false)
                                    .frame(width: 56, height: 56)
                                    .clipShape(Circle())
                                    .padding(3)
                                    .overlay { if palette == p { Circle().strokeBorder(Palette.ink, lineWidth: 2) } }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text(verbatim: p.rawValue.capitalized))
                        }
                    }
                    .padding(.horizontal, Space.margin)
                }
                .padding(.horizontal, -Space.margin)
                OptionGroup {
                    OptionRow(title: "Length", systemImage: "clock", color: .mint) {
                        Stepper(value: $minutes, in: 5...180, step: 5) { ValueCapsule(text: Text(verbatim: DurationText.short(minutes: minutes))) }
                            .fixedSize()
                    }
                    OptionRow(title: "Block apps", systemImage: "shield.lefthalf.filled", color: .sky) {
                        Toggle("Block apps", isOn: $blocksApps).labelsHidden().toggleStyle(MiloToggleStyle())
                    }
                    if blocksApps {
                        OptionRow(title: "Use my distracting apps", systemImage: "apps.iphone", color: .lime) {
                            Toggle("Use default", isOn: $usesDefault).labelsHidden().toggleStyle(MiloToggleStyle())
                        }
                        if !usesDefault {
                            OptionRow(title: "Apps for this mode", systemImage: "square.grid.2x2", color: .lavender) {
                                Button { showPicker = true } label: {
                                    ValueCapsule(text: Text("^[\(SelectionVault.count(selection)) app](inflect: true)"))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        OptionRow(title: "Hard Mode", systemImage: "lock", color: .peach) {
                            Toggle("Hard Mode", isOn: $hardMode).labelsHidden().toggleStyle(MiloToggleStyle())
                        }
                    }
                    OptionRow(title: "Sound", systemImage: "waveform", color: .butter) {
                        Menu {
                            Picker("Sound", selection: $sound) {
                                ForEach(FocusSound.available) { Text($0.title).tag($0) }
                            }
                        } label: { ValueCapsule(text: Text(sound.title)) }
                    }
                }
            }
            .padding(Space.margin)
        }
        .background(OrbGlowBackground())
        .familyActivityPicker(isPresented: $showPicker, selection: $selection)
        .miloSheet([.large])
        .onAppear {
            guard let mode else { return }
            name = mode.name
            emoji = mode.emoji
            palette = mode.palette
            minutes = mode.defaultMinutes
            blocksApps = mode.blocksApps
            usesDefault = mode.usesDistractingSelection
            selection = ScreenTime.decode(mode.selectionData) ?? FamilyActivitySelection()
            hardMode = mode.hardMode
            sound = FocusSound(rawValue: mode.soundRaw) ?? .off
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { dismiss(); return }
        let target = mode ?? {
            let m = FocusMode(name: trimmed, emoji: emoji, palette: palette, minutes: minutes, sortIndex: (modes.map(\.sortIndex).max() ?? 0) + 1)
            context.insert(m)
            return m
        }()
        target.name = trimmed
        target.paletteRaw = palette.rawValue
        target.defaultMinutes = minutes
        target.blocksApps = blocksApps
        target.usesDistractingSelection = usesDefault
        target.selectionData = usesDefault ? nil : ScreenTime.encode(selection)
        target.hardMode = hardMode
        target.soundRaw = sound.rawValue
        MiloStore.save()
        dismiss()
    }
}

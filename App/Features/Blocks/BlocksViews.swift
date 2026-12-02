import SwiftUI
import SwiftData
import FamilyControls
import ManagedSettings
import MiloCore

/// "Blocks" beneath the focus timer: rule cards + See all.
struct BlocksSection: View {
    var onSeeAll: () -> Void
    var onEdit: (BlockSchedule) -> Void
    var onNew: () -> Void
    @Query(sort: \BlockSchedule.sortIndex) private var blocks: [BlockSchedule]

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack {
                Text("Blocks").font(MiloType.title).foregroundStyle(Palette.ink)
                Spacer()
                Button(action: onSeeAll) {
                    HStack(spacing: 3) {
                        Text("See all")
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                    }
                    .font(MiloType.chip)
                    .foregroundStyle(Palette.inkSecondary)
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
            if blocks.isEmpty {
                Button(action: onNew) {
                    HStack(spacing: Space.s) {
                        MiloView(mood: .curious, size: 52)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Protect a time of day").font(MiloType.headline).foregroundStyle(Palette.ink)
                            Text("Like Study Time · Mon–Fri · 09:00–12:00").font(MiloType.caption).foregroundStyle(Palette.inkSecondary)
                        }
                        Spacer()
                        Image(systemName: "plus").font(.system(size: 15, weight: .medium)).foregroundStyle(Palette.inkSecondary)
                    }
                    .padding(Space.m)
                    .glassBackground()
                }
                .buttonStyle(.plain)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Space.s) {
                        ForEach(blocks) { block in
                            BlockRuleCard(block: block).onTapGesture { onEdit(block) }
                        }
                        if blocks.count < ScreenTimeNames.maxBlocks {
                            Button(action: onNew) {
                                VStack(spacing: Space.xs) {
                                    Image(systemName: "plus").font(.system(size: 18, weight: .medium))
                                    Text("New").font(MiloType.caption)
                                }
                                .foregroundStyle(Palette.inkSecondary)
                                .frame(width: 96, height: 150)
                                .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                                    .strokeBorder(Palette.inkTertiary.opacity(0.4), style: StrokeStyle(lineWidth: 1.4, dash: [5, 5])))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, Space.margin)
                    .padding(.vertical, 4)
                }
                .padding(.horizontal, -Space.margin)
                .scrollClipDisabled()
            }
        }
    }
}

/// Opal-style rule card: emoji + toggle, status, name, days · apps.
struct BlockRuleCard: View {
    @Bindable var block: BlockSchedule
    @Environment(AppSettings.self) private var settings
    @Environment(ScreenTime.self) private var screenTime

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { tl in
            let status = block.enabled ? block.window.status(at: tl.date, calendar: settings.calendar.calendar) : .off
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(verbatim: block.emoji).font(.system(size: 24))
                    Spacer()
                    Toggle("On", isOn: Binding(get: { block.enabled }, set: { on in
                        block.enabled = on
                        MiloStore.save()
                        BlockSync.sync()
                    }))
                    .labelsHidden()
                    .toggleStyle(MiloToggleStyle())
                    .scaleEffect(0.82, anchor: .trailing)
                }
                Spacer(minLength: Space.s)
                statusText(status, now: tl.date)
                    .font(MiloType.caption)
                    .foregroundStyle(isActive(status) ? Palette.success : Palette.inkSecondary)
                Text(block.name).font(MiloType.headline).foregroundStyle(Palette.ink).lineLimit(1)
                Text("\(BlockFormat.days(block.weekdays, calendar: settings.calendar)) · \(BlockFormat.time(block.startMinutes))–\(BlockFormat.time(block.endMinutes))")
                    .font(MiloType.caption)
                    .foregroundStyle(Palette.inkSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .padding(Space.m)
            .frame(width: 184, height: 150, alignment: .topLeading)
            .glassBackground()
        }
        .accessibilityElement(children: .combine)
    }

    private func isActive(_ s: BlockStatus) -> Bool { if case .active = s { return true } else { return false } }

    private func statusText(_ status: BlockStatus, now: Date) -> Text {
        switch status {
        case .active(let until): return Text("● Active now · ends \(Text(until, format: .dateTime.hour().minute()))")
        case .upcoming(let start): return RelativeSpanText.startsIn(RelativeSpan.from(now, to: start))
        case .off: return Text("Off")
        }
    }
}

enum BlockFormat {
    static func time(_ minutes: Int) -> String {
        let c = ClockTime(minutesSinceMidnight: minutes)
        return String(format: "%02d:%02d", c.hour, c.minute)
    }

    static func days(_ weekdays: [Int], calendar: MiloCalendar) -> String {
        let set = Set(weekdays)
        if set.count == 7 { return String(localized: "Every day") }
        if set == RecurrenceRule.workweek { return String(localized: "Mon–Fri") }
        if set == [1, 7] { return String(localized: "Weekends") }
        let symbols = calendar.calendar.shortStandaloneWeekdaySymbols
        return calendar.orderedWeekdays.filter(set.contains).map { symbols[$0 - 1] }.joined(separator: ", ")
    }
}

/// Pushes blocks to the App Group, DeviceActivity and notifications.
enum BlockSync {
    static func sync() {
        let blocks = (try? MiloStore.context.fetch(FetchDescriptor<BlockSchedule>(sortBy: [SortDescriptor(\.sortIndex)]))) ?? []
        ScreenTime.shared.service.syncBlocks(blocks)
        NotificationService.shared.rescheduleRecurring(blocks: blocks)
        TaskSync.refreshWidgets()
    }
}

// MARK: - All blocks + app lists

struct BlocksListView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ScreenTime.self) private var screenTime
    @Query(sort: \BlockSchedule.sortIndex) private var blocks: [BlockSchedule]
    @State private var editing: BlockSchedule?
    @State private var creating = false
    @State private var pickingDistracting = false
    @State private var pickingAllowed = false
    @State private var distracting = FamilyActivitySelection()
    @State private var allowed = FamilyActivitySelection()

    private let columns = [GridItem(.flexible(), spacing: Space.s), GridItem(.flexible(), spacing: Space.s)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                SheetHeader(title: "Blocks", onClose: { dismiss() })
                LazyVGrid(columns: columns, spacing: Space.s) {
                    ForEach(blocks) { b in
                        BlockRuleCard(block: b).onTapGesture { editing = b }
                    }
                }
                if blocks.count < ScreenTimeNames.maxBlocks {
                    Button { creating = true } label: { Label("New block", systemImage: "plus") }
                        .buttonStyle(InkPillButtonStyle(height: 50))
                } else {
                    Text("Ten blocks is the most Milo can watch at once.").font(MiloType.caption).foregroundStyle(Palette.inkSecondary)
                }
                OptionGroup(header: "App lists") {
                    OptionRow(title: "Distracting apps", systemImage: "apps.iphone", color: .lime, subtitle: "Used by Quick Sprint, blocks and more") {
                        Button { pickingDistracting = true } label: { ValueCapsule(text: Text(verbatim: "\(SelectionVault.count(distracting))")) }
                            .buttonStyle(.plain)
                    }
                    OptionRow(title: "Always allowed", systemImage: "checkmark.shield", color: .mint, subtitle: "Never blocked, even in Touch Grass") {
                        Button { pickingAllowed = true } label: { ValueCapsule(text: Text(verbatim: "\(SelectionVault.count(allowed))")) }
                            .buttonStyle(.plain)
                    }
                }
                if SelectionVault.count(distracting) > 0 {
                    TokenStrip(selection: distracting)
                }
                // Second picker lives on its own child view (one picker modifier per view).
                Color.clear.frame(height: 0)
                    .familyActivityPicker(isPresented: $pickingAllowed, selection: $allowed)
            }
            .padding(Space.margin)
        }
        .background(OrbGlowBackground())
        .familyActivityPicker(isPresented: $pickingDistracting, selection: $distracting)
        .onChange(of: distracting) { _, v in screenTime.distracting = v; BlockSync.sync() }
        .onChange(of: allowed) { _, v in screenTime.alwaysAllowed = v; BlockSync.sync() }
        .onAppear {
            distracting = screenTime.distracting
            allowed = screenTime.alwaysAllowed
        }
        .sheet(item: $editing) { BlockEditor(block: $0) }
        .sheet(isPresented: $creating) { BlockEditor(block: nil) }
        .miloSheet([.large])
    }
}

/// Icons of selected apps (tokens are opaque; `Label(token)` renders them).
struct TokenStrip: View {
    var selection: FamilyActivitySelection
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Space.xs) {
                ForEach(Array(selection.applicationTokens), id: \.self) { token in
                    Label(token)
                        .labelStyle(.iconOnly)
                        .frame(width: 36, height: 36)
                }
                ForEach(Array(selection.categoryTokens), id: \.self) { token in
                    Label(token)
                        .labelStyle(.iconOnly)
                        .frame(width: 36, height: 36)
                }
            }
        }
    }
}

// MARK: - Editor

struct BlockEditor: View {
    let block: BlockSchedule?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Environment(ScreenTime.self) private var screenTime
    @Query(sort: \BlockSchedule.sortIndex) private var blocks: [BlockSchedule]

    @State private var name = ""
    @State private var emoji = "📚"
    @State private var weekdays: Set<Int> = RecurrenceRule.workweek
    @State private var start = Date()
    @State private var end = Date()
    @State private var usesDefault = true
    @State private var selection = FamilyActivitySelection()
    @State private var hardMode = false
    @State private var remind = true
    @State private var showPicker = false
    @State private var showPrimer = false
    @State private var confirmDelete = false

    private var calendar: Calendar { settings.calendar.calendar }
    private var window: BlockWindow {
        BlockWindow(weekdays: weekdays, start: clock(start), end: clock(end))
    }
    private var canSave: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && !weekdays.isEmpty && window.meetsMinimumDuration }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                SheetHeader(title: block == nil ? "New block" : "Edit block", onClose: { dismiss() }, confirmLabel: "Save", onConfirm: save)
                HStack(spacing: Space.m) {
                    Menu {
                        ForEach(["📚", "💼", "🌙", "🧘", "🏃", "🎨", "🍽️", "😴", "✍️", "🌿"], id: \.self) { e in
                            Button(e) { emoji = e }
                        }
                    } label: {
                        Text(verbatim: emoji).font(.system(size: 30)).frame(width: 60, height: 60)
                            .background(Circle().fill(ColorKey.lavender.background))
                    }
                    TextField("Study Time", text: $name)
                        .font(MiloType.serif(28, relativeTo: .title))
                }
                VStack(alignment: .leading, spacing: Space.s) {
                    Text("Days").microStyle().foregroundStyle(Palette.inkSecondary)
                    WeekdayToggles(selected: $weekdays, calendar: settings.calendar)
                }
                HStack(spacing: Space.s) {
                    timeBox("Starts", $start)
                    Image(systemName: "arrow.right").foregroundStyle(Palette.inkTertiary)
                    timeBox("Ends", $end)
                }
                if !window.meetsMinimumDuration {
                    Label("Blocks need at least 15 minutes.", systemImage: "info.circle")
                        .font(MiloType.caption).foregroundStyle(Palette.danger)
                } else if window.crossesMidnight {
                    Label("Runs past midnight into the next day.", systemImage: "moon.stars")
                        .font(MiloType.caption).foregroundStyle(Palette.inkSecondary)
                }
                OptionGroup {
                    OptionRow(title: "Use my distracting apps", systemImage: "apps.iphone", color: .lime) {
                        Toggle("Use default", isOn: $usesDefault).labelsHidden().toggleStyle(MiloToggleStyle())
                    }
                    if !usesDefault {
                        OptionRow(title: "Apps & sites", systemImage: "shield.lefthalf.filled", color: .mint) {
                            Button {
                                if screenTime.isAuthorized { showPicker = true } else { showPrimer = true }
                            } label: {
                                ValueCapsule(text: Text("^[\(SelectionVault.count(selection)) app](inflect: true)"))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    OptionRow(title: "Hard Mode", systemImage: "lock", color: .peach, subtitle: "No “I need a minute”") {
                        Toggle("Hard Mode", isOn: $hardMode).labelsHidden().toggleStyle(MiloToggleStyle())
                    }
                    OptionRow(title: "Remind me 10 min before", systemImage: "bell", color: .butter) {
                        Toggle("Remind", isOn: $remind).labelsHidden().toggleStyle(MiloToggleStyle())
                    }
                }
                if block != nil {
                    Button("Delete block", role: .destructive) { confirmDelete = true }
                        .buttonStyle(GhostButtonStyle(color: Palette.danger))
                }
            }
            .padding(Space.margin)
        }
        .background(OrbGlowBackground())
        .familyActivityPicker(isPresented: $showPicker, selection: $selection)
        .sheet(isPresented: $showPrimer) { ScreenTimePrimerSheet() }
        .miloSheet([.large])
        .onAppear(perform: load)
        .confirmationDialog("Delete this block?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let block {
                    ShieldController.clear(storeName: ScreenTimeNames.blockStore(block.id))
                    context.delete(block)
                }
                MiloStore.save()
                BlockSync.sync()
                dismiss()
            }
        }
    }

    private func timeBox(_ label: LocalizedStringKey, _ binding: Binding<Date>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).microStyle().foregroundStyle(Palette.inkSecondary)
            DatePicker(label, selection: binding, displayedComponents: .hourAndMinute)
                .labelsHidden()
                .tint(Palette.primaryB)
        }
        .padding(Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassBackground(radius: Radius.row)
    }

    private func clock(_ date: Date) -> ClockTime {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return ClockTime(hour: c.hour ?? 0, minute: c.minute ?? 0)
    }

    private func date(_ minutes: Int) -> Date {
        let c = ClockTime(minutesSinceMidnight: minutes)
        return calendar.date(bySettingHour: c.hour, minute: c.minute, second: 0, of: Date()) ?? Date()
    }

    private func load() {
        if let block {
            name = block.name
            emoji = block.emoji
            weekdays = Set(block.weekdays)
            start = date(block.startMinutes)
            end = date(block.endMinutes)
            usesDefault = block.usesDistractingSelection
            selection = ScreenTime.decode(block.selectionData) ?? FamilyActivitySelection()
            hardMode = block.hardMode
            remind = block.remindBefore
        } else {
            name = String(localized: "Study Time")
            start = date(9 * 60)
            end = date(12 * 60)
        }
    }

    private func save() {
        guard canSave else { Haptics.warning(); return }
        let target: BlockSchedule
        if let block {
            target = block
        } else {
            guard blocks.count < ScreenTimeNames.maxBlocks else { dismiss(); return }
            target = BlockSchedule(name: name, emoji: emoji, weekdays: Array(weekdays), start: clock(start), end: clock(end), sortIndex: blocks.count)
            context.insert(target)
        }
        target.name = name.trimmingCharacters(in: .whitespaces)
        target.emoji = emoji
        target.weekdays = Array(weekdays).sorted()
        target.startMinutes = clock(start).minutesSinceMidnight
        target.endMinutes = clock(end).minutesSinceMidnight
        target.usesDistractingSelection = usesDefault
        target.selectionData = usesDefault ? nil : ScreenTime.encode(selection)
        target.hardMode = hardMode
        target.remindBefore = remind
        MiloStore.save()
        BlockSync.sync()
        Haptics.success()
        dismiss()
    }
}

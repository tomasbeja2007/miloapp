import SwiftUI
import MiloCore

// MARK: - Task symbol (emoji or SF Symbol)

/// Tasks store either an emoji or "sf:<symbol name>".
struct TaskSymbolView: View {
    var symbol: String
    var color: ColorKey
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            Circle().fill(color.background)
            if symbol.hasPrefix("sf:") {
                Image(systemName: String(symbol.dropFirst(3)))
                    .font(.system(size: size * 0.42, weight: .medium))
                    .foregroundStyle(color.glyph)
            } else {
                Text(symbol.isEmpty ? "✨" : symbol)
                    .font(.system(size: size * 0.46))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Round check

struct RoundCheck: View {
    var isDone: Bool
    var size: CGFloat = 28

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(isDone ? Palette.ink : Palette.inkTertiary, lineWidth: 1.6)
                .background(Circle().fill(isDone ? Palette.ink : .clear))
            if isDone {
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.46, weight: .bold))
                    .foregroundStyle(Palette.canvas)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
        .frame(width: size, height: size)
        .scaleEffect(isDone ? 1 : 0.94)
        .animation(Motion.check, value: isDone)
    }
}

// MARK: - Task row

struct SubtaskRowModel: Identifiable, Hashable {
    var id: UUID
    var title: String
    var isDone: Bool
}

/// Pastel circle · title over duration · optional subtask progress · round check.
struct TaskRow: View {
    var title: String
    var symbol: String
    var color: ColorKey
    var durationMinutes: Int?
    var isDone: Bool
    var subtasks: [SubtaskRowModel] = []
    /// The weekly priority it feeds ("Finance"), shown under the title.
    var caption: String? = nil
    var scheduledTime: Date? = nil
    var onToggle: () -> Void
    var onToggleSubtask: (UUID) -> Void = { _ in }
    var onTap: () -> Void = {}
    /// Shows a ▶ button that starts focus on this task (nil = no button).
    var onPlay: (() -> Void)? = nil

    @State private var expanded = false
    @State private var pulse = false

    private var doneSubtasks: Int { subtasks.filter(\.isDone).count }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Space.s) {
                TaskSymbolView(symbol: symbol, color: color)
                    .opacity(isDone ? 0.5 : 1)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(MiloType.body)
                        .foregroundStyle(isDone ? Palette.inkTertiary : Palette.ink)
                        .strikethrough(isDone, color: Palette.inkTertiary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if let caption {
                        HStack(spacing: 3) {
                            Image(systemName: "sparkles").font(.system(size: 10, weight: .medium))
                            Text(verbatim: caption).lineLimit(1)
                        }
                        .font(MiloType.caption)
                        .foregroundStyle(Palette.inkSecondary)
                        .accessibilityElement(children: .combine)
                    }
                    HStack(spacing: Space.xs) {
                        if let scheduledTime {
                            Text(scheduledTime, format: .dateTime.hour().minute())
                                .font(MiloType.caption)
                                .monospacedDigit()
                                .foregroundStyle(Palette.inkSecondary)
                        }
                        if let durationMinutes {
                            Text(DurationText.short(minutes: durationMinutes))
                                .font(MiloType.caption)
                                .foregroundStyle(Palette.inkSecondary)
                        }
                        if !subtasks.isEmpty {
                            Button {
                                withAnimation(Motion.screen) { expanded.toggle() }
                            } label: {
                                HStack(spacing: 3) {
                                    Text(verbatim: "\(doneSubtasks)/\(subtasks.count)")
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 9, weight: .bold))
                                        .rotationEffect(.degrees(expanded ? 180 : 0))
                                }
                                .font(MiloType.caption)
                                .foregroundStyle(Palette.ink)
                                .padding(.horizontal, 8)
                                .frame(height: 22)
                                .background(Capsule().fill(Palette.valueCapsule))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text("\(doneSubtasks) of \(subtasks.count) steps done"))
                            .accessibilityHint(Text(expanded ? "Hides steps" : "Shows steps"))
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture(perform: onTap)

                if let onPlay {
                    Button(action: onPlay) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Palette.ink)
                            .frame(width: 34, height: 34)
                            .background(GlassSurface(radius: 17))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, Space.xxs)
                    .accessibilityLabel(Text("Start focus on \(title)"))
                }

                Button {
                    pulse.toggle()
                    onToggle()
                } label: {
                    RoundCheck(isDone: isDone)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .miloFeedback(.success, trigger: pulse)
                .accessibilityLabel(Text(isDone ? "Mark as not done" : "Mark as done"))
            }
            .padding(.leading, 11)
            .padding(.trailing, 6)
            .padding(.vertical, 10)
            .frame(minHeight: 66)

            if expanded {
                VStack(spacing: 0) {
                    ForEach(subtasks) { sub in
                        Button { onToggleSubtask(sub.id) } label: {
                            HStack(spacing: Space.s) {
                                RoundCheck(isDone: sub.isDone, size: 20)
                                Text(sub.title)
                                    .font(MiloType.callout)
                                    .foregroundStyle(sub.isDone ? Palette.inkTertiary : Palette.ink)
                                    .strikethrough(sub.isDone, color: Palette.inkTertiary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.vertical, 9)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.leading, 66)
                .padding(.trailing, Space.m)
                .padding(.bottom, Space.xs)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .glassBackground(radius: Radius.row)
        .opacity(isDone ? 0.82 : 1)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Section header pill

struct SectionHeaderPill: View {
    var title: LocalizedStringKey
    var systemImage: String
    var count: Int
    var color: ColorKey?
    var collapsed: Bool
    var onToggle: () -> Void
    var onAdd: () -> Void

    var body: some View {
        HStack {
            Button(action: onToggle) {
                HStack(spacing: 6) {
                    Image(systemName: systemImage).font(.system(size: 12, weight: .medium))
                    Text(title).microStyle()
                    Text(verbatim: "· \(count)").font(MiloType.micro).monospacedDigit()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .rotationEffect(.degrees(collapsed ? -90 : 0))
                }
                .foregroundStyle(color?.text ?? Palette.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 30)
                .background(Capsule().fill(color?.background ?? Palette.chipFill))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(title))
            .accessibilityValue(Text("\(count) tasks"))
            .accessibilityHint(Text(collapsed ? "Expands the group" : "Collapses the group"))
            Spacer()
            Button(action: onAdd) {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Palette.inkTertiary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Add to \(Text(title))"))
        }
    }
}

// MARK: - Dashed add row

struct DashedAddRow: View {
    var title: LocalizedStringKey
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(MiloType.callout)
                    .foregroundStyle(Palette.inkTertiary)
                Spacer()
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.inkSecondary)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Palette.valueCapsule))
            }
            .padding(.horizontal, Space.m)
            .frame(minHeight: 52)
            .background(
                RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
                    .strokeBorder(Palette.inkTertiary.opacity(0.35), style: StrokeStyle(lineWidth: 1.4, dash: [5, 5]))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Week strip

/// Day initials over serif numbers; today in a soft glass capsule; selected day in ink. Swipe for weeks.
struct WeekStrip: View {
    @Binding var selected: DayKey
    var today: DayKey
    var calendar: MiloCalendar
    var daysWithTasks: Set<DayKey>

    @State private var direction: Edge = .trailing

    var body: some View {
        let days = calendar.weekDays(containing: selected)
        HStack(spacing: 0) {
            ForEach(days, id: \.self) { day in
                dayCell(day)
            }
        }
        .id(calendar.weekStart(containing: selected))
        .transition(.asymmetric(insertion: .move(edge: direction).combined(with: .opacity),
                                removal: .move(edge: direction == .trailing ? .leading : .trailing).combined(with: .opacity)))
        .gesture(
            DragGesture(minimumDistance: 24)
                .onEnded { value in
                    guard abs(value.translation.width) > abs(value.translation.height), abs(value.translation.width) > 50 else { return }
                    let forward = value.translation.width < 0
                    direction = forward ? .trailing : .leading
                    withAnimation(Motion.screen) {
                        selected = selected.adding(days: forward ? 7 : -7, calendar: calendar.calendar)
                    }
                    Haptics.selection()
                }
        )
        .accessibilityElement(children: .contain)
        .accessibilityAdjustableAction { dir in
            withAnimation(Motion.screen) {
                selected = selected.adding(days: dir == .increment ? 1 : -1, calendar: calendar.calendar)
            }
        }
    }

    private func dayCell(_ day: DayKey) -> some View {
        let isToday = day == today
        let isSelected = day == selected
        let date = day.date(in: calendar.calendar)
        return Button {
            withAnimation(Motion.chip) { selected = day }
            Haptics.selection()
        } label: {
            VStack(spacing: 4) {
                Text(date, format: .dateTime.weekday(.narrow))
                    .font(MiloType.micro)
                    .foregroundStyle(isSelected ? Palette.inkPillText.opacity(0.7) : Palette.inkTertiary)
                Text(verbatim: "\(day.day)")
                    .font(MiloType.serif(25, relativeTo: .title2))
                    .foregroundStyle(isSelected ? Palette.inkPillText : Palette.ink)
                Circle()
                    .fill(isSelected ? Palette.inkPillText.opacity(0.7) : Palette.inkTertiary)
                    .frame(width: 4, height: 4)
                    .opacity(daysWithTasks.contains(day) ? 0.8 : 0)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Space.xs)
            .background {
                if isSelected {
                    Capsule().fill(Palette.inkPill)
                } else if isToday {
                    GlassSurface(radius: 22)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(date, format: .dateTime.weekday(.wide).day().month(.wide)))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Option row (no default Form look)

/// 60pt row: pastel icon circle · label · value capsule / toggle / chevron.
struct OptionRow<Trailing: View>: View {
    var title: LocalizedStringKey
    var systemImage: String
    var color: ColorKey
    var subtitle: LocalizedStringKey? = nil
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: Space.s) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(color.glyph)
                .frame(width: 30, height: 30)
                .background(Circle().fill(color.background))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(MiloType.body).foregroundStyle(Palette.ink)
                if let subtitle {
                    Text(subtitle).font(MiloType.caption).foregroundStyle(Palette.inkSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.horizontal, Space.m)
        .frame(minHeight: 60)
        .contentShape(Rectangle())
    }
}

/// Value shown as a soft capsule.
struct ValueCapsule: View {
    var text: Text
    var body: some View {
        text
            .font(MiloType.caption.weight(.semibold))
            .foregroundStyle(Palette.ink)
            .lineLimit(1)
            .padding(.horizontal, 11)
            .frame(minHeight: 28)
            .background(Capsule().fill(Palette.valueCapsule))
    }
}

/// Groups OptionRows in one glass card with inset hairlines.
struct OptionGroup<Content: View>: View {
    var header: LocalizedStringKey? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            if let header {
                Text(header)
                    .microStyle()
                    .foregroundStyle(Palette.inkSecondary)
                    .padding(.leading, Space.xxs)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0) {
                Group(subviews: content) { subviews in
                    ForEach(Array(subviews.enumerated()), id: \.offset) { index, subview in
                        if index > 0 {
                            Rectangle().fill(Palette.hairline).frame(height: 1).padding(.leading, 58)
                        }
                        subview
                    }
                }
            }
            .glassBackground(radius: Radius.card)
        }
    }
}

/// Milo-style toggle: softened lime when on, ink knob.
struct MiloToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        MiloToggleBody(configuration: configuration)
    }
}

/// Separate view so the style can read `.labelsHidden()` (custom styles otherwise always draw the label,
/// which showed it twice next to an OptionRow title). VoiceOver keeps the label either way.
private struct MiloToggleBody: View {
    let configuration: ToggleStyleConfiguration
    @Environment(\.labelsVisibility) private var labelsVisibility

    var body: some View {
        Button {
            withAnimation(Motion.chip) { configuration.isOn.toggle() }
            Haptics.selection()
        } label: {
            HStack {
                if labelsVisibility != .hidden {
                    configuration.label
                }
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule().fill(configuration.isOn ? Palette.on : Palette.hairline)
                        .frame(width: 51, height: 31)
                    Circle()
                        .fill(configuration.isOn ? Palette.onInk : Color.white)
                        .shadow(color: .black.opacity(0.15), radius: 3, y: 1)
                        .frame(width: 27, height: 27)
                        .padding(2)
                }
            }
        }
        .buttonStyle(.plain)
        // Explicit .switch so the representation doesn't re-enter MiloToggleStyle.
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch) }
    }
}

// MARK: - Progress

struct ProgressBar: View {
    var value: Double
    var tint: Color = Palette.progress
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.hairline)
                Capsule().fill(tint).frame(width: max(height, geo.size.width * min(1, max(0, value))))
                    .opacity(value > 0 ? 1 : 0)
            }
        }
        .frame(height: height)
        .animation(Motion.screen, value: value)
        .accessibilityElement()
        .accessibilityValue(Text(value, format: .percent.precision(.fractionLength(0))))
    }
}

struct ProgressRing: View {
    var value: Double
    var lineWidth: CGFloat = 5
    var tint: Color = Palette.progress
    var track: Color = Palette.hairline

    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(1, max(0, value)))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .animation(Motion.screen, value: value)
        .accessibilityElement()
        .accessibilityValue(Text(value, format: .percent.precision(.fractionLength(0))))
    }
}

// MARK: - Stat tile

struct StatTile: View {
    var value: String
    var label: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: value)
                .font(MiloType.serif(34, relativeTo: .title))
                .foregroundStyle(Palette.ink)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .microStyle()
                .foregroundStyle(Palette.inkSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 88, alignment: .topLeading)
        .glassBackground(radius: Radius.row)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Empty state

struct EmptyState: View {
    var milo: MiloMood = .curious
    var title: LocalizedStringKey
    var message: LocalizedStringKey? = nil
    var actionTitle: LocalizedStringKey? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: Space.s) {
            MiloView(mood: milo, size: 96)
            Text(title)
                .font(MiloType.displayS)
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
            if let message {
                Text(message)
                    .font(MiloType.callout)
                    .foregroundStyle(Palette.inkSecondary)
                    .multilineTextAlignment(.center)
            }
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(InkPillButtonStyle(height: 46))
                    .frame(maxWidth: 220)
                    .padding(.top, Space.xxs)
            }
        }
        .padding(.vertical, Space.xl)
        .padding(.horizontal, Space.l)
        .frame(maxWidth: .infinity)
    }
}

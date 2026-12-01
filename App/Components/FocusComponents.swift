import SwiftUI
import MiloCore

// MARK: - Hold button

/// Press and hold to confirm. Fill sweeps left→right with a moving sheen, haptics ramp every ~150ms,
/// releasing early springs the fill back. VoiceOver: double-tap asks for confirmation instead.
struct HoldButton: View {
    var title: LocalizedStringKey
    var duration: Double = 1.2
    var gradient: [Color] = Palette.primaryGradient
    var fill: Color = Color.white.opacity(0.26)
    var textColor: Color = .white
    var height: CGFloat = 60
    var confirmTitle: LocalizedStringKey = "Start now?"
    var onComplete: () -> Void

    @State private var progress: CGFloat = 0
    @State private var rampTask: Task<Void, Never>?
    @State private var showConfirm = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Capsule().fill(LinearGradient(colors: gradient, startPoint: .leading, endPoint: .trailing))
            GeometryReader { geo in
                Rectangle()
                    .fill(LinearGradient(colors: [fill.opacity(0.4), fill], startPoint: .leading, endPoint: .trailing))
                    .frame(width: geo.size.width * progress)
                    .frame(maxHeight: .infinity)
            }
            if !reduceMotion {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { tl in
                    let phase = tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3.2) / 3.2
                    GeometryReader { geo in
                        LinearGradient(colors: [.clear, .white.opacity(0.18), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: geo.size.width * 0.28)
                            .rotationEffect(.degrees(18))
                            .offset(x: geo.size.width * (CGFloat(phase) * 1.6 - 0.4))
                    }
                }
                .allowsHitTesting(false)
            }
            Text(title)
                .font(MiloType.headline)
                .foregroundStyle(textColor)
        }
        .frame(height: height)
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
        .contentShape(Capsule())
        .onLongPressGesture(minimumDuration: duration, maximumDistance: 40) {
            complete()
        } onPressingChanged: { pressing in
            pressing ? begin() : cancel()
        }
        .accessibilityElement()
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text("Double-tap to confirm"))
        .accessibilityAction { showConfirm = true }
        .confirmationDialog(Text(confirmTitle), isPresented: $showConfirm, titleVisibility: .visible) {
            Button(title) { onComplete() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func begin() {
        withAnimation(.linear(duration: duration)) { progress = 1 }
        rampTask?.cancel()
        let total = duration
        rampTask = Task { @MainActor in
            let start = Date()
            while !Task.isCancelled {
                let elapsed = Date().timeIntervalSince(start)
                if elapsed >= total { break }
                Haptics.impact(0.2 + 0.8 * elapsed / total, style: .light)
                try? await Task.sleep(for: .milliseconds(150))
            }
        }
    }

    private func cancel() {
        rampTask?.cancel()
        rampTask = nil
        withAnimation(.bouncy(duration: 0.45)) { progress = 0 }
    }

    private func complete() {
        rampTask?.cancel()
        Haptics.success()
        onComplete()
        withAnimation(.smooth(duration: 0.4).delay(0.3)) { progress = 0 }
    }
}

// MARK: - Dial picker

/// Circular focus dial: tick ring, draggable knob, haptic tick every 5 minutes. One lap = 60 minutes.
struct DialPicker: View {
    @Binding var minutes: Int
    var endsAt: Date
    var diameter: CGFloat = 250

    @State private var dragging = false

    var body: some View {
        let ring: CGFloat = 22
        let radius = diameter / 2 - ring / 2
        let fraction = minutes >= 60 && minutes % 60 == 0 ? 1.0 : Double(minutes % 60) / 60
        let laps = minutes / 60
        ZStack {
            Circle().stroke(Palette.hairline, lineWidth: ring)
            if laps > 0 {
                Circle().stroke(Palette.primaryB.opacity(0.28), lineWidth: ring)
            }
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(LinearGradient(colors: [Palette.primaryB, Palette.primaryA], startPoint: .top, endPoint: .bottom),
                        style: StrokeStyle(lineWidth: ring, lineCap: .round))
                .rotationEffect(.degrees(-90))
            ticks(radius: radius - ring / 2 - 8)
            knob(radius: radius, fraction: fraction)
            VStack(spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(verbatim: "\(minutes)")
                        .font(MiloType.timer(60))
                        .contentTransition(.numericText(value: Double(minutes)))
                        .foregroundStyle(Palette.ink)
                    Text("min")
                        .font(MiloType.body)
                        .foregroundStyle(Palette.inkSecondary)
                }
                Text("ends \(Text(endsAt, format: .dateTime.hour().minute()))")
                    .font(MiloType.caption)
                    .foregroundStyle(Palette.inkSecondary)
            }
            .animation(Motion.chip, value: minutes)
        }
        .frame(width: diameter, height: diameter)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    dragging = true
                    let center = CGPoint(x: diameter / 2, y: diameter / 2)
                    let dx = value.location.x - center.x
                    let dy = value.location.y - center.y
                    guard hypot(dx, dy) > 30 else { return }
                    let angle = atan2(Double(dx), Double(-dy))
                    let next = FocusRules.minutes(forAngle: angle < 0 ? angle + 2 * .pi : angle, previous: minutes)
                    if next != minutes {
                        minutes = next
                        Haptics.selection()
                    }
                }
                .onEnded { _ in dragging = false }
        )
        .accessibilityElement()
        .accessibilityLabel(Text("Focus length"))
        .accessibilityValue(Text("\(minutes) minutes"))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: minutes = min(FocusRules.dialRange.upperBound, minutes + FocusRules.dialStep)
            case .decrement: minutes = max(FocusRules.dialRange.lowerBound, minutes - FocusRules.dialStep)
            @unknown default: break
            }
        }
    }

    private func ticks(radius: CGFloat) -> some View {
        ZStack {
            ForEach(0..<60, id: \.self) { i in
                let major = i % 5 == 0
                Capsule()
                    .fill(Palette.inkTertiary.opacity(major ? 0.9 : 0.45))
                    .frame(width: major ? 1.8 : 1, height: major ? 8 : 4)
                    .offset(y: -radius)
                    .rotationEffect(.degrees(Double(i) * 6))
            }
        }
        .accessibilityHidden(true)
    }

    private func knob(radius: CGFloat, fraction: Double) -> some View {
        let angle = fraction * 2 * .pi
        return Circle()
            .fill(Color.white)
            .shadow(color: .black.opacity(0.14), radius: 6, y: 2)
            .overlay(Circle().strokeBorder(Palette.hairline, lineWidth: 1))
            .frame(width: dragging ? 34 : 30, height: dragging ? 34 : 30)
            .offset(x: radius * CGFloat(sin(angle)), y: -radius * CGFloat(cos(angle)))
            .animation(Motion.chip, value: dragging)
            .accessibilityHidden(true)
    }
}

// MARK: - Chips

struct Chip: View {
    var title: Text
    var systemImage: String? = nil
    var isSelected: Bool = false
    var action: () -> Void

    var body: some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage).font(.system(size: 13, weight: .medium))
                }
                title.font(MiloType.chip).lineLimit(1)
            }
            .foregroundStyle(isSelected ? Palette.inkPillText : Palette.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background {
                if isSelected {
                    Capsule().fill(Palette.inkPill)
                } else {
                    GlassSurface(radius: 18)
                }
            }
            .animation(Motion.chip, value: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct ChipRow<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Space.xs) { content }
                .padding(.horizontal, Space.margin)
                .padding(.vertical, 2)
        }
        .scrollClipDisabled()
    }
}

/// Wrapping layout for chip grids (onboarding routines, goals).
struct FlowLayout: Layout {
    var spacing: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            widest = max(widest, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: min(widest, maxWidth), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - Scene card (focus modes)

/// Each focus mode has a generated MeshGradient "scene".
nonisolated enum ScenePalette: String, CaseIterable, Sendable, Identifiable {
    case forest, dawn, meadow, tide, dusk, lavender, ember, mist
    var id: String { rawValue }

    var hex: [UInt32] {
        switch self {
        case .forest: return [0x6E9C86, 0x9AB7D8, 0x2E4A3E, 0x3E5E50, 0x81A894, 0x24392F]
        case .dawn: return [0xF4C9A8, 0xE7A7B9, 0x9A6C8F, 0xC68C8F, 0xF2B89C, 0x7E5878]
        case .meadow: return [0xF2E3B5, 0xB9D3A0, 0x7A9466, 0xA6B98A, 0xD9E5B0, 0x5E7A4E]
        case .tide: return [0xA8D5E2, 0x6FA8C8, 0x2F5E7E, 0x4D86A3, 0x93C6D6, 0x234A63]
        case .dusk: return [0x3F5E48, 0x2B4A47, 0x13201A, 0x2E5240, 0x5A7F63, 0x0E1511]
        case .lavender: return [0xD9CCFA, 0xB3A0FF, 0x6E5BB8, 0x9E85FF, 0xE9E3FA, 0x4E4180]
        case .ember: return [0xFBD6A8, 0xF09C7A, 0xA4532A, 0xD97A5A, 0xFFE3A8, 0x6E3A2A]
        case .mist: return [0xE6EEF0, 0xC4E6DC, 0x8FA8A0, 0xB8CCC6, 0xF6F7F3, 0x6E8780]
        }
    }

    var colors: [Color] { hex.map { Color(hex: $0) } }
}

struct SceneMesh: View {
    var palette: ScenePalette
    var animated: Bool = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !(animated && !reduceMotion))) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            let a = Float(animated && !reduceMotion ? sin(t * 2 * .pi / 14) * 0.12 : 0)
            let b = Float(animated && !reduceMotion ? cos(t * 2 * .pi / 19) * 0.1 : 0)
            let c = palette.colors
            MeshGradient(
                width: 3, height: 3,
                points: [
                    SIMD2<Float>(0, 0), SIMD2<Float>(0.5 + a, 0), SIMD2<Float>(1, 0),
                    SIMD2<Float>(0, 0.5 + b), SIMD2<Float>(0.5 - a, 0.5 + b), SIMD2<Float>(1, 0.5 - b),
                    SIMD2<Float>(0, 1), SIMD2<Float>(0.5 + b, 1), SIMD2<Float>(1, 1),
                ],
                colors: [c[0], c[4], c[1], c[3], c[0], c[1], c[2], c[5], c[3]])
        }
    }
}

struct SceneCard: View {
    var name: String
    var minutes: Int
    var palette: ScenePalette
    var isSelected: Bool
    var width: CGFloat = 156
    var height: CGFloat = 176

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            SceneMesh(palette: palette, animated: isSelected)
            LinearGradient(colors: [.clear, .black.opacity(0.28)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 4) {
                Text(name)
                    .font(MiloType.serif(24, relativeTo: .title2))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Label(DurationText.short(minutes: minutes), systemImage: "clock")
                    .font(MiloType.caption)
                    .foregroundStyle(.white.opacity(0.88))
            }
            .padding(14)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: Radius.scene, style: .continuous))
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: Radius.scene + 5, style: .continuous)
                    .strokeBorder(Palette.primaryB, lineWidth: 2)
                    .padding(-5)
            }
        }
        .scaleEffect(isSelected ? 1 : 0.97)
        .animation(Motion.chip, value: isSelected)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: - Confetti

/// Lightweight confetti (Canvas + TimelineView). Fire by changing `trigger`.
struct ConfettiView: View {
    var trigger: Int
    var colors: [Color] = [Color(hex: 0x9E85FF), Color(hex: 0xCDE98A), Color(hex: 0xFBC3A0), Color(hex: 0x9BD3A8), Color(hex: 0xF6A9BD), Color(hex: 0xF6D77A)]
    var count: Int = 70
    var duration: Double = 2.2

    @State private var start: Date?
    @State private var seed: UInt64 = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: start == nil)) { tl in
            Canvas { ctx, size in
                guard let start else { return }
                let t = tl.date.timeIntervalSince(start)
                guard t < duration else { return }
                var rng = SplitMix(seed: seed)
                for i in 0..<count {
                    let x0 = size.width * (0.2 + 0.6 * rng.next())
                    let vx = (rng.next() - 0.5) * size.width * 0.9
                    let vy = -size.height * (0.5 + 0.5 * rng.next())
                    let g = size.height * 1.6
                    let x = x0 + vx * t
                    let y = size.height * 0.55 + vy * t + 0.5 * g * t * t
                    let spin = Angle.degrees((rng.next() * 720 - 360) * t)
                    let w = 6 + 5 * rng.next(), h = 4 + 8 * rng.next()
                    var piece = ctx
                    piece.opacity = max(0, 1 - t / duration)
                    piece.translateBy(x: x, y: y)
                    piece.rotate(by: spin)
                    let shape = i % 3 == 0
                        ? Path(ellipseIn: CGRect(x: -w / 2, y: -w / 2, width: w, height: w))
                        : Path(roundedRect: CGRect(x: -w / 2, y: -h / 2, width: w, height: h), cornerRadius: 1.5)
                    piece.fill(shape, with: .color(colors[i % colors.count]))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger) { _, _ in
            guard !reduceMotion else { return }
            seed = UInt64.random(in: 1...UInt64.max)
            start = Date()
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(duration))
                start = nil
            }
        }
    }
}

/// Deterministic RNG so each confetti burst is stable across frames.
nonisolated struct SplitMix {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> Double {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        z = z ^ (z >> 31)
        return Double(z >> 11) / Double(1 << 53)
    }
}

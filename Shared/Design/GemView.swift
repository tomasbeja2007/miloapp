import SwiftUI
import MiloCore

// MARK: - Gem catalogue (palettes match design-assets/gems.mjs)

nonisolated extension MilestoneID {
    var gemHex: [UInt32] {
        switch self {
        case .firstStep: return [0xDDF3E4, 0x9ED7B4, 0x5FAF8A, 0xE8F7C9]
        case .steady: return [0xEEE8FF, 0xBFAEF7, 0x8C74E6, 0xF6D8F2]
        case .deepDiver: return [0xD4F0F4, 0x6FC2CF, 0x2E7C93, 0xA9C9F6]
        case .weekWon: return [0xFFF5CF, 0xF6D77A, 0xD9A93E, 0xFBE6C2]
        case .earlyBird: return [0xFFEADB, 0xFBC3A0, 0xEE8F74, 0xFFE3A8]
        case .nightOwl: return [0xDCDDFB, 0x8E92E3, 0x4A4FA8, 0xC9B2F2]
        case .tenHours: return [0xFFE4EA, 0xF5AFC0, 0xD9728E, 0xFBD3C8]
        case .fiftyHours: return [0xD9F5E2, 0x6FCB95, 0x23855A, 0xB9EBD8]
        case .goalGetter: return [0xF2FBFF, 0xC9E8F8, 0xE9D3FA, 0xB9F0DA]
        case .ironWill: return [0xE7EBEE, 0xA9B4BD, 0x5D6A75, 0xC8D2E0]
        case .cleanSweep: return [0xE0F8FB, 0x9BE2EA, 0x4BB3C4, 0xD6F2E2]
        case .comeback: return [0xFFE9D6, 0xF9B88A, 0xE5775A, 0xF7D78E]
        }
    }

    var gemColors: [Color] { gemHex.map { Color(hex: $0) } }

    var outline: [CGPoint] {
        switch self {
        case .firstStep: return GemOutline.pebble
        case .steady: return GemOutline.cushion
        case .deepDiver: return GemOutline.drop
        case .weekWon: return GemOutline.hex
        case .earlyBird: return GemOutline.oval
        case .nightOwl: return GemOutline.moon
        case .tenHours: return GemOutline.trillion
        case .fiftyHours: return GemOutline.emerald
        case .goalGetter: return GemOutline.marquise
        case .ironWill: return GemOutline.shard
        case .cleanSweep: return GemOutline.round
        case .comeback: return GemOutline.kite
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .firstStep: return "First Step"
        case .steady: return "Steady"
        case .deepDiver: return "Deep Diver"
        case .weekWon: return "Week Won"
        case .earlyBird: return "Early Bird"
        case .nightOwl: return "Night Owl"
        case .tenHours: return "10 Hours"
        case .fiftyHours: return "50 Hours"
        case .goalGetter: return "Goal Getter"
        case .ironWill: return "Iron Will"
        case .cleanSweep: return "Clean Sweep"
        case .comeback: return "Comeback"
        }
    }

    /// How you earn it.
    var detail: LocalizedStringResource {
        switch self {
        case .firstStep: return "Check off your first task or finish your first focus session."
        case .steady: return "Show up seven days in a row."
        case .deepDiver: return "Stay with one session for 90 minutes."
        case .weekWon: return "Finish every priority in a week."
        case .earlyBird: return "Start a session before 9am."
        case .nightOwl: return "Start a session after 10pm."
        case .tenHours: return "Reach 10 hours of focus."
        case .fiftyHours: return "Reach 50 hours of focus."
        case .goalGetter: return "Complete a monthly goal."
        case .ironWill: return "Finish five Hard Mode sessions."
        case .cleanSweep: return "Check off every task in a day."
        case .comeback: return "Come back after a few days away, or rescue a day that slipped."
        }
    }

    /// What Milo says when you unlock it.
    var unlockLine: LocalizedStringResource {
        switch self {
        case .firstStep: return "The first one is the hardest. Milo is keeping this one close."
        case .steady: return "Seven days in a row. Milo is keeping this one somewhere safe."
        case .deepDiver: return "Ninety unbroken minutes. That's rare, and it's yours."
        case .weekWon: return "Every priority, done. What a week."
        case .earlyBird: return "Focus before nine. The quiet hours suit you."
        case .nightOwl: return "A late, calm session. Don't forget to rest."
        case .tenHours: return "Ten hours of real focus, one session at a time."
        case .fiftyHours: return "Fifty hours. You've built something here."
        case .goalGetter: return "A whole month's goal, finished."
        case .ironWill: return "Five Hard Mode sessions, seen through."
        case .cleanSweep: return "Every task, checked. Go enjoy the evening."
        case .comeback: return "Welcome back. No catching up needed."
        }
    }
}

// MARK: - Shapes

/// Polygon in 100×100 unit space, scaled to the rect.
nonisolated struct GemShape: Shape {
    var points: [CGPoint]

    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard let first = points.first else { return p }
        let sx = rect.width / 100, sy = rect.height / 100
        p.move(to: CGPoint(x: rect.minX + first.x * sx, y: rect.minY + first.y * sy))
        for pt in points.dropFirst() { p.addLine(to: CGPoint(x: rect.minX + pt.x * sx, y: rect.minY + pt.y * sy)) }
        p.closeSubpath()
        return p
    }

    static func centroid(_ pts: [CGPoint]) -> CGPoint {
        guard !pts.isEmpty else { return CGPoint(x: 50, y: 50) }
        let x = pts.map(\.x).reduce(0, +) / CGFloat(pts.count)
        let y = pts.map(\.y).reduce(0, +) / CGFloat(pts.count)
        return CGPoint(x: x, y: y)
    }

    /// The "table": outline scaled toward the centre and nudged up.
    static func table(_ pts: [CGPoint]) -> [CGPoint] {
        let c = centroid(pts)
        return pts.map { CGPoint(x: c.x + ($0.x - c.x) * 0.52, y: c.y - 4 + ($0.y - c.y) * 0.52) }
    }
}

/// Lines from each outline vertex to the table vertex.
nonisolated struct GemFacets: Shape {
    var points: [CGPoint]

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let inner = GemShape.table(points)
        let sx = rect.width / 100, sy = rect.height / 100
        for (a, b) in zip(points, inner) {
            p.move(to: CGPoint(x: rect.minX + a.x * sx, y: rect.minY + a.y * sy))
            p.addLine(to: CGPoint(x: rect.minX + b.x * sx, y: rect.minY + b.y * sy))
        }
        return p
    }
}

// MARK: - View

/// An iridescent gem: mesh gradient fill with a slow hue shimmer, facets and a specular highlight.
struct GemView: View {
    let milestone: MilestoneID
    var size: CGFloat = 64
    var locked: Bool = false
    var animated: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let pts = milestone.outline
        let shape = GemShape(points: pts)
        let c = GemShape.centroid(pts)
        let unit = size / 100
        ZStack {
            if locked {
                shape.fill(Color.white.opacity(0.5))
                GemFacets(points: pts).stroke(Palette.inkTertiary.opacity(0.35), lineWidth: max(0.6, 0.8 * unit))
                GemShape(points: GemShape.table(pts)).fill(Color.white.opacity(0.35))
                shape.stroke(Palette.inkTertiary.opacity(0.55), style: StrokeStyle(lineWidth: max(0.8, 1.2 * unit), lineJoin: .round))
            } else {
                let colors = milestone.gemColors
                TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !(animated && !reduceMotion))) { tl in
                    let t = tl.date.timeIntervalSinceReferenceDate
                    let wobble = Float(animated && !reduceMotion ? sin(t * 2 * .pi / 7) * 0.08 : 0)
                    shape
                        .fill(MeshGradient(
                            width: 3, height: 3,
                            points: [
                                SIMD2<Float>(0, 0), SIMD2<Float>(0.5, 0), SIMD2<Float>(1, 0),
                                SIMD2<Float>(0, 0.5), SIMD2<Float>(0.5 + wobble, 0.5 - wobble), SIMD2<Float>(1, 0.5),
                                SIMD2<Float>(0, 1), SIMD2<Float>(0.5, 1), SIMD2<Float>(1, 1),
                            ],
                            colors: [
                                colors[0], colors[0], colors[1],
                                colors[3], colors[1], colors[2],
                                colors[1], colors[2], colors[3],
                            ]))
                        .hueRotation(.degrees(animated && !reduceMotion ? sin(t * 2 * .pi / 6) * 14 : 0))
                }
                GemFacets(points: pts).stroke(Color.white.opacity(0.45), lineWidth: max(0.5, 0.9 * unit))
                GemShape(points: GemShape.table(pts))
                    .fill(Color.white.opacity(0.22))
                    .overlay(GemShape(points: GemShape.table(pts)).stroke(Color.white.opacity(0.6), lineWidth: max(0.5, 0.9 * unit)))
                Ellipse()
                    .fill(Color.white.opacity(0.85))
                    .frame(width: 20 * unit, height: 10 * unit)
                    .rotationEffect(.degrees(-30))
                    .blur(radius: 1.6 * unit)
                    .position(x: (c.x - 12) * unit, y: (c.y - 16) * unit)
                Circle()
                    .fill(Color.white)
                    .frame(width: 3.6 * unit, height: 3.6 * unit)
                    .position(x: (c.x - 15) * unit, y: (c.y - 18) * unit)
                shape.stroke(colors[2].opacity(0.55), style: StrokeStyle(lineWidth: max(0.8, 1.4 * unit), lineJoin: .round))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Rectangle())
        .accessibilityElement()
        .accessibilityLabel(Text(milestone.title))
        .accessibilityValue(locked ? Text("Locked") : Text("Unlocked"))
    }
}

/// A small frosted pedestal for the gem grid.
struct GemPedestal: View {
    var width: CGFloat = 56

    var body: some View {
        ZStack(alignment: .top) {
            Ellipse()
                .fill(Color(hex: 0x3A4A3E, opacity: 0.08))
                .frame(width: width * 0.7, height: width * 0.16)
                .offset(y: width * 0.26)
            UnevenRoundedRectangle(bottomLeadingRadius: width * 0.3, bottomTrailingRadius: width * 0.3, style: .continuous)
                .fill(LinearGradient(colors: [Color.white.opacity(0.95), Color(hex: 0xE3E8E1)], startPoint: .top, endPoint: .bottom))
                .frame(width: width * 0.6, height: width * 0.16)
                .offset(y: width * 0.06)
            Ellipse()
                .fill(Color.white)
                .overlay(Ellipse().stroke(Color(hex: 0x506455, opacity: 0.12), lineWidth: 1))
                .frame(width: width * 0.6, height: width * 0.12)
        }
        .frame(width: width, height: width * 0.4, alignment: .top)
        .accessibilityHidden(true)
    }
}

#Preview("Gems") {
    LazyVGrid(columns: [GridItem(.adaptive(minimum: 80))]) {
        ForEach(MilestoneID.allCases) { m in
            VStack(spacing: 0) {
                GemView(milestone: m, size: 64)
                GemPedestal()
            }
        }
    }
    .padding()
}

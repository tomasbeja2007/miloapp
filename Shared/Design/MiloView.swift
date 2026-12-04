import SwiftUI

/// Milo's moods (DESIGN.md §9).
nonisolated enum MiloMood: String, CaseIterable, Sendable, Identifiable {
    case idle, happy, cheering, proud, sleepy, meditating, curious, wave, supportive
    var id: String { rawValue }

    var hasOpenEyes: Bool {
        switch self {
        case .idle, .curious, .wave, .supportive: return true
        default: return false
        }
    }
}

/// Milo, drawn from vectors so he can breathe, blink, look around and squash.
/// A round, mochi-soft pearl with dot eyes, rosy cheeks and little side nubs.
/// Geometry mirrors `design-assets/milo.mjs` (100×100 unit space).
struct MiloView: View {
    var mood: MiloMood = .idle
    var size: CGFloat = 120
    /// Streak stage 0…4 (gold rays, then a glow). `nil` reads the environment (set from the streak at the root).
    var sproutStage: Int? = nil
    var animated: Bool = true
    /// Direction to look at, each component in −1…1 (eye-tracking on onboarding).
    var lookAt: CGPoint? = nil
    var showsShadow: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.miloSproutStage) private var environmentStage
    @Environment(\.colorScheme) private var colorScheme
    @State private var squash = CGSize(width: 1, height: 1)
    @State private var appeared = Date()

    var body: some View {
        // Streak rays only on big Milos (heroes, sheets); small avatars stay clean.
        let stage = size >= 80 ? (sproutStage ?? environmentStage) : 0
        let isAnimated = animated && !reduceMotion
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isAnimated)) { timeline in
            let state = MiloRenderer.State(mood: mood, stage: stage,
                                           time: isAnimated ? timeline.date.timeIntervalSince(appeared) : 0,
                                           animated: isAnimated, lookAt: lookAt ?? .zero, showsShadow: showsShadow,
                                           isDark: colorScheme == .dark)
            Canvas { context, canvasSize in
                MiloRenderer.draw(in: &context, size: canvasSize, state: state)
            }
        }
        .frame(width: size, height: size)
        .scaleEffect(x: squash.width, y: squash.height, anchor: .bottom)
        .onChange(of: mood) { _, newValue in
            guard newValue == .cheering || newValue == .proud, !reduceMotion else { return }
            Task { @MainActor in
                withAnimation(.spring(duration: 0.12)) { squash = CGSize(width: 1.14, height: 0.84) }
                try? await Task.sleep(for: .milliseconds(120))
                withAnimation(.spring(duration: 0.16)) { squash = CGSize(width: 0.94, height: 1.08) }
                try? await Task.sleep(for: .milliseconds(160))
                withAnimation(.bouncy(duration: 0.4)) { squash = CGSize(width: 1, height: 1) }
            }
        }
        .accessibilityHidden(true)
    }
}

private nonisolated struct SproutStageKey: EnvironmentKey {
    static let defaultValue: Int = 0
}

extension EnvironmentValues {
    /// Milo's streak stage (0…4). Name kept from the sprout era.
    var miloSproutStage: Int {
        get { self[SproutStageKey.self] }
        set { self[SproutStageKey.self] = newValue }
    }
}

// MARK: - Renderer

nonisolated enum MiloRenderer {
    nonisolated struct State {
        var mood: MiloMood
        var stage: Int
        var time: Double
        var animated: Bool
        var lookAt: CGPoint
        var showsShadow: Bool
        var isDark: Bool = false
    }

    static let ink = Color(hex: 0x2B2A27)
    static let outline = Color(hex: 0x605242, opacity: 0.22)
    static let gold = Color(hex: 0xE9CF8C)
    static let leftEye = CGPoint(x: 38.5, y: 55.5)
    static let rightEye = CGPoint(x: 61.5, y: 55.5)
    static let mouthY: CGFloat = 62

    /// Mochi body: a little wider than tall, soft flat-ish base.
    static func bodyPath() -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 50, y: 28))
        p.addCurve(to: CGPoint(x: 86, y: 57.5), control1: CGPoint(x: 70.5, y: 28), control2: CGPoint(x: 86, y: 40.5))
        p.addCurve(to: CGPoint(x: 50, y: 89), control1: CGPoint(x: 86, y: 76), control2: CGPoint(x: 71.5, y: 89))
        p.addCurve(to: CGPoint(x: 14, y: 57.5), control1: CGPoint(x: 28.5, y: 89), control2: CGPoint(x: 14, y: 76))
        p.addCurve(to: CGPoint(x: 50, y: 28), control1: CGPoint(x: 14, y: 40.5), control2: CGPoint(x: 29.5, y: 28))
        p.closeSubpath()
        return p
    }

    /// Streak decorations only on calm moods (the others have their own extras).
    static func showsStreak(_ mood: MiloMood) -> Bool {
        switch mood {
        case .sleepy, .cheering, .wave, .meditating: return false
        default: return true
        }
    }

    private static func ellipse(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat, rotation: Double = 0) -> Path {
        let rect = CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2)
        let path = Path(ellipseIn: rect)
        guard rotation != 0 else { return path }
        let t = CGAffineTransform(translationX: cx, y: cy).rotated(by: rotation * .pi / 180).translatedBy(x: -cx, y: -cy)
        return path.applying(t)
    }

    private static func radial(_ hex: UInt32, _ opacity: Double, center: CGPoint, radius: CGFloat) -> GraphicsContext.Shading {
        .radialGradient(Gradient(colors: [Color(hex: hex, opacity: opacity), Color(hex: hex, opacity: 0)]),
                        center: center, startRadius: 0, endRadius: radius)
    }

    private static func star(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: cx, y: cy - r))
        p.addLine(to: CGPoint(x: cx + r * 0.28, y: cy - r * 0.28))
        p.addLine(to: CGPoint(x: cx + r, y: cy))
        p.addLine(to: CGPoint(x: cx + r * 0.28, y: cy + r * 0.28))
        p.addLine(to: CGPoint(x: cx, y: cy + r))
        p.addLine(to: CGPoint(x: cx - r * 0.28, y: cy + r * 0.28))
        p.addLine(to: CGPoint(x: cx - r, y: cy))
        p.addLine(to: CGPoint(x: cx - r * 0.28, y: cy - r * 0.28))
        p.closeSubpath()
        return p
    }

    static func draw(in ctx: inout GraphicsContext, size: CGSize, state s: State) {
        let scale = min(size.width, size.height) / 100
        ctx.translateBy(x: (size.width - 100 * scale) / 2, y: (size.height - 100 * scale) / 2)
        ctx.scaleBy(x: scale, y: scale)

        // Motion
        let t = s.time
        var breatheY: CGFloat = 0, bob: CGFloat = 0
        if s.animated {
            switch s.mood {
            case .sleepy:
                breatheY = CGFloat(sin(t * 2 * .pi / 4.6)) * 0.035
            case .meditating:
                bob = CGFloat(sin(t * 2 * .pi / 4.5)) * 2.2 - 3
                breatheY = CGFloat(sin(t * 2 * .pi / 4.5)) * 0.015
            case .cheering:
                bob = -CGFloat(abs(sin(t * 2 * .pi / 1.1))) * 3.2
            default:
                breatheY = CGFloat(sin(t * 2 * .pi / 3.4)) * 0.022
                bob = CGFloat(sin(t * 2 * .pi / 3.4 + .pi / 2)) * 0.9
            }
        } else if s.mood == .meditating {
            bob = -3
        } else if s.mood == .cheering {
            bob = -2
        }
        let tilt: Double = s.mood == .curious ? -4 : (s.mood == .supportive ? 3 : 0)
        let streak = showsStreak(s.mood) ? s.stage : 0

        // Ground shadow
        if s.showsShadow {
            let w: CGFloat = s.mood == .meditating ? 22 : 28
            ctx.fill(ellipse(50, 93.5, w * (1 - bob / 40), 3.2), with: .color(Color(hex: 0x4A4036, opacity: s.mood == .meditating ? 0.06 : 0.10)))
        }
        // Meditating halo / streak glow
        if s.mood == .meditating || streak >= 4 {
            let hex: UInt32 = s.mood == .meditating ? 0xF2E9DC : 0xF3E2B0
            let pulse = s.animated ? 1 + CGFloat(sin(t * 2 * .pi / 3.2)) * 0.03 : 1
            ctx.fill(ellipse(50, 58 + bob, 46 * pulse, 42 * pulse), with: .radialGradient(
                Gradient(stops: [.init(color: Color(hex: hex, opacity: 0), location: 0.6),
                                 .init(color: Color(hex: hex, opacity: 0.75), location: 0.78),
                                 .init(color: Color(hex: hex, opacity: 0), location: 1)]),
                center: CGPoint(x: 50, y: 58 + bob), startRadius: 0, endRadius: 46 * pulse))
        }

        var body = ctx
        body.translateBy(x: 0, y: bob)
        // Breathing: scale around the base of the body.
        body.translateBy(x: 50, y: 89)
        body.scaleBy(x: 1 - breatheY * 0.5, y: 1 + breatheY)
        body.translateBy(x: -50, y: -89)
        body.translateBy(x: 50, y: 60)
        body.rotate(by: .degrees(tilt))
        body.translateBy(x: -50, y: -60)

        let mochi = bodyPath()
        body.fill(mochi, with: .radialGradient(
            Gradient(stops: [.init(color: .white, location: 0), .init(color: Color(hex: 0xFBF6EF), location: 0.45), .init(color: Color(hex: 0xECE2D5), location: 1)]),
            center: CGPoint(x: 40, y: 47), startRadius: 0, endRadius: 52))

        // Faint opal tint over a warm pearl base (slowly shifting)
        let drift = s.animated ? CGFloat(sin(t * 2 * .pi / 9)) * 3 : 0
        body.drawLayer { layer in
            layer.clip(to: mochi)
            let all = Path(CGRect(x: 0, y: 0, width: 100, height: 100))
            layer.fill(all, with: radial(0xCBEBDD, 0.28, center: CGPoint(x: 20 + drift, y: 80), radius: 45))
            layer.fill(all, with: radial(0xE0D6FA, 0.30, center: CGPoint(x: 88 - drift, y: 52), radius: 40))
            layer.fill(all, with: radial(0xF0DAC3, 0.80, center: CGPoint(x: 55, y: 100 - drift), radius: 55))
            layer.drawLayer { soft in
                soft.addFilter(.blur(radius: 2.2))
                soft.fill(ellipse(36, 38, 11, 6, rotation: -22), with: .color(.white.opacity(0.9)))
                var shade = Path()
                shade.move(to: CGPoint(x: 16, y: 74))
                shade.addCurve(to: CGPoint(x: 86, y: 72), control1: CGPoint(x: 28, y: 90), control2: CGPoint(x: 72, y: 92))
                shade.addLine(to: CGPoint(x: 92, y: 100))
                shade.addLine(to: CGPoint(x: 8, y: 100))
                shade.closeSubpath()
                soft.fill(shade, with: .color(Color(hex: 0xB9A894, opacity: 0.16)))
            }
        }
        if streak >= 4 {
            body.stroke(mochi, with: .color(gold.opacity(0.8)), lineWidth: 1.2)
        } else {
            body.stroke(mochi, with: .color(outline), lineWidth: 0.8)
        }

        drawArms(in: &body, mood: s.mood, time: t, animated: s.animated)

        // Cheeks
        body.fill(ellipse(leftEye.x - 9, 62.5, 6.2, 3.6), with: radial(0xF5A3AA, 0.7, center: CGPoint(x: leftEye.x - 9, y: 62.5), radius: 6.2))
        body.fill(ellipse(rightEye.x + 9, 62.5, 6.2, 3.6), with: radial(0xF5A3AA, 0.7, center: CGPoint(x: rightEye.x + 9, y: 62.5), radius: 6.2))

        drawEyes(in: &body, mood: s.mood, time: t, animated: s.animated, look: s.lookAt)
        drawMouth(in: &body, mood: s.mood)

        drawStreak(in: &ctx, stage: streak, time: t, animated: s.animated)
        drawExtras(in: &ctx, mood: s.mood, time: t, animated: s.animated, isDark: s.isDark)
    }

    private static func drawArms(in ctx: inout GraphicsContext, mood: MiloMood, time t: Double, animated: Bool) {
        func arm(_ cx: CGFloat, _ cy: CGFloat, _ rot: Double) {
            let p = ellipse(cx, cy, 5.8, 6.8, rotation: rot)
            ctx.fill(p, with: .radialGradient(Gradient(colors: [.white, Color(hex: 0xEDE6DC)]),
                                              center: CGPoint(x: cx - 1.5, y: cy - 2.5), startRadius: 0, endRadius: 9))
            ctx.stroke(p, with: .color(outline), lineWidth: 0.7)
        }
        switch mood {
        case .cheering:
            let flap = animated ? sin(t * 2 * .pi / 0.55) * 8 : 0
            arm(16, 63, -12); arm(83.5, 46, -28 - flap)
        case .wave:
            let wave = animated ? sin(t * 2 * .pi / 0.9) * 16 : 0
            arm(16, 63, -10); arm(84.5, 47, -30 + wave)
        case .meditating:
            arm(21.5, 79, -50); arm(78.5, 79, 50)
        default:
            arm(16, 63, -10); arm(84, 63, 10)
        }
    }

    private static func drawEyes(in ctx: inout GraphicsContext, mood: MiloMood, time t: Double, animated: Bool, look: CGPoint) {
        let L = leftEye, R = rightEye
        let ink = Self.ink
        // Blink every ~3.7s for 0.14s
        let phase = animated ? t.truncatingRemainder(dividingBy: 3.7) : 1
        let blink: CGFloat = (animated && phase > 3.56) ? 0.12 : 1
        let lx = max(-1, min(1, look.x)) * 1.6, ly = max(-1, min(1, look.y)) * 1.2

        func open(_ c: CGPoint, _ k: CGFloat) {
            let cx = c.x + lx, cy = c.y + ly
            var e = ctx
            e.translateBy(x: cx, y: cy)
            e.scaleBy(x: 1, y: blink)
            e.translateBy(x: -cx, y: -cy)
            e.fill(ellipse(cx, cy, 3.3 * k, 4.1 * k), with: .color(ink))
            if blink > 0.5 {
                e.fill(ellipse(cx + 1.1 * k, cy - 1.5 * k, 1.2 * k, 1.2 * k), with: .color(.white))
                e.fill(ellipse(cx - 1.1 * k, cy + 1.5 * k, 0.5 * k, 0.5 * k), with: .color(.white.opacity(0.7)))
            }
        }
        func arc(_ c: CGPoint, up: Bool) {
            var p = Path()
            if up {
                p.move(to: CGPoint(x: c.x - 3.8, y: c.y + 1.2))
                p.addQuadCurve(to: CGPoint(x: c.x + 3.8, y: c.y + 1.2), control: CGPoint(x: c.x, y: c.y - 3.4))
            } else {
                p.move(to: CGPoint(x: c.x - 3.8, y: c.y + 0.4))
                p.addQuadCurve(to: CGPoint(x: c.x + 3.8, y: c.y + 0.4), control: CGPoint(x: c.x, y: c.y + 4.2))
            }
            ctx.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: up ? 2 : 1.9, lineCap: .round))
        }
        switch mood {
        case .happy, .cheering, .proud, .wave:
            arc(L, up: true); arc(R, up: true)
        case .sleepy, .meditating:
            arc(L, up: false); arc(R, up: false)
        case .curious:
            open(L, 0.9); open(CGPoint(x: R.x, y: R.y - 0.6), 1.1)
        case .supportive:
            open(CGPoint(x: L.x, y: L.y + 0.5), 0.92); open(CGPoint(x: R.x, y: R.y + 0.5), 0.92)
            var b1 = Path()
            b1.move(to: CGPoint(x: L.x - 3.6, y: L.y - 6.4))
            b1.addQuadCurve(to: CGPoint(x: L.x + 3.2, y: L.y - 8.8), control: CGPoint(x: L.x - 0.2, y: L.y - 7.6))
            var b2 = Path()
            b2.move(to: CGPoint(x: R.x + 3.6, y: R.y - 6.4))
            b2.addQuadCurve(to: CGPoint(x: R.x - 3.2, y: R.y - 8.8), control: CGPoint(x: R.x + 0.2, y: R.y - 7.6))
            ctx.stroke(b1, with: .color(ink.opacity(0.75)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            ctx.stroke(b2, with: .color(ink.opacity(0.75)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
        case .idle:
            open(L, 1); open(R, 1)
        }
    }

    private static func drawMouth(in ctx: inout GraphicsContext, mood: MiloMood) {
        let ink = Self.ink
        let y = mouthY
        func curve(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ cy: CGFloat, _ w: CGFloat) {
            var p = Path()
            p.move(to: CGPoint(x: x0, y: y0))
            p.addQuadCurve(to: CGPoint(x: x1, y: y0), control: CGPoint(x: 50, y: cy))
            ctx.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: w, lineCap: .round))
        }
        switch mood {
        case .cheering:
            var p = Path()
            p.move(to: CGPoint(x: 45.6, y: y - 0.6))
            p.addLine(to: CGPoint(x: 54.4, y: y - 0.6))
            p.addQuadCurve(to: CGPoint(x: 50, y: y + 5.6), control: CGPoint(x: 53.8, y: y + 5.6))
            p.addQuadCurve(to: CGPoint(x: 45.6, y: y - 0.6), control: CGPoint(x: 46.2, y: y + 5.6))
            p.closeSubpath()
            ctx.fill(p, with: .color(ink))
            ctx.fill(ellipse(50, y + 4, 2.4, 1.1), with: .color(Color(hex: 0xF0959A)))
        case .happy, .proud, .wave: curve(46, y - 0.4, 54, y + 4, 1.9)
        case .sleepy: curve(47.6, y + 0.6, 52.4, y + 2, 1.6)
        case .meditating: curve(47, y, 53, y + 2.2, 1.7)
        case .curious: ctx.fill(ellipse(50, y + 1, 1.5, 1.8), with: .color(ink))
        case .supportive: curve(46.8, y + 1.2, 53.2, y + 3, 1.7)
        case .idle: curve(46.6, y - 0.2, 53.4, y + 3.2, 1.8)
        }
    }

    /// Stage 1–3: soft gold rays (right first, then both sides). Stage 4: sparkles (the glow + rim are drawn with the body).
    private static func drawStreak(in ctx: inout GraphicsContext, stage: Int, time t: Double, animated: Bool) {
        guard stage > 0 else { return }
        if stage >= 4 {
            let twinkle = animated ? 0.8 + 0.2 * sin(t * 2 * .pi / 1.6) : 1
            ctx.fill(star(84, 22, 4 * twinkle), with: .color(gold))
            ctx.fill(star(16, 27, 2.8 * (1.8 - twinkle)), with: .color(gold))
            return
        }
        let right: [(CGFloat, CGFloat, Double)] = [(74, 22, -70), (80.5, 25.5, -45), (85, 31, -20)]
        let left: [(CGFloat, CGFloat, Double)] = [(26, 22, -110), (19.5, 25.5, -135), (15, 31, -160)]
        var rays = Array(right.prefix(stage == 1 ? 2 : 3))
        if stage >= 3 { rays += left.prefix(2) }
        let glimmer = animated ? 0.75 + 0.25 * sin(t * 2 * .pi / 2.4) : 1
        for (x, y, a) in rays {
            let r = a * .pi / 180
            var p = Path()
            p.move(to: CGPoint(x: x, y: y))
            p.addLine(to: CGPoint(x: x + CGFloat(cos(r)) * 4.6, y: y + CGFloat(sin(r)) * 4.6))
            ctx.stroke(p, with: .color(gold.opacity(glimmer)), style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
        }
    }

    private static func drawExtras(in ctx: inout GraphicsContext, mood: MiloMood, time t: Double, animated: Bool, isDark: Bool) {
        let mark = isDark ? Color.white.opacity(0.85) : ink
        switch mood {
        case .sleepy:
            let cycle = animated ? t.truncatingRemainder(dividingBy: 3) : 0
            let rise = CGFloat(cycle) * 2
            let alpha = animated ? 1 - cycle / 3 : 1
            func zee(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat) -> Path {
                var p = Path()
                p.move(to: CGPoint(x: x, y: y))
                p.addLine(to: CGPoint(x: x + w, y: y))
                p.addLine(to: CGPoint(x: x, y: y + w))
                p.addLine(to: CGPoint(x: x + w, y: y + w))
                return p
            }
            ctx.stroke(zee(76, 21 - rise, 4.2), with: .color(mark.opacity(alpha)), style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round))
            ctx.stroke(zee(82.5, 15 - rise, 2.9), with: .color(mark.opacity(alpha * 0.8)), style: StrokeStyle(lineWidth: 1.1, lineCap: .round, lineJoin: .round))
        case .cheering:
            let twinkle = animated ? 0.7 + 0.3 * sin(t * 2 * .pi / 1.4) : 1
            ctx.fill(star(86, 22, 4 * twinkle), with: .color(gold))
            ctx.fill(star(13, 29, 2.6 * (1.7 - twinkle)), with: .color(gold.opacity(0.9)))
        case .wave:
            let fade = animated ? 0.55 + 0.45 * abs(sin(t * 2 * .pi / 0.9)) : 0.8
            var a = Path()
            a.move(to: CGPoint(x: 91, y: 38.5))
            a.addQuadCurve(to: CGPoint(x: 91.6, y: 44.6), control: CGPoint(x: 93.4, y: 41.5))
            var b = Path()
            b.move(to: CGPoint(x: 93.8, y: 36))
            b.addQuadCurve(to: CGPoint(x: 94.4, y: 45.6), control: CGPoint(x: 97.2, y: 40.8))
            ctx.stroke(a, with: .color(mark.opacity(fade)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
            ctx.stroke(b, with: .color(mark.opacity(fade)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
        default:
            break
        }
    }
}

#Preview("Milo moods") {
    ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110))], spacing: 16) {
            ForEach(MiloMood.allCases) { mood in
                VStack {
                    MiloView(mood: mood, size: 100, sproutStage: 0)
                    Text(mood.rawValue).font(.caption)
                }
            }
        }
        .padding()
        HStack {
            ForEach(0..<5, id: \.self) { stage in MiloView(mood: .happy, size: 90, sproutStage: stage) }
        }
    }
}

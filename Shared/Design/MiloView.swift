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
/// Geometry mirrors `design-assets/milo.mjs` (100×100 unit space).
struct MiloView: View {
    var mood: MiloMood = .idle
    var size: CGFloat = 120
    /// 0 = seed … 4 = blossom. `nil` reads the environment (set from the streak at the root).
    var sproutStage: Int? = nil
    var animated: Bool = true
    /// Direction to look at, each component in −1…1 (eye-tracking on onboarding).
    var lookAt: CGPoint? = nil
    var showsShadow: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.miloSproutStage) private var environmentStage
    @State private var squash = CGSize(width: 1, height: 1)
    @State private var appeared = Date()

    var body: some View {
        let stage = sproutStage ?? environmentStage
        let isAnimated = animated && !reduceMotion
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isAnimated)) { timeline in
            let state = MiloRenderer.State(mood: mood, stage: stage,
                                           time: isAnimated ? timeline.date.timeIntervalSince(appeared) : 0,
                                           animated: isAnimated, lookAt: lookAt ?? .zero, showsShadow: showsShadow)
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
    static let defaultValue: Int = 2
}

extension EnvironmentValues {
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
    }

    static let ink = Color(hex: 0x26302A)

    static func bodyPath() -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 50, y: 27))
        p.addCurve(to: CGPoint(x: 84.5, y: 53), control1: CGPoint(x: 67, y: 27), control2: CGPoint(x: 81, y: 36))
        p.addCurve(to: CGPoint(x: 51, y: 89), control1: CGPoint(x: 88, y: 71), control2: CGPoint(x: 77, y: 88.5))
        p.addCurve(to: CGPoint(x: 15.5, y: 55), control1: CGPoint(x: 25, y: 89.5), control2: CGPoint(x: 12, y: 74))
        p.addCurve(to: CGPoint(x: 50, y: 27), control1: CGPoint(x: 18.5, y: 37), control2: CGPoint(x: 33, y: 27))
        p.closeSubpath()
        return p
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

    static func draw(in ctx: inout GraphicsContext, size: CGSize, state s: State) {
        let scale = min(size.width, size.height) / 100
        ctx.translateBy(x: (size.width - 100 * scale) / 2, y: (size.height - 100 * scale) / 2)
        ctx.scaleBy(x: scale, y: scale)

        // Motion
        let t = s.time
        var breatheY: CGFloat = 0, bob: CGFloat = 0, tilt: Double = 0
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
        }
        switch s.mood {
        case .curious: tilt = -7
        case .supportive: tilt = 3
        default: tilt = 0
        }

        // Ground shadow
        if s.showsShadow {
            let w: CGFloat = s.mood == .meditating ? 22 : 27
            ctx.fill(ellipse(50, 93.5, w * (1 - bob / 40), 3.4), with: .color(Color(hex: 0x3A4A3E, opacity: s.mood == .meditating ? 0.07 : 0.11)))
        }
        if s.mood == .meditating {
            ctx.fill(ellipse(50, 58 + bob, 44, 40), with: .radialGradient(
                Gradient(stops: [.init(color: Color(hex: 0xC9EBDD, opacity: 0), location: 0.55),
                                 .init(color: Color(hex: 0xC9EBDD, opacity: 0.5), location: 0.8),
                                 .init(color: Color(hex: 0xC9EBDD, opacity: 0), location: 1)]),
                center: CGPoint(x: 50, y: 58 + bob), startRadius: 0, endRadius: 44))
        }

        var body = ctx
        body.translateBy(x: 0, y: bob)
        // Breathing: scale around the base of the body.
        body.translateBy(x: 50, y: 89)
        body.scaleBy(x: 1 - breatheY * 0.5, y: 1 + breatheY)
        body.rotate(by: .degrees(tilt))
        body.translateBy(x: -50, y: -89)

        let pebble = bodyPath()
        body.fill(pebble, with: .radialGradient(
            Gradient(stops: [.init(color: .white, location: 0), .init(color: Color(hex: 0xF6F3EE), location: 0.42), .init(color: Color(hex: 0xE2E4DC), location: 1)]),
            center: CGPoint(x: 42.7, y: 47), startRadius: 0, endRadius: 55))

        // Iridescent opal sheen (slowly shifting)
        let drift = s.animated ? CGFloat(sin(t * 2 * .pi / 9)) * 3 : 0
        body.drawLayer { layer in
            layer.clip(to: pebble)
            layer.fill(Path(CGRect(x: 0, y: 0, width: 100, height: 100)), with: radial(0xBFE8D6, 0.95, center: CGPoint(x: 22 + drift, y: 78), radius: 45))
            layer.fill(Path(CGRect(x: 0, y: 0, width: 100, height: 100)), with: radial(0xD9CCFA, 0.9, center: CGPoint(x: 86 - drift, y: 50), radius: 42))
            layer.fill(Path(CGRect(x: 0, y: 0, width: 100, height: 100)), with: radial(0xFBD6C2, 0.9, center: CGPoint(x: 62, y: 96 - drift), radius: 40))
            layer.fill(Path(CGRect(x: 0, y: 0, width: 100, height: 100)), with: radial(0xCFE6FA, 0.8, center: CGPoint(x: 70 + drift, y: 22), radius: 30))
            layer.drawLayer { soft in
                soft.addFilter(.blur(radius: 2.2))
                var sheen = Path()
                sheen.move(to: CGPoint(x: 20, y: 47))
                sheen.addCurve(to: CGPoint(x: 60, y: 43), control1: CGPoint(x: 34, y: 40), control2: CGPoint(x: 46, y: 49))
                sheen.addCurve(to: CGPoint(x: 86, y: 47), control1: CGPoint(x: 70, y: 39), control2: CGPoint(x: 78, y: 42))
                soft.stroke(sheen, with: .color(.white.opacity(0.55)), lineWidth: 3.2)
                soft.fill(ellipse(35, 38, 11, 6.5, rotation: -24), with: .color(.white.opacity(0.9)))
                var shade = Path()
                shade.move(to: CGPoint(x: 18, y: 76))
                shade.addCurve(to: CGPoint(x: 84, y: 74), control1: CGPoint(x: 28, y: 90), control2: CGPoint(x: 70, y: 93))
                shade.addLine(to: CGPoint(x: 90, y: 100))
                shade.addLine(to: CGPoint(x: 10, y: 100))
                shade.closeSubpath()
                soft.fill(shade, with: .color(Color(hex: 0x9FB2A4, opacity: 0.16)))
            }
            layer.fill(ellipse(31.5, 36, 3.2, 1.9, rotation: -24), with: .color(.white))
        }
        body.stroke(pebble, with: .color(Color(hex: 0x34463A, opacity: 0.17)), lineWidth: 0.8)

        drawArms(in: &body, mood: s.mood, time: t, animated: s.animated)

        // Cheeks
        body.fill(ellipse(32.5, 66.5, 6, 3.6), with: radial(0xF6A9AE, 0.75, center: CGPoint(x: 32.5, y: 66.5), radius: 6))
        body.fill(ellipse(67.5, 66.5, 6, 3.6), with: radial(0xF6A9AE, 0.75, center: CGPoint(x: 67.5, y: 66.5), radius: 6))

        drawEyes(in: &body, mood: s.mood, time: t, animated: s.animated, look: s.lookAt)
        drawMouth(in: &body, mood: s.mood)
        drawSprout(in: &body, stage: s.stage, mood: s.mood, time: t, animated: s.animated)

        drawExtras(in: &ctx, mood: s.mood, time: t, animated: s.animated)
    }

    private static func drawArms(in ctx: inout GraphicsContext, mood: MiloMood, time t: Double, animated: Bool) {
        func arm(_ cx: CGFloat, _ cy: CGFloat, _ rot: Double) {
            let p = ellipse(cx, cy, 4.4, 6.4, rotation: rot)
            ctx.fill(p, with: .radialGradient(Gradient(colors: [.white, Color(hex: 0xE6E7E0)]),
                                              center: CGPoint(x: cx - 1.5, y: cy - 2.5), startRadius: 0, endRadius: 8))
            ctx.stroke(p, with: .color(Color(hex: 0x34463A, opacity: 0.20)), lineWidth: 0.7)
        }
        switch mood {
        case .cheering:
            let flap = animated ? sin(t * 2 * .pi / 0.55) * 8 : 0
            arm(19, 47, 40 + flap); arm(81, 47, -40 - flap)
        case .wave:
            let wave = animated ? sin(t * 2 * .pi / 0.9) * 16 : 0
            arm(17.5, 70, -18); arm(83, 47, -36 + wave)
        case .meditating:
            arm(23, 77, -64); arm(77, 77, 64)
        case .proud:
            arm(19, 71, 30); arm(81, 71, -30)
        default:
            arm(17.5, 70, -18); arm(82.5, 70, 18)
        }
    }

    private static func drawEyes(in ctx: inout GraphicsContext, mood: MiloMood, time t: Double, animated: Bool, look: CGPoint) {
        let L = CGPoint(x: 40.5, y: 59), R = CGPoint(x: 59.5, y: 59)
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
            e.fill(ellipse(cx, cy, 3.3 * k, 4.3 * k), with: .color(ink))
            if blink > 0.5 {
                e.fill(ellipse(cx + 1.1 * k, cy - 1.6 * k, 1.25 * k, 1.25 * k), with: .color(.white))
                e.fill(ellipse(cx - 1.2 * k, cy + 1.6 * k, 0.55 * k, 0.55 * k), with: .color(.white.opacity(0.7)))
            }
        }
        func arc(_ c: CGPoint, up: Bool) {
            var p = Path()
            if up {
                p.move(to: CGPoint(x: c.x - 3.6, y: c.y + 1.2))
                p.addQuadCurve(to: CGPoint(x: c.x + 3.6, y: c.y + 1.2), control: CGPoint(x: c.x, y: c.y - 3.6))
            } else {
                p.move(to: CGPoint(x: c.x - 3.6, y: c.y + 0.4))
                p.addQuadCurve(to: CGPoint(x: c.x + 3.6, y: c.y + 0.4), control: CGPoint(x: c.x, y: c.y + 4.2))
            }
            ctx.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: up ? 2.1 : 2, lineCap: .round))
        }
        switch mood {
        case .happy, .cheering, .proud:
            arc(L, up: true); arc(R, up: true)
        case .sleepy, .meditating:
            arc(L, up: false); arc(R, up: false)
        case .curious:
            open(L, 0.92); open(CGPoint(x: R.x, y: R.y - 0.5), 1.12)
        case .supportive:
            open(CGPoint(x: L.x, y: L.y + 0.5), 0.95); open(CGPoint(x: R.x, y: R.y + 0.5), 0.95)
            var b1 = Path()
            b1.move(to: CGPoint(x: L.x - 3.8, y: L.y - 6.2))
            b1.addQuadCurve(to: CGPoint(x: L.x + 3.2, y: L.y - 8.6), control: CGPoint(x: L.x - 0.4, y: L.y - 7.4))
            var b2 = Path()
            b2.move(to: CGPoint(x: R.x + 3.8, y: R.y - 6.2))
            b2.addQuadCurve(to: CGPoint(x: R.x - 3.2, y: R.y - 8.6), control: CGPoint(x: R.x + 0.4, y: R.y - 7.4))
            ctx.stroke(b1, with: .color(ink.opacity(0.75)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            ctx.stroke(b2, with: .color(ink.opacity(0.75)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
        default:
            open(L, 1); open(R, 1)
        }
    }

    private static func drawMouth(in ctx: inout GraphicsContext, mood: MiloMood) {
        let ink = Self.ink
        func smile(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ cy: CGFloat, _ w: CGFloat) {
            var p = Path()
            p.move(to: CGPoint(x: x0, y: y0))
            p.addQuadCurve(to: CGPoint(x: x1, y: y0), control: CGPoint(x: 50, y: cy))
            ctx.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: w, lineCap: .round))
        }
        switch mood {
        case .cheering:
            var p = Path()
            p.move(to: CGPoint(x: 45, y: 66.2))
            p.addLine(to: CGPoint(x: 55, y: 66.2))
            p.addQuadCurve(to: CGPoint(x: 50, y: 72.6), control: CGPoint(x: 54.2, y: 72.6))
            p.addQuadCurve(to: CGPoint(x: 45, y: 66.2), control: CGPoint(x: 45.8, y: 72.6))
            p.closeSubpath()
            ctx.fill(p, with: .color(ink))
            ctx.fill(ellipse(50, 70.9, 2.6, 1.1), with: .color(Color(hex: 0xF08F94)))
        case .happy, .proud: smile(45.2, 66, 54.8, 71.4, 2)
        case .sleepy: ctx.fill(ellipse(50, 68, 1.9, 2.3), with: .color(ink.opacity(0.85)))
        case .curious: ctx.fill(ellipse(50.5, 67.6, 1.7, 2), with: .color(ink))
        case .supportive: smile(46.4, 67.4, 53.6, 69.6, 1.8)
        default: smile(46.2, 66.2, 53.8, 69.8, 1.9)
        }
    }

    private static func drawSprout(in ctx: inout GraphicsContext, stage: Int, mood: MiloMood, time t: Double, animated: Bool) {
        let leafA = GraphicsContext.Shading.linearGradient(Gradient(colors: [Color(hex: 0xB5E0A4), Color(hex: 0x6DAE78)]), startPoint: CGPoint(x: 36, y: 12), endPoint: CGPoint(x: 50, y: 24))
        let leafB = GraphicsContext.Shading.linearGradient(Gradient(colors: [Color(hex: 0xC6E9B0), Color(hex: 0x78B783)]), startPoint: CGPoint(x: 66, y: 10), endPoint: CGPoint(x: 50, y: 20))
        let leafStroke = Color(hex: 0x4E8A5C)
        if stage <= 0 {
            ctx.fill(ellipse(50, 26.8, 2.6, 1.9), with: .color(Color(hex: 0x7DB487)))
            return
        }
        var sway: Double = mood == .cheering ? -6 : (mood == .sleepy ? 10 : 0)
        if animated { sway += sin(t * 2 * .pi / 2.8) * 4 }
        var s = ctx
        s.translateBy(x: 50, y: 28)
        s.rotate(by: .degrees(sway))
        s.translateBy(x: -50, y: -28)

        var stem = Path()
        stem.move(to: CGPoint(x: 50, y: 28.5))
        stem.addCurve(to: CGPoint(x: 50, y: 15.5), control1: CGPoint(x: 50, y: 23), control2: CGPoint(x: 49, y: 19.5))
        s.stroke(stem, with: .color(Color(hex: 0x5E9B6A)), style: StrokeStyle(lineWidth: 1.7, lineCap: .round))

        func leaf(_ build: (inout Path) -> Void, _ shading: GraphicsContext.Shading) {
            var p = Path()
            build(&p)
            p.closeSubpath()
            s.fill(p, with: shading)
            s.stroke(p, with: .color(leafStroke), lineWidth: 0.5)
        }
        if stage >= 1 {
            leaf({ p in
                p.move(to: CGPoint(x: 49.6, y: 21.4))
                p.addCurve(to: CGPoint(x: 36.2, y: 14), control1: CGPoint(x: 43.4, y: 23.4), control2: CGPoint(x: 37.6, y: 20.4))
                p.addCurve(to: CGPoint(x: 49.6, y: 21.4), control1: CGPoint(x: 42.6, y: 12.8), control2: CGPoint(x: 48.4, y: 15.4))
            }, leafA)
        }
        if stage >= 2 {
            leaf({ p in
                p.move(to: CGPoint(x: 50.2, y: 17.6))
                p.addCurve(to: CGPoint(x: 65.4, y: 12.4), control1: CGPoint(x: 54, y: 11.6), control2: CGPoint(x: 60.8, y: 9.8))
                p.addCurve(to: CGPoint(x: 50.2, y: 17.6), control1: CGPoint(x: 62.4, y: 18.4), control2: CGPoint(x: 55.8, y: 20.2))
            }, leafB)
        }
        if stage >= 3 {
            leaf({ p in
                p.move(to: CGPoint(x: 49.8, y: 24.2))
                p.addCurve(to: CGPoint(x: 58.8, y: 18.6), control1: CGPoint(x: 54.6, y: 24.6), control2: CGPoint(x: 58, y: 22.2))
                p.addCurve(to: CGPoint(x: 49.8, y: 24.2), control1: CGPoint(x: 54.6, y: 18.4), control2: CGPoint(x: 51, y: 20.6))
            }, leafA)
        }
        if stage >= 4 {
            s.fill(ellipse(50, 14, 2.7, 2.7), with: .color(Color(hex: 0xF6C6D0)))
            s.stroke(ellipse(50, 14, 2.7, 2.7), with: .color(Color(hex: 0xE79CAD)), lineWidth: 0.6)
            s.fill(ellipse(50, 14, 1.1, 1.1), with: .color(Color(hex: 0xF9E3A6)))
        }
    }

    private static func drawExtras(in ctx: inout GraphicsContext, mood: MiloMood, time t: Double, animated: Bool) {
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
            let z = Color(hex: 0x7F9A88)
            ctx.stroke(zee(75, 23 - rise, 4.6), with: .color(z.opacity(alpha)), style: StrokeStyle(lineWidth: 1.1, lineCap: .round, lineJoin: .round))
            ctx.stroke(zee(82.5, 16 - rise, 3.2), with: .color(z.opacity(alpha * 0.7)), style: StrokeStyle(lineWidth: 0.9, lineCap: .round, lineJoin: .round))
        case .proud, .cheering:
            let twinkle = animated ? 0.7 + 0.3 * sin(t * 2 * .pi / 1.4) : 1
            func star(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> Path {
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
            ctx.fill(star(84, 28.5, 3.4 * twinkle), with: .color(Color(hex: 0xF3D78A)))
            ctx.fill(star(15, 32.4, 2.4 * (1.7 - twinkle)), with: .color(Color(hex: 0xF3D78A, opacity: 0.8)))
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
                    MiloView(mood: mood, size: 100)
                    Text(mood.rawValue).font(.caption)
                }
            }
        }
        .padding()
    }
}

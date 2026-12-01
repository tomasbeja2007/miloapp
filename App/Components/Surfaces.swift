import SwiftUI
import MiloCore

// MARK: - Backgrounds

/// Day/Night canvas with slowly drifting glow blooms (MeshGradient). Static under Reduce Motion.
struct OrbGlowBackground: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: reduceMotion)) { tl in
            let t = reduceMotion ? 0 : tl.date.timeIntervalSinceReferenceDate
            let d = Float(sin(t * 2 * .pi / 24) * 0.06)
            let e = Float(cos(t * 2 * .pi / 31) * 0.05)
            ZStack {
                Palette.canvas
                MeshGradient(
                    width: 3, height: 3,
                    points: [
                        SIMD2<Float>(0, 0), SIMD2<Float>(0.5 + d, 0), SIMD2<Float>(1, 0),
                        SIMD2<Float>(0, 0.38 + e), SIMD2<Float>(0.55 - d, 0.42 + e), SIMD2<Float>(1, 0.36 - e),
                        SIMD2<Float>(0, 1), SIMD2<Float>(0.5, 1), SIMD2<Float>(1, 1),
                    ],
                    colors: [
                        Palette.glowSage, Palette.glowSage.opacity(0.85), Palette.glowMint,
                        Palette.canvas.opacity(0), Palette.canvas.opacity(0), Palette.canvas.opacity(0),
                        Palette.glowLavender.opacity(0.6), Palette.canvas.opacity(0), Palette.glowPeach.opacity(0.6),
                    ])
                .opacity(scheme == .dark ? 0.9 : 1)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// Dusk: deep moss gradient with a glow rising from the bottom that breathes slowly.
struct DuskBackground: View {
    var intensity: Double = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: reduceMotion)) { tl in
            let t = reduceMotion ? 0 : tl.date.timeIntervalSinceReferenceDate
            let breathe = Float(sin(t * 2 * .pi / 9) * 0.05)
            MeshGradient(
                width: 3, height: 3,
                points: [
                    SIMD2<Float>(0, 0), SIMD2<Float>(0.5, 0), SIMD2<Float>(1, 0),
                    SIMD2<Float>(0, 0.55), SIMD2<Float>(0.5, 0.5 - breathe), SIMD2<Float>(1, 0.6),
                    SIMD2<Float>(0, 1), SIMD2<Float>(0.5, 1), SIMD2<Float>(1, 1),
                ],
                colors: [
                    Palette.duskTop, Palette.duskTop, Palette.duskTop,
                    Palette.duskMid, Palette.duskGlowMoss.opacity(0.35 * intensity + 0.1), Palette.duskMid,
                    Palette.duskGlowMoss, Palette.duskGlowMoss.opacity(0.9), Palette.duskGlowTeal,
                ])
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

// MARK: - Glass

/// Frosted glass surface. Solid under Reduce Transparency; smoky in Dusk.
struct GlassSurface: View {
    var radius: CGFloat = Radius.card
    @Environment(\.moodScene) private var mood
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            if mood == .dusk {
                shape.fill(reduceTransparency ? Color(hex: 0x22312A) : Palette.duskGlass)
            } else if reduceTransparency {
                shape.fill(Palette.solidCard)
            } else {
                shape.fill(.ultraThinMaterial)
                shape.fill(Palette.glassFill)
            }
        }
        .overlay(shape.strokeBorder(mood == .dusk ? Palette.duskStroke : Palette.glassStroke, lineWidth: 1))
        .shadow(color: (mood == .dusk || scheme == .dark) ? .clear : Palette.shadow, radius: 18, x: 0, y: 10)
    }
}

extension View {
    func glassBackground(radius: CGFloat = Radius.card) -> some View {
        background(GlassSurface(radius: radius))
    }
}

struct GlassCard<Content: View>: View {
    var radius: CGFloat = Radius.card
    var padding: CGFloat = Space.m
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassBackground(radius: radius)
    }
}

/// A pastel tile (suggestion cards, settings hero).
struct PastelTile<Content: View>: View {
    var color: ColorKey
    var radius: CGFloat = Radius.card
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(color.background))
    }
}

// MARK: - Buttons

/// Solid ink capsule (secondary CTA, "Continue").
struct InkPillButtonStyle: ButtonStyle {
    var height: CGFloat = 58
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(MiloType.headline)
            .foregroundStyle(Palette.inkPillText)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Capsule().fill(Palette.inkPill))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Motion.chip, value: configuration.isPressed)
    }
}

/// Sage gradient capsule (primary CTA).
struct GlowButtonStyle: ButtonStyle {
    var height: CGFloat = 58
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(MiloType.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(
                Capsule()
                    .fill(LinearGradient(colors: Palette.primaryGradient, startPoint: .leading, endPoint: .trailing))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Motion.chip, value: configuration.isPressed)
    }
}

/// White capsule on Dusk ("Keep going", "Done").
struct LightPillButtonStyle: ButtonStyle {
    var height: CGFloat = 58
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(MiloType.headline)
            .foregroundStyle(Color(hex: 0x1D2420))
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Capsule().fill(Color.white))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Motion.chip, value: configuration.isPressed)
    }
}

/// Quiet text button.
struct GhostButtonStyle: ButtonStyle {
    var color: Color = Palette.inkSecondary
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(MiloType.body)
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// 44pt round glass icon button.
struct CircleIconButton: View {
    var systemImage: String
    var filled: Bool = false
    var label: LocalizedStringKey
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(filled ? Palette.inkPillText : Palette.ink)
                .frame(width: 44, height: 44)
                .background {
                    if filled { Circle().fill(Palette.inkPill) } else { GlassSurface(radius: 22) }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }
}

// MARK: - Sheets

/// Title row for sheets: optional close (left), serif title, optional confirm (right).
struct SheetHeader: View {
    var title: LocalizedStringKey
    var onClose: (() -> Void)? = nil
    var confirmLabel: LocalizedStringKey? = nil
    var onConfirm: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: Space.s) {
            if let onClose {
                CircleIconButton(systemImage: "xmark", label: "Close", action: onClose)
            }
            Text(title)
                .font(MiloType.displayM)
                .foregroundStyle(Palette.ink)
                .frame(maxWidth: .infinity, alignment: onClose == nil ? .leading : .center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            if let onConfirm {
                CircleIconButton(systemImage: "checkmark", filled: true, label: confirmLabel ?? "Done", action: onConfirm)
            } else if onClose != nil {
                Color.clear.frame(width: 44, height: 44)
            }
        }
        .padding(.top, Space.xs)
    }
}

extension View {
    /// Standard Milo sheet chrome: detents, 32pt radius, glassy background.
    func miloSheet(_ detents: Set<PresentationDetent> = [.large]) -> some View {
        self
            .presentationDetents(detents)
            .presentationCornerRadius(Radius.sheet)
            .presentationBackground(.thinMaterial)
            .presentationDragIndicator(.visible)
    }
}

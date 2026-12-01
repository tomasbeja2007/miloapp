import SwiftUI
import UIKit
import MiloCore

// MARK: - Colour helpers

extension Color {
    /// 0xRRGGBB
    nonisolated init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }

    /// A colour that resolves differently in light (Day) and dark (Night).
    nonisolated static func dynamic(_ light: UInt32, _ dark: UInt32, lightOpacity: Double = 1, darkOpacity: Double = 1) -> Color {
        Color(uiColor: UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            let hex = isDark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                           green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255,
                           alpha: isDark ? darkOpacity : lightOpacity)
        })
    }
}

// MARK: - Tokens (see DESIGN.md §2)

/// Milo's colour tokens. Day/Night resolve automatically from the colour scheme; Dusk tokens are fixed.
nonisolated enum Palette {
    // Canvas + glow blooms
    static let canvas = Color.dynamic(0xF6F7F3, 0x0B0F0D)
    static let glowSage = Color.dynamic(0xCFE3C9, 0x2D4033)
    static let glowMint = Color.dynamic(0xC4E6DC, 0x1F3A33)
    static let glowLavender = Color.dynamic(0xE9E3FA, 0x242138)
    static let glowPeach = Color.dynamic(0xFBE6D6, 0x2E241E)

    // Text
    static let ink = Color.dynamic(0x1D2420, 0xFFFFFF)
    static let inkSecondary = Color.dynamic(0x59625C, 0xFFFFFF, darkOpacity: 0.62)
    static let inkTertiary = Color.dynamic(0x8A928C, 0xFFFFFF, darkOpacity: 0.36)
    static let fadedLine = Color.dynamic(0x7C847E, 0xFFFFFF, darkOpacity: 0.42)
    static let hairline = Color.dynamic(0x1D2420, 0xFFFFFF, lightOpacity: 0.08, darkOpacity: 0.08)

    // Glass
    static let glassFill = Color.dynamic(0xFFFFFF, 0x151B17, lightOpacity: 0.70, darkOpacity: 0.86)
    static let glassStroke = Color.dynamic(0xFFFFFF, 0xFFFFFF, lightOpacity: 0.90, darkOpacity: 0.08)
    static let solidCard = Color.dynamic(0xFFFFFF, 0x161D18)
    static let shadow = Color(hex: 0x283E2E, opacity: 0.08)
    static let chipFill = Color.dynamic(0xFFFFFF, 0xFFFFFF, lightOpacity: 0.78, darkOpacity: 0.07)
    static let valueCapsule = Color.dynamic(0x1D2420, 0xFFFFFF, lightOpacity: 0.06, darkOpacity: 0.10)

    // Actions
    static let primaryA = Color.dynamic(0x3F5E48, 0x2C4636)
    static let primaryB = Color.dynamic(0x5A7F63, 0x4A6A51)
    static let primaryC = Color.dynamic(0x466A50, 0x34503E)
    static var primaryGradient: [Color] { [primaryA, primaryB, primaryC] }
    static let inkPill = Color.dynamic(0x1D2420, 0xF2F4F0)
    static let inkPillText = Color.dynamic(0xFFFFFF, 0x1D2420)
    static let progress = Color.dynamic(0x9E85FF, 0xB3A0FF)
    static let progressText = Color.dynamic(0x6650D6, 0xC9BCFF)
    static let on = Color.dynamic(0xCDE98A, 0xD3FF9C)
    static let onInk = Color(hex: 0x1D2420)
    static let success = Color.dynamic(0x3D7A52, 0x9BD3A8)
    static let danger = Color.dynamic(0xB8445A, 0xFF8FA0)
    static let streakFlame = Color(hex: 0xE69A5B)

    // Dusk (focus session, shield, celebrations): fixed, not scheme-dependent
    static let duskTop = Color(hex: 0x13201A)
    static let duskMid = Color(hex: 0x152519)
    static let duskBottom = Color(hex: 0x1B3024)
    static let duskGlowMoss = Color(hex: 0x2E5240)
    static let duskGlowTeal = Color(hex: 0x2B4A47)
    static let duskGlass = Color.white.opacity(0.09)
    static let duskStroke = Color.white.opacity(0.12)
    static let duskAccent = Color(hex: 0xD3FF9C)
    static let duskText = Color.white
    static let duskTextSecondary = Color.white.opacity(0.65)
    static let duskTextTertiary = Color.white.opacity(0.62) // tertiary actions must stay readable (≥ 4.5:1)

    // Leave-early wine
    static let wineTop = Color(hex: 0x70343E)
    static let wineMid = Color(hex: 0x4A2830)
    static let wineBottom = Color(hex: 0x2A1A1F)
}

// MARK: - Task pastels

nonisolated extension ColorKey {
    /// Pastel background (circle behind emoji, tiles).
    var background: Color {
        switch self {
        case .lavender: return .dynamic(0xECE7FF, 0x2B2742)
        case .peach: return .dynamic(0xFFE7D6, 0x3A2B22)
        case .lime: return .dynamic(0xEAF4C8, 0x2C331E)
        case .mint: return .dynamic(0xD9F2E8, 0x1E3530)
        case .sky: return .dynamic(0xDCEEFC, 0x1D2D3B)
        case .rose: return .dynamic(0xFCE3E9, 0x3A2329)
        case .butter: return .dynamic(0xFFF3C9, 0x38321D)
        case .lilac: return .dynamic(0xF3E4F8, 0x33253A)
        }
    }

    /// Glyph colour for SF Symbols on the pastel (icons only, not text).
    var glyph: Color {
        switch self {
        case .lavender: return .dynamic(0x7A63E0, 0xC9BCFF)
        case .peach: return .dynamic(0xC86C3E, 0xFFC2A0)
        case .lime: return .dynamic(0x627F1F, 0xCFE89A)
        case .mint: return .dynamic(0x2F8A68, 0x9BE0C4)
        case .sky: return .dynamic(0x3B7FBF, 0xA9D2F5)
        case .rose: return .dynamic(0xC24A69, 0xF6A9BD)
        case .butter: return .dynamic(0x9A7614, 0xF2D98A)
        case .lilac: return .dynamic(0x9450B2, 0xE2B6F2)
        }
    }

    /// AA-contrast text colour on the pastel background.
    var text: Color {
        switch self {
        case .lavender: return .dynamic(0x5B46C9, 0xC9BCFF)
        case .peach: return .dynamic(0xA4532A, 0xFFC2A0)
        case .lime: return .dynamic(0x4C6614, 0xCFE89A)
        case .mint: return .dynamic(0x246C51, 0x9BE0C4)
        case .sky: return .dynamic(0x2C6399, 0xA9D2F5)
        case .rose: return .dynamic(0xA23756, 0xF6A9BD)
        case .butter: return .dynamic(0x7A5C0C, 0xF2D98A)
        case .lilac: return .dynamic(0x7A3C96, 0xE2B6F2)
        }
    }

    var accessibilityName: LocalizedStringResource {
        switch self {
        case .lavender: return "Lavender"
        case .peach: return "Peach"
        case .lime: return "Lime"
        case .mint: return "Mint"
        case .sky: return "Sky"
        case .rose: return "Rose"
        case .butter: return "Butter"
        case .lilac: return "Lilac"
        }
    }
}

// MARK: - Mood

/// Day (light) / Night (dark) follow the colour scheme. Dusk is the immersive focus mood.
nonisolated enum MiloMoodScene: Sendable { case standard, dusk }

private nonisolated struct MoodSceneKey: EnvironmentKey {
    static let defaultValue: MiloMoodScene = .standard
}

extension EnvironmentValues {
    var moodScene: MiloMoodScene {
        get { self[MoodSceneKey.self] }
        set { self[MoodSceneKey.self] = newValue }
    }
}

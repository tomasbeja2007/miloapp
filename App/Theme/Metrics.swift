import SwiftUI
import UIKit

/// 4pt spacing scale (DESIGN.md §4).
enum Space {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let s: CGFloat = 12
    static let m: CGFloat = 16
    static let l: CGFloat = 20
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
    static let xxxl: CGFloat = 40
    /// Screen side margins.
    static let margin: CGFloat = 20
    /// Bottom inset so content clears the floating tab bar.
    static let tabBarClearance: CGFloat = 112
}

/// Corner radii, always `.continuous`.
enum Radius {
    static let row: CGFloat = 22
    static let card: CGFloat = 26
    static let scene: CGFloat = 28
    static let sheet: CGFloat = 32
    static let tile: CGFloat = 24
}

/// Motion presets (DESIGN.md §5).
enum Motion {
    static let check = Animation.snappy(duration: 0.28)
    static let celebrate = Animation.bouncy(duration: 0.5, extraBounce: 0.15)
    static let screen = Animation.smooth(duration: 0.35)
    static let reveal = Animation.smooth(duration: 0.9)
    static let chip = Animation.snappy(duration: 0.22)
}

/// Haptics, gated by the global setting.
@MainActor
enum Haptics {
    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: AppSettings.Keys.haptics) as? Bool ?? true
    }

    static func impact(_ intensity: CGFloat, style: UIImpactFeedbackGenerator.FeedbackStyle = .medium) {
        guard isEnabled else { return }
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.impactOccurred(intensity: max(0.05, min(1, intensity)))
    }

    static func success() {
        guard isEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        guard isEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    static func selection() {
        guard isEnabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }
}

extension View {
    /// `sensoryFeedback` that respects the global haptics toggle.
    func miloFeedback<T: Equatable>(_ feedback: SensoryFeedback, trigger: T) -> some View {
        let enabled = Haptics.isEnabled
        return sensoryFeedback(trigger: trigger) { _, _ in enabled ? feedback : nil }
    }
}

import SwiftUI
import UIKit

/// Milo's type scale (DESIGN.md §3). Every style scales with Dynamic Type.
nonisolated enum MiloType {
    static let serifName = "InstrumentSerif-Regular"
    static let serifItalicName = "InstrumentSerif-Italic"

    /// Whether the bundled display serif is available (it is not bundled in widgets/report → system serif).
    static let hasSerif: Bool = UIFont(name: serifName, size: 12) != nil

    static func serif(_ size: CGFloat, relativeTo style: Font.TextStyle = .largeTitle, italic: Bool = false) -> Font {
        if hasSerif {
            return .custom(italic ? serifItalicName : serifName, size: size, relativeTo: style)
        }
        let base = Font.system(style, design: .serif)
        return italic ? base.italic() : base
    }

    static var displayXL: Font { serif(44, relativeTo: .largeTitle) }
    static var displayL: Font { serif(34, relativeTo: .title) }
    static var displayM: Font { serif(26, relativeTo: .title2) }
    static var displayS: Font { serif(22, relativeTo: .title3) }
    static var title: Font { .system(.title2, design: .default, weight: .semibold) }
    static var headline: Font { .system(.headline, design: .default, weight: .semibold) }
    static var body: Font { .system(.body, design: .default, weight: .medium) }
    static var callout: Font { .system(.callout, design: .default, weight: .regular) }
    static var caption: Font { .system(.footnote, design: .rounded, weight: .medium) }
    static var micro: Font { .system(.caption2, design: .rounded, weight: .semibold) }
    static var count: Font { .system(.subheadline, design: .rounded, weight: .semibold).monospacedDigit() }
    static var chip: Font { .system(.subheadline, design: .rounded, weight: .semibold) }

    static func timer(_ size: CGFloat) -> Font {
        .system(size: size, weight: .light, design: .default).monospacedDigit()
    }
}

extension View {
    /// Small-caps style label: rounded, semibold, uppercase, tracked.
    func microStyle() -> some View {
        self.font(MiloType.micro).textCase(.uppercase).tracking(0.8)
    }

    func displayStyle(_ font: Font = MiloType.displayXL, tracking: CGFloat = -0.4) -> some View {
        self.font(font).tracking(tracking)
    }
}

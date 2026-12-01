import Foundation

/// Product identity in one place.
enum Brand {
    static let appName = "Milo"
    static let subtitle = "Your productivity buddy"

    /// Placeholder URLs: replace before App Store submission.
    static let termsURL = URL(string: "https://example.com/milo/terms")!
    static let privacyURL = URL(string: "https://example.com/milo/privacy")!
    static let supportURL = URL(string: "https://example.com/milo/support")!

    /// Deep-link scheme (registered in project.yml → CFBundleURLTypes).
    static let urlScheme = "milo"

    enum ProductID {
        static let annual = "milo.pro.annual"
        static let monthly = "milo.pro.monthly"
        static let annualOffer = "milo.pro.annual.offer"
        static let all = [annual, monthly, annualOffer]
        static let subscriptionGroup = "Milo Pro"
    }
}

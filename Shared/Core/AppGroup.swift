import Foundation
import MiloCore

/// App Group plumbing shared by the app and every extension.
/// The identifier comes from Info.plist (`MiloAppGroup` = group.$(MILO_BUNDLE_PREFIX)), so it is set in one place.
nonisolated enum AppGroup {
    static let identifier: String = {
        if let id = Bundle.main.object(forInfoDictionaryKey: "MiloAppGroup") as? String, !id.isEmpty, !id.contains("$(") {
            return id
        }
        return "group.com.yourname.milo"
    }()

    static var defaults: UserDefaults { UserDefaults(suiteName: identifier) ?? .standard }

    static var store: SharedStore { SharedStore(defaults: defaults) }

    static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier)
    }
}

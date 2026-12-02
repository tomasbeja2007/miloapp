import SwiftUI
import DeviceActivity
import ManagedSettings

/// Summary passed from the report scene to the view.
struct ActivitySummary {
    struct App: Identifiable {
        let id: Int
        let name: String
        let token: ApplicationToken?
        let duration: TimeInterval
    }
    var total: TimeInterval
    var topApps: [App]
}

struct TotalActivityReport: DeviceActivityReportScene {
    let context: DeviceActivityReport.Context = .totalActivity
    let content: (ActivitySummary) -> TotalActivityView

    func makeConfiguration(representing data: DeviceActivityResults<DeviceActivityData>) async -> ActivitySummary {
        var total: TimeInterval = 0
        var perApp: [String: (ApplicationToken?, TimeInterval)] = [:]
        for await deviceData in data {
            for await segment in deviceData.activitySegments {
                total += segment.totalActivityDuration
                for await category in segment.categories {
                    for await app in category.applications {
                        let name = app.application.localizedDisplayName ?? String(localized: "App")
                        let existing = perApp[name]?.1 ?? 0
                        perApp[name] = (app.application.token, existing + app.totalActivityDuration)
                    }
                }
            }
        }
        let top = perApp.sorted { $0.value.1 > $1.value.1 }.prefix(4).enumerated().map { index, item in
            ActivitySummary.App(id: index, name: item.key, token: item.value.0, duration: item.value.1)
        }
        return ActivitySummary(total: total, topApps: Array(top))
    }
}

import ExtensionKit
import SwiftUI
import DeviceActivity

/// DeviceActivityReport extension: renders "screen time today" inside the Milo tab.
@main
struct MiloReport: DeviceActivityReportExtension {
    var body: some DeviceActivityReportScene {
        TotalActivityReport { report in
            TotalActivityView(report: report)
        }
    }
}

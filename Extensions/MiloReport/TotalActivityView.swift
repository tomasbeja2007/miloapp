import SwiftUI
import ManagedSettings
import FamilyControls
import MiloCore

/// Rendered inside the app's glass card (transparent background, Milo type).
struct TotalActivityView: View {
    let report: ActivitySummary

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: format(report.total))
                .font(MiloType.serif(40, relativeTo: .largeTitle))
                .foregroundStyle(Palette.ink)
            if report.topApps.isEmpty {
                Text("Nothing yet today. A calm start.")
                    .font(MiloType.caption)
                    .foregroundStyle(Palette.inkSecondary)
            }
            ForEach(report.topApps) { app in
                HStack(spacing: 10) {
                    if let token = app.token {
                        Label(token).labelStyle(.iconOnly).frame(width: 28, height: 28)
                    } else {
                        Circle().fill(Palette.hairline).frame(width: 28, height: 28)
                    }
                    Text(verbatim: app.name)
                        .font(MiloType.body)
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                    Spacer()
                    Text(verbatim: format(app.duration))
                        .font(MiloType.caption)
                        .foregroundStyle(Palette.inkSecondary)
                }
                GeometryReader { geo in
                    Capsule().fill(Palette.progress.opacity(0.8))
                        .frame(width: max(6, geo.size.width * CGFloat(app.duration / max(1, report.topApps.first?.duration ?? 1))), height: 5)
                }
                .frame(height: 5)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func format(_ seconds: TimeInterval) -> String {
        DurationText.short(minutes: Int(seconds / 60))
    }
}

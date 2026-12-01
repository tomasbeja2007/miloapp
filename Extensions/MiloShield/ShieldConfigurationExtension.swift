import Foundation
import UIKit
import ManagedSettings
import ManagedSettingsUI
import MiloCore

/// The block screen. ShieldConfiguration allows only: blur style, background colour, icon, title, subtitle,
/// and two button labels/colours. Dusk colours, Milo dozing, warm copy.
nonisolated final class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        makeConfiguration()
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        makeConfiguration()
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        makeConfiguration()
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        makeConfiguration()
    }

    private func makeConfiguration() -> ShieldConfiguration {
        let state = AppGroup.store.loadState()
        let now = Date()
        let hard = state.isHardModeActive(at: now, calendar: .current)
        let dusk = UIColor(red: 0x13 / 255, green: 0x20 / 255, blue: 0x1A / 255, alpha: 1)
        let accent = UIColor(red: 0xD3 / 255, green: 0xFF / 255, blue: 0x9C / 255, alpha: 1)
        let ink = UIColor(red: 0x1D / 255, green: 0x24 / 255, blue: 0x20 / 255, alpha: 1)
        return ShieldConfiguration(
            backgroundBlurStyle: .systemUltraThinMaterialDark,
            backgroundColor: dusk.withAlphaComponent(0.92),
            icon: UIImage(named: "ShieldMilo"),
            title: ShieldConfiguration.Label(text: String(localized: "Resting for now"), color: .white),
            subtitle: ShieldConfiguration.Label(text: subtitle(state: state, now: now), color: UIColor.white.withAlphaComponent(0.72)),
            primaryButtonLabel: ShieldConfiguration.Label(text: String(localized: "Back to focus"), color: ink),
            primaryButtonBackgroundColor: accent,
            secondaryButtonLabel: hard ? nil : ShieldConfiguration.Label(text: String(localized: "I need a minute"), color: UIColor.white.withAlphaComponent(0.75))
        )
    }

    private func time(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    /// What you should be doing instead, read from the App Group.
    private func subtitle(state: SharedState, now: Date) -> String {
        if let s = state.activeSession(at: now) {
            if let next = s.linkedTaskTitle ?? state.nextTaskTitle {
                return String(localized: "You're in \(s.modeName) until \(time(s.endsAt)) · Up next: \(next)")
            }
            return String(localized: "You're in \(s.modeName) until \(time(s.endsAt)).")
        }
        if let active = state.activeBlocks(at: now, calendar: .current).first {
            return String(localized: "\(active.0.name) block until \(time(active.1)).")
        }
        return String(localized: "This app is resting while you focus.")
    }
}

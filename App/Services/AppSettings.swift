import SwiftUI
import Observation
import MiloCore

/// User preferences + lightweight profile, persisted in UserDefaults.
/// (The profile lives here rather than in SwiftData so root gating can read it synchronously at launch.)
@Observable
final class AppSettings {
    static let shared = AppSettings()

    enum Keys {
        static let haptics = "milo.haptics"
        static let appearance = "milo.appearance"
        static let weekStart = "milo.weekStart"
        static let focusMinutes = "milo.focus.minutes"
        static let focusHardMode = "milo.focus.hardMode"
        static let focusSound = "milo.focus.sound"
        static let soundVolume = "milo.focus.volume"
        static let notifySessionEnd = "milo.notify.sessionEnd"
        static let notifyBlocks = "milo.notify.blocks"
        static let notifyMorning = "milo.notify.morning"
        static let morningMinutes = "milo.notify.morningMinutes"
        static let notifyWeekly = "milo.notify.weekly"
        static let onboardingComplete = "milo.onboarding.complete"
        static let userName = "milo.profile.name"
        static let goals = "milo.profile.goals"
        static let persona = "milo.profile.persona"
        static let phoneHours = "milo.profile.phoneHours"
        static let lastWeeklyReview = "milo.ritual.week"
        static let lastMonthlyReview = "milo.ritual.month"
        static let lastCarryOverPrompt = "milo.carryOver.lastPrompt"
        static let downsellShown = "milo.paywall.downsellShown"
        static let dismissedNudges = "milo.today.dismissedNudges"
        static let debugBypassPaywall = "milo.debug.bypassPaywall"
        static let lastSeenMilestoneCheck = "milo.milestones.lastCheck"
        static let streakHolds = "milo.streak.holds"
        static let rescuedADay = "milo.streak.rescuedADay"
    }

    enum Appearance: String, CaseIterable, Identifiable {
        case system, light, dark
        var id: String { rawValue }
        var colorScheme: ColorScheme? {
            switch self {
            case .system: return nil
            case .light: return .light
            case .dark: return .dark
            }
        }
        var title: LocalizedStringKey {
            switch self {
            case .system: return "System"
            case .light: return "Light"
            case .dark: return "Dark"
            }
        }
    }

    @ObservationIgnored private let defaults: UserDefaults

    var hapticsEnabled: Bool { didSet { defaults.set(hapticsEnabled, forKey: Keys.haptics) } }
    var appearance: Appearance { didSet { defaults.set(appearance.rawValue, forKey: Keys.appearance) } }
    var weekStart: WeekStart { didSet { defaults.set(weekStart.rawValue, forKey: Keys.weekStart) } }
    var focusMinutes: Int { didSet { defaults.set(focusMinutes, forKey: Keys.focusMinutes) } }
    var focusHardMode: Bool { didSet { defaults.set(focusHardMode, forKey: Keys.focusHardMode) } }
    var focusSound: FocusSound { didSet { defaults.set(focusSound.rawValue, forKey: Keys.focusSound) } }
    var soundVolume: Double { didSet { defaults.set(soundVolume, forKey: Keys.soundVolume) } }
    var notifySessionEnd: Bool { didSet { defaults.set(notifySessionEnd, forKey: Keys.notifySessionEnd) } }
    var notifyBlocks: Bool { didSet { defaults.set(notifyBlocks, forKey: Keys.notifyBlocks) } }
    var notifyMorning: Bool { didSet { defaults.set(notifyMorning, forKey: Keys.notifyMorning) } }
    var morningMinutes: Int { didSet { defaults.set(morningMinutes, forKey: Keys.morningMinutes) } }
    var notifyWeekly: Bool { didSet { defaults.set(notifyWeekly, forKey: Keys.notifyWeekly) } }
    var onboardingComplete: Bool { didSet { defaults.set(onboardingComplete, forKey: Keys.onboardingComplete) } }
    var userName: String { didSet { defaults.set(userName, forKey: Keys.userName) } }
    var goals: [String] { didSet { defaults.set(goals, forKey: Keys.goals) } }
    var persona: String { didSet { defaults.set(persona, forKey: Keys.persona) } }
    var phoneHours: Double { didSet { defaults.set(phoneHours, forKey: Keys.phoneHours) } }
    var lastWeeklyReview: String { didSet { defaults.set(lastWeeklyReview, forKey: Keys.lastWeeklyReview) } }
    var lastMonthlyReview: String { didSet { defaults.set(lastMonthlyReview, forKey: Keys.lastMonthlyReview) } }
    var lastCarryOverPrompt: String { didSet { defaults.set(lastCarryOverPrompt, forKey: Keys.lastCarryOverPrompt) } }
    var downsellShown: Bool { didSet { defaults.set(downsellShown, forKey: Keys.downsellShown) } }
    var dismissedNudges: [String] { didSet { defaults.set(dismissedNudges, forKey: Keys.dismissedNudges) } }
    var debugBypassPaywall: Bool { didSet { defaults.set(debugBypassPaywall, forKey: Keys.debugBypassPaywall) } }
    /// Missed-day rescues: yesterday's day key ("yyyy-MM-dd") → the task (UUID string) moved or shrunk to save it.
    /// The day counts for the streak while it's being rescued, and for good once that task is done.
    var streakHolds: [String: String] { didSet { defaults.set(streakHolds, forKey: Keys.streakHolds) } }
    /// Set the first time the user rescues a slipped day (unlocks Comeback).
    var rescuedADay: Bool { didSet { defaults.set(rescuedADay, forKey: Keys.rescuedADay) } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        hapticsEnabled = defaults.object(forKey: Keys.haptics) as? Bool ?? true
        appearance = Appearance(rawValue: defaults.string(forKey: Keys.appearance) ?? "") ?? .system
        weekStart = WeekStart(rawValue: defaults.string(forKey: Keys.weekStart) ?? "") ?? .system
        focusMinutes = defaults.object(forKey: Keys.focusMinutes) as? Int ?? 50
        focusHardMode = defaults.bool(forKey: Keys.focusHardMode)
        focusSound = FocusSound(rawValue: defaults.string(forKey: Keys.focusSound) ?? "") ?? .rain
        soundVolume = defaults.object(forKey: Keys.soundVolume) as? Double ?? 0.6
        notifySessionEnd = defaults.object(forKey: Keys.notifySessionEnd) as? Bool ?? true
        notifyBlocks = defaults.object(forKey: Keys.notifyBlocks) as? Bool ?? true
        notifyMorning = defaults.bool(forKey: Keys.notifyMorning)
        morningMinutes = defaults.object(forKey: Keys.morningMinutes) as? Int ?? 8 * 60 + 30
        notifyWeekly = defaults.object(forKey: Keys.notifyWeekly) as? Bool ?? true
        onboardingComplete = defaults.bool(forKey: Keys.onboardingComplete)
        userName = defaults.string(forKey: Keys.userName) ?? ""
        goals = defaults.stringArray(forKey: Keys.goals) ?? []
        persona = defaults.string(forKey: Keys.persona) ?? ""
        phoneHours = defaults.object(forKey: Keys.phoneHours) as? Double ?? 4
        lastWeeklyReview = defaults.string(forKey: Keys.lastWeeklyReview) ?? ""
        lastMonthlyReview = defaults.string(forKey: Keys.lastMonthlyReview) ?? ""
        lastCarryOverPrompt = defaults.string(forKey: Keys.lastCarryOverPrompt) ?? ""
        downsellShown = defaults.bool(forKey: Keys.downsellShown)
        dismissedNudges = defaults.stringArray(forKey: Keys.dismissedNudges) ?? []
        debugBypassPaywall = defaults.bool(forKey: Keys.debugBypassPaywall)
        streakHolds = defaults.dictionary(forKey: Keys.streakHolds) as? [String: String] ?? [:]
        rescuedADay = defaults.bool(forKey: Keys.rescuedADay)
    }

    /// Calendar honouring the "Week starts on" preference.
    var calendar: MiloCalendar { MiloCalendar(calendar: .autoupdatingCurrent, weekStart: weekStart) }

    var displayName: String {
        let trimmed = userName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? String(localized: "friend") : trimmed
    }

    var morningTime: ClockTime { ClockTime(minutesSinceMidnight: morningMinutes) }
}

/// Focus sounds. Birds and Lo-fi need bundled files (Sounds/birds.m4a, Sounds/lofi.m4a); hidden when missing.
enum FocusSound: String, CaseIterable, Identifiable {
    case off, rain, brown, pink, forest, lofi

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .off: return "Off"
        case .rain: return "Rain"
        case .brown: return "Brown noise"
        case .pink: return "Pink noise"
        case .forest: return "Forest"
        case .lofi: return "Lo-fi"
        }
    }

    var systemImage: String {
        switch self {
        case .off: return "speaker.slash"
        case .rain: return "cloud.rain"
        case .brown: return "water.waves"
        case .pink: return "wind"
        case .forest: return "bird"
        case .lofi: return "music.note"
        }
    }

    /// Orb colours for the sound picker (desaturated per the design critique).
    var orb: [Color] {
        switch self {
        case .off: return [.clear, .clear]
        case .rain: return [Color(hex: 0xA3BBC9), Color(hex: 0x4F6577)]
        case .brown: return [Color(hex: 0xB9A08A), Color(hex: 0x5F5045)]
        case .pink: return [Color(hex: 0xD7B5C1), Color(hex: 0x7E5C6C)]
        case .forest: return [Color(hex: 0xA9C4A1), Color(hex: 0x3C5641)]
        case .lofi: return [Color(hex: 0xB3A9D6), Color(hex: 0x4E4868)]
        }
    }

    /// Bundled file name for file-based sounds.
    var fileName: String? {
        switch self {
        case .forest: return "birds"
        case .lofi: return "lofi"
        default: return nil
        }
    }

    var isAvailable: Bool {
        guard let fileName else { return true }
        return Bundle.main.url(forResource: fileName, withExtension: "m4a") != nil
    }

    static var available: [FocusSound] { allCases.filter(\.isAvailable) }
}

import Foundation
import Observation
import SwiftData
import ActivityKit
import FamilyControls
import MiloCore

/// What a session is for: a task, a weekly priority or a monthly goal ("Focusing on").
enum FocusTarget: Hashable {
    case task(UUID)
    case priority(UUID)
    case goal(UUID)
}

/// What the user chose on the focus setup screen.
struct FocusConfig {
    var modeName: String
    var modeEmoji: String
    var minutes: Int
    var hardMode: Bool
    var blocksApps: Bool
    var blocksEverything: Bool = false
    var selection: FamilyActivitySelection?
    var linkedTaskID: UUID?
    var linkedTaskTitle: String?
    /// Goal-hours attribution (resolved from the target when the session starts).
    var priorityID: UUID? = nil
    var goalID: UUID? = nil
    var sound: FocusSound
}

/// Shown on the celebration screen.
struct SessionSummary: Identifiable {
    let id = UUID()
    var focusedMinutes: Int
    var streak: Int
    var newMilestones: [MilestoneID]
    var modeName: String
    var blockedCount: Int
    var config: FocusConfig?
    /// "+25 min toward Finance": what the session was for and its running total.
    var towardTitle: String? = nil
    var towardTotalMinutes: Int? = nil
    /// Offered (never required) on the celebration screen: mark the linked task or priority done.
    var linkedTaskID: UUID? = nil
    var priorityID: UUID? = nil
}

/// Owns the running session. All timing is derived from stored Dates (SessionClock), never a ticking counter,
/// so it survives backgrounding, relaunches and app kills.
@Observable
final class FocusSessionEngine {
    static let shared = FocusSessionEngine()

    private(set) var session: SharedState.Session?
    /// Non-nil → the celebration screen is showing.
    var completion: SessionSummary?
    /// Set when the user ended early (Day returns with a gentle line).
    var endedEarlyMinutes: Int?
    private(set) var lastConfig: FocusConfig?

    var isActive: Bool { session != nil }

    private var activityID: String?

    // MARK: Lifecycle

    /// Restore after launch / foreground. A session that ended while we were away is completed now.
    func restore(now: Date = Date()) {
        let state = AppGroup.store.loadState()
        guard let saved = state.session else {
            session = nil
            return
        }
        if saved.clock.isFinished(at: now) {
            session = saved
            complete(at: saved.clock.plannedEnd)
        } else {
            session = saved
            // Only (re)start audio after a relaunch; restarting on every foreground would cut the loop.
            if !saved.clock.isPaused, SoundEngine.shared.current == .off {
                SoundEngine.shared.play(AppSettings.shared.focusSound, volume: AppSettings.shared.soundVolume)
            }
            reconnectLiveActivity()
        }
    }

    /// Intents (e.g. "+5 min" on the Live Activity) can launch the app in the background before `restore()` ran.
    /// Loads the running session from the App Group without touching audio.
    private func hydrateIfNeeded(now: Date = Date()) {
        guard session == nil, let saved = AppGroup.store.loadState().activeSession(at: now) else { return }
        session = saved
        if activityID == nil {
            activityID = Activity<FocusActivityAttributes>.activities.first { $0.attributes.sessionID == saved.id.uuidString }?.id
        }
    }

    /// Called by the active-session view every second.
    func tick(now: Date = Date()) {
        guard let s = session, s.clock.isFinished(at: now) else { return }
        complete(at: s.clock.plannedEnd)
    }

    // MARK: Actions

    func start(_ config: FocusConfig, now: Date = Date()) {
        guard session == nil else { return }
        let minutes = FocusRules.clampForBlocking(config.minutes, blocking: config.blocksApps)
        let clock = SessionClock(start: now, minutes: minutes)
        let new = SharedState.Session(modeName: config.modeName, modeEmoji: config.modeEmoji, linkedTaskTitle: config.linkedTaskTitle,
                                      clock: clock, hardMode: config.hardMode && config.blocksApps, blocksApps: config.blocksApps,
                                      blocksEverything: config.blocksApps && config.blocksEverything)
        session = new
        lastConfig = config
        endedEarlyMinutes = nil
        persist()

        let record = FocusSession(id: new.id, startedAt: now, plannedEnd: clock.plannedEnd, modeName: config.modeName,
                                  modeEmoji: config.modeEmoji, hardMode: new.hardMode)
        record.linkedTaskID = config.linkedTaskID
        record.linkedTaskTitle = config.linkedTaskTitle
        record.priorityID = config.priorityID
        record.goalID = config.goalID
        record.blockedCount = config.selection.map(SelectionVault.count) ?? 0
        MiloStore.context.insert(record)
        try? MiloStore.context.save()

        if config.blocksApps {
            ScreenTime.shared.service.startSession(selection: config.selection, blockEverything: new.blocksEverything,
                                                   end: clock.plannedEnd, hardMode: new.hardMode)
        }
        NotificationService.shared.scheduleSessionEnd(at: clock.plannedEnd, modeName: config.modeName, minutes: minutes)
        SoundEngine.shared.play(config.sound, volume: AppSettings.shared.soundVolume)
        startLiveActivity()
        TaskSync.refreshWidgets()
    }

    func pause(now: Date = Date()) {
        hydrateIfNeeded(now: now)
        guard var s = session, !s.hardMode else { return }
        s.clock.pause(at: now)
        session = s
        persist()
        NotificationService.shared.cancelSessionEnd()
        SoundEngine.shared.pause()
        updateLiveActivity()
    }

    func resume(now: Date = Date()) {
        hydrateIfNeeded(now: now)
        guard var s = session else { return }
        s.clock.resume(at: now)
        session = s
        persist()
        rescheduleEnd()
        if SoundEngine.shared.current == .off {
            SoundEngine.shared.play(AppSettings.shared.focusSound, volume: AppSettings.shared.soundVolume)
        } else {
            SoundEngine.shared.resume()
        }
        updateLiveActivity()
    }

    func extend(minutes: Int) {
        hydrateIfNeeded()
        guard var s = session else { return }
        s.clock.extend(minutes: minutes)
        session = s
        persist()
        rescheduleEnd()
        updateLiveActivity()
        Haptics.impact(0.6)
    }

    /// Ends before time (after "Hold to leave" or the emergency unlock).
    func endEarly(now: Date = Date()) {
        guard let s = session else { return }
        endedEarlyMinutes = max(1, Int((s.clock.remaining(at: now) / 60).rounded(.up)))
        finalize(completed: false, at: now)
    }

    func dismissCompletion() {
        completion = nil
    }

    // MARK: Internals

    private func complete(at end: Date) {
        guard let s = session else { return }
        finalize(completed: true, at: end)
        let cal = AppSettings.shared.calendar
        let new = MilestoneService.shared.evaluate(queueReveal: false)
        let streak = StatsService.quick(context: MiloStore.context, calendar: cal).streak
        let config = lastConfig
        // Read from the saved record so a session that ended while the app was closed still credits its goal.
        let toward = GoalHoursService.toward(sessionID: s.id, context: MiloStore.context, calendar: cal)
        completion = SessionSummary(focusedMinutes: max(1, Int((s.clock.elapsedFocus(at: end) / 60).rounded())),
                                    streak: streak, newMilestones: new, modeName: s.modeName,
                                    blockedCount: config?.selection.map(SelectionVault.count) ?? 0, config: config,
                                    towardTitle: toward?.title, towardTotalMinutes: toward?.minutes,
                                    linkedTaskID: config?.linkedTaskID ?? GoalHoursService.record(sessionID: s.id, context: MiloStore.context)?.linkedTaskID,
                                    priorityID: toward?.priorityID)
        Haptics.success()
    }

    private func finalize(completed: Bool, at now: Date) {
        guard let s = session else { return }
        let id = s.id
        let descriptor = FetchDescriptor<FocusSession>(predicate: #Predicate { $0.id == id })
        if let record = try? MiloStore.context.fetch(descriptor).first {
            record.actualEnd = completed ? s.clock.plannedEnd : now
            record.completed = completed
            record.focusedSeconds = s.clock.elapsedFocus(at: completed ? s.clock.plannedEnd : now)
            record.extendedMinutes = s.clock.extendedMinutes
            record.pauses = s.clock.pauseCount
            try? MiloStore.context.save()
        }
        session = nil
        AppGroup.store.updateState { $0.session = nil }
        ScreenTime.shared.service.endSession()
        NotificationService.shared.cancelSessionEnd()
        SoundEngine.shared.stop()
        endLiveActivity()
        TaskSync.refreshWidgets()
    }

    private func persist() {
        let s = session
        AppGroup.store.updateState { $0.session = s }
    }

    private func rescheduleEnd() {
        guard let s = session, !s.clock.isPaused else { return }
        NotificationService.shared.scheduleSessionEnd(at: s.clock.plannedEnd, modeName: s.modeName,
                                                      minutes: Int(s.clock.plannedFocusSeconds / 60))
        if s.blocksApps { ScreenTime.shared.service.updateSessionEnd(s.clock.plannedEnd) }
    }

    // MARK: Live Activity

    private func contentState() -> FocusActivityAttributes.ContentState? {
        guard let s = session else { return nil }
        let now = Date()
        return .init(endsAt: s.clock.plannedEnd,
                     pausedRemaining: s.clock.isPaused ? s.clock.remaining(at: now) : nil,
                     linkedTask: s.linkedTaskTitle,
                     progressStart: s.clock.startedAt.addingTimeInterval(s.clock.totalPausedSeconds))
    }

    private func startLiveActivity() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled, let s = session, let state = contentState() else { return }
        let attributes = FocusActivityAttributes(sessionID: s.id.uuidString, modeName: s.modeName, modeEmoji: s.modeEmoji)
        do {
            let activity = try Activity.request(attributes: attributes,
                                                content: ActivityContent(state: state, staleDate: s.clock.plannedEnd.addingTimeInterval(60)),
                                                pushType: nil)
            activityID = activity.id
        } catch {
            activityID = nil
        }
    }

    private func reconnectLiveActivity() {
        guard let s = session else { return }
        let match = Activity<FocusActivityAttributes>.activities.first { $0.attributes.sessionID == s.id.uuidString }
        if let match { activityID = match.id } else { startLiveActivity() }
    }

    private func updateLiveActivity() {
        guard let id = activityID, let state = contentState(), let s = session else { return }
        let content = ActivityContent(state: state, staleDate: s.clock.isPaused ? nil : s.clock.plannedEnd.addingTimeInterval(60))
        Task {
            for activity in Activity<FocusActivityAttributes>.activities where activity.id == id {
                await activity.update(content)
            }
        }
    }

    private func endLiveActivity() {
        let id = activityID
        activityID = nil
        Task {
            for activity in Activity<FocusActivityAttributes>.activities where id == nil || activity.id == id {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}

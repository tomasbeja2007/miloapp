import Foundation

/// The single source of truth for a focus session's timing. Everything is derived from `Date`s,
/// so the countdown survives backgrounding, relaunches and app kills. Never a ticking counter.
public struct SessionClock: Codable, Equatable, Sendable {
    public var startedAt: Date
    /// When the session will end if not paused (includes extensions and time paused so far).
    public var plannedEnd: Date
    public var pausedAt: Date?
    public var totalPausedSeconds: TimeInterval
    public var extendedMinutes: Int
    public var pauseCount: Int

    public init(start: Date, minutes: Int) {
        startedAt = start
        plannedEnd = start.addingTimeInterval(TimeInterval(max(1, minutes) * 60))
        pausedAt = nil
        totalPausedSeconds = 0
        extendedMinutes = 0
        pauseCount = 0
    }

    public var isPaused: Bool { pausedAt != nil }

    /// Seconds left. Frozen while paused.
    public func remaining(at now: Date) -> TimeInterval {
        let reference = pausedAt ?? now
        return max(0, plannedEnd.timeIntervalSince(reference))
    }

    /// Total planned focus length (original + extensions), excluding pauses.
    public var plannedFocusSeconds: TimeInterval {
        plannedEnd.timeIntervalSince(startedAt) - totalPausedSeconds
    }

    /// Focus time actually elapsed (excludes pauses).
    public func elapsedFocus(at now: Date) -> TimeInterval {
        let reference = min(pausedAt ?? now, plannedEnd)
        let currentPause = pausedAt.map { _ in 0 } ?? 0
        return max(0, reference.timeIntervalSince(startedAt) - totalPausedSeconds - Double(currentPause))
    }

    public func progress(at now: Date) -> Double {
        let total = plannedFocusSeconds
        guard total > 0 else { return 1 }
        return min(1, max(0, elapsedFocus(at: now) / total))
    }

    public func isFinished(at now: Date) -> Bool { !isPaused && now >= plannedEnd }

    public mutating func pause(at now: Date) {
        guard pausedAt == nil, now < plannedEnd else { return }
        pausedAt = now
        pauseCount += 1
    }

    public mutating func resume(at now: Date) {
        guard let p = pausedAt else { return }
        let paused = max(0, now.timeIntervalSince(p))
        totalPausedSeconds += paused
        plannedEnd = plannedEnd.addingTimeInterval(paused)
        pausedAt = nil
    }

    public mutating func extend(minutes: Int) {
        guard minutes > 0 else { return }
        plannedEnd = plannedEnd.addingTimeInterval(TimeInterval(minutes * 60))
        extendedMinutes += minutes
    }

    /// The end used for "you can't stop before" logic and for DeviceActivity safety nets.
    public func effectiveEnd(at now: Date) -> Date {
        guard let p = pausedAt else { return plannedEnd }
        return plannedEnd.addingTimeInterval(max(0, now.timeIntervalSince(p)))
    }
}

/// Focus-duration rules.
public enum FocusRules {
    public static let minimumBlockingMinutes = 15
    public static let presets = [25, 50, 90]
    public static let dialRange = 5...180
    public static let dialStep = 5

    /// Blocking sessions need ≥15 min because DeviceActivity can't schedule shorter intervals.
    public static func clampForBlocking(_ minutes: Int, blocking: Bool) -> Int {
        blocking ? max(minimumBlockingMinutes, minutes) : max(dialRange.lowerBound, minutes)
    }

    /// Snaps a raw dial value to the 5-minute grid inside the dial range.
    public static func snap(_ minutes: Double) -> Int {
        let snapped = Int((minutes / Double(dialStep)).rounded()) * dialStep
        return min(dialRange.upperBound, max(dialRange.lowerBound, snapped))
    }

    /// Converts a dial angle (0 = top, clockwise, radians in 0..<2π) to minutes, one revolution = 60 min,
    /// continuing past one turn based on `previous` (so dragging past 12 o'clock keeps counting).
    public static func minutes(forAngle angle: Double, previous: Int) -> Int {
        let twoPi = 2 * Double.pi
        let a = (angle.truncatingRemainder(dividingBy: twoPi) + twoPi).truncatingRemainder(dividingBy: twoPi)
        let withinTurn = a / twoPi * 60
        let turns = Double(previous / 60)
        var candidate = turns * 60 + withinTurn
        // Choose the closest wrap to the previous value.
        if candidate - Double(previous) > 30 { candidate -= 60 }
        if Double(previous) - candidate > 30 { candidate += 60 }
        return snap(candidate)
    }

    public static func angle(forMinutes minutes: Int) -> Double {
        Double(minutes % 60) / 60 * 2 * Double.pi
    }
}

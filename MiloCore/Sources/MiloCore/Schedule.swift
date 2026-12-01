import Foundation

/// A clock time (hour 0–23, minute 0–59).
public struct ClockTime: Hashable, Codable, Comparable, Sendable {
    public var hour: Int
    public var minute: Int

    public init(hour: Int, minute: Int) {
        self.hour = max(0, min(23, hour))
        self.minute = max(0, min(59, minute))
    }

    public var minutesSinceMidnight: Int { hour * 60 + minute }

    public init(minutesSinceMidnight m: Int) {
        let wrapped = ((m % 1440) + 1440) % 1440
        self.init(hour: wrapped / 60, minute: wrapped % 60)
    }

    public static func < (l: ClockTime, r: ClockTime) -> Bool { l.minutesSinceMidnight < r.minutesSinceMidnight }

    public var dateComponents: DateComponents { DateComponents(hour: hour, minute: minute) }
}

/// Status of a recurring block at a moment.
public enum BlockStatus: Equatable, Sendable {
    case active(until: Date)
    case upcoming(startsAt: Date)
    case off
}

/// A recurring blocking window, e.g. Mon–Fri 09:00–12:00. Windows may cross midnight (22:30–07:00):
/// the weekday set refers to the day the window *starts*.
public struct BlockWindow: Hashable, Codable, Sendable {
    public var weekdays: Set<Int>
    public var start: ClockTime
    public var end: ClockTime

    public init(weekdays: Set<Int>, start: ClockTime, end: ClockTime) {
        self.weekdays = weekdays
        self.start = start
        self.end = end
    }

    public static let minimumMinutes = 15

    public var crossesMidnight: Bool { end <= start }

    /// Window length in minutes (crossing midnight wraps; equal start/end = 24h).
    public var durationMinutes: Int {
        let d = end.minutesSinceMidnight - start.minutesSinceMidnight
        return d > 0 ? d : d + 1440
    }

    public var meetsMinimumDuration: Bool { durationMinutes >= Self.minimumMinutes }

    /// The concrete interval that starts on `day` (if the window runs that day).
    public func interval(startingOn day: DayKey, calendar: Calendar) -> DateInterval? {
        guard weekdays.contains(day.weekday(calendar: calendar)) else { return nil }
        guard let s = calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: start.hour, minute: start.minute)) else { return nil }
        let endDay = crossesMidnight ? day.adding(days: 1, calendar: calendar) : day
        guard let e = calendar.date(from: DateComponents(year: endDay.year, month: endDay.month, day: endDay.day, hour: end.hour, minute: end.minute)) else { return nil }
        return DateInterval(start: s, end: max(e, s))
    }

    /// Whether a shield should apply when DeviceActivity reports the daily interval starting at `date`.
    public func runs(onDayStartingAt date: Date, calendar: Calendar) -> Bool {
        weekdays.contains(calendar.component(.weekday, from: date))
    }

    public func status(at now: Date, calendar: Calendar) -> BlockStatus {
        guard !weekdays.isEmpty else { return .off }
        let today = DayKey(now, calendar: calendar)
        // An interval that started yesterday may still be running (crossing midnight).
        for offset in [-1, 0] {
            let day = today.adding(days: offset, calendar: calendar)
            if let i = interval(startingOn: day, calendar: calendar), i.start <= now, now < i.end {
                return .active(until: i.end)
            }
        }
        for offset in 0...7 {
            let day = today.adding(days: offset, calendar: calendar)
            if let i = interval(startingOn: day, calendar: calendar), i.start > now {
                return .upcoming(startsAt: i.start)
            }
        }
        return .off
    }
}

/// Compact relative time ("in 2h", "in 45m", "in 1d") as numbers; the app localizes the wording.
public struct RelativeSpan: Equatable, Sendable {
    public enum Unit: String, Sendable { case minutes, hours, days }
    public var value: Int
    public var unit: Unit

    public init(value: Int, unit: Unit) {
        self.value = value
        self.unit = unit
    }

    /// Rounds the way a person would say it: under an hour in minutes, under a day in hours, else days.
    public static func from(_ now: Date, to target: Date) -> RelativeSpan {
        let minutes = max(0, Int((target.timeIntervalSince(now) / 60).rounded(.up)))
        if minutes < 60 { return RelativeSpan(value: max(1, minutes), unit: .minutes) }
        let hours = Int((Double(minutes) / 60).rounded())
        if hours < 24 { return RelativeSpan(value: hours, unit: .hours) }
        return RelativeSpan(value: Int((Double(hours) / 24).rounded()), unit: .days)
    }
}

/// Formats minutes as "25m", "1h", "1h 30m" (unit letters are universal enough; the app may localize).
public enum DurationText {
    public static func short(minutes: Int) -> String {
        let m = max(0, minutes)
        if m < 60 { return "\(m)m" }
        let h = m / 60, r = m % 60
        return r == 0 ? "\(h)h" : "\(h)h \(r)m"
    }

    /// "42:18" or "1:02:05" from seconds.
    public static func clock(seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded(.up)))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%02d:%02d", m, sec)
    }
}

import Foundation

/// A calendar day independent of time zone and DST: (year, month, day).
public struct DayKey: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    public var year: Int
    public var month: Int
    public var day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(_ date: Date, calendar: Calendar) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year ?? 1970, month: c.month ?? 1, day: c.day ?? 1)
    }

    /// Start of this day in the given calendar.
    public func date(in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? Date(timeIntervalSince1970: 0)
    }

    /// Day arithmetic that is safe across DST (goes through noon).
    public func adding(days: Int, calendar: Calendar) -> DayKey {
        let noon = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date()
        let moved = calendar.date(byAdding: .day, value: days, to: noon) ?? noon
        return DayKey(moved, calendar: calendar)
    }

    /// Whole days from `self` to `other` (positive if other is later).
    public func days(to other: DayKey, calendar: Calendar) -> Int {
        let a = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date()
        let b = calendar.date(from: DateComponents(year: other.year, month: other.month, day: other.day, hour: 12)) ?? Date()
        return calendar.dateComponents([.day], from: a, to: b).day ?? 0
    }

    /// Calendar weekday of this day (1 = Sunday … 7 = Saturday).
    public func weekday(calendar: Calendar) -> Int {
        calendar.component(.weekday, from: date(in: calendar).addingTimeInterval(12 * 3600))
    }

    public static func < (lhs: DayKey, rhs: DayKey) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    public var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

    /// Stable string form, e.g. "2026-12-07".
    public var storageString: String { description }

    public init?(storageString: String) {
        let parts = storageString.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }
}

/// Which day the user's week starts on. `.system` follows the locale (Monday in Portugal, Sunday in the US).
public enum WeekStart: String, Codable, CaseIterable, Sendable {
    case system, sunday, monday, saturday

    public var firstWeekday: Int? {
        switch self {
        case .system: return nil
        case .sunday: return 1
        case .monday: return 2
        case .saturday: return 7
        }
    }
}

/// Calendar helpers used everywhere dates are grouped into days, weeks and months.
public struct MiloCalendar: Sendable {
    public var calendar: Calendar

    public init(calendar: Calendar = .autoupdatingCurrent, weekStart: WeekStart = .system) {
        var cal = calendar
        if let first = weekStart.firstWeekday { cal.firstWeekday = first }
        self.calendar = cal
    }

    /// Convenience for tests: a Gregorian calendar for a locale + zone.
    public static func gregorian(locale: String, timeZone: String, weekStart: WeekStart = .system) -> MiloCalendar {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: locale)
        cal.timeZone = TimeZone(identifier: timeZone) ?? .current
        // Linux Foundation may not derive firstWeekday from locale; mirror Apple's behaviour for common regions.
        if weekStart == .system, let region = Locale(identifier: locale).region?.identifier {
            let sundayFirst: Set<String> = ["US", "CA", "JP", "BR", "MX", "IL", "KR", "PH", "TW", "AU", "IN", "ZA", "HK", "SA"]
            cal.firstWeekday = sundayFirst.contains(region) ? 1 : 2
        }
        return MiloCalendar(calendar: cal, weekStart: weekStart)
    }

    public func day(_ date: Date) -> DayKey { DayKey(date, calendar: calendar) }
    public func startOfDay(_ date: Date) -> Date { calendar.startOfDay(for: date) }
    public func isSameDay(_ a: Date, _ b: Date) -> Bool { day(a) == day(b) }

    public func addingDays(_ n: Int, to date: Date) -> Date {
        calendar.date(byAdding: .day, value: n, to: date) ?? date
    }

    /// First day of the week containing `day`, honouring `firstWeekday`.
    public func weekStart(containing day: DayKey) -> DayKey {
        let weekday = day.weekday(calendar: calendar)
        let offset = (weekday - calendar.firstWeekday + 7) % 7
        return day.adding(days: -offset, calendar: calendar)
    }

    public func weekStart(containing date: Date) -> DayKey { weekStart(containing: day(date)) }

    /// The 7 days of the week containing `day`.
    public func weekDays(containing day: DayKey) -> [DayKey] {
        let start = weekStart(containing: day)
        return (0..<7).map { start.adding(days: $0, calendar: calendar) }
    }

    /// Weekday symbols ordered from the first weekday, as calendar weekday numbers (1…7).
    public var orderedWeekdays: [Int] {
        (0..<7).map { ((calendar.firstWeekday - 1 + $0) % 7) + 1 }
    }

    public func monthStart(containing day: DayKey) -> DayKey { DayKey(year: day.year, month: day.month, day: 1) }

    /// Number of days in the month containing `day`.
    public func daysInMonth(containing day: DayKey) -> Int {
        let date = monthStart(containing: day).date(in: calendar)
        return calendar.range(of: .day, in: .month, for: date)?.count ?? 30
    }

    /// Week starts that overlap the month containing `day` (4–6 entries).
    public func weekStarts(inMonthOf day: DayKey) -> [DayKey] {
        let first = monthStart(containing: day)
        let last = DayKey(year: day.year, month: day.month, day: daysInMonth(containing: day))
        var result: [DayKey] = []
        var cursor = weekStart(containing: first)
        while cursor <= last {
            result.append(cursor)
            cursor = cursor.adding(days: 7, calendar: calendar)
        }
        return result
    }

    /// The month a week "belongs" to: the month that contains the majority (Thursday rule) of its days.
    public func owningMonth(ofWeekStarting start: DayKey) -> DayKey {
        let mid = start.adding(days: 3, calendar: calendar)
        return monthStart(containing: mid)
    }

    public func date(_ day: DayKey, hour: Int, minute: Int) -> Date {
        calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: hour, minute: minute)) ?? day.date(in: calendar)
    }
}

/// Parts of a day used to group tasks.
public enum TimeOfDay: String, Codable, CaseIterable, Sendable, Identifiable {
    case anytime, morning, afternoon, evening

    public var id: String { rawValue }

    /// Sensible default bucket for a clock hour.
    public static func bucket(forHour hour: Int) -> TimeOfDay {
        switch hour {
        case 5..<12: return .morning
        case 12..<17: return .afternoon
        case 17..<24, 0..<5: return .evening
        default: return .anytime
        }
    }

    public var sortOrder: Int {
        switch self {
        case .anytime: return 0
        case .morning: return 1
        case .afternoon: return 2
        case .evening: return 3
        }
    }
}

/// Pastel task colours. Raw values are stable storage keys.
public enum ColorKey: String, Codable, CaseIterable, Sendable, Identifiable {
    case lavender, peach, lime, mint, sky, rose, butter, lilac
    public var id: String { rawValue }
}

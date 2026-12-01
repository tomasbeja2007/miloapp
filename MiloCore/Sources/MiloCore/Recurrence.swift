import Foundation

/// How a task repeats. Weekdays use Calendar numbering (1 = Sunday … 7 = Saturday).
public enum RecurrenceRule: Hashable, Codable, Sendable {
    case none
    case daily
    case weekdays
    case weekly(weekday: Int)
    case custom(weekdays: Set<Int>)

    public static let workweek: Set<Int> = [2, 3, 4, 5, 6]

    public var isRepeating: Bool { self != .none }

    /// The set of weekdays on which this rule fires (nil for `.none`).
    public var weekdaySet: Set<Int>? {
        switch self {
        case .none: return nil
        case .daily: return Set(1...7)
        case .weekdays: return Self.workweek
        case .weekly(let w): return [w]
        case .custom(let set): return set
        }
    }

    /// True if the rule produces an occurrence on `day`, given the series started on `anchor`.
    public func occurs(on day: DayKey, anchor: DayKey, calendar: Calendar) -> Bool {
        guard day >= anchor else { return false }
        switch self {
        case .none: return day == anchor
        default:
            guard let set = weekdaySet else { return false }
            return set.contains(day.weekday(calendar: calendar))
        }
    }

    /// All occurrence days in the closed range [from, through].
    public func occurrences(from: DayKey, through: DayKey, anchor: DayKey, calendar: Calendar) -> [DayKey] {
        guard from <= through else { return [] }
        var out: [DayKey] = []
        var cursor = from
        var guardCount = 0
        while cursor <= through, guardCount < 800 {
            if occurs(on: cursor, anchor: anchor, calendar: calendar) { out.append(cursor) }
            cursor = cursor.adding(days: 1, calendar: calendar)
            guardCount += 1
        }
        return out
    }

    /// Next occurrence on or after `day`.
    public func nextOccurrence(onOrAfter day: DayKey, anchor: DayKey, calendar: Calendar) -> DayKey? {
        let start = max(day, anchor)
        for i in 0..<8 {
            let candidate = start.adding(days: i, calendar: calendar)
            if occurs(on: candidate, anchor: anchor, calendar: calendar) { return candidate }
        }
        return nil
    }

    // MARK: Storage (SwiftData stores a plain string)

    public var storageString: String {
        switch self {
        case .none: return "none"
        case .daily: return "daily"
        case .weekdays: return "weekdays"
        case .weekly(let w): return "weekly:\(w)"
        case .custom(let set): return "custom:" + set.sorted().map(String.init).joined(separator: ",")
        }
    }

    public init(storageString: String) {
        let parts = storageString.split(separator: ":", maxSplits: 1).map(String.init)
        switch parts.first {
        case "daily": self = .daily
        case "weekdays": self = .weekdays
        case "weekly":
            if parts.count == 2, let w = Int(parts[1]), (1...7).contains(w) { self = .weekly(weekday: w) } else { self = .none }
        case "custom":
            let set = Set((parts.count == 2 ? parts[1] : "").split(separator: ",").compactMap { Int($0) }.filter { (1...7).contains($0) })
            self = set.isEmpty ? .none : (set.count == 7 ? .daily : (set == Self.workweek ? .weekdays : .custom(weekdays: set)))
        default: self = .none
        }
    }

    public enum Kind: String, CaseIterable, Sendable { case none, daily, weekdays, weekly, custom }

    public var kind: Kind {
        switch self {
        case .none: return .none
        case .daily: return .daily
        case .weekdays: return .weekdays
        case .weekly: return .weekly
        case .custom: return .custom
        }
    }
}

/// Decides which recurring-series instances must exist for a day.
public enum SeriesPlanner {
    public struct Series: Sendable, Hashable {
        public var id: UUID
        public var rule: RecurrenceRule
        public var anchor: DayKey
        public var endDay: DayKey?
        public var skippedDays: Set<DayKey>
        public init(id: UUID, rule: RecurrenceRule, anchor: DayKey, endDay: DayKey? = nil, skippedDays: Set<DayKey> = []) {
            self.id = id
            self.rule = rule
            self.anchor = anchor
            self.endDay = endDay
            self.skippedDays = skippedDays
        }
    }

    /// Series that need a new instance on `day` (they fire that day and have no instance yet).
    public static func seriesNeedingInstances(
        on day: DayKey,
        series: [Series],
        existingInstances: Set<SeriesDay>,
        calendar: Calendar
    ) -> [UUID] {
        series.compactMap { s in
            guard s.rule.isRepeating,
                  s.rule.occurs(on: day, anchor: s.anchor, calendar: calendar),
                  !s.skippedDays.contains(day),
                  s.endDay.map({ day <= $0 }) ?? true,
                  !existingInstances.contains(SeriesDay(seriesID: s.id, day: day)) else { return nil }
            return s.id
        }
    }

    public struct SeriesDay: Hashable, Sendable {
        public var seriesID: UUID
        public var day: DayKey
        public init(seriesID: UUID, day: DayKey) {
            self.seriesID = seriesID
            self.day = day
        }
    }
}

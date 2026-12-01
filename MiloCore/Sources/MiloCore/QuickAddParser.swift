import Foundation

/// What quick-add understood from a line of text.
public struct QuickAddResult: Equatable, Sendable {
    public enum DayChoice: Equatable, Sendable {
        case today
        case tomorrow
        case day(DayKey)
    }

    public var title: String
    public var day: DayChoice?
    public var timeOfDay: TimeOfDay?
    public var durationMinutes: Int?
    public var recurrence: RecurrenceRule?

    public init(title: String, day: DayChoice? = nil, timeOfDay: TimeOfDay? = nil, durationMinutes: Int? = nil, recurrence: RecurrenceRule? = nil) {
        self.title = title
        self.day = day
        self.timeOfDay = timeOfDay
        self.durationMinutes = durationMinutes
        self.recurrence = recurrence
    }

    public func resolvedDay(today: DayKey, calendar: Calendar) -> DayKey? {
        switch day {
        case .none: return nil
        case .today: return today
        case .tomorrow: return today.adding(days: 1, calendar: calendar)
        case .day(let d): return d
        }
    }
}

/// Light, forgiving natural-language parsing for "Just one thing…".
/// Understands: today, tomorrow/tmrw, tonight, this morning/afternoon/evening, mon…sun (next occurrence, today-inclusive),
/// 25m / 25 min / 1h / 1.5h / 1h30 / 1h 30m / 90min, every day / daily / weekdays / every <weekday> / every week.
public enum QuickAddParser {
    private static let weekdayNames: [String: Int] = [
        "sun": 1, "sunday": 1, "mon": 2, "monday": 2, "tue": 3, "tues": 3, "tuesday": 3,
        "wed": 4, "weds": 4, "wednesday": 4, "thu": 5, "thur": 5, "thurs": 5, "thursday": 5,
        "fri": 6, "friday": 6, "sat": 7, "saturday": 7,
    ]

    public static func parse(_ text: String, today: DayKey, calendar: Calendar) -> QuickAddResult {
        var words = text.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" }).map(String.init)
        var result = QuickAddResult(title: "")
        var consumed = Set<Int>()
        func lower(_ i: Int) -> String {
            words[i].lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ",.!?;"))
        }

        // Pass 1: recurrence ("every day", "every monday", "daily", "weekdays", "every weekday", "every week")
        var i = 0
        while i < words.count {
            let w = lower(i)
            if w == "daily" { result.recurrence = .daily; consumed.insert(i) }
            else if w == "weekdays" || w == "weekday" { result.recurrence = .weekdays; consumed.insert(i) }
            else if w == "every" || w == "each", i + 1 < words.count {
                let n = lower(i + 1)
                if n == "day" || n == "morning" || n == "evening" || n == "night" {
                    result.recurrence = .daily
                    if n == "morning" { result.timeOfDay = .morning }
                    if n == "evening" || n == "night" { result.timeOfDay = .evening }
                    consumed.formUnion([i, i + 1]); i += 1
                } else if n == "weekday" || n == "weekdays" {
                    result.recurrence = .weekdays; consumed.formUnion([i, i + 1]); i += 1
                } else if n == "week" {
                    result.recurrence = .weekly(weekday: today.weekday(calendar: calendar)); consumed.formUnion([i, i + 1]); i += 1
                } else if let wd = weekdayNames[n] {
                    // "every mon and wed" / "every mon, wed"
                    var set: Set<Int> = [wd]
                    consumed.formUnion([i, i + 1])
                    var j = i + 2
                    while j < words.count {
                        let t = lower(j)
                        if t == "and" || t == "&" { consumed.insert(j); j += 1; continue }
                        if let more = weekdayNames[t] { set.insert(more); consumed.insert(j); j += 1; continue }
                        break
                    }
                    result.recurrence = set.count == 1 ? .weekly(weekday: wd) : .custom(weekdays: set)
                    i = j - 1
                }
            }
            i += 1
        }

        // Pass 2: day + time of day + duration
        i = 0
        while i < words.count {
            if consumed.contains(i) { i += 1; continue }
            let w = lower(i)
            switch w {
            case "today": result.day = .today; consumed.insert(i)
            case "tomorrow", "tmrw", "tmr": result.day = .tomorrow; consumed.insert(i)
            case "tonight": result.day = .today; result.timeOfDay = .evening; consumed.insert(i)
            case "morning", "afternoon", "evening":
                result.timeOfDay = TimeOfDay(rawValue: w)
                consumed.insert(i)
                if i > 0, !consumed.contains(i - 1), ["this", "in", "the"].contains(lower(i - 1)) { consumed.insert(i - 1) }
            case "anytime": result.timeOfDay = .anytime; consumed.insert(i)
            default:
                if let wd = weekdayNames[w], result.recurrence == nil || !consumed.contains(i) {
                    let todayW = today.weekday(calendar: calendar)
                    let delta = (wd - todayW + 7) % 7
                    result.day = delta == 0 ? .today : (delta == 1 ? .tomorrow : .day(today.adding(days: delta, calendar: calendar)))
                    consumed.insert(i)
                    if i > 0, !consumed.contains(i - 1), ["on", "next", "this"].contains(lower(i - 1)) { consumed.insert(i - 1) }
                } else if let (minutes, span) = duration(at: i, words: words.map { $0.lowercased() }) {
                    result.durationMinutes = minutes
                    for k in i..<(i + span) { consumed.insert(k) }
                    if i > 0, !consumed.contains(i - 1), lower(i - 1) == "for" { consumed.insert(i - 1) }
                    i += span - 1
                }
            }
            i += 1
        }

        words = words.enumerated().filter { !consumed.contains($0.offset) }.map(\.element)
        // Trim dangling connectors at the end ("call mum on" -> "call mum")
        while let last = words.last, ["on", "at", "for", "in", "by", "this", "next", "every"].contains(last.lowercased()) { words.removeLast() }
        result.title = words.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        return result
    }

    /// Parses a duration starting at `index`. Returns minutes and how many words were used.
    static func duration(at index: Int, words: [String]) -> (Int, Int)? {
        let w = words[index].trimmingCharacters(in: CharacterSet(charactersIn: ",.!?;"))
        // Single-token forms: 25m, 25min, 25mins, 1h, 1.5h, 1h30, 1h30m, 2hrs
        if let m = singleToken(w) {
            // "1h 30m"
            if index + 1 < words.count, w.hasSuffix("h") || w.hasSuffix("hr") || w.hasSuffix("hrs"),
               let extra = minutesOnly(words[index + 1].trimmingCharacters(in: CharacterSet(charactersIn: ",.!?;"))) {
                return (m + extra, 2)
            }
            return (m, 1)
        }
        // Two-token forms: "25 min", "2 hours", "1.5 h"
        if let n = Double(w.replacingOccurrences(of: ",", with: ".")), index + 1 < words.count {
            let unit = words[index + 1].trimmingCharacters(in: CharacterSet(charactersIn: ",.!?;"))
            if ["m", "min", "mins", "minute", "minutes"].contains(unit) { return valid(Int(n.rounded())).map { ($0, 2) } }
            if ["h", "hr", "hrs", "hour", "hours"].contains(unit) { return valid(Int((n * 60).rounded())).map { ($0, 2) } }
        }
        return nil
    }

    private static func valid(_ m: Int) -> Int? { (1...24 * 60).contains(m) ? m : nil }

    private static func minutesOnly(_ s: String) -> Int? {
        for suffix in ["minutes", "minute", "mins", "min", "m"] where s.hasSuffix(suffix) {
            if let n = Int(s.dropLast(suffix.count)) { return valid(n) }
        }
        return nil
    }

    private static func singleToken(_ s: String) -> Int? {
        if let m = minutesOnly(s) { return m }
        // 1h30, 1h30m
        if let hIdx = s.firstIndex(of: "h") {
            let hPart = String(s[..<hIdx]).replacingOccurrences(of: ",", with: ".")
            var rest = String(s[s.index(after: hIdx)...])
            for suffix in ["ours", "our", "rs", "r"] where rest.hasPrefix(suffix) { rest.removeFirst(suffix.count) }
            guard let h = Double(hPart) else { return nil }
            if rest.isEmpty { return valid(Int((h * 60).rounded())) }
            if rest.hasSuffix("m") { rest.removeLast() }
            if let extra = Int(rest) { return valid(Int((h * 60).rounded()) + extra) }
        }
        return nil
    }
}

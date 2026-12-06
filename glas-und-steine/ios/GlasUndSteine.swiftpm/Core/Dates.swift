import Foundation

/// Kalender-Helfer (Wochen beginnen am Montag).
public enum Week {
    public static func calendar(_ base: Calendar = .current) -> Calendar {
        var cal = base
        cal.firstWeekday = 2
        cal.minimumDaysInFirstWeek = 4 // ISO 8601
        return cal
    }

    public static func interval(containing date: Date, calendar base: Calendar = .current) -> DateInterval {
        let cal = calendar(base)
        return cal.dateInterval(of: .weekOfYear, for: date)!
    }

    public static func interval(offset: Int, from date: Date = Date(), calendar base: Calendar = .current) -> DateInterval {
        let cal = calendar(base)
        let shifted = cal.date(byAdding: .weekOfYear, value: offset, to: date)!
        return interval(containing: shifted, calendar: cal)
    }

    public static func number(of date: Date, calendar base: Calendar = .current) -> Int {
        calendar(base).component(.weekOfYear, from: date)
    }
}

/// Umwandlung zwischen `Date` und dem Fälligkeits-Format "YYYY-MM-DD".
public enum DayString {
    public static func string(from date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        func pad(_ n: Int, _ width: Int) -> String {
            let s = String(n)
            return String(repeating: "0", count: max(0, width - s.count)) + s
        }
        return "\(pad(c.year!, 4))-\(pad(c.month!, 2))-\(pad(c.day!, 2))"
    }

    public static func date(from string: String, calendar: Calendar = .current) -> Date? {
        let parts = string.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}

/// Nächste volle Stunde – Vorschlag für neue Termine.
public func nextFullHour(after date: Date = Date(), calendar: Calendar = .current) -> Date {
    let start = calendar.dateInterval(of: .hour, for: date)!.start
    return calendar.date(byAdding: .hour, value: 1, to: start)!
}

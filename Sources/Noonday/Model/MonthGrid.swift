import Foundation

/// Calendar arithmetic for the grid. Always six weeks, so the popover never changes height between months.
enum MonthGrid {
    static func monthStart(_ date: Date, _ calendar: Calendar) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
    }

    static func days(of month: Date, _ calendar: Calendar) -> [Date] {
        let first = monthStart(month, calendar)
        let lead = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        return (0..<42).compactMap { calendar.date(byAdding: .day, value: $0 - lead, to: first).map(calendar.startOfDay) }      // midnight can be missing when clocks change
    }

    /// ISO week number of a row, taken from its Thursday, which is right for any first weekday.
    static func isoWeek(ofRow row: ArraySlice<Date>, _ calendar: Calendar) -> Int {
        var iso = Calendar(identifier: .iso8601)
        iso.timeZone = calendar.timeZone
        let thursday = row.first { calendar.component(.weekday, from: $0) == 5 } ?? row.first ?? .now
        return iso.component(.weekOfYear, from: thursday)
    }

    static func weekdaySymbols(_ calendar: Calendar) -> [String] {
        let s = calendar.shortStandaloneWeekdaySymbols
        let two = s.map { String($0.prefix(2)) }
        // In Hebrew every day starts with the same two letters.
        let names = Set(two).count == 7 ? two : calendar.veryShortStandaloneWeekdaySymbols
        return (0..<7).map { names[($0 + calendar.firstWeekday - 1) % 7] }
    }
}

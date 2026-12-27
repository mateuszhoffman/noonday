import Foundation

struct QuickAddDraft: Equatable, Sendable {
    var title: String
    var start: Date
    var end: Date
    var isAllDay: Bool
    var isReminder: Bool
    var location: String?
    var repeats: Repeat?
}

/// "every monday", "every 2 weeks". The weekday, or the day of the month, is that of the first event.
struct Repeat: Equatable, Sendable {
    enum Unit: String, Sendable { case day, weekday, week, month, year }
    var unit: Unit
    var interval = 1
    var label: String { interval == 1 ? "every \(unit.rawValue)" : "every \(interval) \(unit.rawValue)s" }
}

/// Reads "Coffee with Alex tomorrow 10am for 45m @ Cafe". Pure, so every phrase it accepts is in a test.
struct QuickAddParser {
    var calendar: Calendar
    var now: Date
    /// The day selected in the grid, used when the text names none.
    var defaultDay: Date
    var monthFirst = false

    private static let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
    private static let monthPattern = "(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)"
    private static let weekdays = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]
    /// "sun" and "sat" are also words, so on their own they count only at the end or before a time.
    private static let weekdayPattern: String = {
        let short = { (s: String) in #"(?:(?<=\s(?:on|this|next|very|ther) )\#(s)|\#(s)(?=\s+$|\s+(?:\d|at\s|@|from\s|noon|morning|afternoon|evening|night)))"# }
        return "(mon(?:day)?|tue(?:s|sday)?|wed(?:nesday)?|thu(?:r|rs|rsday)?|fri(?:day)?|saturday|\(short("sat"))|sunday|\(short("sun")))"
    }()
    private static let dayPart = "(?: (morning|afternoon|evening|night))?"

    func parse(_ input: String) -> QuickAddDraft? {
        var s = " " + input.trimmingCharacters(in: .whitespacesAndNewlines) + " "
        let today = calendar.startOfDay(for: now)
        var day: Date?
        var minutes: Int?          // start, minutes after midnight
        var endMinutes: Int?
        var duration: Int?
        var exact: Date?
        var part = ""              // "evening" in "tomorrow evening at 8"
        var durationText = ""
        var repeats: Repeat?
        func exists(_ d: String, _ m: Int?, _ y: String) -> Bool { date(day: Int(d), month: m, year: Int(y), today) != nil }

        let isReminder = take(#"^\s*(?:remind me to|remind me|reminder:?|to-?do:?)\s"#, &s) != nil

        // How long
        if let g = take(#"\sfor (\d{1,3})\s*h(?:ours?|rs?)?\s*(\d{1,3})\s*m(?:in(?:ute)?s?)?(?=\s)"#, &s) {
            duration = (Int(g[1]) ?? 0) * 60 + (Int(g[2]) ?? 0)
            durationText = g[0]
        } else if let g = take(#"\sfor (\d{1,4}(?:[.,]\d{1,2})?|an?|half an)\s*(m|mins?|minutes?|h|hrs?|hours?)(?=\s)"#, &s) {
            let n = number(g[1])
            duration = Int(g[2].hasPrefix("h") ? n * 60 : n)
            durationText = g[0]
        }

        // How often. "every monday" leaves the weekday for the next step.
        if let g = take(#"\severy (?:(other|\d{1,2}) )?(day|weekday|week|month|year)s?(?=\s)"#, &s, if: { $0[1] != "0" }) {
            repeats = Repeat(unit: Repeat.Unit(rawValue: g[2]) ?? .week, interval: g[1] == "other" ? 2 : Int(g[1]) ?? 1)
        } else if let g = take(#"\severy (other )?(?="# + Self.weekdayPattern + #"\s)"#, &s) {
            repeats = Repeat(unit: .week, interval: g[1].isEmpty ? 1 : 2)
        }

        // Which day
        if let g = take(#"\sin (\d{1,4}|an?|half an) (minutes?|mins?|hours?|hrs?|days?|weeks?|months?)(?=\s)"#, &s) {
            let n = number(g[1])
            switch g[2].prefix(2) {
            case "mi": exact = now.addingTimeInterval(n * 60)
            case "ho", "hr": exact = now.addingTimeInterval(n * 3600)
            case "da": day = calendar.date(byAdding: .day, value: Int(n), to: today)
            case "we": day = calendar.date(byAdding: .day, value: Int(n) * 7, to: today)
            default: day = calendar.date(byAdding: .month, value: Int(n), to: today)
            }
        } else if take(#"\sday after tomorrow(?=\s)"#, &s) != nil {
            day = calendar.date(byAdding: .day, value: 2, to: today)
        } else if let g = take(#"\s(today|tonight|tomorrow|tmrw|tmr)"# + Self.dayPart + #"(?=\s)"#, &s) {
            day = g[1].hasPrefix("tod") || g[1] == "tonight" ? today : calendar.date(byAdding: .day, value: 1, to: today)
            part = g[1] == "tonight" ? "tonight" : g[2]
            minutes = partOfDay(part)
        } else if let g = take(#"\s(?:on )?(\d{4})-(\d{1,2})-(\d{1,2})(?=\s)"#, &s, if: { exists($0[3], Int($0[2]), $0[1]) }) {
            day = date(day: Int(g[3]), month: Int(g[2]), year: Int(g[1]), today)
        } else if let g = take(#"\s(?:on )?(\d{1,2})(?:st|nd|rd|th)? (?:of )?"# + Self.monthPattern + #"(?:,? (\d{4}))?(?=\s)"#, &s, if: { exists($0[1], month($0[2]), $0[3]) }) {
            day = date(day: Int(g[1]), month: month(g[2]), year: Int(g[3]), today)
        } else if let g = take(#"\s(?:on )?"# + Self.monthPattern + #" (\d{1,2})(?:st|nd|rd|th)?(?:,? (\d{4}))?(?=\s)"#, &s, if: { exists($0[2], month($0[1]), $0[3]) }) {
            day = date(day: Int(g[2]), month: month(g[1]), year: Int(g[3]), today)
        } else if let g = take(#"\s(?:on )?(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?(?=\s)"#, &s, if: { exists($0[monthFirst ? 2 : 1], Int($0[monthFirst ? 1 : 2]), $0[3]) }) {
            day = date(day: Int(g[monthFirst ? 2 : 1]), month: Int(g[monthFirst ? 1 : 2]), year: Int(g[3]), today)
        } else if let g = take(#"\s(?:on )?(\d{1,2})\.(\d{1,2})\.(\d{4})?(?=\s)"#, &s, if: { exists($0[1], Int($0[2]), $0[3]) }) {
            day = date(day: Int(g[1]), month: Int(g[2]), year: Int(g[3]), today)
        } else if let g = take(#"\s(?:on |this )?(next )?"# + Self.weekdayPattern + Self.dayPart + #"(?=\s)"#, &s) {
            let target = (Self.weekdays.firstIndex(of: String(g[2].prefix(3))) ?? 0) + 1
            var ahead = (target - calendar.component(.weekday, from: today) + 7) % 7
            if ahead == 0 { ahead = 7 }
            // "next Friday" means the Friday of next week, not the one three days away.
            if !g[1].isEmpty, let d = calendar.date(byAdding: .day, value: ahead, to: today),
               calendar.isDate(d, equalTo: today, toGranularity: .weekOfYear) { ahead += 7 }
            day = calendar.date(byAdding: .day, value: ahead, to: today)
            part = g[3]
            minutes = partOfDay(part)
        }

        // What time. A range needs a colon, am/pm or "from", so "2-3 people" stays in the title.
        let range = #"\s(from |at )?(\d{1,2})(?::(\d{2}))?\s*(am|pm)?\s*(?:-|–|to|until|till)\s*(\d{1,2})(?::(\d{2}))?\s*(am|pm)?(?=\s)"#
        if let g = take(range, &s, if: { (!$0[1].isEmpty || !$0[3].isEmpty || !$0[4].isEmpty || !$0[6].isEmpty || !$0[7].isEmpty) && clock($0[2], $0[3], $0[4]) != nil && clock($0[5], $0[6], $0[7]) != nil }) {
            endMinutes = clock(g[5], g[6], g[7])
            let start = clock(g[2], g[3], g[4].isEmpty ? g[7] : g[4]) ?? 0
            // "at 3-4" is an afternoon, like "at 3".
            let bare = g[3].isEmpty && g[4].isEmpty && g[6].isEmpty && g[7].isEmpty
            minutes = g[4].isEmpty && g[7].isEmpty ? inPart(start, part, bare: bare) : start
            // "11-1pm" starts at 11 in the morning.
            if let end = endMinutes, g[4].isEmpty, g[7] == "pm", start >= end { minutes = clock(g[2], g[3], "am") }
            if let end = endMinutes, let m = minutes, end <= m, g[7].isEmpty, end + 720 > m, end < 720 { endMinutes = end + 720 }
        } else if let g = take(#"\s(?:at |@ ?)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)(?=[\s,])"#, &s, if: { clock($0[1], $0[2], $0[3]) != nil }) {
            minutes = clock(g[1], g[2], g[3])
        } else if let g = take(#"\s(?:at |@ ?)?(\d{1,2}):(\d{2})(?=[\s,])"#, &s, if: { clock($0[1], $0[2], "") != nil }) {
            minutes = clock(g[1], g[2], "").map { inPart($0, part, bare: false) }
        } else if let g = take(#"\s(?:at (\d{1,2})(?=[\s,])|@ ?(\d{1,2})(?=\s*$))"#, &s, if: { clock($0[1] + $0[2], "", "") != nil }) {
            // "@ 12 Main Street" is a place, so after @ a bare number must come last.
            minutes = clock(g[1] + g[2], "", "").map { inPart($0, part, bare: true) }
        } else if let g = take(#"\s(?:at )?(noon|midnight)(?=[\s,])"#, &s) {
            minutes = g[1] == "noon" ? 720 : 0
        }

        let location = take(#"\s@ ?(\S.*?)\s*$"#, &s)?[1]
        if minutes == nil, exact == nil { s += durationText + " " }      // no start time, so nothing to measure from: keep the words
        let title = s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"[\s,;-]+$|\s(?:on|at|from)\s*$"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return nil }

        var start: Date, isAllDay = false
        if let exact {
            start = Date(timeIntervalSinceReferenceDate: (exact.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
        } else if let minutes {
            start = at(minutes, on: day ?? defaultDay)
            // "tonight at 1" is after midnight.
            if ["tonight", "night"].contains(part), minutes < 300, let next = calendar.date(byAdding: .day, value: 1, to: start) { start = next }
            // A bare time that already passed today means tomorrow.
            if day == nil, calendar.isDate(defaultDay, inSameDayAs: now), start < now,
               let next = calendar.date(byAdding: .day, value: 1, to: defaultDay) { start = at(minutes, on: next) }
        } else {
            start = day ?? defaultDay
            isAllDay = true
        }
        if repeats?.unit == .weekday {
            while calendar.isDateInWeekend(start), let next = calendar.date(byAdding: .day, value: 1, to: start) { start = next }
        }
        var end = start.addingTimeInterval(Double(duration ?? 60) * 60)
        if let endMinutes, minutes != nil {
            end = at(endMinutes, on: start)
            if end <= start { end = calendar.date(byAdding: .day, value: 1, to: end) ?? end }
        }
        if isAllDay { end = start }
        return QuickAddDraft(title: title, start: start, end: end, isAllDay: isAllDay, isReminder: isReminder, location: location, repeats: repeats)
    }

    // MARK: Pieces

    /// Removes the first match that passes the check and returns its groups, lowercased where they are keywords.
    private func take(_ pattern: String, _ s: inout String, if ok: ([String]) -> Bool = { _ in true }) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return nil }
        for m in regex.matches(in: s, range: NSRange(s.startIndex..., in: s)) {
            let isLocation = pattern.contains(#"(\S.*?)"#)
            let groups = (0..<m.numberOfRanges).map { i in
                Range(m.range(at: i), in: s).map { isLocation ? String(s[$0]) : s[$0].lowercased() } ?? ""
            }
            guard ok(groups), let r = Range(m.range, in: s) else { continue }
            s.replaceSubrange(r, with: " ")
            return groups
        }
        return nil
    }

    private func number(_ s: String) -> Double {
        s == "half an" ? 0.5 : s.hasPrefix("a") ? 1 : Double(s.replacingOccurrences(of: ",", with: ".")) ?? 1
    }
    private func month(_ s: String) -> Int { (Self.months.firstIndex(of: String(s.prefix(3))) ?? 0) + 1 }
    private func partOfDay(_ s: String) -> Int? { ["morning": 540, "afternoon": 840, "evening": 1140, "tonight": 1140, "night": 1200][s] }

    /// Moves an hour without am or pm to the half of the day it must mean: "evening at 8" is 20:00, "at 3" is 15:00.
    private func inPart(_ m: Int, _ part: String, bare: Bool) -> Int {
        let afternoon: Bool = switch part {
        case "morning": false
        case "afternoon": (60..<720).contains(m)
        case "evening", "tonight", "night": (300..<720).contains(m)
        default: bare && (60..<420).contains(m)
        }
        return afternoon ? m + 720 : m
    }

    private func clock(_ h: String, _ m: String, _ half: String) -> Int? {
        guard var hour = Int(h), let minute = m.isEmpty ? 0 : Int(m), minute < 60 else { return nil }
        if half.isEmpty { return hour < 24 ? hour * 60 + minute : nil }
        guard (1...12).contains(hour) else { return nil }
        hour = hour % 12 + (half == "pm" ? 12 : 0)
        return hour * 60 + minute
    }

    private func at(_ minutes: Int, on day: Date) -> Date {
        calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day) ?? day
    }

    /// Without a year, a date that already passed means next year.
    private func date(day: Int?, month: Int?, year: Int?, _ today: Date) -> Date? {
        let thisYear = calendar.component(.year, from: today)
        let full = year.map { $0 < 100 ? 2000 + $0 : $0 }
        // 31 April does not exist, and 29 February waits for a leap year.
        for y in full.map({ $0...$0 }) ?? thisYear...(thisYear + 8) {
            let parts = DateComponents(year: y, month: month, day: day)
            guard let d = calendar.date(from: parts), calendar.dateComponents([.year, .month, .day], from: d) == parts else { continue }
            if full != nil || d >= today { return d }
        }
        return nil
    }
}

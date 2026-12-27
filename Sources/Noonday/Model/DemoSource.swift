import Foundation

/// Fixtures for `Noonday --demo`. Times are relative to now, so screenshots always show a running day.
actor DemoSource: CalendarSource {
    enum Mode: String { case busy, empty, denied, ask, stress }
    private let mode: Mode
    private let now: Date
    private var added: [String: AgendaItem] = [:]
    private var done: Set<String> = []
    init(mode: Mode, now: Date) { self.mode = mode; self.now = now }

    func access() -> (events: Access, reminders: Access) {
        switch mode {
        case .denied: (.denied, .denied)
        case .ask: (.notAsked, .notAsked)
        default: (.granted, .granted)
        }
    }
    func requestEvents() {}
    func requestReminders() {}

    private static let work = RGB(0.35, 0.56, 0.93), home = RGB(0.93, 0.62, 0.32), team = RGB(0.45, 0.74, 0.55)

    func calendars() -> [CalendarInfo] {
        [CalendarInfo(id: "w", title: "Work", account: "Exchange", color: Self.work, isWritable: true, isReminders: false, isDefault: true),
         CalendarInfo(id: "t", title: "Team", account: "Exchange", color: Self.team, isWritable: false, isReminders: false),
         CalendarInfo(id: "h", title: "Home", account: "iCloud", color: Self.home, isWritable: true, isReminders: false),
         CalendarInfo(id: "r", title: "Reminders", account: "iCloud", color: Self.home, isWritable: true, isReminders: true, isDefault: true)]
    }

    func items(from: Date, to: Date, hidden: Set<String>) -> [AgendaItem] {
        guard mode == .busy || mode == .stress else { return Array(added.values) }
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        let meet = MeetingLink.classify(URL(string: "https://meet.google.com/abc-defg-hij")!)
        let teams = MeetingLink.classify(URL(string: "https://teams.microsoft.com/l/meetup-join/19%3ameeting")!)
        func rel(_ id: String, _ title: String, _ min: Double, _ len: Double, _ c: RGB, _ name: String, _ link: MeetingLink? = nil, _ place: String? = nil) -> AgendaItem {
            let s = now.addingTimeInterval(min * 60)
            return AgendaItem(id: id, sourceID: id, title: title, start: s, end: s.addingTimeInterval(len * 60), calendarName: name, color: c, location: place, link: link)
        }
        func on(_ d: Int, _ h: Int, _ m: Int, _ title: String, _ len: Double, _ c: RGB, _ name: String, _ link: MeetingLink? = nil, _ place: String? = nil) -> AgendaItem {
            let s = cal.date(bySettingHour: h, minute: m, second: 0, of: cal.date(byAdding: .day, value: d, to: today)!)!
            return AgendaItem(id: "\(d)-\(h)-\(title)", sourceID: "", title: title, start: s, end: s.addingTimeInterval(len * 60), calendarName: name, color: c, location: place, link: link)
        }
        var out = [
            AgendaItem(id: "ad", sourceID: "", title: "Ola in Lisbon", start: today, end: cal.date(byAdding: .day, value: 3, to: today)!, isAllDay: true, calendarName: "Home", color: Self.home),
            rel("p1", "Inbox and planning", -300, 30, Self.work, "Work"),
            rel("p2", "Hiring sync", -200, 30, Self.work, "Work", teams),
            rel("n1", "Design review", 6, 45, Self.work, "Work", meet, "Room 4.12"),
            AgendaItem(id: "rem", sourceID: "rem", kind: .reminder, title: "Send the signed lease", start: now.addingTimeInterval(3600), end: now.addingTimeInterval(3600), isCompleted: done.contains("rem"), calendarName: "Reminders", color: Self.home),
            rel("n2", "Quarterly numbers with finance", 105, 30, Self.team, "Team", teams),
            on(1, 9, 30, "Standup", 15, Self.team, "Team", meet),
            on(1, 13, 0, "Lunch with Alex", 60, Self.home, "Home", nil, "Bar Mleczny"),
            on(3, 11, 0, "Dentist", 45, Self.home, "Home", nil, "Lipowa 12"),
            on(4, 20, 0, "New Year's Eve at Marta's", 300, Self.home, "Home"),
        ]
        for (d, n) in [(-26, 2), (-25, 1), (-24, 4), (-20, 1), (-19, 3), (-18, 2), (-17, 5), (-13, 1), (-12, 2), (-11, 1), (-6, 3), (-5, 2), (-4, 1), (8, 2), (9, 1), (10, 4), (15, 3), (16, 1), (22, 2)] {
            for i in 0..<n { out.append(on(d, 9 + i, 0, "Focus \(i + 1)", 45, Self.work, "Work")) }
        }
        if mode == .stress {
            for i in 0..<40 { out.append(rel("s\(i)", "Überlanger Termin über die abschließende Abstimmung der Projektplanung \(i)", Double(i * 7 - 60), 30, Self.work, "Work", i % 3 == 0 ? teams : nil, "Konferenzraum im dritten Obergeschoss, Gebäude West")) }
        }
        return out + added.values
    }

    func overdueReminders(before: Date, hidden: Set<String>) -> [AgendaItem] {
        guard mode == .busy || mode == .stress else { return [] }
        return ["Renew passport", "Return the drill"].enumerated().map { i, t in
            let d = before.addingTimeInterval(Double(-i - 2) * 86_400)
            return AgendaItem(id: "o\(i)", sourceID: "o\(i)", kind: .reminder, title: t, start: d, end: d, isAllDay: true, isCompleted: done.contains("o\(i)"), calendarName: "Reminders", color: Self.home)
        }
    }

    func create(_ d: QuickAddDraft, calendarID: String?) -> String {
        let id = UUID().uuidString
        added[id] = AgendaItem(id: id, sourceID: id, kind: d.isReminder ? .reminder : .event, title: d.title, start: d.start, end: d.end, isAllDay: d.isAllDay, calendarName: "Work", color: Self.work, location: d.location)
        return id
    }
    func deleteCreated(_ id: String, isReminder: Bool) { added[id] = nil }
    func setCompleted(_ id: String, _ isDone: Bool) { if isDone { done.insert(id) } else { done.remove(id) } }
}

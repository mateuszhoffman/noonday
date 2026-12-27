import SwiftUI

struct RGB: Equatable, Hashable, Sendable {
    var r: Double, g: Double, b: Double
    var color: Color { Color(.sRGB, red: r, green: g, blue: b) }
    init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }
    init(_ cg: CGColor?) {
        let c = cg.flatMap { NSColor(cgColor: $0)?.usingColorSpace(.sRGB) }
        self.init(Double(c?.redComponent ?? 0.5), Double(c?.greenComponent ?? 0.5), Double(c?.blueComponent ?? 0.5))
    }
}

/// One line in the agenda: an event occurrence or a reminder. A plain value, so EventKit objects never leave their actor.
struct AgendaItem: Identifiable, Equatable, Sendable {
    enum Kind: Sendable { case event, reminder }
    var id: String
    var sourceID: String
    var kind: Kind = .event
    var title: String
    var start: Date
    var end: Date
    var isAllDay = false
    var isRecurring = false
    var isTentative = false
    /// An invitation you haven't replied to. It can come from anyone, so it never takes over the menu bar.
    var isUnanswered = false
    var isCompleted = false
    var calendarName = ""
    var color = RGB(0.5, 0.5, 0.5)
    var location: String?
    var notes: String?
    var link: MeetingLink?

    func isPast(at now: Date) -> Bool { kind == .event && !isAllDay && end <= now }
    func isRunning(at now: Date) -> Bool { kind == .event && !isAllDay && start <= now && now < end }

    /// The one call worth a bright button: running now, or starting within ten minutes.
    func isJoinable(at now: Date) -> Bool {
        link != nil && !isAllDay && end > now && start.timeIntervalSince(now) <= 600
    }
}

struct CalendarInfo: Identifiable, Equatable, Sendable {
    var id: String
    var title: String
    var account: String
    var color: RGB
    var isWritable: Bool
    var isReminders: Bool
    var isDefault = false
}

enum Access: Sendable { case notAsked, denied, granted }

extension Array where Element == AgendaItem {
    /// Which items touch each day, all-day first, then by time.
    func grouped(in calendar: Calendar) -> [Date: [AgendaItem]] {
        var out: [Date: [AgendaItem]] = [:]
        for item in self {
            var day = calendar.startOfDay(for: item.start)
            out[day, default: []].append(item)
            guard item.kind == .event else { continue }
            // An event that ends at midnight does not belong to the next day.
            while let next = calendar.date(byAdding: .day, value: 1, to: day).map(calendar.startOfDay), next < item.end {
                out[next, default: []].append(item)
                day = next
            }
        }
        return out.mapValues { $0.sorted { ($0.isAllDay ? 0 : 1, $0.start, $0.title) < ($1.isAllDay ? 0 : 1, $1.start, $1.title) } }
    }

    /// The call J joins: a running one that started last, otherwise the next one in the coming 24 hours.
    /// Unanswered invitations count only when there is nothing else.
    func nextCall(at now: Date) -> AgendaItem? {
        filter { !$0.isUnanswered }.firstCall(at: now) ?? firstCall(at: now)
    }

    private func firstCall(at now: Date) -> AgendaItem? {
        let calls = filter { $0.link != nil && !$0.isAllDay && $0.end > now }.sorted { $0.start < $1.start }
        let soon = calls.first { $0.start > now && $0.start.timeIntervalSince(now) <= 600 }
        return soon ?? calls.last { $0.start <= now } ?? calls.first { $0.start.timeIntervalSince(now) < 86_400 }
    }
}

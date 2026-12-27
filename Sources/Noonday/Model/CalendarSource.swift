import EventKit

/// Where the agenda comes from. The app uses EventKit; demo mode uses fixtures and never touches your calendars.
protocol CalendarSource: Sendable {
    func access() async -> (events: Access, reminders: Access)
    func requestEvents() async
    func requestReminders() async
    func calendars() async -> [CalendarInfo]
    func items(from: Date, to: Date, hidden: Set<String>) async -> [AgendaItem]
    func overdueReminders(before: Date, hidden: Set<String>) async -> [AgendaItem]
    func create(_ draft: QuickAddDraft, calendarID: String?) async throws -> String
    func deleteCreated(_ id: String, isReminder: Bool) async throws
    func setCompleted(_ id: String, _ done: Bool) async throws
}

enum SourceError: LocalizedError {
    case noCalendar, notFound
    var errorDescription: String? {
        switch self {
        case .noCalendar: "No calendar accepts new items"
        case .notFound: "That item no longer exists"
        }
    }
}

/// All EventKit work happens on this actor, off the main thread.
actor EventKitSource: CalendarSource {
    private let store = EKEventStore()

    private static func map(_ s: EKAuthorizationStatus) -> Access {
        switch s {
        case .fullAccess: .granted
        case .notDetermined: .notAsked
        default: .denied        // includes write-only, which can't show a schedule
        }
    }

    func access() -> (events: Access, reminders: Access) {
        (Self.map(EKEventStore.authorizationStatus(for: .event)), Self.map(EKEventStore.authorizationStatus(for: .reminder)))
    }
    func requestEvents() async { _ = try? await store.requestFullAccessToEvents(); store.reset() }
    func requestReminders() async { _ = try? await store.requestFullAccessToReminders(); store.reset() }

    func calendars() -> [CalendarInfo] {
        let a = access()
        let events = a.events == .granted ? store.calendars(for: .event) : []
        let lists = a.reminders == .granted ? store.calendars(for: .reminder) : []
        let defaults = [a.events == .granted ? store.defaultCalendarForNewEvents : nil,
                        a.reminders == .granted ? store.defaultCalendarForNewReminders() : nil].compactMap { $0?.calendarIdentifier }
        func info(_ c: EKCalendar, _ reminders: Bool) -> CalendarInfo {
            CalendarInfo(id: c.calendarIdentifier, title: c.title, account: c.source?.title ?? "Other", color: RGB(c.cgColor),
                         isWritable: c.allowsContentModifications, isReminders: reminders, isDefault: defaults.contains(c.calendarIdentifier))
        }
        return (events.map { info($0, false) } + lists.map { info($0, true) })
            .sorted { ($0.account, $0.title) < ($1.account, $1.title) }
    }

    func items(from: Date, to: Date, hidden: Set<String>) async -> [AgendaItem] {
        let a = access()
        var out: [AgendaItem] = []
        if a.events == .granted {
            let predicate = store.predicateForEvents(withStart: from, end: to, calendars: nil)
            for e in store.events(matching: predicate) {
                guard let start = e.startDate, let end = e.endDate, let cal = e.calendar,
                      !hidden.contains(cal.calendarIdentifier), e.status != .canceled else { continue }
                let mine = e.attendees?.first { $0.isCurrentUser }?.participantStatus
                if mine == .declined { continue }
                out.append(AgendaItem(
                    id: "\(e.calendarItemIdentifier)|\(start.timeIntervalSince1970)", sourceID: e.eventIdentifier ?? "",
                    title: e.title?.isEmpty == false ? e.title : "Untitled", start: start, end: end, isAllDay: e.isAllDay,
                    isRecurring: e.hasRecurrenceRules, isTentative: mine == .tentative || mine == .pending || e.status == .tentative,
                    isUnanswered: mine == .pending,
                    calendarName: cal.title, color: RGB(cal.cgColor), location: e.location, notes: e.notes,
                    link: MeetingLink.find(in: [e.url?.absoluteString, e.location, e.notes])))
            }
        }
        if a.reminders == .granted { out += await reminders(from: from, to: to, hidden: hidden) }
        return out
    }

    func overdueReminders(before: Date, hidden: Set<String>) async -> [AgendaItem] {
        guard access().reminders == .granted else { return [] }
        return await reminders(from: .distantPast, to: before, hidden: hidden).sorted { $0.start > $1.start }
    }

    private func reminders(from: Date, to: Date, hidden: Set<String>) async -> [AgendaItem] {
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: to, calendars: nil)
        let all: [AgendaItem] = await withCheckedContinuation { done in
            store.fetchReminders(matching: predicate) { found in
                done.resume(returning: (found ?? []).compactMap { r in
                    guard let due = r.dueDateComponents, let date = (due.calendar ?? .gregorianHere).date(from: due), let cal = r.calendar,
                          !hidden.contains(cal.calendarIdentifier) else { return nil }
                    return AgendaItem(id: "r|" + r.calendarItemIdentifier, sourceID: r.calendarItemIdentifier, kind: .reminder,
                                      title: r.title ?? "Untitled", start: date, end: date, isAllDay: due.hour == nil,
                                      isRecurring: r.hasRecurrenceRules, calendarName: cal.title, color: RGB(cal.cgColor), notes: r.notes)
                })
            }
        }
        return all.filter { $0.start >= from && $0.start < to }
    }

    func create(_ draft: QuickAddDraft, calendarID: String?) throws -> String {
        let chosen = calendarID.flatMap { store.calendar(withIdentifier: $0) }
        if draft.isReminder {
            let r = EKReminder(eventStore: store)
            guard let list = chosen?.allowedEntityTypes.contains(.reminder) == true ? chosen : store.defaultCalendarForNewReminders()
            else { throw SourceError.noCalendar }
            r.calendar = list
            r.title = draft.title
            r.location = draft.location
            let parts: Set<Calendar.Component> = draft.isAllDay ? [.year, .month, .day] : [.year, .month, .day, .hour, .minute]
            r.dueDateComponents = Calendar.gregorianHere.dateComponents(parts, from: draft.start)
            if !draft.isAllDay { r.addAlarm(EKAlarm(absoluteDate: draft.start)) }
            if let repeats = draft.repeats { r.addRecurrenceRule(Self.rule(repeats)) }
            try store.save(r, commit: true)
            return r.calendarItemIdentifier
        }
        let e = EKEvent(eventStore: store)
        guard let cal = chosen?.allowedEntityTypes.contains(.event) == true ? chosen : store.defaultCalendarForNewEvents
        else { throw SourceError.noCalendar }
        e.calendar = cal
        e.title = draft.title
        e.location = draft.location
        e.startDate = draft.start
        e.endDate = draft.end
        e.isAllDay = draft.isAllDay
        if let repeats = draft.repeats { e.addRecurrenceRule(Self.rule(repeats)) }
        try store.save(e, span: .thisEvent, commit: true)
        return e.eventIdentifier ?? ""
    }

    static func rule(_ r: Repeat) -> EKRecurrenceRule {
        if r.unit == .weekday {
            let days = [EKWeekday.monday, .tuesday, .wednesday, .thursday, .friday].map { EKRecurrenceDayOfWeek($0) }
            return EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, daysOfTheWeek: days, daysOfTheMonth: nil, monthsOfTheYear: nil,
                                    weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil, end: nil)
        }
        let frequency: EKRecurrenceFrequency = switch r.unit { case .day, .weekday: .daily; case .week: .weekly; case .month: .monthly; case .year: .yearly }
        return EKRecurrenceRule(recurrenceWith: frequency, interval: max(1, r.interval), end: nil)
    }

    func deleteCreated(_ id: String, isReminder: Bool) throws {
        if isReminder {
            guard let r = store.calendarItem(withIdentifier: id) as? EKReminder else { throw SourceError.notFound }
            try store.remove(r, commit: true)
        } else {
            guard let e = store.event(withIdentifier: id) else { throw SourceError.notFound }
            try store.remove(e, span: e.hasRecurrenceRules ? .futureEvents : .thisEvent, commit: true)      // it is the first of its series
        }
    }

    func setCompleted(_ id: String, _ done: Bool) throws {
        guard let r = store.calendarItem(withIdentifier: id) as? EKReminder else { throw SourceError.notFound }
        r.isCompleted = done
        try store.save(r, commit: true)
    }
}

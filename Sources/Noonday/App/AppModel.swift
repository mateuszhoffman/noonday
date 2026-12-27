import AppKit
import EventKit
import Observation
import SwiftUI

enum Motion {
    /// Nil under Reduce Motion, which makes every withAnimation instant.
    @MainActor static var spring: Animation? {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.88)
    }
}

@MainActor @Observable final class AppModel {
    let prefs: Preferences
    let updater = Updater()
    @ObservationIgnored let source: any CalendarSource

    /// Time as the popover shows it. It only moves while the popover is open.
    private(set) var now: Date
    private(set) var month: Date
    private(set) var selected: Date
    private(set) var direction = 1.0
    private(set) var byDay: [Date: [AgendaItem]] = [:]
    private(set) var overdue: [AgendaItem] = []
    private(set) var calendars: [CalendarInfo] = []
    private(set) var eventAccess = Access.granted
    private(set) var reminderAccess = Access.granted

    var expanded: String?
    var showEarlier = false
    var showOverdue = false
    var pickingMonth = false
    var pickedMonth: Date
    var quickText = "" { didSet { if quickText != oldValue { parseQuick() } } }
    var quickIsReminder: Bool?
    private(set) var draft: QuickAddDraft?
    var quickFocused = false
    private(set) var notice: Notice?
    var scrub = 0.0            // minutes from now, for the world clocks
    var overGrid = false

    struct Notice: Equatable { var text: String; var undo: Undo? }
    struct Undo: Equatable { var id: String; var isReminder: Bool }

    @ObservationIgnored private(set) var isOpen = false
    @ObservationIgnored private var isSaving = false
    @ObservationIgnored private var soon: [AgendaItem] = []
    @ObservationIgnored private var loadedDay: Date?
    @ObservationIgnored private var ticked: [String: AgendaItem] = [:]
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    @ObservationIgnored private let clock: () -> Date
    @ObservationIgnored var dismiss: () -> Void = {}
    @ObservationIgnored var openSettings: () -> Void = {}
    @ObservationIgnored var menuBarChanged: () -> Void = {}
    @ObservationIgnored var reopen: () -> Void = {}

    init(prefs: Preferences, source: any CalendarSource, clock: @escaping () -> Date = { Date() }) {
        self.prefs = prefs
        self.source = source
        self.clock = clock
        let now = clock()
        self.now = now
        let cal = prefs.calendar
        selected = cal.startOfDay(for: now)
        month = MonthGrid.monthStart(now, cal)
        pickedMonth = MonthGrid.monthStart(now, cal)
    }

    var cal: Calendar { prefs.calendar }
    var today: Date { cal.startOfDay(for: now) }
    var isToday: Bool { selected == today }

    // MARK: Opening

    func willOpen() {
        isOpen = true
        now = clock()
        selected = today
        month = MonthGrid.monthStart(now, cal)
        expanded = nil; showEarlier = false; showOverdue = false; pickingMonth = false; scrub = 0
        quickFocused = false
        parseQuick()      // text left from yesterday must not keep yesterday's date
        load()
    }

    func didClose() {
        isOpen = false
        overGrid = false
        ticked = [:]
        scrub = 0
        quickFocused = false
    }

    func tick(_ date: Date) {
        if loadedDay != cal.startOfDay(for: clock()) { load() }
        guard isOpen else { return }
        let old = today
        if cal.component(.minute, from: now) != cal.component(.minute, from: date) || abs(now.timeIntervalSince(date)) >= 60 { now = clock() }
        if today != old, selected == old { goToday() }
    }

    // MARK: Moving around

    func select(_ day: Date) {
        let day = cal.startOfDay(for: day)
        let target = MonthGrid.monthStart(day, cal)
        let turned = target != month
        if turned { direction = target > month ? 1 : -1 }
        withAnimation(Motion.spring) {
            selected = day
            month = target
            expanded = nil
            showEarlier = false
        }
        parseQuick()
        if turned { load() }
    }

    func move(days: Int) { if let d = cal.date(byAdding: .day, value: days, to: selected) { select(d) } }

    /// Moves a month and keeps the day of month, so 31 January goes to 28 February.
    func move(months: Int) { if let d = cal.date(byAdding: .month, value: months, to: selected) { select(d) } }

    func goToday() { withAnimation(Motion.spring) { pickingMonth = false }; select(today) }

    func toggleMonthPicker() {
        pickedMonth = month
        withAnimation(Motion.spring) { pickingMonth.toggle() }
    }

    func pick(month m: Date) {
        withAnimation(Motion.spring) { pickingMonth = false }
        select(MonthGrid.monthStart(today, cal) == m ? today : m)
    }

    // MARK: Agenda

    func items(on day: Date) -> [AgendaItem] { byDay[day] ?? [] }

    /// Days after the selected one that have something on them, up to a week ahead.
    var upcoming: [(day: Date, items: [AgendaItem])] {
        var out: [(Date, [AgendaItem])] = []
        var rows = 0
        for n in 1...7 {
            guard rows < 10, let day = cal.date(byAdding: .day, value: n, to: selected).map(cal.startOfDay) else { break }
            // A trip that is already listed above is not repeated on each of its days.
            let fresh = items(on: day).filter { $0.start >= day }
            if !fresh.isEmpty { out.append((day, fresh)); rows += fresh.count }
        }
        return out
    }

    var nextCall: AgendaItem? { soon.nextCall(at: isOpen ? now : clock()) }

    func toggle(_ item: AgendaItem) { withAnimation(Motion.spring) { expanded = expanded == item.id ? nil : item.id } }

    func complete(_ item: AgendaItem) {
        let done = !item.isCompleted
        // Completing a repeating reminder moves it to its next date, so there is nothing left to untick.
        if item.isRecurring, !done { return }
        var copy = item
        copy.isCompleted = done
        ticked[item.id] = copy
        withAnimation(Motion.spring) { replace(copy) }
        Task {
            do {
                try await source.setCompleted(item.sourceID, done)
                if !done { ticked[item.id] = nil; load() }
            } catch {
                ticked[item.id] = nil
                replace(item)
                show(Notice(text: "Not saved: \(error.localizedDescription)"))
            }
        }
    }

    private func replace(_ item: AgendaItem) {
        for (day, list) in byDay { if let i = list.firstIndex(where: { $0.id == item.id }) { byDay[day]![i] = item } }
        if let i = overdue.firstIndex(where: { $0.id == item.id }) { overdue[i] = item }
    }

    func joinNext() {
        guard let call = nextCall, let link = call.link else { show(Notice(text: "No call in the next 24 hours")); return }
        link.open()
        dismiss()
    }

    func openInCalendar(_ item: AgendaItem) {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = item.isAllDay ? .current : TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        let id = item.sourceID.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        let path = item.kind == .reminder ? "x-apple-reminderkit://REMCDReminder/\(id)"
            : item.isRecurring ? "ical://ekevent/\(f.string(from: item.start))/\(id)?method=show&options=more"
            : "ical://ekevent/\(id)?method=show&options=more"
        if let url = URL(string: path) { NSWorkspace.shared.open(url) }
        dismiss()
    }

    // MARK: Loading

    /// Loads the visible month with its neighbours, plus today and tomorrow for the countdown.
    func load() {
        loadTask?.cancel()
        let cal = cal, today = cal.startOfDay(for: clock()), hidden = prefs.hiddenCalendars, source = source
        loadedDay = today
        let from = cal.date(byAdding: .day, value: -45, to: month) ?? month
        let to = cal.date(byAdding: .day, value: 90, to: month) ?? month
        loadTask = Task {
            let access = await source.access()
            async let visible = source.items(from: from, to: to, hidden: hidden)
            async let near = source.items(from: today, to: today.addingTimeInterval(2 * 86_400), hidden: hidden)
            async let late = source.overdueReminders(before: today, hidden: hidden)
            async let infos = source.calendars()
            let (v, n, o, c) = await (visible, near, late, infos)
            guard !Task.isCancelled else { return }
            // Reminders ticked while the popover is open stay visible until it closes.
            let kept = ticked.values.filter(\.isCompleted)
            let lateIDs = Set(overdue.map(\.id))
            let grouped = (v.filter { ticked[$0.id] == nil } + kept.filter { !lateIDs.contains($0.id) }).grouped(in: cal)
            let lateNow = o.filter { ticked[$0.id] == nil } + kept.filter { lateIDs.contains($0.id) }
            if eventAccess != access.events { eventAccess = access.events }
            if reminderAccess != access.reminders { reminderAccess = access.reminders }
            if byDay != grouped { byDay = grouped }
            if overdue != lateNow { overdue = lateNow }
            if calendars != c { calendars = c }
            soon = n
            menuBarChanged()
        }
    }

    func connect(reminders: Bool) {
        Task {
            if reminders { await source.requestReminders() } else { await source.requestEvents() }
            load()
            reopen()      // the system prompt took focus and closed the popover
        }
    }

    func openPrivacySettings(reminders: Bool) {
        let pane = reminders ? "Privacy_Reminders" : "Privacy_Calendars"
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(pane)")!)
        dismiss()
    }

    // MARK: Menu bar countdown

    /// "Design review in 6m", from 15 minutes before until 5 minutes after the start.
    func countdownText(at date: Date) -> String? {
        guard prefs.countdown != .off else { return nil }
        let next = soon.filter { $0.kind == .event && !$0.isAllDay && !$0.isUnanswered && (prefs.countdown == .all || $0.link != nil) }
            .filter { $0.start.timeIntervalSince(date) <= 900 && date.timeIntervalSince($0.start) < 300 && $0.end > date }
            .min { $0.start < $1.start }
        guard let next else { return nil }
        let minutes = Int((next.start.timeIntervalSince(date) / 60).rounded(.up))
        let title = next.title.count > 20 ? next.title.prefix(19).trimmingCharacters(in: .whitespaces) + "…" : next.title
        return minutes > 0 ? "\(title) in \(minutes)m" : "\(title) now"
    }

    // MARK: Quick add

    var quickIsReminderNow: Bool { quickIsReminder ?? draft?.isReminder ?? (eventAccess != .granted && reminderAccess == .granted) }
    var writable: [CalendarInfo] { calendars.filter { $0.isWritable && $0.isReminders == quickIsReminderNow } }
    var quickTarget: CalendarInfo? {
        let id = quickIsReminderNow ? prefs.reminderList : prefs.eventCalendar
        return writable.first { $0.id == id } ?? writable.first(where: \.isDefault)
    }

    private func parseQuick() {
        let order = DateFormatter.dateFormat(fromTemplate: "dM", options: 0, locale: .current) ?? "d/M"
        let monthFirst = (order.firstIndex(of: "M") ?? order.startIndex) < (order.firstIndex(of: "d") ?? order.endIndex)
        let next = quickText.isEmpty ? nil
            : QuickAddParser(calendar: cal, now: clock(), defaultDay: selected, monthFirst: monthFirst).parse(quickText)
        if (next == nil) != (draft == nil) { withAnimation(Motion.spring) { draft = next } } else { draft = next }
        if quickText.isEmpty { quickIsReminder = nil }
    }

    /// In a turn of its own. In the same turn as an animated change (N right after an arrow key), SwiftUI drops the update
    /// and the field never appears.
    func startQuickAdd() { Task { quickFocused = true } }

    func submitQuick() {
        parseQuick()
        guard !isSaving, var d = draft else { return }
        d.isReminder = quickIsReminderNow
        guard (d.isReminder ? reminderAccess : eventAccess) == .granted else {
            show(Notice(text: d.isReminder ? "Connect Reminders first" : "Connect Calendar first"))
            return
        }
        let target = quickTarget?.id, saved = d
        isSaving = true       // a second Return must not add it twice
        Task {
            defer { isSaving = false }
            do {
                let id = try await source.create(saved, calendarID: target)
                quickText = ""
                quickFocused = false
                select(saved.start)
                show(Notice(text: "Added \(saved.title)", undo: Undo(id: id, isReminder: saved.isReminder)))
            } catch { show(Notice(text: "Not added: \(error.localizedDescription)")) }   // the text stays, ready to retry
        }
    }

    func undo() {
        guard let u = notice?.undo else { return }
        Task {
            do {
                try await source.deleteCreated(u.id, isReminder: u.isReminder)
                show(Notice(text: "Removed"))
                load()
            } catch { show(Notice(text: "Not removed: \(error.localizedDescription)")) }
        }
    }

    private func show(_ n: Notice) {
        noticeTask?.cancel()
        withAnimation(Motion.spring) { notice = n }
        noticeTask = Task {
            try? await Task.sleep(for: .seconds(n.undo == nil ? 3 : 6))
            if !Task.isCancelled { withAnimation(Motion.spring) { notice = nil } }
        }
    }

    // MARK: Keyboard

    enum Key { case left, right, up, down, pageUp, pageDown, enter, tab, backTab, escape, char(String) }

    /// Returns false when the key means nothing here, so the system can beep or pass it on.
    func handle(_ key: Key, command: Bool, typing: Bool) -> Bool {
        if case .escape = key { escape(); return true }
        if command {
            switch key {
            case .left where !typing: move(months: -1)
            case .right where !typing: move(months: 1)
            case .up where !typing: move(months: -12)
            case .down where !typing: move(months: 12)
            case .char("n"): startQuickAdd()
            case .char("t"): goToday()
            case .char("j"): joinNext()
            case .char(","): openSettings()
            case .char("r"): quickIsReminder = !quickIsReminderNow
            case .char("z") where notice?.undo != nil && quickText.isEmpty: undo()
            case .char("q"): NSApp.terminate(nil)
            case .char("w"): dismiss()
            default: return false
            }
            return true
        }
        if typing { return false }
        if pickingMonth {
            switch key {
            case .left: shiftPicked(-1)
            case .right: shiftPicked(1)
            case .up: shiftPicked(-3)
            case .down: shiftPicked(3)
            case .pageUp: shiftPicked(-12)
            case .pageDown: shiftPicked(12)
            case .enter: pick(month: pickedMonth)
            case .char("m"): toggleMonthPicker()
            case .char("t"): goToday()
            default: return false
            }
            return true
        }
        switch key {
        case .left: move(days: -1)
        case .right: move(days: 1)
        case .up: move(days: -7)
        case .down: move(days: 7)
        case .pageUp, .char("["): move(months: -1)
        case .pageDown, .char("]"): move(months: 1)
        case .tab: step(1)
        case .backTab: step(-1)
        case .enter:
            guard let item = visibleItems.first(where: { $0.id == expanded }) else { return false }
            if item.kind == .reminder { complete(item) }
            else if let link = item.link, !item.isPast(at: now) { link.open(); dismiss() }
            else { openInCalendar(item) }
        case .char("t"): goToday()
        case .char("n"): startQuickAdd()
        case .char("j"): joinNext()
        case .char("m"): toggleMonthPicker()
        case .char("w"): withAnimation(Motion.spring) { prefs.showWorld.toggle() }
        default: return false
        }
        return true
    }

    func shiftPicked(_ n: Int) {
        if let m = cal.date(byAdding: .month, value: n, to: pickedMonth) { withAnimation(Motion.spring) { pickedMonth = m } }
    }

    /// Esc undoes one thing at a time and closes the popover last.
    private func escape() {
        if !quickText.isEmpty { quickText = "" }
        else if quickFocused { quickFocused = false }
        else if pickingMonth { toggleMonthPicker() }
        else if expanded != nil { withAnimation(Motion.spring) { expanded = nil } }
        else { dismiss() }
    }

    /// Items in reading order, leaving out what is folded away.
    var visibleItems: [AgendaItem] {
        let split = splitSelected
        return (isToday && showOverdue ? overdue : []) + (showEarlier || split.earlier.count < 2 ? split.earlier : []) + split.rest + upcoming.flatMap(\.items)
    }

    /// Today's finished events apart from everything else.
    var splitSelected: (earlier: [AgendaItem], rest: [AgendaItem]) {
        let all = items(on: selected)
        guard isToday else { return ([], all) }
        return (all.filter { $0.isPast(at: now) }, all.filter { !$0.isPast(at: now) })
    }

    private func step(_ n: Int) {
        let list = visibleItems
        guard !list.isEmpty else { return }
        let i = list.firstIndex { $0.id == expanded }
        let next = i.map { ($0 + n + list.count) % list.count } ?? (n > 0 ? 0 : list.count - 1)
        withAnimation(Motion.spring) { expanded = list[next].id }
    }
}

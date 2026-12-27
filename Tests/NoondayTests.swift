import AppKit
import EventKit
import Testing
@testable import Noonday

private let zone = TimeZone(identifier: "Europe/Warsaw")!
private var cal: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = zone
    c.firstWeekday = 2
    return c
}
private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}
/// Sunday 27 December 2026, 14:46
private let now = date(2026, 12, 27, 14, 46)

struct QuickAddTests {
    private func parse(_ s: String, day: Date = date(2026, 12, 27), monthFirst: Bool = false) -> QuickAddDraft? {
        QuickAddParser(calendar: cal, now: now, defaultDay: day, monthFirst: monthFirst).parse(s)
    }

    @Test(arguments: [
        ("Coffee with Alex tomorrow 10am", "Coffee with Alex", date(2026, 12, 28, 10), date(2026, 12, 28, 11)),
        ("Standup mon 9:30 for 15m", "Standup", date(2026, 12, 28, 9, 30), date(2026, 12, 28, 9, 45)),
        ("Review on friday 14:00-15:30", "Review", date(2027, 1, 1, 14), date(2027, 1, 1, 15, 30)),
        ("Lunch 12-1pm tomorrow", "Lunch", date(2026, 12, 28, 12), date(2026, 12, 28, 13)),
        ("Workshop tomorrow 11-1pm", "Workshop", date(2026, 12, 28, 11), date(2026, 12, 28, 13)),
        ("Call mum at 5", "Call mum", date(2026, 12, 27, 17), date(2026, 12, 27, 18)),
        ("Call at 9am", "Call", date(2026, 12, 28, 9), date(2026, 12, 28, 10)),
        ("Dinner tonight", "Dinner", date(2026, 12, 27, 19), date(2026, 12, 27, 20)),
        ("Break in 20 minutes for 1h 30m", "Break", date(2026, 12, 27, 15, 6), date(2026, 12, 27, 16, 36)),
        ("Gym tuesday evening", "Gym", date(2026, 12, 29, 19), date(2026, 12, 29, 20)),
        ("Plan from 9 to 11 tomorrow", "Plan", date(2026, 12, 28, 9), date(2026, 12, 28, 11)),
        ("Flight 3 jan 22:00-01:00", "Flight", date(2027, 1, 3, 22), date(2027, 1, 4, 1)),
        ("Dinner tonight at 8", "Dinner", date(2026, 12, 27, 20), date(2026, 12, 27, 21)),
        ("Drinks tomorrow evening at 8:30", "Drinks", date(2026, 12, 28, 20, 30), date(2026, 12, 28, 21, 30)),
        ("Party tonight at 1", "Party", date(2026, 12, 28, 1), date(2026, 12, 28, 2)),
        ("Run tomorrow morning at 6", "Run", date(2026, 12, 28, 6), date(2026, 12, 28, 7)),
        ("Meeting tomorrow at 3-4", "Meeting", date(2026, 12, 28, 15), date(2026, 12, 28, 16)),
        ("Lab tomorrow from 2 to 4", "Lab", date(2026, 12, 28, 14), date(2026, 12, 28, 16)),
        ("Shift tomorrow from 9 to 5", "Shift", date(2026, 12, 28, 9), date(2026, 12, 28, 17)),
        ("Lunch @ 12 tomorrow", "Lunch", date(2026, 12, 28, 12), date(2026, 12, 28, 13)),
        ("Brunch sat 11:00", "Brunch", date(2027, 1, 2, 11), date(2027, 1, 2, 12)),
        ("Lunch jan 5 at noon", "Lunch", date(2027, 1, 5, 12), date(2027, 1, 5, 13)),
    ]) func timed(_ text: String, _ title: String, _ start: Date, _ end: Date) throws {
        let d = try #require(parse(text))
        #expect(d.title == title)
        #expect(d.start == start)
        #expect(d.end == end)
        #expect(!d.isAllDay)
    }

    @Test(arguments: [
        ("Ola's birthday 3 march", "Ola's birthday", date(2027, 3, 3)),
        ("Trip 2027-02-10", "Trip", date(2027, 2, 10)),
        ("Pay rent 5.01.", "Pay rent", date(2027, 1, 5)),
        ("Taxes 1/2", "Taxes", date(2027, 2, 1)),
        ("Offsite in 2 weeks", "Offsite", date(2027, 1, 10)),
        ("Buy milk", "Buy milk", date(2026, 12, 27)),
        ("Focus tomorrow for 2h", "Focus for 2h", date(2026, 12, 28)),
        ("Leap party 29 feb", "Leap party", date(2028, 2, 29)),
        ("Dentist on sat with Ana", "Dentist with Ana", date(2027, 1, 2)),
    ]) func allDay(_ text: String, _ title: String, _ start: Date) throws {
        let d = try #require(parse(text))
        #expect(d.title == title)
        #expect(d.start == start)
        #expect(d.isAllDay)
    }

    @Test(arguments: ["Dinner for 2-3 people", "Read chapter 12", "Morning run", "Market research", "Fix v2.3 crash", "Meet Mark", "Buy sun cream",
                      "Report 31 april", "Nap in 99999999999999999999 days", "Rest for 99999999999999999999h"])
    func leavesTitlesAlone(_ text: String) { #expect(parse(text)?.title == text) }

    @Test(arguments: [
        ("Standup every monday 9am", "Standup", Repeat(unit: .week), date(2026, 12, 28, 9)),
        ("Pay rent every month", "Pay rent", Repeat(unit: .month), date(2026, 12, 27)),
        ("Retro every other friday 15:00", "Retro", Repeat(unit: .week, interval: 2), date(2027, 1, 1, 15)),
        ("Water plants every 3 days", "Water plants", Repeat(unit: .day, interval: 3), date(2026, 12, 27)),
        ("Standup every weekday 9:30", "Standup", Repeat(unit: .weekday), date(2026, 12, 28, 9, 30)),
    ]) func repeating(_ text: String, _ title: String, _ repeats: Repeat, _ start: Date) throws {
        let d = try #require(parse(text))
        #expect(d.title == title && d.repeats == repeats && d.start == start)
    }

    @Test func reminderLocationAndDay() throws {
        let street = try #require(parse("Dinner tomorrow 19:00 @ 12 Main Street"))
        #expect(street.location == "12 Main Street" && street.title == "Dinner" && street.start == date(2026, 12, 28, 19))
        #expect(parse("Dinner @ 12 Main Street")?.location == "12 Main Street")
        let r = try #require(parse("remind me to call the bank tomorrow at 9"))
        #expect(r.isReminder && r.title == "call the bank" && r.start == date(2026, 12, 28, 9))
        let l = try #require(parse("Lunch tomorrow 13:00 @ Bar Mleczny"))
        #expect(l.location == "Bar Mleczny" && l.title == "Lunch")
        #expect(parse("Gym 7am", day: date(2027, 1, 4))?.start == date(2027, 1, 4, 7))
        #expect(parse("Taxes 1/2", monthFirst: true)?.start == date(2027, 1, 2))
        #expect(parse("Sync next friday")?.start == date(2027, 1, 1))
        #expect(parse("tomorrow 10am") == nil)
        #expect(parse("   ") == nil)
    }
}

struct MeetingLinkTests {
    @Test(arguments: [
        ("Join https://us02web.zoom.us/j/123456789?pwd=abc", "Zoom"),
        ("<a href=\"https://meet.google.com/abc-defg-hij\">join</a>", "Google Meet"),
        ("https://teams.microsoft.com/l/meetup-join/19%3ameeting_x%40thread.v2/0?context=%7b%7d", "Teams"),
        ("https://teams.microsoft.com/meet/123?p=x", "Teams"),
        ("https://eur03.safelinks.protection.outlook.com/?url=https%3A%2F%2Fteams.microsoft.com%2Fl%2Fmeetup-join%2F19&amp;data=05", "Teams"),
        ("https://acme.webex.com/meet/jan", "Webex"),
        ("Agenda: https://example.com/doc then https://meet.google.com/xyz-abcd-efg.", "Google Meet"),
    ]) func finds(_ text: String, _ service: String) { #expect(MeetingLink.find(in: [nil, text])?.service == service) }

    @Test(arguments: ["https://zoom.us.evil.com/j/123", "https://evil.com/?u=https://zoom.us/j/1", "https://zoom.us/pricing", "https://notzoom.us/j/1", "Room 4",
                      "http://zoom.us/j/1", "https://www.webex.com/pricing", "https://teams.microsoft.com/l/meetup-join/../chat/0/0?users=x",
                      "https://teams.microsoft.com/l/meetup-join/%2E%2E/chat/0/0?users=x",
                      "https://x.safelinks.protection.outlook.com/?url=file%3A%2F%2Fzoom.us%2Fj%2F1",
                      "https://www.google.com/url?q=smb%3A%2F%2Fzoom.us%2Fj%2F1"])
    func rejects(_ text: String) { #expect(MeetingLink.find(in: [text]) == nil) }

    @Test func opensTheAppDirectly() {
        let zoom = MeetingLink.find(in: ["https://us02web.zoom.us/j/123456789?pwd=abc"])
        #expect(zoom?.appURL?.absoluteString == "zoommtg://us02web.zoom.us/join?confno=123456789&pwd=abc")
        #expect(MeetingLink.find(in: ["https://teams.microsoft.com/l/meetup-join/19"])?.appURL?.scheme == "msteams")
    }
}

struct GridTests {
    @Test func gridAndWeeks() {
        let days = MonthGrid.days(of: date(2026, 12, 15), cal)
        #expect(days.count == 42 && days[0] == date(2026, 11, 30))
        #expect(MonthGrid.isoWeek(ofRow: days[0..<7], cal) == 49)
        #expect(MonthGrid.isoWeek(ofRow: days[28..<35], cal) == 53)      // 28 Dec 2026 is in week 53
        // The clocks change on 28 March 2027 in Warsaw. Every cell must still be a midnight.
        #expect(MonthGrid.days(of: date(2027, 3, 1), cal).allSatisfy { cal.startOfDay(for: $0) == $0 })
    }

    /// In Cairo the clocks skip midnight itself on 30 April 2027. The days after it once went missing.
    @Test func daysWithoutAMidnight() {
        var cairo = cal
        cairo.timeZone = TimeZone(identifier: "Africa/Cairo")!
        let from = cairo.startOfDay(for: cairo.date(from: DateComponents(year: 2027, month: 4, day: 29, hour: 12))!)
        let to = cairo.date(from: DateComponents(year: 2027, month: 5, day: 2))!
        let days = [AgendaItem(id: "trip", sourceID: "", title: "Trip", start: from, end: to, isAllDay: true)].grouped(in: cairo)
        #expect(days.count == 3 && days.keys.allSatisfy { cairo.startOfDay(for: $0) == $0 })
        #expect(MonthGrid.days(of: from, cairo).allSatisfy { cairo.startOfDay(for: $0) == $0 })
    }

    @Test func weekdayNamesDiffer() {
        for id in ["he_IL", "en_US", "pl_PL", "ar_EG", "ja_JP", "zh_CN"] {
            var c = cal
            c.locale = Locale(identifier: id)
            #expect(Set(MonthGrid.weekdaySymbols(c)).count >= 5, "\(id)")
        }
    }

    /// An invitation from a stranger must not take over J.
    @Test func answeredCallsComeFirst() {
        let link = MeetingLink.classify(URL(string: "https://meet.google.com/abc")!)
        let mine = AgendaItem(id: "mine", sourceID: "", title: "Mine", start: now + 900, end: now + 1800, link: link)
        let stranger = AgendaItem(id: "stranger", sourceID: "", title: "Win", start: now + 300, end: now + 1800, isUnanswered: true, link: link)
        #expect([stranger, mine].nextCall(at: now)?.id == "mine")
        #expect([stranger].nextCall(at: now)?.id == "stranger")
    }

    @Test func groupsEventsByDay() {
        func item(_ id: String, _ a: Date, _ b: Date, allDay: Bool = false) -> AgendaItem { AgendaItem(id: id, sourceID: id, title: id, start: a, end: b, isAllDay: allDay) }
        let days = [item("late", date(2026, 12, 27, 23), date(2026, 12, 28)), item("trip", date(2026, 12, 27), date(2026, 12, 29), allDay: true),
                    item("early", date(2026, 12, 27, 8), date(2026, 12, 27, 9))].grouped(in: cal)
        #expect(days[date(2026, 12, 27)]?.map(\.id) == ["trip", "early", "late"])
        #expect(days[date(2026, 12, 28)]?.map(\.id) == ["trip"])
        #expect(days[date(2026, 12, 29)] == nil)
    }

    @Test func nextCallPrefersTheOneAboutToStart() {
        let link = MeetingLink.classify(URL(string: "https://meet.google.com/abc")!)
        func call(_ id: String, _ from: Double, _ to: Double) -> AgendaItem {
            AgendaItem(id: id, sourceID: id, title: id, start: now + from * 60, end: now + to * 60, link: link)
        }
        #expect([call("running", -20, 40), call("soon", 5, 30)].nextCall(at: now)?.id == "soon")
        #expect([call("running", -20, 40), call("later", 60, 90)].nextCall(at: now)?.id == "running")
        #expect([call("done", -60, -30), call("later", 60, 90)].nextCall(at: now)?.id == "later")
        #expect([call("far", 3000, 3030)].nextCall(at: now) == nil)
    }
}

@MainActor struct MenuBarTests {
    @Test(arguments: MenuBarTheme.allCases) func minutesNeverMoveTheLayout(_ theme: MenuBarTheme) {
        for locale in ["en_PL", "en_US", "pl_PL", "de_DE"] {
            let widths = Set((0..<60).map { m in
                MenuBarRenderer.image(theme, ClockFace(date: date(2026, 12, 27, 14, m), seconds: true, locale: Locale(identifier: locale))).size.width
            })
            #expect(widths.count == 1, "\(theme) in \(locale): \(widths)")
        }
        #expect(MenuBarRenderer.image(theme, ClockFace(date: now, seconds: false)).isTemplate)
    }

    /// The date was once drawn at 82% and a point too low, and was harder to read than Apple's clock beside it.
    @Test func textIsAsStrongAndAsHighAsApplesClock() throws {
        let image = MenuBarRenderer.image(.refined, ClockFace(date: now, seconds: false, locale: Locale(identifier: "en_PL")))
        let w = Int(image.size.width) * 2, h = Int(image.size.height) * 2
        let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                                isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        rep.size = image.size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(origin: .zero, size: image.size))
        NSGraphicsContext.restoreGraphicsState()
        func alpha(_ x: Int, _ y: Int) -> CGFloat { rep.colorAt(x: x, y: y)?.alphaComponent ?? 0 }
        let date = 0..<(w / 2)
        #expect(date.contains { x in (0..<h).contains { alpha(x, $0) > 0.98 } }, "the date is dimmed")
        let rows = (0..<h).filter { y in date.contains { alpha($0, y) > 0.4 } }
        #expect(rows.count >= 20, "the text is shorter than Apple's clock, which is 19 to 20 pixel rows")
        let middle = Double(rows.first! + rows.last! + 1) / 2
        #expect(middle <= Double(h) / 2 - 1, "the text sits lower than Apple's clock")
    }

    /// Warsaw changes its clocks that night. Tokyo was once an hour off until it had.
    @Test func otherZonesAreRightAroundAClockChange() {
        let evening = date(2027, 3, 27, 20)
        #expect(ClockFace.format(evening, "jmm", locale: Locale(identifier: "en_GB"), zone: TimeZone(identifier: "Asia/Tokyo")!) == "04:00")
        let face = ClockFace(date: evening, seconds: false, elsewhere: City(name: "Tokyo", zone: "Asia/Tokyo"), locale: Locale(identifier: "en_GB"))
        #expect(face.elsewhere == "Tokyo 04:00")
    }

    /// Item 2 is Apple's clock. Listing it would keep it; leaving out another number would hide Wi-Fi or the battery.
    @Test func onlyTheClockIsLeftOut() { #expect(Set(0...8).subtracting(AppleClock.keptItems) == [2]) }

    /// Hiding the clock once took SparkBar's status light away without a word.
    @Test func namesAppsThatLoseTheirIcon() {
        #expect(AppleClock.losesIcon(path: "/Users/me/code/sparkbar/SparkBar.app"))
        #expect(AppleClock.losesIcon(path: "/Users/me/Applications/Tool.app"))
        #expect(!AppleClock.losesIcon(path: "/Applications/SparkBar.app"))
        #expect(!AppleClock.losesIcon(path: "/System/Library/CoreServices/ControlCenter.app"))
    }

    /// Without these an installed copy can never update.
    @Test func canUpdate() {
        let info = Bundle.main.infoDictionary ?? [:]
        #expect((info["SUFeedURL"] as? String)?.hasPrefix("https://github.com/") == true)
        #expect(Data(base64Encoded: info["SUPublicEDKey"] as? String ?? "")?.count == 32)
    }

    @Test func ticksOnBoundaries() {
        #expect(Ticker.nextBoundary(after: 119.9, unit: 60) == 120)
        #expect(Ticker.nextBoundary(after: 120, unit: 60) == 180)
        #expect(Ticker.nextBoundary(after: 5.2, unit: 1) == 6)
    }
}

/// One suite, emptied before each use. A new name per test left a file in ~/Library/Preferences every time.
@MainActor private func throwawayDefaults() -> UserDefaults {
    let name = "io.github.mateuszhoffman.noonday.tests"
    UserDefaults().removePersistentDomain(forName: name)
    return UserDefaults(suiteName: name)!
}

@Suite(.serialized) @MainActor struct ModelTests {
    private func model() -> AppModel {
        let d = throwawayDefaults()
        return AppModel(prefs: Preferences(defaults: d), source: DemoSource(mode: .busy, now: now), clock: { now })
    }

    @Test func keyboard() async {
        let m = model()
        var closed = false
        m.dismiss = { closed = true }
        m.willOpen()
        let start = m.selected
        _ = m.handle(.right, command: false, typing: false)
        _ = m.handle(.down, command: false, typing: false)
        #expect(m.selected == m.cal.date(byAdding: .day, value: 8, to: start))
        #expect(m.month == MonthGrid.monthStart(m.selected, m.cal))
        _ = m.handle(.char("t"), command: false, typing: false)
        #expect(m.selected == start)
        // Letters belong to the text field while typing.
        #expect(!m.handle(.char("t"), command: false, typing: true))
        _ = m.handle(.char("n"), command: false, typing: false)
        for _ in 0..<20 where !m.quickFocused { await Task.yield() }
        #expect(m.quickFocused)
        m.quickText = "Coffee tomorrow 10am"
        #expect(m.draft?.title == "Coffee")
        for expected in [false, false, true] { _ = m.handle(.escape, command: false, typing: false); #expect(closed == expected) }
    }

    @Test func countdownShowsOnlyWhenACallIsClose() async throws {
        let m = model()
        m.load()
        for _ in 0..<100 where m.nextCall == nil { try await Task.sleep(for: .milliseconds(10)) }
        #expect(m.countdownText(at: now) == "Design review in 6m")
        #expect(m.countdownText(at: now + 6 * 60) == "Design review now")
        #expect(m.countdownText(at: now - 20 * 60) == nil)
        m.prefs.countdown = .off
        #expect(m.countdownText(at: now) == nil)
    }

    @Test func quickAddAndUndo() async throws {
        let m = model()
        m.willOpen()
        try await Task.sleep(for: .milliseconds(100))
        m.quickText = "Coffee with Alex tomorrow 10am"
        m.submitQuick()
        try await Task.sleep(for: .milliseconds(200))
        m.load()
        try await Task.sleep(for: .milliseconds(200))
        #expect(m.quickText.isEmpty)
        #expect(m.items(on: m.selected).contains { $0.title == "Coffee with Alex" })
        m.undo()
        try await Task.sleep(for: .milliseconds(200))
        #expect(!m.items(on: m.selected).contains { $0.title == "Coffee with Alex" })
    }

    @Test func returnTwiceAddsOnce() async throws {
        let m = model()
        m.willOpen()
        try await Task.sleep(for: .milliseconds(100))
        m.quickText = "Dentist tomorrow 10am"
        m.submitQuick()
        m.submitQuick()
        try await Task.sleep(for: .milliseconds(300))
        m.load()
        try await Task.sleep(for: .milliseconds(200))
        #expect(m.items(on: m.selected).filter { $0.title == "Dentist" }.count == 1)
    }

    @Test func untickedReminderStays() async throws {
        let m = model()
        m.willOpen()
        try await Task.sleep(for: .milliseconds(150))
        func find() -> AgendaItem? { m.items(on: m.today).first { $0.kind == .reminder && !$0.isRecurring } }
        let item = try #require(find())
        m.complete(item)
        try await Task.sleep(for: .milliseconds(150))
        m.complete(try #require(find()))
        try await Task.sleep(for: .milliseconds(150))
        m.load()
        try await Task.sleep(for: .milliseconds(200))
        #expect(m.items(on: m.today).first { $0.id == item.id }?.isCompleted == false)
    }

    @Test func arrowsWithCommandBelongToTheTextWhileTyping() {
        #expect(!model().handle(.left, command: true, typing: true))
        #expect(model().handle(.left, command: true, typing: false))
    }

    /// On a Mac set to the Buddhist or Hebrew calendar, dates still go in as Gregorian ones.
    @Test func countsInTheGregorianCalendar() { #expect(Preferences(defaults: throwawayDefaults()).calendar.identifier == .gregorian) }

    @Test func repeatRules() {
        #expect(EventKitSource.rule(Repeat(unit: .weekday)).daysOfTheWeek?.count == 5)
        let r = EventKitSource.rule(Repeat(unit: .week, interval: 2))
        #expect(r.frequency == .weekly && r.interval == 2)
    }

    /// The clock starts at the right end, but a place the user chose is left alone.
    @Test func asksForTheRightEndOnce() {
        let d = throwawayDefaults(), key = "NSStatusItem Preferred Position Clock"
        StatusItemController.askForTheRightEnd(d)
        #expect(d.object(forKey: key) as? Int == 1)
        d.set(320, forKey: key)
        StatusItemController.askForTheRightEnd(d)
        #expect(d.integer(forKey: key) == 320)
    }

    @Test func removedShortcutStaysRemoved() {
        let d = throwawayDefaults()
        #expect(Preferences(defaults: d).hotKey == .standard)
        Preferences(defaults: d).hotKey = nil
        #expect(Preferences(defaults: d).hotKey == nil)
    }
}
